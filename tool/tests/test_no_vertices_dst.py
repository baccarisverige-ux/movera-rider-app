"""TestFlight 161 (2026-12-23): vertices drawn with BlendMode.dst and no
colours abort Impeller, the iPhone's drawing engine. No drawing in the app
may do it. Moved here from test/pickup/small_globe_impeller_test.dart (the
same check, same pattern), so the Dart tests read no source (Phase 69).
"""

import pathlib
import re
import tempfile
import unittest

LIB = pathlib.Path(__file__).resolve().parents[2] / "lib"

# The Dart test's pattern; [^;] also crosses line ends, as in Dart.
BAD = re.compile(r"drawVertices\([^;]*?BlendMode\.dst\b")


def offenders(root):
    return sorted(
        str(p)
        for p in pathlib.Path(root).rglob("*.dart")
        if BAD.search(p.read_text(encoding="utf-8", errors="replace"))
    )


class NoVerticesDst(unittest.TestCase):
    def test_no_drawing_in_the_app_uses_vertices_with_blendmode_dst(self):
        self.assertTrue(LIB.is_dir(), LIB)
        self.assertEqual(offenders(LIB), [])

    def test_the_check_finds_one(self):
        with tempfile.TemporaryDirectory() as d:
            (pathlib.Path(d) / "a.dart").write_text(
                "canvas\n  ..drawVertices(\n    _net,\n    BlendMode.dst,\n"
                "    paint)\n  ..restore();\n"
            )
            (pathlib.Path(d) / "b.dart").write_text(
                "canvas.drawVertices(v, BlendMode.dstOver, p);\n"
                "x(BlendMode.dst);\n"
            )
            self.assertEqual(
                [pathlib.Path(f).name for f in offenders(d)], ["a.dart"]
            )


if __name__ == "__main__":
    unittest.main()
