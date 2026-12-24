import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/saved_places/application/saved_places_controller.dart';
import 'package:movera_rider/features/saved_places/domain/saved_place.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/features/saved_places/presentation/add_place.dart';
import 'package:movera_rider/shared/design_system/movera_confirm_sheet.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/shared/widgets/sizedbox_extention.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';

class SavedPlaces extends StatefulWidget {
  const SavedPlaces({super.key, this.controller});

  final SavedPlacesController? controller;

  @override
  State<SavedPlaces> createState() => _SavedPlacesState();
}

class _SavedPlacesState extends State<SavedPlaces> {
  late final SavedPlacesController _places;
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _places = widget.controller ?? AppScope.instance.savedPlaces;
    _reload();
  }

  /// FLOW-15: a failed read used to leave the spinner up forever.
  Future<void> _reload() async {
    String? error;
    try {
      await _places.hydrate();
    } catch (e) {
      AppLog.warning('saved_places.load_failed', extra: {'error': '$e'});
      error = L10n.current.spLoadFailed;
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = error;
        });
      }
    }
  }

  Future<void> _openEditor({PlaceShortcut? place, String? kind}) async {
    final result = await Navigator.push<PlaceShortcut>(
      context,
      RightToLeftTransition(
        AddPlace(controller: _places, initial: place, kind: kind),
      ),
    );
    if (result != null) await _reload();
  }

  /// FLOW-15: asks first, removes only this place, and says so if it fails.
  Future<void> _delete(PlaceShortcut place) async {
    final confirmed = await confirmMoveraAction(
      context,
      title: context.l10n.spRemoveQ(place.title),
      message: place.subtitle,
      confirmLabel: context.l10n.remove,
    );
    if (!confirmed || !mounted) return;
    try {
      await _places.remove(place);
    } catch (e) {
      AppLog.warning('saved_places.remove_failed', extra: {'error': '$e'});
      if (mounted) {
        MoveraToast.show(context, context.l10n.spRemoveFailed(place.title));
      }
    }
    await _reload();
  }

  /// Home's limit (homeMaxCustomPlaces, home_route_flow.dart
  /// `_openAddPlacePicker`) holds when adding from the Menu too.
  void _addPlace() {
    final custom = _places
        .shortcuts()
        .where((p) => p.kind != 'home' && p.kind != 'office')
        .length;
    if (custom >= HomePlacesController.maxCustom) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.homeMaxCustomPlaces)));
      return;
    }
    _openEditor();
  }

  @override
  Widget build(BuildContext context) {
    final shortcuts = _places.shortcuts();
    PlaceShortcut? slot(String kind) =>
        shortcuts.where((p) => p.kind == kind).firstOrNull;
    final home = slot('home');
    final work = slot('office');
    final others = shortcuts
        .where((p) => p.kind != 'home' && p.kind != 'office')
        .toList();
    final l = context.l10n;
    // Favourites (Home, Work), then the other places and "Add location".
    return RiderPageFrame(
      backLabel: l.back,
      onBack: () => Navigator.pop(context),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: RiderPageFrame.end(context)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RiderPageHead(
              title: l.menuSavedPlaces,
              subtitle: l.spQuickTagline,
              sticker: RiderSticker.pin,
            ),
            if (_loading) ...[
              24.height,
              const Center(
                child: CircularProgressIndicator(color: RiderLook.blue),
              ),
            ] else if (_loadError != null) ...[
              24.height,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Text(_loadError!, style: RiderTextCard.bodyStyle),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: RiderTextLink(
                    l.tryAgain,
                    onPressed: () {
                      setState(() => _loading = true);
                      _reload();
                    },
                  ),
                ),
              ),
            ] else ...[
              RiderGroupHeading(_heading(l.spFavoritesHeader)),
              RiderRowCard(
                lineStart: RiderRoomyRow.lineStart,
                children: [
                  home == null
                      ? _addRow(l.spAddHome, 'home')
                      : _savedRow(home, RiderSticker.home),
                  work == null
                      ? _addRow(l.spAddWork, 'office')
                      : _savedRow(work, RiderSticker.work),
                ],
              ),
              if (others.isNotEmpty)
                RiderGroupHeading(_heading(l.spOtherPlacesHeader))
              else
                const SizedBox(height: 32 / 3),
              RiderRowCard(
                lineStart: RiderRoomyRow.lineStart,
                children: [
                  for (final place in others)
                    _savedRow(place, RiderSticker.star),
                  RiderRoomyRow(
                    key: const ValueKey('saved-places-add'),
                    sticker: RiderSticker.plus,
                    title: l.spAddLocation,
                    onTap: _addPlace,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// "FAVOURITES" of the word list as "Favourites".
  static String _heading(String words) => words.isEmpty
      ? words
      : words[0].toUpperCase() + words.substring(1).toLowerCase();

  static const _tool = Color(0xFF5B616D);

  Widget _savedRow(PlaceShortcut place, RiderSticker sticker) => RiderFreeRow(
    minHeight: RiderRoomyRow.minHeight,
    tools: true,
    leading: RiderRoomyRow.stickerOf(sticker),
    onTap: () => _openEditor(place: place),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: context.l10n.spEditPlace(place.title),
          onPressed: () => _openEditor(place: place),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: EdgeInsets.zero,
          icon: const Icon(Icons.edit_outlined, color: _tool, size: 20),
        ),
        IconButton(
          tooltip: context.l10n.spDeletePlace(place.title),
          onPressed: () => _delete(place),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: EdgeInsets.zero,
          icon: const Icon(Icons.delete_outline, color: _tool, size: 20),
        ),
      ],
    ),
    children: [
      Text(place.title, style: RiderRow.titleStyle),
      if (place.subtitle.isNotEmpty)
        Text(place.subtitle, style: RiderRow.subtitleStyle),
    ],
  );

  Widget _addRow(String title, String kind) => RiderRoomyRow(
    sticker: RiderSticker.plus,
    title: title,
    onTap: () => _openEditor(kind: kind),
  );
}
