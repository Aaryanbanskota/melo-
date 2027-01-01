import 'package:flutter/material.dart';
import '../models/media_item.dart';
import '../services/local_account_storage.dart';
import '../widgets/premium_animations.dart';
import '../widgets/profile_avatar.dart';
import 'info_pages.dart';

/// Full-screen dark menu for Account, All Detected Media, Rescan, Settings, Legal, and Logout.
class AccountMenuSheet extends StatefulWidget {
  const AccountMenuSheet({
    super.key,
    required this.account,
    required this.allMedia,
    required this.showAllInLibrary,
    required this.accentColorValue,
    required this.onAccentColorChanged,
    required this.onOpenViewAccount,
    required this.onOpenAnalytics,
    required this.onOpenDetectedMedia,
    required this.onRescanMedia,
    required this.onPlayItem,
    required this.onToggleShowAllInLibrary,
    required this.onLogout,
  });

  final LocalAccount account;
  final List<MediaItem> allMedia;
  final bool showAllInLibrary;
  final int accentColorValue;
  final ValueChanged<int> onAccentColorChanged;
  final VoidCallback onOpenViewAccount;
  final VoidCallback onOpenAnalytics;
  final VoidCallback onOpenDetectedMedia;
  final VoidCallback onRescanMedia;
  final void Function(MediaItem item, List<MediaItem> queue) onPlayItem;
  final ValueChanged<bool> onToggleShowAllInLibrary;
  final VoidCallback onLogout;

  @override
  State<AccountMenuSheet> createState() => _AccountMenuSheetState();
}

class _AccountMenuSheetState extends State<AccountMenuSheet> {
  late bool _showAll;
  double _dx = 0;
  double _dy = 0;

  @override
  void initState() {
    super.initState();
    _showAll = widget.showAllInLibrary;
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF242424),
        title: const Text(
          'Log Out',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        content: const Text(
          'Are you sure you want to log out? Your local account will be cleared.',
          style: TextStyle(color: Color(0xFFBDBDBD)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF9E9E9E)),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE57373),
              foregroundColor: Colors.black,
            ),
            child: const Text(
              'Log Out',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      Navigator.of(context).pop();
      widget.onLogout();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onVerticalDragUpdate: (d) {
        if (d.delta.dy > 0 || _dy > 0) {
          setState(() => _dy = (_dy + d.delta.dy).clamp(0.0, 420.0));
        }
      },
      onVerticalDragEnd: (d) {
        if (_dy > 100 || (d.primaryVelocity ?? 0) > 450) {
          Navigator.of(context).pop();
        } else {
          setState(() => _dy = 0);
        }
      },
      onHorizontalDragUpdate: (d) {
        setState(() => _dx = (_dx + d.delta.dx).clamp(-420.0, 420.0));
      },
      onHorizontalDragEnd: (d) {
        if (_dx.abs() > 100 || (d.primaryVelocity?.abs() ?? 0) > 450) {
          Navigator.of(context).pop();
        } else {
          setState(() => _dx = 0);
        }
      },
      child: AnimatedContainer(
        duration: (_dx == 0 && _dy == 0)
            ? const Duration(milliseconds: 220)
            : Duration.zero,
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(_dx, _dy, 0),
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          children: [
            Row(
              children: [
                ProfileAvatar(
                  imagePath: widget.account.profileImagePath,
                  size: 46,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.account.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Age ${widget.account.age} • Local Account',
                        style: const TextStyle(
                          color: Color(0xFF9E9E9E),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            _MenuRow(
              label: 'View Account',
              trailingIcon: Icons.north_east_rounded,
              onTap: () {
                Navigator.of(context).pop();
                widget.onOpenViewAccount();
              },
            ),
            _MenuRow(
              label: 'Listening Stats',
              trailingIcon: Icons.bar_chart_rounded,
              onTap: () {
                Navigator.of(context).pop();
                widget.onOpenAnalytics();
              },
            ),
            _MenuRow(
              label: 'All Detected Media',
              trailingIcon: Icons.library_music_rounded,
              onTap: () {
                Navigator.of(context).pop();
                widget.onOpenDetectedMedia();
              },
            ),
            _MenuRow(
              label: 'Rescan Device Media',
              trailingIcon: Icons.refresh_rounded,
              onTap: () {
                Navigator.of(context).pop();
                widget.onRescanMedia();
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Show All Songs in Library',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: const Text(
                'Include all imported songs outside playlists',
                style: TextStyle(color: Color(0xFF8E8E8E), fontSize: 12),
              ),
              value: _showAll,
              activeThumbColor: const Color(0xFF1DB954),
              onChanged: (val) {
                setState(() => _showAll = val);
                widget.onToggleShowAllInLibrary(val);
              },
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Theme Accent Color',
                style: TextStyle(
                  color: Color(0xFFBDBDBD),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Row(
              children: const [
                0xFF1DB954, // Spotify Green
                0xFF2196F3, // Electric Blue
                0xFFE91E63, // Crimson
                0xFF9C27B0, // Royal Purple
                0xFFFFB300, // Gold
              ].map((argb) {
                final selected = widget.accentColorValue == argb;
                return Padding(
                  padding: const EdgeInsets.only(right: 12, bottom: 8),
                  child: GestureDetector(
                    onTap: () => widget.onAccentColorChanged(argb),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Color(argb),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected ? Colors.white : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: selected
                          ? const Icon(
                              Icons.check_rounded,
                              color: Colors.black,
                              size: 16,
                            )
                          : null,
                    ),
                  ),
                );
              }).toList(),
            ),
            _MenuRow(
              label: 'Log Out',
              onTap: _confirmLogout,
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: SizedBox(
                width: 24,
                child: Divider(color: Colors.white, thickness: 2),
              ),
            ),
            _MenuRow(
              label: 'Gestures & Shortcuts',
              small: true,
              onTap: () => Navigator.of(context).push(
                meloSmoothRoute<void>(MeloInfoPage.gestures()),
              ),
            ),
            _MenuRow(
              label: 'About App',
              small: true,
              onTap: () => Navigator.of(context).push(
                meloSmoothRoute<void>(MeloInfoPage.aboutApp()),
              ),
            ),
            _MenuRow(
              label: 'Open Source & MIT License',
              small: true,
              onTap: () => Navigator.of(context).push(
                meloSmoothRoute<void>(MeloInfoPage.openSource()),
              ),
            ),
            _MenuRow(
              label: 'Privacy Policy',
              small: true,
              onTap: () => Navigator.of(context).push(
                meloSmoothRoute<void>(MeloInfoPage.privacy()),
              ),
            ),
            _MenuRow(
              label: 'Terms & Conditions',
              small: true,
              onTap: () => Navigator.of(context).push(
                meloSmoothRoute<void>(MeloInfoPage.terms()),
              ),
            ),
          ],
        ),
      ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.label,
    required this.onTap,
    this.trailingIcon,
    this.small = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? trailingIcon;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: small ? 10 : 13),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontSize: small ? 16 : 21,
                fontWeight: small ? FontWeight.w600 : FontWeight.w700,
              ),
            ),
            if (trailingIcon != null) ...[
              const SizedBox(width: 10),
              Icon(trailingIcon, color: Colors.white, size: 20),
            ],
          ],
        ),
      ),
    );
  }
}
