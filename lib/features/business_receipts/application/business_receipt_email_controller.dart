import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/rider_error_kind.dart';
import 'package:movera_rider/features/business_receipts/data/business_receipt_email_repository.dart';
import 'package:movera_rider/features/business_receipts/domain/work_email.dart';

/// What the Receipts section shows (owner pictures 9a–9g).
enum WorkEmailPhase {
  /// Not read yet.
  loading,

  /// Not shown: an older server without the route, or it could not be read.
  hidden,

  /// 9d: "Work e-mail – Add work e-mail to get receipts".
  add,

  /// 9e: the address field + Verify + "We send a code to this e-mail."
  editing,

  /// 9f: the 6-digit code + "Resend 0:42" + "Code sent to … · Change".
  code,

  /// 9g: envelope + address + "Verified".
  verified,
}

enum WorkEmailErrorKind {
  invalidEmail,
  wrongCode,
  expired,
  tooManyWrong,
  tooManyCodes,
  resendTooSoon,
  notSent,
  offline,
  failed,
}

class WorkEmailError {
  const WorkEmailError(this.kind, {this.wait});

  final WorkEmailErrorKind kind;

  /// The server's Retry-After, when it sent one.
  final Duration? wait;
}

/// Payment screens D-5: the Receipts section's state. The server owns the
/// code, its life, the resend wait and every limit; this only shows its
/// answers. The address is never logged (nothing here logs).
class BusinessReceiptEmailController extends ChangeNotifier {
  BusinessReceiptEmailController(this._repo, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static const codeLength = 6;

  final BusinessReceiptEmailRepository _repo;
  final DateTime Function() _clock;

  WorkEmailPhase _phase = WorkEmailPhase.loading;
  VerifiedWorkEmail? _verified;
  PendingWorkEmail? _pending;
  WorkEmailError? _error;
  String _draft = '';
  bool _busy = false;

  /// After a too-soon answer: the server's own wait, from now.
  DateTime? _resendOverride;

  WorkEmailPhase get phase => _phase;
  VerifiedWorkEmail? get verified => _verified;
  WorkEmailError? get error => _error;
  bool get busy => _busy;

  /// The address being typed (kept when the rider taps Change).
  String get draftEmail => _draft;

  /// The address the open code was sent to.
  String? get codeEmail => _pending?.email;

  /// How long until Resend works (zero when it does).
  Duration get resendIn {
    final at = _resendOverride ?? _pending?.resendAt;
    if (at == null) return Duration.zero;
    final left = at.difference(_clock());
    return left.isNegative ? Duration.zero : left;
  }

  bool get canResend =>
      _phase == WorkEmailPhase.code && resendIn == Duration.zero && !_busy;

  void _set(void Function() change) {
    change();
    notifyListeners();
  }

  Future<void> load() async {
    WorkEmailState? state;
    try {
      state = await _repo.load();
    } catch (_) {
      state = null;
    }
    _set(() {
      if (state == null) {
        _phase = WorkEmailPhase.hidden;
        return;
      }
      _verified = state.verified;
      final open = state.pending;
      // A code still open on the server (also after leaving and re-opening
      // the screen): back on the code step with the server's resend time.
      if (open != null && open.expiresAt.isAfter(_clock())) {
        _pending = open;
        _draft = open.email;
        _phase = WorkEmailPhase.code;
      } else {
        _phase = _verified != null
            ? WorkEmailPhase.verified
            : WorkEmailPhase.add;
      }
    });
  }

  /// 9d → 9e.
  void beginAdd() => _set(() {
    _error = null;
    _phase = WorkEmailPhase.editing;
  });

  /// From the verified address to a new one (it stays verified meanwhile).
  void beginChange() => beginAdd();

  /// "Change" under the code: back to the address, typed as it was.
  void changeAddress() => _set(() {
    _error = null;
    _phase = WorkEmailPhase.editing;
  });

  /// Back to what the server holds.
  void cancel() => _set(() {
    _error = null;
    _phase = _verified != null ? WorkEmailPhase.verified : WorkEmailPhase.add;
  });

  void setDraft(String value) => _draft = value;

  Future<void> submitEmail(String typed) async {
    if (_busy) return;
    final value = typed.trim().toLowerCase();
    _draft = value;
    if (!_email.hasMatch(value) || value.length > 200) {
      _set(
        () => _error = const WorkEmailError(WorkEmailErrorKind.invalidEmail),
      );
      return;
    }
    await _send(value);
  }

  Future<void> resend() async {
    final email = _pending?.email;
    if (!canResend || email == null) return;
    await _send(email);
  }

  Future<void> _send(String email) async {
    _set(() {
      _busy = true;
      _error = null;
    });
    try {
      final start = await _repo.start(email);
      _set(() {
        _resendOverride = null;
        if (!start.sent) {
          // The server made a code but the e-mail service did not take the
          // e-mail: no code field for a code that never came.
          _error = const WorkEmailError(WorkEmailErrorKind.notSent);
          _phase = WorkEmailPhase.editing;
          return;
        }
        _pending = PendingWorkEmail(
          challengeId: start.challengeId,
          email: email,
          expiresAt: start.expiresAt,
          resendAt: start.resendAt,
        );
        _phase = WorkEmailPhase.code;
      });
    } catch (error) {
      _set(() {
        _error = _errorOf(error);
        if (_error!.kind == WorkEmailErrorKind.resendTooSoon &&
            _error!.wait != null) {
          _resendOverride = _clock().add(_error!.wait!);
        }
      });
    } finally {
      _set(() => _busy = false);
    }
  }

  Future<void> submitCode(String code) async {
    final open = _pending;
    if (_busy || open == null || code.length != codeLength) return;
    _set(() {
      _busy = true;
      _error = null;
    });
    try {
      final verified = await _repo.verify(open.challengeId, code);
      _set(() {
        _verified = verified;
        _pending = null;
        _resendOverride = null;
        _phase = WorkEmailPhase.verified;
      });
    } catch (error) {
      _set(() => _error = _errorOf(error));
    } finally {
      _set(() => _busy = false);
    }
  }

  static WorkEmailError _errorOf(Object error) {
    if (riderErrorKind(error) == RiderErrorKind.offline) {
      return const WorkEmailError(WorkEmailErrorKind.offline);
    }
    if (error is! ApiError) {
      return const WorkEmailError(WorkEmailErrorKind.failed);
    }
    final kind = switch (error.detail) {
      'invalid_email' => WorkEmailErrorKind.invalidEmail,
      'invalid_otp_code' => WorkEmailErrorKind.wrongCode,
      'otp_expired' || 'invalid_email_challenge' => WorkEmailErrorKind.expired,
      'otp_too_many_attempts' => WorkEmailErrorKind.tooManyWrong,
      'change_too_many' => WorkEmailErrorKind.tooManyCodes,
      'otp_resend_too_soon' => WorkEmailErrorKind.resendTooSoon,
      _ => WorkEmailErrorKind.failed,
    };
    return WorkEmailError(kind, wait: error.retryAfter);
  }
}
