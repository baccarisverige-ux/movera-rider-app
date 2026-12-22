import 'dart:convert';

import 'package:http/http.dart' as http;

import 'job19_support_server.dart';

/// A stand-in for the limited session (fake data only), written from the
/// contract branch `riderModeration.limitedSession` (0.18.231, not released):
/// a blocked rider reaches this closed list and nothing else.
class BlockedServer extends SupportServer {
  BlockedServer() {
    guard = _check;
  }

  static const riderId = 'rider_blocked';
  static const moderation = {
    'level': 'paused',
    'reason': 'Repeated cancellations',
    'until': '2026-12-30T10:00:00Z',
  };

  static final _open = [
    RegExp(r'^GET /api/v1/rider/profile$'),
    RegExp(r'^GET /api/v1/support/topics$'),
    RegExp(r'^(GET|POST) /api/v1/support/tickets$'),
    RegExp(r'^GET /api/v1/support/tickets/[^/]+$'),
    RegExp(r'^POST /api/v1/support/tickets/[^/]+/(messages|feedback)$'),
    RegExp(r'^POST /api/v1/push/devices(/unregister)?$'),
    RegExp(r'^POST /api/v1/auth/(refresh|sign-out)$'),
  ];

  /// What the rider asked for and may not have.
  final List<String> refused = [];

  static http.Response _suspended() => http.Response(
    jsonEncode({
      'code': 'forbidden',
      'message': 'Paused',
      'reason': 'account_suspended',
      'projection': moderation,
    }),
    403,
  );

  http.Response? _check(http.Request request) {
    final path = request.url.path;
    if (path.endsWith('/auth/otp/verify') ||
        path.endsWith('/auth/provider') ||
        path.endsWith('/auth/biometric/refresh')) {
      if (bodyOf(request)['limitedSession'] != true) return _suspended();
      return http.Response(
        jsonEncode({
          'accessToken': 'access-1',
          'refreshToken': 'refresh-1',
          'expiresInSeconds': 900,
          'limited': true,
          if (path.endsWith('/refresh')) 'biometricToken': 'bio-2',
        }),
        200,
      );
    }
    final call = '${request.method} $path';
    if (!_open.any((route) => route.hasMatch(call))) {
      refused.add(call);
      return _suspended();
    }
    if (path.endsWith('/rider/profile')) {
      return http.Response(
        jsonEncode({
          'riderId': riderId,
          'status': 'suspended',
          'moderation': moderation,
        }),
        200,
      );
    }
    return null;
  }
}
