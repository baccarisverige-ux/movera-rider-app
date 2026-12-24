#!/usr/bin/env python3
"""The unit + widget suite in parts (.github/workflows/ci.yml, jobs "test-parts" and "test").

  test_parts.py list N        the test files of part N, one per line
  test_parts.py list browser  the test files that only run in a browser (@TestOn('browser')): part 1 runs them in Chrome
  test_parts.py join DIR      DIR/test-part-N/{report.json,lcov.info} of all parts: every test file ran exactly once
                              and to its end, then all coverage together in coverage/lcov.info
  test_parts.py times DIR     writes tool/test_part_seconds.json again from the same folder (when the parts drift apart)

Every test/**/*_test.dart belongs to one part, also a new one: nobody keeps a list. The slowest files are dealt out
first, each to the part with the least work so far, by the seconds measured in a full run. A file without a
measured time (a new or a quick one) counts as "otherFiles" seconds.
"""
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

PARTS = 12
ROOT = Path(__file__).resolve().parents[1]
SECONDS = 'tool/test_part_seconds.json'
SLOW = 2.0  # seconds from which a file is worth its own line


def test_files(root=ROOT):
    """What `flutter test` runs by itself."""
    return sorted(p.relative_to(root).as_posix() for p in (root / 'test').rglob('*_test.dart') if p.is_file())


_BROWSER = re.compile(r"^@TestOn\(\s*['\"]browser['\"]\s*\)", re.M)


def browser_files(root=ROOT):
    """The test files that only run in a browser: they say so on their own @TestOn('browser') line, nobody lists them.
    On the VM they load no test, so no VM part can run them (L-WEB-UNCAUGHT-ASYNC, 2026-12-24)."""
    return [f for f in test_files(root) if _BROWSER.search((root / f).read_text(encoding='utf-8'))]


def vm_files(root=ROOT):
    """The test files the VM parts run: all but the browser ones."""
    web = set(browser_files(root))
    return [f for f in test_files(root) if f not in web]


def split(files, seconds, parts=PARTS):
    cost = {f: seconds['files'].get(f, seconds['otherFiles']) for f in files}
    load, out = [0.0] * parts, [[] for _ in range(parts)]
    for file in sorted(cost, key=lambda f: (-cost[f], f)):
        part = load.index(min(load))
        load[part] += cost[file]
        out[part].append(file)
    return [sorted(p) for p in out], load


def read_report(path):
    """{file: seconds} of the files that loaded (also one that registers no test), whether the run ended, whether green.
    A file that did not load is not in it; a test cut off halfway means the run did not end."""
    suites, tests, seconds, loaded, done = {}, {}, defaultdict(float), set(), None
    for line in path.read_text(encoding='utf-8').splitlines():
        event = json.loads(line)
        if event['type'] == 'suite':
            name = event['suite']['path'].replace('\\', '/')
            suites[event['suite']['id']] = 'test/' + name.split('/test/', 1)[1] if '/test/' in name else name
        elif event['type'] == 'testStart':
            tests[event['test']['id']] = (suites[event['test']['suiteID']], event['time'], not event['test']['groupIDs'])
        elif event['type'] == 'testDone':
            file, start, loading = tests[event['testID']]
            seconds[file] += (event['time'] - start) / 1000
            if loading and event['result'] == 'success':
                loaded.add(file)
        elif event['type'] == 'done':
            done = event['success']
    return {f: seconds[f] for f in loaded}, done is not None, done is True


def problems(files, reports, browser=None, browser_files=()):
    """reports: {part number: read_report(...)}; browser: read_report of the Chrome run of [browser_files] (part 1),
    None when there is none; what is wrong, in plain words."""
    out = [f'part {n}: no report' for n in range(1, PARTS + 1) if n not in reports]
    for n, (_, ended, green) in sorted(reports.items()):
        if not ended:
            out.append(f'part {n}: stopped before its end')
        elif not green:
            out.append(f'part {n}: has failed tests (see the job "Unit and widget tests, part {n} of {PARTS}")')
    runs = list(reports.values())
    if browser_files and browser is None:
        out.append('browser tests: no report')
    elif browser is not None:
        runs.append(browser)
        if not browser[1]:
            out.append('browser tests: stopped before their end')
        elif not browser[2]:
            out.append(f'browser tests: have failed tests (see the job "Unit and widget tests, part 1 of {PARTS}")')
    count = Counter(f for ran, _, _ in runs for f in ran)
    out += [f'NOT RUN by any part: {f}' for f in files if not count[f]]
    out += [f'run by {c} parts: {f}' for f, c in sorted(count.items()) if c > 1]
    out += [f'not in the suite: {f}' for f in sorted(set(count) - set(files))]
    return out


def join_lcov(texts):
    hits = defaultdict(lambda: defaultdict(int))
    for text in texts:
        source = None
        for line in text.splitlines():
            if line.startswith('SF:'):
                source = hits[line[3:].replace('\\', '/')]
            elif line.startswith('DA:'):
                number, count = line[3:].split(',')[:2]
                source[int(number)] += int(count)
    out = []
    for name, lines in sorted(hits.items()):
        out += [f'SF:{name}', *(f'DA:{n},{c}' for n, c in sorted(lines.items())),
                f'LF:{len(lines)}', f'LH:{sum(c > 0 for c in lines.values())}', 'end_of_record']
    return '\n'.join(out) + '\n'


def reports_in(folder):
    paths = {n: Path(folder) / f'test-part-{n}' / 'report.json' for n in range(1, PARTS + 1)}
    return {n: read_report(p) for n, p in paths.items() if p.is_file()}


def browser_report_in(folder):
    paths = [Path(folder) / f'test-part-{n}' / 'browser-report.json' for n in range(1, PARTS + 1)]
    found = [read_report(p) for p in paths if p.is_file()]
    return found[0] if found else None


def join(folder):
    files, reports, browser = test_files(), reports_in(folder), browser_report_in(folder)
    for n, (ran, _, _) in sorted(reports.items()):
        print(f'part {n}: {len(ran)} files, {sum(ran.values()) / 60:.1f} minutes of tests')
    lcov = [p for p in (Path(folder) / f'test-part-{n}' / 'lcov.info' for n in range(1, PARTS + 1)) if p.is_file()]
    # A copy of lcov.info is in git: it must never stand in for a missing result.
    (ROOT / 'coverage').mkdir(exist_ok=True)
    (ROOT / 'coverage/lcov.info').unlink(missing_ok=True)
    if lcov:
        (ROOT / 'coverage/lcov.info').write_text(join_lcov(p.read_text(encoding='utf-8') for p in lcov), encoding='utf-8')
    found = problems(files, reports, browser=browser, browser_files=browser_files())
    if len(lcov) != PARTS:
        found.append(f'coverage of {len(lcov)} parts, {PARTS} needed')
    for problem in found:
        print(f'::error::{problem}')
    if not found:
        print(f'{len(files)} test files, each ran exactly once')
    return 1 if found or not files else 0


def write_times(folder):
    reports = reports_in(folder)
    found = problems(test_files(), reports, browser=browser_report_in(folder), browser_files=browser_files())
    if found:
        sys.exit('\n'.join(found))
    ran = {f: s for part, _, _ in reports.values() for f, s in part.items()}
    save_times(ran)


def save_times(ran):
    slow = {f: round(s, 1) for f, s in sorted(ran.items()) if s >= SLOW}
    quick = [s for f, s in ran.items() if f not in slow]
    data = {'otherFiles': round(sum(quick) / len(quick), 2) if quick else 1.0, 'files': slow}
    (ROOT / SECONDS).write_text(json.dumps(data, indent=1) + '\n', encoding='utf-8')


def main(args):
    if len(args) == 2 and args[0] == 'list' and args[1] in [str(n) for n in range(1, PARTS + 1)]:
        parts, _ = split(vm_files(), json.loads((ROOT / SECONDS).read_text(encoding='utf-8')))
        print('\n'.join(parts[int(args[1]) - 1]))
        return 0
    if args == ['list', 'browser']:
        print('\n'.join(browser_files()))
        return 0
    if len(args) == 2 and args[0] == 'join':
        return join(args[1])
    if len(args) == 2 and args[0] == 'times':
        write_times(args[1])
        return 0
    sys.exit(__doc__)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
