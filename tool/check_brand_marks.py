#!/usr/bin/env python3
"""Brand gate (owner branding rule, live clean-up H7; payment screens D-2).

Other companies' marks may appear only:
- the old AppAssets Visa/Mastercard/Google/Apple marks: on the sign-in buttons
  (lib/.../auth/ only), as before;
- the official payment brand marks: only inside
  lib/features/payments/presentation/brand_marks/ (files + README with source,
  date and terms). No other Dart file names a brand_marks file or loads it.

usage: python3 tool/check_brand_marks.py [root]   (exit 1 on a hit)
"""
import re
import sys
from pathlib import Path

BRAND_MARKS = 'lib/features/payments/presentation/brand_marks/'
APP_ASSETS = re.compile(r'AppAssets\.(visa|mastercard|google|apple)\b')
MARK_FILE = re.compile(r'brand_marks/files|_mark\.(svg|png)\b')


def hits(root: Path) -> list[str]:
    out = []
    lib = root / 'lib'
    for path in sorted(lib.rglob('*.dart')):
        rel = path.relative_to(root).as_posix()
        for no, line in enumerate(path.read_text(encoding='utf-8').splitlines(), 1):
            code = line.split('//', 1)[0]
            if APP_ASSETS.search(code) and '/auth/' not in rel:
                out.append(f'{rel}:{no}: AppAssets brand mark outside sign-in: {line.strip()}')
            if MARK_FILE.search(code) and not rel.startswith(BRAND_MARKS):
                out.append(f'{rel}:{no}: payment brand mark file used outside {BRAND_MARKS}: {line.strip()}')
    return out


def main() -> int:
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
    found = hits(root)
    for h in found:
        print(f'::error::{h}')
    if found:
        print('Brand marks (Visa/Mastercard/Google/Apple) are allowed only on the sign-in buttons, '
              f'and the official payment marks only inside {BRAND_MARKS}.')
        return 1
    print('brand gate: ok')
    return 0


if __name__ == '__main__':
    sys.exit(main())
