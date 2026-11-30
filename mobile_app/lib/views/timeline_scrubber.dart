import 'dart:async';
import 'package:flutter/material.dart';
import '../models/ephemeris_models.dart';

class TimelineScrubber extends StatefulWidget {
  final int currentMinute;
  final ValueChanged<int> onMinuteChanged;
  final VoidCallback onResetNow;
  final String photographyTip;
  final SolarTimesData? solarTimes;

  const TimelineScrubber({
    super.key,
    required this.currentMinute,
    required this.onMinuteChanged,
    required this.onResetNow,
    required this.photographyTip,
    this.solarTimes,
  });

  @override
  State<TimelineScrubber> createState() => _TimelineScrubberState();

  /// Parses `"HH:MM"` or `"HH:MM - HH:MM"` (taking the first timestamp) into minute-of-day [0..1439].
  static int? parseTimeToMinute(String? raw) {
    if (raw == null || raw.isEmpty || raw.startsWith('--')) return null;
    final first = raw.split('-').first.trim();
    final parts = first.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0].trim());
    final m = int.tryParse(parts[1].trim());
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return null;
    return h * 60 + m;
  }
}

class _TimelineScrubberState extends State<TimelineScrubber> {
  static const List<(String, int)> _speedPresets = [
    ('1x', 5),
    ('2x', 10),
    ('4x', 20),
  ];

  bool _isPlaying = false;
  int _speedIndex = 1; // Default 2x (10 min/tick)
  Timer? _timer;

  void _togglePlay() {
    setState(() {
      _isPlaying = !_isPlaying;
      if (_isPlaying) {
        _timer = Timer.periodic(const Duration(milliseconds: 70), (t) {
          final step = _speedPresets[_speedIndex].$2;
          final nextMin = (widget.currentMinute + step) % 1440;
          widget.onMinuteChanged(nextMin);
        });
      } else {
        _timer?.cancel();
        _timer = null;
      }
    });
  }

  void _cycleSpeed() {
    setState(() {
      _speedIndex = (_speedIndex + 1) % _speedPresets.length;
    });
  }

  void _jumpToMinute(int targetMinute) {
    if (_isPlaying) _togglePlay();
    widget.onMinuteChanged(targetMinute.clamp(0, 1439));
  }

  List<(String, int, Color)> _buildQuickJumps() {
    final st = widget.solarTimes;
    if (st == null) return const [];
    final items = <(String, int, Color)>[];
    final sunrise = TimelineScrubber.parseTimeToMinute(st.sunrise);
    final noon = TimelineScrubber.parseTimeToMinute(st.solarNoon);
    final goldenPm = TimelineScrubber.parseTimeToMinute(st.goldenHourEvening);
    final sunset = TimelineScrubber.parseTimeToMinute(st.sunset);
    final astroDusk = TimelineScrubber.parseTimeToMinute(st.astroDusk);

    if (sunrise != null) items.add(('🌅 Sunrise', sunrise, const Color(0xFFF59E0B)));
    if (noon != null) items.add(('☀️ Noon', noon, const Color(0xFFFFB703)));
    if (goldenPm != null) items.add(('✨ Golden', goldenPm, const Color(0xFFFB923C)));
    if (sunset != null) items.add(('🌇 Sunset', sunset, const Color(0xFFF43F5E)));
    if (astroDusk != null) {
      items.add(('🌌 Dark', astroDusk, const Color(0xFFA855F7)));
    }
    return items;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.currentMinute ~/ 60;
    final m = widget.currentMinute % 60;
    final timeStr = '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    final quickJumps = _buildQuickJumps();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xEE0B1120),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.access_time_rounded, color: Color(0xFFFFB703), size: 18),
                  const SizedBox(width: 8),
                  Text(
                    timeStr,
                    style: const TextStyle(
                      color: Color(0xFFFFB703),
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  GestureDetector(
                    onTap: _cycleSpeed,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Text(
                        _speedPresets[_speedIndex].$1,
                        style: const TextStyle(
                          color: Color(0xFF38BDF8),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _togglePlay,
                    icon: Icon(_isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill),
                    color: const Color(0xFF38BDF8),
                    iconSize: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    constraints: const BoxConstraints(),
                  ),
                  TextButton(
                    onPressed: () {
                      if (_isPlaying) _togglePlay();
                      widget.onResetNow();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white70,
                      backgroundColor: Colors.white10,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: const Size(0, 28),
                    ),
                    child: const Text("Now", style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
          if (quickJumps.isNotEmpty) ...[
            const SizedBox(height: 4),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: quickJumps.map((item) {
                  final label = item.$1;
                  final targetMin = item.$2;
                  final accent = item.$3;
                  final diff = (widget.currentMinute - targetMin).abs();
                  final isNear = diff <= 12 || (1440 - diff) <= 12;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: GestureDetector(
                      onTap: () => _jumpToMinute(targetMin),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isNear
                              ? accent.withValues(alpha: 0.24)
                              : const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isNear ? accent : Colors.white12,
                            width: isNear ? 1.2 : 0.8,
                          ),
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            color: isNear ? Colors.white : Colors.white70,
                            fontSize: 10,
                            fontWeight: isNear ? FontWeight.bold : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              activeTrackColor: const Color(0xFFFFB703),
              inactiveTrackColor: Colors.white24,
              thumbColor: Colors.white,
            ),
            child: Slider(
              min: 0,
              max: 1439,
              value: widget.currentMinute.toDouble(),
              onChanged: (val) {
                if (_isPlaying) _togglePlay();
                widget.onMinuteChanged(val.toInt());
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0x33FFB703)),
            ),
            child: Row(
              children: [
                const Text("💡", style: TextStyle(fontSize: 15)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.photographyTip,
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
