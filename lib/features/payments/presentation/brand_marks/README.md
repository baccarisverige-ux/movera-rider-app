# Payment brand marks (payment screens D-2)

Owner rule (2026-12-16): a payment brand's mark is used only as downloaded
from that brand's OFFICIAL page, never drawn by us and never taken from
another source. Each file here names its source, the day it was downloaded
and the terms it is used under. The CI brand gate allows these marks only
inside this folder.

| File | Brand | Source (official page) | Downloaded | Terms |
|---|---|---|---|---|
| files/apple_pay_mark.svg | Apple Pay | https://developer.apple.com/apple-pay/marketing/ — "Apple-Pay-Mark.zip", file `Apple Pay Mark/SVG/Apple_Pay_Mark_RGB_041619.svg` (unchanged) | 2026-12-17 | Apple Pay Marketing Guidelines (developer.apple.com/apple-pay/marketing/): use the mark as supplied, unaltered, only to show that Apple Pay is accepted. |
| files/google_pay_mark.svg | Google Pay | https://developers.google.com/pay/api/android/guides/brand-guidelines — "Google-Pay-Acceptance.zip" (developers.google.com/static/pay/api/download-assets/), file `Google Pay Mark/google-pay-mark_800.svg` (unchanged, sha256 9ddde73a…) | 2026-12-17 | Google Pay brand guidelines: clear space at least half the height of the super G on all sides; do not change the colour or weight of the mark's outline or alter the mark in any way. |
| files/powered_by_stripe_black.svg | Stripe ("Powered by Stripe" badge) | https://stripe.com/newsroom/brand-assets — "Powered_by_Stripe-badge.zip" (assets.stripeassets.com), file `Powered by Stripe/Powered by Stripe - black.svg` (unchanged, sha256 e434f84a…) | 2026-12-17 | Stripe Marks Usage Agreement; the badge is for businesses that use Stripe, on their checkout pages. |

Waiting for the official files (2026-12-17: brand.visa.com is refused by the
build container's network; www.mastercard.com/brandcenter answers HTTP 403 to
it): Visa (Visa brand mark), Mastercard (Mastercard brand center). Until then their tiles show the name as
text, as the app does today. To add one: put the official file in `files/`,
add its line to `brandMarkFiles` in `brand_mark.dart` and a row above.
