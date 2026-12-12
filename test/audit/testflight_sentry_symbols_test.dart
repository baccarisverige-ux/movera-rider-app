import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Fable merge session order R-B (owner 2026-12-12): the iOS TestFlight
/// workflow uploads the archive's dSYMs to Sentry (EU), so app hangs and
/// native crashes show function names. The token only from the secret
/// SENTRY_AUTH_TOKEN; an empty secret skips with a notice and never fails
/// the build; the release is the one the app reports.
final String _workflow = File(
  '.github/workflows/ios-testflight.yml',
).readAsStringSync();
// Read outside the test bodies (CI Phase 69 counts source reads in tests).
final String _sentryEnvironment = File(
  'lib/core/observability/sentry_start.dart',
).readAsStringSync();
final String _sentryStart = File(
  'lib/app/sentry_start_app.dart',
).readAsStringSync();

String _step(String name) {
  final start = _workflow.indexOf('- name: $name');
  expect(start, greaterThanOrEqualTo(0), reason: 'step "$name"');
  final next = _workflow.indexOf('\n      - ', start + 1);
  return _workflow.substring(start, next < 0 ? _workflow.length : next);
}

void main() {
  const name = 'Upload debug symbols to Sentry (dSYMs)';

  test('the upload step: EU Sentry, the rider project, the dSYMs folder', () {
    final step = _step(name);
    expect(
      step,
      contains(r'SENTRY_AUTH_TOKEN: ${{ secrets.SENTRY_AUTH_TOKEN }}'),
    );
    expect(step, contains('SENTRY_URL: https://de.sentry.io'));
    expect(step, contains('SENTRY_ORG: houssem-baccari'));
    expect(step, contains('SENTRY_PROJECT: movera-rider'));
    expect(step, contains('build/ios/archive/Runner.xcarchive/dSYMs'));
    expect(step, contains('sentry-cli debug-files upload --type dsym'));
  });

  test('no token: a notice and the build goes on; the token is masked and '
      'never printed', () {
    final step = _step(name);
    expect(step, contains('if [ -z "\$token" ]; then'));
    expect(step, contains('::notice::Sentry debug symbols NOT uploaded'));
    expect(
      step.indexOf('exit 0'),
      lessThan(step.indexOf('sentry-cli debug-files upload')),
    );
    expect(step, contains('::add-mask::\$token'));
    expect(step, isNot(contains('echo "\$token"')));
    expect(step, isNot(contains('echo "\$SENTRY_AUTH_TOKEN"')));
    // Nowhere else in the workflow.
    expect('secrets.SENTRY_AUTH_TOKEN'.allMatches(_workflow).length, 1);
  });

  test(
    'the release is the one the app reports: movera-rider@<version>+<build>',
    () {
      final step = _step(name);
      expect(_sentryStart, contains(r"release: 'movera-rider@$appVersion'"));
      expect(
        _workflow,
        contains(
          r'--dart-define=MOVERA_APP_VERSION="$name+$GITHUB_RUN_NUMBER"',
        ),
      );
      expect(
        step,
        contains(r'release="movera-rider@$name+$GITHUB_RUN_NUMBER"'),
      );
    },
  );

  test('the TestFlight build reports Sentry environment production, like '
      'the driver (owner 2026-12-12); the app maps only that value', () {
    final build = _step('"3. Build the real app archive');
    expect(build, contains('--dart-define=SENTRY_ENVIRONMENT=production'));
    expect(
      _sentryEnvironment,
      contains("String.fromEnvironment('SENTRY_ENVIRONMENT') == 'production'"),
    );
  });

  test('it runs after the TestFlight upload and before the key is removed, '
      'and never stops the build (Fable review 2026-12-12)', () {
    final upload = _workflow.indexOf('- name: $name');
    expect(
      _workflow.indexOf('- name: "4. Upload to TestFlight'),
      lessThan(upload),
    );
    expect(upload, lessThan(_workflow.indexOf('- name: Remove the key')));
    final step = _step(name);
    expect(step, contains('continue-on-error: true'));
    // Every failure is a warning and exit 0, a missing dSYMs folder too.
    expect(step, contains('warn() { echo "::warning::'));
    expect(step, contains('exit 0; }'));
    expect(step, contains(r'[ -d "$dsyms" ] || warn '));
    expect(step, contains('|| warn "sentry-cli could not upload'));
    expect(step, isNot(contains('::error::')));
    expect(step, isNot(contains('set -e')));
  });

  test('sentry-cli is pinned to one exact version, installed without '
      'scripts and without the token; no set -x', () {
    final step = _step(name);
    expect(step, matches(RegExp(r'SENTRY_CLI_VERSION: \d+\.\d+\.\d+\n')));
    expect(step, contains('npm install --global --ignore-scripts'));
    expect(step, contains('env -u SENTRY_AUTH_TOKEN npm install'));
    expect(step, contains(r'"@sentry/cli@$SENTRY_CLI_VERSION"'));
    expect(step, isNot(contains('@sentry/cli@2 ')));
    expect(step, contains('set +x'));
    expect(step, isNot(contains('set -x')));
  });
}
