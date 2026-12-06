"""Guest booking R5 (owner 2026-12-06, Option 1): "Choose from contacts" uses
the phone's own picker; the app asks for NO contacts permission on Android
or iOS, and reads only the picked contact's name."""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


class ContactPickerNoPermission(unittest.TestCase):
    def test_android_manifest_has_no_contacts_permission(self):
        manifest = (ROOT / "android/app/src/main/AndroidManifest.xml").read_text()
        self.assertNotIn("READ_CONTACTS", manifest)
        self.assertNotIn("WRITE_CONTACTS", manifest)

    def test_android_picks_one_contact_and_reads_only_its_name(self):
        kotlin = (
            ROOT / "android/app/src/main/kotlin/com/movera/rider/ContactNamePicker.kt"
        ).read_text()
        self.assertIn("Intent.ACTION_PICK", kotlin)
        self.assertIn("ContactsContract.Contacts.CONTENT_URI", kotlin)
        self.assertIn("arrayOf(ContactsContract.Contacts.DISPLAY_NAME)", kotlin)
        self.assertNotIn("Phone.NUMBER", kotlin)

    def test_ios_has_no_contacts_usage_text_and_uses_the_system_picker(self):
        plist = (ROOT / "ios/Runner/Info.plist").read_text()
        self.assertNotIn("NSContactsUsageDescription", plist)
        swift = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        self.assertIn("CNContactPickerViewController", swift)
        self.assertNotIn("requestAccess", swift)
        self.assertNotIn("CNContactStore", swift)


if __name__ == "__main__":
    unittest.main()
