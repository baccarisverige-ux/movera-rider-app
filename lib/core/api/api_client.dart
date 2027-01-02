import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:movera_rider/core/app_update/min_app_version.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/account_refusals.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/client_os_version.dart';
import 'package:movera_rider/core/constants/app_version.dart' as build;
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/preview/preview_mode.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/utils/request_id.dart';
import 'package:movera_rider/core/auth/signed_out_notice.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/contracts/trip_transitions.dart';
import 'package:movera_rider/core/observability/trace_log.dart';

class ApiClient {
  /// Fable review 2026-12-02 (S1, contract.json#biometricSignIn.deviceHeader):
  /// the install id, set by BiometricSignIn. Sent as `X-Movera-Device` on the
  /// SMS and Apple / Google sign-in only, so the server keeps this phone's
  /// Face ID and ends the other phones'.
  static String? installId;

  static Map<String, String> installHeader(String path) {
    final id = installId;
    if (id == null) return const {};
    final bare = path.split('?').first;
    return bare.endsWith('/auth/otp/verify') || bare.endsWith('/auth/provider')
        ? {'X-Movera-Device': id}
        : const {};
  }

  /// v0.18.202 step 4d (contract.json#headers.X-Movera-Client,
  /// driverNoticeGroups.clientHeader; Fable 2026-12-05): on iOS and Android
  /// every API request names the app and the phone's system, e.g.
  /// `MoveraRider/1.4.0 (iOS 26.1)`, so the server can say "iPhone" or
  /// "Android phone" in a signed-in-elsewhere notice. Built only from the
  /// platform and the app version: nothing personal (no device name the
  /// person set, no advertising id). Null on the web: never sent there.
  static String? moveraClient = clientHeaderValue(
    platform: MinAppVersion.platform,
    appVersion: build.appVersion,
    osVersion: clientOsVersion(),
  );

  static Map<String, String> get clientHeader {
    final value = moveraClient;
    return value == null ? const {} : {'X-Movera-Client': value};
  }

  /// The header's value (contract form; at most 120 characters), or null.
  static String? clientHeaderValue({
    required String? platform,
    required String appVersion,
    required String? osVersion,
  }) {
    final system = switch (platform) {
      'ios' => 'iOS',
      'android' => 'Android',
      _ => null,
    };
    if (system == null) return null;
    final core = appVersion.trim().split('+').first;
    final version = RegExp(r'^\d+\.\d+\.\d+$').hasMatch(core) ? core : 'dev';
    final os = osVersion == null
        ? null
        : RegExp(r'\d+(\.\d+){0,2}').firstMatch(osVersion)?.group(0);
    final value = 'MoveraRider/$version ($system${os == null ? '' : ' $os'})';
    return value.length <= 120 ? value : null;
  }

  /// `X-Api-Version` on every request: `contract.json#headers` (v0.5).
  static const apiVersion = '0.5';

  /// J10: `X-Contract-Version` on every request, the contract copy's
  /// version, as the driver app sends it (contract v0.18.8
  /// `arrivedWaiting.pin.compat`: "send the header X-Contract-Version
  /// (e.g. 0.18.8)"). New fields go only to apps at or above the version
  /// that added them (v0.18.84 `debtModel.oldApps`: `Quote.walletDebt`).
  static const contractVersion = TripStateMachine.contractVersion;

  ApiClient({
    http.Client? client,
    AppEnv? env,
    TokenStore? tokens,
    Future<void> Function()? onSessionExpired,
    Duration? requestTimeout,
    PreviewMode? preview,
  }) : _preview = preview ?? PreviewMode.current,
       _env = env ?? AppEnv.current,
       _client = client ?? _defaultClient(env ?? AppEnv.current),
       _tokens = tokens,
       _onSessionExpired = onSessionExpired,
       requestTimeout =
           requestTimeout ??
           ((env ?? AppEnv.current).allowsMockTransport
               ? mockTransportTimeout
               : liveServerTimeout);

  /// How long one request to the in-process mock may take (demo, dev, test).
  /// Contract v0.18.25 `previewSession`: in an admin preview no write
  /// leaves the app.
  final PreviewMode _preview;

  /// How long one request to the in-process mock may take (demo, dev, test).
  static const mockTransportTimeout = Duration(seconds: 15);

  /// How long one request to movera-server may take on the contract wire.
  /// The live test week runs on a small instance that sleeps when idle and
  /// answers its first request after it wakes in 30-50 s; a 15 s limit
  /// turned that wake into "Couldn't reach Movera" on every screen.
  static const liveServerTimeout = Duration(seconds: 30);

  static http.Client _defaultClient(AppEnv env) {
    return env.allowsMockTransport
        ? InProcessMockClient(
            persistSafety: true,
            persistRides: true,
            legRouteSample: true,
          )
        : http.Client();
  }

  bool get usesMockTransport => _client is InProcessMockClient;

  /// Whether the booking calls (quotes, trips, cancel, end-early, rating,
  /// the trip lists) use the contract wire (openapi.yaml, v0.5): true in
  /// staging and production, which talk to movera-server only. The demo,
  /// dev and test builds keep the in-process mock's older dialect
  /// (`rideType`, `{quote}`, `{ride}`), which their tests are written to.
  bool get contractWire => !_env.allowsMockTransport;

  /// The path of trip [tripId] (and its command [segment]): contract
  /// `/trips/{tripId}` on the contract wire; the mock serves the older
  /// `/rides/{id}` (movera-server keeps that alias only for read and cancel).
  String tripPath(String tripId, [String? segment]) {
    final base = contractWire ? '/api/v1/trips' : '/api/v1/rides';
    final id = contractWire ? Uri.encodeComponent(tripId) : tripId;
    return segment == null ? '$base/$id' : '$base/$id/$segment';
  }

  final http.Client _client;
  final AppEnv _env;
  final TokenStore? _tokens;
  final Future<void> Function()? _onSessionExpired;
  Future<_Refresh>? _refreshInFlight;
  String? _expiredAccess;

  /// The limit for one request (a GET is tried twice on a timeout).
  final Duration requestTimeout;
  Duration get _timeout => requestTimeout;

  /// Contract v0.15.0 `auth.slowStart.waitSeconds` (owner 2026-10-29,
  /// decision 1): a sleeping server answers its first request after about
  /// 50 s, so the sign-in calls (and the waiting list) wait up to 60 s.
  static const signInTimeout = Duration(seconds: 60);

  static const _slowStartPaths = {
    '/api/v1/auth/otp/request',
    // v0.18.189 (contract.json#biometricSignIn.refresh): no bearer; its 401 is a refusal.
    '/api/v1/auth/biometric/refresh',
    '/api/v1/auth/otp/verify',
    '/api/v1/auth/provider',
    '/api/v1/auth/waitlist',
  };

  /// Sign-in calls: their 401 means wrong credentials, never an expired
  /// session, whatever token the request happened to carry.
  static const _signInPaths = {
    '/api/v1/auth/otp/request',
    // v0.18.189 (contract.json#biometricSignIn.refresh): no bearer; its 401 is a refusal.
    '/api/v1/auth/biometric/refresh',
    '/api/v1/auth/otp/verify',
    '/api/v1/auth/provider',
  };

  /// Contract v0.18.2 `auth.beforeSignIn.allowed` (owner 2026-10-30, "Yes,
  /// stop it (Recommended)"): the only calls that need no bearer token.
  /// Telemetry goes through its own sink, not this client.
  static const _noSessionPaths = {
    '/api/v1/auth/otp/request',
    // v0.18.189 (contract.json#biometricSignIn.refresh): no bearer; its 401 is a refusal.
    '/api/v1/auth/biometric/refresh',
    '/api/v1/auth/otp/verify',
    '/api/v1/auth/provider',
    '/api/v1/auth/refresh',
    '/api/v1/auth/waitlist',
    '/api/v1/auth/test-accounts',
  };

  /// Whether [path] (query ignored) needs the rider's bearer token.
  static bool needsSession(String path) {
    final query = path.indexOf('?');
    final bare = query < 0 ? path : path.substring(0, query);
    return !_noSessionPaths.contains(bare) &&
        !bare.startsWith('/api/v1/telemetry/') &&
        // v0.18.5 auth.beforeSignIn.allowed: GET /legal/{country}.
        !bare.startsWith('/api/v1/legal/');
  }

  /// v0.18.2 `auth.beforeSignIn`: on the contract wire, with no stored
  /// session, a call that needs a bearer token is not sent at all (live:
  /// /rider/config, its stream, zones, profile and content answered 401
  /// dozens of times a minute on the Sign in screen). The caller gets the
  /// same `401` it would have got, without the request, and nothing is
  /// logged for it.
  ApiError? _withoutSession(String path, String? access, String requestId) {
    if (!contractWire || _tokens == null) return null;
    if (access != null && access.isNotEmpty) return null;
    if (!needsSession(path)) return null;
    return ApiError(
      code: noSessionCode,
      message: 'Not signed in',
      requestId: requestId,
      statusCode: 401,
    );
  }

  /// [ApiError.code] of a call held back because no rider is signed in.
  static const noSessionCode = 'no_session';

  final AccountRefusals _refusals = AccountRefusals();

  /// The rider is back in the app: a read refused for a block is sent again.
  void askAgain() => _refusals.clear();

  /// Job 19: a 403 `account_suspended` on a call of the rider who is still
  /// signed in shows the blocked screen. A sign-in keeps its own text.
  Future<ApiError> _noteRefusal(
    String method,
    String path,
    ApiError error,
    String? access,
  ) async {
    if (error.statusCode != 403 ||
        error.detail != 'account_suspended' ||
        _signInPaths.contains(path)) {
      return error;
    }
    // Signed out (or somebody else) meanwhile: not about this rider.
    if (_tokens != null && await _tokens.readAccess() != access) return error;
    _refusals.refused(path, error, hold: method == 'GET');
    return error;
  }

  Future<Map<String, dynamic>> get(String path) => _send('GET', path);

  /// A Server-Sent Events GET (contract §4, e.g. `/rider/config/stream`):
  /// the stream's lines, with the session's token and `Last-Event-ID`. An
  /// answer of 400 or more is an [ApiError]; the caller reconnects.
  Future<Stream<String>> openEventStream(
    String path, {
    String? lastEventId,
  }) async {
    final requestId = newRequestId();
    final access = await _tokens?.readAccess();
    final held =
        _withoutSession(path, access, requestId) ?? _refusals.heldFor(path);
    if (held != null) throw held;
    final request = http.Request('GET', Uri.parse('${_env.apiBaseUrl}$path'))
      ..headers.addAll({
        'Accept': 'text/event-stream',
        'X-Request-Id': requestId,
        'X-Api-Version': apiVersion,
        'X-Contract-Version': contractVersion,
        ...clientHeader,
        if (access != null) 'Authorization': 'Bearer $access',
        if (lastEventId != null) 'Last-Event-ID': lastEventId,
      });
    final response = await _client.send(request).timeout(_timeout);
    if (response.statusCode == 403) {
      final refused = await http.Response.fromStream(response);
      throw await _noteRefusal(
        'GET',
        path,
        _errorFromResponse(refused, requestId),
        access,
      );
    }
    if (response.statusCode >= 400) {
      await response.stream.drain<void>();
      // R3 (`realtime.connectedRule`): a refused stream keeps the server's
      // Retry-After, so the caller waits at least that long.
      final retrySeconds = int.tryParse(
        response.headers['retry-after']?.trim() ?? '',
      );
      throw ApiError(
        code: 'HTTP_${response.statusCode}',
        message: 'The event stream was refused.',
        requestId: requestId,
        statusCode: response.statusCode,
        retryAfter: retrySeconds == null
            ? null
            : Duration(seconds: retrySeconds),
      );
    }
    return response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());
  }

  /// [accessToken]: sends the call as that session instead of the stored
  /// one (a session this device has already forgotten, see
  /// `AuthRepository.endRefusedSession`). Its 401 is not refreshed.
  /// [mayResend]: false once a newer sign-in came: a 401 is then not sent
  /// again with that one's token, and ends no session.
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
    String? accessToken,
    bool Function()? mayResend,
  }) {
    return _send(
      'POST',
      path,
      body: body,
      idempotencyKey: idempotencyKey,
      accessToken: accessToken,
      mayResend: mayResend,
    );
  }

  /// As [post], and the HTTP status of the answer (contract 0.18.247
  /// bookLater.sameBooked: 200 is the later ride already booked, 201 a new
  /// one; the bodies have the same shape).
  Future<({int status, Map<String, dynamic> body})> postWithStatus(
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
  }) async {
    var status = 0;
    final answer = await _send(
      'POST',
      path,
      body: body,
      idempotencyKey: idempotencyKey,
      onStatus: (code) => status = code,
    );
    return (status: status, body: answer);
  }

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
  }) {
    return _send('PATCH', path, body: body, idempotencyKey: idempotencyKey);
  }

  /// `PUT path` (v0.18.17 `PUT /rider/favourite-drivers/{driverId}`).
  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
  }) {
    return _send('PUT', path, body: body, idempotencyKey: idempotencyKey);
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
  }) {
    return _send('DELETE', path, body: body, idempotencyKey: idempotencyKey);
  }

  /// The token calls go out with now (who is signed in); null without one.
  Future<String?> readAccessToken() async => _tokens?.readAccess();

  /// A file the rider's token opens (v0.18.5 `GET /rider/trips/{tripId}/
  /// driver-photo`): the body's bytes, or null on 404. Same bearer and
  /// refresh rules as every call; the bytes are never written anywhere.
  Future<List<int>?> getBytes(String path) async {
    final requestId = newRequestId();
    final uri = Uri.parse('${_env.apiBaseUrl}$path');
    final access = await _tokens?.readAccess();
    final held =
        _withoutSession(path, access, requestId) ?? _refusals.heldFor(path);
    if (held != null) throw held;
    var used = access;
    Map<String, String> headers(String? token) => {
      'X-Request-Id': requestId,
      'X-Api-Version': apiVersion,
      'X-Contract-Version': contractVersion,
      ...clientHeader,
      if (token != null) 'Authorization': 'Bearer $token',
    };
    var response = await _getWithRetry(uri, headers(access));
    if (response.statusCode == 401 && access?.isNotEmpty == true) {
      final refresh = await _refreshAccess(access!);
      final replacement = refresh.access;
      if (replacement != null) {
        used = replacement;
        response = await _getWithRetry(uri, headers(replacement));
      }
    }
    if (response.statusCode == 404) return null;
    if (response.statusCode >= 400) {
      throw await _noteRefusal(
        'GET',
        path,
        _errorFromResponse(response, requestId),
        used,
      );
    }
    return response.bodyBytes;
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
    String? accessToken,
    bool Function()? mayResend,
    void Function(int status)? onStatus,
  }) async {
    if (_preview.active && method != 'GET') {
      PreviewMode.blocked.value++;
      throw ApiError(
        code: 'forbidden',
        reason: PreviewMode.blockedReason,
        statusCode: 403,
        message: PreviewMode.notSentText(PreviewMode.deviceLanguage),
      );
    }
    final requestId = newRequestId();
    final uri = Uri.parse('${_env.apiBaseUrl}${_preview.withDraft(path)}');
    try {
      final access = accessToken ?? await _tokens?.readAccess();
      final held =
          _withoutSession(path, access, requestId) ??
          (method == 'GET' ? _refusals.heldFor(path) : null);
      if (held != null) throw held;
      var used = access;
      final headers = <String, String>{
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'X-Request-Id': requestId,
        'X-Api-Version': apiVersion,
        'X-Contract-Version': contractVersion,
        ...installHeader(path),
        ...clientHeader,
        // v0.18.154 P16c: X-App-Version + X-App-Platform (Android / iOS).
        ...MinAppVersion.headers,
        if (access != null) 'Authorization': 'Bearer $access',
        // contract.json#headers: an Idempotency-Key on every mutation. A
        // caller that names none (a quote, a sign-out) gets one of its own
        // on the contract wire; movera-server refuses a change without it.
        if ((idempotencyKey ??
                (contractWire && method != 'GET'
                    ? newIdempotencyKey(method.toLowerCase())
                    : null))
            case final key?)
          'Idempotency-Key': key,
      };
      var response = await _request(
        method,
        uri,
        headers,
        body,
        timeout: _slowStartPaths.contains(path) ? signInTimeout : null,
      );
      if (response.statusCode == 401 &&
          accessToken == null &&
          access?.isNotEmpty == true &&
          !_signInPaths.contains(path)) {
        // An OTP rejection is not an expired session. Only requests that
        // carried an access token enter the refresh/retry path. rider-6: a
        // sign-in call can carry an earlier session's token (web keeps it in
        // sessionStorage across a reload), so its 401 is still a wrong code.
        final refresh = await _refreshAccess(access!);
        final replacement = refresh.access;
        if (refresh.unavailable) {
          // Offline, timed out or a server fault: the refresh token may still
          // be good, so the rider stays signed in and the caller sees an
          // ordinary network error it can retry.
          throw ApiError(
            code: 'NETWORK',
            message: L10n.current.apiUnreachable,
            requestId: requestId,
          );
        }
        final wanted = mayResend?.call() ?? true;
        if (replacement != null && wanted) {
          used = replacement;
          response = await _request(method, uri, {
            ...headers,
            'Authorization': 'Bearer $replacement',
          }, body);
        }
        // G12: a refresh dropped by a sign-out ends no session: the rider
        // already signed out, and may have signed in again since.
        if (!wanted || refresh.cause == signedOutCause) {
          // The call fails with its own 401 below.
        } else if (replacement == null || response.statusCode == 401) {
          await _expireSession(
            replacement ?? access,
            cause: replacement == null ? refresh.cause : 'retry_401',
            // v0.18.5 auth.signedOut: only a refresh the server answered
            // 401 tells the rider why on the sign-in screen.
            notice: replacement == null && refresh.cause == 'refresh_401'
                ? SignedOutNotice.sessionRefused(refresh.reason)
                : null,
          );
        }
      }
      // rider-r4-32: how far this device's clock is from the server's.
      ServerClock.observeDateHeader(response.headers['date']);
      AppLog.info(
        'api.$method',
        extra: {
          'path': path,
          'requestId': requestId,
          'status': response.statusCode,
        },
      );
      if (response.statusCode >= 400) {
        // v0.18.154 P16c: 426 app_update_required shows "Update Movera to
        // continue" (never during a live ride).
        if (response.statusCode == 426) {
          MinAppVersion.markServerSaid(_bodyMap(response.body));
        }
        throw await _noteRefusal(
          method,
          path,
          _errorFromResponse(response, requestId),
          used,
        );
      }
      onStatus?.call(response.statusCode);
      if (response.body.isEmpty) return {'requestId': requestId};
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
      return {'data': decoded, 'requestId': requestId};
    } on TimeoutException {
      AppLog.error(
        'api.timeout',
        extra: {'path': path, 'requestId': requestId},
      );
      throw ApiError(
        code: 'TIMEOUT',
        message: 'Request timed out',
        requestId: requestId,
      );
    }
  }

  /// v0.18.193 (contract.json#diagnosticTrace, area net): every call is
  /// traced as method, route template, status and ms (never a body); a ride
  /// call is a ride step too.
  Future<http.Response> _request(
    String method,
    Uri uri,
    Map<String, String> headers,
    Map<String, dynamic>? body, {
    Duration? timeout,
  }) async {
    final watch = Stopwatch()..start();
    try {
      final response = await _requestRaw(
        method,
        uri,
        headers,
        body,
        timeout: timeout,
      );
      TraceLog.instance.net(
        method,
        uri.path,
        response.statusCode,
        watch.elapsedMilliseconds,
      );
      return response;
    } on TimeoutException {
      TraceLog.instance.net(
        method,
        uri.path,
        'timeout',
        watch.elapsedMilliseconds,
      );
      rethrow;
    } catch (e) {
      TraceLog.instance.net(
        method,
        uri.path,
        'offline',
        watch.elapsedMilliseconds,
        error: e,
      );
      rethrow;
    }
  }

  Future<http.Response> _requestRaw(
    String method,
    Uri uri,
    Map<String, String> headers,
    Map<String, dynamic>? body, {
    Duration? timeout,
  }) async {
    if (method == 'GET') {
      return _getWithRetry(uri, headers);
    } else if (method == 'DELETE') {
      return _client
          .send(http.Request('DELETE', uri)..headers.addAll(headers))
          .then(http.Response.fromStream)
          .timeout(_timeout);
    } else {
      final request = http.Request(method, uri)
        ..headers.addAll(headers)
        ..body = jsonEncode(body ?? {});
      return _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout ?? _timeout);
    }
  }

  Future<_Refresh> _refreshAccess(String failedAccess) async {
    final active = _refreshInFlight;
    if (active != null) return active;
    final pending = _performRefresh(failedAccess);
    _refreshInFlight = pending;
    try {
      return await pending;
    } finally {
      _refreshInFlight = null;
    }
  }

  /// Only a definitive answer from the refresh endpoint ends the session.
  /// Anything that says nothing about the token itself (no network, timeout,
  /// 5xx, 429, an unreadable 200) keeps the tokens for a later retry.
  Future<_Refresh> _performRefresh(String failedAccess) async {
    // G12 / G15: a sign-out from here on drops the answer. Noted first,
    // before the token reads: a sign-out while one of them waits is missed
    // otherwise (the old refresh token, read before the wipe, is sent).
    final signOutsBefore = signOutsOf(_tokens);
    final current = await _tokens?.readAccess();
    if (current != null && current != failedAccess) {
      return _Refresh.refreshed(current);
    }
    final refresh = await _tokens?.readRefresh();
    if (refresh == null || refresh.isEmpty) {
      // RIDER-KEYCHAIN: the Keychain could not be read (iOS, locked before
      // the first unlock): that says nothing about the session. The tokens
      // stay, the rider stays signed in, and the call is tried again later.
      if (tokensUnreadable(_tokens)) {
        AppLog.warning('api.refresh_tokens_unreadable');
        return const _Refresh.unavailable();
      }
      return const _Refresh.rejected('no_refresh_token');
    }
    // Contract v0.18.5 `auth.tokens.refreshRetry` (G1-B6): one refresh at a
    // time ([_refreshAccess]); an answer lost on the way (no response at
    // all) is asked again at once with the SAME refresh token, well inside
    // the server's 60 s retry window. A 5xx or 429 is an answer: kept for a
    // later try, never resent in a loop.
    for (var attempt = 1; ; attempt++) {
      final http.Response response;
      try {
        response = await _client
            .post(
              Uri.parse('${_env.apiBaseUrl}/api/v1/auth/refresh'),
              headers: {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
                // v0.18.202 step 4d: the token refresh names the app too.
                ...clientHeader,
              },
              body: jsonEncode({'refreshToken': refresh}),
            )
            .timeout(_timeout);
      } catch (error) {
        AppLog.warning(
          'api.refresh_unavailable',
          extra: {'error': error.runtimeType.toString(), 'attempt': attempt},
        );
        if (attempt < refreshAttempts) continue;
        return const _Refresh.unavailable();
      }
      try {
        final status = response.statusCode;
        if (status == 400 || status == 401 || status == 403) {
          return _Refresh.rejected(
            'refresh_$status',
            reason: status == 401 ? _reasonOf(response) : null,
          );
        }
        if (status != 200) return const _Refresh.unavailable();
        final payload = jsonDecode(response.body);
        if (payload is! Map<String, dynamic>) {
          return const _Refresh.unavailable();
        }
        final access = payload['accessToken'];
        final nextRefresh = payload['refreshToken'];
        if (access is! String ||
            access.isEmpty ||
            nextRefresh is! String ||
            nextRefresh.isEmpty) {
          return const _Refresh.unavailable();
        }
        // G12 (K on G10): the rider signed out while this refresh was on
        // its way. Its pair is not saved (that would sign them in again
        // and clear the signed-out mark); the waiting call fails.
        if (signOutsOf(_tokens) != signOutsBefore) {
          AppLog.warning('api.refresh_after_sign_out');
          return const _Refresh.rejected(signedOutCause);
        }
        await _tokens?.save(access: access, refresh: nextRefresh);
        return _Refresh.refreshed(access);
      } catch (error) {
        AppLog.warning(
          'api.refresh_unavailable',
          extra: {'error': error.runtimeType.toString()},
        );
        return const _Refresh.unavailable();
      }
    }
  }

  /// G12: the cause of a refresh dropped because the rider signed out
  /// while it was on its way.
  static const signedOutCause = 'signed_out';

  /// How many times one refresh token is sent when no answer comes back
  /// (`auth.tokens.refreshRetry`: the first try and one retry at once).
  static const refreshAttempts = 2;

  static String? _reasonOf(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['reason'] is String) {
        return decoded['reason'] as String;
      }
    } catch (_) {
      // No JSON body: no reason line.
    }
    return null;
  }

  /// Runs once per rejected access token, so a burst of concurrent 401s
  /// does not clear the session and open Sign in several times.
  Future<void> _expireSession(
    String failedAccess, {
    required String? cause,
    SignedOut? notice,
  }) async {
    if (_expiredAccess == failedAccess) return;
    _expiredAccess = failedAccess;
    if (notice != null) SignedOutNotice.current.value = notice;
    // Why the rider was signed out (never the tokens), so a real expiry can
    // be told apart from a reload that only lost the session.
    AppLog.warning(
      'auth.session_expired',
      extra: {'cause': cause ?? 'unknown'},
    );
    await _tokens?.clear();
    await _onSessionExpired?.call();
  }

  ApiError _errorFromResponse(http.Response response, String requestId) {
    String code = 'HTTP_${response.statusCode}';
    String message = 'Request failed';
    String? reason;
    Map<String, dynamic>? projection;
    List<String>? details;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final rawCode = decoded['code'] ?? decoded['error'];
        final rawMessage = decoded['message'];
        final rawReason = decoded['reason'];
        if (rawCode is String && rawCode.trim().isNotEmpty) {
          code = rawCode.trim();
        }
        if (rawMessage is String && rawMessage.trim().isNotEmpty) {
          message = rawMessage.trim();
        }
        if (rawReason is String && rawReason.trim().isNotEmpty) {
          reason = rawReason.trim();
        }
        // Contract errors shape: a 409 carries the current resource; the
        // pre-v0.3 mock also echoed it as `ride`.
        final rawProjection = decoded['projection'] ?? decoded['ride'];
        if (rawProjection is Map) {
          projection = Map<String, dynamic>.from(rawProjection);
        }
        final rawDetails = decoded['details'];
        if (rawDetails is List) {
          details = [for (final item in rawDetails) item.toString()];
        }
      }
    } catch (_) {
      // Non-JSON error bodies still retain the HTTP status and request id.
    }
    final retrySeconds = int.tryParse(response.headers['retry-after'] ?? '');
    return ApiError(
      code: code,
      message: message,
      requestId: requestId,
      statusCode: response.statusCode,
      retryAfter: retrySeconds == null ? null : Duration(seconds: retrySeconds),
      reason: reason,
      projection: projection,
      details: details,
    );
  }

  Future<http.Response> _getWithRetry(
    Uri uri,
    Map<String, String> headers,
  ) async {
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await _client.get(uri, headers: headers).timeout(_timeout);
      } on TimeoutException catch (error) {
        lastError = error;
      }
    }
    throw lastError ?? TimeoutException('GET retry failed');
  }
}

class _Refresh {
  const _Refresh.refreshed(String this.access)
    : unavailable = false,
      cause = null,
      reason = null;
  const _Refresh.rejected(String this.cause, {this.reason})
    : access = null,
      unavailable = false;
  const _Refresh.unavailable()
    : access = null,
      unavailable = true,
      cause = null,
      reason = null;

  final String? access;

  /// Why the refresh was refused (`refresh_401`, `no_refresh_token`, ...).
  final String? cause;

  /// The 401 reason of a refused refresh (`session_expired`, ...).
  final String? reason;

  /// The refresh endpoint could not answer; the tokens are kept.
  final bool unavailable;
}

/// The JSON object of [body], or null.
Map<String, dynamic>? _bodyMap(String body) {
  try {
    final decoded = jsonDecode(body);
    return decoded is Map<String, dynamic> ? decoded : null;
  } catch (_) {
    return null;
  }
}
