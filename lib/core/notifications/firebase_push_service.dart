import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/core/web/web_push_open.dart';
import 'package:movera_rider/core/observability/trace_log.dart';

enum PushAuthorizationStatus { authorized, provisional, denied }

/// Web push service worker shipped in `web/`. It is only registered by
/// [FlutterFirebasePushGateway.getToken], which runs only when Firebase is
/// configured, so builds without Firebase never install it.
const String moveraFirebaseMessagingServiceWorker = 'firebase-messaging-sw.js';

FirebaseOptions _firebaseOptions(AppEnv environment) {
  return FirebaseOptions(
    apiKey: environment.firebaseApiKey,
    appId: environment.firebaseAppId,
    messagingSenderId: environment.firebaseMessagingSenderId,
    projectId: environment.firebaseProjectId,
  );
}

@pragma('vm:entry-point')
Future<void> moveraFirebaseMessagingBackgroundHandler(
  RemoteMessage message,
) async {
  final environment = AppEnv.current;
  if (!environment.hasFirebaseConfig) return;
  // An iPhone aborts on another platform's app id (TestFlight crash 2026-11-24).
  if (!kIsWeb &&
      defaultTargetPlatform == TargetPlatform.iOS &&
      !environment.firebaseAppId.contains(':ios:')) {
    return;
  }
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: _firebaseOptions(environment));
  }
  // Background delivery is a wake-up signal only. Ride state remains
  // authoritative from the backend and is reconciled after the Rider opens
  // the notification/app.
}

abstract interface class FirebasePushGateway {
  Future<void> initialize(AppEnv environment);
  Future<PushAuthorizationStatus> requestPermission();
  Future<void> ensureAppleTransportReady();
  Future<String?> getToken({String? vapidKey});
  Stream<String> get onTokenRefresh;
  Stream<PushPayload> get onForegroundMessage;
  Stream<PushPayload> get onOpenedMessage;
  Future<PushPayload?> getInitialMessage();
  Future<void> deleteToken();
}

class FlutterFirebasePushGateway implements FirebasePushGateway {
  FlutterFirebasePushGateway({FirebaseMessaging? messaging})
    : _messagingOverride = messaging;

  final FirebaseMessaging? _messagingOverride;
  FirebaseMessaging get _messaging =>
      _messagingOverride ?? FirebaseMessaging.instance;

  @override
  Future<void> initialize(AppEnv environment) async {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: _firebaseOptions(environment));
    }
    if (!kIsWeb) {
      FirebaseMessaging.onBackgroundMessage(
        moveraFirebaseMessagingBackgroundHandler,
      );
    }
  }

  @override
  Future<PushAuthorizationStatus> requestPermission() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    TraceLog.instance.record('perm', 'permission', {
      'type': 'push',
      'state': settings.authorizationStatus.name,
    });
    switch (settings.authorizationStatus) {
      case AuthorizationStatus.authorized:
        return PushAuthorizationStatus.authorized;
      case AuthorizationStatus.provisional:
        return PushAuthorizationStatus.provisional;
      case AuthorizationStatus.denied:
      case AuthorizationStatus.deniedPermanently:
      case AuthorizationStatus.notDetermined:
        return PushAuthorizationStatus.denied;
    }
  }

  @override
  Future<void> ensureAppleTransportReady() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.iOS &&
            defaultTargetPlatform != TargetPlatform.macOS)) {
      return;
    }
    // v0.18.156: up to 10 s (was 2 s): right after the permission APNs can
    // take several seconds to give the first token on a real iPhone.
    for (var attempt = 0; attempt < 50; attempt += 1) {
      final token = await _messaging.getAPNSToken();
      if (token != null && token.trim().isNotEmpty) return;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    throw const PushRegistrationException('APNs token is not available yet.');
  }

  @override
  Future<String?> getToken({String? vapidKey}) => _messaging.getToken(
    vapidKey: vapidKey,
    // Relative to the page's <base href>, so the worker also registers
    // when the app is served from a sub-path such as /movera-rider-app/.
    // The Firebase default (/firebase-messaging-sw.js at the origin root)
    // does not exist there.
    serviceWorkerScriptPath: kIsWeb
        ? moveraFirebaseMessagingServiceWorker
        : null,
  );

  @override
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;

  /// The push kind from its data (`kind` or `type`), for the trace only.
  static String? _traceKind(RemoteMessage m) {
    final kind = m.data['kind'] ?? m.data['type'];
    return kind is String ? kind : null;
  }

  @override
  Stream<PushPayload> get onForegroundMessage => FirebaseMessaging.onMessage
      .map((m) {
        // v0.18.193 (contract.json#diagnosticTrace, area push).
        TraceLog.instance.push(
          'received',
          type: _traceKind(m),
          sound:
              m.notification?.apple?.sound?.name ??
              m.notification?.android?.sound,
        );
        return m;
      })
      .map(_payloadFromRemoteMessage)
      .where((payload) => payload != null)
      .cast<PushPayload>();

  @override
  Stream<PushPayload> get onOpenedMessage => kIsWeb
      // Contract v0.18.3 (R7): FlutterFire has no tap event on the web; the
      // service worker tells the page (lib/core/web/web_push_open.dart).
      ? webPushOpens()
      : FirebaseMessaging.onMessageOpenedApp
            .map((m) {
              TraceLog.instance.push('opened', type: _traceKind(m));
              return m;
            })
            .map(_payloadFromRemoteMessage)
            .where((payload) => payload != null)
            .cast<PushPayload>();

  @override
  Future<PushPayload?> getInitialMessage() async {
    if (kIsWeb) return takeWebLaunchPush();
    final message = await _messaging.getInitialMessage();
    return message == null ? null : _payloadFromRemoteMessage(message);
  }

  PushPayload? _payloadFromRemoteMessage(RemoteMessage message) {
    try {
      return PushPayload.fromMap(
        message.data,
        messageId: message.messageId,
        title: message.notification?.title,
        body: message.notification?.body,
        sentAt: message.sentTime,
      );
    } on FormatException catch (error) {
      AppLog.warning(
        'push.payload_rejected',
        extra: {'messageId': message.messageId ?? '', 'reason': error.message},
      );
      return null;
    }
  }

  @override
  Future<void> deleteToken() => _messaging.deleteToken();
}

class FirebasePushService implements PushService {
  FirebasePushService({
    required ApiClient api,
    required AppEnv environment,
    FirebasePushGateway? gateway,
  }) : _api = api,
       _environment = environment,
       _gateway = gateway ?? FlutterFirebasePushGateway();

  /// Contract v0.18.3 (R7): the public Firebase settings when the build has
  /// none of its own (no key in the repository).
  static const configPath = '/api/v1/push/config?app=rider';

  final ApiClient _api;
  final AppEnv _environment;
  final FirebasePushGateway _gateway;
  final StreamController<PushPayload> _foreground =
      StreamController<PushPayload>.broadcast();
  final StreamController<PushPayload> _opened =
      StreamController<PushPayload>.broadcast();
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<PushPayload>? _foregroundSub;
  StreamSubscription<PushPayload>? _openedSub;
  String? _registeredToken;
  PushPayload? _initialMessage;
  bool _initialRead = false;
  bool _initialTaken = false;

  @override
  Stream<PushPayload> get foregroundMessages => _foreground.stream;

  @override
  Stream<PushPayload> get openedMessages => _opened.stream;

  /// The build's own Firebase settings (MOVERA_FIREBASE_* defines), else
  /// the server's `GET /push/config?app=rider` (contract v0.18.3, R7).
  ///
  /// M5 (pilot minimum, 2026-11-19): on Android the server's Android app
  /// settings (`&platform=android` → `androidConfig`, contract v0.18.105,
  /// as the driver app does). The web settings carry a web app id, with
  /// which Firebase on an Android phone gives no usable token, so rider
  /// phone push stayed off. No key in the repository or in GitHub.
  ///
  /// iOS (TestFlight crash 2026-11-24): an iPhone asks `&platform=ios` and
  /// uses only `iosConfig` (contract v0.18.105: push off on iOS until the APNs
  /// key is in Firebase). Native Firebase on iOS raises an Objective-C
  /// exception for a web app id (+[FIRApp addAppToAppDictionary:]); Dart
  /// cannot catch it and the app closed ~1 s after launch. A phone therefore
  /// never starts Firebase with settings that are not for its own platform.
  Future<AppEnv> _firebaseEnvironment() async {
    final platform = _platformName;
    if (_environment.hasFirebaseConfig) {
      _requireAppIdFor(platform, _environment.firebaseAppId);
      return _environment;
    }
    final native = platform != 'web';
    final Map<String, dynamic> answer;
    try {
      answer = await _api.get(
        native ? '$configPath&platform=$platform' : configPath,
      );
    } catch (error) {
      throw PushConfigurationException(
        'Push settings could not be read (${error.runtimeType}).',
        unread: error is! ApiError || error.isRetryable,
      );
    }
    final settings =
        answer[native
            ? (platform == 'android' ? 'androidConfig' : 'iosConfig')
            : 'webConfig'];
    String text(String key) => settings is Map && settings[key] is String
        ? settings[key] as String
        : '';
    final runtime = AppEnv(
      flavor: _environment.flavor,
      apiBaseUrl: _environment.apiBaseUrl,
      authRequired: _environment.authRequired,
      firebaseApiKey: text('apiKey'),
      firebaseAppId: text('appId'),
      firebaseMessagingSenderId: text('messagingSenderId'),
      firebaseProjectId: text('projectId'),
    );
    if (answer['enabled'] != true || !runtime.hasFirebaseConfig) {
      throw const PushConfigurationException(
        'Push is off on the server (no Firebase settings).',
      );
    }
    _requireAppIdFor(platform, runtime.firebaseAppId);
    return runtime;
  }

  /// A Firebase app id names its platform (`1:123:ios:abc`). On an iPhone,
  /// native Firebase aborts the app for an id of another platform, so such
  /// settings never reach it (Android only gives no token, it does not crash).
  static void _requireAppIdFor(String platform, String appId) {
    if (platform != 'ios') return;
    if (!appId.contains(':ios:')) {
      throw PushConfigurationException(
        'Push settings are not for $platform; push stays off.',
      );
    }
  }

  @override
  Future<void> register() async {
    // A sign-out still removing this phone's address ends first: it never
    // takes the one registered here.
    if (_leaving case final leaving?) await leaving;
    final environment = await _firebaseEnvironment();

    await _gateway.initialize(environment);
    final permission = await _gateway.requestPermission();
    if (permission == PushAuthorizationStatus.denied) {
      throw const PushPermissionDeniedException();
    }
    // rider-u21: what the OS shows (a tap, a foreground message, the
    // notification that launched the app) is routed whether or not the
    // backend acknowledges the token below. Attached only after that ack,
    // a failed POST at cold start dropped the launch tap and every later one.
    await _attachInboundStreams();

    await _gateway.ensureAppleTransportReady();
    // Without a VAPID key of its own the web SDK uses Firebase's default.
    final vapid = environment.firebaseVapidKey.trim();
    final token = await _gateway.getToken(
      vapidKey: kIsWeb && vapid.isNotEmpty ? vapid : null,
    );
    if (token == null || token.trim().isEmpty) {
      throw const PushRegistrationException(
        'Firebase did not return a device token.',
      );
    }

    await _replaceToken(token.trim());
    await _tokenSub?.cancel();
    _tokenSub = _gateway.onTokenRefresh.listen((next) {
      final normalized = next.trim();
      if (normalized.isEmpty || normalized == _registeredToken) return;
      unawaited(
        _replaceToken(normalized).catchError((Object error, StackTrace stack) {
          AppLog.error(
            'push.token_refresh_failed',
            error: error,
            stackTrace: stack,
          );
        }),
      );
    });
  }

  Future<void> _attachInboundStreams() async {
    await _foregroundSub?.cancel();
    await _openedSub?.cancel();
    _foregroundSub = _gateway.onForegroundMessage.listen(
      _foreground.add,
      onError: (Object error, StackTrace stack) {
        AppLog.error(
          'push.foreground_stream_failed',
          error: error,
          stackTrace: stack,
        );
      },
    );
    _openedSub = _gateway.onOpenedMessage.listen(
      _opened.add,
      onError: (Object error, StackTrace stack) {
        AppLog.error(
          'push.opened_stream_failed',
          error: error,
          stackTrace: stack,
        );
      },
    );
    // rider-r5-40: the launch notification is read once. At cold start the
    // coordinator already asked for it before register() ran, so a late one
    // is routed as a tap instead of waiting for a read that never comes.
    if (_initialRead) return;
    _initialRead = true;
    final initial = await _gateway.getInitialMessage();
    if (initial == null) return;
    if (_initialTaken) {
      _opened.add(initial);
    } else {
      _initialMessage = initial;
    }
  }

  @override
  Future<PushPayload?> takeInitialMessage() async {
    _initialTaken = true;
    final initial = _initialMessage;
    _initialMessage = null;
    return initial;
  }

  /// rider-r4-23: the new token is registered first and the old one is
  /// then removed best effort. Unregistering first let a 404 (the backend
  /// already dropped a token FCM reported dead) or any API failure abort
  /// the rotation and leave the device on the dead token.
  Future<void> _replaceToken(String token) async {
    final previous = _registeredToken;

    final response = await _api.post(
      '/api/v1/push/devices',
      body: {'token': token, 'provider': 'fcm', 'platform': _platformName},
    );
    // movera-server answers { status, requestId } (contract PushDeviceAck);
    // the in-process mock also sends code OK.
    if (!_acknowledged(response, 'registered')) {
      throw const PushRegistrationException(
        'Push token registration was not acknowledged.',
      );
    }
    _registeredToken = token;

    if (previous != null && previous != token) {
      try {
        await _unregisterToken(previous);
      } catch (error) {
        AppLog.warning(
          'push.old_token_unregister_failed',
          extra: {'error': error.runtimeType.toString()},
        );
      }
    }
  }

  Future<void> _unregisterToken(String token) async {
    final response = await _api.post(
      '/api/v1/push/devices/unregister',
      body: {'token': token},
    );
    if (!_acknowledged(response, 'unregistered')) {
      throw const PushRegistrationException(
        'Push token removal was not acknowledged.',
      );
    }
    if (_registeredToken == token) _registeredToken = null;
  }

  /// The [unregister] under way; done when it ended, also in an error.
  Future<void>? _leaving;

  @override
  Future<void> unregister() {
    final run = _unregister();
    final leaving = _leaving = run.then((_) {}, onError: (Object _) {});
    unawaited(
      leaving.then((_) {
        if (identical(_leaving, leaving)) _leaving = null;
      }),
    );
    return run;
  }

  Future<void> _unregister() async {
    await _tokenSub?.cancel();
    await _foregroundSub?.cancel();
    await _openedSub?.cancel();
    _tokenSub = null;
    _foregroundSub = null;
    _openedSub = null;
    _initialMessage = null;

    final token = _registeredToken;
    Object? unregisterError;
    StackTrace? unregisterStack;
    if (token != null) {
      try {
        await _unregisterToken(token);
      } catch (error, stack) {
        unregisterError = error;
        unregisterStack = stack;
      }
    }

    try {
      await _gateway.deleteToken();
    } finally {
      _registeredToken = null;
    }

    if (unregisterError != null) {
      Error.throwWithStackTrace(
        unregisterError,
        unregisterStack ?? StackTrace.current,
      );
    }
  }

  Future<void> dispose() async {
    await _tokenSub?.cancel();
    await _foregroundSub?.cancel();
    await _openedSub?.cancel();
    _tokenSub = null;
    _foregroundSub = null;
    _openedSub = null;
    await _foreground.close();
    await _opened.close();
  }

  static bool _acknowledged(Map<String, dynamic> response, String status) =>
      response['status'] == status &&
      (response['code'] == null || response['code'] == 'OK');

  /// Contract `PushDeviceRequest.platform`: ios, android or web.
  String get _platformName {
    if (kIsWeb) return 'web';
    return defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS
        ? 'ios'
        : 'android';
  }
}

class PushConfigurationException implements Exception {
  const PushConfigurationException(this.message, {this.unread = false});
  final String message;

  /// The settings could not be read now (no network): not a no.
  final bool unread;

  @override
  String toString() => 'PushConfigurationException($message)';
}

class PushPermissionDeniedException implements Exception {
  const PushPermissionDeniedException();

  @override
  String toString() => 'PushPermissionDeniedException';
}

class PushRegistrationException implements Exception {
  const PushRegistrationException(this.message);
  final String message;

  @override
  String toString() => 'PushRegistrationException($message)';
}
