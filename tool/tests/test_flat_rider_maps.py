"""Owner 2026-12-10: every rider map is flat (lib/core/maps/camera_tilt.dart,
riderMapsFlat). The map widget itself enforces the rule, so every map in the
app must be a CustomGoogleMap (lib/shared/widgets/custom_google_map.dart).

This source guard was the Dart test 'every map in the app is a
CustomGoogleMap' in test/maps/flat_rider_maps_test.dart; it reads the source,
so it lives here with the other source guards (CI: "Test integrity" keeps the
Dart tests that read source under 40). The behaviour tests stay in the Dart
file."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WIDGET = 'shared/widgets/custom_google_map.dart'
DIRECT = re.compile(r'(?<![\w.])GoogleMap\(')


class FlatRiderMapsTest(unittest.TestCase):
    def test_every_map_in_the_app_is_a_custom_google_map(self):
        direct, screens = [], []
        for path in sorted((ROOT / 'lib').rglob('*.dart')):
            rel = path.relative_to(ROOT).as_posix()
            if rel.endswith(WIDGET):
                continue
            src = path.read_text(encoding='utf-8')
            if DIRECT.search(src):
                direct.append(rel)
            if 'CustomGoogleMap(' in src:
                screens.append(rel)
        self.assertEqual(direct, [], 'a GoogleMap outside CustomGoogleMap')
        # The screens with a map (Home, pickup, confirm pickup, select ride,
        # finding drivers, waiting/trip, past ride, schedule ride).
        self.assertGreaterEqual(len(screens), 8, screens)


if __name__ == '__main__':
    unittest.main()
