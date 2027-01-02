import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/features/auth/domain/phone_country.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/safety/domain/ride_check_questions.dart';
import 'package:movera_rider/features/safety/domain/ride_check_record.dart';
import 'package:movera_rider/features/safety/presentation/emergency_contacts_page.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'literal_scanner.dart';

/// Owner 2026-10-28: no English-only text on screen. Every string literal
/// in lib/ that reads as words must come from the translations (the ARB
/// files), or be one of the values below, each with the reason it is not
/// translated where it is written. The second half checks the stored
/// English values are translated where they are shown.

/// Files that hold data, not app text: the demo server (its texts play the
/// server's), the country list (checked below), zone names (written in
/// English, French and Swedish there), a map style and a web script.
const _dataFiles = {
  // v0.18.192: the contract's default card texts in sv/fr/en (data).
  'lib/core/config/searching_sheet_settings.dart',
  'lib/core/api/in_process_mock_client.dart',
  'lib/core/api/in_process_mock_client_catalog.dart',
  'lib/core/api/in_process_mock_client_pricing.dart',
  'lib/core/api/in_process_mock_client_trips.dart',
  'lib/core/api/safety_mock_api.dart',
  // AIRPORT-TERMINAL v0.18.224: the demo server's airport seed (data).
  'lib/core/api/demo_airports.dart',
  'lib/core/realtime/mock_driver_pool.dart',
  'lib/features/auth/domain/phone_country_list.dart',
  'lib/core/config/rider_zones.dart',
  'lib/shared/styles/reference_map_style.dart',
  'lib/core/web/web_overlay_web.dart',
  // Solar icon SVG path data (licence note, not shown text).
  'lib/features/driver_profile/presentation/card_solar_icons.dart',
  // Home's own drawings (new rider design 2027-01-02): SVG path data only.
  'lib/features/home/presentation/widgets/home_glyphs.dart',
  // The small globe's land, its numbers packed into letters (data, never
  // shown; boss 2026-12-27, web size budget).
  'lib/shared/widgets/small_globe_land.dart',
};

const _allowed = <String, Set<String>>{
  // Owner 2026-12-21: the app font's family name (pubspec.yaml), never shown.
  'never shown; font family name (lib/app/theme/app_font.dart)': {'Inter'},
  // New rider design 2027-01-02: its second family, never shown.
  'never shown; font family name (home_design.dart)': {'Inter Display'},
  // Owner 2026-12-26, the moving pay card: the frame around one part of a
  // drawing (SVG code), never shown.
  'never shown; SVG code of the pay card drawings (pay_card_film.dart)': {
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 803 596"> </svg>',
  },
  // APPLEBAR down-stop shape: an app-logger field, never shown.
  'never shown; home.sheet_down.shape log value (APPLEBAR)': {
    'short (card hidden until full)',
    'whole card, picture - pt',
    'whole card',
  },
  // v0.18.202 step 4d (contract.json#driverNoticeGroups.clientHeader): the
  // X-Movera-Client header value, sent to the server, never shown.
  'never shown; X-Movera-Client header value (v0.18.202)': {
    'MoveraRider/ ( {os == null ? :',
  },
  // v0.18.201 (contract.json#sentryTest): never shown to users; the fixed
  // Sentry test and network-error texts (allow.messages).
  'never shown to users; Sentry test and network errors (v0.18.201)': {
    'Movera Sentry test',
    'Network error: timeout',
    'Network error: connection',
    'Network error: tls',
    'Network error: server',
    'Network error: other',
  },
  // v0.18.196 (contract.json#sentry.allow): never shown to users; Sentry
  // allowlist (fixed safe error texts and OS / browser names).
  'never shown to users; Sentry allowlist (v0.18.196)': {
    'Chrome',
    'Chrome Mobile',
    'Chrome Mobile iOS',
    'Dart',
    'Desktop',
    'Edge',
    'Error',
    'Firefox',
    'Flutter',
    'Huawei',
    'Mac',
    'Mobile Safari',
    'Opera',
    'Pixel',
    'Safari',
    'Samsung',
    'Samsung Internet',
    'Xiaomi',
    'Android',
    'Bad state: No element',
    'Bad state: Stream has already been listened to.',
    'Bad state: Too many elements',
    'Chrome OS',
    'Connection closed before full header was received',
    'Connection refused',
    'Connection reset by peer',
    'Connection timed out',
    'Failed host lookup',
    'Failed to fetch',
    'Linux',
    'Load failed',
    'Mac OS X',
    'Network request failed',
    'NetworkError when attempting to fetch resource.',
    'Null check operator used on a null value',
    'Request timed out',
    'ResizeObserver loop completed with undelivered notifications.',
    'ResizeObserver loop limit exceeded',
    'Software caused connection abort',
    'Unexpected null value.',
    'Windows',
    'setState() called after dispose()',
  },
  // v0.18.189 (contract.json#biometricSignIn.methodNames): Apple's product
  // names, the same in every app language.
  'Apple product names (v0.18.189)': {'Face ID', 'Touch ID'},
  // v0.18.192: the game's brand name, the same in every app language.
  'Movera Race brand (owner 2026-12-22)': {'Movera Race'},
  // Owner 2026-11-23 (games): Stockholm place names in quiz answers, the
  // same in every app language (lib/.../games/quiz_game.dart).
  'Stockholm quiz place names (owner 2026-11-23)': {
    'Södermalm',
    'Kronan',
    'Friends Arena',
    'Vänern',
    'Humlegården',
  },
  // v0.18.155 driver profile: each language in its own language (endonyms,
  // the same in every app language; contract.json#driverProfile.languages).
  'language endonyms (v0.18.155)': {
    'Suomi',
    'Español',
    'Deutsch',
    'Soomaali',
    'Türkçe',
    'Polski',
    'Kurdî',
    'Bosanski',
  },
  'crash catcher, never shown: crash-report messages for the admin '
      '(contract v0.18.158, lib/core/observability/crash_*.dart)': {
    'Isolate error',
    'App ended without a clean exit (last screen )',
    'The screen froze for s (screen )',
  },
  'contract v0.18.57 §79 texts kept in sv, fr and en and picked by the '
      'phone language (lib/core/config/emergency_numbers.dart)': {
    'Ring {label} {number}',
    'Appeler {label} {number}',
    'Call {label} {number}',
    'Nödnummer',
    'Numéro d’urgence',
    'Emergency number',
  },
  'restart diagnostic, never shown: a crash-report message and DOM tag '
      'names (lib/core/*/restart_watch*.dart)': {
    'flutter-view, flt-glass-pane',
    'webgl context lost: last screen , uptime s',
    'unexpected restart (on screen): last screen , , uptime s',
    'unexpected restart (background): last screen , away s, , uptime s',
    's after last beat',
  },
  'names: brands, payment brands, languages in their own name, a place, '
      'the legacy demo profile seed it removes': {
    'Movera',
    'Movera Wallet',
    'Movera XL',
    'Movera Pet',
    'Apple Pay',
    'Google Pay',
    // BQ-V39: the Swedish payment brand (refund choice, Sweden only).
    'Swish',
    'Apple',
    'Google',
    'Visa',
    'Mastercard',
    'Visa, Mastercard',
    // v0.18.229 (appPaymentMethods, P2 K5a): paid-in-the-app brands.
    'Klarna',
    'Revolut Pay',
    'Link',
    'English',
    'Français',
    'Svenska',
    'Solna centrum',
    'Ben Gleason',
  },
  'built-in catalog names, translated where shown (rideNameFor); Premium '
      'is the same word in English, French and Swedish': {
    'Comfort',
    'Premium',
    'Electric',
    'Priority',
    'Van',
    'Wheelchair',
    'Business',
    'Airport',
    'Kids seat',
    'Women driver',
    'Delivery',
  },
  'stored or sent in English, translated where shown (checked below)': {
    'Current location', 'Pickup location', 'Location off, set pickup',
    'Cash', 'Card', 'Wallet', 'Pay the driver in cash',
    'Pay from your balance', 'Pays when the search starts', 'Bags 3+',
    'Bags', 'Pet', 'Baby', 'Child', 'Family', 'Friend', 'Colleague',
    'Other', 'Called 112',
    // Ride notes of the built-in catalog (rideNoteFor).
    'Affordable and convenient rides', 'Newer cars with extra legroom',
    'Premium cars with top-rated drivers', 'More options, less waiting',
    'Cars for larger groups (6 people)', 'Quiet and fossil-free cars',
    'Pet-friendly rides', 'Groups and luggage',
    'Ramp or lift, driver helps on board',
    'Quiet ride, receipt for your company',
    'Fixed price, flight tracked, extra luggage',
    'Child seat already fitted', 'A woman behind the wheel',
    'Send a parcel across town',
    // Cancel reasons (CancellationReason.label, by id).
    'Pickup point is incorrect', 'I chose the wrong ride option',
    'I requested the ride by mistake', 'The wait is taking too long',
    'Destination needs to be changed',
    'Driver/ride details are not suitable', 'Plans changed',
    'Something else',
    // Ride check rows, headings, questions and answers (display…).
    'There was an accident', 'Accident', 'Is anyone hurt?',
    'Is the car in a safe place?', 'Is the other person OK?',
    'Someone is hurt or feels ill', 'Someone hurt', 'Who needs help?',
    'Me', 'The driver', 'Someone else', 'I feel unsafe', 'Unsafe',
    'Are you in danger right now?', 'The car broke down', 'Car problem',
    'Can you continue the trip?', 'I was left at the wrong place',
    'Wrong place', 'The driver asked me to leave the car',
    'Asked to leave', 'I asked the driver to stop', 'Stop',
    'I asked for this route', 'Route', 'Yes', 'No', 'Not sure',
  },
  'never shown: signal texts for the driver and the log': {
    "I'm on the way",
    'Your driver has arrived at the pickup point.',
  },
  'developer text and formats (the UI maps errors to translated words)': {
    'Request failed', 'Bearer', 'it is empty',
    'We accept Visa and Mastercard', 'd MMM yyyy',
    // Release composition refusing a build (transport_composition.dart).
    '" " is not an absolute URL', '" " is not https',
    '" " uses the reserved .invalid placeholder host',
    '" " uses the reserved .example placeholder host',
    'MOVERA_APP_VERSION is missing for the  release build',
    // CSS of the hidden safe-area probe (safe_area_insets_web.dart).
    'env(safe-area-inset-top, 0px) env(safe-area-inset-right, 0px) '
        'env(safe-area-inset-bottom, 0px) env(safe-area-inset-left, 0px)',
  },
};

/// A caught error put on screen as it is (`Text('$e')`, `e.toString()`).
final _rawError = RegExp(
  r'''(?<![\w.])(Text|MoveraToast\.show|SnackBar)\([^;]*(\$\{?(e|error|err|exception)\b(?!\.message)|\b(e|error|err|exception)\.toString\(\))''',
);

/// Labels that are the same word in that language.
const _sameWord = {
  'fr': {'heading Accident'},
};

void main() {
  // The sources, read once as data (like the contract in other tests).
  final sources = <String, String>{
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart') &&
          !file.path.contains('/generated/') &&
          !file.path.endsWith('.g.dart'))
        file.path.replaceAll(r'\', '/'): file.readAsStringSync(),
  };
  final allowed = {for (final group in _allowed.values) ...group};

  test('every word in lib/ comes from the translations', () {
    final found = <String>[
      for (final entry in sources.entries)
        if (!_dataFiles.contains(entry.key))
          for (final literal in englishCandidates(entry.value))
            if (!allowed.contains(_words(literal.text)))
              '${entry.key}:${literal.line}: ${_words(literal.text)}',
    ];
    expect(sources.length, greaterThan(300));
    expect(
      found,
      isEmpty,
      reason:
          'English-only text: move it into lib/l10n/app_*.arb (en, fr, sv) '
          'or, when it is not shown, add it to _allowed with the reason.',
    );
  });

  test('no caught error is shown as it is', () {
    final found = <String>[
      for (final entry in sources.entries)
        for (final (i, line) in entry.value.split('\n').indexed)
          if (_rawError.hasMatch(line)) '${entry.key}:${i + 1}: $line',
    ];
    expect(found, isEmpty);
  });

  test('the scanner finds text and skips code', () {
    String? one(String src) {
      final hits = englishCandidates(src);
      return hits.isEmpty ? null : hits.single.text;
    }

    expect(one("final a = Text('Hello there');"), 'Hello there');
    expect(one("x(label: 'Cash');"), 'Cash');
    expect(one("x(t: 'Hi ' 'you \${name}');"), 'Hi you  ');
    expect(one("x('''Multi\nline text''');"), 'Multi\nline text');
    expect(englishCandidates("a ? 'Yes please' : 'No thanks';"), hasLength(2));
    expect(one("import 'package:a/b.dart';"), isNull);
    expect(one("throw StateError('Not a ride id');"), isNull);
    expect(one("AppLog.warning('ride.failed', extra: {'a': 'b c'});"), isNull);
    expect(one("final m = {'Content-Type': 'application/json'};"), isNull);
    expect(one("switch (v) { 'Cash' => 1, _ => 2 };"), isNull);
    expect(one("if (v == 'Some text') {}"), isNull);
    expect(one("// Text('In a comment')"), isNull);
    expect(one("final k = ValueKey('Save button');"), isNull);
    expect(one("final p = '/api/v1/trips/\$id/cancel';"), isNull);
    expect(one("final f = 'assets/images/car.webp';"), isNull);
    expect(_rawError.hasMatch("Text('\$error')"), isTrue);
    expect(_rawError.hasMatch('Text(e.toString())'), isTrue);
    expect(_rawError.hasMatch('Text(error.message)'), isFalse);
  });

  group('stored English is translated where shown', () {
    tearDown(() => L10n.use('en'));

    for (final code in ['fr', 'sv']) {
      test('$code: country names', () {
        final missing = [
          for (final country in PhoneCountries.all)
            if ((code == 'fr' ? country.fr : country.sv) == null) country.iso,
        ];
        expect(missing, isEmpty);
      });

      test('$code: labels the app keeps in English', () {
        L10n.use('en');
        final inEnglish = _shownLabels();
        L10n.use(code);
        final shown = _shownLabels();
        expect(shown.keys, inEnglish.keys);
        final untranslated = [
          for (final key in shown.keys)
            if (shown[key] == inEnglish[key] &&
                !(_sameWord[code]?.contains(key) ?? false))
              key,
        ];
        expect(untranslated, isEmpty);
      });
    }
  });
}

/// The labels the app stores in English, as [L10n.current] shows them.
Map<String, String> _shownLabels() => {
  for (final v in ['Cash', 'Card', 'Movera Wallet']) v: paymentLabelFor(v),
  for (final v in [
    'Pay the driver in cash',
    'Pay from your balance',
    'Pays when the search starts',
  ])
    v: paymentDetailFor('x', v),
  for (final v in ['Bags', 'Pet', 'Baby', 'Child']) v: RideNotes.labelFor(v),
  for (final v in ['Family', 'Friend', 'Colleague', 'Other'])
    v: relationshipLabel(v),
  for (final v in [
    'Current location',
    'Pickup location',
    'Location off, set pickup',
  ])
    v: L10n.place(v),
  for (final phase in CancelPhase.values)
    for (final reason in CancellationReason.forPhase(phase))
      'cancel ${reason.id}': reason.label,
  for (final row in rideCheckAllRows) ...{
    'row ${row.id.name}': row.displayLabel,
    'heading ${row.followUp.heading}': row.followUp.displayHeading,
    for (final question in row.followUp.questions) ...{
      'question ${question.id}': question.displayText,
      for (final option in question.options)
        'option ${option.id.name}': option.displayLabel,
    },
  },
  "I'm OK": RideCheckAnswer.ok(DateTime(2026)).summary,
  'Called 112': RideCheckAnswer.call112(DateTime(2026)).summary,
  for (final note in const [
    'Affordable and convenient rides',
    'Newer cars with extra legroom',
    'Quiet and fossil-free cars',
    'Send a parcel across town',
  ])
    note: rideNoteFor(note),
  for (final name in const [
    'Comfort',
    'Electric',
    'Priority',
    'Van',
    'Wheelchair',
    'Business',
    'Airport',
    'Kids seat',
    'Women driver',
    'Delivery',
  ])
    'category $name': rideNameFor(name),
  'Driver': const MatchedDriver(id: 'd', firstName: '').displayFirstName,
  'Loading': L10n.current.loaderTitle,
  'Device': L10n.current.sessionDeviceUnknown,
};

/// [text] with its runs of blanks as one space, trimmed.
String _words(String text) => text.trim().replaceAll(RegExp(r'\s+'), ' ');
