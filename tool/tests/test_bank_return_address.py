"""Proof (Rules plan/REMINDERS.md "OPEN (Apple step)"): an iPhone opens Movera
from the bank's app only when Info.plist registers Movera's own address.
The name is the one contract.json#appPaymentMethods.redirect reserves."""
import json
import plistlib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class BankReturnAddress(unittest.TestCase):
    def setUp(self):
        with open(ROOT / 'ios/Runner/Info.plist', 'rb') as f:
            plist = plistlib.load(f)
        self.schemes = [s for t in plist['CFBundleURLTypes'] for s in t['CFBundleURLSchemes']]

    def test_the_contract_names_the_address(self):
        contract = json.loads((ROOT / 'contracts/contract.json').read_text(encoding='utf-8'))
        self.assertIn('returnURL movera-rider://stripe-redirect', contract['appPaymentMethods']['redirect'])

    def test_google_sign_in_keeps_its_address(self):
        self.assertIn('$(GOOGLE_REVERSED_CLIENT_ID)', self.schemes)

    def test_the_iphone_registers_moveras_own_address(self):
        self.assertIn('movera-rider', self.schemes)


if __name__ == '__main__':
    unittest.main()
