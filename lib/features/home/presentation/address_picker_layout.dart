import 'package:flutter/material.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/saved_places/presentation/saved_places_style.dart';

/// The Set Home / Work / place address page (`_showAddressPicker`).
///
/// Owner 2026-12-04: full screen and white (no map, dim, floating card or
/// grabber); the X + title row starts below the status bar, like the
/// "Your route" page. [children] follow the title row; the last scrollable
/// one should be wrapped in [Expanded].
class AddressPickerPage extends StatelessWidget {
  const AddressPickerPage({
    super.key,
    required this.title,
    required this.onClose,
    required this.closeTooltip,
    required this.children,
  });

  final String title;
  final VoidCallback onClose;
  final String closeTooltip;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // L-RIDER-LARGE-TEXT-20: from the app's large text the title, the field
    // and the list scroll as one page (the keyboard leaves little room);
    // below it the list scrolls under a fixed title and field as before.
    final large =
        MediaQuery.textScalerOf(context).scale(1) >= WhereToCard.largeTextFrom;
    final items = <Widget>[
      Row(
        children: [
          Expanded(
            child: Text(
              title,
              key: const Key('address-picker-title'),
              style: SpStyle.text(size: 22, weight: FontWeight.w500),
            ),
          ),
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.close),
            color: SpStyle.ink,
            tooltip: closeTooltip,
          ),
        ],
      ),
      const SizedBox(height: 8),
      if (large)
        for (final child in children) child is Flexible ? child.child : child
      else
        ...children,
    ];
    return Scaffold(
      key: const Key('address-picker-page'),
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
          child: large
              ? SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: items,
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: items,
                ),
        ),
      ),
    );
  }
}
