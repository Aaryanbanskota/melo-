import 'package:flutter/material.dart';

/// Global reactive accent color notifier so Theme Accent changes update
/// buttons, sliders, active pills, and highlights immediately across Melo.
final ValueNotifier<Color> meloAccentNotifier = ValueNotifier<Color>(
  const Color(0xFF1DB954),
);

/// Pure OLED `#000000` battery-saver mode notifier.
final ValueNotifier<bool> meloOledBlackNotifier = ValueNotifier<bool>(false);

/// Audio-only Pocket / Low-Power mode notifier (disables animations & dims UI).
final ValueNotifier<bool> meloPocketModeNotifier = ValueNotifier<bool>(false);
