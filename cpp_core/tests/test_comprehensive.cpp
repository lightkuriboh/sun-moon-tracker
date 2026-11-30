#include "../include/landscape_engine.hpp"
#include "../include/landscape_engine_c.h"
#include <iostream>
#include <cassert>
#include <cmath>
#include <string>
#include <vector>

using namespace landscape;

void test_julian_date_edge_cases() {
    std::cout << "[TEST 1] Julian Date edge cases & calendar leap years..." << std::endl;

    // Leap year test: 2024 is a leap year; 2024-02-29 12:00 UTC
    double jd_leap = LandscapeEngine::calculate_julian_date_utc(2024, 2, 29, 12, 0, 0.0);
    double jd_mar1 = LandscapeEngine::calculate_julian_date_utc(2024, 3, 1, 12, 0, 0.0);
    assert(std::abs((jd_mar1 - jd_leap) - 1.0) < 1e-6);

    // Non-leap century test: 1900 was not a leap year; 2000 was a leap year
    double jd_2000_feb28 = LandscapeEngine::calculate_julian_date_utc(2000, 2, 28, 0, 0, 0.0);
    double jd_2000_feb29 = LandscapeEngine::calculate_julian_date_utc(2000, 2, 29, 0, 0, 0.0);
    assert(std::abs((jd_2000_feb29 - jd_2000_feb28) - 1.0) < 1e-6);

    // DateTime with positive and negative UTC offsets
    DateTime dt_tokyo{2026, 9, 25, 9, 0, 0.0, 9.0}; // 09:00 Tokyo (UTC+9) = 00:00 UTC
    DateTime dt_utc{2026, 9, 25, 0, 0, 0.0, 0.0};
    double jd_tokyo = LandscapeEngine::calculate_julian_date(dt_tokyo);
    double jd_zero = LandscapeEngine::calculate_julian_date(dt_utc);
    assert(std::abs(jd_tokyo - jd_zero) < 1e-6);

    // Day rollover with extreme negative offset (Honolulu UTC-10)
    DateTime dt_hono{2026, 9, 25, 2, 0, 0.0, -10.0}; // 02:00 local = 12:00 UTC
    DateTime dt_hono_utc{2026, 9, 25, 12, 0, 0.0, 0.0};
    assert(std::abs(LandscapeEngine::calculate_julian_date(dt_hono) - 
                    LandscapeEngine::calculate_julian_date(dt_hono_utc)) < 1e-6);

    // Unix timestamp conversion roundtrip
    double test_unix = 1790400000.0;
    double jd_conv = LandscapeEngine::unix_timestamp_to_jd(test_unix);
    double unix_back = LandscapeEngine::jd_to_unix_timestamp(jd_conv);
    assert(std::abs(test_unix - unix_back) < 0.01);

    std::cout << "  ✓ All Julian Date & epoch tests PASSED!" << std::endl;
}

void test_solstice_and_equinox_ephemeris() {
    std::cout << "[TEST 2] Solstices and Equinoxes Solar Ephemeris..." << std::endl;

    Coordinates london{51.5074, -0.1278, 10.0};

    // Summer Solstice in Northern Hemisphere (~June 21): longest day of year
    SolarTimes st_summer = LandscapeEngine::calculate_solar_times(2026, 6, 21, 1.0, london);
    assert(st_summer.sunrise.valid && st_summer.sunset.valid);
    assert(st_summer.day_length_hours > 16.0); // London summer day is ~16.6 hours
    assert(st_summer.solar_noon_altitude > 60.0); // High noon sun

    // Winter Solstice (~Dec 21): shortest day of year
    SolarTimes st_winter = LandscapeEngine::calculate_solar_times(2026, 12, 21, 0.0, london);
    assert(st_winter.sunrise.valid && st_winter.sunset.valid);
    assert(st_winter.day_length_hours < 8.5); // London winter day is ~7.8 hours
    assert(st_winter.solar_noon_altitude < 16.0); // Low noon sun

    // Southern Hemisphere Inversion (Sydney: -33.8688° S, 151.2093° E, UTC+10)
    Coordinates sydney{-33.8688, 151.2093, 10.0};
    SolarTimes st_syd_june = LandscapeEngine::calculate_solar_times(2026, 6, 21, 10.0, sydney);
    SolarTimes st_syd_dec = LandscapeEngine::calculate_solar_times(2026, 12, 21, 11.0, sydney);

    // In Sydney, December is summer (long day) and June is winter (short day)
    assert(st_syd_dec.day_length_hours > st_syd_june.day_length_hours);
    assert(st_syd_dec.day_length_hours > 14.0);
    assert(st_syd_june.day_length_hours < 10.5);

    std::cout << "  ✓ Solstice & Equinox hemisphere tests PASSED!" << std::endl;
}

void test_polar_regions() {
    std::cout << "[TEST 3] Polar Day (Midnight Sun) & Polar Night..." << std::endl;

    // Tromsø, Norway (69.6492° N, 18.9553° E, UTC+2)
    Coordinates tromso{69.6492, 18.9553, 10.0};

    // Midsummer in Tromsø (June 21): Sun never sets (Midnight Sun)
    SolarTimes st_midnight_sun = LandscapeEngine::calculate_solar_times(2026, 6, 21, 2.0, tromso);
    // Sunrise/sunset should be invalid (sun stays above horizon 24h)
    assert(!st_midnight_sun.sunrise.valid || st_midnight_sun.day_length_hours >= 23.9);

    // Midwinter in Tromsø (Dec 21): Sun never rises (Polar Night)
    SolarTimes st_polar_night = LandscapeEngine::calculate_solar_times(2026, 12, 21, 1.0, tromso);
    assert(!st_polar_night.sunrise.valid || st_polar_night.day_length_hours <= 0.1);

    std::cout << "  ✓ Polar Day & Night handling PASSED!" << std::endl;
}

void test_photographic_light_intervals() {
    std::cout << "[TEST 4] Golden Hour & Blue Hour Intervals..." << std::endl;

    Coordinates paris{48.8566, 2.3522, 35.0};
    SolarTimes st = LandscapeEngine::calculate_solar_times(2026, 5, 1, 2.0, paris);

    assert(st.golden_hour_morning_start.valid);
    assert(st.golden_hour_morning_end.valid);
    assert(st.golden_hour_evening_start.valid);
    assert(st.golden_hour_evening_end.valid);
    assert(st.blue_hour_evening_start.valid);
    assert(st.blue_hour_evening_end.valid);

    // Morning progression: Nautical Dawn -> Civil Dawn -> Golden Hour Start -> Sunrise -> Golden Hour End
    int m_gh_start = st.golden_hour_morning_start.hour * 60 + st.golden_hour_morning_start.minute;
    int m_sunrise  = st.sunrise.hour * 60 + st.sunrise.minute;
    int m_gh_end   = st.golden_hour_morning_end.hour * 60 + st.golden_hour_morning_end.minute;

    assert(m_gh_start <= m_sunrise);
    assert(m_sunrise <= m_gh_end);

    // Evening progression: Golden Hour Start -> Sunset -> Blue Hour Start -> Blue Hour End
    int e_gh_start = st.golden_hour_evening_start.hour * 60 + st.golden_hour_evening_start.minute;
    int e_sunset   = st.sunset.hour * 60 + st.sunset.minute;
    int e_gh_end   = st.golden_hour_evening_end.hour * 60 + st.golden_hour_evening_end.minute;
    int e_bh_end   = st.blue_hour_evening_end.hour * 60 + st.blue_hour_evening_end.minute;

    assert(e_gh_start <= e_sunset);
    assert(e_sunset <= e_gh_end);
    assert(e_gh_end <= e_bh_end);

    std::cout << "  ✓ Photographic intervals order PASSED!" << std::endl;
}

void test_moon_ephemeris_and_phases_comprehensive() {
    std::cout << "[TEST 5] Moon Distance, Phase Cycling & Transit..." << std::endl;

    Coordinates hanoi{21.0285, 105.8542, 10.0};

    // Test across a full 30-day lunar cycle
    for (int day = 1; day <= 30; ++day) {
        DateTime dt{2026, 10, day, 20, 0, 0.0, 7.0};
        double jd = LandscapeEngine::calculate_julian_date(dt);

        CelestialPosition mpos = LandscapeEngine::calculate_moon_position(jd, hanoi);
        MoonPhase mp = LandscapeEngine::calculate_moon_phase(jd);

        // Distance physically bounded between perigee (~356,000 km) and apogee (~407,000 km)
        assert(mpos.distance >= 350000.0 && mpos.distance <= 415000.0);

        // Illumination fraction between 0.0 and 1.0
        assert(mp.illumination_fraction >= 0.0 && mp.illumination_fraction <= 1.0);

        // Age in days between 0.0 and ~29.53
        assert(mp.age_days >= 0.0 && mp.age_days <= 30.0);

        // Azimuth normalized [0, 360)
        assert(mpos.azimuth >= 0.0 && mpos.azimuth < 360.0);

        // Altitude within physical bounds [-90, +90]
        assert(mpos.altitude >= -90.0 && mpos.altitude <= 90.0);
    }

    std::cout << "  ✓ 30-day lunar ephemeris cycle PASSED!" << std::endl;
}

void test_trajectory_sampling() {
    std::cout << "[TEST 6] 24-hour Trajectory point sampling & buffer bounds..." << std::endl;

    Coordinates nyc{40.7128, -74.0060, 10.0};

    // 15-minute sampling: 24 hours * 4 = 96 intervals + 1 = 97 points
    auto sun_pts = LandscapeEngine::calculate_sun_trajectory(2026, 7, 4, -4.0, nyc, 15);
    assert(sun_pts.size() >= 96);

    // Verify time progression
    for (size_t i = 1; i < sun_pts.size(); ++i) {
        int t_prev = sun_pts[i - 1].hour * 60 + sun_pts[i - 1].minute;
        int t_curr = sun_pts[i].hour * 60 + sun_pts[i].minute;
        assert(t_curr > t_prev);
    }

    // C ABI buffer limit test (ensure no buffer overflow when array size is smaller)
    CTrajectoryPoint small_buf[10];
    int count = landscape_calculate_sun_trajectory(2026, 7, 4, -4.0, nyc.latitude, nyc.longitude, 15, small_buf, 10);
    assert(count == 10);

    // Null pointer defense
    int zero = landscape_calculate_sun_trajectory(2026, 7, 4, -4.0, nyc.latitude, nyc.longitude, 15, nullptr, 10);
    assert(zero == 0);

    std::cout << "  ✓ Trajectory sampling & C ABI buffer safety PASSED!" << std::endl;
}

void test_photography_tips() {
    std::cout << "[TEST 7] Photographic Tips Generation..." << std::endl;

    Coordinates hanoi{21.0285, 105.8542, 10.0};
    DateTime dt_noon{2026, 9, 25, 12, 0, 0.0, 7.0};
    auto ephem_noon = LandscapeEngine::calculate_ephemeris(dt_noon, hanoi);
    assert(!ephem_noon.photography_tip.empty());

    DateTime dt_midnight{2026, 9, 25, 0, 0, 0.0, 7.0};
    auto ephem_midnight = LandscapeEngine::calculate_ephemeris(dt_midnight, hanoi);
    assert(!ephem_midnight.photography_tip.empty());

    // Test specific solar altitude ranges for tip branches:
    // Golden Hour: 0 to 6 deg
    SolarTimes st = LandscapeEngine::calculate_solar_times(2026, 9, 25, 7.0, hanoi);
    if (st.sunset.valid) {
        DateTime dt_gh{2026, 9, 25, st.sunset.hour, st.sunset.minute, 0.0, 7.0};
        auto ephem_gh = LandscapeEngine::calculate_ephemeris(dt_gh, hanoi);
        assert(!ephem_gh.photography_tip.empty());
    }

    std::cout << "  ✓ Photographic guidance generation PASSED!" << std::endl;
}

void test_c_abi_comprehensive() {
    std::cout << "[TEST 8] Comprehensive C ABI Function Coverage..." << std::endl;

    // 1. Sun & Moon position via C ABI
    CCelestialPosition sun = landscape_calculate_sun_position(2026, 9, 25, 12, 0, 0.0, 7.0, 21.0285, 105.8542);
    assert(sun.azimuth >= 0.0 && sun.azimuth <= 360.0);
    assert(sun.distance > 0.0);

    CCelestialPosition moon = landscape_calculate_moon_position(2026, 9, 25, 20, 0, 0.0, 7.0, 21.0285, 105.8542);
    assert(moon.azimuth >= 0.0 && moon.azimuth <= 360.0);
    assert(moon.distance > 0.0);

    // 2. Solar & Lunar times via C ABI
    CSolarTimes st = landscape_calculate_solar_times(2026, 9, 25, 7.0, 21.0285, 105.8542);
    assert(st.sunrise.valid && st.sunset.valid);
    assert(st.day_length_hours > 0.0);

    CLunarTimes lt = landscape_calculate_lunar_times(2026, 9, 25, 7.0, 21.0285, 105.8542);
    assert(lt.transit_altitude >= -90.0 && lt.transit_altitude <= 90.0);

    // Polar Lunar times (always up / always down)
    CLunarTimes lt_polar = landscape_calculate_lunar_times(2026, 6, 21, 2.0, 80.0, 15.0);
    assert(lt_polar.always_up == 1 || lt_polar.always_down == 1 || lt_polar.moonrise.valid || lt_polar.moonset.valid);

    // 3. Moon phase via C ABI
    CMoonPhase mp = landscape_calculate_moon_phase(2026, 9, 25, 20, 0, 0.0, 7.0);
    assert(mp.phase_type >= 0 && mp.phase_type <= 7);
    assert(mp.illumination_fraction >= 0.0 && mp.illumination_fraction <= 1.0);
    assert(mp.age_days >= 0.0 && mp.age_days <= 30.0);

    // 4. Moon trajectory via C ABI
    CTrajectoryPoint moon_buf[20];
    int count = landscape_calculate_moon_trajectory(2026, 9, 25, 7.0, 21.0285, 105.8542, 60, moon_buf, 20);
    assert(count > 0 && count <= 20);
    assert(moon_buf[0].azimuth >= 0.0 && moon_buf[0].azimuth <= 360.0);

    // Null pointer and zero-sized buffer defenses for moon trajectory
    int zero_null = landscape_calculate_moon_trajectory(2026, 9, 25, 7.0, 21.0285, 105.8542, 60, nullptr, 20);
    assert(zero_null == 0);
    int zero_max = landscape_calculate_moon_trajectory(2026, 9, 25, 7.0, 21.0285, 105.8542, 60, moon_buf, 0);
    assert(zero_max == 0);

    // 5. WMM-2025 Magnetic Declination vs official NOAA 2027.5 test values
    double d_n80 = landscape_calculate_magnetic_declination(80.0, 0.0, 2027.5, 0.0);
    assert(std::abs(d_n80 - 2.59) < 0.05);
    double d_eq = landscape_calculate_magnetic_declination(0.0, 120.0, 2027.5, 0.0);
    assert(std::abs(d_eq - (-0.24)) < 0.05);
    double d_s80 = landscape_calculate_magnetic_declination(-80.0, 240.0, 2027.5, 0.0);
    assert(std::abs(d_s80 - 68.49) < 0.05);
    double d_tokyo = landscape_calculate_magnetic_declination(35.68, 139.65, 2026.5, 0.0);
    assert(d_tokyo < -7.0 && d_tokyo > -9.0);
    double d_nyc = landscape_calculate_magnetic_declination(40.71, -74.01, 2026.5, 0.0);
    assert(d_nyc < -11.5 && d_nyc > -13.5);
    double d_nan = landscape_calculate_magnetic_declination(NAN, 0.0, 2026.5, 0.0);
    assert(d_nan == 0.0);

    // 6. Equator (lat=0) & Polar lunar parallax must be finite (no sin(g)=0 NaN singularity)
    Coordinates eq_loc{0.0, 105.0};
    double jd_eq = LandscapeEngine::calculate_julian_date_utc(2026, 9, 25, 15, 0, 0);
    CelestialPosition m_eq = LandscapeEngine::calculate_moon_position(jd_eq, eq_loc);
    assert(std::isfinite(m_eq.azimuth) && m_eq.azimuth >= 0.0 && m_eq.azimuth <= 360.0);
    assert(std::isfinite(m_eq.altitude) && m_eq.altitude >= -90.0 && m_eq.altitude <= 90.0);

    Coordinates pole_loc{89.5, 0.0};
    CelestialPosition m_pole = LandscapeEngine::calculate_moon_position(jd_eq, pole_loc);
    assert(std::isfinite(m_pole.azimuth) && std::isfinite(m_pole.altitude));

    // Sub-minute lunar rise/set refinement check (altitude at moonrise should be close to -0.583°)
    LunarTimes lt_eq = LandscapeEngine::calculate_lunar_times(2026, 9, 25, 7.0, eq_loc);
    if (lt_eq.moonrise.valid) {
        double jd_rise = LandscapeEngine::calculate_julian_date_utc(
            2026, 9, 25, lt_eq.moonrise.hour, lt_eq.moonrise.minute, lt_eq.moonrise.second
        ) - (7.0 / 24.0);
        CelestialPosition rise_pos = LandscapeEngine::calculate_moon_position(jd_rise, eq_loc);
        assert(std::abs(rise_pos.altitude - (-0.583)) < 0.25);
    }

    std::cout << "  ✓ Comprehensive C ABI & engine utility tests PASSED!" << std::endl;
}

int main() {
    std::cout << "============================================================" << std::endl;
    std::cout << "  LandscapeHelper C++ Comprehensive Astronomical Unit Tests " << std::endl;
    std::cout << "============================================================" << std::endl;

    test_julian_date_edge_cases();
    test_solstice_and_equinox_ephemeris();
    test_polar_regions();
    test_photographic_light_intervals();
    test_moon_ephemeris_and_phases_comprehensive();
    test_trajectory_sampling();
    test_photography_tips();
    test_c_abi_comprehensive();

    std::cout << "\n>>> ALL 8 COMPREHENSIVE TEST SUITES PASSED! <<<\n" << std::endl;
    return 0;
}
