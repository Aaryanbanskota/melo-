import 'dart:io';
import 'package:flutter/material.dart';

enum DeviceFormFactor { phone, tablet, desktop }

enum AudioOutputKind { airpods, earphones, speaker }

class DeviceAudioStatus {
  const DeviceAudioStatus({
    required this.device,
    required this.audioOutput,
    required this.outputLabel,
  });

  final DeviceFormFactor device;
  final AudioOutputKind audioOutput;
  final String outputLabel;

  IconData get deviceIcon => switch (device) {
        DeviceFormFactor.phone => Icons.smartphone_rounded,
        DeviceFormFactor.tablet => Icons.tablet_mac_rounded,
        DeviceFormFactor.desktop => Icons.computer_rounded,
      };

  IconData get audioIcon => switch (audioOutput) {
        AudioOutputKind.airpods => Icons.earbuds_rounded,
        AudioOutputKind.earphones => Icons.headphones_rounded,
        AudioOutputKind.speaker => Icons.speaker_rounded,
      };

  String get deviceLabel => switch (device) {
        DeviceFormFactor.phone => 'Phone',
        DeviceFormFactor.tablet => 'Tablet',
        DeviceFormFactor.desktop => 'Desktop',
      };
}

/// Detects the current device form factor (phone/tablet/desktop) and
/// active audio output (AirPods/Bluetooth, wired earphones, or speakers).
class DeviceAudioDetector {
  DeviceAudioDetector._();
  static final DeviceAudioDetector instance = DeviceAudioDetector._();

  DeviceFormFactor detectDevice(BuildContext context) {
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      return DeviceFormFactor.desktop;
    }
    final shortest = MediaQuery.sizeOf(context).shortestSide;
    return shortest >= 600 ? DeviceFormFactor.tablet : DeviceFormFactor.phone;
  }

  Future<DeviceAudioStatus> detectStatus(BuildContext context) async {
    final device = detectDevice(context);
    var kind = AudioOutputKind.speaker;
    var label = 'Speaker';

    if (Platform.isLinux) {
      try {
        final res = await Process.run('pactl', ['list', 'sinks', 'short']);
        if (res.exitCode == 0) {
          final out = res.stdout.toString().toLowerCase();
          if (out.contains('airpods') ||
              out.contains('bluez') ||
              out.contains('bluetooth')) {
            kind = AudioOutputKind.airpods;
            label = out.contains('airpods') ? 'AirPods' : 'Wireless Earbuds';
          } else if (out.contains('headphone') ||
              out.contains('headset') ||
              out.contains('earphone')) {
            kind = AudioOutputKind.earphones;
            label = 'Earphones';
          }
        }
      } catch (_) {}
    }

    return DeviceAudioStatus(
      device: device,
      audioOutput: kind,
      outputLabel: label,
    );
  }
}
