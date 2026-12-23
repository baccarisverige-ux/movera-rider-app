"""L-BUTTON-HEIGHT-54 (rider): a button held at a fixed height cuts its label at the largest text.

The guard of test/plan_proofs/button_height_54_test.dart, moved here because it reads lib/ (ci.yml allows fewer than 40
Flutter tests that read source). Same pattern: `SizedBox(height: N, child: <a button>)`, a width may stand beside it.
"""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
FIXED = re.compile(
    r"SizedBox\(\s*(?:key:[^,]+,\s*)?(?:width:[^,]+,\s*)?height:\s*[\d.]+\s*,"
    r"\s*(?:width:[^,]+,\s*)?child:\s*\w*Button\b"
)


def fixed_buttons(text):
    return [text.count("\n", 0, m.start()) + 1 for m in FIXED.finditer(text)]


class ButtonFixedHeightTest(unittest.TestCase):
    def test_the_pattern_finds_a_fixed_button(self):
        self.assertEqual(fixed_buttons("a\nSizedBox(\n  width: double.infinity,\n  height: 54,\n  child: FilledButton("), [2])
        self.assertEqual(fixed_buttons("SizedBox(height: 48, child: TextButton.icon("), [1])
        self.assertEqual(fixed_buttons("SizedBox(height: 48, child: Text("), [])

    def test_no_rider_button_stands_in_a_box_with_a_fixed_height(self):
        files = sorted((ROOT / "lib").rglob("*.dart"))
        self.assertGreater(len(files), 100)
        found = [f"{f.relative_to(ROOT)}:{n}" for f in files for n in fixed_buttons(f.read_text(encoding="utf-8"))]
        self.assertEqual(found, [])


if __name__ == "__main__":
    unittest.main()
