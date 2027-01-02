import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/guest_booking/application/contact_name_picker.dart';
import 'package:movera_rider/features/guest_booking/domain/guest_name.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

const _ink = RiderLook.ink;
const _muted = RiderPlain.words;
const _line = RiderLook.line;
const _fill = RiderLook.card;
const _error = Color(0xFFB3261E);

TextStyle _t(double size, {FontWeight w = FontWeight.w500, Color c = _ink}) =>
    moveraFont(fontSize: size, fontWeight: w, color: c);

Widget _handle() => Center(
  child: Container(
    width: 40,
    height: 4,
    margin: const EdgeInsets.only(top: 8, bottom: 8),
    decoration: BoxDecoration(
      color: RiderLook.handle,
      borderRadius: BorderRadius.circular(2),
    ),
  ),
);

Widget _blackButton({
  required Key key,
  required String label,
  required VoidCallback? onPressed,
}) => SizedBox(
  width: double.infinity,
  child: FilledButton(
    key: key,
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      backgroundColor: _ink,
      disabledBackgroundColor: RiderPlain.off,
      foregroundColor: Colors.white,
      disabledForegroundColor: RiderPlain.offWords,
      shape: const StadiumBorder(),
    ),
    child: Text(
      label,
      style: _t(
        16,
        w: FontWeight.w600,
        c: onPressed == null ? RiderPlain.offWords : Colors.white,
      ),
    ),
  ),
);

/// Guest booking R3 (mockup v8 steps 2 and 5): "Who is riding?" Me, the
/// guest of this booking, Add someone; black radio, black Done. Closing
/// without Done changes nothing.
Future<void> showWhoIsRidingSheet(BuildContext context) async {
  final draft = GuestRiderDraft.instance;
  final result = await MoveraSheet.show<_WhoResult>(
    context: context,
    builder: (_) =>
        _WhoIsRidingSheet(chosen: draft.name, offered: draft.offered),
  );
  if (result == null || !context.mounted) return;
  if (result.addSomeone) {
    final name = await showAddSomeoneSheet(context);
    if (name != null) draft.choose(name);
    return;
  }
  draft.choose(result.name);
}

class _WhoResult {
  const _WhoResult(this.name, {this.addSomeone = false});
  final String? name;
  final bool addSomeone;
}

class _WhoIsRidingSheet extends StatefulWidget {
  const _WhoIsRidingSheet({required this.chosen, required this.offered});

  final String? chosen;
  final String? offered;

  @override
  State<_WhoIsRidingSheet> createState() => _WhoIsRidingSheetState();
}

class _WhoIsRidingSheetState extends State<_WhoIsRidingSheet> {
  late String? _value = widget.chosen;

  /// The guest's first letter.
  Widget _avatar(String letter) => Container(
    width: 36,
    height: 36,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: RiderLook.card,
      shape: BoxShape.circle,
    ),
    child: Text(letter, style: _t(13, w: FontWeight.w600)),
  );

  Widget _row({
    required Key key,
    required Widget leading,
    required String label,
    required VoidCallback onTap,
    Widget? trailing,
  }) => InkWell(
    key: key,
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 60),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _line)),
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _t(16),
            ),
          ),
          ?trailing,
        ],
      ),
    ),
  );

  Widget _radio(String? value) => Radio<String?>(
    value: value,
    // ignore: deprecated_member_use
    groupValue: _value,
    // ignore: deprecated_member_use
    onChanged: (v) => setState(() => _value = v),
    // The approved radio: a thick blue ring, white in the middle.
    fillColor: const WidgetStatePropertyAll(Colors.white),
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? RiderLook.blue
          : Colors.transparent,
    ),
    innerRadius: const WidgetStatePropertyAll(4),
    side: WidgetStateBorderSide.resolveWith(
      (states) => BorderSide(
        color: states.contains(WidgetState.selected)
            ? RiderLook.blue
            : RiderPlain.hint,
        width: 2,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final offered = widget.offered;
    return RiderSheetGround(
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _handle(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  l10n.guestWhoIsRiding,
                  textAlign: TextAlign.center,
                  style: _t(17, w: FontWeight.w600),
                ),
              ),
              const Divider(height: 1, color: _line),
              _row(
                key: const ValueKey('guest-who-me'),
                // Movera's own face instead of the letter (owner 2027-01-02,
                // 06-vem-aker), in the room the circle had.
                leading: const SizedBox(
                  width: 36,
                  child: Center(
                    child: Image(
                      key: ValueKey('guest-who-face'),
                      image: AssetImage(
                        'assets/images/rider_home/rider_face.webp',
                      ),
                      width: 21.6,
                      height: 21.6,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
                label: l10n.guestMe,
                onTap: () => setState(() => _value = null),
                trailing: _radio(null),
              ),
              if (offered != null)
                _row(
                  key: const ValueKey('guest-who-guest'),
                  leading: _avatar(offered.characters.first.toUpperCase()),
                  label: offered,
                  onTap: () => setState(() => _value = offered),
                  trailing: _radio(offered),
                ),
              _row(
                key: const ValueKey('guest-who-add'),
                // A plain plus, no circle (owner 2027-01-02).
                leading: const SizedBox(
                  width: 36,
                  height: 24,
                  child: Center(
                    child: CustomPaint(
                      key: ValueKey('guest-who-plus'),
                      size: Size.square(41 / 3),
                      painter: _PlainPlus(),
                    ),
                  ),
                ),
                label: l10n.guestAddSomeone,
                onTap: () => Navigator.of(
                  context,
                ).pop(const _WhoResult(null, addSomeone: true)),
              ),
              const SizedBox(height: 20),
              _blackButton(
                key: const ValueKey('guest-who-done'),
                label: l10n.done,
                onPressed: () => Navigator.of(context).pop(_WhoResult(_value)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The plus of the picture: 41 pixels wide, 5 thick, at 3 a point.
class _PlainPlus extends CustomPainter {
  const _PlainPlus();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _ink
      ..strokeWidth = 5 / 3;
    final middle = size.center(Offset.zero);
    canvas
      ..drawLine(Offset(0, middle.dy), Offset(size.width, middle.dy), paint)
      ..drawLine(Offset(middle.dx, 0), Offset(middle.dx, size.height), paint);
  }

  @override
  bool shouldRepaint(_PlainPlus old) => false;
}

/// Guest booking R4 (mockup v8 "Add someone"): the contacts card on top,
/// First name, Last name (optional), the note, black Add rider (faded until
/// a valid name). Returns the joined name, or null when closed.
Future<String?> showAddSomeoneSheet(
  BuildContext context, {
  ContactNamePicker contacts = const ContactNamePicker(),
}) => MoveraSheet.show<String>(
  context: context,
  builder: (_) => _AddSomeoneSheet(contacts: contacts),
);

class _AddSomeoneSheet extends StatefulWidget {
  const _AddSomeoneSheet({required this.contacts});
  final ContactNamePicker contacts;

  @override
  State<_AddSomeoneSheet> createState() => _AddSomeoneSheetState();
}

class _AddSomeoneSheetState extends State<_AddSomeoneSheet> {
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _lastFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _first.addListener(_changed);
    _last.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _lastFocus.dispose();
    super.dispose();
  }

  String get _joined => GuestName.join(_first.text, _last.text);
  String? get _valid => GuestName.normalise(_joined);

  /// The one short line: only once something is typed and it is refused.
  bool get _invalid => _first.text.trim().isNotEmpty && _valid == null;

  Future<void> _pickContact() async {
    final picked = await widget.contacts.pick();
    if (picked == null || !mounted) return;
    _first.text = picked.first;
    _last.text = picked.last;
    FocusScope.of(context).unfocus();
  }

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: _t(16, w: FontWeight.w400, c: RiderPlain.hint),
    filled: true,
    fillColor: _fill,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: RiderLook.ink, width: 2),
    ),
  );

  Widget _label(String text, {String? after}) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 6),
    child: Text.rich(
      TextSpan(
        text: text,
        style: _t(14, w: FontWeight.w600),
        children: [
          if (after != null)
            TextSpan(
              text: ' $after',
              style: _t(14, w: FontWeight.w400, c: _muted),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final valid = _valid;
    // MoveraSheet keeps the sheet above the keyboard.
    return RiderSheetGround(
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _handle(),
              Row(
                children: [
                  IconButton(
                    tooltip: l10n.close,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: _ink),
                  ),
                  Expanded(
                    child: Text(
                      l10n.guestAddSomeone,
                      textAlign: TextAlign.center,
                      style: _t(17, w: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 8),
              if (ContactNamePicker.shown)
                Material(
                  color: _fill,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    key: const ValueKey('guest-contacts'),
                    borderRadius: BorderRadius.circular(20),
                    // Pressed: a little darker (mockup v8 step 3).
                    highlightColor: const Color(0x14000000),
                    onTap: _pickContact,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: const RiderStickerIcon(
                              RiderSticker.book,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              l10n.guestChooseContacts,
                              style: _t(15),
                            ),
                          ),
                          const Icon(Icons.chevron_right, color: _ink),
                        ],
                      ),
                    ),
                  ),
                ),
              _label(l10n.firstName),
              TextField(
                keyboardAppearance: MoveraKeyboard.appearance,
                autocorrect: MoveraKeyboard.autocorrect,
                enableSuggestions: MoveraKeyboard.enableSuggestions,
                textInputAction: MoveraKeyboard.action,
                onSubmitted: (_) => _lastFocus.requestFocus(),
                key: const ValueKey('guest-first'),
                controller: _first,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                style: _t(16, w: FontWeight.w400),
                cursorColor: _ink,
                decoration: _decoration(l10n.firstName),
              ),
              if (_invalid)
                Padding(
                  key: const ValueKey('guest-invalid'),
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    l10n.guestInvalidName,
                    style: _t(13, w: FontWeight.w400, c: _error),
                  ),
                ),
              _label(l10n.lastName, after: l10n.guestOptional),
              TextField(
                keyboardAppearance: MoveraKeyboard.appearance,
                autocorrect: MoveraKeyboard.autocorrect,
                enableSuggestions: MoveraKeyboard.enableSuggestions,
                textInputAction: MoveraKeyboard.action,
                focusNode: _lastFocus,
                key: const ValueKey('guest-last'),
                controller: _last,
                textCapitalization: TextCapitalization.words,
                style: _t(16, w: FontWeight.w400),
                cursorColor: _ink,
                decoration: _decoration(l10n.lastName),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.guestDriverNote,
                style: _t(13, w: FontWeight.w400, c: _muted),
              ),
              const SizedBox(height: 18),
              _blackButton(
                key: const ValueKey('guest-add-rider'),
                label: l10n.guestAddRider,
                onPressed: valid == null
                    ? null
                    : () => Navigator.of(context).pop(valid),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
