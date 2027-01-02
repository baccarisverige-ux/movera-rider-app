import 'dart:async';
import 'dart:math' as math;

import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/auth/application/auth_controller.dart';
import 'package:movera_rider/features/auth/presentation/auth_navigation.dart';
import 'package:movera_rider/features/auth/presentation/sign_in.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';

/// Sign out (FLOW-2, NAV-4): confirm, end the session, wipe this device and
/// show Sign in at the app root. Shared by the Account page and the menu.
Future<void> confirmAndSignOut(
  BuildContext context, {
  AuthController? auth,
}) async {
  // rider-u76: a second tap while a sign-out runs does nothing.
  if (_signingOut) return;
  final navigator = Navigator.of(context, rootNavigator: true);
  final confirmed = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0x73141820),
    transitionDuration: const Duration(milliseconds: 150),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    ),
    pageBuilder: (_, _, _) => const _SignOutSheet(),
  );
  if (confirmed != true || _signingOut) return;
  _signingOut = true;
  try {
    // rider-u76: the flush, push unregister and server sign-out can take
    // a while on a slow network. Until Sign in shows (which closes this),
    // the rider sees progress and cannot book or tap around meanwhile.
    if (navigator.mounted) {
      unawaited(
        showDialog<void>(
          context: navigator.context,
          barrierDismissible: false,
          builder: (_) => const _SigningOut(),
        ),
      );
    }
    await signOutAndShowSignIn(auth: auth, navigator: navigator);
  } finally {
    _signingOut = false;
  }
}

bool _signingOut = false;

/// "Sign out?" as a sheet (approved 2026-12-24). It answers at once, as the
/// dialog before it did, so "Signing out" shows without a gap.
class _SignOutSheet extends StatefulWidget {
  const _SignOutSheet();

  @override
  State<_SignOutSheet> createState() => _SignOutSheetState();
}

class _SignOutSheetState extends State<_SignOutSheet> {
  /// How far a finger has pulled the sheet down.
  double _pulled = 0;

  void _end(DragEndDetails details) {
    if (_pulled > 60 || (details.primaryVelocity ?? 0) > 500) {
      Navigator.of(context).pop(false);
    } else {
      setState(() => _pulled = 0);
    }
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: GestureDetector(
      onVerticalDragUpdate: (details) =>
          setState(() => _pulled = math.max(0, _pulled + details.delta.dy)),
      onVerticalDragEnd: _end,
      child: Transform.translate(
        offset: Offset(0, _pulled),
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: context.l10n.signOutQ,
          child: Material(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              // With large text it scrolls and stays under the clock.
              constraints: BoxConstraints(
                maxHeight:
                    MediaQuery.sizeOf(context).height -
                    MediaQuery.paddingOf(context).top,
              ),
              child: RiderSheetSky(
                child: SafeArea(top: false, child: _words(context)),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _words(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RiderSheetHead(
          title: context.l10n.signOutQ,
          sticker: RiderSticker.signOut,
        ),
        const SizedBox(height: 8),
        Text(
          context.l10n.signOutQBody,
          style: moveraFont(
            fontSize: 44 / 3,
            height: 64 / 44,
            letterSpacing: 0,
            color: const Color(0xFF4F5560),
          ),
        ),
        const SizedBox(height: 16),
        RiderRoundButton(
          key: const ValueKey('sign-out-confirm'),
          label: context.l10n.accountSignOut,
          height: 50,
          fontSize: 16,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        const SizedBox(height: 8),
        RiderRoundButton(
          key: const ValueKey('sign-out-cancel'),
          label: context.l10n.cancel,
          kind: RiderButtonKind.grey,
          height: 50,
          fontSize: 16,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    ),
  );
}

class _SigningOut extends StatelessWidget {
  const _SigningOut();

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                context.l10n.signingOut,
                style: moveraFont(fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ends the session and shows Sign in. The device is wiped even when the
/// backend cannot be reached, so the rider is always signed out here.
Future<void> signOutAndShowSignIn({
  AuthController? auth,
  NavigatorState? navigator,
}) async {
  final signIns = AuthController.signInCount;
  try {
    await (auth ?? AppScope.instance.auth).signOut();
  } catch (error) {
    AppLog.warning(
      'auth.sign_out_remote_failed',
      extra: {'error': error.toString()},
    );
  }
  // Somebody signed in meanwhile: no Sign in over his map.
  if (AuthController.signInCount != signIns) return;
  showSignInRoot(navigator: navigator);
}

/// Sign in as the root gate's child, every route above it closed.
void showSignInRoot({NavigatorState? navigator}) {
  showMoveraRoot(
    const SignIn(),
    navigator: navigator != null && navigator.mounted ? navigator : null,
  );
}
