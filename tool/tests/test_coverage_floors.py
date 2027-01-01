"""The coverage floors (tool/coverage_floors.py): a fall, a deleted test and a lowered floor are red."""
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tool'))
import coverage_floors as cf  # noqa: E402
import test_parts as tp  # noqa: E402

SOURCES = {
    'lib/core/pay/a.dart': 'int a() => 1;\n',
    'lib/core/pay/b.dart': '// words\nint b() {\n  final x = 2;\n  return x;\n}\n',
    'lib/core/pay/colours.dart': "const red = 'red';\n",
}
A = 'SF:lib/core/pay/a.dart\nDA:1,1\nBRDA:1,0,0,1\nLF:1\nLH:1\nend_of_record\n'
B = 'SF:lib/core/pay/b.dart\nDA:2,1\nDA:4,1\nBRDA:2,0,0,1\nLF:2\nLH:2\nend_of_record\n'
FULL = {'lines': 100, 'branches': 100}
FLOORS = {cf.WHOLE: FULL, 'lib/core/pay': FULL}


def total(lcov):
    return cf.sums(cf.read_lcov(lcov), list(SOURCES), SOURCES.get)


class Floors(unittest.TestCase):
    def test_all_covered_is_green(self):
        self.assertEqual(cf.problems(total(A + B), FLOORS), [])

    def test_a_deleted_test_is_red_for_the_whole_and_the_folder(self):
        less = total(A)  # b.dart is not in the report any more
        self.assertEqual(less['lib/core/pay'], {'lines': [1, 3], 'branches': [1, 2], 'files': 2, 'notLoaded': 1})
        self.assertEqual(len(cf.problems(less, FLOORS)), 4)

    def test_an_uncovered_line_and_branch_are_red(self):
        low = total(A + B.replace('DA:4,1', 'DA:4,0').replace('0,0,1', '0,0,-'))
        self.assertEqual(len(cf.problems(low, FLOORS)), 4)

    def test_a_file_without_functions_does_not_count(self):
        self.assertEqual(total(A + B)[cf.WHOLE]['files'], 2)

    def test_an_empty_report_is_red(self):
        self.assertEqual(len(cf.problems(total(''), FLOORS)), 4)

    def test_a_folder_that_is_gone_and_a_missing_whole_are_red(self):
        self.assertEqual(len(cf.problems(total(A + B), {'lib/gone': FULL})), 2)

    def test_a_floor_never_goes_down(self):
        low = {**FLOORS, 'lib/core/pay': {'lines': 99, 'branches': 100}}
        now = total(A + B)
        self.assertEqual(len(cf.lowered(now, FLOORS, low)), 1)
        self.assertEqual(len(cf.lowered(now, FLOORS, {cf.WHOLE: FULL})), 2)
        self.assertEqual(cf.lowered(now, low, {**FLOORS, 'lib/new': FULL}), [])
        self.assertEqual(cf.raised(total(A), FLOORS), FLOORS)

    def test_the_higher_floor_of_the_base_branch_and_this_one_counts(self):
        now, low = total(A + B), {'lines': 1, 'branches': 1}
        mixed = {cf.WHOLE: {'lines': 100, 'branches': 1}, 'lib/core/pay': low}
        other = {cf.WHOLE: {'lines': 1, 'branches': 100}, 'lib/new': FULL}
        self.assertEqual(cf.higher(now, mixed, other), {cf.WHOLE: FULL, 'lib/core/pay': low, 'lib/new': FULL})
        self.assertEqual(len(cf.problems(total(A), cf.higher(total(A), FLOORS, {cf.WHOLE: low}))), 4)

    def test_the_floor_of_a_removed_folder_goes_but_never_the_whole_or_a_folder_with_files(self):
        now, base = total(A + B), {**FLOORS, 'lib/old': FULL}
        self.assertEqual(cf.left_behind(now, base, FLOORS), ['lib/old'])
        self.assertEqual(cf.lowered(now, base, FLOORS), [])
        self.assertEqual(cf.higher(now, base, FLOORS), FLOORS)
        self.assertEqual(cf.left_behind(now, base, {}), ['lib/old'])
        self.assertEqual(len(cf.problems(now, cf.higher(now, base, base))), 1)

    def test_the_words_next_to_a_floor_stay_and_change_nothing(self):
        words = {**FLOORS, cf.WHOLE: {**FULL, 'why': 'words'}}
        self.assertEqual(cf.raised(total(A + B), words), words)
        self.assertEqual(cf.problems(total(A + B), cf.higher(total(A + B), FLOORS, words)), [])

    def test_the_floors_of_this_app_are_whole_numbers_for_folders_that_exist(self):
        floors = json.loads((ROOT / cf.FLOORS).read_text(encoding='utf-8'))
        self.assertIn(cf.WHOLE, floors)
        for folder, floor in floors.items():
            self.assertEqual(sorted(set(floor) - {'why'}), sorted(cf.KINDS), folder)
            self.assertTrue(all(isinstance(floor[k], int) and 0 < floor[k] <= 100 for k in cf.KINDS), folder)
            self.assertTrue(folder == cf.WHOLE or (ROOT / folder).is_dir(), folder)

    def test_the_branches_of_the_parts_are_added_up(self):
        joined = cf.read_lcov(tp.join_lcov([A, A.replace('0,0,1', '0,0,0') + B, 'SF:lib/core/pay/b.dart\nBRDA:3,0,1,-\n']))
        self.assertEqual({k: v['branches'] for k, v in joined.items()},
                         {'lib/core/pay/a.dart': [1, 1], 'lib/core/pay/b.dart': [1, 2]})

    def test_no_floor_is_written_from_a_report_without_branches(self):
        before = (ROOT / cf.FLOORS).read_bytes()
        with tempfile.NamedTemporaryFile('w', suffix='.info') as report:
            report.write('SF:lib/main.dart\nDA:1,1\nend_of_record\n')
            report.flush()
            with self.assertRaises(SystemExit):
                cf.main(['update', report.name])
        self.assertEqual((ROOT / cf.FLOORS).read_bytes(), before)

    def test_generated_files_are_left_out(self):
        self.assertFalse([f for f in cf.source_files() if f.endswith('.g.dart') or 'app_localizations' in f])


if __name__ == '__main__':
    unittest.main()
