import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Core palette
  static const Color charcoal = Color(0xFF1A1A2E);
  static const Color charcoalLight = Color(0xFF232342);
  static const Color charcoalLighter = Color(0xFF2D2D4D);
  static const Color gold = Color(0xFFC9A84C);
  static const Color goldDark = Color(0xFFA88A3A);
  static const Color warmWhite = Color(0xFFF5F0E8);

  // Status colors
  static const Color success = Color(0xFF3FB27F);
  static const Color danger = Color(0xFFE0554E);
  static const Color warning = Color(0xFFE0B03F);
  static const Color info = Color(0xFF4C9DC9);

  /// [danger] lightened for text on the dark surfaces (>= 4.5:1 on cards).
  static const Color dangerText = Color(0xFFF28B85);

  /// [danger] darkened as a fill behind white labels (5.4:1).
  static const Color dangerFill = Color(0xFFC0392B);

  /// Text-safe variant of a status color used on dark surfaces.
  static Color textOn(Color c) => c == danger ? dangerText : c;

  // Table status
  static const Color tableFree = Color(0xFF3FB27F);
  static const Color tableOccupied = Color(0xFFE0554E);
  static const Color tableReserved = Color(0xFFE0B03F);

  // Light theme surfaces
  static const Color lightBg = Color(0xFFF7F5F2);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightText = Color(0xFF1A1A2E);
}
