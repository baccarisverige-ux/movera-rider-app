"""Fable merge session order R-B (owner 2026-12-12): the iOS TestFlight
workflow uploads the archive's dSYMs to Sentry (EU), and the TestFlight build
reports Sentry environment production (owner decision, both apps).

A workflow and source guard, so it lives here with the other source guards
(CI "Test Lab tool tests"; the Dart "Test integrity" gate keeps the Dart tests
that read source under 40). Each check takes the workflow text, so
test_each_check_fails_without_its_line can show that removing the line a check
guards makes that check fail."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = (ROOT / '.github/workflows/ios-testflight.yml').read_text(encoding='utf-8')
SENTRY_START_APP = (ROOT / 'lib/app/sentry_start_app.dart').read_text(encoding='utf-8')
SENTRY_START = (ROOT / 'lib/core/observability/sentry_start.dart').read_text(encoding='utf-8')

NAME = 'Upload debug symbols to Sentry (dSYMs)'


def step(workflow, name):
    start = workflow.find('- name: ' + name)
    assert start >= 0, f'step "{name}" not found'
    nxt = workflow.find('\n      - ', start + 1)
    return workflow[start:nxt if nxt >= 0 else len(workflow)]


def check_step(workflow):
    s = step(workflow, NAME)
    for line in (
        'SENTRY_AUTH_TOKEN: ${{ secrets.SENTRY_AUTH_TOKEN }}',
        'SENTRY_URL: https://de.sentry.io',
        'SENTRY_ORG: houssem-baccari',
        'SENTRY_PROJECT: movera-rider',
        'dsyms=build/ios/archive/Runner.xcarchive/dSYMs',
        'sentry-cli debug-files upload --type dsym',
    ):
        assert line in s, line


def check_secret_and_skip(workflow):
    s = step(workflow, NAME)
    assert 'if [ -z "$token" ]; then' in s
    assert '::notice::Sentry debug symbols NOT uploaded' in s
    assert s.index('exit 0') < s.index('sentry-cli debug-files upload')
    assert 'echo "::add-mask::$token"' in s
    assert 'echo "$token"' not in s and 'echo "$SENTRY_AUTH_TOKEN"' not in s
    assert workflow.count('secrets.SENTRY_AUTH_TOKEN') == 1, 'token only in this step'


def check_release(workflow):
    s = step(workflow, NAME)
    assert "release: 'movera-rider@$appVersion'" in SENTRY_START_APP
    assert '--dart-define=MOVERA_APP_VERSION="$name+$GITHUB_RUN_NUMBER"' in workflow
    assert 'release="movera-rider@$name+$GITHUB_RUN_NUMBER"' in s


def check_environment(workflow):
    build = step(workflow, '"3. Build the real app archive')
    assert '--dart-define=SENTRY_ENVIRONMENT=production' in build
    assert "String.fromEnvironment('SENTRY_ENVIRONMENT') == 'production'" in SENTRY_START


def check_position_and_never_fail(workflow):
    upload = workflow.index('- name: ' + NAME)
    assert workflow.index('- name: "4. Upload to TestFlight') < upload
    assert upload < workflow.index('- name: Remove the key')
    s = step(workflow, NAME)
    assert 'continue-on-error: true' in s
    assert 'warn() { echo "::warning::' in s and 'exit 0; }' in s
    assert '[ -d "$dsyms" ] || warn ' in s
    assert '|| warn "sentry-cli could not upload' in s
    assert '::error::' not in s
    assert 'set -e' not in s


def check_pinned_install(workflow):
    s = step(workflow, NAME)
    assert re.search(r'SENTRY_CLI_VERSION: \d+\.\d+\.\d+\n', s), 'one exact version'
    assert 'env -u SENTRY_AUTH_TOKEN npm install --global --ignore-scripts' in s
    assert '"@sentry/cli@$SENTRY_CLI_VERSION"' in s
    assert 'set +x' in s and 'set -x' not in s


# Each check, the step it reads and a line of that step it guards.
BUILD = '"3. Build the real app archive'
GUARDED = [
    (check_step, NAME, '          SENTRY_URL: https://de.sentry.io\n'),
    (check_secret_and_skip, NAME, '          echo "::add-mask::$token"\n'),
    (check_release, NAME, '          release="movera-rider@$name+$GITHUB_RUN_NUMBER"\n'),
    (check_environment, BUILD, '            --dart-define=SENTRY_ENVIRONMENT=production \\\n'),
    (check_position_and_never_fail, NAME, '        continue-on-error: true\n'),
    (check_pinned_install, NAME, '          SENTRY_CLI_VERSION: 2.58.6\n'),
]


def without(workflow, step_name, line):
    """The workflow with [line] taken out of [step_name] only."""
    s = step(workflow, step_name)
    assert line in s, f'{line!r} not in step {step_name!r}'
    return workflow.replace(s, s.replace(line, '', 1), 1)


class TestFlightSentrySymbolsTest(unittest.TestCase):
    def test_the_upload_step_eu_sentry_rider_project_dsyms(self):
        check_step(WORKFLOW)

    def test_no_token_notice_build_goes_on_token_masked(self):
        check_secret_and_skip(WORKFLOW)

    def test_release_is_the_one_the_app_reports(self):
        check_release(WORKFLOW)

    def test_testflight_reports_environment_production(self):
        check_environment(WORKFLOW)

    def test_after_testflight_upload_and_never_stops_the_build(self):
        check_position_and_never_fail(WORKFLOW)

    def test_sentry_cli_pinned_installed_without_scripts_or_token(self):
        check_pinned_install(WORKFLOW)

    def test_each_check_fails_without_its_line(self):
        for check, step_name, line in GUARDED:
            with self.subTest(check=check.__name__):
                check(WORKFLOW)
                with self.assertRaises(AssertionError):
                    check(without(WORKFLOW, step_name, line))


if __name__ == '__main__':
    unittest.main()
