"""A release build must not carry the demo's pretend ride feed.

The compiler leaves it out only when every call to it stands behind the
constant AppEnv.demoBinary: "is MockRideRealtime" alone kept 12 KB of it in
production (2026-12-25).
"""
import pathlib
import re
import unittest

LIB = pathlib.Path(__file__).resolve().parents[2] / "lib"
# Looks at it only to refuse to start; it calls nothing on it.
CHECK_ONLY = "transport_composition.dart"
ASKED_FIRST = "AppEnv.demoBinary && realtime "


def questions(code):
    code = re.sub(r"\s+", " ", code)
    return [code[: hit.start()].endswith(ASKED_FIRST)
            for hit in re.finditer("is MockRideRealtime", code)]


class DemoOutOfRelease(unittest.TestCase):
    def test_every_question_asks_the_constant_first(self):
        found = {p.name: questions(p.read_text()) for p in LIB.rglob("*.dart")
                 if p.name != CHECK_ONLY}
        self.assertEqual([n for n, q in found.items() if not all(q)], [])
        self.assertGreater(sum(map(len, found.values())), 0)

    def test_the_feed_is_made_behind_the_constant(self):
        code = re.sub(r"\s+", " ", (LIB / "app" / "di.dart").read_text())
        self.assertIn(
            "AppEnv.demoBinary && environment.allowsMockTransport ? MockRideRealtime(", code)

    def test_it_sees_an_open_question(self):
        self.assertEqual(questions("if (realtime is MockRideRealtime) x();"), [False])


if __name__ == "__main__":
    unittest.main()
