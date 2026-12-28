import 'package:movera_rider/shared/rider_look/rider_look_colors.dart';
import 'package:flutter/rendering.dart';

class AppColor {
  // ==========================================
  // MOVERA - IDENTITÉ BLEU & VERT
  // ==========================================

  // Couleurs principales de la marque
  static const Color navy = Color(0xFF061B44);
  static const Color blue = Color(0xFF055B95);
  static const Color teal = Color(0xFF1DA298);
  static const Color mint = Color(0xFF37C492);

  // Couleurs complémentaires
  static const Color darkCard = Color(0xFF1C2C4A);
  static const Color lightMint = Color(0xFFE6F7EF);
  static const Color lightBlue = Color(0xFFEAF3F8);

  // ==========================================
  // CONSTANTES EXISTANTES
  // Conservées pour la compatibilité
  // ==========================================

  // Couleur principale
  static const Color primary = Color(0xFF055B95);

  // Boutons : turquoise légèrement foncé
  // pour garder les textes blancs lisibles
  static const Color btn = Color(0xFF117C74);

  // Fonds
  static const Color secondary = Color(0xFFF5F9F9);
  static const Color bg = Color(0xFFFFFFFF);

  // Blanc et noir
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
  static const Color whiteText = Color(0xFFFFFFFF);

  // Titres
  static const Color title = RiderLook.ink;
  static const Color darkTitle = RiderLook.ink;

  // Textes secondaires
  static const Color hintText = RiderLook.muted;
  static const Color subtitle = RiderLook.muted;

  // Bordures
  static const Color border = Color(0xFF879599);

  // Couleurs fonctionnelles
  static const Color red = Color(0xFFE31E37);
  static const Color green = Color(0xFF168060);

  // Champs de formulaire
  static const Color textfieldFill = Color(0xFFECF4F2);

  // Fonds secondaires
  static const Color liteBlue = Color(0xFFEAF3F8);
  static const Color liteGrey = Color(0xFFF5F9F9);
}
