"""The store build workflows upload nothing and refuse a wrong build
(tool/store_build_guard.py, .github/workflows/store-build-*.yml)."""
import base64
import contextlib
import datetime
import hashlib
import importlib.util
import io
import os
import plistlib
import re
import shutil
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('store_build_guard', ROOT / 'tool/store_build_guard.py')
guard = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(guard)

SERVER = 'https://api.movera-real.se'
GOOD = {
    'PROD_API': SERVER + '/\n',
    'LIVE_API': 'https://movera-server.onrender.com',
    'MOVERA_SUPPORT_EMAIL': 'help@movera-real.se',
    'SENTRY_DSN': 'dsn',
    'BUILD_NUMBER': '205',
    'MOVERA_GOOGLE_MAP_ID': 'abc123',
}
PUBSPEC = 'name: x\nversion: 1.2.3+1\n'
MAPS_KEY = 'AIza' + 'x' * 35


def build(**change):
    return guard.build_defines({**GOOD, **change}, PUBSPEC)


# A small writer of the bundle's binary manifest (protobuf aapt.pb.XmlNode).
def field(number, data):
    data = data.encode() if isinstance(data, str) else data
    size, out = len(data), bytearray()
    while size > 127:
        out.append(size & 127 | 128)
        size >>= 7
    out.append(size)
    return bytes([number << 3 | 2]) + bytes(out) + data


def node(tag, attributes=(), children=()):
    body = field(3, tag)
    for name, value in dict(attributes).items():
        body += field(4, field(2, name) + field(3, value))
    return field(1, body + b''.join(field(5, c) for c in children))


def manifest(target='36', package=guard.PACKAGE, code='205', key=MAPS_KEY, **application):
    return node('manifest', {'package': package, 'versionName': '1.2.3', 'versionCode': code}, [
        node('uses-sdk', {'minSdkVersion': '24', 'targetSdkVersion': target}),
        node('application', application, [
            node('meta-data', {'name': 'com.google.android.geo.API_KEY', 'value': key}),
        ]),
    ])


class Quiet(unittest.TestCase):
    def setUp(self):
        out = contextlib.redirect_stdout(io.StringIO())
        self.out = out.__enter__()
        self.addCleanup(out.__exit__, None, None, None)

    def refused(self, text, call, *args, **kw):
        with self.assertRaises(guard.Refused) as why:
            call(*args, **kw)
        self.assertIn(text, str(why.exception))
        return str(why.exception)


class BuildValues(Quiet):
    def test_a_good_build_passes(self):
        d = build()
        self.assertEqual(d['MOVERA_API_BASE_URL'], SERVER)
        self.assertEqual(d['MOVERA_APP_VERSION'], '1.2.3+205')
        self.assertEqual(d['MOVERA_AUTH_REQUIRED'], 'true')

    def test_made_up_test_and_odd_servers_are_refused(self):
        for bad in ('', 'http://api.movera-real.se', 'https://', 'https://localhost', 'https://10.0.0.2',
                    'https://api.movera.example', 'https://api.demo.movera.invalid', 'https://example.com',
                    'https://movera-server.onrender.com', 'https://MOVERA-server.onrender.com./',
                    'https://movera-staging.onrender.com', 'https://demo.movera-real.se',
                    'https://api.movera-real.se/v1', 'https://a:b@movera-real.se', 'https://movera-real.se:8443',
                    'https://movera-real.se:x'):
            with self.subTest(bad), self.assertRaises(guard.Refused):
                build(PROD_API=bad)
        self.refused('test server', build, LIVE_API=SERVER)

    def test_the_support_email_must_be_real_and_is_never_printed(self):
        self.refused('support e-mail is empty', build, MOVERA_SUPPORT_EMAIL=' \n')
        for bad in ('secretname', 'secretname@', 'secretname@x.example', 'secretname@example.com'):
            self.assertNotIn('secretname', self.refused('not a usable', build, MOVERA_SUPPORT_EMAIL=bad))

    def test_build_number(self):
        for bad in ('', '0', '-1', '1.2', '1000000000', '5; ls'):
            with self.subTest(bad), self.assertRaises(guard.Refused):
                build(BUILD_NUMBER=bad)

    def test_a_demo_or_unknown_switch_is_refused(self):
        for name in ('MOVERA_QA', 'MOVERA_DEMO_ARRIVAL', 'MOVERA_DEMO_FAST_CLOCK', 'MOVERA_SKIP_ACTIVATION',
                     'MOVERA_PRODUCTION', 'MOVERA_GOOGLE_PAY', 'MOVERA_FORCE_FALLBACK_TABBAR', 'NEW_ONE'):
            self.refused(name, guard.check_defines, {**build(), name: 'true'})
        self.refused('MOVERA_AUTH_REQUIRED', guard.check_defines, {**build(), 'MOVERA_AUTH_REQUIRED': 'false'})

    def test_every_allowed_name_except_the_support_email_is_read_by_the_app(self):
        # The driver app takes the support e-mail from the server; the value is still required here.
        code = '\n'.join(p.read_text(encoding='utf-8') for p in (ROOT / 'lib').rglob('*.dart'))
        for name in guard.ALLOWED - {'MOVERA_SUPPORT_EMAIL'}:
            self.assertIn(f"'{name}'", code, name)


class FinishedBundle(Quiet):
    def check(self, data, version='1.2.3+205'):
        guard.check_manifest(list(guard.elements(data)), version)

    def test_a_good_manifest_passes_and_a_wrong_one_is_refused(self):
        self.check(manifest())
        self.assertIn('target Android API 36', self.out.getvalue())
        self.refused('Target Android version', self.check, manifest(target='35'))
        self.refused('wrong app id', self.check, manifest(package='x.y'))
        self.refused('build number', self.check, manifest(code='1'))
        self.refused('debuggable', self.check, manifest(debuggable='true'))
        self.refused('testOnly', self.check, manifest(testOnly='true'))
        self.refused('Google Maps key', self.check, manifest(key='MISSING_MAPS_API_KEY'))

    def test_compiled_server_address(self):
        guard.check_code(b'..' + SERVER.encode() + b'..', SERVER)
        self.refused('does not contain', guard.check_code, b'nothing', SERVER)
        self.refused('test server', guard.check_code, SERVER.encode() + b'movera-server.onrender.com', SERVER)


@unittest.skipUnless(shutil.which('keytool') and shutil.which('jarsigner'), 'needs the Java tools')
class SigningKey(Quiet):
    @classmethod
    def setUpClass(cls):
        cls.dir = tempfile.mkdtemp()
        cls.addClassCleanup(shutil.rmtree, cls.dir)
        cls.good = cls.make('good.jks', 'upload', 'CN=Someone')
        cls.sha1 = cls.fingerprint(cls.good)

    @classmethod
    def make(cls, name, alias, owner):
        path = os.path.join(cls.dir, name)
        subprocess.run(['keytool', '-genkeypair', '-noprompt', '-keystore', path, '-storetype', 'JKS', '-storepass',
                        'store-pw', '-keypass', 'key-pw', '-alias', alias, '-keyalg', 'RSA', '-keysize', '2048',
                        '-validity', '9000', '-dname', owner], check=True, capture_output=True)
        return path

    @classmethod
    def fingerprint(cls, path):
        out = subprocess.run(['keytool', '-J-Duser.language=en', '-list', '-v', '-keystore', path, '-storepass',
                              'store-pw'], check=True, capture_output=True, text=True).stdout
        return next(iter(guard.cert_sha1(out)))

    def key(self, path, expected=None, **change):
        env = {'KEY_ALIAS': 'upload', 'STORE_PASSWORD': 'store-pw', 'KEY_PASSWORD': 'key-pw', **change}
        with mock.patch.dict(os.environ, env):
            guard.check_key(path, expected or self.sha1)

    def test_the_right_key_passes_and_wrong_ones_are_refused(self):
        self.key(self.good)
        self.refused('does not open', self.key, self.good, STORE_PASSWORD='wrong-pw')
        self.refused('does not open', self.key, self.good, KEY_ALIAS='other')
        self.refused('key password is wrong', self.key, self.good, KEY_PASSWORD='wrong-pw')
        self.refused('is empty', self.key, self.good, KEY_PASSWORD='')
        self.refused('not the known Play upload key', self.key, self.good, guard.UPLOAD_CERT_SHA1)
        for owner in ('CN=Android Debug,O=Android,C=US', 'CN=Movera owner test, O=Movera'):
            path = self.make(re.sub(r'\W', '', owner) + '.jks', 'upload', owner)
            self.refused('debug or test key', self.key, path, self.fingerprint(path))

    def test_a_key_secret_without_the_key_file_is_named(self):
        # The rider run of 2026-11-23 stopped after 10 minutes with only "Failed to read key ...: null".
        path = os.path.join(self.dir, 'tiny.jks')
        Path(path).write_bytes(b'abc')
        self.refused('only 3 bytes', self.key, path)

    def test_a_whole_bundle(self):
        path = os.path.join(self.dir, 'app.aab')

        def bundle(blob, sign=True):
            with zipfile.ZipFile(path, 'w') as z:
                z.writestr('base/manifest/AndroidManifest.xml', manifest())
                z.writestr('base/lib/arm64-v8a/libapp.so', blob)
            if sign:
                subprocess.run(['jarsigner', '-keystore', self.good, '-storepass', 'store-pw', '-keypass', 'key-pw',
                                path, 'upload'], check=True, capture_output=True)
        bundle(SERVER)
        guard.check_aab(path, build(), self.sha1)
        self.refused('not the known Play upload key', guard.check_aab, path, build())
        bundle('https://api.movera.example')
        self.refused('does not contain the real server', guard.check_aab, path, build(), self.sha1)
        bundle(SERVER, sign=False)
        self.refused('not signed', guard.check_aab, path, build(), self.sha1)


class TargetVersion(Quiet):
    def test_the_target_is_read_before_the_long_build(self):
        gradle = (ROOT / 'android/app/build.gradle.kts').read_text(encoding='utf-8')
        with tempfile.TemporaryDirectory() as sdk:
            self.refused('Google Play asks 36', guard.check_target, gradle, sdk)  # no Flutter there
            source = Path(sdk, 'packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt')
            source.parent.mkdir(parents=True)
            for number, good in ((36, True), (35, False)):
                source.write_text(f'/** targetSdkVersion should be the latest. */\nval targetSdkVersion: Int = {number}\n')
                if good:
                    self.assertEqual(guard.check_target(gradle, sdk), '36')
                else:
                    self.refused('"35"', guard.check_target, gradle, sdk)
        self.refused('"35"', guard.check_target, 'targetSdk = 35\n', '')
        self.refused('not found', guard.check_target, 'x', '')


@unittest.skipUnless(shutil.which('openssl'), 'openssl is not installed')
class AppleSigning(Quiet):
    """A made-up certificate and profile with the real names; nothing here is from Apple."""

    @classmethod
    def setUpClass(cls):
        cls.dir = tempfile.mkdtemp()
        cls.addClassCleanup(shutil.rmtree, cls.dir)
        cls.p12, cls.der = cls.certificate('good')
        cls.p12_other, cls.der_other = cls.certificate('other')

    @classmethod
    def ssl(cls, *args, data=None):
        return subprocess.run(['openssl', *args], input=data, check=True, capture_output=True, cwd=cls.dir).stdout

    @classmethod
    def certificate(cls, name, cn='Apple Distribution: X Y (R6QRW3M99N)', ou=guard.TEAM, days='30', *more):
        cls.ssl('req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', name + '.key', '-out', name + '.pem',
                '-days', days, '-subj', f'/CN={cn}/OU={ou}/O=X Y/C=US')
        cls.ssl('pkcs12', '-export', '-inkey', name + '.key', '-in', name + '.pem', '-out', name + '.p12',
                '-passout', 'pass:cert-pw', *more)
        return Path(cls.dir, name + '.p12').read_bytes(), cls.ssl('x509', '-in', name + '.pem', '-outform', 'DER')

    def profile(self, der=None, rights=(), **change):
        wanted = plistlib.loads((ROOT / 'ios/Runner/Runner.entitlements').read_bytes())
        rights = {**wanted, 'aps-environment': 'production', 'get-task-allow': False,
                  'application-identifier': f'{guard.TEAM}.{guard.PACKAGE}', **dict(rights)}
        body = {'TeamIdentifier': [guard.TEAM], 'UUID': '01234567-89ab-cdef-0123-456789abcdef',
                'ExpirationDate': datetime.datetime(2099, 1, 1), 'DeveloperCertificates': [der or self.der],
                'Entitlements': {k: v for k, v in rights.items() if v is not None}, **change}
        Path(self.dir, 'p.plist').write_bytes(plistlib.dumps(body))
        return self.ssl('smime', '-sign', '-nodetach', '-binary', '-outform', 'DER', '-signer', 'good.pem',
                        '-inkey', 'good.key', '-in', 'p.plist')

    def check(self, out=None, p12=None, profile=None, **change):
        env = {'CERT_P12_BASE64': base64.encodebytes(p12 or self.p12).decode(), 'CERT_PASSWORD': 'cert-pw\n',
               'PROFILE_BASE64': base64.b64encode(profile or self.profile()).decode(), 'IMPORT_PASSWORD': 'import-pw',
               'CERT_SHA1': hashlib.sha1(self.der).hexdigest(), **change}
        here = os.getcwd()
        os.chdir(ROOT)
        try:
            with mock.patch.dict(os.environ, env):
                return guard.check_apple(out)
        finally:
            os.chdir(here)

    def test_the_right_files_give_a_manual_export_without_apple(self):
        with tempfile.TemporaryDirectory() as out:
            sha1, uuid = self.check(out)
            export = plistlib.loads(Path(out, 'export.plist').read_bytes())
            self.assertEqual(export['signingStyle'], 'manual')
            self.assertEqual(export['destination'], 'export')
            self.assertEqual(export['signingCertificate'], sha1)
            self.assertEqual(export['provisioningProfiles'], {guard.PACKAGE: uuid})
            self.assertEqual(export['teamID'], guard.TEAM)
            again = self.ssl('pkcs12', '-in', os.path.join(out, 'import.p12'), '-passin', 'pass:import-pw', '-nodes')
            self.assertIn(b'PRIVATE KEY', again)
            self.assertIn(b'BEGIN CERTIFICATE', again)
            self.assertEqual(sorted(os.listdir(out)), ['export.plist', 'facts', 'import.p12', 'profile.mobileprovision'])
        self.assertNotIn('cert-pw', self.out.getvalue())

    def test_a_wrong_certificate_is_refused(self):
        self.refused('does not open', self.check, CERT_PASSWORD='wrong')
        self.refused('PASSWORD is empty', self.check, CERT_PASSWORD='')
        self.refused('CERT_P12_BASE64 is empty', self.check, CERT_P12_BASE64='abc')
        self.refused('not the one named', self.check, CERT_SHA1='')
        self.refused('not the one named', self.check, p12=self.p12_other)
        for text, *args in (('not an "Apple Distribution"', 'Apple Development: X Y (R6QRW3M99N)'),
                            ('not of the Apple team', 'Apple Distribution: X Y (AAAAAAAAAA)', 'AAAAAAAAAA'),
                            ('has expired', 'Apple Distribution: X Y (R6QRW3M99N)', guard.TEAM, '1')):
            p12, der = self.certificate('bad', *args)
            self.refused(text, self.check, p12=p12, CERT_SHA1=hashlib.sha1(der).hexdigest())
        p12, _ = self.certificate('nokey', 'Apple Distribution: X Y (R6QRW3M99N)', guard.TEAM, '30', '-nokeys')
        self.refused('no private key', self.check, p12=p12)

    def test_a_wrong_profile_is_refused(self):
        for text, profile in (
                ('another certificate', self.profile(der=self.der_other)),
                ('not of the Apple team', self.profile(TeamIdentifier=['AAAAAAAAAA'])),
                ('not for the App Store', self.profile(ProvisionedDevices=['x'])),
                ('not for the App Store', self.profile(ProvisionsAllDevices=True)),
                ('has expired', self.profile(ExpirationDate=datetime.datetime(2020, 1, 1))),
                ('another app or team', self.profile(rights={'application-identifier': f'{guard.TEAM}.other'})),
                ('for testing', self.profile(rights={'get-task-allow': True})),
                ('aps-environment', self.profile(rights={'aps-environment': 'development'})),
                ('not an Apple profile', b'x' * 200)):
            with self.subTest(text):
                self.refused(text, self.check, profile=profile)
        # Every right the app asks for, so one added later is checked by itself.
        for name in plistlib.loads((ROOT / 'ios/Runner/Runner.entitlements').read_bytes()):
            self.refused(name, self.check, profile=self.profile(rights={name: None}))


class Workflows(unittest.TestCase):
    def test_by_hand_only_smallest_rights_and_no_upload(self):
        known = set()
        for f in (ROOT / '.github/workflows').glob('*.yml'):
            if not f.name.startswith('store-build-'):
                known |= set(re.findall(r'uses: (\S+)', f.read_text(encoding='utf-8')))
        for name in ('store-build-android.yml', 'store-build-ios.yml'):
            y = (ROOT / '.github/workflows' / name).read_text(encoding='utf-8')
            with self.subTest(name):
                code = '\n'.join(l for l in y.splitlines() if not l.lstrip().startswith('#'))
                self.assertRegex(code, r'\non:\n  workflow_dispatch:\n    inputs:\n(?:      .*\n|        .*\n)+\npermissions:\n  contents: read\n')
                self.assertEqual(code.count('permissions:'), 1)
                self.assertIn('[ "$GITHUB_REF" = refs/heads/main ] ||', code)
                self.assertLess(code.index('GITHUB_REF'), code.index('secrets.'))
                # Signing secrets: only in the GitHub Environment, under names that exist nowhere else.
                self.assertEqual(code.count('runs-on:'), 1)
                self.assertIn('\n    environment: store-build\n    steps:\n', code)
                self.assertLess(code.index('for n in STORE_'), code.index('actions/checkout'))
                store = set(re.findall(r'(?:secrets|vars)\.(STORE_\w+)', code))
                self.assertEqual(set(re.search(r'for n in (STORE_.*); do', code).group(1).split()), store)
                open_names = {'SENTRY_DSN', 'IOS_MAPS_API_KEY', 'ANDROID_MAPS_API_KEY', 'MAPS_API_KEY'}
                self.assertEqual(set(re.findall(r'secrets\.(\w+)', code)) - store - open_names, set())
                for f in (ROOT / '.github/workflows').glob('*.yml'):
                    if not f.name.startswith('store-build-'):
                        self.assertNotRegex(f.read_text(encoding='utf-8'), r'(secrets|vars)\.STORE_', f.name)
                # Nothing is made or renewed at Apple.
                for word in ('allowProvisioningUpdates', 'authenticationKey', 'ensure_bundle_id', 'match', 'cert ', 'sigh'):
                    self.assertNotIn(word, code)
                self.assertEqual(set(re.findall(r'fastlane (?:-v )?_?([0-9.]+)_?', code)), {'2.243.0'} if 'ios' in name else set())
                if 'android' in name:
                    self.assertLess(code.index('store_build_guard.py target'), code.index('flutter build'))
                    self.assertLess(code.index('store_build_guard.py key'), code.index('flutter build'))
                else:
                    self.assertLess(code.index('store_build_guard.py apple\n'), code.index('flutter build'))
                    self.assertLess(code.index('check_bundle_id'), code.index('flutter build'))
                for word in ('ios upload', 'upload_to', 'altool', 'notarytool', 'sentry-cli', 'androidpublisher',
                             '<string>upload</string>', 'supply', 'curl', 'main_staging', 'MOVERA_FLAVOR=staging'):
                    self.assertNotIn(word, code)
                uses = re.findall(r'uses: ([^@\s]+)@(\S+)', code)
                self.assertTrue({a for a, _ in uses} <= {k.split('@')[0] for k in known}, 'only actions this repository uses')
                for action, version in uses:
                    if not action.startswith('actions/'):
                        self.assertRegex(version, r'^[0-9a-f]{40}$', 'pinned to one commit')
                self.assertEqual(set(re.findall(r'fastlane .*\bios (\w+)', code)), {'check_bundle_id'} if 'ios' in name else set())
                self.assertIn('MOVERA_SUPPORT_EMAIL: ${{ vars.MOVERA_SUPPORT_EMAIL }}', code)
                self.assertIn('retention-days: 1\n', code)
                # Every value passes the guard's one checked file; the one switch is for a test, not for the app.
                self.assertEqual(set(re.findall(r'--dart-define=(\S+)', code)) - {'STORE_BUILD_CHECK=true', 'MOVERA_APP_VERSION="$(sh'}, set())
                # The rider's own rule names the version on the command too: the same value as in the file.
                self.assertEqual(set(re.findall(r'--dart-define=(\w+)', code[code.index('flutter build'):])) - {'MOVERA_APP_VERSION'}, set())
                self.assertLess(code.index('store_build_guard.py defines'), code.index('flutter build'))
                # Secrets and inputs reach a script only through env, never pasted into the shell text.
                for line in code.splitlines():
                    if re.search(r'\$\{\{ (secrets|inputs)\.', line):
                        self.assertRegex(line, r'^ +(?:[A-Z_0-9]+|name): ')

    def test_the_apple_look_up_only_looks(self):
        lanes = (ROOT / 'ios/fastlane/Fastfile').read_text(encoding='utf-8')
        lane = re.search(r'  lane :check_bundle_id do\n(.*?)\n  end\n', lanes, re.S).group(1)
        for word in ('.create', 'create_', '.update', 'update_', '.delete', '.post', '.patch', 'produce', 'sigh', 'match'):
            self.assertNotIn(word, lane)


if __name__ == '__main__':
    unittest.main()
