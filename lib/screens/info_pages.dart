import 'package:flutter/material.dart';

/// Reusable dark-themed info page for Privacy, Terms & Conditions, and MIT License.
class MeloInfoPage extends StatelessWidget {
  const MeloInfoPage({
    super.key,
    required this.title,
    required this.sections,
  });

  final String title;
  final List<(String heading, String body)> sections;

  factory MeloInfoPage.privacy() => const MeloInfoPage(
        title: 'Privacy Policy',
        sections: [
          (
            '100% Local & Offline',
            'Melo does not collect, transmit, or sell your personal data. Your name, age, profile picture, playlists, and media index remain strictly on your device.',
          ),
          (
            'Media Scanning',
            'Melo scans standard local media folders on your device solely to detect audio and video files for playback.',
          ),
          (
            'Zero Telemetry',
            'No analytics, crash trackers, or third-party advertising SDKs are included in this application.',
          ),
        ],
      );

  factory MeloInfoPage.terms() => const MeloInfoPage(
        title: 'Terms & Conditions',
        sections: [
          (
            'Local Account Usage',
            'Your Melo account is stored locally on this device. Clearing app data or logging out removes your local profile.',
          ),
          (
            'Personal Media',
            'Melo is a media player for files stored on your device. You are responsible for ensuring you have the right to play the media files in your library.',
          ),
          (
            'No Warranty',
            'This software is provided "as is", without warranty of any kind, express or implied.',
          ),
        ],
      );

  factory MeloInfoPage.gestures() => const MeloInfoPage(
        title: 'Gestures & Shortcuts',
        sections: [
          (
            'Now Playing Gestures',
            '• Swipe Cover Left / Right: Peek next or previous track, or full-swipe to skip\n• Double-Tap Center: Like / favorite the current song or video\n• Double-Tap Video Left / Right: Rewind or forward 10 seconds\n• Pull Down: Minimize player\n• Swipe Up: Open Up Next Queue',
          ),
          (
            'Navigation & Library',
            '• Swipe Home ↔ Search ↔ Your Library horizontally\n• Swipe Left→Right or Pull Down to close playlists & Account menu\n• Long-Press any song or playlist for quick actions',
          ),
        ],
      );

  factory MeloInfoPage.aboutApp() => const MeloInfoPage(
        title: 'About Melo',
        sections: [
          (
            'Melo • v1.0.0+1',
            'A completely free, open-source, ultra-fast music and video player built with Flutter for Linux, Android, iOS, and Windows.',
          ),
          (
            'App Update Status',
            'You are running the latest version (v1.0.0). Melo works 100% offline with zero ads or tracking.',
          ),
          (
            'Features',
            '• Auto-detects all local music & videos\n• Embedded album covers & video frame previews\n• Built-in MX-style video player\n• Device & audio output detection (AirPods, Earphones, Speakers)\n• Local playlists & Liked Songs',
          ),
        ],
      );

  factory MeloInfoPage.openSource() => const MeloInfoPage(
        title: 'Open Source & MIT License',
        sections: [
          (
            'Free & Open Source',
            'Melo is completely free, ad-free, and open-source software built with Flutter.',
          ),
          (
            'MIT License',
            'Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, subject to the following conditions:\n\nThe above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.\n\nTHE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED.',
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: const Color(0xFF121212),
        foregroundColor: Colors.white,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(20),
        itemCount: sections.length,
        separatorBuilder: (_, _) => const SizedBox(height: 20),
        itemBuilder: (context, index) {
          final (heading, body) = sections[index];
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1E1E),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  heading,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  style: const TextStyle(
                    color: Color(0xFFBDBDBD),
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
