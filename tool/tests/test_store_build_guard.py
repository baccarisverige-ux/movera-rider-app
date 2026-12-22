"""The store build workflows upload nothing and refuse a wrong build
(tool/store_build_guard.py, .github/workflows/store-build-*.yml)."""
import contextlib
import importlib.util
import io
import os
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
                for word in ('fastlane ios upload', 'upload_to', 'altool', 'notarytool', 'sentry-cli', 'androidpublisher',
                             '<string>upload</string>', 'supply', 'curl', 'main_staging', 'MOVERA_FLAVOR=staging'):
                    self.assertNotIn(word, code)
                self.assertTrue(set(re.findall(r'uses: (\S+)', code)) <= known, 'only actions this repository uses')
                self.assertEqual(set(re.findall(r'fastlane ios (\w+)', code)), {'ensure_bundle_id'} if 'ios' in name else set())
                self.assertIn('MOVERA_SUPPORT_EMAIL: ${{ vars.MOVERA_SUPPORT_EMAIL }}', code)
                self.assertIn('retention-days: 5', code)
                self.assertNotIn('--dart-define=', code)  # every value passes the guard's one checked file
                self.assertLess(code.index('store_build_guard.py defines'), code.index('flutter build'))
                # Secrets and inputs reach a script only through env, never pasted into the shell text.
                for line in code.splitlines():
                    if re.search(r'\$\{\{ (secrets|inputs)\.', line):
                        self.assertRegex(line, r'^ +(?:[A-Z_0-9]+|name): ')


if __name__ == '__main__':
    unittest.main()
