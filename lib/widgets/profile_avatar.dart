import 'dart:io';
import 'package:flutter/material.dart';

/// Displays the user's uploaded profile picture if available, or the Melo logo fallback.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.imagePath,
    this.size = 44,
    this.borderColor = const Color(0xFF3E3E3E),
    this.borderWidth = 1.5,
  });

  final String? imagePath;
  final double size;
  final Color borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final hasValidFile =
        imagePath != null && imagePath!.isNotEmpty && File(imagePath!).existsSync();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF2B2B2B),
        border: Border.all(color: borderColor, width: borderWidth),
      ),
      clipBehavior: Clip.antiAlias,
      child: hasValidFile
          ? Image.file(
              File(imagePath!),
              fit: BoxFit.cover,
              cacheWidth: (size * 3).round(),
              errorBuilder: (_, _, _) => _fallback(),
            )
          : _fallback(),
    );
  }

  Widget _fallback() {
    return Padding(
      padding: EdgeInsets.all(size * 0.16),
      child: Image.asset(
        'assets/images/melo_logo.png',
        fit: BoxFit.contain,
      ),
    );
  }
}
