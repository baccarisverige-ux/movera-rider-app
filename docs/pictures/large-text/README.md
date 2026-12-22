# Large text, rider app main path

Base 9802c0a1. Text 1.0, 2.0 and 3.12 on 320x568, 375x667, 390x844.
Each sheet: rows are phones, columns are text sizes; no suffix is English,
`-fr` French, `-sv` Swedish. The view is the screen as it opens.

`total-split-320-text-3.12.png`: Ride completed, top and two scrolls down.
`sheet-dragged-up.png`: searching 390 at 1.0 and 3.12, on the way 390 at 2.0
and 320 at 3.12, each before and after swipes.

Widget-test pictures with stand-in data, not a real phone. The box before
"4.90" is a star the test fonts lack. Yellow and black stripes are Flutter's
debug mark for "does not fit"; a release build cuts there instead.
The matching test is `test/large_text/large_text_main_path_test.dart`; it is
red on purpose at 2.0 and 3.12 until a repair is decided.
