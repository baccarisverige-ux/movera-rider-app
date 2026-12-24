import 'package:flutter/material.dart';
import 'package:movera_rider/features/saved_places/presentation/saved_places_style.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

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
    return Scaffold(
      key: const Key('address-picker-page'),
      backgroundColor: Colors.white,
      body: RiderBlueTop(
        coverStatusBar: false,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
