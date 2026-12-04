"""Owner 2026-12-04: every rider text field uses the one shared keyboard
config (lib/shared/widgets/movera_keyboard.dart), and the iOS 26 glass keyboard
is kept (no Info.plist UIDesignRequiresCompatibility)."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CTOR = re.compile(r'(?<![A-Za-z_])(TextField|TextFormField|CupertinoTextField)\(')


class MoveraKeyboardTest(unittest.TestCase):
    def test_every_field_uses_shared_keyboard(self):
        missing = []
        for path in sorted((ROOT / 'lib').rglob('*.dart')):
            src = path.read_text(encoding='utf-8')
            for m in CTOR.finditer(src):
                nxt = re.sub(r'\s+', ' ', '\n'.join(src[m.end():].split('\n')[:8]))
                if not all(k in nxt for k in (
                        'keyboardAppearance: MoveraKeyboard.appearance',
                        'autocorrect: MoveraKeyboard.autocorrect',
                        'enableSuggestions: MoveraKeyboard.enableSuggestions')):
                    line = src.count('\n', 0, m.start()) + 1
                    missing.append(f'{path.relative_to(ROOT)}:{line}')
        self.assertEqual(missing, [], 'fields without the shared keyboard')

    def test_shared_config_hides_suggestion_strip(self):
        cfg = (ROOT / 'lib/shared/widgets/movera_keyboard.dart').read_text(
            encoding='utf-8')
        self.assertIn('static const bool autocorrect = false;', cfg)
        self.assertIn('static const bool enableSuggestions = false;', cfg)

    def test_ios_keeps_liquid_glass_keyboard(self):
        # Owner target v2: the iOS 26 glass keyboard; the compatibility key
        # gave the old flat grey keyboard with a tall strip (build 60).
        plist = (ROOT / 'ios/Runner/Info.plist').read_text(encoding='utf-8')
        self.assertNotIn('UIDesignRequiresCompatibility', plist)


if __name__ == '__main__':
    unittest.main()
