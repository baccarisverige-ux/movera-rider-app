"""Payment screens D-2: the brand gate (tool/check_brand_marks.py) allows the
official payment marks only inside lib/features/payments/presentation/
brand_marks/, keeps the old AppAssets marks on the sign-in buttons only, and
passes on this repository."""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tool'))
import check_brand_marks as gate  # noqa: E402


def tree(files: dict) -> Path:
    root = Path(tempfile.mkdtemp())
    for rel, text in files.items():
        p = root / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding='utf-8')
    return root


class BrandGateTest(unittest.TestCase):
    def test_this_repository_passes(self):
        run = subprocess.run([sys.executable, str(ROOT / 'tool/check_brand_marks.py'), str(ROOT)], capture_output=True, text=True)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)

    def test_mark_inside_brand_marks_passes(self):
        root = tree({'lib/features/payments/presentation/brand_marks/brand_mark.dart':
                     "const f = 'lib/features/payments/presentation/brand_marks/files/apple_pay_mark.svg';\n"})
        self.assertEqual(gate.hits(root), [])

    def test_same_mark_anywhere_else_fails(self):
        root = tree({'lib/features/wallet/presentation/x.dart':
                     "const f = 'lib/features/payments/presentation/brand_marks/files/apple_pay_mark.svg';\n",
                     'lib/features/home/y.dart': "SvgPicture.asset('assets/visa_mark.svg');\n"})
        found = gate.hits(root)
        self.assertEqual(len(found), 2, found)

    def test_app_assets_marks_only_on_sign_in(self):
        root = tree({'lib/features/auth/presentation/sign_in.dart': 'Image.asset(AppAssets.google);\n',
                     'lib/features/payments/presentation/p.dart': 'Image.asset(AppAssets.visa);\n'})
        found = gate.hits(root)
        self.assertEqual(len(found), 1, found)
        self.assertIn('lib/features/payments/presentation/p.dart', found[0])

    def test_comments_are_ignored(self):
        root = tree({'lib/a.dart': "// brand_marks/files/apple_pay_mark.svg is the official mark\n"})
        self.assertEqual(gate.hits(root), [])


if __name__ == '__main__':
    unittest.main()
