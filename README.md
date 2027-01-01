<div align="center">

<img src="assets/images/melo_logo.png" alt="Melo Logo" width="160" />

# Melo

**Short for *melody* — a fast, offline-first, open-source music and video player built with Flutter.**

<p>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.12%2B-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" /></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/Dart-3.12.2-0175C2?style=for-the-badge&logo=dart&logoColor=white" alt="Dart" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-1DB954?style=for-the-badge&logo=opensourceinitiative&logoColor=white" alt="MIT License" /></a>
  <img src="https://img.shields.io/badge/Version-1.0.0-282828?style=for-the-badge&logo=semanticrelease&logoColor=white" alt="Version 1.0.0" />
</p>

<p>
  <img src="https://img.shields.io/badge/Linux-Supported-FCC624?style=flat-square&logo=linux&logoColor=black" alt="Linux" />
  <img src="https://img.shields.io/badge/Android-Supported-3DDC84?style=flat-square&logo=android&logoColor=black" alt="Android" />
  <img src="https://img.shields.io/badge/iOS-Supported-000000?style=flat-square&logo=apple&logoColor=white" alt="iOS" />
  <img src="https://img.shields.io/badge/Windows-Supported-0078D6?style=flat-square&logo=windows&logoColor=white" alt="Windows" />
  <img src="https://img.shields.io/badge/Telemetry-Zero-1DB954?style=flat-square&logo=shield&logoColor=white" alt="Zero Telemetry" />
  <img src="https://img.shields.io/badge/Ads-None-1DB954?style=flat-square&logo=adblock&logoColor=white" alt="No Ads" />
</p>

<p>
  <a href="#why-melo"><img src="https://img.shields.io/badge/Why_Melo-1E1E1E?style=for-the-badge&logo=bookstack&logoColor=white" alt="Why Melo" /></a>
  <a href="#features"><img src="https://img.shields.io/badge/Features-1E1E1E?style=for-the-badge&logo=lightning&logoColor=white" alt="Features" /></a>
  <a href="#gestures-and-shortcuts"><img src="https://img.shields.io/badge/Gestures-1E1E1E?style=for-the-badge&logo=touch&logoColor=white" alt="Gestures" /></a>
  <a href="#supported-formats"><img src="https://img.shields.io/badge/Formats-1E1E1E?style=for-the-badge&logo=vlcmediaplayer&logoColor=white" alt="Formats" /></a>
  <a href="#getting-started"><img src="https://img.shields.io/badge/Get_Started-1DB954?style=for-the-badge&logo=rocket&logoColor=white" alt="Get Started" /></a>
</p>

</div>

---

## Overview

**Melo** (short for **melody**) is a lightweight, cross-platform media player designed for people who own their music and videos and want a clean, responsive experience without subscriptions, cloud lock-in, or background tracking.

Built from the ground up with Flutter and Material 3 in a dark-first interface, Melo automatically scans your device for audio and video files, pulls embedded artwork and `.lrc` lyrics straight from your folders, and wraps everything in smooth gesture-driven playback.

---

## Why Melo

Most modern media apps either push you toward paid streaming, clutter your screen with ads, or force you to manually configure folders before playing a single track. Melo takes the opposite approach:

| What Matters | How Melo Handles It |
| :--- | :--- |
| **Privacy First** | 100% offline. Your profile, playlists, liked tracks, and media index never leave your device. Zero analytics, zero crash trackers, zero ad SDKs. |
| **Instant Library** | Powered by a Dart `Isolate` media scanner (`MediaScannerService`) that auto-detects local audio and video files without manual folder picking. |
| **Audio and Video Together** | Listen to lossless FLAC tracks or watch local videos in the built-in MX-style video player without switching apps. |
| **Rich Local Metadata** | Automatically extracts embedded album covers (ID3, FLAC, MP4) and video frame previews, with dominant color sampling for ambient player glow. |
| **Synced Lyrics** | Reads sibling `.lrc` timestamped lyric files next to your songs and supports saving custom lyrics locally per track. |
| **Output Aware** | Detects your device form factor (Phone, Tablet, Desktop) and active audio output (AirPods / Bluetooth earbuds, wired earphones, or speakers). |

---

## Features

### Playback and Queue Engine
- **Unified Audio & Video Playback** — Seamless switching between local audio tracks and in-app video playback (`video_player` on mobile, 15fps decoded frame rendering on desktop).
- **Queue & Modes** — Full Up Next queue management, Shuffle, Repeat (`off`, `all`, `one`), Mixed mode, and adjustable playback speed.
- **Sleep Timer & Stop After Track** — Built-in countdown sleep timer and a one-tap option to stop playback once the current track finishes.
- **Mini Player & Equalizer** — Persistent mini player bar with animated equalizer indicator while browsing your library.

### Library, Playlists, and Search
- **Local Playlists & Liked Songs** — Create, pin, and manage playlists locally with automatic 4-tile playlist collage artwork.
- **Newly Detected Media Prompts** — Automatically surfaces newly added files on your device so fresh downloads are ready to play right away.
- **Fast Search & Filtering** — Instant search across your local tracks, artists, albums, folders, and videos.

### Personalization (All Local)
- **Local Onboarding Profile** — Set your display name, age, and custom profile picture stored strictly on-device via `LocalAccountStorage`.
- **Dark-First Material 3 UI** — Tuned `#121212` dark canvas with dynamic accent colors sampled from whatever track you are playing.

---

## Gestures and Shortcuts

Melo is built around quick, natural gestures so you spend less time tapping small controls:

| Context | Gesture | Action |
| :--- | :--- | :--- |
| **Now Playing** | Swipe Cover Left / Right | Peek next or previous track, or full-swipe to skip |
| **Now Playing** | Double-Tap Center | Like / favorite the current song or video |
| **Video Player** | Double-Tap Left / Right | Rewind or forward 10 seconds |
| **Now Playing** | Pull Down | Minimize to the mini player bar |
| **Now Playing** | Swipe Up | Open the Up Next queue |
| **Navigation** | Horizontal Swipe | Switch smoothly between Home, Search, and Your Library |
| **Menus & Lists** | Swipe Left-to-Right / Pull Down | Close playlist detail views and the Account menu |
| **Library Items** | Long-Press | Open quick actions for any song or playlist |

---

## Supported Formats

Melo's scanner automatically indexes **24 audio formats** and **22 video formats**:

- **Audio**: `mp3`, `m4a`, `aac`, `flac`, `wav`, `ogg`, `opus`, `wma`, `alac`, `aiff`, `aif`, `amr`, `mid`, `midi`, `mka`, `m4b`, `m4p`, `ac3`, `dts`, `wv`, `ape`, `oga`, `spx`, `caf`
- **Video**: `mp4`, `mkv`, `webm`, `mov`, `avi`, `m4v`, `gif`, `3gp`, `3g2`, `flv`, `wmv`, `mpg`, `mpeg`, `ts`, `m2ts`, `mts`, `vob`, `ogv`, `rm`, `rmvb`, `asf`, `f4v`

---

## Architecture

```text
lib/
├── main.dart                         # App entry point and stage routing (Loading -> Onboarding -> Home)
├── models/
│   └── media_item.dart               # MediaItem and MediaPlaylist models
├── screens/
│   ├── home_screen.dart              # Main shell, tab navigation, and mini-player host
│   ├── now_playing_screen.dart       # Full-screen player, gestures, lyrics, and video view
│   ├── onboarding_screen.dart        # Local-only profile setup (name, avatar, age, consent)
│   ├── loading_screen.dart           # Startup splash and local account check
│   ├── playlist_detail_page.dart     # Playlist view and track management
│   ├── detected_media_page.dart      # Newly discovered local media view
│   ├── account_menu_sheet.dart       # Local account sheet and quick settings
│   ├── view_account_page.dart        # Profile details and management
│   ├── info_pages.dart               # Privacy, Terms, Gestures, About, and License pages
│   └── tabs/
│       ├── home_tab.dart             # Home feed and recently played/added sections
│       ├── search_tab.dart           # Local library search
│       └── library_tab.dart          # Playlists, liked songs, and folders
├── services/
│   ├── media_scanner_service.dart    # Isolate-powered local audio/video scanner
│   ├── playback_controller.dart      # Audio/video playback, queue, speed, and sleep timer
│   ├── artwork_service.dart          # Embedded cover extraction and dominant color sampling
│   ├── lyrics_service.dart           # Sibling .lrc parser and custom lyrics loader
│   ├── device_audio_detector.dart    # Device form factor and audio output detection
│   └── local_account_storage.dart    # On-device persistence via SharedPreferences
└── widgets/
    ├── mini_player_bar.dart          # Persistent bottom playback bar
    ├── media_artwork.dart            # Cached artwork and fallback renderer
    ├── mini_equalizer.dart           # Animated playback equalizer bars
    ├── playlist_collage.dart         # 4-tile playlist cover generator
    ├── premium_animations.dart       # Transitions and motion helpers
    ├── new_media_prompt_dialog.dart  # Dialog for newly detected local media
    ├── birthday_age_picker.dart      # Onboarding age selector
    └── profile_avatar.dart           # Local user avatar widget
```

---

## Getting Started

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) with Dart `^3.12.2`
- Platform toolchain for your target OS (Android SDK, Xcode for iOS, Linux/Windows desktop build tools)

### Build and Run from Source

```bash
# 1. Clone the repository
git clone https://github.com/Aaryanbanskota/melo-.git
cd melo-

# 2. Install dependencies
flutter pub get

# 3. Run on your connected device or desktop
flutter run
```

### Build Release Binaries

```bash
# Android APK
flutter build apk --release

# Linux Desktop
flutter build linux --release

# Windows Desktop
flutter build windows --release
```

A prebuilt Android APK is also included in [`apk/melo_new_apk.apk`](apk/melo_new_apk.apk).

---

## License

Melo is free and open-source software licensed under the **MIT License**. See the [LICENSE](LICENSE) file for the full text.

<div align="center">
  <br />
  <a href="LICENSE"><img src="https://img.shields.io/badge/Copyright_2027-Aaryan-1DB954?style=flat-square" alt="Copyright 2027 Aaryan" /></a>
</div>
