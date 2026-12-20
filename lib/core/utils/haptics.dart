import 'package:flutter/services.dart';

class AppHaptics {
  const AppHaptics._();

  static void selection(bool enabled) {
    if (enabled) HapticFeedback.selectionClick();
  }

  static void light(bool enabled) {
    if (enabled) HapticFeedback.lightImpact();
  }

  static void medium(bool enabled) {
    if (enabled) HapticFeedback.mediumImpact();
  }
}
