# Payment brand marks (payment screens D-2)

Owner rule (2026-12-16): a payment brand's mark is used only as downloaded
from that brand's OFFICIAL page, never drawn by us and never taken from
another source. Each file here names its source, the day it was downloaded
and the terms it is used under. The CI brand gate allows these marks only
inside this folder.

| File | Brand | Source (official page) | Downloaded | Terms |
|---|---|---|---|---|
| files/apple_pay_mark.svg | Apple Pay | https://developer.apple.com/apple-pay/marketing/ — "Apple-Pay-Mark.zip", file `Apple Pay Mark/SVG/Apple_Pay_Mark_RGB_041619.svg` (unchanged) | 2026-12-17 | Apple Pay Marketing Guidelines (developer.apple.com/apple-pay/marketing/): use the mark as supplied, unaltered, only to show that Apple Pay is accepted. |

Waiting for the official files (their hosts are not reachable from the build
container yet; Fable P2 ruling 2026-12-17): Google Pay
(developers.google.com/pay brand guidelines), Visa (Visa brand mark),
Mastercard (Mastercard brand center). Until then their tiles show the name as
text, as the app does today. To add one: put the official file in `files/`,
add its line to `brandMarkFiles` in `brand_mark.dart` and a row above.
