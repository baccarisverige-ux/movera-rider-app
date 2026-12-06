"""Fable G2 (2026-12-06): a contact picker closed without its callback
(iOS swipe-down with no contactPickerDidCancel, an Android activity result
that never comes back) must not leave "pending" set for ever. A new pick
first finishes the old pending one with null, on both platforms; a new pick
is never answered with null only because an old one is pending."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


class ContactPickerStalePending(unittest.TestCase):
    def test_ios_new_pick_finishes_the_old_pending_with_nil(self):
        swift = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        body = swift[swift.index("private func pick("):]
        body = body[: body.index("func contactPicker(")]
        self.assertNotIn("guard pending == nil", body)
        finish = body.index("pending?(nil)")
        self.assertLess(finish, body.index("pending = result"))

    def test_android_new_pick_finishes_the_old_pending_with_null(self):
        kotlin = (
            ROOT / "android/app/src/main/kotlin/com/movera/rider/ContactNamePicker.kt"
        ).read_text()
        body = kotlin[kotlin.index("fun register("): kotlin.index("fun onResult(")]
        self.assertIsNone(
            re.search(r"if \(pending != null\) return@setMethodCallHandler", body)
        )
        finish = body.index("pending?.success(null)")
        self.assertLess(finish, body.index("pending = result"))


if __name__ == "__main__":
    unittest.main()
