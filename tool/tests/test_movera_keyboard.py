"""Owner 2026-12-04: every rider text field uses the one shared keyboard
config (lib/shared/widgets/movera_keyboard.dart), and the iOS 26 glass keyboard
is kept (no Info.plist UIDesignRequiresCompatibility)."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CTOR = re.compile(
    r'(?<![A-Za-z_])(TextField|TextFormField|CupertinoTextField|Pinput)\(')
# pinput 5.0.1 hardcodes autocorrect: false (pinput_state.dart:395) and has
# no autocorrect parameter.
NEEDS = {
    'Pinput': ('keyboardAppearance: MoveraKeyboard.appearance',
               'enableSuggestions: MoveraKeyboard.enableSuggestions'),
}
DEFAULT_NEEDS = ('keyboardAppearance: MoveraKeyboard.appearance',
                 'autocorrect: MoveraKeyboard.autocorrect',
                 'enableSuggestions: MoveraKeyboard.enableSuggestions')


class MoveraKeyboardTest(unittest.TestCase):
    def test_every_field_uses_shared_keyboard(self):
        missing = []
        for path in sorted((ROOT / 'lib').rglob('*.dart')):
            src = path.read_text(encoding='utf-8')
            for m in CTOR.finditer(src):
                nxt = re.sub(r'\s+', ' ', '\n'.join(src[m.end():].split('\n')[:8]))
                needs = NEEDS.get(m.group(1), DEFAULT_NEEDS)
                if not all(k in nxt for k in needs):
                    line = src.count('\n', 0, m.start()) + 1
                    missing.append(f'{path.relative_to(ROOT)}:{line}')
        self.assertEqual(missing, [], 'fields without the shared keyboard')

    def test_shared_config_hides_suggestion_strip(self):
        cfg = (ROOT / 'lib/shared/widgets/movera_keyboard.dart').read_text(
            encoding='utf-8')
        self.assertIn('static const bool autocorrect = false;', cfg)
        self.assertIn('static const bool enableSuggestions = false;', cfg)

    def _lib(self):
        for path in sorted((ROOT / 'lib').rglob('*.dart')):
            yield path, path.read_text(encoding='utf-8')

    def test_done_key_everywhere(self):
        # Owner 2026-12-04: blue done key; no search/send/go key anywhere.
        bad = [f'{p.relative_to(ROOT)}' for p, src in self._lib()
               if re.search(r'TextInputAction\.(search|send|go|next|newline|'
                            r'previous|continueAction)\b', src)]
        self.assertEqual(bad, [])

    def test_every_text_field_sets_input_action(self):
        # Fable step 1: every TextField / TextFormField constructor names
        # textInputAction (the whole constructor, not a few lines).
        missing = []
        for p, src in self._lib():
            for m in re.finditer(
                    r'(?<![A-Za-z_])(TextField|TextFormField)\(', src):
                depth, i = 1, m.end()
                while depth and i < len(src):
                    depth += {'(': 1, ')': -1}.get(src[i], 0)
                    i += 1
                body = src[m.end():i]
                # Only the constructor's own arguments (depth 1).
                top, d = [], 0
                for ch in body:
                    if ch in '([{':
                        d += 1
                    elif ch in ')]}':
                        d -= 1
                    elif d == 0:
                        top.append(ch)
                if not re.search(r'\btextInputAction\s*:', ''.join(top)):
                    line = src.count('\n', 0, m.start()) + 1
                    missing.append(f'{p.relative_to(ROOT)}:{line}')
        self.assertEqual(missing, [])

    def test_autofill_only_for_sms_code(self):
        # Owner 2026-12-04: autofill hints only on the SMS code field.
        bad = [f'{p.relative_to(ROOT)}:{m.group(1)}' for p, src in self._lib()
               for m in re.finditer(r'AutofillHints\.(\w+)', src)
               if m.group(1) != 'oneTimeCode']
        self.assertEqual(bad, [])

    def test_dialog_fields_have_white_underlay(self):
        # Fable D: a dialog with a text field paints white behind the
        # keyboard (KeyboardWhiteUnderlay), so the glass keyboard stays light.
        bad = []
        for p, src in self._lib():
            for m in re.finditer(r'(?<![A-Za-z_])showDialog(<[^>(]*>)?\(', src):
                depth, i = 1, m.end()
                while depth and i < len(src):
                    depth += {'(': 1, ')': -1}.get(src[i], 0)
                    i += 1
                call = src[m.end():i]
                has_field = re.search(
                    r'(?<![A-Za-z_])(TextField|TextFormField|Pinput|'
                    r'customTextfield)\(', call)
                if has_field and 'KeyboardWhiteUnderlay(' not in call:
                    bad.append(f'{p.relative_to(ROOT)}:'
                               f'{src.count(chr(10), 0, m.start()) + 1}')
        self.assertEqual(bad, [])

    def test_numeric_fields_open_the_number_pad(self):
        # Owner 2026-12-04: a field where only numbers are typed opens the
        # number (or phone) pad, never the letters keyboard.
        site = re.compile(
            r'(?<![A-Za-z_])(TextField|TextFormField|Pinput|customTextfield|'
            r'_input|_field|showAccountTextEditor)\(')
        numeric = re.compile(
            r"digitsOnly|'(auth-code|auth-phone-field|contact-code|"
            r"tip-custom-field|add-card-(number|expiry|cvc)|refund-swish-phone|"
            r"refund-clearing|refund-account)'|l10n\.(contactPhone|"
            r"contactNewPhone|contactCode|tipMax|refundSwishPhone|"
            r"refundClearingNumber|refundAccountNumber)\b")
        pad = re.compile(
            r'TextInputType\.(number|phone|numberWithOptions)\b')
        bad, seen = [], set()
        for p, src in self._lib():
            for m in site.finditer(src):
                depth, i = 1, m.end()
                while depth and i < len(src):
                    depth += {'(': 1, ')': -1}.get(src[i], 0)
                    i += 1
                call = src[m.end():i]
                hit = numeric.search(call)
                if not hit:
                    continue
                seen.add(hit.group(0))
                # Add card's _input defaults to the number pad.
                default_pad = m.group(1) == '_input' and 'keyboard:' not in call
                if not (pad.search(call) or default_pad or
                        'keyboardType: keyboard' in call):
                    bad.append(f'{p.relative_to(ROOT)}:'
                               f'{src.count(chr(10), 0, m.start()) + 1}')
        self.assertEqual(bad, [])
        # The check really sees the numeric fields it is about.
        for name in ("'auth-code'", "'tip-custom-field'", "'add-card-cvc'",
                     "'refund-account'", "'contact-code'"):
            self.assertIn(name, seen)

    def test_ios_keeps_liquid_glass_keyboard(self):
        # Owner target v2: the iOS 26 glass keyboard; the compatibility key
        # gave the old flat grey keyboard with a tall strip (build 60).
        plist = (ROOT / 'ios/Runner/Info.plist').read_text(encoding='utf-8')
        self.assertNotIn('UIDesignRequiresCompatibility', plist)


if __name__ == '__main__':
    unittest.main()
