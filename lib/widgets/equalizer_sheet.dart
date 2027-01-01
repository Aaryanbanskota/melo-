import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/playback_controller.dart';
import '../services/theme_accent.dart';

/// Opens a 5-band Equalizer (62.50 Hz, 230 Hz, 910 Hz, 3,600 Hz, 14,000 Hz),
/// Bass Booster, Reverb, and live animated Visualizer bottom sheet.
Future<void> showMeloEqualizerSheet(
  BuildContext context,
  PlaybackController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF181818),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _MeloEqualizerSheet(controller: controller),
  );
}

class _MeloEqualizerSheet extends StatefulWidget {
  const _MeloEqualizerSheet({required this.controller});
  final PlaybackController controller;

  @override
  State<_MeloEqualizerSheet> createState() => _MeloEqualizerSheetState();
}

class _MeloEqualizerSheetState extends State<_MeloEqualizerSheet> {
  static const _bandLabels = [
    '62.50 Hz',
    '230 Hz',
    '910 Hz',
    '3,600 Hz',
    '14,000 Hz',
  ];
  static const _presets = [
    'Flat',
    'Bass Boost',
    'Vocal',
    'Rock',
    'Pop',
    'Electronic',
    'Cinema',
  ];
  static const _reverbs = [
    'None',
    'Small Room',
    'Medium Room',
    'Large Hall',
    'Plate',
  ];

  Timer? _vizTimer;
  double _phase = 0;

  @override
  void initState() {
    super.initState();
    _vizTimer = Timer.periodic(const Duration(milliseconds: 90), (_) {
      if (!mounted) return;
      if (widget.controller.isPlaying) {
        setState(() => _phase += 0.45);
      }
    });
  }

  @override
  void dispose() {
    _vizTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = meloAccentNotifier.value;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final bands = widget.controller.eqBands;
        final bass = widget.controller.bassStrength;
        final preset = widget.controller.eqPreset;
        final reverb = widget.controller.reverbPreset;

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFF424242),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.equalizer_rounded, color: accent, size: 22),
                    const SizedBox(width: 8),
                    const Text(
                      'Equalizer, Bass & Reverb',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        widget.controller.setEqualizer(
                          preset: 'Flat',
                          bassStrength: 0,
                          reverbPreset: 'None',
                          bandGains: const [0, 0, 0, 0, 0],
                        );
                      },
                      child: const Text(
                        'Reset',
                        style: TextStyle(color: Color(0xFFBDBDBD)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Live Visualizer
                Container(
                  height: 60,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF101010),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF282828)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: List.generate(20, (i) {
                      final bandIdx = (i / 4).floor().clamp(0, 4);
                      final bandBoost = (bands[bandIdx] + 12) / 24.0;
                      final bassFactor = i < 5 ? (bass / 1000.0) * 0.45 : 0.0;
                      final wave = widget.controller.isPlaying
                          ? (0.35 +
                              0.65 *
                                  (0.5 +
                                      0.5 *
                                          math.sin(_phase + i * 0.65)))
                          : 0.18;
                      final h = (8.0 +
                              36.0 *
                                  wave *
                                  (0.45 + 0.55 * bandBoost + bassFactor))
                          .clamp(6.0, 44.0);
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 85),
                        width: 6,
                        height: h,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 14),
                // Presets
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _presets.map((p) {
                      final selected = preset == p;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(p),
                          selected: selected,
                          selectedColor: accent,
                          backgroundColor: const Color(0xFF242424),
                          labelStyle: TextStyle(
                            color: selected ? Colors.black : Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                          onSelected: (_) {
                            widget.controller.setEqualizer(
                              preset: p,
                              bassStrength: bass,
                            );
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 14),
                // 5-Band Sliders (62.50 Hz, 230 Hz, 910 Hz, 3,600 Hz, 14,000 Hz)
                SizedBox(
                  height: 175,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: List.generate(5, (i) {
                      final db = bands[i];
                      return Expanded(
                        child: Column(
                          children: [
                            Text(
                              '${db >= 0 ? '+' : ''}${db.toStringAsFixed(0)}dB',
                              style: const TextStyle(
                                color: Color(0xFFBDBDBD),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Expanded(
                              child: RotatedBox(
                                quarterTurns: 3,
                                child: Slider(
                                  value: db,
                                  min: -12.0,
                                  max: 12.0,
                                  divisions: 24,
                                  activeColor: accent,
                                  inactiveColor: const Color(0xFF333333),
                                  onChanged: (val) {
                                    final next = List<double>.from(bands);
                                    next[i] = val;
                                    widget.controller.setEqualizer(
                                      preset: 'Custom',
                                      bassStrength: bass,
                                      bandGains: next,
                                    );
                                  },
                                ),
                              ),
                            ),
                            Text(
                              _bandLabels[i],
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 12),
                // Bass Booster Slider
                Row(
                  children: [
                    const Text(
                      'Bass Booster',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${(bass / 10).round()}%',
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: bass.toDouble(),
                  min: 0,
                  max: 1000,
                  divisions: 20,
                  activeColor: accent,
                  inactiveColor: const Color(0xFF333333),
                  onChanged: (val) {
                    widget.controller.setEqualizer(
                      preset: preset,
                      bassStrength: val.round(),
                    );
                  },
                ),
                const SizedBox(height: 8),
                // Reverb Selector
                const Text(
                  'Reverb',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _reverbs.map((r) {
                      final selected = reverb == r;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(r),
                          selected: selected,
                          selectedColor: accent,
                          backgroundColor: const Color(0xFF242424),
                          labelStyle: TextStyle(
                            color: selected ? Colors.black : Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                          onSelected: (_) {
                            widget.controller.setEqualizer(
                              preset: preset,
                              bassStrength: bass,
                              reverbPreset: r,
                            );
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
