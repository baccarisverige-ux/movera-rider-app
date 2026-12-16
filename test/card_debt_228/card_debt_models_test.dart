import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/wallet/data/api_wallet_repository.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/features/wallet/domain/wallet_history.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// P3 step 8 point 2 (contract v0.18.228 `debtWallet`, openapi CardDebt /
/// WalletCardDebt / Wallet.cardDebt / Quote.cardDebt): the card debt models,
/// read tolerantly. An older server sends none of them: absent, never a
/// crash. Before 0.18.228 this file does not build (no card_debt.dart).
Map<String, dynamic> _debt({
  String tripId = 'trp_1',
  int minor = 18000,
  String currency = 'SEK',
  Object? status = 'next_payment',
  Map<String, dynamic> extra = const {},
}) => {
  'tripId': tripId,
  'amount': {'amountMinor': minor, 'currency': currency},
  'status': status,
  'createdAt': '2026-12-10T08:00:00Z',
  'nextRetryAt': null,
  ...extra,
};

Map<String, dynamic> _quote({Object? cardDebt}) => {
  'quoteId': 'qte_228',
  'categoryId': 'economy',
  'total': {'amountMinor': 12900, 'currency': 'SEK'},
  'fareLines': [
    {
      'code': 'base',
      'amount': {'amountMinor': 12900, 'currency': 'SEK'},
    },
  ],
  'expiresAt': DateTime.now()
      .toUtc()
      .add(const Duration(minutes: 5))
      .toIso8601String(),
  'cardDebt': ?cardDebt,
};

void main() {
  group('CardDebt.fromWire', () {
    test('reads every field the contract sends', () {
      final debt = CardDebt.fromWire(
        _debt(
          extra: {
            'tries': 8,
            'maxTries': 8,
            'lastTryAt': '2026-12-15T08:00:00Z',
            'lastResult': 'declined',
            'stopReason': 'max_tries',
            'paymentMethodLast4': '4242',
          },
        ),
      )!;
      expect(debt.tripId, 'trp_1');
      expect(debt.amount, const Money(18000, 'SEK'));
      expect(debt.status, CardDebtStatus.nextPayment);
      expect(debt.createdAt, DateTime.utc(2026, 12, 10, 8));
      expect(debt.tries, 8);
      expect(debt.maxTries, 8);
      expect(debt.lastTryAt, DateTime.utc(2026, 12, 15, 8));
      expect(debt.lastResult, 'declined');
      expect(debt.stopReason, 'max_tries');
      expect(debt.paymentMethodLast4, '4242');
      expect(debt.payable, isTrue);
    });

    test('statuses: open and next_payment can be paid; disputed cannot', () {
      expect(CardDebt.fromWire(_debt(status: 'open'))!.payable, isTrue);
      final disputed = CardDebt.fromWire(_debt(status: 'disputed'))!;
      expect(disputed.status, CardDebtStatus.disputed);
      expect(disputed.payable, isFalse);
      expect(CardDebt.fromWire(_debt(status: 'paid'))!.payable, isFalse);
      expect(CardDebt.fromWire(_debt(status: 'waived'))!.payable, isFalse);
    });

    test(
      'an unknown status, bad money or no trip is left out, never a crash',
      () {
        expect(CardDebt.fromWire(_debt(status: 'frozen')), isNull);
        expect(CardDebt.fromWire(_debt(status: 7)), isNull);
        expect(CardDebt.fromWire(_debt(tripId: '')), isNull);
        expect(CardDebt.fromWire({..._debt(), 'amount': 'x'}), isNull);
        expect(CardDebt.fromWire('junk'), isNull);
        expect(CardDebt.fromWire(null), isNull);
        // Optional fields of an older shape are simply absent.
        final plain = CardDebt.fromWire(_debt())!;
        expect(plain.tries, isNull);
        expect(plain.paymentMethodLast4, isNull);
        // A bad last 4 is dropped, the row is kept.
        expect(
          CardDebt.fromWire(
            _debt(extra: {'paymentMethodLast4': '42a2'}),
          )!.paymentMethodLast4,
          isNull,
        );
      },
    );
  });

  group('WalletCardDebt.fromWire (Wallet.cardDebt)', () {
    test('total + the debts of the asked currency, oldest first as sent', () {
      final card = WalletCardDebt.fromWire({
        'total': {'amountMinor': 25000, 'currency': 'SEK'},
        'debts': [
          _debt(tripId: 'trp_a', minor: 18000),
          _debt(tripId: 'trp_b', minor: 7000, status: 'open'),
          _debt(tripId: 'trp_c', minor: 3000, status: 'disputed'),
          _debt(tripId: 'trp_d', minor: 900, currency: 'EUR'),
          _debt(tripId: 'trp_e', status: 'frozen'),
        ],
      }, currency: 'SEK')!;
      expect(card.total, const Money(25000, 'SEK'));
      expect(card.debts.map((d) => d.tripId), ['trp_a', 'trp_b', 'trp_c']);
      expect(card.payableDebts.map((d) => d.tripId), ['trp_a', 'trp_b']);
    });

    test('absent (older server), junk, or another currency: none', () {
      expect(WalletCardDebt.fromWire(null, currency: 'SEK'), isNull);
      expect(WalletCardDebt.fromWire('x', currency: 'SEK'), isNull);
      expect(
        WalletCardDebt.fromWire({
          'total': {'amountMinor': 900, 'currency': 'EUR'},
          'debts': const [],
        }, currency: 'SEK'),
        isNull,
      );
      final noList = WalletCardDebt.fromWire({
        'total': {'amountMinor': 900, 'currency': 'SEK'},
      }, currency: 'SEK')!;
      expect(noList.debts, isEmpty);
    });

    test('the real balance = the shown balance + the card debt total', () {
      final card = WalletCardDebt.fromWire({
        'total': {'amountMinor': 18000, 'currency': 'SEK'},
        'debts': [_debt()],
      }, currency: 'SEK');
      expect(
        realBalanceOf(const Money(-13000, 'SEK'), card),
        const Money(5000, 'SEK'),
      );
      expect(
        realBalanceOf(const Money(-3500, 'SEK'), null),
        const Money(-3500, 'SEK'),
      );
      // Never added across currencies.
      expect(
        realBalanceOf(const Money(-100, 'EUR'), card),
        const Money(-100, 'EUR'),
      );
    });
  });

  group('ApiWalletRepository.cardDebtOf (GET /wallet)', () {
    test(
      'reads Wallet.cardDebt of the asked currency; an older server has none',
      () {
        final json = {
          'ownerId': 'rdr_1',
          'balance': {'amountMinor': -13000, 'currency': 'SEK'},
          'updatedAt': '2026-12-16T08:00:00Z',
          'cardDebt': {
            'total': {'amountMinor': 18000, 'currency': 'SEK'},
            'debts': [_debt()],
          },
        };
        expect(
          ApiWalletRepository.cardDebtOf(json, 'SEK')!.total,
          const Money(18000, 'SEK'),
        );
        expect(ApiWalletRepository.cardDebtOf(json, 'EUR'), isNull);
        expect(
          ApiWalletRepository.cardDebtOf({...json}..remove('cardDebt'), 'SEK'),
          isNull,
        );
      },
    );
  });

  group('Quote.cardDebt (debtWallet.nextRide)', () {
    test('read in the quote currency, above 0; never in the total', () {
      final quote = ApiQuoteRepository.contractQuoteOf(
        _quote(cardDebt: {'amountMinor': 18000, 'currency': 'SEK'}),
      )!;
      expect(quote.cardDebt, const Money(18000, 'SEK'));
      expect(quote.totalMinor, 12900);
      expect(
        quote.walletDebt,
        isNull,
        reason: 'a card debt is never the fee debt',
      );
    });

    test('absent, zero, junk or another currency: none', () {
      for (final debt in <Object?>[
        null,
        {'amountMinor': 0, 'currency': 'SEK'},
        {'amountMinor': 500, 'currency': 'EUR'},
        'x',
      ]) {
        expect(
          ApiQuoteRepository.contractQuoteOf(_quote(cardDebt: debt))!.cardDebt,
          isNull,
          reason: '$debt',
        );
      }
    });
  });

  test(
    'wallet history: an unknown kind keeps its line with the general label',
    () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(walletEntryLabel('card_debt_paid', l10n), l10n.walletEntryOther);
      // Fable Q3 (contract debtWallet.texts.entryCardDebtPaid, added after this test was first written): with its date.
      L10n.use('en');
      expect(
        walletEntryLabel(
          'card_debt_paid',
          l10n,
          at: DateTime.utc(2026, 12, 10, 12),
        ),
        startsWith('Paid with Movera credit: ride on '),
      );
      expect(walletEntryLabel('some_future_kind', l10n), l10n.walletEntryOther);
    },
  );
}
