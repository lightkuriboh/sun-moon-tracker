import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/ephemeris_models.dart';

class CelestialDialView extends StatelessWidget {
  final CelestialPosition sunPosition;
  final CelestialPosition moonPosition;
  final List<TrajectoryPointData> sunTrajectory;
  final List<TrajectoryPointData> moonTrajectory;
  final bool showSun;
  final bool showMoon;

  const CelestialDialView({
    super.key,
    required this.sunPosition,
    required this.moonPosition,
    required this.sunTrajectory,
    required this.moonTrajectory,
    this.showSun = true,
    this.showMoon = true,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            "Overhead 360° Celestial Compass Dial",
            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            "Center = Zenith (90° overhead) • Rim = Horizon (0°)",
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: 300,
            height: 300,
            child: CustomPaint(
              painter: DialPainter(
                sunPos: sunPosition,
                moonPos: moonPosition,
                sunTraj: sunTrajectory,
                moonTraj: moonTrajectory,
                showSun: showSun,
                showMoon: showMoon,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildLegend(const Color(0xFFFFB703), "Sun Arc", showSun),
              const SizedBox(width: 18),
              _buildLegend(const Color(0xFF38BDF8), "Moon Arc", showMoon),
              const SizedBox(width: 18),
              _buildLegend(const Color(0xFFF43F5E), "North (0°)", true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegend(Color color, String label, bool active) {
    return Opacity(
      opacity: active ? 1.0 : 0.35,
      child: Row(
        children: [
          Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ],
      ),
    );
  }
}

class DialPainter extends CustomPainter {
  final CelestialPosition sunPos;
  final CelestialPosition moonPos;
  final List<TrajectoryPointData> sunTraj;
  final List<TrajectoryPointData> moonTraj;
  final bool showSun;
  final bool showMoon;

  DialPainter({
    required this.sunPos,
    required this.moonPos,
    required this.sunTraj,
    required this.moonTraj,
    this.showSun = true,
    this.showMoon = true,
  });

  Offset _toDial(double az, double alt, Offset center, double radius) {
    final rNorm = math.max(0.0, (90.0 - alt) / 90.0) * radius;
    final rad = (az - 90.0) * math.pi / 180.0;
    return Offset(center.dx + math.cos(rad) * rNorm, center.dy + math.sin(rad) * rNorm);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.42;

    // Background circle
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF060913));
    canvas.drawCircle(center, radius, Paint()..color = Colors.white24..style = PaintingStyle.stroke..strokeWidth = 2);

    // Altitude rings
    for (final f in [0.33, 0.66]) {
      canvas.drawCircle(center, radius * f, Paint()..color = Colors.white12..style = PaintingStyle.stroke..strokeWidth = 1);
    }

    // Cardinal points
    final cardinals = [
      {'l': 'N', 'a': 0.0, 'c': const Color(0xFFF43F5E)},
      {'l': 'E', 'a': 90.0, 'c': const Color(0xFF38BDF8)},
      {'l': 'S', 'a': 180.0, 'c': const Color(0xFFFFB703)},
      {'l': 'W', 'a': 270.0, 'c': const Color(0xFF38BDF8)},
    ];

    for (final cd in cardinals) {
      final rad = ((cd['a'] as double) - 90.0) * math.pi / 180.0;
      final p = Offset(center.dx + math.cos(rad) * (radius + 14), center.dy + math.sin(rad) * (radius + 14));
      final tp = TextPainter(
        text: TextSpan(
          text: cd['l'] as String,
          style: TextStyle(color: cd['c'] as Color, fontWeight: FontWeight.bold, fontSize: 13),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(p.dx - tp.width / 2, p.dy - tp.height / 2));
    }

    // Sun Path
    if (showSun && sunTraj.isNotEmpty) {
      final path = Path();
      bool started = false;
      for (final pt in sunTraj) {
        if (pt.isAboveHorizon) {
          final p = _toDial(pt.azimuth, pt.altitude, center, radius);
          if (!started) {
            path.moveTo(p.dx, p.dy);
            started = true;
          } else {
            path.lineTo(p.dx, p.dy);
          }
        } else {
          started = false;
        }
      }
      canvas.drawPath(path, Paint()..color = const Color(0xFFFFB703)..strokeWidth = 3..style = PaintingStyle.stroke);
    }

    // Moon Path
    if (showMoon && moonTraj.isNotEmpty) {
      final path = Path();
      bool started = false;
      for (final pt in moonTraj) {
        if (pt.isAboveHorizon) {
          final p = _toDial(pt.azimuth, pt.altitude, center, radius);
          if (!started) {
            path.moveTo(p.dx, p.dy);
            started = true;
          } else {
            path.lineTo(p.dx, p.dy);
          }
        } else {
          // Reset started when moon dips below horizon so setting arc and rising arc
          // are not connected by an erroneous straight chord across the dial.
          started = false;
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF38BDF8)
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke,
      );
    }

    // Current Sun
    if (showSun) {
      if (sunPos.isAboveHorizon) {
        final p = _toDial(sunPos.azimuth, sunPos.altitude, center, radius);
        canvas.drawCircle(p, 7, Paint()..color = const Color(0xFFFFB703));
        canvas.drawCircle(p, 7, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 1.5);
      } else {
        final p = _toDial(sunPos.azimuth, 0.0, center, radius);
        canvas.drawCircle(p, 4, Paint()..color = const Color(0xFFFFB703).withValues(alpha: 0.4)..style = PaintingStyle.stroke..strokeWidth = 1.5);
      }
    }

    // Current Moon
    if (showMoon) {
      if (moonPos.isAboveHorizon) {
        final p = _toDial(moonPos.azimuth, moonPos.altitude, center, radius);
        canvas.drawCircle(p, 6, Paint()..color = const Color(0xFF38BDF8));
        canvas.drawCircle(p, 6, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 1.5);
      } else {
        final p = _toDial(moonPos.azimuth, 0.0, center, radius);
        canvas.drawCircle(p, 4, Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.4)..style = PaintingStyle.stroke..strokeWidth = 1.5);
      }
    }
  }

  @override
  bool shouldRepaint(covariant DialPainter oldDelegate) => true;
}
