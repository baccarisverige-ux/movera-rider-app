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
               if re.search(r'TextInputAction\.(search|send|go)\b', src)]
        self.assertEqual(bad, [])

    def test_autofill_only_for_sms_code(self):
        # Owner 2026-12-04: autofill hints only on the SMS code field.
        bad = [f'{p.relative_to(ROOT)}:{m.group(1)}' for p, src in self._lib()
               for m in re.finditer(r'AutofillHints\.(\w+)', src)
               if m.group(1) != 'oneTimeCode']
        self.assertEqual(bad, [])

    def test_ios_keeps_liquid_glass_keyboard(self):
        # Owner target v2: the iOS 26 glass keyboard; the compatibility key
        # gave the old flat grey keyboard with a tall strip (build 60).
        plist = (ROOT / 'ios/Runner/Info.plist').read_text(encoding='utf-8')
        self.assertNotIn('UIDesignRequiresCompatibility', plist)


if __name__ == '__main__':
    unittest.main()
