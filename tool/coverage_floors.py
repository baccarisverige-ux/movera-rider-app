#!/usr/bin/env python3
"""Coverage floors of the app (TEN-COVERAGE-FLOORS, owner 2027-01-01). Same file in the driver and the rider app.

  coverage_floors.py check LCOV [--table]   red when lines or branches are below a floor in tool/coverage_floors.json;
                                            --table also lists the folders that have no floor
  coverage_floors.py update LCOV            writes higher floors; it never lowers one
  coverage_floors.py not-lowered OLDER      red when a floor is lower than in the older file, or gone

Flutter reports only the files that a test loaded. A file that no test loads would vanish from the sum, so deleting a
test could even RAISE the percentage. Here such a file counts with nothing covered: half of its code lines (Flutter
counts about half of them: measured 0.48 in the driver and 0.49 in the rider app on 2027-01-01) and one branch per
function. A file without any function (constants, types) has nothing that can run and does not count.
Flutter gives no function coverage. Left out: generated files (LEFT_OUT, by name).
"""
import json
import os
import re
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FLOORS = 'tool/coverage_floors.json'
WHOLE = '(whole)'
KINDS = ('lines', 'branches')
# *.g.dart and the texts from the ARB files, and the demo airports made from a contract fixture.
LEFT_OUT = re.compile(r'\.g\.dart$|/app_localizations\w*\.dart$|^lib/core/api/demo_airports\.dart$')
FUNCTION = re.compile(r'=>|\)\s*(?:async\*?|sync\*)?\s*\{|\bget \w+\s*(?:async\*?\s*)?\{')
NOT_CODE = ('//', 'import ', 'export ', 'part ', 'library ')


def read_lcov(text):
    """{file: {'lines': [covered, all], 'branches': [covered, all]}}"""
    files, now = {}, None
    for line in text.splitlines():
        key, _, value = line.partition(':')
        if key == 'SF':
            now = files[value.replace('\\', '/')] = {kind: [0, 0] for kind in KINDS}
        elif key == 'DA':
            now['lines'][0] += int(value.split(',')[1]) > 0
            now['lines'][1] += 1
        elif key == 'BRDA':
            now['branches'][0] += value.split(',')[3] not in ('-', '0')
            now['branches'][1] += 1
    return files


def not_loaded(text):
    """What a file that no test loads adds: nothing covered. None when nothing in it can run."""
    text = re.sub(r'/\*.*?\*/', '', text, flags=re.S)
    code = [line for line in text.splitlines() if line.strip() and not line.strip().startswith(NOT_CODE)]
    functions = sum(len(FUNCTION.findall(line)) for line in code)
    return {'lines': [0, (len(code) + 1) // 2], 'branches': [0, functions]} if functions else None


def source_files(root=ROOT):
    names = (p.relative_to(root).as_posix() for p in (root / 'lib').rglob('*.dart') if p.is_file())
    return sorted(n for n in names if not LEFT_OUT.search(n))


def sums(report, files, read):
    """{folder: {...}} for the whole part and for every folder at any depth."""
    out = defaultdict(lambda: {'lines': [0, 0], 'branches': [0, 0], 'files': 0, 'notLoaded': 0})
    for name in files:
        found = report.get(name) or not_loaded(read(name))
        if not found:
            continue
        folders = name.split('/')[:-1]
        for key in [WHOLE, *('/'.join(folders[:n]) for n in range(2, len(folders) + 1))]:
            for kind in KINDS:
                for i in (0, 1):
                    out[key][kind][i] += found[kind][i]
            out[key]['files'] += 1
            out[key]['notLoaded'] += name not in report
    return dict(out)


def percent(pair):
    return 100 * pair[0] / pair[1] if pair[1] else 100.0


def problems(total, floors):
    out = [] if WHOLE in floors else ['no floor for the whole part']
    for folder, floor in floors.items():
        if folder not in total:
            out.append(f'{folder}: has a floor but no source file (renamed? then its floor moves with it)')
            continue
        for kind in KINDS:
            if not isinstance(floor.get(kind), int):
                out.append(f'{folder}: no floor for {kind}')
            elif kind == 'branches' and not total[folder][kind][1]:
                out.append(f'{folder}: no branches in the report (flutter test needs --branch-coverage)')
            elif percent(total[folder][kind]) < floor[kind]:
                out.append(f'{folder}: {kind} {percent(total[folder][kind]):.2f} % is below the floor {floor[kind]} %')
    return out


def lowered(older, newer):
    return [f'{folder}: the floor for {kind} was {floor[kind]} and is {newer.get(folder, {}).get(kind, "gone")}; '
            'a floor is never lowered'
            for folder, floor in older.items() for kind in KINDS
            if newer.get(folder, {}).get(kind, -1) < floor[kind]]


def raised(total, floors):
    return {folder: {kind: max(floor.get(kind, 0), int(percent(total[folder][kind]))) for kind in KINDS}
            for folder, floor in floors.items()}


def table(total, floors, everything):
    def cell(key, kind):
        return f'{percent(total[key][kind]):.2f}' + (f' ({floors[key].get(kind)})' if key in floors else '')
    keys = [k for k in sorted(total) if k in floors or (everything and k.count('/') < 3)]
    return '\n'.join(['| Folder | Lines % (floor) | Branches % (floor) | Files | of them loaded by no test |',
                      '|---|---|---|---|---|',
                      *(f'| {k} | {cell(k, "lines")} | {cell(k, "branches")} | {total[k]["files"]} '
                        f'| {total[k]["notLoaded"]} |' for k in keys)])


def main(args):
    if len(args) < 2 or args[0] not in ('check', 'update', 'not-lowered'):
        sys.exit(__doc__)
    floors = json.loads((ROOT / FLOORS).read_text(encoding='utf-8'))
    if args[0] == 'not-lowered':
        found, good = lowered(json.loads(Path(args[1]).read_text(encoding='utf-8')), floors), 'No floor was lowered.'
    else:
        report = read_lcov(Path(args[1]).read_text(encoding='utf-8'))
        if args[0] == 'update' and not any(found['branches'][1] for found in report.values()):
            sys.exit('no branches in this report (flutter test needs --branch-coverage): no floor written')
        total = sums(report, source_files(),
                     lambda name: (ROOT / name).read_text(encoding='utf-8'))
        if args[0] == 'update':
            rows = [f'  {json.dumps(k)}: {json.dumps(v)}' for k, v in raised(total, floors).items()]
            (ROOT / FLOORS).write_text('{\n' + ',\n'.join(rows) + '\n}\n', encoding='utf-8')
            print(f'{FLOORS} written: floors only went up.')
            return 0
        text = table(total, floors, '--table' in args)
        print(text)
        if os.environ.get('GITHUB_STEP_SUMMARY'):
            with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as summary:
                summary.write(f'### Coverage of the app\n\n{text}\n')
        found, good = problems(total, floors), 'Coverage: every floor holds.'
    for problem in found:
        print(f'::error::coverage: {problem}')
    if not found:
        print(good)
    return 1 if found else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
