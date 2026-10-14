import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/ephemeris_models.dart';
import '../l10n/app_localizations.dart';

import '../models/meteor_shower.dart';
import '../models/comets_catalog.dart';

class EphemerisCardsView extends StatelessWidget {
  final SolarTimesData solarTimes;
  final LunarTimesData lunarTimes;
  final MoonPhaseData moonPhase;
  final List<MeteorShowerPosition>? meteorShowers;
  final List<CometPosition>? comets;
  final List<ConstellationData>? constellations;
  final CelestialPosition? currentSunPos;
  final CelestialPosition? currentMoonPos;

  const EphemerisCardsView({
    super.key,
    required this.solarTimes,
    required this.lunarTimes,
    required this.moonPhase,
    this.meteorShowers,
    this.comets,
    this.constellations,
    this.currentSunPos,
    this.currentMoonPos,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildCard(
          title: "☀️ Solar Times & Trajectory",
          titleColor: const Color(0xFFFFB703),
          subtitle: "Jean Meeus / NOAA",
          children: [
            _buildMetricRow([
              _buildMetric(l10n?.sunrise ?? "Sunrise (-0.833°)", solarTimes.sunrise),
              _buildMetric(l10n?.sunset ?? "Sunset (-0.833°)", solarTimes.sunset),
            ]),
            const SizedBox(height: 12),
            _buildMetricRow([
              _buildMetric(l10n?.solarNoon ?? "Solar Noon", "${solarTimes.solarNoon} (Alt ${solarTimes.solarNoonAltitude}°)"),
              _buildMetric(l10n?.dayLength ?? "Day Length", "${solarTimes.dayLengthHours} hrs"),
            ]),
          ],
        ),
        const SizedBox(height: 16),
        _buildCard(
          title: "✨ Golden & Blue Hours",
          titleColor: const Color(0xFFF59E0B),
          subtitle: "Prime Photographic Light",
          children: [
            _buildMetricRow([
              _buildMetric(l10n?.goldenHourMorning ?? "Morning Golden Hour", solarTimes.goldenHourMorning),
              _buildMetric(l10n?.goldenHourEvening ?? "Evening Golden Hour", solarTimes.goldenHourEvening),
            ]),
            const SizedBox(height: 12),
            _buildMetricRow([
              _buildMetric(l10n?.blueHourMorning ?? "Morning Blue Hour", solarTimes.blueHourMorning),
              _buildMetric(l10n?.blueHourEvening ?? "Evening Blue Hour", solarTimes.blueHourEvening),
            ]),
          ],
        ),
        const SizedBox(height: 16),
        _buildCard(
          title: "🌙 Moon Ephemeris & Phase",
          titleColor: const Color(0xFF38BDF8),
          subtitle: "Synodic Cycle",
          children: [
            Row(
              children: [
                SizedBox(
                  width: 90,
                  height: 90,
                  child: CustomPaint(
                    painter: MoonPhasePainter(
                      illumination: moonPhase.illuminationFraction,
                      isWaxing: moonPhase.phaseType <= 4,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        moonPhase.name,
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "${moonPhase.illuminationPercent}% Illuminated",
                        style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "${l10n?.moonAge ?? 'Age'}: ${moonPhase.ageDays} days",
                        style: const TextStyle(color: Colors.white60, fontSize: 11),
                      ),
                      Text(
                        "Next Full Moon: in ${moonPhase.daysToFullMoon} days",
                        style: const TextStyle(color: Colors.white60, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(color: Colors.white12, height: 24),
            _buildMetricRow([
              _buildMetric(l10n?.moonrise ?? "Moonrise", lunarTimes.moonrise),
              _buildMetric(l10n?.moonset ?? "Moonset", lunarTimes.moonset),
            ]),
            const SizedBox(height: 12),
            _buildMetric(l10n?.moonTransit ?? "Moon Transit", "${lunarTimes.transit} (Alt ${lunarTimes.transitAltitude}°)"),
          ],
        ),
        const SizedBox(height: 16),
        _buildCard(
          title: "🌌 Astronomical Twilights",
          titleColor: const Color(0xFF818CF8),
          subtitle: "Dark Sky Transitions",
          children: [
            _buildMetricRow([
              _buildMetric(l10n != null ? "${l10n.civilDawn} / ${l10n.civilDusk}" : "Civil (-6°)", "${solarTimes.civilDawn} / ${solarTimes.civilDusk}"),
              _buildMetric(l10n != null ? "${l10n.nauticalDawn} / ${l10n.nauticalDusk}" : "Nautical (-12°)", "${solarTimes.nauticalDawn} / ${solarTimes.nauticalDusk}"),
            ]),
            const SizedBox(height: 12),
            _buildMetric(l10n != null ? "${l10n.astronomicalDawn} / ${l10n.astronomicalDusk}" : "Astronomical (-18°)", "${solarTimes.astroDawn} / ${solarTimes.astroDusk}"),
          ],
        ),
        const SizedBox(height: 16),
        // 5. Active Meteor Showers Radar
        _buildMeteorShowersCard(l10n),
        const SizedBox(height: 16),
        // 6. Observable & Periodic Comets
        _buildCometsCard(l10n),
        const SizedBox(height: 16),
        // 7. Bright Stars & Constellations Ephemeris
        _buildStellarsCard(l10n),
      ],
    );
  }

  Widget _buildMeteorShowersCard(AppLocalizations? l10n) {
    final showers = meteorShowers ?? MeteorShowerPosition.calculateAll(
      date: DateTime.now(),
      hour: 22,
      minute: 0,
      utcOffset: 7.0,
      latitude: 21.0285,
      longitude: 105.8542,
      moonIlluminationFraction: moonPhase.illuminationFraction,
    );

    return _buildCard(
      title: l10n?.meteorRadarTitle ?? "☄️ Annual Meteor Showers Status",
      titleColor: const Color(0xFF38BDF8),
      subtitle: l10n?.meteorRadarSubtitle ?? "IMO Meteor Radar",
      children: [
        ...showers.take(5).map((s) {
          final isPeak = s.isPeakToday;
          final isActive = s.isCurrentlyActive;
          final isAbove = s.isRadiantAboveHorizon;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isPeak
                  ? const Color(0x33F59E0B)
                  : (isActive ? const Color(0x2238BDF8) : const Color(0x11FFFFFF)),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isPeak
                    ? const Color(0x88F59E0B)
                    : (isActive ? const Color(0x5538BDF8) : Colors.white10),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.info.name,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isPeak ? const Color(0xFFF59E0B) : (isActive ? const Color(0x4438BDF8) : Colors.white12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isPeak
                            ? (l10n?.peakTonight ?? "🔥 PEAK TONIGHT")
                            : (isActive ? (l10n?.active ?? "✨ ACTIVE") : (l10n?.inactive ?? "Inactive")),
                        style: TextStyle(
                          color: isPeak ? Colors.black : (isActive ? const Color(0xFF38BDF8) : Colors.white54),
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Peak: ${s.info.peakMonth}/${s.info.peakDay} • ${l10n?.peakZhr ?? 'Peak ZHR'}: ${s.info.peakZhr}/hr",
                      style: const TextStyle(color: Colors.white60, fontSize: 11),
                    ),
                    Text(
                      isAbove
                          ? (l10n?.aboveHorizon ?? "Above Horizon")
                          : (l10n?.belowHorizon ?? "Below Horizon"),
                      style: TextStyle(color: isAbove ? Colors.greenAccent : Colors.white38, fontSize: 10, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  "${l10n?.radiant ?? 'Radiant'}: Az ${s.radiantAzimuth.toStringAsFixed(0)}° Alt ${s.radiantAltitude.toStringAsFixed(0)}°",
                  style: const TextStyle(color: Colors.white38, fontSize: 11, fontFamily: 'monospace'),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildCometsCard(AppLocalizations? l10n) {
    final cometList = comets ?? CometPosition.calculateAll(
      date: DateTime.now(),
      hour: 22,
      minute: 0,
      utcOffset: 7.0,
      latitude: 21.0285,
      longitude: 105.8542,
    );

    return _buildCard(
      title: l10n?.cometsTitle ?? "💫 Observable & Periodic Comets",
      titleColor: const Color(0xFFFFB703),
      subtitle: l10n?.cometsSubtitle ?? "Ephemeris, Perihelion & Magnitude",
      children: [
        ...cometList.map((c) {
          final isAbove = c.isAboveHorizon;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isAbove ? const Color(0x22FFB703) : const Color(0x11FFFFFF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: isAbove ? const Color(0x66FFB703) : Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        c.info.name,
                        style: const TextStyle(color: Color(0xFFFFB703), fontWeight: FontWeight.bold, fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0x33FFB703),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        "Mag ${c.info.peakMagnitude}",
                        style: const TextStyle(color: Color(0xFFFFB703), fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "${c.info.type} • ${c.info.constellation}",
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                    Text(
                      isAbove
                          ? (l10n?.aboveHorizon ?? "Above Horizon")
                          : (l10n?.belowHorizon ?? "Below Horizon"),
                      style: TextStyle(color: isAbove ? Colors.greenAccent : Colors.white38, fontSize: 10, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  "Az ${c.azimuth.toStringAsFixed(0)}° Alt ${c.altitude.toStringAsFixed(0)}° • ${c.info.observabilityWindow}",
                  style: const TextStyle(color: Colors.white38, fontSize: 11, fontFamily: 'monospace'),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildStellarsCard(AppLocalizations? l10n) {
    final constList = constellations ?? [];
    return _buildCard(
      title: l10n?.stellarsTitle ?? "✨ Bright Stars & Constellations",
      titleColor: const Color(0xFF38BDF8),
      subtitle: l10n?.stellarsSubtitle ?? "Photographic & Navigational Asterisms",
      children: [
        if (constList.isEmpty)
          const Text("Select constellations in AR Sky View to track live asterisms.", style: TextStyle(color: Colors.white54, fontSize: 12))
        else
          ...constList.take(6).map((c) {
            final isAbove = c.isAnyStarAboveHorizon;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isAbove ? const Color(0x2238BDF8) : const Color(0x11FFFFFF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: isAbove ? const Color(0x5538BDF8) : Colors.white10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "${c.name} (${c.englishName})",
                        style: const TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      Text(
                        isAbove
                            ? (l10n?.aboveHorizon ?? "Above Horizon")
                            : (l10n?.belowHorizon ?? "Below Horizon"),
                        style: TextStyle(color: isAbove ? Colors.greenAccent : Colors.white38, fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Center: Az ${c.centerAzimuth.toStringAsFixed(0)}° Alt ${c.centerAltitude.toStringAsFixed(0)}° • ${c.stars.length} stars",
                    style: const TextStyle(color: Colors.white70, fontSize: 11, fontFamily: 'monospace'),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    c.description,
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildCard({
    required String title,
    required Color titleColor,
    required String subtitle,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xDD0F172A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(color: titleColor, fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                subtitle,
                style: const TextStyle(color: Colors.white38, fontSize: 10),
              ),
            ],
          ),
          const Divider(color: Colors.white10, height: 20),
          ...children,
        ],
      ),
    );
  }

  Widget _buildMetricRow(List<Widget> children) {
    return Row(
      children: children.map((w) => Expanded(child: w)).toList(),
    );
  }

  Widget _buildMetric(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}

class MoonPhasePainter extends CustomPainter {
  final double illumination;
  final bool isWaxing;

  MoonPhasePainter({required this.illumination, required this.isWaxing});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width * 0.45;

    // Dark base circle
    canvas.drawCircle(Offset(cx, cy), r, Paint()..color = const Color(0xFF1E293B));

    // Illuminated portion
    final path = Path();
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r)));

    final illumPaint = Paint()..color = const Color(0xFFF1F5F9);
    final w = r * (2 * illumination - 1);

    if (isWaxing) {
      path.addArc(Rect.fromCircle(center: Offset(cx, cy), radius: r), -math.pi / 2, math.pi);
      path.addOval(Rect.fromCenter(center: Offset(cx, cy), width: w.abs() * 2, height: r * 2));
    } else {
      path.addArc(Rect.fromCircle(center: Offset(cx, cy), radius: r), math.pi / 2, math.pi);
      path.addOval(Rect.fromCenter(center: Offset(cx, cy), width: w.abs() * 2, height: r * 2));
    }

    canvas.drawPath(path, illumPaint);
    canvas.restore();

    // Outer rim stroke
    canvas.drawCircle(Offset(cx, cy), r, Paint()..color = Colors.white24..style = PaintingStyle.stroke..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(covariant MoonPhasePainter oldDelegate) {
    return oldDelegate.illumination != illumination || oldDelegate.isWaxing != isWaxing;
  }
}
