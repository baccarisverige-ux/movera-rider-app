"""Owner 2026-12-06 ("Hide it"): the Apple Writing Tools bar (Proofread /
Rewrite) above the iPhone keyboard is hidden. AppDelegate gives Flutter's
text input view a writingToolsBehavior getter that returns .none, only on
iOS 18+, found by class name, with no force-unwrap (no crash if missing).
Static check only: NOT CHECKED on a phone."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


class HideWritingTools(unittest.TestCase):
    def setUp(self):
        swift = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        self.assertIn("enum MoveraWritingTools", swift)
        self.swift = swift
        body = swift[swift.index("enum MoveraWritingTools"):]
        self.body = body[: body.index("\n}\n") + 3]

    def test_hide_is_called_at_launch(self):
        launch = self.swift[self.swift.index("didFinishLaunchingWithOptions"):]
        launch = launch[: launch.index("super.application(")]
        self.assertIn("MoveraWritingTools.hide()", launch)

    def test_override_returns_none(self):
        self.assertIn('NSSelectorFromString("writingToolsBehavior")', self.body)
        self.assertIn("UIWritingToolsBehavior.none", self.body)
        self.assertIn("class_addMethod(", self.body)

    def test_guarded_by_ios_18(self):
        guard = self.body.index("#available(iOS 18.0, *)")
        self.assertLess(guard, self.body.index("class_addMethod("))

    def test_targets_flutter_text_input_class_by_name(self):
        self.assertIn('NSClassFromString("FlutterTextInputView")', self.body)
        self.assertRegex(self.body, r"guard let cls = NSClassFromString")

    def test_never_force_unwraps(self):
        code = "\n".join(l.split("//")[0] for l in self.body.splitlines())
        self.assertIsNone(re.search(r"[\w)\]]!(?!=)", code))
        self.assertNotIn("as!", code)
        self.assertNotIn("try!", code)


if __name__ == "__main__":
    unittest.main()
