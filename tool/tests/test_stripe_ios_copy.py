"""Job 15 (owner 2026-12-22, no postal code on Add card): the iPhone part of
flutter_stripe is our copy, packages/stripe_ios = stripe_ios 11.5.0 from
pub.dev with two Swift files changed (no postal code; the form's height;
rider 177: the form is light by itself, also when the phone is dark).
Red when flutter_stripe moves (the copy would silently stay old) or when the
copy differs in any other way. Here and not in Dart: it only reads files, and
CI's Test integrity step limits Dart tests that do.
"""
import hashlib
import pathlib
import re
import subprocess
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
COPY = ROOT / 'packages' / 'stripe_ios'
PUBLISHED = pathlib.Path(__file__).with_name('stripe_ios_11_5_0.sha256')
SOURCE = 'ios/stripe_ios/Sources/stripe_ios'

HEIGHT_IN_VIEW = '''\
        reportHeight()
    }
    
    // Movera (job 15): the height Stripe's form needs now, told to the app
    // when it changes (the postal code row comes and goes with the country,
    // the rows grow with the iPhone's text size). Never the card's contents.
    var onFormHeight: ((CGFloat) -> Void)?
    private var reportedHeight: CGFloat = 0
    
    private func reportHeight() {
        guard let onFormHeight = onFormHeight, let cardForm = cardForm, bounds.width > 0 else {
            return
        }
        let needed = ceil(cardForm.systemLayoutSizeFitting(
            CGSize(width: bounds.width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height)
        guard needed >= 100, needed <= 600, needed != reportedHeight else { return }
        reportedHeight = needed
        onFormHeight(needed)
    }
    
    // Called before the postal code row has come or gone: measured after it.
    func cardFormView(_ form: STPCardFormView, didUpdateSelectedCountry countryCode: String?) {
        DispatchQueue.main.async { [weak self] in self?.reportHeight() }
    }
    
    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        setNeedsLayout()
'''

LIGHT_FORM = '''\
        // Movera (rider 177, owner 2026-12-27): the form is light by itself.
        // setStyles paints it white but Stripe's text, lines and pictures
        // follow the phone: in dark mode one typed white on white.
        _cardForm.overrideUserInterfaceStyle = .light
'''

HEIGHT_IN_FACTORY = '''\
        // Movera (job 15): the height the form needs, on our own channel.
        let heightChannel = FlutterMethodChannel(name: "movera/card_form_height",
                                                 binaryMessenger: messenger)
        cardForm.onFormHeight = { height in
            heightChannel.invokeMethod("height", arguments: Double(height))
        }
'''

# The two changed files: (ours, as published).
CHANGES = {
    f'{SOURCE}/Stripe Sdk/CardFormView.swift': [
        ('@_spi(STP) import StripePaymentsUI\n', ''),
        ('STPCardFormView(billingAddressCollection: .automatic, style: style, '
         'postalCodeRequirement: .upe)', 'STPCardFormView(style: style)'),
        ('UIView, STPCardFormViewDelegate, STPCardFormViewInternalDelegate {',
         'UIView, STPCardFormViewDelegate {'),
        (HEIGHT_IN_VIEW, ''),
        (LIGHT_FORM, ''),
    ],
    f'{SOURCE}/CardFormFactory.swift': [(HEIGHT_IN_FACTORY, '')],
}


class StripeIosCopyTest(unittest.TestCase):
    maxDiff = None

    def test_flutter_stripe_is_still_11_5_0_and_uses_the_copy(self):
        lock = (ROOT / 'pubspec.lock').read_text(encoding='utf-8')

        def entry(name):
            return re.search(rf'\n  {name}:\n(?:    .*\n)+', lock).group(0)

        self.assertIn('version: "11.5.0"', entry('flutter_stripe'))
        self.assertIn('version: "11.5.0"', entry('stripe_ios'))
        self.assertIn('path: "packages/stripe_ios"', entry('stripe_ios'))

    def test_the_copy_is_stripe_ios_11_5_0_with_only_our_change(self):
        published = {
            line[66:]: line[:64]
            for line in PUBLISHED.read_text(encoding='utf-8').splitlines()
        }
        # Every file git would commit (files the tools write are ignored).
        listed = subprocess.run(
            ['git', 'ls-files', '-z', '--cached', '--others',
             '--exclude-standard', '--', '.'],
            cwd=COPY, check=True, capture_output=True,
        ).stdout.decode('utf-8')
        found = {}
        for path in filter(None, listed.split('\0')):
            if not (COPY / path).is_file():
                continue  # deleted: missing in found, so the test is red
            data = (COPY / path).read_bytes()
            if path in CHANGES:
                text = data.decode('utf-8')
                for ours, theirs in CHANGES[path]:
                    self.assertEqual(text.count(ours), 1, ours)
                    text = text.replace(ours, theirs)
                data = text.encode('utf-8')
            found[path] = hashlib.sha256(data).hexdigest()
        self.assertEqual(found, published)

    def test_stripe_ios_is_pinned_to_the_version_that_was_read(self):
        package = COPY / 'ios' / 'stripe_ios' / 'Package.swift'
        self.assertIn('stripe-ios-spm", exact: "24.7.0"',
                      package.read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
