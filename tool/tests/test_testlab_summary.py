import contextlib
import io
import json
import os
import pathlib
import re
import sys
import tempfile
import unittest
import unittest.mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))

import testlab_summary  # noqa: E402

# Made-up values in the shape of a phone number and a code (not real ones).
FAKE_PHONE = '+46000000000'
FAKE_CODE = '0000'
# Made-up, digits in a non-trivial order so a wrong digit order is caught
# (national part starts with 0: no real Swedish number looks like this).
FAKE_SPELLED = '+46000097531'
FAKE_SPELLED_CODE = '9876'
# Made-up rider number (national part starts with 0: not a real one).
FAKE_RIDER = '+46000086420'


class TestlabSummaryTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self.tmp.name)
        device = self.root / 'driver-device' / 'oriole-33-en_US-portrait'
        device.mkdir(parents=True)
        self.logcat = device / 'logcat'
        self.logcat.write_text('\n'.join([
            'I MoveraTL: run-time values handed to the test: 3',
            'I flutter : MOVERA-TL CHECK SIGN-IN PASS test driver reaches Home: Home is open',
            'I flutter : MOVERA-TL CHECK G24 FAIL position sends are taken: sends=0',
            'E AndroidRuntime: FATAL EXCEPTION: main',
            'E AndroidRuntime: java.lang.SecurityException: Neither user nor current process has android.permission.WAKE_LOCK.',
            'I am_instrument: -e movera_tl_phone %s -e movera_tl_code %s' % (FAKE_PHONE, FAKE_CODE),
        ]) + '\n')
        (device / 'test_result_1.xml').write_text(
            '<testsuite><testcase name="staging device checks"><failure>x</failure></testcase></testsuite>')
        self.shot = device / 'shot.png'
        self.shot.write_bytes(b'\x89PNG\0\0no values here')

    def tearDown(self):
        self.tmp.cleanup()

    def test_scrub_removes_values_from_text_files_only(self):
        changed = testlab_summary.scrub(str(self.root), [FAKE_PHONE, FAKE_CODE, '', '12'])
        self.assertEqual(changed, 1)
        text = self.logcat.read_text()
        self.assertNotIn(FAKE_PHONE, text)
        self.assertNotIn(FAKE_CODE, text)
        self.assertIn('[REDACTED]', text)

    def test_scrub_masks_spaced_dashed_and_bracketed_spellings(self):
        spellings = [
            '+46 00 009 75 31',      # as the app shows it (displayPhoneNumber)
            '000-009 75 31',         # Swedish dashed habit
            '000-0097531',
            '00 009 75 31',
            '+46-00-009-75-31',
            '+46 (0)00 009 75 31',
            '(000) 009-75-31',
            '0046000097531',
            '46000097531',
            '000097531',
        ]
        self.logcat.write_text(''.join(
            'E flutter : Exception: phone %s rejected, code %s\n' % (x, FAKE_SPELLED_CODE)
            for x in spellings))
        rc, message = testlab_summary.scrub_or_fail(
            str(self.root), testlab_summary.secret_values(FAKE_SPELLED, FAKE_SPELLED_CODE))
        self.assertEqual(rc, 0, message)
        text = self.logcat.read_text()
        digits_only = ''.join(c for c in text if c.isdigit())
        self.assertNotIn('97531', digits_only)
        self.assertNotIn(FAKE_SPELLED_CODE, text)
        self.assertEqual(text.count('[REDACTED]'), 2 * len(spellings))
        self.assertNotIn(FAKE_SPELLED, message)

    def test_display_forms_cover_the_app_display_and_national_forms(self):
        forms = testlab_summary.display_forms(FAKE_SPELLED)
        for f in ('+46000097531', '46000097531', '000097531', '0000097531',
                  '+46 00 009 75 31', '000 009 75 31', '000-009 75 31', '00-009-75-31'):
            self.assertIn(f, forms)

    def test_scrub_fails_safe_when_the_value_list_is_empty(self):
        for secrets in ([], [''], ['  ', '12']):
            rc, message = testlab_summary.scrub_or_fail(str(self.root), secrets)
            self.assertEqual(rc, 1)
            self.assertIn('no values to scrub', message)
        env = dict(os.environ)
        env.pop('TL_SCRUB', None)
        with unittest.mock.patch.dict(os.environ, env, clear=True), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(testlab_summary.main(['x', 'scrub', str(self.root)]), 1)

    def test_scrub_fails_safe_and_deletes_results_when_a_value_is_left(self):
        # A binary file is not rewritten; a value inside it must stop the upload.
        self.shot.write_bytes(b'\x89PNG\0\0' + FAKE_PHONE.encode())
        rc, message = testlab_summary.scrub_or_fail(str(self.root), [FAKE_PHONE, FAKE_CODE])
        self.assertEqual(rc, 1)
        self.assertIn('deleted', message)
        self.assertNotIn(FAKE_PHONE, message)
        self.assertFalse(self.root.exists())

    def test_scrub_rescan_finds_spaced_value_in_binary(self):
        self.shot.write_bytes(b'\x89PNG\0\0+46 00 009 75 31')
        rc, _ = testlab_summary.scrub_or_fail(str(self.root), [FAKE_SPELLED, FAKE_SPELLED_CODE])
        self.assertEqual(rc, 1)
        self.assertFalse(self.root.exists())

    def _driver(self, numbers, code=FAKE_SPELLED_CODE):
        out = tempfile.TemporaryDirectory()
        self.addCleanup(out.cleanup)
        buf = io.StringIO()
        env = {'TL_NUMBERS': numbers, 'TL_CODE': code}
        with contextlib.redirect_stdout(buf):
            rc = testlab_summary.write_driver(out.name, env)
        return rc, buf.getvalue(), pathlib.Path(out.name)

    def test_driver_prefers_se_d38_and_accepts_any_paste(self):
        doc = json.dumps({'browser': {'SE': {'driver': FAKE_PHONE}},
                          'se': {'d38': '+46 00-009 75 31'}})
        for pasted in (doc, 'MOVERA_TEST_NUMBERS=' + doc, 'OTHER_NAME=' + doc,
                       "'" + doc + "'", json.dumps(doc)[1:-1]):
            rc, printed, out = self._driver(pasted)
            self.assertEqual(rc, 0, printed)
            self.assertEqual((out / 'phone').read_text(), FAKE_SPELLED)
            self.assertEqual((out / 'code').read_text(), FAKE_SPELLED_CODE)
            self.assertIn('se.d38', printed)
            scrub = (out / 'scrub').read_text().splitlines()
            self.assertIn('+46 00 009 75 31', scrub)
            self.assertIn(FAKE_SPELLED_CODE, scrub)
            masked = [l[len('::add-mask::'):] for l in printed.splitlines() if l.startswith('::add-mask::')]
            self.assertEqual(sorted(masked), sorted(scrub))
            # Nothing but mask lines may carry a value.
            for line in printed.splitlines():
                if not line.startswith('::add-mask::'):
                    self.assertNotIn('97531', line.replace(' ', '').replace('-', ''))
                    self.assertNotIn(FAKE_SPELLED_CODE, line)

    def test_driver_falls_back_to_browser_driver(self):
        rc, printed, out = self._driver(json.dumps({'browser': {'SE': {'driver': '+46 00 009 75 31'}}}))
        self.assertEqual(rc, 0, printed)
        self.assertEqual((out / 'phone').read_text(), FAKE_SPELLED)
        self.assertIn('browser.SE.driver', printed)

    def test_driver_rejects_bad_number_or_code_without_printing_them(self):
        cases = [
            (json.dumps({'se': {'d38': '+46 12'}}), FAKE_SPELLED_CODE, 'not a phone number'),
            (json.dumps({'se': {'d38': FAKE_SPELLED}}), '98~7=6', 'not 4-8 digits'),
            (json.dumps({'se': {'d38': FAKE_SPELLED}}), '12', 'not 4-8 digits'),
            (json.dumps({'se': {}}), FAKE_SPELLED_CODE, 'no se.d38'),
            ('not json ' + FAKE_SPELLED, FAKE_SPELLED_CODE, 'is not JSON'),
        ]
        for numbers, code, why in cases:
            rc, printed, out = self._driver(numbers, code)
            self.assertEqual(rc, 1)
            self.assertIn(why, printed)
            self.assertNotIn('::add-mask::', printed)
            self.assertNotIn('97531', printed)
            self.assertNotIn('98~7', printed)
            self.assertFalse((out / 'phone').exists())

    def test_normalise_number_spellings(self):
        for x in ('+46 00 009 75 31', '+46-00-009-75-31', '+46 (0)00 009 75 31', '0046000097531'):
            self.assertEqual(testlab_summary.normalise_number(x), FAKE_SPELLED)

    def test_summary_reads_logcat_checks_crashes_and_junit(self):
        text = testlab_summary.summary_text(str(self.root))
        self.assertIn('| SIGN-IN  | PASS |', text)
        self.assertIn('| G24  | FAIL |', text)
        self.assertIn('SecurityException', text)
        self.assertIn('failures=1', text)
        self.assertNotIn('MOVERA-TL CHECK', text.split('Crash / error lines')[1])

    def test_fail_rows_keep_the_missed_key_and_more_detail(self):
        (self.root / 'driver-device' / 'oriole-33-en_US-portrait' / 'summary.json').write_text(json.dumps([
            {'id': 'ARRIVE', 'title': 'at the pickup', 'outcome': 'fail',
             'detail': 'MISSED: "active-ride-arrived-button" not tappable -- ' + 'x' * 600 + 'END'},
            {'id': 'G24', 'title': 'sends', 'outcome': 'pass', 'detail': 'y' * 600 + 'END'},
        ]))
        text = testlab_summary.summary_text(str(self.root))
        self.assertIn('MISSED: "active-ride-arrived-button" not tappable -- ', text)
        self.assertIn('x' * 600 + 'END', text)
        self.assertNotIn('y' * 600, text)
        self.assertIn('y' * 400, text)

    def test_summary_json_wins_over_logcat(self):
        (self.root / 'summary.json').write_text(json.dumps([
            {'id': 'G17', 'title': 'SOS numbers', 'outcome': 'pass', 'detail': 'zone=Z001'},
        ]))
        text = testlab_summary.summary_text(str(self.root))
        self.assertIn('| G17 SOS numbers | PASS | zone=Z001 |', text)
        self.assertNotIn('G24', text.split('JUnit')[0])

    def test_nothing_found_says_not_checked(self):
        empty = tempfile.TemporaryDirectory()
        self.addCleanup(empty.cleanup)
        self.assertIn('NOT CHECKED', testlab_summary.summary_text(empty.name))

    def test_skip_line_says_not_checked(self):
        self.logcat.write_text('I flutter : MOVERA-TL SKIP all checks: no test number at run time\n')
        self.assertIn('NOT CHECKED: SKIP all checks', testlab_summary.summary_text(str(self.root)))

    def test_workflow_passes_numbers_only_at_run_time(self):
        workflow = pathlib.Path(__file__).resolve().parents[2] / '.github/workflows/android-test-apk.yml'
        text = workflow.read_text()
        job = text.split('  device-checks:', 1)[1]
        self.assertIn('--type instrumentation', job)
        self.assertIn('--environment-variables', job)
        self.assertIn('testlab_summary.py rider-trip "$RUNNER_TEMP/tl"', job)
        tool = (pathlib.Path(__file__).resolve().parents[1] / 'testlab_summary.py').read_text()
        self.assertIn('::add-mask::', tool)
        self.assertIn('testlab_summary.py scrub', job)
        # Fail-safe upload: only after a successful scrub; no `|| true` there.
        self.assertIn('id: scrub', job)
        upload = job.split('actions/upload-artifact', 1)[1].split('\n      - ', 1)[0]
        self.assertIn("steps.scrub.outcome == 'success'", upload)
        scrub_step = job.split('id: scrub', 1)[1].split('\n      - ', 1)[0]
        self.assertNotIn('|| true', scrub_step)
        # a12: no "NAME=" literal of the secret in any workflow.
        self.assertNotIn('MOVERA_TEST_NUMBERS' + '=', text)
        self.assertIn('name: testlab-results', job)
        self.assertIn('--timeout "$TL_TIMEOUT"', job)
        self.assertIn('echo "tl_timeout=25m"', job)  # run 6: Test Lab after the test's own 18m
        # The build lines carry no test number or code.
        build = job.split('flutter build apk --debug', 1)[1].split('mkdir -p out', 1)[0]
        self.assertNotIn('tl/phone', build)
        self.assertNotIn('TL_NUMBERS', build)
        self.assertNotIn('peer', build)
        # APKs are never downloaded (the contract copy holds the staging code).
        self.assertIn("-x '.*\\.apk$'", job)
        on = text.split('jobs:', 1)[0]
        self.assertNotIn('pull_request', on)
        self.assertNotIn('push:', on)

    def _trip(self, numbers, code=FAKE_SPELLED_CODE):
        out = tempfile.TemporaryDirectory()
        self.addCleanup(out.cleanup)
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = testlab_summary.write_driver(out.name, {'TL_NUMBERS': numbers, 'TL_CODE': code},
                                              with_rider=True)
        return rc, buf.getvalue(), pathlib.Path(out.name)

    def test_trip_picks_big_test_rider_and_masks_every_spelling(self):
        doc = json.dumps({'browser': {'SE': {'rider': FAKE_PHONE, 'driver': FAKE_PHONE}},
                          'se': {'d38': FAKE_SPELLED, 'r35': '+46 00-008 64 20', 'r36': FAKE_PHONE}})
        rc, printed, out = self._trip(doc)
        self.assertEqual(rc, 0, printed)
        self.assertEqual((out / 'rider_phone').read_text(), FAKE_RIDER)
        self.assertEqual((out / 'phone').read_text(), FAKE_SPELLED)
        self.assertIn('se.r35', printed)
        scrub = (out / 'scrub').read_text().splitlines()
        for f in ('+46 00 008 64 20', '000-008 64 20', '0000086420', FAKE_RIDER, '+46 00 009 75 31'):
            self.assertIn(f, scrub)
        masked = [l[len('::add-mask::'):] for l in printed.splitlines() if l.startswith('::add-mask::')]
        self.assertEqual(sorted(masked), sorted(scrub))
        for line in printed.splitlines():
            if not line.startswith('::add-mask::'):
                digits = ''.join(c for c in line if c.isdigit())
                self.assertNotIn('86420', digits)
                self.assertNotIn('97531', digits)

    def test_trip_rider_fallback_and_never_a_base_number(self):
        rc, printed, out = self._trip(json.dumps({'se': {'d38': FAKE_SPELLED, 'r36': FAKE_RIDER}}))
        self.assertEqual(rc, 0, printed)
        self.assertIn('se.r36', printed)
        rc, printed, out = self._trip(json.dumps(
            {'se': {'d38': FAKE_SPELLED}, 'browser': {'SE': {'rider': FAKE_RIDER}}}))
        self.assertEqual(rc, 1)
        self.assertIn('no se.r35 or se.r36 entry', printed)
        self.assertNotIn('::add-mask::', printed)
        self.assertFalse((out / 'rider_phone').exists())
        rc, printed, _ = self._trip(json.dumps({'se': {'d38': FAKE_SPELLED, 'r35': FAKE_SPELLED}}))
        self.assertEqual(rc, 1)
        self.assertIn('same number', printed)
        self.assertNotIn('97531', printed)

    def test_scrub_removes_rider_spellings_and_fails_safe_on_leftover(self):
        self.logcat.write_text('E flutter : rider +46 00 008 64 20 / 000-008 64 20 / %s\n' % FAKE_RIDER)
        values = testlab_summary.secret_values(FAKE_SPELLED, FAKE_SPELLED_CODE) + \
            testlab_summary.display_forms(FAKE_RIDER)
        rc, message = testlab_summary.scrub_or_fail(str(self.root), values)
        self.assertEqual(rc, 0, message)
        self.assertNotIn('86420', ''.join(c for c in self.logcat.read_text() if c.isdigit()))
        self.shot.write_bytes(b'\x89PNG\0\0' + FAKE_RIDER.encode())
        rc, _ = testlab_summary.scrub_or_fail(str(self.root), values)
        self.assertEqual(rc, 1)
        self.assertFalse(self.root.exists())

    def test_summary_shows_transitions_table(self):
        rows = [
            {'name': 'offer->trip', 'frames': 40, 'missed': 2, 'worstMs': 31.5, 'gets': 3,
             'recreatedMaps': [], 'loaderSamples': 0, 'blankSamples': 0, 'failedCalls': [],
             'exceptions': [], 'smooth': True, 'reload': False, 'errors': False,
             'build': 'debug build, indicative'},
            {'name': 'done->home', 'frames': 12, 'missed': 9, 'worstMs': 250.0, 'gets': 6,
             'recreatedMaps': ['home (Home came back with a new map)'], 'loaderSamples': 1,
             'blankSamples': 0, 'failedCalls': ['GET /api/v1/x -> 500'], 'exceptions': [],
             'smooth': False, 'reload': True, 'errors': True, 'build': 'debug build, indicative'},
        ]
        (self.root / 'transitions.json').write_text(json.dumps(rows))
        text = testlab_summary.summary_text(str(self.root))
        self.assertIn('### Screen changes', text)
        self.assertIn('| offer->trip | 40 | 2 (5%) | 31.5 | - | - | 3 | - | 0/0 | - | PASS |', text)
        self.assertIn('FAIL RELOAD ERRORS; WARN FREEZE (indicative, debug build)', text)
        self.assertIn('debug build, indicative', text)
        (self.root / 'transitions.json').unlink()
        self.logcat.write_text('I flutter : MOVERA-TL TRANSITIONS-JSON %s\n' % json.dumps(rows[:1]))
        self.assertIn('| offer->trip |', testlab_summary.summary_text(str(self.root)))

    def test_summary_notes_the_5x5_shared_accounts_rule(self):
        text = testlab_summary.summary_text(str(self.root))
        self.assertIn('5x5', text)
        self.assertIn('One device-check run at a time', text)

    def test_workflow_runs_one_device_check_at_a_time(self):
        workflow = pathlib.Path(__file__).resolve().parents[2] / '.github/workflows/android-test-apk.yml'
        job = workflow.read_text().split('  device-checks:', 1)[1].split('    steps:', 1)[0]
        self.assertIn('concurrency:', job)
        self.assertIn('group: movera-device-checks-d38-r35', job)
        self.assertIn('cancel-in-progress: false', job)
        # Concurrency groups hold one repo only: the job also waits for the
        # driver repo's device run (shared se.d38 / se.r35) before Test Lab.
        steps = workflow.read_text().split('  device-checks:', 1)[1]
        lock = steps.index('id: lock')
        self.assertIn('Movera-driver-app/actions/workflows/android-test-apk.yml/runs', steps)
        self.assertLess(lock, steps.index('id: peers'))
        self.assertIn("if: steps.lock.outputs.free == 'true'", steps)

    def test_workflow_trip_passes_peer_driver_only_at_run_time(self):
        workflow = pathlib.Path(__file__).resolve().parents[2] / '.github/workflows/android-test-apk.yml'
        text = workflow.read_text()
        job = text.split('  device-checks:', 1)[1]
        self.assertIn('- trip-lifecycle', text)
        self.assertIn('- trip-scheduled', text)
        self.assertIn('movera_tl_peer_phone=${peer}', job)
        self.assertIn('movera_tl_scenario=${SCENARIO}', job)
        self.assertIn('integration_test/trip_lifecycle_test.dart', job)
        self.assertIn('/sdcard/Android/data/com.movera.rider/files/tl', job)
        self.assertIn('unset phone code peer', job)
        java = (pathlib.Path(__file__).resolve().parents[2] /
                'android/app/src/androidTest/java/com/movera/rider/MainActivityTest.java').read_text()
        for pair in ('{"movera_tl_phone", "MOVERA_TL_PHONE"}', '{"movera_tl_code", "MOVERA_TL_CODE"}',
                     '{"movera_tl_peer_phone", "MOVERA_TL_PEER_PHONE"}',
                     '{"movera_tl_scenario", "MOVERA_TL_SCENARIO"}'):
            self.assertIn(pair, java)
        self.assertIn('package com.movera.rider;', java)
        # Names only, never values, in the runner's log lines.
        for line in java.splitlines():
            if 'Log.' in line:
                self.assertNotIn('value)', line)

    # --- verdict (run 6, 2026-11-12: a FALSE PASS) -------------------------

    def _run_dir(self, logcat_lines, junit_tests, gcloud='', outcome='Passed', summary_json=False):
        """A results folder in the shape Test Lab + the workflow leave it."""
        run = tempfile.TemporaryDirectory()
        self.addCleanup(run.cleanup)
        root = pathlib.Path(run.name)
        device = root / '43292982501-1' / 'oriole-33-en_US-portrait'
        device.mkdir(parents=True)
        (device / 'logcat').write_text('\n'.join(logcat_lines) + '\n')
        cases = ''.join('<testcase name="t%d"/>' % i for i in range(junit_tests))
        (device / 'test_result_1.xml').write_text(
            '<testsuites><testsuite name="" tests="%d" failures="0" errors="0" skipped="0">%s'
            '</testsuite></testsuites>' % (junit_tests, cases))
        if summary_json:
            (device / 'summary.json').write_text('[]')
        (root / 'gcloud.txt').write_text(gcloud)
        (root / 'testlab.json').write_text(json.dumps([
            {'axis_value': 'oriole-33-en_US-portrait', 'outcome': outcome, 'test_details': '--'}]))
        return root

    RUN6_LOGCAT = [
        'I flutter : MOVERA-TL CHECK SIGN-IN PASS test driver reaches Home: Home is open',
        'I flutter : MOVERA-TL CHECK TRANSITION:home->offer:SMOOTH FAIL frames: worst 210 ms',
        'I flutter : MOVERA-TL CHECK TRANSITION:offer->trip:SMOOTH FAIL frames: worst 593 ms',
        'I flutter : MOVERA-TL CHECK TRANSITION:menu-back-1:SMOOTH PASS frames ok',
        'I flutter : 18:00 +0: trip lifecycle [E]  TimeoutException after 0:18:00.000000: '
        'Test timed out after 18 minutes.',
        'I TestRunner: run finished: 0 tests, 0 failed, 0 ignored',
    ]
    RUN6_GCLOUD = ('Test is Running\nStarting attempt 1.\nA non-retryable error occurred.\n'
                   'Test is Pending\nInstrumentation testing complete.\n')

    def test_verdict_fails_run6_false_pass_with_one_error_per_reason(self):
        root = self._run_dir(self.RUN6_LOGCAT, 0, gcloud=self.RUN6_GCLOUD)
        # The old Result step looked only at the gcloud exit code: run 6 had 0.
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rc = testlab_summary.verdict(str(root), '0')
        self.assertEqual(rc, 1)
        errors = [l for l in out.getvalue().splitlines() if l.startswith('::error::')]
        text = '\n'.join(errors)
        self.assertIn('JUnit has 0 tests', text)
        self.assertIn('no MOVERA-TL END line', text)
        self.assertIn('no SUMMARY-JSON line', text)
        self.assertIn('TRANSITION:home->offer:SMOOTH', text)
        self.assertIn('TRANSITION:offer->trip:SMOOTH', text)
        self.assertNotIn('menu-back-1', text)
        self.assertIn('Test timed out after', text)
        self.assertIn('non-retryable error', text)
        self.assertNotIn('exit code', text)
        self.assertNotIn('outcome', text)
        self.assertEqual(len(errors), 6)

    def test_verdict_main_reads_rc_from_env_and_fails_run6(self):
        root = self._run_dir(self.RUN6_LOGCAT, 0, gcloud=self.RUN6_GCLOUD)
        with unittest.mock.patch.dict(os.environ, {'RC': '0'}), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(testlab_summary.main(['x', 'verdict', str(root)]), 1)

    GOOD_LOGCAT = [
        'I flutter : MOVERA-TL CHECK SIGN-IN PASS test driver reaches Home: Home is open',
        'I flutter : MOVERA-TL CHECK OFFLINE PASS Go offline is taken: server says offline',
        'I flutter : MOVERA-TL SUMMARY passed=2 failed=0 skipped=0',
        'I flutter : MOVERA-TL SUMMARY-JSON []',
        'I flutter : MOVERA-TL END checks=2 failed=0 cleanup=none offline=pass',
    ]

    def test_verdict_passes_a_clean_run(self):
        root = self._run_dir(self.GOOD_LOGCAT, 1, gcloud='Instrumentation testing complete.\n')
        self.assertEqual(testlab_summary.verdict_reasons(str(root), '0'), [])
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(testlab_summary.verdict(str(root), '0'), 0)

    def test_verdict_each_reason_alone(self):
        cases = {
            'exit code 10': dict(rc='10'),
            'exit code missing': dict(rc=''),
            'JUnit has 0 tests': dict(tests=0),
            'no MOVERA-TL END line': dict(drop='END '),
            'no SUMMARY-JSON line': dict(drop='SUMMARY-JSON '),
            'check(s) FAIL: RUN': dict(add='I flutter : MOVERA-TL CHECK RUN FAIL hung: no pump returned in SWITCH-1'),
            'Test timed out after': dict(add='I flutter : Test timed out after 18 minutes.'),
            'non-retryable error': dict(gcloud='A non-retryable error occurred.\n'),
            'outcome: Inconclusive': dict(outcome='Inconclusive'),
        }
        for want, c in cases.items():
            with self.subTest(want):
                lines = [l for l in self.GOOD_LOGCAT if not (c.get('drop') and c['drop'] in l)]
                if c.get('add'):
                    lines.append(c['add'])
                root = self._run_dir(lines, c.get('tests', 1), gcloud=c.get('gcloud', ''),
                                     outcome=c.get('outcome', 'Passed'))
                reasons = testlab_summary.verdict_reasons(str(root), c.get('rc', '0'))
                self.assertEqual(len(reasons), 1, reasons)
                self.assertIn(want, reasons[0])

    def test_verdict_summary_json_file_counts_and_skip_explains_no_end(self):
        lines = [l for l in self.GOOD_LOGCAT if 'SUMMARY-JSON' not in l]
        root = self._run_dir(lines, 1, summary_json=True)
        self.assertEqual(testlab_summary.verdict_reasons(str(root), '0'), [])
        skip = self._run_dir(['I flutter : MOVERA-TL SKIP all checks: no test number at run time'], 1)
        self.assertEqual(testlab_summary.verdict_reasons(str(skip), '0'), [])

    def test_verdict_missing_testlab_json_fails(self):
        root = self._run_dir(self.GOOD_LOGCAT, 1)
        (root / 'testlab.json').unlink()
        reasons = testlab_summary.verdict_reasons(str(root), '0')
        self.assertEqual(len(reasons), 1)
        self.assertIn('testlab.json: no outcome', reasons[0])

    def test_workflow_result_runs_verdict_after_scrub_and_upload(self):
        workflow = pathlib.Path(__file__).resolve().parents[2] / '.github/workflows/android-test-apk.yml'
        job = workflow.read_text().split('  device-checks:', 1)[1]
        scrub = job.index('testlab_summary.py scrub testlab-results')
        upload = job.index('actions/upload-artifact@v4')
        result = job.index('- name: Result')
        verdict = job.index('testlab_summary.py verdict testlab-results')
        self.assertLess(scrub, upload)
        self.assertLess(upload, result)
        self.assertLess(result, verdict)
        step = job[result:]
        self.assertNotIn('Device checks passed on Test Lab', step)
        self.assertIn('RC: ${{ steps.run.outputs.rc }}', step)
        self.assertNotIn('always()', step.split('run:', 1)[0])

    def test_workflow_test_lab_timeout_beats_the_trip_test_timeout(self):
        workflow = pathlib.Path(__file__).resolve().parents[2] / '.github/workflows/android-test-apk.yml'
        job = workflow.read_text().split('  device-checks:', 1)[1]
        self.assertIn('echo "tl_timeout=25m"', job)
        test = (pathlib.Path(__file__).resolve().parents[2] /
                'integration_test/staging/trip_run.dart').read_text()
        self.assertIn('testLimit = Duration(minutes: 18)', test)
        self.assertIn('hardAfter = Duration(minutes: 15)', test)

    # --- rider-trip (G31 rider: the rider app on the phone) ----------------

    def _rider_trip(self, numbers, code=FAKE_SPELLED_CODE):
        out = tempfile.TemporaryDirectory()
        self.addCleanup(out.cleanup)
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = testlab_summary.write_rider_trip(out.name, {'TL_NUMBERS': numbers, 'TL_CODE': code})
        return rc, buf.getvalue(), pathlib.Path(out.name)

    def test_rider_trip_puts_the_rider_on_the_phone_and_d38_over_http(self):
        doc = json.dumps({'browser': {'SE': {'rider': FAKE_PHONE, 'driver': FAKE_PHONE}},
                          'se': {'d38': '+46 00-009 75 31', 'r35': '+46 00-008 64 20', 'r36': FAKE_PHONE}})
        rc, printed, out = self._rider_trip(doc)
        self.assertEqual(rc, 0, printed)
        self.assertEqual((out / 'phone').read_text(), FAKE_RIDER)
        self.assertEqual((out / 'peer_phone').read_text(), FAKE_SPELLED)
        self.assertEqual((out / 'code').read_text(), FAKE_SPELLED_CODE)
        self.assertFalse((out / 'rider_phone').exists())
        self.assertIn('se.r35', printed)
        self.assertIn('se.d38', printed)
        for name in ('phone', 'peer_phone', 'code', 'scrub'):
            self.assertEqual((out / name).stat().st_mode & 0o777, 0o600)
        scrub = (out / 'scrub').read_text().splitlines()
        for f in ('+46 00 008 64 20', '000-008 64 20', '0000086420', FAKE_RIDER,
                  '+46 00 009 75 31', FAKE_SPELLED, FAKE_SPELLED_CODE):
            self.assertIn(f, scrub)
        masked = [l[len('::add-mask::'):] for l in printed.splitlines() if l.startswith('::add-mask::')]
        self.assertEqual(sorted(masked), sorted(scrub))
        for line in printed.splitlines():
            if not line.startswith('::add-mask::'):
                digits = ''.join(c for c in line if c.isdigit())
                self.assertNotIn('86420', digits)
                self.assertNotIn('97531', digits)
                self.assertNotIn(FAKE_SPELLED_CODE, line)

    def test_rider_trip_never_signs_in_a_base_number_over_http(self):
        # No se.d38: the base browser driver is NOT taken for the HTTP peer.
        rc, printed, out = self._rider_trip(json.dumps(
            {'se': {'r35': FAKE_RIDER}, 'browser': {'SE': {'driver': FAKE_SPELLED}}}))
        self.assertEqual(rc, 1)
        self.assertIn('no se.d38 entry', printed)
        self.assertNotIn('::add-mask::', printed)
        self.assertFalse((out / 'peer_phone').exists())
        # No big-test rider: never the base rider either.
        rc, printed, out = self._rider_trip(json.dumps(
            {'se': {'d38': FAKE_SPELLED}, 'browser': {'SE': {'rider': FAKE_RIDER}}}))
        self.assertEqual(rc, 1)
        self.assertIn('no se.r35 or se.r36 entry', printed)
        self.assertFalse((out / 'phone').exists())
        # Fallback rider se.r36.
        rc, printed, out = self._rider_trip(json.dumps({'se': {'d38': FAKE_SPELLED, 'r36': FAKE_RIDER}}))
        self.assertEqual(rc, 0, printed)
        self.assertIn('se.r36', printed)

    def test_rider_trip_refuses_equal_numbers_and_bad_values_silently(self):
        rc, printed, _ = self._rider_trip(json.dumps({'se': {'d38': FAKE_SPELLED, 'r35': '+46 (0)00-009 75 31'}}))
        self.assertEqual(rc, 1)
        self.assertIn('same number', printed)
        self.assertNotIn('97531', printed)
        rc, printed, _ = self._rider_trip(json.dumps({'se': {'d38': FAKE_SPELLED, 'r35': FAKE_RIDER}}), '12~3')
        self.assertEqual(rc, 1)
        self.assertIn('not 4-8 digits', printed)
        self.assertNotIn('12~3', printed)
        self.assertNotIn('::add-mask::', printed)

    def test_rider_trip_main_dispatch(self):
        out = tempfile.TemporaryDirectory()
        self.addCleanup(out.cleanup)
        env = {'TL_NUMBERS': json.dumps({'se': {'d38': FAKE_SPELLED, 'r35': FAKE_RIDER}}),
               'TL_CODE': FAKE_SPELLED_CODE}
        buf = io.StringIO()
        with unittest.mock.patch.dict(os.environ, env), contextlib.redirect_stdout(buf):
            rc = testlab_summary.main(['testlab_summary.py', 'rider-trip', out.name])
        self.assertEqual(rc, 0, buf.getvalue())
        self.assertTrue((pathlib.Path(out.name) / 'peer_phone').exists())

    def test_scrub_removes_peer_driver_spellings(self):
        self.logcat.write_text('E flutter : driver +46 00 009 75 31 / 000-009 75 31 rider %s code %s\n'
                               % (FAKE_RIDER, FAKE_SPELLED_CODE))
        values = testlab_summary.secret_values(FAKE_RIDER, FAKE_SPELLED_CODE) + \
            testlab_summary.display_forms(FAKE_SPELLED)
        rc, message = testlab_summary.scrub_or_fail(str(self.root), values)
        self.assertEqual(rc, 0, message)
        digits = ''.join(c for c in self.logcat.read_text() if c.isdigit())
        self.assertNotIn('97531', digits)
        self.assertNotIn('86420', digits)
        self.assertNotIn(FAKE_SPELLED_CODE, self.logcat.read_text())


    # --- F2/F3 (supervisor 2026-11-13): the cross-repo lock -------------

    def _count(self, content):
        f = self.root / 'runs.json'
        f.write_text(content)
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = testlab_summary.main(['testlab_summary.py', 'count-runs', str(f)])
        return rc, buf.getvalue().strip()

    def test_count_runs_reads_total_count(self):
        self.assertEqual(self._count(json.dumps({'total_count': 0, 'workflow_runs': []})), (0, '0'))
        self.assertEqual(self._count(json.dumps({'total_count': 2, 'workflow_runs': [{}]})), (0, '2'))

    def test_count_runs_fails_closed_on_any_other_shape(self):
        for bad in ('', 'not json', '[]', '{}', json.dumps({'total_count': -1}),
                    json.dumps({'total_count': '1'}), json.dumps({'total_count': True}),
                    json.dumps({'total_count': 1.5}),
                    json.dumps({'message': 'API rate limit exceeded'}),
                    json.dumps({'total_count': 0, 'workflow_runs': 'x'})):
            rc, out = self._count(bad)
            self.assertEqual(rc, 1, bad)
            self.assertEqual(out, '', bad)
        self.assertIsNone(testlab_summary.count_runs(str(self.root / 'missing.json')))

    def test_workflow_lock_is_short_and_fail_closed(self):
        workflow = pathlib.Path(__file__).resolve().parents[2] / '.github/workflows/android-test-apk.yml'
        job = workflow.read_text().split('  device-checks:', 1)[1]
        lock = job.split('id: lock', 1)[1].split('\n      - ', 1)[0]
        self.assertIn('timeout-minutes: 16', lock)
        self.assertIn('for round in $(seq 1 14)', lock)
        self.assertIn('for try in 1 2 3', lock)
        self.assertIn('testlab_summary.py count-runs', lock)
        # Unreadable -> not free (no Test Lab); never a fail-open "going on".
        self.assertNotIn('free=true" >> "$GITHUB_OUTPUT"; exit 0\n              fi', lock)
        self.assertEqual(lock.count('free=true'), 1)
        self.assertGreaterEqual(lock.count('free=false'), 2)
        self.assertNotIn('going on', lock)
        # The 14 rounds of 60 s fit the step's 16 min.
        self.assertIn('sleep 60', lock)

    def test_workflow_job_time_fits_lock_build_test_lab_and_upload(self):
        import re as _re
        workflow = pathlib.Path(__file__).resolve().parents[2] / '.github/workflows/android-test-apk.yml'
        job = workflow.read_text().split('  device-checks:', 1)[1]
        head = job.split('    steps:', 1)[0]
        job_min = int(_re.search(r'timeout-minutes: (\d+)', head).group(1))
        lock_min = int(_re.search(r'id: lock\n\s+timeout-minutes: (\d+)', job).group(1))
        run = job.split('id: run', 1)[1].split('\n      - ', 1)[0]
        tl_step = int(_re.search(r'timeout-minutes: (\d+)', run).group(1))
        self.assertIn('echo "tl_timeout=25m"', job)
        self.assertGreaterEqual(tl_step, 25 + 3)
        # lock + set-up/build (~15) + wake (2) + Test Lab step + results (~5)
        self.assertLessEqual(lock_min + 15 + 2 + tl_step + 5, job_min)
        self.assertLessEqual(lock_min, 16)


    # FTL-H4 (Rules audits/impact/firebase-trip-run-2026-11-16.md row 5):
    # run 43900906554's 40 crash lines were all start-up noise, so the
    # Flutter errors that came later were cut.
    def _noisy_log_then_flutter_error(self, noise=60, blocks=1):
        head = '11-16 07:58:%02d.000  1234  1234 '
        lines = []
        for i in range(noise):
            lines.append(head % (i % 60) + 'I AndroidRuntime: Calling main entry com.android.commands.am.Am %d' % i)
            lines.append(head % (i % 60) + 'W GoogleApiManager: java.lang.SecurityException: Unknown calling package %d' % i)
        for b in range(blocks):
            lines += [
                head % 1 + 'I flutter : MOVERA-TL STEP app exception FlutterError (widgets library): '
                'A RenderFlex overflowed by %d pixels @ #0 RenderFlex.paint' % b,
                head % 1 + 'I flutter : \u2550\u2550\u2561 EXCEPTION CAUGHT BY WIDGETS LIBRARY \u255e\u2550\u2550\u2550\u2550',
                head % 1 + 'I flutter : The following assertion was thrown building RideCompleted(block %d):' % b,
                head % 1 + "I flutter : 'package:flutter/src/widgets/framework.dart': Failed assertion: line 5 pos 1: '_lifecycle'",
                head % 1 + 'I flutter : When the exception was thrown, this was the stack:',
                head % 1 + 'I flutter : #0      _AssertionError._doThrowNew (dart:core-patch/errors_patch.dart:50:61)',
                head % 1 + 'I flutter : #1      _AssertionError._throwNew (dart:core-patch/errors_patch.dart:40:5)',
                head % 1 + 'I flutter : #2      _RideCompletedState.build (package:movera_rider/x.dart:10:3)',
                head % 1 + 'I flutter : #3      StatelessElement.build (package:flutter/y.dart:1:1)',
                head % 1 + 'I flutter : \u2550\u2550\u2550\u2550\u2550\u2550\u2550\u2550',
            ]
        lines.append(head % 2 + 'E flutter : [ERROR:flutter/runtime/dart_vm_initializer.cc(41)] Unhandled Exception: Bad state: late')
        self.logcat.write_text('\n'.join(lines) + '\n', encoding='utf-8')

    def test_noise_first_does_not_push_out_flutter_errors(self):
        self._noisy_log_then_flutter_error()
        crashes = testlab_summary.crash_lines(str(self.root))
        self.assertLessEqual(len(crashes), testlab_summary.MAX_CRASH_LINES)
        self.assertTrue(any('EXCEPTION CAUGHT BY' in c for c in crashes))
        self.assertTrue(any('Unhandled Exception' in c for c in crashes))
        noise = [c for c in crashes if 'AndroidRuntime' in c or 'SecurityException' in c]
        self.assertLessEqual(len(noise), testlab_summary.NOISE_LINES)
        # The real lines come before the noise.
        first_noise = min(i for i, c in enumerate(crashes) if c in noise)
        self.assertTrue(all(c not in noise for c in crashes[:first_noise]))

    def test_summary_keeps_every_flutter_block_with_message_and_first_frames(self):
        self._noisy_log_then_flutter_error(blocks=3)
        text = testlab_summary.summary_text(str(self.root))
        self.assertIn('Flutter errors in logcat (EXCEPTION CAUGHT BY): 3', text)
        for b in range(3):
            self.assertIn('building RideCompleted(block %d)' % b, text)
        self.assertIn("Failed assertion: line 5 pos 1: '_lifecycle'", text)
        self.assertIn('#2      _RideCompletedState.build', text)
        self.assertNotIn('#3      StatelessElement.build', text)
        self.assertIn('App exceptions the test saw: 3', text)
        self.assertIn('A RenderFlex overflowed by 0 pixels', text)

    def test_flutter_blocks_are_capped(self):
        self._noisy_log_then_flutter_error(noise=1, blocks=testlab_summary.MAX_FLUTTER_BLOCKS + 5)
        blocks = testlab_summary.flutter_error_blocks(str(self.root))
        self.assertEqual(len(blocks), testlab_summary.MAX_FLUTTER_BLOCKS)
        self.assertTrue(all(len(b['frames']) == testlab_summary.BLOCK_FRAMES for b in blocks))

    # FTL-H4, supervisor review 2026-11-16: the summary prints app text from
    # logcat (Flutter error blocks, the test's own exception lines) into the
    # job log, so anything shaped like a phone number, a code, a token, a
    # password or an e-mail address is masked there too. Made-up values.
    TRICKY_NUMBERS = (
        '20 123 456', '20123456', '+216 20 123 456', '216 20 123 456', '0021620123456',
        '06 12 34 56 78', '06.12.34.56.78', '+33 6 12 34 56 78',
        '+33 6 12 34 56 78', '+33 6 12 34 56 78',
        '+33 (0)6 12 34 56 78', '46 70 123 45 67', '70 123 45 67', '+46 (0) 70 123 45 67',
        '(070) 123-45-67', '070-123 45 67', '0046701234567', '+46701234567',
    )
    TRICKY_SECRETS = (
        ('access_token=tokA1', 'tokA1'), ('refresh_token: tokB2', 'tokB2'),
        ('{"idToken":"tokC3"}', 'tokC3'), ('client_secret=secD4', 'secD4'),
        ('newPassword=pwE5', 'pwE5'), ('pwd=pwF6', 'pwF6'), ('x-api-key: keyG7', 'keyG7'),
        ('Authorization: Basic dXNlcjpwYXNzH8', 'dXNlcjpwYXNzH8'),
        ('Authorization: Bearer abc.def-123', 'abc.def-123'),
        ('eyJhbGciOi.eyJzdWIiOi.sig_1', 'eyJhbGciOi'),
        ('sess 0a1B2c3D4e5F6g7H8i9J0k1L2m3N4o5P6q7R', '0a1B2c3D4e5F6g7H8i9J0k1L2m3N4o5P6q7R'),
        ('the code was 482913', '482913'), ('otp 135790', '135790'), ('code=2468', '2468'),
        ('password: hunter2', 'hunter2'), ('mail someone@example.com', 'someone@example.com'),
    )

    def test_mask_generic_phone_numbers_in_any_spelling(self):
        for number in self.TRICKY_NUMBERS:
            self.assertEqual(testlab_summary.mask_generic('rider %s not found' % number),
                             'rider [REDACTED] not found', number)
            self.assertNotIn(number, testlab_summary.mask_generic('user_%s' % number), number)

    def test_mask_generic_tokens_codes_passwords(self):
        for text, leak in self.TRICKY_SECRETS:
            self.assertNotIn(leak, testlab_summary.mask_generic('failed: %s (retry)' % text), text)

    def test_mask_generic_keeps_what_a_diagnosis_needs(self):
        for text in (
            "'package:flutter/src/widgets/framework.dart': Failed assertion: line 5108 pos 12: '_lifecycleState' at 07:58:01",
            '#12     _RideCompletedState.build (package:movera_rider/x.dart:1080:33)',
            'A RenderFlex overflowed by 12.5 pixels; Size(1080.0, 2400.0)',
            '11-16 07:58:01.123 12345 12345 I flutter : The following assertion was thrown building RideCompleted:',
            '11-16 07:58:01.123  1234  1234 E AndroidRuntime: FATAL EXCEPTION: main',
        ):
            self.assertEqual(testlab_summary.mask_generic(text), text)

    def test_summary_never_prints_a_secret_from_logcat(self):
        head = '11-16 07:58:01.000 12345 12345 '
        lines = []
        texts = ['rider %s not found' % n for n in self.TRICKY_NUMBERS] + [t for t, _ in self.TRICKY_SECRETS]
        for i, text in enumerate(texts):
            lines += [
                head + 'I flutter : MOVERA-TL STEP app exception StateError (widgets library): %s @ #0 a (package:x/a.dart:1:1)' % text,
                head + 'I flutter : ══╡ EXCEPTION CAUGHT BY WIDGETS LIBRARY ╞════',
                head + 'I flutter : The following StateError was thrown building X(%d):' % i,
                head + 'I flutter : Bad state: ' + text,
                head + 'I flutter : When the exception was thrown, this was the stack:',
                head + 'I flutter : #0      a (package:x/a.dart:1:1) ' + text,
                head + 'I flutter : ════════',
                head + 'E flutter : [ERROR:flutter/runtime/dart_vm_initializer.cc(41)] Unhandled Exception: ' + text,
                head + 'E AndroidRuntime: FATAL EXCEPTION: main ' + text,
            ]
        self.logcat.write_text('\n'.join(lines) + '\n', encoding='utf-8')
        with unittest.mock.patch.object(testlab_summary, 'MAX_FLUTTER_BLOCKS', 100), \
                unittest.mock.patch.object(testlab_summary, 'MAX_CRASH_LINES', 400):
            text = testlab_summary.summary_text(str(self.root))
        self.assertIn('Flutter errors in logcat (EXCEPTION CAUGHT BY): %d' % len(texts), text)
        self.assertIn('building X(0):', text)
        self.assertIn('#0      a (package:x/a.dart:1:1)', text)
        for number in self.TRICKY_NUMBERS:
            self.assertNotIn(number, text, number)
        for _, leak in self.TRICKY_SECRETS:
            self.assertNotIn(leak, text, leak)
        # Not even with the separators taken out.
        body = re.sub(r'\D', '', text.replace('07:58:01.000 12345 12345', ' '))
        for digits in ('20123456', '612345678', '701234567'):
            self.assertNotIn(digits, body, digits)


    # FTL MF-1 (post-merge read 2026-11-16): the shape masking let values
    # through and masked what a diagnosis needs. One table for this tool and
    # the rider harness's mask_text.dart: tool/tests/mask_probes.json (the 76
    # probe lines, the builder's own extra lines, the lines that must stay).
    PROBES = json.loads(
        (pathlib.Path(__file__).resolve().parent / 'mask_probes.json').read_text(encoding='utf-8'))

    # The rider harness's test reads the same table as Dart constants (its
    # repo gate counts a test that reads a file as a source-reading test):
    # test/device_suite/mask_probes.g.dart is generated from the JSON and
    # this test fails when the two differ. To write it again:
    #   MF1_WRITE_DART=1 python3 -m unittest discover -s tool/tests
    DART_TABLE = pathlib.Path(__file__).resolve().parents[2] / 'test' / 'device_suite' / 'mask_probes.g.dart'

    @staticmethod
    def _dart_string(text):
        out = []
        for ch in text:
            if ch in ('\\', "'", '$'):
                out.append('\\' + ch)
            elif ch == '\n':
                out.append('\\n')
            elif ord(ch) < 0x20 or ord(ch) > 0x7e:
                out.append('\\u{%x}' % ord(ch))
            else:
                out.append(ch)
        return "'%s'" % ''.join(out)

    def _dart_table(self):
        q = self._dart_string
        lines = [
            '// GENERATED from tool/tests/mask_probes.json. Do not edit by hand:',
            '// MF1_WRITE_DART=1 python3 -m unittest discover -s tool/tests',
            '// (tool/tests/test_testlab_summary.py fails when the two differ).',
            '// Made-up values only.',
            '',
            '/// The 76 probe lines, then the builder\'s extra lines: input, what must',
            '/// be gone, the exact output.',
            'const int probeLines = %d;' % len(self.PROBES['mask']),
            'const List<(String, List<String>, String)> maskProbes = [',
        ]
        for row in self.PROBES['mask'] + self.PROBES['more']:
            lines.append('  (%s, [%s], %s),' % (q(row['in']), ', '.join(q(g) for g in row['gone']), q(row['out'])))
        lines += ['];', '', '/// Lines that must come out unchanged.', 'const List<String> keepProbes = [']
        lines += ['  %s,' % q(text) for text in self.PROBES['keep']]
        lines += ['];', '']
        return '\n'.join(lines)

    def test_mf1_dart_table_is_the_json_table(self):
        if not self.DART_TABLE.parent.is_dir():
            self.skipTest('no Dart harness in this repo (the rider repo has it)')
        if os.environ.get('MF1_WRITE_DART') == '1':
            self.DART_TABLE.write_text(self._dart_table(), encoding='utf-8')
        self.assertEqual(self.DART_TABLE.read_text(encoding='utf-8'), self._dart_table())

    def test_mf1_probe_table_is_whole(self):
        self.assertEqual(len(self.PROBES['mask']), 76)
        self.assertGreaterEqual(len(self.PROBES['keep']), 19)
        for row in self.PROBES['mask'] + self.PROBES['more']:
            self.assertTrue(row['gone'] and row['out'], row['in'])
            for leak in row['gone']:
                self.assertIn(leak, row['in'], row['in'])

    def test_mf1_every_probe_line_is_masked(self):
        for row in self.PROBES['mask'] + self.PROBES['more']:
            out = testlab_summary.mask_generic(row['in'])
            for leak in row['gone']:
                self.assertNotIn(leak, out, row['in'])
            self.assertEqual(out, row['out'], row['in'])

    def test_mf1_what_a_diagnosis_needs_stays(self):
        for text in self.PROBES['keep']:
            self.assertEqual(testlab_summary.mask_generic(text), text)

    def test_mf1_summary_masks_every_probe_line_from_logcat(self):
        head = '11-16 07:58:01.000 12345 12345 '
        rows = self.PROBES['mask'] + self.PROBES['more']
        lines = []
        for i, row in enumerate(rows):
            lines += [
                head + 'I flutter : MOVERA-TL STEP app exception StateError (widgets library): ' + row['in'],
                head + 'I flutter : ══╡ EXCEPTION CAUGHT BY WIDGETS LIBRARY ╞════',
                head + 'I flutter : The following StateError was thrown building X(%d):' % i,
                head + 'I flutter : ' + row['in'],
                head + 'I flutter : ════════',
                head + 'E flutter : [ERROR:flutter/runtime/dart_vm_initializer.cc(41)] Unhandled Exception: ' + row['in'],
            ]
        self.logcat.write_text('\n'.join(lines) + '\n', encoding='utf-8')
        with unittest.mock.patch.object(testlab_summary, 'MAX_FLUTTER_BLOCKS', 200), \
                unittest.mock.patch.object(testlab_summary, 'MAX_CRASH_LINES', 400):
            text = testlab_summary.summary_text(str(self.root))
        self.assertIn('Flutter errors in logcat (EXCEPTION CAUGHT BY): %d' % len(rows), text)
        for row in rows:
            for leak in row['gone']:
                if len(leak) >= 4:  # a 2-3 letter piece is also in the fixed text
                    self.assertNotIn(leak, text, row['in'])

    def test_mf1_bare_code_on_its_own_line_of_a_sign_in_error(self):
        head = '11-16 07:58:01.000 12345 12345 I flutter : '
        self.logcat.write_text('\n'.join([
            head + '══╡ EXCEPTION CAUGHT BY WIDGETS LIBRARY ╞════',
            head + 'The following StateError was thrown building EnterCode:',
            head + 'Bad state: wrong value',
            head + '482913',
            head + '════════',
            head + '══╡ EXCEPTION CAUGHT BY RENDERING LIBRARY ╞════',
            head + 'A RenderFlex overflowed on the bottom',
            head + '5108',
            head + '════════',
        ]) + '\n', encoding='utf-8')
        text = testlab_summary.summary_text(str(self.root))
        self.assertNotIn('482913', text)
        self.assertIn('building EnterCode:', text)
        self.assertIn('  5108', text)  # not a sign-in error: the number stays

    def test_mf1_check_detail_skip_and_failed_calls_are_masked(self):
        # SF-2: harness-written text goes through mask_generic too.
        (self.root / 'summary.json').write_text(json.dumps([
            {'id': 'SIGN-IN', 'title': 'Sign in as 070-123 45 67', 'outcome': 'fail',
             'detail': 'sessionId=abc123def; tel:070-123 45 67; {"code":"invalid_body"} at enter_otp.dart:55:7'},
        ]))
        (self.root / 'transitions.json').write_text(json.dumps([
            {'name': 'home -> trip otp_code=482913', 'frames': 12, 'missed': 0, 'worstMs': 20, 'gets': 1,
             'recreatedMaps': ['map pin=4829'], 'loaderSamples': 0, 'blankSamples': 0,
             'failedCalls': ['POST /v1/auth/otp/verify 401 {"password":"hun ter2"}', 'GET /x?sid=s1a2b3c 500'],
             'exceptions': ['StateError: verificationCode: 482913'], 'smooth': True, 'reload': False,
             'errors': True, 'build': 'profile for 070/123 45 67'},
        ]))
        self.logcat.write_text(
            'I flutter : MOVERA-TL SKIP all checks: no answer for :20 123 456, passcode=482913\n')
        text = testlab_summary.summary_text(str(self.root))
        for leak in ('123 45 67', 'abc123def', '482913', '4829', 'hun ter2', 'ter2', 's1a2b3c', '20 123 456'):
            self.assertNotIn(leak, text, leak)
        self.assertIn('{"code":"invalid_body"} at enter_otp.dart:55:7', text)
        self.assertIn('POST /v1/auth/otp/verify 401', text)
        self.assertIn('NOT CHECKED: SKIP all checks: no answer for', text)

    def test_mf1_verdict_reasons_are_masked_and_stay_readable(self):
        self.logcat.write_text('I flutter : MOVERA-TL CHECK pin=4829 FAIL x\n')
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rc = testlab_summary.verdict(str(self.root), '10')
        self.assertEqual(rc, 1)
        self.assertNotIn('4829', out.getvalue())
        self.assertIn('Test Lab exit code 10 (0 = passed, 10 = a test failed, 15 = inconclusive)', out.getvalue())
        self.assertIn('1 check(s) FAIL', out.getvalue())

    def test_mf1_scrub_masks_a_known_number_written_with_slashes(self):
        pattern = testlab_summary.number_pattern(FAKE_SPELLED)
        for spelling in ('000/009 75 31', '000 / 009 / 75 / 31', '000 - 009 - 75 - 31', '+46 000/097531'):
            self.assertEqual(pattern.sub('X', 'n %s.' % spelling), 'n X.', spelling)


class BuildModeVerdictTest(unittest.TestCase):
    """Owner 2026-11-22: SMOOTH is judged on a profile (release-speed) build.

    On a debug build a slow frame is only indicative: the harness writes it
    as a WARN line, the summary shows it, the verdict does not fail on it.
    Every other check stays strict in both build modes.
    """

    def _run_dir(self, logcat_lines, transitions=None):
        run = tempfile.TemporaryDirectory()
        self.addCleanup(run.cleanup)
        root = pathlib.Path(run.name)
        device = root / '43292982501-1' / 'oriole-33-en_US-portrait'
        device.mkdir(parents=True)
        (device / 'logcat').write_text('\n'.join(logcat_lines) + '\n')
        (device / 'test_result_1.xml').write_text(
            '<testsuites><testsuite name="" tests="1" failures="0" errors="0" skipped="0">'
            '<testcase name="t0"/></testsuite></testsuites>')
        if transitions is not None:
            (device / 'transitions.json').write_text(json.dumps(transitions))
        (root / 'gcloud.txt').write_text('Instrumentation testing complete.\n')
        (root / 'testlab.json').write_text(json.dumps([
            {'axis_value': 'oriole-33-en_US-portrait', 'outcome': 'Passed', 'test_details': '--'}]))
        return root

    TAIL = [
        'I flutter : MOVERA-TL SUMMARY passed=2 failed=0 skipped=0 warned=1',
        'I flutter : MOVERA-TL SUMMARY-JSON []',
        'I flutter : MOVERA-TL END checks=3 failed=0 cleanup=pass offline=pass',
    ]
    DEBUG_WARN = [
        'I flutter : MOVERA-TL BUILD mode=debug',
        'I flutter : MOVERA-TL CHECK SIGN-IN PASS test driver reaches Home: Home is open',
        'I flutter : MOVERA-TL CHECK TRANSITION:home->offer:SMOOTH WARN screen change has no freeze: '
        'indicative (debug build): frames=40 missed=12 (30%) worst=410.0 ms',
        'I flutter : MOVERA-TL CHECK TRANSITION:offer->trip:SMOOTH PASS screen change has no freeze: ok',
    ]

    def _verdict(self, root, expected=''):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rc = testlab_summary.verdict(str(root), '0', expected)
        return rc, out.getvalue()

    def test_build_mode_is_read_from_the_logcat_line(self):
        for mode in ('debug', 'profile', 'release'):
            root = self._run_dir(['I flutter : MOVERA-TL BUILD mode=%s' % mode] + self.TAIL)
            self.assertEqual(testlab_summary.build_mode_from(str(root)), mode)
        self.assertIsNone(testlab_summary.build_mode_from(str(self._run_dir(self.TAIL))))
        odd = self._run_dir(['I flutter : MOVERA-TL BUILD mode=+46000097531'] + self.TAIL)
        self.assertIsNone(testlab_summary.build_mode_from(str(odd)))

    def test_debug_smooth_warn_does_not_fail_the_verdict(self):
        root = self._run_dir(self.DEBUG_WARN + self.TAIL)
        self.assertEqual(testlab_summary.verdict_reasons(str(root), '0'), [])
        rc, printed = self._verdict(root)
        self.assertEqual(rc, 0, printed)
        self.assertNotIn('::error::', printed)
        self.assertIn('::warning::', printed)
        self.assertIn('indicative (debug build)', printed)
        self.assertIn('TRANSITION:home->offer:SMOOTH', printed)
        self.assertIn('debug build', printed.splitlines()[-1])

    def test_summary_says_the_build_mode_and_lists_smooth_warns(self):
        root = self._run_dir(self.DEBUG_WARN + [l for l in self.TAIL if 'SUMMARY-JSON' not in l])
        text = testlab_summary.summary_text(str(root))
        self.assertIn('Build mode: debug', text)
        self.assertIn('WARN: 1 SMOOTH check(s) indicative (debug build), not a FAIL: '
                      'TRANSITION:home->offer:SMOOTH', text)
        self.assertIn('| TRANSITION:home->offer:SMOOTH  | WARN |', text)
        profile = self._run_dir(['I flutter : MOVERA-TL BUILD mode=profile'] + self.TAIL)
        text = testlab_summary.summary_text(str(profile))
        self.assertIn('Build mode: profile', text)
        self.assertNotIn('SMOOTH check(s)', text)
        self.assertIn('Build mode: not reported', testlab_summary.summary_text(str(self._run_dir(self.TAIL))))

    def test_profile_smooth_fail_fails_the_verdict(self):
        root = self._run_dir([
            'I flutter : MOVERA-TL BUILD mode=profile',
            'I flutter : MOVERA-TL CHECK TRANSITION:home->offer:SMOOTH FAIL screen change has no freeze: '
            'frames=40 missed=12 (30%) worst=410.0 ms',
        ] + self.TAIL)
        reasons = testlab_summary.verdict_reasons(str(root), '0')
        self.assertEqual(len(reasons), 1, reasons)
        self.assertIn('check(s) FAIL: TRANSITION:home->offer:SMOOTH', reasons[0])
        self.assertEqual(self._verdict(root)[0], 1)

    def test_other_checks_stay_strict_on_a_debug_build(self):
        for line, want in (
            ('I flutter : MOVERA-TL CHECK TRANSITION:home->offer:RELOAD FAIL screen change does not reload: x',
             'check(s) FAIL: TRANSITION:home->offer:RELOAD'),
            ('I flutter : MOVERA-TL CHECK TRANSITION:home->offer:ERRORS FAIL screen change has no error: x',
             'check(s) FAIL: TRANSITION:home->offer:ERRORS'),
            ('I flutter : MOVERA-TL CHECK G24 FAIL position sends are taken: sends=0', 'check(s) FAIL: G24'),
            # A debug SMOOTH written as FAIL (an older harness) is still a FAIL.
            ('I flutter : MOVERA-TL CHECK TRANSITION:a->b:SMOOTH FAIL frames', 'check(s) FAIL: TRANSITION:a->b:SMOOTH'),
            # WARN exists for SMOOTH only.
            ('I flutter : MOVERA-TL CHECK G24 WARN position sends are taken: sends=0', 'WARN is only for SMOOTH: G24'),
            ('I flutter : MOVERA-TL CHECK TRANSITION:a->b:RELOAD WARN x', 'WARN is only for SMOOTH'),
        ):
            with self.subTest(line):
                root = self._run_dir(self.DEBUG_WARN + [line] + self.TAIL)
                reasons = testlab_summary.verdict_reasons(str(root), '0')
                self.assertEqual(len(reasons), 1, reasons)
                self.assertIn(want, reasons[0])

    def test_a_smooth_warn_on_a_profile_build_does_not_fail(self):
        # Runs 45 / 46: on profile a SMOOTH WARN is "over the warn limit".
        warn = self.DEBUG_WARN[2]
        for build in (['I flutter : MOVERA-TL BUILD mode=profile'], ['I flutter : MOVERA-TL BUILD mode=release']):
            with self.subTest(build):
                root = self._run_dir(build + [warn] + self.TAIL)
                self.assertEqual(testlab_summary.verdict_reasons(str(root), '0'), [])
                rc, printed = self._verdict(root)
                self.assertEqual(rc, 0, printed)
                self.assertIn('::warning::1 SMOOTH check(s) over the warn limit', printed)

    def test_the_build_asked_for_must_be_the_build_that_ran(self):
        debug = self._run_dir(self.DEBUG_WARN + self.TAIL)
        self.assertEqual(testlab_summary.verdict_reasons(str(debug), '0', 'debug'), [])
        reasons = testlab_summary.verdict_reasons(str(debug), '0', 'profile')
        self.assertEqual(len(reasons), 1, reasons)
        self.assertIn('build mode: asked for profile, the phone ran debug', reasons[0])
        none = self._run_dir(self.TAIL)
        self.assertIn('the phone ran not reported', testlab_summary.verdict_reasons(str(none), '0', 'profile')[0])
        # No build asked for (an old caller): nothing to compare.
        self.assertEqual(testlab_summary.verdict_reasons(str(none), '0'), [])
        # A SKIP run never started the app's checks: no build line to expect.
        skip = self._run_dir(['I flutter : MOVERA-TL SKIP all checks: no test number at run time'])
        self.assertEqual(testlab_summary.verdict_reasons(str(skip), '0', 'profile'), [])
        with unittest.mock.patch.dict(os.environ, {'RC': '0', 'TL_BUILD': 'profile'}), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(testlab_summary.main(['x', 'verdict', str(debug)]), 1)

    def test_transitions_table_marks_a_debug_freeze_as_warn(self):
        row = {'name': 'done->home', 'frames': 12, 'missed': 9, 'worstMs': 250.0, 'gets': 6,
               'recreatedMaps': [], 'loaderSamples': 0, 'blankSamples': 0, 'failedCalls': [],
               'exceptions': [], 'smooth': False, 'reload': False, 'errors': False}
        debug = '\n'.join(testlab_summary.transitions_text([dict(row, build='debug build, indicative')]))
        self.assertIn('| WARN FREEZE (indicative, debug build) |', debug)
        self.assertNotIn('FAIL FREEZE', debug)
        both = '\n'.join(testlab_summary.transitions_text(
            [dict(row, build='debug build, indicative', reload=True, errors=True)]))
        self.assertIn('| FAIL RELOAD ERRORS; WARN FREEZE (indicative, debug build) |', both)
        profile = '\n'.join(testlab_summary.transitions_text([dict(row, build='profile build')]))
        self.assertIn('| FAIL FREEZE |', profile)
        self.assertIn('Frame numbers: profile build.', profile)

    def test_workflow_has_the_build_choice_and_debug_is_the_default(self):
        root = pathlib.Path(__file__).resolve().parents[2]
        text = (root / '.github/workflows/android-test-apk.yml').read_text()
        on = text.split('jobs:', 1)[0]
        block = on.split('      testlab_build:', 1)[1]
        self.assertIn('type: choice', block)
        self.assertIn('- debug', block)
        self.assertIn('- profile', block)
        self.assertIn('default: debug', block)
        job = text.split('  device-checks:', 1)[1]
        self.assertIn('TL_BUILD: ${{ inputs.testlab_build }}', job)
        # Debug: today's lines, unchanged.
        self.assertIn('flutter build apk --debug \\', job)
        self.assertIn('(cd android && bash ../tool/download_retry.sh ./gradlew app:assembleAndroidTest --no-daemon -q)', job)
        # Profile: the app and its test APK are both the profile variant.
        profile = job.split('flutter build apk --profile', 1)[1].split('ls -la out', 1)[0]
        self.assertIn('--dart-define=MOVERA_APP_VERSION="$app_version"', profile)
        self.assertIn('-PmoveraTestBuildType=profile', profile)
        self.assertIn('androidTest/profile/app-profile-androidTest.apk', profile)
        for secret in ('tl/phone', 'TL_NUMBERS', 'peer', 'rider_phone'):
            self.assertNotIn(secret, profile)
        self.assertIn('--app "out/app-${TL_BUILD}.apk" --test "out/app-${TL_BUILD}-androidTest.apk"', job)
        result = job.split('- name: Result', 1)[1]
        self.assertIn('TL_BUILD: ${{ inputs.testlab_build }}', result)
        gradle = (root / 'android/app/build.gradle.kts').read_text()
        self.assertIn('testBuildType = (project.findProperty("moveraTestBuildType") as String?) ?: "debug"', gradle)


class FrameRuleTest(unittest.TestCase):
    """Driver profile runs 45 and 46 (2026-11-22): the 20% rule was noisy.

    The share of missed frames of one screen change moved by 10-20 points
    between the two runs at 40-80 frames (worst frame never over 102 ms),
    so each run failed a different set. Profile / release now: FAIL = a
    frame > 200 ms, or > 35% missed with >= 60 frames; WARN (listed, never
    fails the verdict) = > 20% missed. Debug: WARN only, as before.

    Fixtures: the shares are the runs' numbers; run 46's frame counts and
    background-resume-2 (15/82, 15/68) too. The other run 45 frame counts
    were not reported and are made up inside the runs' 40-80 range.
    """

    @staticmethod
    def _row(name, frames, missed, worst=60.0, outcome=None, build='profile build', **more):
        row = {'name': name, 'frames': frames, 'missed': missed, 'worstMs': worst, 'p90Ms': 21.4,
               'jankMs': 96.3, 'gets': 2, 'recreatedMaps': [], 'loaderSamples': 0, 'blankSamples': 0,
               'failedCalls': [], 'exceptions': [], 'reload': False, 'errors': False, 'build': build}
        if outcome:
            row['smoothOutcome'] = outcome
            row['smooth'] = outcome == 'pass'
        row.update(more)
        return row

    def _rows(self, run):
        r = self._row
        if run == 45:
            return [r('collect', 57, 12, 88.0, 'warn'), r('end', 46, 6, 71.0, 'pass'),
                    r('waybill-during', 50, 4, 64.0, 'pass'), r('background-resume-2', 82, 15, 102.0, 'pass')]
        return [r('collect', 50, 5, 70.0, 'pass'), r('end', 42, 13, 97.0, 'warn'),
                r('waybill-during', 48, 10, 81.0, 'warn'), r('background-resume-2', 68, 15, 99.0, 'warn')]

    def _run_dir(self, rows, build='profile', extra=()):
        run = tempfile.TemporaryDirectory()
        self.addCleanup(run.cleanup)
        root = pathlib.Path(run.name)
        device = root / '45000000046-1' / 'oriole-33-en_US-portrait'
        device.mkdir(parents=True)
        lines = ['I flutter : MOVERA-TL BUILD mode=%s' % build]
        for row in rows:
            lines.append('I flutter : MOVERA-TL CHECK TRANSITION:%s:SMOOTH %s screen change has no freeze: frames=%d'
                         % (row['name'], row.get('smoothOutcome', 'pass').upper(), row['frames']))
        lines += list(extra) + [
            'I flutter : MOVERA-TL SUMMARY passed=9 failed=0 skipped=0 warned=3',
            'I flutter : MOVERA-TL SUMMARY-JSON []',
            'I flutter : MOVERA-TL END checks=12 failed=0 cleanup=pass offline=pass',
        ]
        (device / 'logcat').write_text('\n'.join(lines) + '\n')
        (device / 'test_result_1.xml').write_text(
            '<testsuites><testsuite name="" tests="1" failures="0" errors="0" skipped="0">'
            '<testcase name="t0"/></testsuite></testsuites>')
        (device / 'transitions.json').write_text(json.dumps(rows))
        (root / 'gcloud.txt').write_text('Instrumentation testing complete.\n')
        (root / 'testlab.json').write_text(json.dumps([
            {'axis_value': 'oriole-33-en_US-portrait', 'outcome': 'Passed', 'test_details': '--'}]))
        return root

    def _verdict(self, root):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rc = testlab_summary.verdict(str(root), '0', 'profile')
        return rc, out.getvalue()

    def test_the_rule_on_the_run_45_and_46_numbers(self):
        judge = testlab_summary.judge_frames
        for mode in ('profile', 'release'):
            # Run 46: all three are a WARN.
            self.assertEqual(judge(48, 10, 81.0, mode), 'warn')   # waybill-during 21%
            self.assertEqual(judge(68, 15, 99.0, mode), 'warn')   # background-resume-2 22%
            self.assertEqual(judge(42, 13, 97.0, mode), 'warn')   # end 31%
            self.assertEqual(judge(57, 12, 88.0, mode), 'warn')   # run 45 collect 21%
            # The same changes in the other run: under the warn limit.
            self.assertEqual(judge(82, 15, 102.0, mode), 'pass')  # background-resume-2 18%
            self.assertEqual(judge(50, 5, 70.0, mode), 'pass')    # collect 10%
            self.assertEqual(judge(46, 6, 71.0, mode), 'pass')    # end 13%
            self.assertEqual(judge(50, 4, 64.0, mode), 'pass')    # waybill-during 8%

    def test_the_fail_limits(self):
        judge = testlab_summary.judge_frames
        self.assertEqual(judge(100, 40, 60.0, 'profile'), 'fail')
        self.assertEqual(judge(60, 22, 60.0, 'profile'), 'fail')
        self.assertEqual(judge(100, 35, 60.0, 'profile'), 'warn')   # exactly 35% is not over
        self.assertEqual(judge(59, 40, 60.0, 'profile'), 'warn')    # too few frames to fail
        self.assertEqual(judge(3, 1, 20.0, 'profile'), 'warn')      # over 20% at any frame count
        self.assertEqual(judge(50, 10, 60.0, 'profile'), 'pass')    # exactly 20% is not over
        self.assertEqual(judge(5, 0, 250.0, 'profile'), 'fail')
        self.assertEqual(judge(80, 0, 200.0, 'profile'), 'pass')
        self.assertEqual(judge(0, 0, 0.0, 'profile'), 'pass')
        self.assertEqual(judge(100, 40, 60.0, None), 'fail')        # unknown build: strict

    def test_debug_stays_warn_only(self):
        judge = testlab_summary.judge_frames
        self.assertEqual(judge(100, 40, 60.0, 'debug'), 'warn')
        self.assertEqual(judge(5, 0, 250.0, 'debug'), 'warn')
        self.assertEqual(judge(40, 12, 60.0, 'debug'), 'warn')
        self.assertEqual(judge(9, 9, 60.0, 'debug'), 'pass')
        self.assertEqual(judge(40, 8, 60.0, 'debug'), 'pass')

    def test_run_46_passes_the_verdict_with_three_warnings(self):
        root = self._run_dir(self._rows(46))
        self.assertEqual(testlab_summary.verdict_reasons(str(root), '0', 'profile'), [])
        rc, printed = self._verdict(root)
        self.assertEqual(rc, 0, printed)
        self.assertNotIn('::error::', printed)
        warning = [l for l in printed.splitlines() if l.startswith('::warning::')]
        self.assertEqual(len(warning), 1, printed)
        for name in ('end', 'waybill-during', 'background-resume-2'):
            self.assertIn('TRANSITION:%s:SMOOTH' % name, warning[0])
        self.assertNotIn('TRANSITION:collect:SMOOTH', warning[0])
        self.assertIn('3 SMOOTH check(s) over the warn limit', warning[0])
        last = printed.splitlines()[-1]
        self.assertIn('profile build: SMOOTH counts (FAIL: a frame > 200 ms or > 35% missed with >= 60 '
                      'frames; WARN: > 20% missed)', last)
        self.assertNotIn('SMOOTH counted', printed)

    def test_run_45_passes_the_verdict_with_one_warning(self):
        rc, printed = self._verdict(self._run_dir(self._rows(45)))
        self.assertEqual(rc, 0, printed)
        self.assertIn('1 SMOOTH check(s) over the warn limit', printed)
        self.assertIn('TRANSITION:collect:SMOOTH', printed)

    def test_a_fail_row_fails_the_verdict(self):
        for row, why in ((self._row('pickup', 100, 40, 60.0, 'fail'), '40% of 100'),
                         (self._row('pickup', 30, 1, 250.0, 'fail'), '250 ms')):
            with self.subTest(why):
                root = self._run_dir(self._rows(46) + [row])
                reasons = testlab_summary.verdict_reasons(str(root), '0', 'profile')
                self.assertEqual(len(reasons), 1, reasons)
                self.assertIn('check(s) FAIL: TRANSITION:pickup:SMOOTH', reasons[0])
                self.assertEqual(self._verdict(root)[0], 1)

    def test_a_row_over_the_fail_limit_without_a_fail_line_fails(self):
        # The tool has the same numbers as the harness: a harness that wrote
        # WARN or PASS for a row over the FAIL limit does not pass.
        for outcome in ('warn', 'pass'):
            for row in (self._row('pickup', 100, 40, 60.0, outcome), self._row('pickup', 30, 1, 250.0, outcome)):
                with self.subTest((outcome, row['worstMs'])):
                    reasons = testlab_summary.verdict_reasons(str(self._run_dir([row])), '0', 'profile')
                    self.assertEqual(len(reasons), 1, reasons)
                    self.assertIn('over the FAIL limit without a FAIL line: pickup', reasons[0])
        # Debug: the same row is a WARN, nothing to fail.
        debug = self._run_dir([self._row('pickup', 100, 40, 60.0, 'warn', build='debug build, indicative')],
                              build='debug')
        self.assertEqual(testlab_summary.verdict_reasons(str(debug), '0', 'debug'), [])

    def test_warn_is_still_only_for_smooth(self):
        root = self._run_dir(self._rows(46), extra=[
            'I flutter : MOVERA-TL CHECK TRANSITION:end:RELOAD WARN screen change does not reload: x'])
        reasons = testlab_summary.verdict_reasons(str(root), '0', 'profile')
        self.assertEqual(len(reasons), 1, reasons)
        self.assertIn('WARN is only for SMOOTH: TRANSITION:end:RELOAD', reasons[0])

    def test_summary_table_has_p90_jank_and_the_outcome(self):
        rows = self._rows(46) + [self._row('pickup', 100, 40, 60.0, 'fail'),
                                 self._row('old-row', 40, 2, 31.5, None)]
        del rows[-1]['p90Ms'], rows[-1]['jankMs']
        text = testlab_summary.summary_text(str(self._run_dir(rows)))
        self.assertIn('| Change | Frames | Missed | Worst ms | p90 ms | Jank ms | GET reads |', text)
        self.assertIn('| collect | 50 | 5 (10%) | 70.0 | 21.4 | 96.3 | 2 | - | 0/0 | - | PASS |', text)
        self.assertIn('| end | 42 | 13 (31%) | 97.0 | 21.4 | 96.3 | 2 | - | 0/0 | - | '
                      'WARN FRAMES (over 20% missed, not a FAIL) |', text)
        self.assertIn('| pickup | 100 | 40 (40%) | 60.0 | 21.4 | 96.3 | 2 | - | 0/0 | - | FAIL FREEZE |', text)
        # A row of an older harness (no p90, no jank, no outcome): judged by the numbers.
        self.assertIn('| old-row | 40 | 2 (5%) | 31.5 | - | - | 2 | - | 0/0 | - | PASS |', text)
        self.assertIn('FAIL: a frame > 200 ms or > 35% missed frames with >= 60 frames', text)
        self.assertIn('p90 and jank (the sum of ms over 16.7 of the missed frames) are shown only', text)

    def test_summary_lists_warns_and_what_is_near_the_limit(self):
        text = testlab_summary.summary_text(str(self._run_dir(self._rows(46))))
        self.assertIn('Build mode: profile', text)
        self.assertIn('WARN: 3 SMOOTH check(s) over the warn limit (> 20% missed frames), not a FAIL: '
                      'TRANSITION:end:SMOOTH, TRANSITION:waybill-during:SMOOTH, '
                      'TRANSITION:background-resume-2:SMOOTH', text)
        self.assertIn('Near the limit (15% or more frames missed): end 31% (13/42), '
                      'waybill-during 21% (10/48), background-resume-2 22% (15/68)', text)
        # Run 45: background-resume-2 at 18% passes but is near the limit; end (13%) is not.
        text = testlab_summary.summary_text(str(self._run_dir(self._rows(45))))
        self.assertIn('Near the limit (15% or more frames missed): collect 21% (12/57), '
                      'background-resume-2 18% (15/82)', text)
        self.assertNotIn('end 13%', text)
        calm = testlab_summary.summary_text(str(self._run_dir([self._row('collect', 50, 5, 70.0, 'pass')])))
        self.assertNotIn('Near the limit', calm)


if __name__ == '__main__':
    unittest.main()
