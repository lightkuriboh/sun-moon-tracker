#ifndef LANDSCAPE_ENGINE_C_H
#define LANDSCAPE_ENGINE_C_H

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32)
  #define LANDSCAPE_EXPORT __declspec(dllexport)
#else
  #define LANDSCAPE_EXPORT __attribute__((visibility("default")))
#endif

typedef struct {
    double azimuth;   // 0° = N, 90° = E, 180° = S, 270° = W
    double altitude;  // -90° to +90°
    double distance;
    int is_above_horizon;
} CCelestialPosition;

typedef struct {
    int hour;
    int minute;
    int second;
    double timestamp_utc;
    int valid;
} CTimePoint;

typedef struct {
    CTimePoint astronomical_dawn;
    CTimePoint nautical_dawn;
    CTimePoint civil_dawn;
    CTimePoint sunrise;
    CTimePoint golden_hour_morning_start;
    CTimePoint golden_hour_morning_end;
    CTimePoint solar_noon;
    double solar_noon_altitude;
    CTimePoint golden_hour_evening_start;
    CTimePoint sunset;
    CTimePoint golden_hour_evening_end;
    CTimePoint blue_hour_evening_start;
    CTimePoint blue_hour_evening_end;
    CTimePoint civil_dusk;
    CTimePoint nautical_dusk;
    CTimePoint astronomical_dusk;
    double day_length_hours;
} CSolarTimes;

typedef struct {
    int phase_type; // 0=New, 1=WaxingCrescent, ..., 4=Full, ..., 7=WaningCrescent
    double illumination_fraction; // 0.0 - 1.0
    double age_days;
    double days_to_full_moon;
    double days_to_new_moon;
} CMoonPhase;

typedef struct {
    CTimePoint moonrise;
    CTimePoint moonset;
    CTimePoint transit;
    double transit_altitude;
    int always_up;
    int always_down;
} CLunarTimes;

typedef struct {
    int hour;
    int minute;
    double azimuth;
    double altitude;
    int is_above_horizon;
} CTrajectoryPoint;

LANDSCAPE_EXPORT CCelestialPosition landscape_calculate_sun_position(
    int year, int month, int day,
    int hour, int minute, double second,
    double utc_offset,
    double latitude, double longitude
);

LANDSCAPE_EXPORT CCelestialPosition landscape_calculate_moon_position(
    int year, int month, int day,
    int hour, int minute, double second,
    double utc_offset,
    double latitude, double longitude
);

LANDSCAPE_EXPORT CSolarTimes landscape_calculate_solar_times(
    int year, int month, int day,
    double utc_offset,
    double latitude, double longitude
);

LANDSCAPE_EXPORT CLunarTimes landscape_calculate_lunar_times(
    int year, int month, int day,
    double utc_offset,
    double latitude, double longitude
);

LANDSCAPE_EXPORT CMoonPhase landscape_calculate_moon_phase(
    int year, int month, int day,
    int hour, int minute, double second,
    double utc_offset
);

LANDSCAPE_EXPORT int landscape_calculate_sun_trajectory(
    int year, int month, int day,
    double utc_offset,
    double latitude, double longitude,
    int step_minutes,
    CTrajectoryPoint* out_points,
    int max_points
);

LANDSCAPE_EXPORT int landscape_calculate_moon_trajectory(
    int year, int month, int day,
    double utc_offset,
    double latitude, double longitude,
    int step_minutes,
    CTrajectoryPoint* out_points,
    int max_points
);

LANDSCAPE_EXPORT double landscape_calculate_magnetic_declination(
    double latitude,
    double longitude,
    double decimal_year,
    double altitude_km
);

#ifdef __cplusplus
}
#endif

#endif // LANDSCAPE_ENGINE_C_H
