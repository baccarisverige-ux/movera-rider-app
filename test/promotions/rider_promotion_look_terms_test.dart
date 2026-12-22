// PROMOTIONS a4: RiderPromotion (existing model, extended) reads the look
// colours (defaults black / green #347F54), the Home designs and the terms
// (min fare, "one offer per ride") of `GET /promotions/mine`.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/promotions/data/rider_promotion_repository.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';

class _Api implements ApiClient {
  int gets = 0;
  Map<String, dynamic> answer = const {};

  @override
  bool get contractWire => true;

  @override
  Future<Map<String, dynamic>> get(String path) {
    gets++;
    return Future.value(answer);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('look colours, designs and terms are read', () {
    final p = RiderPromotion.fromJson({
      'id': 'p1',
      'title': 'Spring',
      'percentOff': 20,
      'ridesLeft': 3,
      'ridesTotal': 5,
      'look': {'textColour': '#112233', 'priceTagColour': '#AA0000'},
      'designs': [
        {'id': 'd1', 'mediaId': 'm1', 'on': true},
        {'id': 'd2', 'mediaId': 'm2', 'on': false},
        {'mediaId': 'no-id'},
      ],
      'minFareMinor': 5000,
      'oneOfferPerRide': true,
    })!;
    expect(p.textColour, 0xFF112233);
    expect(p.priceTagColour, 0xFFAA0000);
    expect(p.designs.map((d) => d.id), ['d1', 'd2']);
    expect(p.shownDesigns.map((d) => d.mediaId), ['m1']);
    expect(p.minFareMinor, 5000);
  });

  test('a bad colour falls back to the default look', () {
    final p = RiderPromotion.fromJson({
      'id': 'p1',
      'title': 'Spring',
      'percentOff': 20,
      'ridesLeft': 3,
      'look': {'textColour': 'red', 'priceTagColour': 12},
    })!;
    expect(p.textColour, RiderPromotion.defaultTextColour);
    expect(p.priceTagColour, RiderPromotion.defaultPriceTagColour);
    expect(RiderPromotion.defaultPriceTagColour, 0xFF347F54);
    expect(RiderPromotion.defaultTextColour, 0xFF000000);
  });

  test('setting OFF: /promotions/mine is not asked, nothing shown', () async {
    final api = _Api();
    final mine = await RiderPromotionRepository(api).fetchMine(enabled: false);
    expect(mine, isEmpty);
    expect(api.gets, 0);
  });

  test('setting ON: the enrolled promotions are read', () async {
    final api = _Api()
      ..answer = {
        'promotions': [
          {'id': 'p1', 'title': 'Spring', 'percentOff': 20, 'ridesLeft': 3},
          {'id': 'bad'},
        ],
      };
    final mine = await RiderPromotionRepository(api).fetchMine(enabled: true);
    expect(mine.map((p) => p.id), ['p1']);
    expect(api.gets, 1);
  });
}
