#ifndef LANDSCAPE_ENGINE_HPP
#define LANDSCAPE_ENGINE_HPP

#include <string>
#include <vector>
#include <cmath>

namespace landscape {

struct DateTime {
    int year;
    int month;   // 1 - 12
    int day;     // 1 - 31
    int hour;    // 0 - 23
    int minute;  // 0 - 59
    double second; // 0.0 - 59.999
    double utc_offset_hours; // e.g. +7.0, -5.0, 0.0
};

struct Coordinates {
    double latitude;  // degrees (-90 to +90)
    double longitude; // degrees (-180 to +180, East positive)
    double elevation_m = 0.0; // meters above sea level
};

struct CelestialPosition {
    double azimuth;   // degrees from North (0° = N, 90° = E, 180° = S, 270° = W)
    double altitude;  // degrees above horizon (-90° to +90°)
    double distance;  // AU for sun, km for moon
    double right_ascension; // degrees
    double declination;     // degrees
    bool is_above_horizon;
};

struct TimePoint {
    int hour;
    int minute;
    int second;
    double timestamp_utc; // unix timestamp in seconds
    std::string formatted_time; // HH:MM
    bool valid; // false if event does not occur (e.g. polar day/night)
};

struct SolarTimes {
    TimePoint astronomical_dawn; // sun at -18°
    TimePoint nautical_dawn;     // sun at -12°
    TimePoint civil_dawn;        // sun at -6°
    TimePoint sunrise;           // sun at -0.833°
    TimePoint golden_hour_morning_start; // sun at -4°
    TimePoint golden_hour_morning_end;   // sun at +6°
    TimePoint solar_noon;        // solar transit (peak altitude)
    double solar_noon_altitude;  // degrees
    TimePoint golden_hour_evening_start; // sun at +6°
    TimePoint sunset;            // sun at -0.833°
    TimePoint golden_hour_evening_end;   // sun at -4°
    TimePoint blue_hour_evening_start;   // sun at -4°
    TimePoint blue_hour_evening_end;     // sun at -6°
    TimePoint civil_dusk;        // sun at -6°
    TimePoint nautical_dusk;     // sun at -12°
    TimePoint astronomical_dusk; // sun at -18°
    double day_length_hours;
};

enum class MoonPhaseType {
    NewMoon = 0,
    WaxingCrescent = 1,
    FirstQuarter = 2,
    WaxingGibbous = 3,
    FullMoon = 4,
    WaningGibbous = 5,
    ThirdQuarter = 6,
    WaningCrescent = 7
};

struct MoonPhase {
    MoonPhaseType type;
    std::string name;
    double illumination_fraction; // 0.0 to 1.0 (e.g. 0.98 for 98%)
    double age_days;              // 0 to ~29.53 days
    double angle_rad;             // phase angle
    double days_to_full_moon;
    double days_to_new_moon;
};

struct LunarTimes {
    TimePoint moonrise;
    TimePoint moonset;
    TimePoint transit; // peak altitude
    double transit_altitude;
    bool always_up;
    bool always_down;
};

struct TrajectoryPoint {
    int hour;
    int minute;
    double azimuth;
    double altitude;
    bool is_above_horizon;
};

struct EphemerisResult {
    DateTime local_time;
    Coordinates location;
    
    // Sun
    CelestialPosition sun_position;
    SolarTimes solar_times;
    std::vector<TrajectoryPoint> sun_trajectory; // 24-hour arc (e.g. every 15 or 30 mins)

    // Moon
    CelestialPosition moon_position;
    MoonPhase moon_phase;
    LunarTimes lunar_times;
    std::vector<TrajectoryPoint> moon_trajectory; // 24-hour arc

    // Photographic analysis
    std::string photography_tip;
};

class LandscapeEngine {
public:
    LandscapeEngine() = default;

    // Core calculations
    static double calculate_julian_date(const DateTime& dt);
    static double calculate_julian_date_utc(int year, int month, int day, int hour, int minute, double second);
    static double unix_timestamp_to_jd(double timestamp_utc);
    static double jd_to_unix_timestamp(double jd);

    static CelestialPosition calculate_sun_position(double jd, const Coordinates& loc);
    static CelestialPosition calculate_moon_position(double jd, const Coordinates& loc);
    
    static MoonPhase calculate_moon_phase(double jd);
    static SolarTimes calculate_solar_times(int year, int month, int day, double utc_offset, const Coordinates& loc);
    static LunarTimes calculate_lunar_times(int year, int month, int day, double utc_offset, const Coordinates& loc);

    // Trajectories for 24-hour AR rendering (step_minutes usually 15 or 30)
    static std::vector<TrajectoryPoint> calculate_sun_trajectory(int year, int month, int day, double utc_offset, const Coordinates& loc, int step_minutes = 15);
    static std::vector<TrajectoryPoint> calculate_moon_trajectory(int year, int month, int day, double utc_offset, const Coordinates& loc, int step_minutes = 15);

    // Complete comprehensive ephemeris evaluation
    static EphemerisResult calculate_ephemeris(const DateTime& dt, const Coordinates& loc);

    // Earth Magnetic Declination (degrees, East positive, West negative)
    // Full degree-12 NOAA/BGS World Magnetic Model (WMM-2025, epoch 2025.0-2030.0)
    // on the WGS-84 ellipsoid with secular variation.
    static double calculate_magnetic_declination(
        double latitude_deg,
        double longitude_deg,
        double decimal_year = 2026.0,
        double altitude_km = 0.0
    );

private:
    static double normalize_degrees(double deg);
    static double normalize_radians(double rad);
    static double deg_to_rad(double deg);
    static double rad_to_deg(double rad);
    static double atmospheric_refraction(double altitude_deg);
    static TimePoint make_timepoint(int year, int month, int day, double hours_local, double utc_offset);
};

} // namespace landscape

#endif // LANDSCAPE_ENGINE_HPP
