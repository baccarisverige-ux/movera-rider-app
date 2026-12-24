"""Proof (Rules plan/REMINDERS.md "OPEN (Apple step)"): an iPhone opens Movera
from the bank's app only when Info.plist registers Movera's own address.
The name is the one contract.json#appPaymentMethods.redirect reserves."""
import json
import plistlib
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class BankReturnAddress(unittest.TestCase):
    def setUp(self):
        with open(ROOT / 'ios/Runner/Info.plist', 'rb') as f:
            plist = self.plist = plistlib.load(f)
        self.schemes = [s for t in plist['CFBundleURLTypes'] for s in t['CFBundleURLSchemes']]

    def test_the_contract_names_the_address(self):
        contract = json.loads((ROOT / 'contracts/contract.json').read_text(encoding='utf-8'))
        self.assertIn('returnURL movera-rider://stripe-redirect', contract['appPaymentMethods']['redirect'])

    def test_google_sign_in_keeps_its_address(self):
        self.assertIn('$(GOOGLE_REVERSED_CLIENT_ID)', self.schemes)

    def test_the_iphone_registers_moveras_own_address(self):
        self.assertIn('movera-rider', self.schemes)

    def test_flutter_does_not_open_the_address_as_a_page(self):
        # Missing = on: an address nobody waits for would be an error page.
        self.assertIs(self.plist.get('FlutterDeepLinkingEnabled'), False)

    def test_stripe_is_set_up_in_one_place_only(self):
        # Anywhere else the way back from the bank app could be forgotten.
        setup = re.compile(r'\bapplySettings\s*\(|\bStripe\s*\.\s*(?:publishableKey|merchantIdentifier|urlScheme)\s*=(?!=)')
        places = {p.relative_to(ROOT).as_posix() for p in (ROOT / 'lib').rglob('*.dart')
                  if setup.search(p.read_text(encoding='utf-8'))}
        self.assertEqual(places, {'lib/features/payments/data/stripe_settings.dart'})

    def test_android_keeps_stripes_own_way_back(self):
        # Point 25 (H2 #9): on Android Stripe's library brings the rider back
        # from Klarna or Revolut by its own address (stripe_android 11.5
        # Mappers.mapToReturnURL is used only with setReturnUrlSchemeOnAndroid);
        # turned on, movera-rider://safepay would need an intent filter the
        # AndroidManifest does not have, and the rider would be left in the
        # bank's page.
        turned_on = re.compile(r'setReturnUrlSchemeOnAndroid\s*[:=]\s*true')
        places = {p.relative_to(ROOT).as_posix() for p in (ROOT / 'lib').rglob('*.dart')
                  if turned_on.search(p.read_text(encoding='utf-8'))}
        manifest = (ROOT / 'android/app/src/main/AndroidManifest.xml').read_text(encoding='utf-8')
        if places:
            self.assertIn('android:scheme="movera-rider"', manifest, f'{sorted(places)} needs the scheme')
        self.assertEqual(places, set())

if __name__ == '__main__':
    unittest.main()
