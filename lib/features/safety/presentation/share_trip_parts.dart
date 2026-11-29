import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/domain/emergency_contact.dart';
import 'package:movera_rider/features/safety/domain/phone_e164.dart';
import 'package:movera_rider/features/safety/presentation/safety_ui.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Share trip v3 (contract v0.18.185 `contract.json#shareTripV3`; owner
/// 2026-11-29 "black and white, simple and classy, the only colour is the
/// real logos"): the sheet's black ink, its quiet grey and its lines.
abstract final class ShareTripInk {
  static const ink = Color(0xFF000000);
  static const soft = Color(0xFF6B6B6B);
  static const line = Color(0xFFE3E3E3);
  static const disabled = Color(0xFFE6E6E6);
}

/// The real WhatsApp mark (#25D366, the official glyph) on a white disc so
/// it reads on the black button.
class WhatsAppLogo extends StatelessWidget {
  const WhatsAppLogo({super.key, this.size = 22, this.faded = false});
  final double size;
  final bool faded;

  /// assets/icons/share_whatsapp.svg (the official WhatsApp glyph).
  static const _asset = 'assets/icons/share_whatsapp.svg';

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: faded ? 0.45 : 1,
    child: SvgPicture.asset(_asset, width: size, height: size),
  );
}

/// The real SMS (Messages) mark: a white bubble on #34C759.
class SmsLogo extends StatelessWidget {
  const SmsLogo({super.key, this.size = 22, this.faded = false});
  final double size;
  final bool faded;

  /// assets/icons/share_sms.svg (the Messages bubble).
  static const _asset = 'assets/icons/share_sms.svg';

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: faded ? 0.45 : 1,
    child: SvgPicture.asset(_asset, width: size, height: size),
  );
}

/// A square black tick box (no logo on a row: owner "Remove row logos").
class ShareTripTick extends StatelessWidget {
  const ShareTripTick({super.key, required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 120),
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      color: on ? ShareTripInk.ink : Colors.white,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: ShareTripInk.ink, width: 1.4),
    ),
    child: on
        ? const Icon(Icons.check_rounded, size: 17, color: Colors.white)
        : null,
  );
}

/// One send round (WhatsApp or SMS): the ticked contacts in list order,
/// sent one after another.
class ShareTripRound {
  ShareTripRound({required this.whatsApp, required this.queue});
  final bool whatsApp;
  final List<EmergencyContact> queue;
  int sent = 0;

  bool get done => sent >= queue.length;
  EmergencyContact? get next => done ? null : queue[sent];
  EmergencyContact? get last => sent == 0 ? null : queue[sent - 1];
  bool wasSent(String id) => queue.take(sent).any((c) => c.id == id);
}

/// "+ Lägg till nummer": Namn (optional) and Telefonnummer. "Lägg till"
/// saves the contact to the rider's emergency contacts (PUT
/// /rider/emergency-contacts, shareTrips true) and returns its number; a
/// refused number keeps the popup open with the reason.
Future<String?> showAddShareNumberDialog(
  BuildContext context,
  SafetyController controller,
) => showDialog<String>(
  context: context,
  builder: (_) => AddShareNumberDialog(controller: controller),
);

class AddShareNumberDialog extends StatefulWidget {
  const AddShareNumberDialog({super.key, required this.controller});
  final SafetyController controller;

  @override
  State<AddShareNumberDialog> createState() => _AddShareNumberDialogState();
}

class _AddShareNumberDialogState extends State<AddShareNumberDialog> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _phone.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final phone = _phone.text.trim();
    if (phone.isEmpty || _busy) return;
    final name = _name.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // EmergencyContact.name needs 1-80 characters: no name = the number.
      await widget.controller.addContact(
        name: name.isEmpty ? phone : name,
        phone: phone,
        shareTrips: true,
      );
      if (mounted) Navigator.of(context).pop(SwedishPhone.toE164(phone));
    } catch (_) {
      // A refused number (invalid, already saved, the limit) gives its own
      // reason in the controller's error; anything else the general line.
      final reason = widget.controller.error;
      if (mounted) setState(() => _error = reason ?? l10n.shareTripAddFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _field(String? hint) => InputDecoration(
    hintText: hint,
    hintStyle: SafetyUi.text(16, color: const Color(0xFFA6A6A6)),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(vertical: 10),
    enabledBorder: const UnderlineInputBorder(
      borderSide: BorderSide(color: ShareTripInk.line),
    ),
    focusedBorder: const UnderlineInputBorder(
      borderSide: BorderSide(color: ShareTripInk.ink),
    ),
  );

  Widget _label(String text) =>
      Text(text, style: SafetyUi.text(12.5, color: ShareTripInk.soft));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final canSave = _phone.text.trim().isNotEmpty && !_busy;
    return Dialog(
      key: const ValueKey('share-trip-add-dialog'),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.shareTripAddNumber,
              style: SafetyUi.text(
                18,
                weight: FontWeight.w600,
                color: ShareTripInk.ink,
              ),
            ),
            const SizedBox(height: 22),
            _label(l10n.shareTripName),
            TextField(
              key: const ValueKey('share-trip-add-name'),
              controller: _name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              style: SafetyUi.text(16, color: ShareTripInk.ink),
              cursorColor: ShareTripInk.ink,
              decoration: _field(l10n.shareTripOptional),
            ),
            const SizedBox(height: 20),
            _label(l10n.shareTripPhone),
            TextField(
              key: const ValueKey('share-trip-add-phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              autofocus: true,
              style: SafetyUi.text(16, color: ShareTripInk.ink),
              cursorColor: ShareTripInk.ink,
              decoration: _field(null),
              onSubmitted: (_) => _save(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                key: const ValueKey('share-trip-add-error'),
                style: SafetyUi.text(13, color: ShareTripInk.ink),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('share-trip-add-cancel'),
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: ShareTripInk.ink,
                      minimumSize: const Size.fromHeight(48),
                      side: const BorderSide(color: Color(0xFFD0D0D0)),
                      shape: const StadiumBorder(),
                      textStyle: SafetyUi.text(15, weight: FontWeight.w600),
                    ),
                    child: Text(l10n.cancel),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('share-trip-add-save'),
                    onPressed: canSave ? _save : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: ShareTripInk.ink,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: ShareTripInk.disabled,
                      minimumSize: const Size.fromHeight(48),
                      shape: const StadiumBorder(),
                      textStyle: SafetyUi.text(15, weight: FontWeight.w600),
                    ),
                    child: Text(l10n.shareTripAdd),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
