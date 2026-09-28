import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Makes every SnackBar in the app appear as a toast in the middle of the
/// screen (floating, rounded, fixed width) instead of a bar at the bottom.
ThemeData withCenteredToasts(ThemeData theme, Size screen) {
  const toastHeight = 56.0;
  return theme.copyWith(
    snackBarTheme: theme.snackBarTheme.copyWith(
      behavior: SnackBarBehavior.floating,
      width: math.min(460, screen.width - 32),
      insetPadding: EdgeInsets.only(bottom: math.max(24, (screen.height - toastHeight) / 2)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 12,
    ),
  );
}
