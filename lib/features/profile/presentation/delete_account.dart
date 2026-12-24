import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/auth/presentation/sign_out_flow.dart';
import 'package:movera_rider/features/profile/application/account_deletion_controller.dart';
import 'package:movera_rider/features/profile/presentation/account_widgets.dart';
import 'package:movera_rider/shared/widgets/app_icon_asset.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_drawing.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// Delete account (FLOW-2): says what is deleted, asks once more, sends the
/// request, then signs out and wipes this device.
class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage({super.key, this.controller});

  final AccountDeletionController? controller;

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  late final AccountDeletionController _controller =
      widget.controller ?? AccountDeletionController();
  bool _sending = false;
  bool _sent = false;
  String? _error;

  Future<void> _confirmAndSend() async {
    if (_sending) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          context.l10n.deleteAccountQ,
          style: moveraFont(fontWeight: FontWeight.w700),
        ),
        content: Text(
          context.l10n.deleteAccountQBody,
          style: moveraFont(fontSize: 13.5),
        ),
        actions: [
          TextButton(
            key: const ValueKey('delete-account-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.l10n.cancel),
          ),
          TextButton(
            key: const ValueKey('delete-account-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFB42318),
            ),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await _controller.requestDeletion();
      if (!mounted) {
        // rider-u152: the session is over and the device wiped; with this
        // page gone there is no Done to tap, so go to Sign in from here.
        showSignInRoot();
        return;
      }
      setState(() {
        _sending = false;
        _sent = true;
      });
    } catch (error) {
      AppLog.warning(
        'account.deletion_request_failed',
        extra: {'error': error.toString()},
      );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = deletionOpenTrip(error)
            ? context.l10n.deleteOpenTrip
            : context.l10n.deleteSendFailed;
      });
    }
  }

  void _done() => showSignInRoot(navigator: Navigator.of(context));

  @override
  Widget build(BuildContext context) {
    if (_sent) return _sentView();
    // rider-u152: no way back while the request is out. It signs the
    // rider out when it lands, and Done on the next view leads to Sign in.
    return PopScope(canPop: !_sending, child: _mainView());
  }

  Widget _mainView() {
    return _page(
      ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 18),
            child: AccountHeadline(
              context.l10n.accountDelete,
              body: context.l10n.deleteBody,
            ),
          ),
          _group([
            AccountTile(
              mark: RiderIconSpot.sticker(
                RiderSticker.person,
                box: 26,
                size: 35,
              ),
              title: context.l10n.deleteYourProfile,
              body: context.l10n.deleteYourProfileBody,
            ),
            AccountTile(
              mark: RiderIconSpot.sticker(RiderSticker.pin, box: 26, size: 35),
              title: context.l10n.deleteYourPlaces,
              body: context.l10n.deleteYourPlacesBody,
            ),
            AccountTile(
              mark: RiderIconSpot.sticker(
                RiderSticker.wallet,
                box: 26,
                size: 35,
              ),
              title: context.l10n.payments,
              body: context.l10n.deletePaymentsBody,
            ),
            AccountTile(
              mark: RiderIconSpot.sticker(
                RiderSticker.clock,
                box: 26,
                size: 35,
              ),
              title: context.l10n.deleteTrips,
              body: context.l10n.deleteTripsBody,
              showDivider: false,
            ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Text(
              context.l10n.deleteLegalNote,
              style: accountText(
                13,
                color: const Color(0xFF5C656C),
                height: 1.4,
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Text(
                _error!,
                style: accountText(13.5, color: const Color(0xFFB42318)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _sending
                ? const SizedBox(
                    height: 54,
                    child: Center(
                      child: CircularProgressIndicator(color: RiderLook.blue),
                    ),
                  )
                : _button(
                    label: context.l10n.deleteMyAccount,
                    onTap: _confirmAndSend,
                  ),
          ),
        ],
      ),
    );
  }

  // The look the owner approved on 2026-12-24, at the sizes of the account
  // pages.
  Widget _page(Widget child) => Scaffold(
    backgroundColor: Colors.white,
    body: RiderBlueTop(
      // The list ends under the back arrow, so nothing scrolls up there.
      coverStatusBar: false,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 20, 0),
              child: Row(
                children: [
                  IconButton(
                    // maybePop: the page holds Back while it is busy.
                    onPressed: () => Navigator.maybePop(context),
                    icon: const RiderBackMark(size: 18),
                    tooltip: context.l10n.back,
                  ),
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    ),
  );

  Widget _group(List<Widget> children) => RiderGreyCard(
    margin: const EdgeInsets.symmetric(horizontal: 20),
    radius: 22,
    child: Column(children: children),
  );

  Widget _button({required String label, required VoidCallback onTap}) =>
      PointerInterceptor(
        child: SizedBox(
          width: double.infinity,
          height: 54,
          child: Material(
            color: RiderLook.ink,
            shape: const StadiumBorder(),
            child: InkWell(
              onTap: onTap,
              customBorder: const StadiumBorder(),
              child: Center(
                child: Text(
                  label,
                  style: accountText(
                    15,
                    weight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  /// The session is already over: back and Done both lead to Sign in.
  Widget _sentView() {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _done();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: RiderBlueTop(
          coverStatusBar: false,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 48, 24, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AppIconAsset(
                    AppAssets.solarCheckCircle,
                    size: 44,
                    color: RiderLook.blueText,
                  ),
                  const SizedBox(height: 18),
                  AccountHeadline(
                    context.l10n.deleteSent,
                    body: context.l10n.deleteSentBody,
                  ),
                  const Spacer(),
                  _button(label: context.l10n.done, onTap: _done),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// v0.18.134 (`contract.json#accountDeletion.refused`): the server refuses a
/// deletion only during an open ride (409 `deletion_open_trip`), never for a
/// debt.
bool deletionOpenTrip(Object error) =>
    error is ApiError && error.reason == 'deletion_open_trip';
