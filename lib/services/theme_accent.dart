import 'package:flutter/material.dart';

/// Global reactive accent color notifier so Theme Accent changes update
/// buttons, sliders, active pills, and highlights immediately across Melo.
final ValueNotifier<Color> meloAccentNotifier = ValueNotifier<Color>(
  const Color(0xFF1DB954),
);
