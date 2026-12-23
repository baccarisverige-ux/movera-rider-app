import importlib.util
import pathlib
import unittest

_spec = importlib.util.spec_from_file_location(
    "impeller_drawings",
    pathlib.Path(__file__).resolve().parents[1] / "impeller_drawings.py",
)
imp = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(imp)


class Judge(unittest.TestCase):
    def test_an_abort_is_red(self):
        log = (
            "Shell: bad_function_call was thrown in -fno-exceptions mode\n"
            "TestDeviceException(Shell subprocess crashed with SIGABRT (-6).)\n"
            "00:00 +0: Some tests failed.\n"
        )
        self.assertEqual(imp.judge(log, 1), 1)
        self.assertEqual(len(imp.aborts(log)), 2)

    def test_a_segfault_is_red(self):
        self.assertEqual(imp.judge("crashed with SIGSEGV (-11)", 1), 1)

    def test_exit_79_alone_is_red(self):
        self.assertEqual(imp.judge("00:01 +3: Some tests failed.", 79), 1)

    def test_a_picture_that_differs_is_not_red(self):
        log = (
            "00:02 +4 -1: shows the card [E]\n"
            "  Golden \"goldens/card.png\": Pixel test failed, 0.31%, 412px "
            "diff detected.\n"
            "00:03 +9 -1: Some tests failed.\n"
        )
        self.assertEqual(imp.judge(log, 1), 0)

    def test_a_run_where_no_test_passed_is_red(self):
        # L 2026-12-23: a file that does not exist tested nothing.
        log = (
            "00:00 +0 -1: loading /w/test/nope_test.dart [E]\n"
            "  Error: Test file not found\n"
            "00:00 +0 -1: Some tests failed.\n"
        )
        self.assertEqual(imp.judge(log, 1), 1)
        self.assertEqual(imp.judge("", 0), 1)
        self.assertEqual(imp.judge("No tests ran.", 0), 1)

    def test_passed_is_the_last_count(self):
        log = "00:01 +3: a\n00:02 +7 -1: b [E]\n00:03 +9 -1: Some tests failed.\n"
        self.assertEqual(imp.passed(log), 9)

    def test_green_is_green(self):
        self.assertEqual(imp.judge("00:03 +9: All tests passed!", 0), 0)


class Finds(unittest.TestCase):
    def test_only_files_that_draw(self):
        import tempfile

        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "a_test.dart").write_text("expect(x, matchesGoldenFile('a.png'));")
            (root / "b_test.dart").write_text("final i = await p.toImage(1, 1);")
            (root / "c_test.dart").write_text("expect(find.text('x'), findsOne);")
            (root / "d.dart").write_text("await p.toImage(1, 1);")
            names = [pathlib.Path(f).name for f in imp.drawing_tests(d)]
            self.assertEqual(names, ["a_test.dart", "b_test.dart"])


if __name__ == "__main__":
    unittest.main()
