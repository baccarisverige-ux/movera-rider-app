"""The suite runs in parts in CI: no test file may get lost, run twice or stop halfway (tool/test_parts.py)."""
import json
import re
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tool'))
import test_parts as tp  # noqa: E402

SECONDS = json.loads((ROOT / tp.SECONDS).read_text(encoding='utf-8'))


def report(files, ended=True, green=True, unloaded=(), empty=()):
    events = []
    for i, file in enumerate([*files, *unloaded]):
        path = f'/home/x/app/{file}'
        events += [{'type': 'suite', 'suite': {'id': i, 'path': path}, 'time': 0},
                   {'type': 'testStart', 'test': {'id': 1000 + i, 'suiteID': i, 'groupIDs': []}, 'time': 0},
                   {'type': 'testDone', 'testID': 1000 + i, 'time': 500,
                    'result': 'success' if file in files else 'error'}]
        if file in files and file not in empty:
            events += [{'type': 'testStart', 'test': {'id': 2000 + i, 'suiteID': i, 'groupIDs': [1]}, 'time': 1000},
                       {'type': 'testDone', 'testID': 2000 + i, 'time': 3000, 'result': 'success'}]
    if ended:
        events.append({'type': 'done', 'success': green, 'time': 9})
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'r.json'
        path.write_text('\n'.join(json.dumps(e) for e in events), encoding='utf-8')
        return tp.read_report(path)


class Split(unittest.TestCase):
    def test_every_file_of_this_app_is_in_exactly_one_part(self):
        files = tp.test_files()
        parts, load = tp.split(files, SECONDS)
        self.assertEqual(sorted(f for p in parts for f in p), files)
        self.assertGreater(len(files), 1000)
        self.assertLess(max(load) - min(load), 30, 'seconds between the longest and the shortest part')

    def test_a_new_file_lands_in_exactly_one_part(self):
        files = tp.test_files() + ['test/brand_new/some_new_test.dart']
        parts, _ = tp.split(files, SECONDS)
        self.assertEqual(sum('test/brand_new/some_new_test.dart' in p for p in parts), 1)
        self.assertEqual(sorted(f for p in parts for f in p), sorted(files))

    def test_the_files_are_found_in_every_folder(self):
        with tempfile.TemporaryDirectory() as d:
            for name in ('test/a_test.dart', 'test/x/y/b_test.dart', 'test/x/helper.dart', 'lib/c_test.dart'):
                (Path(d) / name).parent.mkdir(parents=True, exist_ok=True)
                (Path(d) / name).touch()
            self.assertEqual(tp.test_files(Path(d)), ['test/a_test.dart', 'test/x/y/b_test.dart'])


class Join(unittest.TestCase):
    files = [f'test/{c}_test.dart' for c in 'abcdefghijkl'[:tp.PARTS]]  # one file per part

    def check(self, **change):
        reports = {n: report([f]) for n, f in enumerate(self.files, 1)}
        reports.update({int(k[1:]): v for k, v in change.items()})
        return tp.problems(self.files, {n: r for n, r in reports.items() if r})

    def test_all_parts_green(self):
        self.assertEqual(len(self.files), tp.PARTS)  # the fixture has a file for every part
        self.assertEqual(self.check(), [])

    def test_a_lost_file(self):
        self.assertEqual(self.check(p2=report([])), ['NOT RUN by any part: test/b_test.dart'])

    def test_a_file_that_did_not_load(self):
        self.assertIn('NOT RUN by any part: test/b_test.dart', self.check(p2=report([], green=False, unloaded=[self.files[1]])))

    def test_a_file_that_registers_no_test_still_counts_as_run(self):
        self.assertEqual(self.check(p2=report([self.files[1]], empty=[self.files[1]])), [])

    def test_a_doubled_file(self):
        self.assertEqual(self.check(p2=report(self.files[:2])), ['run by 2 parts: test/a_test.dart'])

    def test_a_strange_file(self):
        self.assertEqual(self.check(p2=report([self.files[1], 'test/z_test.dart'])), ['not in the suite: test/z_test.dart'])

    def test_a_missing_part(self):
        self.assertEqual(self.check(p2=None), ['part 2: no report', 'NOT RUN by any part: test/b_test.dart'])

    def test_a_part_cut_off(self):
        self.assertEqual(self.check(p2=report([self.files[1]], ended=False)), ['part 2: stopped before its end'])

    def test_a_red_part(self):
        self.assertEqual(len(self.check(p2=report([self.files[1]], green=False))), 1)

    def test_seconds_are_loading_plus_tests(self):
        self.assertEqual(report([self.files[0]])[0], {'test/a_test.dart': 2.5})

    def test_a_line_is_covered_when_one_part_covers_it(self):
        a = 'SF:lib/core/x.dart\nDA:1,0\nDA:2,3\nLF:2\nLH:1\nend_of_record\n'
        b = 'SF:lib/core/x.dart\nDA:1,1\nDA:2,0\nLF:2\nLH:1\nend_of_record\nSF:lib/y.dart\nDA:7,0\nend_of_record\n'
        self.assertEqual(tp.join_lcov([a, b]), 'SF:lib/core/x.dart\nDA:1,1\nDA:2,3\nLF:2\nLH:2\nend_of_record\n'
                                               'SF:lib/y.dart\nDA:7,0\nLF:1\nLH:0\nend_of_record\n')


class Workflow(unittest.TestCase):
    text = (ROOT / '.github/workflows/ci.yml').read_text(encoding='utf-8')

    def test_the_workflow_starts_every_part(self):
        self.assertEqual(re.findall(r'part: \[(.*?)\]', self.text), [', '.join(str(n) for n in range(1, tp.PARTS + 1))])
        self.assertIn('python3 tool/test_parts.py join', self.text)

    def test_twelve_parts(self):
        """L-CI-DOUBLE-RUNS choice 1 (2026-12-22): 4 parts took 14 min until green (13 runs); 6 brought it to ~10.
        L-CI-MORE-PARTS (2026-12-22): 12, so the slowest part has half the measured test time of 6."""
        self.assertEqual(tp.PARTS, 12)
        self.assertIn('part ${{ matrix.part }} of %d' % tp.PARTS, self.text)

    def test_the_gate_waits_for_the_parts_and_the_join(self):
        gate = self.text[self.text.index('\n  gate:\n'):]
        self.assertIn('    name: gate\n', gate)
        needs = re.search(r'needs: \[(.*?)\]', gate).group(1).split(', ')
        jobs = set(re.findall(r'^  ([a-z-]+):$', self.text[self.text.index('\njobs:\n'):], re.M)) - {'gate'}
        self.assertEqual(set(needs), jobs)


if __name__ == '__main__':
    unittest.main()
