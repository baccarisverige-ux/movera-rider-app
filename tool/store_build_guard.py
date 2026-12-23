#!/usr/bin/env python3
"""Guards of the store build workflows (.github/workflows/store-build-*.yml).

The store build uploads nothing. These checks make it FAIL rather than build a
wrong file: a made-up or test server, an empty support e-mail, a demo or test
switch, a test or unknown signing key, certificate or profile, or a target
Android version Google refuses. Nothing is made or renewed at Apple.
No value of a secret, and never the support e-mail, is printed.

  store_build_guard.py defines OUT.json    checks the environment, writes the dart-defines
  store_build_guard.py key KEYSTORE        checks the upload key before the long build
  store_build_guard.py target GRADLE SDK   checks the target Android version before the build
  store_build_guard.py aab FILE DEFINES    checks the finished Android App Bundle
  store_build_guard.py code FILE DEFINES   checks the server address inside a compiled app
  store_build_guard.py apple [FOLDER]      checks the iPhone certificate and profile, writes the signing files
  store_build_guard.py entitlements FILE   checks what the signed iPhone app may do
"""
import base64
import datetime
import hashlib
import ipaddress
import json
import os
import pathlib
import plistlib
import re
import ssl
import subprocess
import sys
import tempfile
import zipfile
from urllib.parse import urlsplit

# --- this app -------------------------------------------------------------
PACKAGE = 'com.movera.rider'
# Public certificate SHA-1 of the Play upload key (made 2026-11-23, Rules
# LAUNCH-RULE.md "Android upload keys"). Not a secret. Any other key is refused.
UPLOAD_CERT_SHA1 = '6980440AB538C9FBF98972DB092FB513DAAB49D9'
# The Apple team that signs both apps (public: it is inside every signed app).
TEAM = 'R6QRW3M99N'
FIXED_DEFINES = {
    'MOVERA_FLAVOR': 'production',
    'MOVERA_AUTH_REQUIRED': 'true',
    'SENTRY_ENVIRONMENT': 'production',
}
# --------------------------------------------------------------------------

# Google Play since 31 Aug 2026: new apps and updates target Android 16 (API 36).
# https://developer.android.com/google/play/requirements/target-sdk
MIN_TARGET_SDK = 36
TEST_HOSTS = {'movera-server.onrender.com'}
PLACEHOLDER_ENDS = ('example', 'invalid', 'test', 'localhost', 'local', 'example.com', 'example.org', 'example.net')
TEST_WORDS = {'test', 'testing', 'staging', 'stage', 'demo', 'dev', 'preview', 'sandbox', 'mock', 'placeholder'}
# Copied from the environment as they are; an empty one is left out.
OPTIONAL = ('GOOGLE_CLIENT_ID_WEB', 'GOOGLE_CLIENT_ID_IOS', 'GOOGLE_SERVER_CLIENT_ID', 'APPLE_SERVICE_ID',
            'APPLE_REDIRECT_URI', 'MOVERA_GOOGLE_MAP_ID')
REQUIRED = ('MOVERA_API_BASE_URL', 'MOVERA_SUPPORT_EMAIL', 'MOVERA_APP_VERSION', 'SENTRY_DSN')
# The only names a store build may carry: a demo or test switch is never on this list.
ALLOWED = set(FIXED_DEFINES) | set(OPTIONAL) | set(REQUIRED)


class Refused(Exception):
    """The build must stop."""


def clean(value):
    return re.sub(r'[\s\x00-\x1f\x7f]', '', value or '')


def ends_as(host, ends):
    return any(host == e or host.endswith('.' + e) for e in ends)


def host_of(url):
    return (urlsplit(url).hostname or '').lower().rstrip('.')


def check_server(url, test_url=''):
    """The real server address, or Refused."""
    if not url:
        raise Refused('Repository variable MOVERA_PROD_API_URL is empty.')
    try:
        parts, port = urlsplit(url), urlsplit(url).port
    except ValueError:
        raise Refused('MOVERA_PROD_API_URL is not a web address.') from None
    host = host_of(url)
    if parts.scheme != 'https' or not host:
        raise Refused('MOVERA_PROD_API_URL must start with https://')
    if parts.username or parts.password or parts.query or parts.fragment or parts.path not in ('', '/') or port:
        raise Refused('MOVERA_PROD_API_URL must be only https://<server name>.')
    try:
        ipaddress.ip_address(host)
        raise Refused('MOVERA_PROD_API_URL is a number address, not a server name.')
    except ValueError:
        pass
    if '.' not in host or ends_as(host, PLACEHOLDER_ENDS):
        raise Refused('MOVERA_PROD_API_URL is a made-up (placeholder) address.')
    if host in TEST_HOSTS or (test_url and host == host_of(test_url)):
        raise Refused('MOVERA_PROD_API_URL is the test server.')
    if TEST_WORDS & set(re.split(r'[.-]', host)):
        raise Refused('MOVERA_PROD_API_URL has a test or demo name.')
    return url.rstrip('/')


def check_email(value):
    if not value:
        raise Refused('The support e-mail is empty: the owner must set the repository variable MOVERA_SUPPORT_EMAIL.')
    m = re.fullmatch(r"[A-Za-z0-9._%+'-]+@((?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,})", value)
    if not m or ends_as(m.group(1).lower(), PLACEHOLDER_ENDS):
        raise Refused('MOVERA_SUPPORT_EMAIL is not a usable e-mail address (the value is not printed).')
    return value


def check_build_number(value):
    if not re.fullmatch(r'[1-9][0-9]{0,8}', value):
        raise Refused('The build number must be a whole number from 1 to 999999999.')
    return value


def check_defines(defines):
    """The complete list of build values: only known names, no demo switch."""
    unknown = sorted(set(defines) - ALLOWED)
    if unknown:
        raise Refused('Not allowed in a store build (demo or unknown switch): ' + ', '.join(unknown))
    for name, value in FIXED_DEFINES.items():
        if defines.get(name) != value:
            raise Refused(f'{name} must be {value} in a store build.')
    for name in REQUIRED:
        if not defines.get(name):
            raise Refused(f'{name} is empty.')
    return defines


def build_defines(env, pubspec):
    m = re.search(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)(?:\+[0-9]+)?\s*$', pubspec, re.M)
    if not m:
        raise Refused('pubspec.yaml has no version like 1.2.3.')
    number = check_build_number(clean(env.get('BUILD_NUMBER')))
    defines = dict(FIXED_DEFINES)
    defines['MOVERA_API_BASE_URL'] = check_server(clean(env.get('PROD_API')), clean(env.get('LIVE_API')))
    defines['MOVERA_SUPPORT_EMAIL'] = check_email(clean(env.get('MOVERA_SUPPORT_EMAIL')))
    defines['MOVERA_APP_VERSION'] = f'{m.group(1)}+{number}'
    defines['SENTRY_DSN'] = clean(env.get('SENTRY_DSN'))  # its form: tool/check_sentry_dsn.sh release
    for name in OPTIONAL:
        if clean(env.get(name)):
            defines[name] = clean(env.get(name))
    if not re.fullmatch(r'[A-Za-z0-9]*', defines.get('MOVERA_GOOGLE_MAP_ID', '')):
        raise Refused('The map id may have only letters and digits.')
    if not defines.get('APPLE_REDIRECT_URI', 'https://').startswith('https://'):
        raise Refused('APPLE_REDIRECT_URI must start with https://')
    if not defines.get('GOOGLE_CLIENT_ID_IOS', '.apps.googleusercontent.com').endswith('.apps.googleusercontent.com'):
        raise Refused('GOOGLE_CLIENT_ID_IOS must end with .apps.googleusercontent.com')
    return check_defines(defines)


def run(*cmd, **kw):
    # Never echo the tool's own output: it can name the key.
    return subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, check=False, **kw)


def cert_sha1(text):
    found = {f.replace(':', '').upper() for f in re.findall(r'SHA1:\s*((?:[0-9A-Fa-f]{2}:){19}[0-9A-Fa-f]{2})', text)}
    return found


def check_cert(text, expected=None):
    if re.search(r'CN=Android Debug|CN=Movera owner test', text, re.I):
        raise Refused('This is a debug or test key, not the upload key.')
    if cert_sha1(text) != {expected or UPLOAD_CERT_SHA1}:
        raise Refused('The key is not the known Play upload key of this app (certificate SHA-1 differs).')


def check_key(path, expected=None):
    """The key opens with the saved passwords, is the known one, and can sign."""
    env = os.environ
    alias = env.get('KEY_ALIAS', '')
    for name in ('KEY_ALIAS', 'STORE_PASSWORD', 'KEY_PASSWORD'):
        if not env.get(name):
            raise Refused(f'The upload key secret for {name} is empty.')
    size = os.path.getsize(path)
    if size < 500:
        raise Refused(f'The saved key file is only {size} bytes: the secret MOVERA_RELEASE_KEYSTORE_BASE64 '
                      'does not hold the key file.')
    if alias.lower() == 'androiddebugkey':
        raise Refused('This is the Android debug key.')
    listing = run('keytool', '-J-Duser.language=en', '-list', '-v', '-keystore', path,
                  '-storepass:env', 'STORE_PASSWORD', '-alias', alias)
    if listing.returncode:
        raise Refused('The key file does not open with the saved store password and alias (or is damaged).')
    if 'PrivateKeyEntry' not in listing.stdout:
        raise Refused('The key file has no private key under the saved alias.')
    check_cert(listing.stdout, expected)
    with tempfile.TemporaryDirectory() as tmp:
        jar = os.path.join(tmp, 'try.jar')
        with zipfile.ZipFile(jar, 'w') as z:
            z.writestr('try.txt', 'try')
        signed = run('jarsigner', '-keystore', path, '-storepass:env', 'STORE_PASSWORD',
                     '-keypass:env', 'KEY_PASSWORD', jar, alias)
        if signed.returncode:
            raise Refused('The key cannot sign: the saved key password is wrong.')


# --- AndroidManifest.xml inside an App Bundle: protobuf aapt.pb.XmlNode ------
def fields(data):
    """(field number, value) pairs of one protobuf message."""
    pos = 0

    def varint():
        nonlocal pos
        out = shift = 0
        while True:
            byte = data[pos]
            pos += 1
            out |= (byte & 127) << shift
            if byte < 128:
                return out
            shift += 7

    while pos < len(data):
        tag = varint()
        kind = tag & 7
        if kind == 0:
            yield tag >> 3, varint()
        elif kind in (1, 2, 5):
            size = varint() if kind == 2 else {1: 8, 5: 4}[kind]
            if pos + size > len(data):
                raise ValueError('cut off')
            yield tag >> 3, data[pos:pos + size]
            pos += size
        else:
            raise ValueError('unknown protobuf field')


def elements(node):
    """(tag, {attribute: text}) of every element below an XmlNode."""
    for number, element in fields(node):
        if number != 1:
            continue
        name, attributes, children = '', {}, []
        for n, v in fields(element):
            if n == 3:
                name = v.decode()
            elif n == 4:
                a = dict(fields(v))
                attributes[a.get(2, b'').decode()] = a.get(3, b'').decode()
            elif n == 5:
                children.append(v)
        yield name, attributes
        for child in children:
            yield from elements(child)


def check_manifest(found, version):
    """[found]: the elements of the finished manifest."""
    def one(tag):
        return next((a for t, a in found if t == tag), {})
    manifest, application = one('manifest'), one('application')
    if manifest.get('package') != PACKAGE:
        raise Refused('The bundle has the wrong app id.')
    name, number = version.split('+')
    if manifest.get('versionName') != name or manifest.get('versionCode') != number:
        raise Refused('The bundle has the wrong version or build number.')
    target = one('uses-sdk').get('targetSdkVersion', '')
    if not target.isdigit() or int(target) < MIN_TARGET_SDK:
        raise Refused(f'Target Android version is "{target}"; Google Play asks {MIN_TARGET_SDK} or higher.')
    for flag in ('debuggable', 'testOnly'):
        if application.get(flag, 'false') != 'false':
            raise Refused(f'The bundle is {flag}.')
    meta = {a.get('name'): a.get('value', '') for t, a in found if t == 'meta-data'}
    if not re.fullmatch(r'AIza[0-9A-Za-z_-]{35}', meta.get('com.google.android.geo.API_KEY', '')):
        raise Refused('The bundle has no usable Google Maps key (blank map).')
    print(f'Bundle ok: {PACKAGE} {version}, target Android API {target}.')


def check_code(blob, server):
    if server.encode() not in blob:
        raise Refused('The compiled app does not contain the real server address.')
    for host in TEST_HOSTS:
        if host.encode() in blob:
            raise Refused('The compiled app contains the test server address.')


def check_aab(path, defines, expected=None):
    signed = run('jarsigner', '-J-Duser.language=en', '-verify', path)
    if signed.returncode or 'jar verified' not in signed.stdout:
        raise Refused('The bundle is not signed correctly.')
    check_cert(run('keytool', '-J-Duser.language=en', '-printcert', '-jarfile', path).stdout, expected)
    with zipfile.ZipFile(path) as z:
        check_manifest(list(elements(z.read('base/manifest/AndroidManifest.xml'))), defines['MOVERA_APP_VERSION'])
        libs = [n for n in z.namelist() if n.endswith('/libapp.so')]
        if not any('arm64-v8a' in n for n in libs):
            raise Refused('The bundle has no 64-bit app code.')
        for name in libs:
            check_code(z.read(name), defines['MOVERA_API_BASE_URL'])
    print('SHA-256 of the bundle:', hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest())


# --- before the long builds -------------------------------------------------
def check_target(gradle, sdk):
    """The target Android version the Gradle file will use, read before the build."""
    m = re.findall(r'^\s*targetSdk(?:Version)?\s*=?\s*([\w.]+)', gradle, re.M)
    if len(m) != 1:
        raise Refused('The target Android version is not found in the Gradle file.')
    target = m[0]
    if target == 'flutter.targetSdkVersion':
        source = pathlib.Path(sdk, 'packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt')
        found = re.search(r'\btargetSdkVersion\b[^=\n]*=\s*(\d+)', source.read_text(encoding='utf-8') if source.is_file() else '')
        target = found.group(1) if found else ''
    if not target.isdigit() or int(target) < MIN_TARGET_SDK:
        raise Refused(f'Target Android version is "{target}"; Google Play asks {MIN_TARGET_SDK} or higher.')
    return target


# --- Apple signing: a saved certificate and profile, nothing made at Apple ----
def openssl(*args, data=None):
    """Output of the first openssl that manages it. Its own words are never shown."""
    for tool in ('/usr/bin/openssl', 'openssl'):
        try:
            done = subprocess.run([tool, *args], input=data, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=False)
        except FileNotFoundError:
            continue
        if done.returncode == 0:
            return done.stdout
    return None


def unbase64(name):
    try:
        data = base64.b64decode(re.sub(r'\s', '', os.environ.get(name, '')), validate=True)
    except ValueError:
        data = b''
    if len(data) < 100:
        raise Refused(f'{name} is empty or not base64 of a file.')
    return data


def wanted_entitlements():
    wanted = plistlib.loads(pathlib.Path('ios/Runner/Runner.entitlements').read_bytes())
    return {**wanted, 'aps-environment': 'production'}


def check_entitlements(have, where):
    """Everything the app asks for is really there, and it is not a debug build."""
    for name, value in wanted_entitlements().items():
        got = have.get(name)
        ok = set(value) <= set(got if isinstance(got, list) else [got]) if isinstance(value, list) else got == value
        if not ok:
            raise Refused(f'{where} does not have {name} as the app needs it.')
    if have.get('get-task-allow'):
        raise Refused(f'{where} is for testing (get-task-allow).')
    if have.get('application-identifier') != f'{TEAM}.{PACKAGE}':
        raise Refused(f'{where} is for another app or team.')


def check_certificate(folder):
    """The saved .p12: opens, holds its private key, is Movera's own distribution certificate."""
    if not os.environ.get('CERT_PASSWORD'):
        raise Refused('STORE_IOS_CERT_PASSWORD is empty.')
    os.environ['CERT_PASSWORD'] = os.environ['CERT_PASSWORD'].strip('\r\n')
    p12 = os.path.join(folder, 'saved.p12')
    pathlib.Path(p12).write_bytes(unbase64('CERT_P12_BASE64'))
    opened = ('pkcs12', '-in', p12, '-passin', 'env:CERT_PASSWORD', '-nodes')
    pem = openssl(*opened) or openssl(*opened, '-legacy')
    os.remove(p12)
    if not pem:
        raise Refused('The saved certificate file (.p12) does not open with the saved password.')
    key = openssl('pkey', data=pem)
    public = openssl('pkey', '-pubout', data=pem)
    certs = re.findall(rb'-----BEGIN CERTIFICATE-----.+?-----END CERTIFICATE-----\n?', pem, re.S)
    mine = [c for c in certs if public and openssl('x509', '-noout', '-pubkey', data=c) == public]
    if not key or not mine:
        raise Refused('The saved certificate file has no private key that fits the certificate.')
    cert = mine[0]
    subject = openssl('x509', '-noout', '-subject', '-nameopt', 'RFC2253', data=cert).decode()
    if 'CN=Apple Distribution:' not in subject:
        raise Refused('The saved certificate is not an "Apple Distribution" certificate.')
    if not re.search(rf'(?:^|[,=])OU={TEAM}(?:,|$)', subject.strip()):
        raise Refused(f'The saved certificate is not of the Apple team {TEAM}.')
    if openssl('x509', '-noout', '-checkend', '86400', data=cert) is None:
        raise Refused('The saved certificate has expired.')
    der = ssl.PEM_cert_to_DER_cert(cert.decode())
    sha1 = hashlib.sha1(der).hexdigest().upper()
    if re.sub(r'[\s:]', '', os.environ.get('CERT_SHA1', '')).upper() != sha1:
        raise Refused('The saved certificate is not the one named in STORE_IOS_CERT_SHA1.')
    return key, cert, der, sha1


def check_profile(data, der):
    """The saved profile: this app, this team, the App Store, this certificate, not expired."""
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, 'profile')
        pathlib.Path(path).write_bytes(data)
        text = openssl('smime', '-verify', '-noverify', '-inform', 'DER', '-in', path)
    try:
        profile = plistlib.loads(text or b'')
    except Exception:
        raise Refused('The saved profile is not an Apple profile (.mobileprovision).') from None
    if profile.get('TeamIdentifier') != [TEAM]:
        raise Refused(f'The saved profile is not of the Apple team {TEAM}.')
    if 'ProvisionedDevices' in profile or profile.get('ProvisionsAllDevices'):
        raise Refused('The saved profile is not for the App Store.')
    now = datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)
    if profile['ExpirationDate'] <= now + datetime.timedelta(days=1):
        raise Refused('The saved profile has expired.')
    if der not in profile.get('DeveloperCertificates', []):
        raise Refused('The saved profile was made with another certificate.')
    check_entitlements(profile.get('Entitlements', {}), 'The saved profile')
    if not re.fullmatch(r'[0-9A-Fa-f-]{36}', profile.get('UUID', '')):
        raise Refused('The saved profile has no id.')
    return profile['UUID']


def check_apple(out=None):
    """Checks the saved signing files; with [out], writes what the export needs there."""
    with tempfile.TemporaryDirectory() as tmp:
        key, cert, der, sha1 = check_certificate(tmp)
    data = unbase64('PROFILE_BASE64')
    uuid = check_profile(data, der)
    if out is None:
        return sha1, uuid
    folder = pathlib.Path(out)
    # The older form is the one the Mac's own "security import" reads for sure.
    if openssl('pkcs12', '-export', '-out', str(folder / 'import.p12'), '-passout', 'env:IMPORT_PASSWORD',
               '-keypbe', 'PBE-SHA1-3DES', '-certpbe', 'PBE-SHA1-3DES', '-macalg', 'sha1', data=key + cert) is None:
        raise Refused('The certificate could not be prepared for signing.')
    (folder / 'profile.mobileprovision').write_bytes(data)
    (folder / 'facts').write_text(f'team={TEAM}\nuuid={uuid}\nsha1={sha1}\n', encoding='utf-8')
    (folder / 'export.plist').write_bytes(plistlib.dumps({
        'method': 'app-store-connect',
        'destination': 'export',
        'signingStyle': 'manual',
        'signingCertificate': sha1,
        'provisioningProfiles': {PACKAGE: uuid},
        'teamID': TEAM,
        'uploadSymbols': True,
        'manageAppVersionAndBuildNumber': False,
    }))
    return sha1, uuid


def main(args):
    try:
        if args[:1] == ['defines'] and len(args) == 2:
            defines = build_defines(os.environ, pathlib.Path('pubspec.yaml').read_text(encoding='utf-8'))
            with open(os.open(args[1], os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), 'w', encoding='utf-8') as f:
                json.dump(defines, f)
            print('Build values ok:', defines['MOVERA_APP_VERSION'], 'names:', ', '.join(sorted(defines)))
        elif args[:1] == ['key'] and len(args) == 2:
            check_key(args[1])
            print('Upload key ok: opens, is the known upload key, and signs.')
        elif args[:1] == ['target'] and len(args) == 3:
            print('Target Android API ok:', check_target(pathlib.Path(args[1]).read_text(encoding='utf-8'), args[2]))
        elif args[:1] == ['apple'] and len(args) in (1, 2):
            sha1, uuid = check_apple(*args[1:])
            print(f'Signing files ok: team {TEAM}, certificate SHA-1 {sha1}, profile {uuid}.')
        elif args[:1] == ['entitlements'] and len(args) == 2:
            check_entitlements(plistlib.loads(pathlib.Path(args[1]).read_bytes()), 'The signed app')
            print('Signed app ok: right app and team, push, sign-in and the other rights are there.')
        elif args[:1] == ['aab'] and len(args) == 3:
            check_aab(args[1], check_defines(json.loads(pathlib.Path(args[2]).read_text(encoding='utf-8'))))
        elif args[:1] == ['code'] and len(args) == 3:
            defines = check_defines(json.loads(pathlib.Path(args[2]).read_text(encoding='utf-8')))
            check_code(pathlib.Path(args[1]).read_bytes(), defines['MOVERA_API_BASE_URL'])
            print('Compiled app ok: it holds the real server address.')
        else:
            print(__doc__, file=sys.stderr)
            return 2
    except Refused as why:
        print(f'::error::{why}')
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
