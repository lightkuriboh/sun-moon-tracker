import 'dart:async';
import 'package:flutter/material.dart';

class TimelineScrubber extends StatefulWidget {
  final int currentMinute;
  final ValueChanged<int> onMinuteChanged;
  final VoidCallback onResetNow;
  final String photographyTip;

  const TimelineScrubber({
    super.key,
    required this.currentMinute,
    required this.onMinuteChanged,
    required this.onResetNow,
    required this.photographyTip,
  });

  @override
  State<TimelineScrubber> createState() => _TimelineScrubberState();
}

class _TimelineScrubberState extends State<TimelineScrubber> {
  bool _isPlaying = false;
  Timer? _timer;

  void _togglePlay() {
    setState(() {
      _isPlaying = !_isPlaying;
      if (_isPlaying) {
        _timer = Timer.periodic(const Duration(milliseconds: 70), (t) {
          final nextMin = (widget.currentMinute + 10) % 1440;
          widget.onMinuteChanged(nextMin);
        });
      } else {
        _timer?.cancel();
        _timer = null;
      }
    });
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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                  IconButton(
                    onPressed: _togglePlay,
                    icon: Icon(_isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill),
                    color: const Color(0xFF38BDF8),
                    iconSize: 28,
                  ),
                  TextButton(
                    onPressed: () {
                      if (_isPlaying) _togglePlay();
                      widget.onResetNow();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white70,
                      backgroundColor: Colors.white10,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    ),
                    child: const Text("Now", style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0x33FFB703)),
            ),
            child: Row(
              children: [
                const Text("💡", style: TextStyle(fontSize: 16)),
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
