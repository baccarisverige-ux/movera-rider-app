// L-RECEIPT-WALLET-ROW (Fable L 2026-12-23): the wallet row of the receipt
// is checked against the total, like the card and car rows: a wallet part
// bigger than what the ride cost is never named.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';

import '../trip_details/receipt_rows_test.dart' as rows;

ServerReceipt parse(Map<String, dynamic> more) =>
    ServerReceipt.tryParse(rows.receipt(more))!;

void main() {
  test('a wallet part bigger than the total is not named', () {
    final r = parse({'paymentMethod': 'card', 'walletPaid': rows.sek(60000)});
    expect(r.total?.amountMinor, 58900);
    expect(r.walletPart, isNull);
  });

  test('the same on a ride paid in the car', () {
    final r = parse({'paymentMethod': 'cash', 'walletPaid': rows.sek(99900)});
    expect(r.walletPart, isNull);
  });

  test('a wallet part inside the total is named as before', () {
    final r = parse({'paymentMethod': 'cash', 'walletPaid': rows.sek(6000)});
    expect(r.walletPart?.amountMinor, 6000);
  });

  test('the whole total from the wallet on a card ride is still named', () {
    final r = parse({'paymentMethod': 'card', 'walletPaid': rows.sek(58900)});
    expect(r.walletPart?.amountMinor, 58900);
  });
}
