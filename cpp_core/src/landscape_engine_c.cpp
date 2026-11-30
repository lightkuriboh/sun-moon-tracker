#include "../include/landscape_engine_c.h"
#include "../include/landscape_engine.hpp"
#include <algorithm>

using namespace landscape;

static CTimePoint convert_timepoint(const TimePoint& tp) {
    CTimePoint ctp;
    ctp.hour = tp.hour;
    ctp.minute = tp.minute;
    ctp.second = tp.second;
    ctp.timestamp_utc = tp.timestamp_utc;
    ctp.valid = tp.valid ? 1 : 0;
    return ctp;
}

CCelestialPosition landscape_calculate_sun_position(
    int year, int month, int day,
    int hour, int minute, double second,
    double utc_offset,
    double latitude, double longitude
) {
    DateTime dt{year, month, day, hour, minute, second, utc_offset};
    Coordinates loc{latitude, longitude, 0.0};
    double jd = LandscapeEngine::calculate_julian_date(dt);
    CelestialPosition pos = LandscapeEngine::calculate_sun_position(jd, loc);

    CCelestialPosition res;
    res.azimuth = pos.azimuth;
    res.altitude = pos.altitude;
    res.distance = pos.distance;
    res.is_above_horizon = pos.is_above_horizon ? 1 : 0;
    return res;
}

CCelestialPosition landscape_calculate_moon_position(
    int year, int month, int day,
    int hour, int minute, double second,
    double utc_offset,
    double latitude, double longitude
) {
    DateTime dt{year, month, day, hour, minute, second, utc_offset};
    Coordinates loc{latitude, longitude, 0.0};
    double jd = LandscapeEngine::calculate_julian_date(dt);
    CelestialPosition pos = LandscapeEngine::calculate_moon_position(jd, loc);

    CCelestialPosition res;
    res.azimuth = pos.azimuth;
    res.altitude = pos.altitude;
    res.distance = pos.distance;
    res.is_above_horizon = pos.is_above_horizon ? 1 : 0;
    return res;
}

CSolarTimes landscape_calculate_solar_times(
    int year, int month, int day,
    double utc_offset,
    double latitude, double longitude
) {
    Coordinates loc{latitude, longitude, 0.0};
    SolarTimes st = LandscapeEngine::calculate_solar_times(year, month, day, utc_offset, loc);

    CSolarTimes cst;
    cst.astronomical_dawn = convert_timepoint(st.astronomical_dawn);
    cst.nautical_dawn = convert_timepoint(st.nautical_dawn);
    cst.civil_dawn = convert_timepoint(st.civil_dawn);
    cst.sunrise = convert_timepoint(st.sunrise);
    cst.golden_hour_morning_start = convert_timepoint(st.golden_hour_morning_start);
    cst.golden_hour_morning_end = convert_timepoint(st.golden_hour_morning_end);
    cst.solar_noon = convert_timepoint(st.solar_noon);
    cst.solar_noon_altitude = st.solar_noon_altitude;
    cst.golden_hour_evening_start = convert_timepoint(st.golden_hour_evening_start);
    cst.sunset = convert_timepoint(st.sunset);
    cst.golden_hour_evening_end = convert_timepoint(st.golden_hour_evening_end);
    cst.blue_hour_evening_start = convert_timepoint(st.blue_hour_evening_start);
    cst.blue_hour_evening_end = convert_timepoint(st.blue_hour_evening_end);
    cst.civil_dusk = convert_timepoint(st.civil_dusk);
    cst.nautical_dusk = convert_timepoint(st.nautical_dusk);
    cst.astronomical_dusk = convert_timepoint(st.astronomical_dusk);
    cst.day_length_hours = st.day_length_hours;
    return cst;
}

CLunarTimes landscape_calculate_lunar_times(
    int year, int month, int day,
    double utc_offset,
    double latitude, double longitude
) {
    Coordinates loc{latitude, longitude, 0.0};
    LunarTimes lt = LandscapeEngine::calculate_lunar_times(year, month, day, utc_offset, loc);

    CLunarTimes clt;
    clt.moonrise = convert_timepoint(lt.moonrise);
    clt.moonset = convert_timepoint(lt.moonset);
    clt.transit = convert_timepoint(lt.transit);
    clt.transit_altitude = lt.transit_altitude;
    clt.always_up = lt.always_up ? 1 : 0;
    clt.always_down = lt.always_down ? 1 : 0;
    return clt;
}

CMoonPhase landscape_calculate_moon_phase(
    int year, int month, int day,
    int hour, int minute, double second,
    double utc_offset
) {
    DateTime dt{year, month, day, hour, minute, second, utc_offset};
    double jd = LandscapeEngine::calculate_julian_date(dt);
    MoonPhase mp = LandscapeEngine::calculate_moon_phase(jd);

    CMoonPhase cmp;
    cmp.phase_type = static_cast<int>(mp.type);
    cmp.illumination_fraction = mp.illumination_fraction;
    cmp.age_days = mp.age_days;
    cmp.days_to_full_moon = mp.days_to_full_moon;
    cmp.days_to_new_moon = mp.days_to_new_moon;
    return cmp;
}

int landscape_calculate_sun_trajectory(
    int year, int month, int day,
    double utc_offset,
    double latitude, double longitude,
    int step_minutes,
    CTrajectoryPoint* out_points,
    int max_points
) {
    if (!out_points || max_points <= 0) return 0;
    Coordinates loc{latitude, longitude, 0.0};
    auto pts = LandscapeEngine::calculate_sun_trajectory(year, month, day, utc_offset, loc, step_minutes);
    int count = std::min(static_cast<int>(pts.size()), max_points);
    for (int i = 0; i < count; ++i) {
        out_points[i].hour = pts[i].hour;
        out_points[i].minute = pts[i].minute;
        out_points[i].azimuth = pts[i].azimuth;
        out_points[i].altitude = pts[i].altitude;
        out_points[i].is_above_horizon = pts[i].is_above_horizon ? 1 : 0;
    }
    return count;
}

int landscape_calculate_moon_trajectory(
    int year, int month, int day,
    double utc_offset,
    double latitude, double longitude,
    int step_minutes,
    CTrajectoryPoint* out_points,
    int max_points
) {
    if (!out_points || max_points <= 0) return 0;
    Coordinates loc{latitude, longitude, 0.0};
    auto pts = LandscapeEngine::calculate_moon_trajectory(year, month, day, utc_offset, loc, step_minutes);
    int count = std::min(static_cast<int>(pts.size()), max_points);
    for (int i = 0; i < count; ++i) {
        out_points[i].hour = pts[i].hour;
        out_points[i].minute = pts[i].minute;
        out_points[i].azimuth = pts[i].azimuth;
        out_points[i].altitude = pts[i].altitude;
        out_points[i].is_above_horizon = pts[i].is_above_horizon ? 1 : 0;
    }
    return count;
}

double landscape_calculate_magnetic_declination(
    double latitude,
    double longitude,
    double decimal_year,
    double altitude_km
) {
    return LandscapeEngine::calculate_magnetic_declination(
        latitude, longitude, decimal_year, altitude_km
    );
}
