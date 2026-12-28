#!/usr/bin/env python3
"""Audit Phase 7: size budget for a Flutter web release build.

Usage: python3 tool/check_web_budget.py build/web --main-raw BYTES --main-gzip BYTES

Fails when main.dart.js (the Dart program every visit downloads before the
first frame) grows past its budget. The budgets in the CI workflow are the
Phase 7 baseline plus about 10 %; raise them on purpose, in the same change
that needs the bytes, never to make a red build green.

Raised on purpose 2026-11-22. Reason: launch build: 11 launch sets merged
(SMS sign-in, account deletion, Stripe fee sheet, change the ride, live
location, load cuts, SOS by press time, admin sign-out, booked-ride screens,
minimum app version, real-app address). Rule used (the driver app's,
tool/web_budget.json there): the largest main.dart.js measured over the
builds CI checks + 2 %, rounded up to the next KiB.
  Old budget (Phase 7 baseline + about 10 %): raw 6,500,000, gzip 1,850,000.
  Measured 2026-11-22 (raw / gzip -9):
    ci.yml production build            6,502,531 / 1,852,212
    publish-web-live.yml live  (/live/) 6,502,615 / 1,852,265
    publish-web-live.yml real  (/app/)  6,502,620 / 1,852,269
  (main before the launch sets, same real-app flags: 6,436,525 / 1,834,058.)
  New budget: raw 6,633,472, gzip 1,890,304 (ci.yml and publish-web-live.yml).

Raised on purpose 2026-11-24 (same rule). Reason: rider redesign 2026-11-23
(search radar, pickup edit, raise card R2, games, driver card B2, arrived
popup C1, driver profile P1v2, chat v2) + driver profile v0.18.155.
  Measured 2026-11-24, ci.yml production build: 6,635,903 / 1,892,001
  (2,431 / 1,697 bytes over the old budget).
  New budget: raw 6,769,664, gzip 1,930,240 (ci.yml and publish-web-live.yml).

Raised on purpose 2026-11-30 (same rule). Reason: contract 0.18.191 (owner
2026-11-30 "Yes, build"): the floating upgrade popup, its sound, the Adjust
pickup box and the upgrade card on every cancel sheet.
  Measured 2026-11-30, ci.yml production build: 6,756,156 / 1,930,616
  (376 gzip bytes over the old budget).
  New budget: raw 6,891,520, gzip 1,970,176 (ci.yml and publish-web-live.yml).

Raised on purpose 2026-12-11 (same rule). Reason: the TestFlight 96-108 set
(owner 2026-12-10/11, PR #783): map cars seen from above that move like real
cars (car_motion, car_fleet), the Choose a ride redesign, the Ride help
screen, the expandable ride cards, the Personal | Business switch.
  Measured 2026-12-11, ci.yml production build: 6,945,604 / 1,992,194
  (54,084 / 22,018 bytes over the old budget).
  New budget: raw 7,085,056, gzip 2,032,640 (ci.yml and publish-web-live.yml).

Raised on purpose 2026-12-17 (same rule). Reason: payment screens D-2 / D-3
(rider PRs #814 / #816): the Payment screens and the Add payment method /
Add card texts in en / sv / fr (the Add pages and Stripe's card call are a
deferred part, loaded on first use).
  Old budget: raw 7,085,056, gzip 2,032,640.
  Measured 2026-12-17, ci.yml production build: 7,102,322 / 2,038,529
  (17,266 / 5,889 bytes over the old budget).
  New budget: raw 7,244,800, gzip 2,079,744 (ci.yml and publish-web-live.yml).
  Whoever merges after this re-measures (other open rider PRs add bytes).

Raised on purpose 2026-12-27, gzip only. Reason: owner-approved banner
words en/fr/sv, 27 Dec (the menu banner's words as real text in each
language, rider claude/a2-rider-design).
  Old budget: raw 7,244,800, gzip 2,079,744.
  Measured 2026-12-27, ci.yml production build: 7,072,134 / 2,079,913
  (169 gzip bytes over; raw under).
  New budget: raw 7,244,800 (unchanged), gzip 2,079,936 (169 rounded up to
  the next 64 = +192) (ci.yml and publish-web-live.yml).

Raised on purpose 2026-12-27, gzip only. Reason: join of T14 + T11 banner
words, 27 Dec (rider claude/a2-rider-tf: the T14 lighter tints and the
banner words together).
  Old budget: raw 7,244,800, gzip 2,079,936.
  Measured 2026-12-27, ci.yml production build (CI run 52101250188):
  7,072,119 / 2,079,993 (57 gzip bytes over; raw under).
  New budget: raw 7,244,800 (unchanged), gzip 2,080,000 (57 rounded up to
  the next 64 = +64) (ci.yml and publish-web-live.yml).
"""
import argparse
import gzip
import pathlib
import sys


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("build_dir")
    parser.add_argument("--main-raw", type=int, required=True)
    parser.add_argument("--main-gzip", type=int, required=True)
    args = parser.parse_args()
    main_js = pathlib.Path(args.build_dir) / "main.dart.js"
    if not main_js.is_file():
        print(f"missing {main_js}", file=sys.stderr)
        return 1
    data = main_js.read_bytes()
    raw = len(data)
    packed = len(gzip.compress(data, compresslevel=9))
    print(f"main.dart.js: {raw:,} bytes (budget {args.main_raw:,}), gzip -9 {packed:,} bytes (budget {args.main_gzip:,})")
    failed = False
    if raw > args.main_raw:
        print(f"::error::main.dart.js is {raw - args.main_raw:,} bytes over its raw budget", file=sys.stderr)
        failed = True
    if packed > args.main_gzip:
        print(f"::error::main.dart.js is {packed - args.main_gzip:,} bytes over its gzip budget", file=sys.stderr)
        failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
