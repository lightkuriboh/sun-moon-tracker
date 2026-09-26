#include "../include/landscape_engine.hpp"
#include "../include/landscape_engine_c.h"
#include <iostream>
#include <cassert>
#include <cmath>

using namespace landscape;

void test_julian_date() {
    std::cout << "[TEST] Julian Date verification..." << std::endl;
    // J2000.0 epoch: 2000-01-01 12:00:00 UTC = JD 2451545.0
    double jd_j2000 = LandscapeEngine::calculate_julian_date_utc(2000, 1, 1, 12, 0, 0.0);
    std::cout << "  J2000.0 expected 2451545.0, calculated: " << jd_j2000 << std::endl;
    assert(std::abs(jd_j2000 - 2451545.0) < 1e-4);

    // Apollo 11 Moon Landing: 1969-07-20 20:17:40 UTC = JD 2440423.3456
    double jd_apollo = LandscapeEngine::calculate_julian_date_utc(1969, 7, 20, 20, 17, 40.0);
    std::cout << "  Apollo 11 expected ~2440423.3456, calculated: " << jd_apollo << std::endl;
    assert(std::abs(jd_apollo - 2440423.3456) < 1e-3);
    std::cout << "  PASSED!\n";
}

void test_sun_equinox_and_solstice() {
    std::cout << "[TEST] Solar Ephemeris & Times on Equinox..." << std::endl;
    // On Vernal Equinox (~March 20 at Greenwich: lat 51.48, lon 0.0, UTC+0)
    // Sunrise should be close to 06:00, sunset close to 18:00, day length ~12 hours.
    Coordinates greenwich{51.48, 0.0, 0.0};
    SolarTimes st = LandscapeEngine::calculate_solar_times(2026, 3, 20, 0.0, greenwich);

    std::cout << "  Greenwich 2026-03-20:" << std::endl;
    std::cout << "    Sunrise: " << st.sunrise.formatted_time << std::endl;
    std::cout << "    Solar Noon: " << st.solar_noon.formatted_time 
              << " (Peak altitude: " << st.solar_noon_altitude << "°)" << std::endl;
    std::cout << "    Sunset: " << st.sunset.formatted_time << std::endl;
    std::cout << "    Day Length: " << st.day_length_hours << " hrs" << std::endl;
    std::cout << "    Morning Golden Hour: " << st.golden_hour_morning_start.formatted_time
              << " -> " << st.golden_hour_morning_end.formatted_time << std::endl;
    std::cout << "    Evening Golden Hour: " << st.golden_hour_evening_start.formatted_time
              << " -> " << st.golden_hour_evening_end.formatted_time << std::endl;
    std::cout << "    Evening Blue Hour: " << st.blue_hour_evening_start.formatted_time
              << " -> " << st.blue_hour_evening_end.formatted_time << std::endl;

    assert(st.sunrise.valid);
    assert(st.sunset.valid);
    // At equinox, day length is approx 12.0 hours (+- 20 mins due to refraction)
    assert(std::abs(st.day_length_hours - 12.1) < 0.5);
    std::cout << "  PASSED!\n";
}

void test_sun_position_hanoi() {
    std::cout << "[TEST] Sun Azimuth and Altitude at Hanoi (21.03° N, 105.85° E, UTC+7)..." << std::endl;
    Coordinates hanoi{21.0285, 105.8542, 10.0};
    DateTime dt{2026, 9, 25, 12, 0, 0.0, 7.0}; // Local noon today!

    double jd = LandscapeEngine::calculate_julian_date(dt);
    CelestialPosition pos = LandscapeEngine::calculate_sun_position(jd, hanoi);

    std::cout << "  2026-09-25 12:00 Local Time:" << std::endl;
    std::cout << "    Sun Altitude: " << pos.altitude << "°" << std::endl;
    std::cout << "    Sun Azimuth: " << pos.azimuth << "°" << std::endl;
    std::cout << "    Sun Distance: " << pos.distance << " AU" << std::endl;
    std::cout << "    Above horizon: " << (pos.is_above_horizon ? "YES" : "NO") << std::endl;

    // At midday in tropics near autumn equinox, sun altitude should be high (> 60°)
    assert(pos.altitude > 60.0);
    assert(pos.is_above_horizon);
    std::cout << "  PASSED!\n";
}

void test_moon_ephemeris_and_phases() {
    std::cout << "[TEST] Moon Ephemeris & Phase Calculation..." << std::endl;
    Coordinates hanoi{21.0285, 105.8542, 10.0};
    DateTime dt{2026, 9, 25, 22, 0, 0.0, 7.0};

    double jd = LandscapeEngine::calculate_julian_date(dt);
    CelestialPosition mpos = LandscapeEngine::calculate_moon_position(jd, hanoi);
    MoonPhase mp = LandscapeEngine::calculate_moon_phase(jd);
    LunarTimes lt = LandscapeEngine::calculate_lunar_times(2026, 9, 25, 7.0, hanoi);

    std::cout << "  Moon position on 2026-09-25 22:00 Local:" << std::endl;
    std::cout << "    Altitude: " << mpos.altitude << "°" << std::endl;
    std::cout << "    Azimuth: " << mpos.azimuth << "°" << std::endl;
    std::cout << "    Distance: " << mpos.distance << " km" << std::endl;
    std::cout << "    Phase Name: " << mp.name << std::endl;
    std::cout << "    Illumination: " << (mp.illumination_fraction * 100.0) << "%" << std::endl;
    std::cout << "    Age: " << mp.age_days << " days" << std::endl;
    std::cout << "    Days to next Full Moon: " << mp.days_to_full_moon << std::endl;
    std::cout << "    Days to next New Moon: " << mp.days_to_new_moon << std::endl;
    if (lt.moonrise.valid) std::cout << "    Moonrise: " << lt.moonrise.formatted_time << std::endl;
    if (lt.moonset.valid) std::cout << "    Moonset: " << lt.moonset.formatted_time << std::endl;
    std::cout << "    Moon Transit: " << lt.transit.formatted_time << " (" << lt.transit_altitude << "°)" << std::endl;

    assert(mp.illumination_fraction >= 0.0 && mp.illumination_fraction <= 1.0);
    assert(mpos.distance > 350000.0 && mpos.distance < 410000.0);
    std::cout << "  PASSED!\n";
}

void test_c_abi() {
    std::cout << "[TEST] C ABI Interop for Flutter FFI..." << std::endl;
    CCelestialPosition sun = landscape_calculate_sun_position(2026, 6, 21, 12, 0, 0.0, 0.0, 51.5, 0.0);
    assert(sun.altitude > 50.0);

    CSolarTimes st = landscape_calculate_solar_times(2026, 6, 21, 0.0, 51.5, 0.0);
    assert(st.sunrise.valid == 1);
    assert(st.sunset.valid == 1);

    CTrajectoryPoint points[100];
    int count = landscape_calculate_sun_trajectory(2026, 6, 21, 0.0, 51.5, 0.0, 30, points, 100);
    assert(count == 48); // 24 hours * 2 points per hour

    std::cout << "  C ABI correctly returned " << count << " sun trajectory points." << std::endl;
    std::cout << "  PASSED!\n";
}

int main() {
    std::cout << "=== Running Landscape Helper C++ Astronomical Engine Tests ===\n" << std::endl;
    test_julian_date();
    test_sun_equinox_and_solstice();
    test_sun_position_hanoi();
    test_moon_ephemeris_and_phases();
    test_c_abi();
    std::cout << "\n>>> ALL 5 TESTS PASSED SUCCESSFULLY! <<<\n";
    return 0;
}
