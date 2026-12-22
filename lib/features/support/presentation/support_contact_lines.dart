import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/support/application/support_contact.dart';
import 'package:movera_rider/features/support/domain/support_details.dart';
import 'package:url_launcher/url_launcher.dart';

/// Plan job 19, F2: Movera's support e-mail and phone (the admin's legal
/// details) as two lines that open the mail app and the dialer. For the
/// screens where a rider cannot write in the app: blocked, and the app that
/// could not start. Nothing shows while no details are known.
class SupportContactLines extends StatelessWidget {
  const SupportContactLines({
    super.key,
    this.fallback = const SupportContact(),
  });

  /// The address this build was given; shown while no legal details are
  /// known.
  final SupportContact fallback;

  static Future<void> _call(String phone) async {
    try {
      await launchUrl(
        Uri(scheme: 'tel', path: phone.replaceAll(RegExp('[^0-9+]'), '')),
      );
    } catch (_) {
      // No phone app: the number stands on the screen.
    }
  }

  @override
  Widget build(BuildContext context) {
    final legal = AppScope.instance.legal;
    return ListenableBuilder(
      listenable: legal,
      builder: (context, _) {
        final details = SupportDetails.fromLegalCompany(
          legal.texts?.company ?? const {},
        );
        final published = details.email.trim();
        final contact = published.isEmpty
            ? fallback
            : SupportContact(email: published);
        final phone = details.phone.trim();
        if (!contact.available && phone.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (contact.available)
                _line(
                  Icons.mail_outline_rounded,
                  contact.email.trim(),
                  () => unawaited(contact.openEmail()),
                ),
              if (phone.isNotEmpty)
                _line(
                  Icons.phone_outlined,
                  phone,
                  () => unawaited(_call(phone)),
                ),
            ],
          ),
        );
      },
    );
  }

  static Widget _line(IconData icon, String text, VoidCallback onTap) =>
      TextButton.icon(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFF111111),
          minimumSize: const Size.fromHeight(44),
        ),
        icon: Icon(icon, size: 18),
        label: Text(text),
      );
}
