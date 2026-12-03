import 'package:flutter/foundation.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Contract v0.18.5 `auth.signedOut.kinds`.
enum SignedOutKind { expired, revoked }

/// Why the rider was signed out, for the sign-in screen (contract v0.18.5
/// `auth.signedOut`, owner G1-D3 "Show a message (Recommended)").
class SignedOut {
  const SignedOut(this.kind, {this.withDetail = true, this.byMovera = false});

  final SignedOutKind kind;

  /// False when the refused refresh named no known reason: the headline
  /// only, no guessed reason line.
  final bool withDetail;

  /// Contract v0.18.149 `auth.signedOut.byMoveraTexts` (owner Rules
  /// decisions/driver-g12.md Q6): an admin signed this phone out (reason
  /// `signed_out_by_movera`); the reason line is "You were signed out by
  /// Movera" instead of the revoked one.
  final bool byMovera;

  String get text => switch (kind) {
    SignedOutKind.expired => L10n.current.signedOutExpired,
    SignedOutKind.revoked => L10n.current.signedOutRevoked,
  };

  String? get detail => !withDetail
      ? null
      : byMovera
      ? L10n.current.signedOutByMovera
      : switch (kind) {
          SignedOutKind.expired => L10n.current.signedOutDetailExpired,
          SignedOutKind.revoked => L10n.current.signedOutDetailRevoked,
        };

  @override
  bool operator ==(Object other) =>
      other is SignedOut &&
      other.kind == kind &&
      other.withDetail == withDetail &&
      other.byMovera == byMovera;

  @override
  int get hashCode => Object.hash(kind, withDetail, byMovera);
}

/// Set when `POST /auth/refresh` answers 401 and the app signs the rider
/// out; read by the sign-in screen; cleared by the rider's own Sign out
/// (`auth.signedOut.ownSignOut`: no message then), a new sign-in try and a
/// successful sign-in.
abstract final class SignedOutNotice {
  static final ValueNotifier<SignedOut?> current = ValueNotifier(null);

  /// `contract.json#auth.signedOut.reasons`.
  static const reasons = <String, SignedOutKind>{
    'session_expired': SignedOutKind.expired,
    'session_ended': SignedOutKind.revoked,
    'refresh_token_reused': SignedOutKind.revoked,
    'refresh_token_unknown': SignedOutKind.revoked,
    // v0.18.14: drivers only (riders keep several phones); kept as the
    // contract lists it.
    'signed_in_elsewhere': SignedOutKind.revoked,
    // v0.18.149 (adminSessions): an admin signed this phone out.
    'signed_out_by_movera': SignedOutKind.revoked,
  };

  /// The notice for a refused refresh with [reason].
  static SignedOut forReason(String? reason) {
    if (reason == 'signed_out_by_movera') {
      return const SignedOut(SignedOutKind.revoked, byMovera: true);
    }
    final kind = reasons[reason];
    return kind == null
        ? const SignedOut(SignedOutKind.expired, withDetail: false)
        : SignedOut(kind);
  }

  /// v0.18.195 revoke fix 2 (`contract.json#biometricSignIn.apps.endedByMovera`):
  /// the last refresh refusal's 401 reason; [refused] is false when there
  /// was none (read once by the Face ID gate).
  static bool refused = false;
  static String? refusedReason;

  /// Fable round 1 (v0.18.199, `biometricSignIn.apps.signedOut`): the
  /// person's own "Logga ut" started in this app run and no sign-in came
  /// after it. While true, a refresh refusal (a background request answered
  /// 401 during or after that sign-out) is never read as "ended by Movera",
  /// and (owner 2026-12-03 "Wait for a tap") the Face ID scan does not start
  /// by itself. A new app run starts with it false (a cold start).
  static bool ownSignOut = false;

  /// The person's own "Logga ut" starts: set BEFORE the server is called.
  static void beginOwnSignOut() {
    ownSignOut = true;
    clear();
  }

  /// A sign-in (SMS, Apple / Google, Face ID), or the own sign-out was
  /// refused (a current trip): back to normal.
  static void signedIn() => ownSignOut = false;

  /// Tests only: the state a NEW app run starts with (a process start resets
  /// every static: no own sign-out, nothing refused, no notice).
  @visibleForTesting
  static void resetForNewRun() {
    ownSignOut = false;
    clear();
  }

  /// `POST /auth/refresh` answered 401 with [reason]: remembered for the
  /// Face ID gate, and the notice to show.
  /// Null during or after the rider's own Logga ut (Fable round 2): no
  /// "you were signed out" message then.
  static SignedOut? sessionRefused(String? reason) {
    // Fable round 1: never "ended by Movera" during or after the own sign-out.
    if (ownSignOut) return null;
    refused = true;
    refusedReason = reason;
    return forReason(reason);
  }

  static void clear() {
    current.value = null;
    refused = false;
    refusedReason = null;
  }
}
