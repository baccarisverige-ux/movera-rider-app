"""L-RIDER-WEB-SIZE guard (2026-12-22): the app uses the date words Flutter carries for its calendar. intl's own file has
them a second time, for about 120 languages (11 KB packed in the web build), so no app file may import it."""

import pathlib
import unittest

LIB = pathlib.Path(__file__).resolve().parents[2] / "lib"


class DateWordsOnce(unittest.TestCase):
    def test_no_app_file_imports_the_second_copy(self):
        files = list(LIB.rglob("*.dart"))
        self.assertGreater(len(files), 100)
        self.assertEqual([str(f) for f in files if "package:intl/date_symbol_data_local.dart" in f.read_text()], [])


if __name__ == "__main__":
    unittest.main()
