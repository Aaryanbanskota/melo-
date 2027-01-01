import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../models/media_item.dart';
import '../services/local_account_storage.dart';
import '../services/theme_accent.dart';
import '../widgets/media_artwork.dart';
import '../widgets/melo_cake_icon.dart';
import '../widgets/premium_animations.dart';
import '../widgets/profile_avatar.dart';

/// Spotify-style Profile & Account page with:
/// - Editable circular avatar and display name
/// - Multi-step locked birthday/age editor
/// - Top tracks this month
/// - Artists row where users can upload custom artist pictures
/// - Shortcut to Listening Stats (Analytics)
class ViewAccountPage extends StatefulWidget {
  const ViewAccountPage({
    super.key,
    required this.account,
    required this.storage,
    required this.allMedia,
    required this.playCounts,
    required this.playlistCount,
    required this.artistImages,
    required this.onAccountUpdated,
    required this.onArtistImagesUpdated,
    required this.onPlayItem,
    required this.onOpenAnalytics,
    this.onOpenArtistPage,
    this.onOpenSettings,
    this.isEmbeddedTab = false,
  });

  final LocalAccount account;
  final LocalAccountStorage storage;
  final List<MediaItem> allMedia;
  final Map<String, int> playCounts;
  final int playlistCount;
  final Map<String, String> artistImages;
  final void Function(LocalAccount updated) onAccountUpdated;
  final ValueChanged<Map<String, String>> onArtistImagesUpdated;
  final void Function(MediaItem item, List<MediaItem> queue) onPlayItem;
  final VoidCallback onOpenAnalytics;
  final void Function(String artistName, List<MediaItem> items)? onOpenArtistPage;
  final VoidCallback? onOpenSettings;
  final bool isEmbeddedTab;

  @override
  State<ViewAccountPage> createState() => _ViewAccountPageState();
}

class _ViewAccountPageState extends State<ViewAccountPage> {
  late LocalAccount _account;
  late Map<String, String> _artistImages;
  double _dx = 0;

  @override
  void initState() {
    super.initState();
    _account = widget.account;
    _artistImages = Map<String, String>.from(widget.artistImages);
  }

  Future<void> _pickProfilePicture() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (picked == null || picked.path.isEmpty) return;

      var savedPath = picked.path;
      try {
        final appDir = await getApplicationSupportDirectory();
        final ext = picked.path.contains('.')
            ? picked.path.substring(picked.path.lastIndexOf('.'))
            : '.png';
        final target = File('${appDir.path}/profile_avatar$ext');
        await File(picked.path).copy(target.path);
        await FileImage(target).evict();
        savedPath = target.path;
      } catch (_) {}

      final updated = await widget.storage.saveAccount(
        name: _account.name,
        age: _account.age,
        acceptedTerms: true,
        profileImagePath: savedPath,
      );
      if (!mounted) return;
      setState(() => _account = updated);
      widget.onAccountUpdated(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile picture updated')),
      );
    } catch (_) {}
  }

  Future<void> _editNameDialog() async {
    final ctrl = TextEditingController(text: _account.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF222222),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Edit Profile Name',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 40,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            counterText: '',
            filled: true,
            fillColor: const Color(0xFF2D2D2D),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF9E9E9E)),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1DB954),
              foregroundColor: Colors.black,
            ),
            child: const Text(
              'Save',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (newName == null || newName.isEmpty || newName == _account.name) return;
    final updated = await widget.storage.saveAccount(
      name: newName,
      age: _account.age,
      acceptedTerms: true,
      profileImagePath: _account.profileImagePath,
    );
    if (!mounted) return;
    setState(() => _account = updated);
    widget.onAccountUpdated(updated);
  }

  /// Intentionally multi-step (3 full-page steps) so birthday cannot be changed casually.
  Future<void> _startHardBirthdayEditFlow() async {
    // Page 1: Figma confirmation screen with exact cake icon
    final step1 = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (ctx) => MeloSwipeDismissWrapper(
          child: Scaffold(
            backgroundColor: const Color(0xFF222222),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text(
                      'back',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const Spacer(),
                  const Center(child: MeloCakeIcon(size: 148)),
                  const SizedBox(height: 28),
                  const Text(
                    'Are you sure you want to\nupgrade your birthday ?',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 27,
                      fontWeight: FontWeight.w900,
                      height: 1.2,
                    ),
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Color(0xFF8E8E8E)),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text(
                          'Go back',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      const Spacer(),
                      ElevatedButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2CA64B),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 30,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text(
                          'Yes',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
        ),
      ),
    );
    if (step1 != true || !mounted) return;

    // Page 2: Identity Verification (current age + exact phrase "CHANGE BIRTHDAY")
    final ageVerifyCtrl = TextEditingController();
    final phraseCtrl = TextEditingController();
    String? verifyError;
    final step2 = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setPageState) => MeloSwipeDismissWrapper(
            child: Scaffold(
              backgroundColor: const Color(0xFF222222),
            body: SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextButton.icon(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.zero,
                      ),
                      icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      label: const Text(
                        'back',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Spacer(),
                    const Center(child: MeloCakeIcon(size: 120)),
                    const SizedBox(height: 20),
                    const Text(
                      'Verify your identity',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Enter your current age and type CHANGE BIRTHDAY to unlock.',
                      style: TextStyle(color: Color(0xFFBDBDBD), fontSize: 14),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: ageVerifyCtrl,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Current Age',
                        labelStyle: const TextStyle(color: Color(0xFF9E9E9E)),
                        filled: true,
                        fillColor: const Color(0xFF333333),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phraseCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Type CHANGE BIRTHDAY',
                        labelStyle: const TextStyle(color: Color(0xFF9E9E9E)),
                        filled: true,
                        fillColor: const Color(0xFF333333),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    if (verifyError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        verifyError!,
                        style: const TextStyle(
                          color: Color(0xFFE57373),
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const Spacer(),
                    Row(
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFF8E8E8E)),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: const Text(
                            'Go back',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        const Spacer(),
                        ElevatedButton(
                          onPressed: () {
                            final enteredAge =
                                int.tryParse(ageVerifyCtrl.text.trim());
                            final phrase = phraseCtrl.text.trim();
                            if (enteredAge != _account.age ||
                                phrase != 'CHANGE BIRTHDAY') {
                              setPageState(() {
                                verifyError =
                                    'Verification failed. Check your current age and exact phrase.';
                              });
                              return;
                            }
                            Navigator.of(ctx).pop(true);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2CA64B),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 28,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: const Text(
                            'Verify',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
            ),
          ),
        ),
      ),
    );
    ageVerifyCtrl.dispose();
    phraseCtrl.dispose();
    if (step2 != true || !mounted) return;

    // Page 3: Figma "Enter your new Birthday" (day / month / year + New age :)
    final dayCtrl = TextEditingController();
    final monthCtrl = TextEditingController();
    final yearCtrl = TextEditingController();
    int? computedAge;
    String? dateError;

    int? calcAge(int d, int m, int y) {
      final now = DateTime.now();
      if (y < 1900 || y > now.year || m < 1 || m > 12 || d < 1 || d > 31) {
        return null;
      }
      final dob = DateTime(y, m, d);
      if (dob.year != y || dob.month != m || dob.day != d || dob.isAfter(now)) {
        return null;
      }
      var age = now.year - dob.year;
      if (now.month < dob.month ||
          (now.month == dob.month && now.day < dob.day)) {
        age--;
      }
      return (age >= 1 && age <= 120) ? age : null;
    }

    final step3 = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setPageState) {
            void recompute() {
              final d = int.tryParse(dayCtrl.text.trim());
              final m = int.tryParse(monthCtrl.text.trim());
              final y = int.tryParse(yearCtrl.text.trim());
              setPageState(() {
                dateError = null;
                computedAge = (d != null && m != null && y != null)
                    ? calcAge(d, m, y)
                    : null;
              });
            }

            return MeloSwipeDismissWrapper(
              child: Scaffold(
                backgroundColor: const Color(0xFF222222),
              body: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextButton.icon(
                        onPressed: () => Navigator.of(ctx).pop(),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                        ),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text(
                          'back',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const Spacer(),
                      const Center(child: MeloCakeIcon(size: 148)),
                      const SizedBox(height: 24),
                      const Text(
                        'Enter your new Birthday',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF3A3A3A),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: dayCtrl,
                                keyboardType: TextInputType.number,
                                textAlign: TextAlign.center,
                                maxLength: 2,
                                onChanged: (_) => recompute(),
                                style: const TextStyle(color: Colors.white),
                                decoration: const InputDecoration(
                                  counterText: '',
                                  hintText: 'day',
                                  hintStyle:
                                      TextStyle(color: Color(0xFFBDBDBD)),
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                            Expanded(
                              child: TextField(
                                controller: monthCtrl,
                                keyboardType: TextInputType.number,
                                textAlign: TextAlign.center,
                                maxLength: 2,
                                onChanged: (_) => recompute(),
                                style: const TextStyle(color: Colors.white),
                                decoration: const InputDecoration(
                                  counterText: '',
                                  hintText: 'month',
                                  hintStyle:
                                      TextStyle(color: Color(0xFFBDBDBD)),
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                            Expanded(
                              child: TextField(
                                controller: yearCtrl,
                                keyboardType: TextInputType.number,
                                textAlign: TextAlign.center,
                                maxLength: 4,
                                onChanged: (_) => recompute(),
                                style: const TextStyle(color: Colors.white),
                                decoration: const InputDecoration(
                                  counterText: '',
                                  hintText: 'year',
                                  hintStyle:
                                      TextStyle(color: Color(0xFFBDBDBD)),
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        computedAge != null
                            ? 'New age : $computedAge'
                            : 'New age :',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (dateError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          dateError!,
                          style: const TextStyle(
                            color: Color(0xFFE57373),
                            fontSize: 13,
                          ),
                        ),
                      ],
                      const Spacer(),
                      Row(
                        children: [
                          OutlinedButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Color(0xFF8E8E8E)),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: const Text(
                              'Go back',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          const Spacer(),
                          ElevatedButton(
                            onPressed: () {
                              if (computedAge == null) {
                                setPageState(() {
                                  dateError =
                                      'Please enter a valid day, month, and year.';
                                });
                                return;
                              }
                              Navigator.of(ctx).pop(computedAge);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2CA64B),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 26,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: const Text(
                              'Upgrade',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
              ),
            );
          },
        ),
      ),
    );
    dayCtrl.dispose();
    monthCtrl.dispose();
    yearCtrl.dispose();

    if (step3 == null || !mounted) return;
    final updated = await widget.storage.saveAccount(
      name: _account.name,
      age: step3,
      acceptedTerms: true,
      profileImagePath: _account.profileImagePath,
    );
    if (!mounted) return;
    setState(() => _account = updated);
    widget.onAccountUpdated(updated);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Birthday updated after verification')),
    );
  }

  Future<void> _editArtistPicture(String artist) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                artist,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              subtitle: const Text(
                'Customize artist picture',
                style: TextStyle(color: Color(0xFF9E9E9E)),
              ),
            ),
            const Divider(color: Color(0xFF2E2E2E)),
            if (widget.onOpenArtistPage != null)
              ListTile(
                leading: const Icon(Icons.person_rounded, color: Colors.white),
                title: const Text(
                  'Open artist page',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.of(ctx).pop('open'),
              ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: Colors.white),
              title: const Text(
                'Upload artist picture',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () => Navigator.of(ctx).pop('upload'),
            ),
            if (_artistImages.containsKey(artist.trim().toLowerCase()))
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFE57373)),
                title: const Text(
                  'Remove artist picture',
                  style: TextStyle(color: Color(0xFFE57373)),
                ),
                onTap: () => Navigator.of(ctx).pop('remove'),
              ),
          ],
        ),
      ),
    );

    if (action == null) return;
    if (action == 'open') {
      final items = widget.allMedia
          .where((m) => m.artist.toLowerCase() == artist.toLowerCase())
          .toList();
      widget.onOpenArtistPage?.call(
        artist,
        items.isNotEmpty ? items : widget.allMedia,
      );
      return;
    }
    if (action == 'remove') {
      await widget.storage.saveArtistImage(artist, null);
      if (!mounted) return;
      setState(() {
        _artistImages.remove(artist.trim().toLowerCase());
      });
      widget.onArtistImagesUpdated(Map<String, String>.from(_artistImages));
      return;
    }

    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 85,
      );
      if (picked == null || picked.path.isEmpty) return;

      var savedPath = picked.path;
      try {
        final appDir = await getApplicationSupportDirectory();
        final ext = picked.path.contains('.')
            ? picked.path.substring(picked.path.lastIndexOf('.'))
            : '.png';
        final safeKey =
            artist.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
        final target = File(
          '${appDir.path}/artist_${safeKey}_${DateTime.now().millisecondsSinceEpoch}$ext',
        );
        await File(picked.path).copy(target.path);
        savedPath = target.path;
      } catch (_) {}

      await widget.storage.saveArtistImage(artist, savedPath);
      if (!mounted) return;
      setState(() {
        _artistImages[artist.trim().toLowerCase()] = savedPath;
      });
      widget.onArtistImagesUpdated(Map<String, String>.from(_artistImages));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final topTracks = List<MediaItem>.from(widget.allMedia)
      ..sort((a, b) {
        final cb = widget.playCounts[b.path] ?? 0;
        final ca = widget.playCounts[a.path] ?? 0;
        if (cb != ca) return cb.compareTo(ca);
        return b.modifiedMs.compareTo(a.modifiedMs);
      });
    final topFour = topTracks.take(4).toList();

    // Unique artists sorted by total play count
    final artistScores = <String, int>{};
    for (final item in widget.allMedia) {
      final c = widget.playCounts[item.path] ?? 0;
      artistScores[item.artist] = (artistScores[item.artist] ?? 0) + c + 1;
    }
    final topArtists = artistScores.keys.toList()
      ..sort((a, b) => (artistScores[b] ?? 0).compareTo(artistScores[a] ?? 0));

    final songsCount = widget.allMedia.where((e) => e.isAudio).length;
    final videosCount = widget.allMedia.where((e) => e.isVideo).length;

    return ValueListenableBuilder<Color>(
      valueListenable: meloAccentNotifier,
      builder: (context, accent, _) {
        final content = Scaffold(
          backgroundColor: const Color(0xFF121212),
          body: CustomScrollView(
            slivers: [
              SliverAppBar(
                automaticallyImplyLeading: !widget.isEmbeddedTab,
                backgroundColor: const Color(0xFF3E3E3E),
                foregroundColor: Colors.white,
                pinned: true,
                expandedHeight: 220,
                actions: [
                  if (widget.onOpenSettings != null)
                    IconButton(
                      tooltip: 'Settings',
                      onPressed: widget.onOpenSettings,
                      icon: const Icon(
                        Icons.settings_outlined,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF4A4A4A), Color(0xFF1E1E1E)],
                      ),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      20,
                      widget.isEmbeddedTab ? 28 : 72,
                      20,
                      20,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                    GestureDetector(
                      onTap: _pickProfilePicture,
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          ProfileAvatar(
                            imagePath: _account.profileImagePath,
                            size: 104,
                            borderWidth: 2,
                          ),
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF121212),
                                width: 2,
                              ),
                            ),
                            child: const Icon(
                              Icons.edit_rounded,
                              size: 15,
                              color: Color(0xFF121212),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Profile',
                            style: TextStyle(
                              color: Color(0xFFE0E0E0),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          GestureDetector(
                            onTap: _editNameDialog,
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    _account.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 28,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.edit_outlined,
                                  color: Color(0xFFBDBDBD),
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${widget.playlistCount} Playlists • ${topArtists.length} Artists',
                            style: const TextStyle(
                              color: Color(0xFFBDBDBD),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ElevatedButton.icon(
                        onPressed: widget.onOpenAnalytics,
                        icon: const Icon(Icons.bar_chart_rounded, size: 18),
                        label: const Text('Listening stats'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.black,
                          textStyle: const TextStyle(fontWeight: FontWeight.w800),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: _startHardBirthdayEditFlow,
                        icon: const Icon(Icons.lock_outline_rounded, size: 16),
                        label: Text('Age ${_account.age}'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFBDBDBD),
                          side: const BorderSide(color: Color(0xFF3A3A3A)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A1A),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _ProfileStatPill(
                          label: 'Songs',
                          value: '$songsCount',
                          accent: accent,
                        ),
                        _ProfileStatPill(
                          label: 'Videos',
                          value: '$videosCount',
                          accent: accent,
                        ),
                        _ProfileStatPill(
                          label: 'Playlists',
                          value: '${widget.playlistCount}',
                          accent: accent,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'Top tracks this month',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Only visible to you',
                    style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
          if (topFour.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Text(
                  'Play some songs to build your top tracks.',
                  style: TextStyle(color: Color(0xFF9E9E9E)),
                ),
              ),
            )
          else
            SliverList.builder(
              itemCount: topFour.length,
              itemBuilder: (context, index) {
                final item = topFour[index];
                final plays = widget.playCounts[item.path] ?? 0;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 20,
                        child: Text(
                          '${index + 1}',
                          style: const TextStyle(
                            color: Color(0xFFBDBDBD),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      MediaArtwork(item: item, size: 44, borderRadius: 6),
                    ],
                  ),
                  title: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    '${item.artist} • ${item.album}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFF9E9E9E)),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (plays > 0)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(
                            '$plays plays',
                            style: const TextStyle(
                              color: Color(0xFF9E9E9E),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      const Icon(
                        Icons.check_circle_rounded,
                        color: Color(0xFF1DB954),
                        size: 18,
                      ),
                    ],
                  ),
                  onTap: () => widget.onPlayItem(item, topFour),
                );
              },
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
              child: Row(
                children: [
                  const Text(
                    'Top Artists',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    'Tap to set picture',
                    style: TextStyle(color: Color(0xFF8E8E8E), fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 144,
              child: topArtists.isEmpty
                  ? const Center(
                      child: Text(
                        'No artists detected yet.',
                        style: TextStyle(color: Color(0xFF9E9E9E)),
                      ),
                    )
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: topArtists.take(15).length,
                      separatorBuilder: (_, _) => const SizedBox(width: 14),
                      itemBuilder: (context, index) {
                        final artist = topArtists[index];
                        final imgPath =
                            _artistImages[artist.trim().toLowerCase()];
                        final hasImg = imgPath != null &&
                            imgPath.isNotEmpty &&
                            File(imgPath).existsSync();
                        return GestureDetector(
                          onTap: () => _editArtistPicture(artist),
                          child: SizedBox(
                            width: 96,
                            child: Column(
                              children: [
                                Stack(
                                  alignment: Alignment.bottomRight,
                                  children: [
                                    hasImg
                                        ? CircleAvatar(
                                            radius: 44,
                                            backgroundImage:
                                                FileImage(File(imgPath)),
                                          )
                                        : CircleAvatar(
                                            radius: 44,
                                            backgroundColor:
                                                const Color(0xFF282828),
                                            child: Text(
                                              artist.isNotEmpty
                                                  ? artist[0].toUpperCase()
                                                  : '?',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 28,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF1DB954),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: const Color(0xFF121212),
                                          width: 1.5,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.camera_alt_rounded,
                                        size: 12,
                                        color: Colors.black,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 84)),
        ],
      ),
        );

        if (widget.isEmbeddedTab) return content;

        return GestureDetector(
          onHorizontalDragUpdate: (d) {
            if (d.delta.dx > 0 || _dx > 0) {
              setState(() => _dx = (_dx + d.delta.dx).clamp(0.0, 380.0));
            }
          },
          onHorizontalDragEnd: (d) {
            if (_dx > 95 || (d.primaryVelocity ?? 0) > 450) {
              Navigator.of(context).pop();
            } else {
              setState(() => _dx = 0);
            }
          },
          child: AnimatedContainer(
            duration:
                _dx == 0 ? const Duration(milliseconds: 200) : Duration.zero,
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(_dx, 0, 0),
            child: content,
          ),
        );
      },
    );
  }
}

class _ProfileStatPill extends StatelessWidget {
  const _ProfileStatPill({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            color: accent,
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF9E9E9E),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
