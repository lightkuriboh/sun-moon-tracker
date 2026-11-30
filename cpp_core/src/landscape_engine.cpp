#include "../include/landscape_engine.hpp"
#include <cmath>
#include <iomanip>
#include <sstream>
#include <algorithm>

namespace landscape {

static constexpr double PI = 3.14159265358979323846;
static constexpr double RAD2DEG = 180.0 / PI;
static constexpr double DEG2RAD = PI / 180.0;
static constexpr double SYNODIC_MONTH = 29.530588853;

double LandscapeEngine::normalize_degrees(double deg) {
    deg = std::fmod(deg, 360.0);
    if (deg < 0.0) deg += 360.0;
    return deg;
}

double LandscapeEngine::normalize_radians(double rad) {
    rad = std::fmod(rad, 2.0 * PI);
    if (rad < 0.0) rad += 2.0 * PI;
    return rad;
}

double LandscapeEngine::deg_to_rad(double deg) {
    return deg * DEG2RAD;
}

double LandscapeEngine::rad_to_deg(double rad) {
    return rad * RAD2DEG;
}

double LandscapeEngine::calculate_julian_date_utc(int year, int month, int day, int hour, int minute, double second) {
    if (month <= 2) {
        year -= 1;
        month += 12;
    }
    int a = year / 100;
    int b = 2 - a + (a / 4);
    double jd = std::floor(365.25 * (year + 4716)) +
                std::floor(30.6001 * (month + 1)) +
                day + b - 1524.5;
    jd += (hour + minute / 60.0 + second / 3600.0) / 24.0;
    return jd;
}

double LandscapeEngine::calculate_julian_date(const DateTime& dt) {
    // Convert local time to UTC by subtracting utc_offset_hours linearly from Julian Date
    return calculate_julian_date_utc(dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second) - (dt.utc_offset_hours / 24.0);
}

double LandscapeEngine::unix_timestamp_to_jd(double timestamp_utc) {
    return (timestamp_utc / 86400.0) + 2440587.5;
}

double LandscapeEngine::jd_to_unix_timestamp(double jd) {
    return (jd - 2440587.5) * 86400.0;
}

double LandscapeEngine::atmospheric_refraction(double altitude_deg) {
    if (altitude_deg <= -2.0) return 0.0;
    // Saemundsson formula for apparent refraction with smooth C0 taper over [-2.0°, -0.5°]
    // so apparent altitude stays continuous across the horizon (no 0.5° step jump at -1.0°)
    double h = std::max(altitude_deg, -0.5);
    double r_deg = (1.02 / std::tan(deg_to_rad(h + 10.3 / (h + 5.11)))) / 60.0;
    if (altitude_deg < -0.5) {
        double t = (altitude_deg + 2.0) / 1.5; // 0 at -2.0°, 1 at -0.5°
        return r_deg * t;
    }
    return r_deg;
}

TimePoint LandscapeEngine::make_timepoint(int year, int month, int day, double hours_local, double utc_offset) {
    TimePoint tp;
    if (hours_local < 0.0 || hours_local >= 24.0) {
        // Can roll into next/prev day or invalid
        if (hours_local >= 24.0) hours_local -= 24.0;
        else if (hours_local < 0.0) hours_local += 24.0;
    }
    tp.hour = static_cast<int>(hours_local);
    double rem_min = (hours_local - tp.hour) * 60.0;
    tp.minute = static_cast<int>(rem_min);
    double rem_sec = (rem_min - tp.minute) * 60.0;
    tp.second = static_cast<int>(std::round(rem_sec));
    if (tp.second >= 60) {
        tp.second = 0;
        tp.minute += 1;
    }
    if (tp.minute >= 60) {
        tp.minute = 0;
        tp.hour = (tp.hour + 1) % 24;
    }
    
    std::ostringstream oss;
    oss << std::setfill('0') << std::setw(2) << tp.hour << ":" << std::setw(2) << tp.minute;
    tp.formatted_time = oss.str();
    
    // Compute UTC timestamp
    double jd_utc = calculate_julian_date_utc(year, month, day, tp.hour, tp.minute, tp.second) - (utc_offset / 24.0);
    tp.timestamp_utc = jd_to_unix_timestamp(jd_utc);
    tp.valid = true;
    return tp;
}

CelestialPosition LandscapeEngine::calculate_sun_position(double jd, const Coordinates& loc) {
    double T = (jd - 2451545.0) / 36525.0; // Julian centuries since J2000.0

    // Geometric mean longitude of the Sun (degrees)
    double L0 = normalize_degrees(280.46646 + 36000.76983 * T + 0.0003032 * T * T);
    // Mean anomaly of the Sun (degrees)
    double M = normalize_degrees(357.52911 + 35999.05029 * T - 0.0001537 * T * T);
    double M_rad = deg_to_rad(M);

    // Sun equation of center C
    double C = (1.914602 - 0.004817 * T - 0.000014 * T * T) * std::sin(M_rad) +
               (0.019993 - 0.000101 * T) * std::sin(2.0 * M_rad) +
               0.000289 * std::sin(3.0 * M_rad);

    // Sun true longitude and true anomaly
    double sun_true_lon = L0 + C;
    double true_anomaly = M + C;

    // Sun distance in AU
    double e = 0.016708634 - 0.000042037 * T - 0.0000001267 * T * T;
    double R = (1.000001018 * (1.0 - e * e)) / (1.0 + e * std::cos(deg_to_rad(true_anomaly)));

    // Apparent longitude (corrected for aberration and nutation)
    double omega = 125.04 - 1934.136 * T;
    double lambda = sun_true_lon - 0.00569 - 0.00478 * std::sin(deg_to_rad(omega));

    // Obliquity of the ecliptic
    double eps0 = 23.439291 - 0.0130042 * T - 0.00000016 * T * T + 0.000000504 * T * T * T;
    double eps = eps0 + 0.00256 * std::cos(deg_to_rad(omega));

    // Right ascension alpha and declination delta
    double eps_rad = deg_to_rad(eps);
    double lambda_rad = deg_to_rad(lambda);
    double sin_delta = std::sin(eps_rad) * std::sin(lambda_rad);
    double delta = std::asin(sin_delta);
    double alpha = std::atan2(std::cos(eps_rad) * std::sin(lambda_rad), std::cos(lambda_rad));

    // Greenwich Mean Sidereal Time (GMST) in degrees
    double gmst = 280.46061837 + 360.98564736629 * (jd - 2451545.0) +
                  0.000387933 * T * T - (T * T * T) / 38710000.0;
    gmst = normalize_degrees(gmst);

    // Local Sidereal Time (LST)
    double lst = normalize_degrees(gmst + loc.longitude);
    double lst_rad = deg_to_rad(lst);

    // Local Hour Angle H = LST - RA
    double H = lst_rad - alpha;

    // Convert to Horizon coordinates (altitude and azimuth)
    double phi = deg_to_rad(loc.latitude);
    double sin_alt = std::sin(phi) * std::sin(delta) + std::cos(phi) * std::cos(delta) * std::cos(H);
    double alt = std::asin(std::clamp(sin_alt, -1.0, 1.0));

    // Azimuth measured from North (0° = North, 90° = East, 180° = South, 270° = West)
    double y = -std::cos(delta) * std::sin(H);
    double x = std::sin(delta) * std::cos(phi) - std::cos(delta) * std::sin(phi) * std::cos(H);
    double az = std::atan2(y, x);
    double az_deg = normalize_degrees(rad_to_deg(az));
    double alt_deg = rad_to_deg(alt);

    // Apparent altitude with refraction
    double visual_alt = alt_deg + atmospheric_refraction(alt_deg);

    CelestialPosition pos;
    pos.azimuth = az_deg;
    pos.altitude = visual_alt;
    pos.distance = R;
    pos.right_ascension = normalize_degrees(rad_to_deg(alpha));
    pos.declination = rad_to_deg(delta);
    pos.is_above_horizon = (visual_alt > -0.833);
    return pos;
}

CelestialPosition LandscapeEngine::calculate_moon_position(double jd, const Coordinates& loc) {
    double d = jd - 2451543.5;

    // Orbital elements of the Moon
    double N = normalize_degrees(125.1228 - 0.0529538083 * d); // Long of ascending node
    double i = 5.1454;                                         // Inclination
    double w = normalize_degrees(318.0634 + 0.1643573223 * d); // Arg of perigee
    double a = 60.2666;                                        // Semi-major axis in Earth radii
    double e = 0.054900;                                       // Eccentricity
    double M = normalize_degrees(115.3654 + 13.0649929509 * d);// Mean anomaly

    // Sun's orbital elements at same time
    double w_s = normalize_degrees(282.9404 + 4.70935e-5 * d);
    double M_s = normalize_degrees(356.0470 + 0.9856002585 * d);
    double L_s = normalize_degrees(M_s + w_s); // Sun mean longitude

    // Moon mean longitude
    double L_m = normalize_degrees(M + w + N);
    // Mean elongation of Moon
    double D = normalize_degrees(L_m - L_s);
    // Moon argument of latitude
    double F = normalize_degrees(L_m - N);

    // Eccentric anomaly E for Moon
    double M_rad = deg_to_rad(M);
    double E = M + RAD2DEG * e * std::sin(M_rad) * (1.0 + e * std::cos(M_rad));
    // Refine E
    for (int iter = 0; iter < 3; ++iter) {
        double E_rad = deg_to_rad(E);
        E = E - (E - RAD2DEG * e * std::sin(E_rad) - M) / (1.0 - e * std::cos(E_rad));
    }
    double E_rad = deg_to_rad(E);

    // Moon rectangular coordinates in orbital plane
    double xv = a * (std::cos(E_rad) - e);
    double yv = a * (std::sqrt(1.0 - e * e) * std::sin(E_rad));

    double v = rad_to_deg(std::atan2(yv, xv)); // True anomaly
    double r = std::hypot(xv, yv);             // Distance in Earth radii

    // Geocentric position
    double v_rad = deg_to_rad(v);
    double w_rad = deg_to_rad(w);
    double N_rad = deg_to_rad(N);
    double i_rad = deg_to_rad(i);

    double xh = r * (std::cos(N_rad) * std::cos(v_rad + w_rad) - std::sin(N_rad) * std::sin(v_rad + w_rad) * std::cos(i_rad));
    double yh = r * (std::sin(N_rad) * std::cos(v_rad + w_rad) + std::cos(N_rad) * std::sin(v_rad + w_rad) * std::cos(i_rad));
    double zh = r * (std::sin(v_rad + w_rad) * std::sin(i_rad));

    double lonecl = rad_to_deg(std::atan2(yh, xh));
    double latecl = rad_to_deg(std::atan2(zh, std::hypot(xh, yh)));

    // Major lunar perturbations (Evection, Variation, Yearly Equation, Reduction to Ecliptic)
    double D_rad = deg_to_rad(D);
    double Ms_rad = deg_to_rad(M_s);
    double F_rad = deg_to_rad(F);

    lonecl += -1.274 * std::sin(M_rad - 2.0 * D_rad) // Evection
              + 0.658 * std::sin(2.0 * D_rad)         // Variation
              - 0.186 * std::sin(Ms_rad)              // Yearly equation
              - 0.059 * std::sin(2.0 * M_rad - 2.0 * D_rad)
              - 0.057 * std::sin(M_rad - 2.0 * D_rad + Ms_rad)
              + 0.053 * std::sin(M_rad + 2.0 * D_rad)
              + 0.046 * std::sin(2.0 * D_rad - Ms_rad)
              + 0.041 * std::sin(M_rad - Ms_rad)
              - 0.035 * std::sin(D_rad)               // Parallactic inequality
              - 0.031 * std::sin(M_rad + Ms_rad);

    latecl += -0.173 * std::sin(F_rad - 2.0 * D_rad)
              - 0.055 * std::sin(M_rad - F_rad - 2.0 * D_rad)
              - 0.046 * std::sin(M_rad + F_rad - 2.0 * D_rad)
              + 0.033 * std::sin(F_rad + 2.0 * D_rad)
              + 0.017 * std::sin(2.0 * M_rad + F_rad);

    r += -0.58 * std::cos(M_rad - 2.0 * D_rad)
         - 0.46 * std::cos(2.0 * D_rad);

    // Convert geocentric ecliptic to equatorial coordinates
    double eps = 23.4393 - 3.563e-7 * d;
    double eps_rad = deg_to_rad(eps);
    double lon_rad = deg_to_rad(lonecl);
    double lat_rad = deg_to_rad(latecl);

    double xg = r * std::cos(lon_rad) * std::cos(lat_rad);
    double yg = r * (std::sin(lon_rad) * std::cos(lat_rad) * std::cos(eps_rad) - std::sin(lat_rad) * std::sin(eps_rad));
    double zg = r * (std::sin(lon_rad) * std::cos(lat_rad) * std::sin(eps_rad) + std::sin(lat_rad) * std::cos(eps_rad));

    double ra = normalize_degrees(rad_to_deg(std::atan2(yg, xg)));
    double dec = rad_to_deg(std::atan2(zg, std::hypot(xg, yg)));

    // Topocentric parallax correction
    double T = (jd - 2451545.0) / 36525.0;
    double gmst = normalize_degrees(280.46061837 + 360.98564736629 * (jd - 2451545.0) +
                                    0.000387933 * T * T - (T * T * T) / 38710000.0);
    double lst = normalize_degrees(gmst + loc.longitude);
    double H = deg_to_rad(lst - ra);

    double phi = deg_to_rad(loc.latitude);
    double dec_rad = deg_to_rad(dec);

    // Exact, singularity-free 3D topocentric parallax correction
    // (valid everywhere including Equator lat=0°, Poles lat=±90°, and H=±90°)
    double sin_pi = 1.0 / r; // sin(horizontal parallax)
    double cos_dec = std::cos(dec_rad);
    double sin_dec = std::sin(dec_rad);
    double cos_H = std::cos(H);
    double sin_H = std::sin(H);
    double cos_phi = std::cos(phi);
    double sin_phi = std::sin(phi);

    double x_t = cos_dec * cos_H - sin_pi * cos_phi;
    double y_t = cos_dec * sin_H;
    double z_t = sin_dec - sin_pi * sin_phi;
    double topH = std::atan2(y_t, x_t);
    double topdec = std::atan2(z_t, std::hypot(x_t, y_t));
    double topra = deg_to_rad(lst) - topH;

    // Convert topocentric to horizontal (altitude / azimuth)
    double sin_alt = std::sin(phi) * std::sin(topdec) + std::cos(phi) * std::cos(topdec) * std::cos(topH);
    double alt = std::asin(std::clamp(sin_alt, -1.0, 1.0));

    double y_az = -std::cos(topdec) * std::sin(topH);
    double x_az = std::sin(topdec) * std::cos(phi) - std::cos(topdec) * std::sin(phi) * std::cos(topH);
    double az = std::atan2(y_az, x_az);

    double az_deg = normalize_degrees(rad_to_deg(az));
    double alt_deg = rad_to_deg(alt);
    double visual_alt = alt_deg + atmospheric_refraction(alt_deg);

    CelestialPosition pos;
    pos.azimuth = az_deg;
    pos.altitude = visual_alt;
    pos.distance = r * 6378.137; // convert Earth radii to km
    pos.right_ascension = normalize_degrees(rad_to_deg(topra));
    pos.declination = rad_to_deg(topdec);
    pos.is_above_horizon = (visual_alt > -0.583); // semi-diameter ~0.25° + refraction 0.34°
    return pos;
}

MoonPhase LandscapeEngine::calculate_moon_phase(double jd) {
    // Julian date of reference new moon: 2000-01-06 18:14 UTC (JD 2451549.25972)
    double known_new_moon = 2451549.25972;
    double days_since = jd - known_new_moon;
    double cycles = days_since / SYNODIC_MONTH;
    double current_phase_fraction = cycles - std::floor(cycles);
    double age_days = current_phase_fraction * SYNODIC_MONTH;

    // Phase angle calculation (angle between Moon and Sun seen from Earth)
    double phase_angle_rad = current_phase_fraction * 2.0 * PI;
    double illumination = (1.0 - std::cos(phase_angle_rad)) / 2.0;

    MoonPhase mp;
    mp.illumination_fraction = std::clamp(illumination, 0.0, 1.0);
    mp.age_days = age_days;
    mp.angle_rad = phase_angle_rad;

    // Days to next full moon (full moon is at fraction 0.5)
    if (current_phase_fraction < 0.5) {
        mp.days_to_full_moon = (0.5 - current_phase_fraction) * SYNODIC_MONTH;
    } else {
        mp.days_to_full_moon = (1.5 - current_phase_fraction) * SYNODIC_MONTH;
    }
    // Days to next new moon
    mp.days_to_new_moon = (1.0 - current_phase_fraction) * SYNODIC_MONTH;

    // Classify phase type
    // 8 phases of ~3.69 days each
    double phase_index = current_phase_fraction * 8.0;
    if (phase_index < 0.5 || phase_index >= 7.5) {
        mp.type = MoonPhaseType::NewMoon;
        mp.name = "New Moon";
    } else if (phase_index < 1.5) {
        mp.type = MoonPhaseType::WaxingCrescent;
        mp.name = "Waxing Crescent";
    } else if (phase_index < 2.5) {
        mp.type = MoonPhaseType::FirstQuarter;
        mp.name = "First Quarter";
    } else if (phase_index < 3.5) {
        mp.type = MoonPhaseType::WaxingGibbous;
        mp.name = "Waxing Gibbous";
    } else if (phase_index < 4.5) {
        mp.type = MoonPhaseType::FullMoon;
        mp.name = "Full Moon";
    } else if (phase_index < 5.5) {
        mp.type = MoonPhaseType::WaningGibbous;
        mp.name = "Waning Gibbous";
    } else if (phase_index < 6.5) {
        mp.type = MoonPhaseType::ThirdQuarter;
        mp.name = "Third Quarter";
    } else {
        mp.type = MoonPhaseType::WaningCrescent;
        mp.name = "Waning Crescent";
    }

    return mp;
}

SolarTimes LandscapeEngine::calculate_solar_times(int year, int month, int day, double utc_offset, const Coordinates& loc) {
    SolarTimes st{};
    
    // Approximate solar noon
    // LST = alpha => solar noon occurs roughly at 12:00 local time minus equation of time adjustment
    double jd_noon = calculate_julian_date_utc(year, month, day, 12, 0, 0) - (utc_offset / 24.0);
    double T = (jd_noon - 2451545.0) / 36525.0;
    double L0 = normalize_degrees(280.46646 + 36000.76983 * T + 0.0003032 * T * T);
    double M = normalize_degrees(357.52911 + 35999.05029 * T - 0.0001537 * T * T);
    double e = 0.016708634 - 0.000042037 * T;
    double y_val = std::tan(deg_to_rad(23.439291 / 2.0));
    y_val *= y_val;

    double M_rad = deg_to_rad(M);
    double L0_rad = deg_to_rad(L0);

    // Equation of time in minutes
    double eq_time = 4.0 * rad_to_deg(y_val * std::sin(2.0 * L0_rad) -
                                      2.0 * e * std::sin(M_rad) +
                                      4.0 * e * y_val * std::sin(M_rad) * std::cos(2.0 * L0_rad) -
                                      0.5 * y_val * y_val * std::sin(4.0 * L0_rad) -
                                      1.25 * e * e * std::sin(2.0 * M_rad));

    // Solar noon in local hours
    double solar_noon_hours = 12.0 - (loc.longitude / 15.0) + utc_offset - (eq_time / 60.0);
    while (solar_noon_hours < 0.0) solar_noon_hours += 24.0;
    while (solar_noon_hours >= 24.0) solar_noon_hours -= 24.0;
    st.solar_noon = make_timepoint(year, month, day, solar_noon_hours, utc_offset);

    // Sun declination at noon
    double C = (1.914602 - 0.004817 * T) * std::sin(M_rad) + 0.019993 * std::sin(2.0 * M_rad);
    double lambda = L0 + C;
    double eps = 23.439291 - 0.0130042 * T;
    double delta_rad = std::asin(std::sin(deg_to_rad(eps)) * std::sin(deg_to_rad(lambda)));

    double phi_rad = deg_to_rad(loc.latitude);
    double max_alt = rad_to_deg(std::asin(std::sin(phi_rad) * std::sin(delta_rad) +
                                          std::cos(phi_rad) * std::cos(delta_rad)));
    st.solar_noon_altitude = max_alt;

    // Helper to calculate rising/setting hour angle for given target altitude
    auto calc_event = [&](double target_alt_deg, TimePoint& rise_tp, TimePoint& set_tp) {
        double h0 = deg_to_rad(target_alt_deg);
        double cos_H0 = (std::sin(h0) - std::sin(phi_rad) * std::sin(delta_rad)) /
                        (std::cos(phi_rad) * std::cos(delta_rad));

        if (cos_H0 > 1.0) {
            // Sun never reaches this altitude (perpetual night/below)
            rise_tp.valid = false;
            set_tp.valid = false;
            return false;
        } else if (cos_H0 < -1.0) {
            // Sun never drops below this altitude (midnight sun/polar day)
            rise_tp.valid = false;
            set_tp.valid = false;
            return false;
        }

        double H0_deg = rad_to_deg(std::acos(cos_H0));
        double delta_hours = H0_deg / 15.0;

        double rise_h = solar_noon_hours - delta_hours;
        double set_h = solar_noon_hours + delta_hours;

        rise_tp = make_timepoint(year, month, day, rise_h, utc_offset);
        set_tp = make_timepoint(year, month, day, set_h, utc_offset);
        return true;
    };

    // Standard sunrise/sunset (-0.833°)
    calc_event(-0.833, st.sunrise, st.sunset);
    if (st.sunrise.valid && st.sunset.valid) {
        double day_len = (st.sunset.hour + st.sunset.minute / 60.0) - (st.sunrise.hour + st.sunrise.minute / 60.0);
        if (day_len < 0.0) day_len += 24.0;
        st.day_length_hours = day_len;
    } else {
        st.day_length_hours = (max_alt > -0.833) ? 24.0 : 0.0;
    }

    // Golden hours: sun from -4° to +6°
    TimePoint m_minus4, e_minus4, m_plus6, e_plus6;
    calc_event(-4.0, m_minus4, e_minus4);
    calc_event(6.0, m_plus6, e_plus6);

    st.golden_hour_morning_start = m_minus4;
    st.golden_hour_morning_end = m_plus6;
    st.golden_hour_evening_start = e_plus6;
    st.golden_hour_evening_end = e_minus4;

    // Blue hours: sun from -4° to -6°
    TimePoint c_dawn, c_dusk;
    calc_event(-6.0, c_dawn, c_dusk);
    st.civil_dawn = c_dawn;
    st.civil_dusk = c_dusk;
    st.blue_hour_evening_start = e_minus4;
    st.blue_hour_evening_end = c_dusk;

    // Nautical twilight (-12°) and Astronomical twilight (-18°)
    calc_event(-12.0, st.nautical_dawn, st.nautical_dusk);
    calc_event(-18.0, st.astronomical_dawn, st.astronomical_dusk);

    return st;
}

LunarTimes LandscapeEngine::calculate_lunar_times(int year, int month, int day, double utc_offset, const Coordinates& loc) {
    LunarTimes lt{};
    lt.always_up = false;
    lt.always_down = false;

    // Sample moon altitude across the 24 hours of the local day, then refine
    // transit via parabolic interpolation and rise/set via 6-step bisection (<0.5 min precision)
    const int SAMPLES = 48; // every 30 minutes
    std::vector<double> alts(SAMPLES + 1);
    std::vector<double> hours(SAMPLES + 1);
    const double jd_midnight_utc = calculate_julian_date_utc(year, month, day, 0, 0, 0) - (utc_offset / 24.0);

    auto moon_alt_at = [&](double h_local) -> double {
        return calculate_moon_position(jd_midnight_utc + h_local / 24.0, loc).altitude;
    };

    double max_alt = -999.0;
    double max_alt_hour = 12.0;
    int max_idx = 0;

    for (int i = 0; i <= SAMPLES; ++i) {
        double h = i * (24.0 / SAMPLES);
        hours[i] = h;
        double alt = moon_alt_at(h);
        alts[i] = alt;

        if (alt > max_alt) {
            max_alt = alt;
            max_alt_hour = h;
            max_idx = i;
        }
    }

    // Parabolic vertex refinement for sub-minute lunar transit accuracy
    if (max_idx > 0 && max_idx < SAMPLES) {
        double y0 = alts[max_idx - 1];
        double y1 = alts[max_idx];
        double y2 = alts[max_idx + 1];
        double denom = y0 - 2.0 * y1 + y2;
        if (std::abs(denom) > 1e-9) {
            double delta = 0.5 * (y0 - y2) / denom;
            if (delta >= -1.0 && delta <= 1.0) {
                double step_h = 24.0 / SAMPLES;
                double refined_h = hours[max_idx] + delta * step_h;
                double refined_alt = moon_alt_at(refined_h);
                if (refined_alt >= max_alt) {
                    max_alt = refined_alt;
                    max_alt_hour = refined_h;
                }
            }
        }
    }

    lt.transit = make_timepoint(year, month, day, max_alt_hour, utc_offset);
    lt.transit_altitude = max_alt;

    const double MOON_HORIZON = -0.583; // Moon semi-diameter + refraction
    bool found_rise = false;
    bool found_set = false;

    auto refine_crossing = [&](double h_lo, double y_lo, double h_hi, double y_hi) -> double {
        double a = h_lo, b = h_hi, ya = y_lo, yb = y_hi;
        for (int iter = 0; iter < 6; ++iter) {
            double mid = 0.5 * (a + b);
            double ym = moon_alt_at(mid) - MOON_HORIZON;
            if ((ya <= 0.0 && ym <= 0.0) || (ya >= 0.0 && ym >= 0.0)) {
                a = mid;
                ya = ym;
            } else {
                b = mid;
                yb = ym;
            }
        }
        double dy = yb - ya;
        if (std::abs(dy) > 1e-9) {
            double frac = std::clamp(-ya / dy, 0.0, 1.0);
            return a + frac * (b - a);
        }
        return 0.5 * (a + b);
    };

    for (int i = 0; i < SAMPLES; ++i) {
        double y1 = alts[i] - MOON_HORIZON;
        double y2 = alts[i + 1] - MOON_HORIZON;

        if (y1 * y2 <= 0.0 && (std::abs(y1) > 1e-9 || std::abs(y2) > 1e-9)) {
            double cross_hour = refine_crossing(hours[i], y1, hours[i + 1], y2);

            if (y1 < 0.0 && y2 >= 0.0 && !found_rise) {
                lt.moonrise = make_timepoint(year, month, day, cross_hour, utc_offset);
                found_rise = true;
            } else if (y1 >= 0.0 && y2 < 0.0 && !found_set) {
                lt.moonset = make_timepoint(year, month, day, cross_hour, utc_offset);
                found_set = true;
            }
        }
    }

    if (!found_rise) lt.moonrise.valid = false;
    if (!found_set) lt.moonset.valid = false;

    if (!found_rise && !found_set) {
        if (alts[0] > MOON_HORIZON) {
            lt.always_up = true;
        } else {
            lt.always_down = true;
        }
    }

    return lt;
}

std::vector<TrajectoryPoint> LandscapeEngine::calculate_sun_trajectory(
    int year, int month, int day, double utc_offset, const Coordinates& loc, int step_minutes
) {
    std::vector<TrajectoryPoint> points;
    int total_minutes = 24 * 60;

    for (int m = 0; m < total_minutes; m += step_minutes) {
        int h = m / 60;
        int min = m % 60;
        double jd = calculate_julian_date_utc(year, month, day, h, min, 0) - (utc_offset / 24.0);
        CelestialPosition pos = calculate_sun_position(jd, loc);

        TrajectoryPoint pt;
        pt.hour = h;
        pt.minute = min;
        pt.azimuth = pos.azimuth;
        pt.altitude = pos.altitude;
        pt.is_above_horizon = pos.is_above_horizon;
        points.push_back(pt);
    }
    return points;
}

std::vector<TrajectoryPoint> LandscapeEngine::calculate_moon_trajectory(
    int year, int month, int day, double utc_offset, const Coordinates& loc, int step_minutes
) {
    std::vector<TrajectoryPoint> points;
    int total_minutes = 24 * 60;

    for (int m = 0; m < total_minutes; m += step_minutes) {
        int h = m / 60;
        int min = m % 60;
        double jd = calculate_julian_date_utc(year, month, day, h, min, 0) - (utc_offset / 24.0);
        CelestialPosition pos = calculate_moon_position(jd, loc);

        TrajectoryPoint pt;
        pt.hour = h;
        pt.minute = min;
        pt.azimuth = pos.azimuth;
        pt.altitude = pos.altitude;
        pt.is_above_horizon = pos.is_above_horizon;
        points.push_back(pt);
    }
    return points;
}

EphemerisResult LandscapeEngine::calculate_ephemeris(const DateTime& dt, const Coordinates& loc) {
    EphemerisResult res;
    res.local_time = dt;
    res.location = loc;

    double jd = calculate_julian_date(dt);

    res.sun_position = calculate_sun_position(jd, loc);
    res.solar_times = calculate_solar_times(dt.year, dt.month, dt.day, dt.utc_offset_hours, loc);
    res.sun_trajectory = calculate_sun_trajectory(dt.year, dt.month, dt.day, dt.utc_offset_hours, loc, 15);

    res.moon_position = calculate_moon_position(jd, loc);
    res.moon_phase = calculate_moon_phase(jd);
    res.lunar_times = calculate_lunar_times(dt.year, dt.month, dt.day, dt.utc_offset_hours, loc);
    res.moon_trajectory = calculate_moon_trajectory(dt.year, dt.month, dt.day, dt.utc_offset_hours, loc, 15);

    // Photographic guidance
    double alt = res.sun_position.altitude;
    if (alt >= -4.0 && alt <= 6.0) {
        res.photography_tip = "✨ Prime Golden Hour: Warm directional amber light with long cinematic shadows. Ideal for landscape panoramas and rim-lit subjects.";
    } else if (alt >= -6.0 && alt < -4.0) {
        res.photography_tip = "🌌 Magic Blue Hour: Deep saturated cobalt skies and calm diffuse illumination. Perfect for cityscapes, coastal water reflections, and architecture.";
    } else if (alt > 6.0 && alt < 20.0) {
        res.photography_tip = "☀️ Low Sun: Warm tones and gentle contrast before midday harshness.";
    } else if (alt >= 20.0) {
        res.photography_tip = "☀️ Overhead Sun: High contrast with stark shadows. Use polarizing or ND filters for water and foliage.";
    } else if (res.moon_position.is_above_horizon && res.moon_phase.illumination_fraction > 0.7) {
        res.photography_tip = "🌕 Bright Moonlit Night: Moon illuminates landscape terrain for long-exposure night photography without needing artificial fill light.";
    } else {
        res.photography_tip = "✨ Dark Sky: Moon below horizon or dark phase. Optimal window for Milky Way, astrophotography, and star trails.";
    }

    return res;
}

double LandscapeEngine::calculate_magnetic_declination(
    double latitude_deg,
    double longitude_deg,
    double decimal_year,
    double altitude_km
) {
    if (!std::isfinite(latitude_deg) || !std::isfinite(longitude_deg) ||
        !std::isfinite(decimal_year) || !std::isfinite(altitude_km)) {
        return 0.0;
    }

    // Official NOAA/BGS World Magnetic Model WMM-2025 (public domain, epoch 2025.0)
    // Columns: {n, m, g_nm (nT), h_nm (nT), dg_nm (nT/yr), dh_nm (nT/yr)}
    struct WmmCoeff {
        int n;
        int m;
        double g;
        double h;
        double dg;
        double dh;
    };

    static constexpr int MAX_DEG = 12;
    static constexpr WmmCoeff COEFFS[] = {
        {1,  0, -29351.8,     0.0,  12.0,   0.0},
        {1,  1,  -1410.8,  4545.4,   9.7, -21.5},
        {2,  0,  -2556.6,     0.0, -11.6,   0.0},
        {2,  1,   2951.1, -3133.6,  -5.2, -27.7},
        {2,  2,   1649.3,  -815.1,  -8.0, -12.1},
        {3,  0,   1361.0,     0.0,  -1.3,   0.0},
        {3,  1,  -2404.1,   -56.6,  -4.2,   4.0},
        {3,  2,   1243.8,   237.5,   0.4,  -0.3},
        {3,  3,    453.6,  -549.5, -15.6,  -4.1},
        {4,  0,    895.0,     0.0,  -1.6,   0.0},
        {4,  1,    799.5,   278.6,  -2.4,  -1.1},
        {4,  2,     55.7,  -133.9,  -6.0,   4.1},
        {4,  3,   -281.1,   212.0,   5.6,   1.6},
        {4,  4,     12.1,  -375.6,  -7.0,  -4.4},
        {5,  0,   -233.2,     0.0,   0.6,   0.0},
        {5,  1,    368.9,    45.4,   1.4,  -0.5},
        {5,  2,    187.2,   220.2,   0.0,   2.2},
        {5,  3,   -138.7,  -122.9,   0.6,   0.4},
        {5,  4,   -142.0,    43.0,   2.2,   1.7},
        {5,  5,     20.9,   106.1,   0.9,   1.9},
        {6,  0,     64.4,     0.0,  -0.2,   0.0},
        {6,  1,     63.8,   -18.4,  -0.4,   0.3},
        {6,  2,     76.9,    16.8,   0.9,  -1.6},
        {6,  3,   -115.7,    48.8,   1.2,  -0.4},
        {6,  4,    -40.9,   -59.8,  -0.9,   0.9},
        {6,  5,     14.9,    10.9,   0.3,   0.7},
        {6,  6,    -60.7,    72.7,   0.9,   0.9},
        {7,  0,     79.5,     0.0,   0.0,   0.0},
        {7,  1,    -77.0,   -48.9,  -0.1,   0.6},
        {7,  2,     -8.8,   -14.4,  -0.1,   0.5},
        {7,  3,     59.3,    -1.0,   0.5,  -0.8},
        {7,  4,     15.8,    23.4,  -0.1,   0.0},
        {7,  5,      2.5,    -7.4,  -0.8,  -1.0},
        {7,  6,    -11.1,   -25.1,  -0.8,   0.6},
        {7,  7,     14.2,    -2.3,   0.8,  -0.2},
        {8,  0,     23.2,     0.0,  -0.1,   0.0},
        {8,  1,     10.8,     7.1,   0.2,  -0.2},
        {8,  2,    -17.5,   -12.6,   0.0,   0.5},
        {8,  3,      2.0,    11.4,   0.5,  -0.4},
        {8,  4,    -21.7,    -9.7,  -0.1,   0.4},
        {8,  5,     16.9,    12.7,   0.3,  -0.5},
        {8,  6,     15.0,     0.7,   0.2,  -0.6},
        {8,  7,    -16.8,    -5.2,   0.0,   0.3},
        {8,  8,      0.9,     3.9,   0.2,   0.2},
        {9,  0,      4.6,     0.0,   0.0,   0.0},
        {9,  1,      7.8,   -24.8,  -0.1,  -0.3},
        {9,  2,      3.0,    12.2,   0.1,   0.3},
        {9,  3,     -0.2,     8.3,   0.3,  -0.3},
        {9,  4,     -2.5,    -3.3,  -0.3,   0.3},
        {9,  5,    -13.1,    -5.2,   0.0,   0.2},
        {9,  6,      2.4,     7.2,   0.3,  -0.1},
        {9,  7,      8.6,    -0.6,  -0.1,  -0.2},
        {9,  8,     -8.7,     0.8,   0.1,   0.4},
        {9,  9,    -12.9,    10.0,  -0.1,   0.1},
        {10, 0,     -1.3,     0.0,   0.1,   0.0},
        {10, 1,     -6.4,     3.3,   0.0,   0.0},
        {10, 2,      0.2,     0.0,   0.1,   0.0},
        {10, 3,      2.0,     2.4,   0.1,  -0.2},
        {10, 4,     -1.0,     5.3,   0.0,   0.1},
        {10, 5,     -0.6,    -9.1,  -0.3,  -0.1},
        {10, 6,     -0.9,     0.4,   0.0,   0.1},
        {10, 7,      1.5,    -4.2,  -0.1,   0.0},
        {10, 8,      0.9,    -3.8,  -0.1,  -0.1},
        {10, 9,     -2.7,     0.9,   0.0,   0.2},
        {10, 10,    -3.9,    -9.1,   0.0,   0.0},
        {11, 0,      2.9,     0.0,   0.0,   0.0},
        {11, 1,     -1.5,     0.0,   0.0,   0.0},
        {11, 2,     -2.5,     2.9,   0.0,   0.1},
        {11, 3,      2.4,    -0.6,   0.0,   0.0},
        {11, 4,     -0.6,     0.2,   0.0,   0.1},
        {11, 5,     -0.1,     0.5,  -0.1,   0.0},
        {11, 6,     -0.6,    -0.3,   0.0,   0.0},
        {11, 7,     -0.1,    -1.2,   0.0,   0.1},
        {11, 8,      1.1,    -1.7,  -0.1,   0.0},
        {11, 9,     -1.0,    -2.9,   0.1,   0.0},
        {11, 10,    -0.2,    -1.8,  -0.1,   0.0},
        {11, 11,     2.6,    -2.3,  -0.1,   0.0},
        {12, 0,     -2.0,     0.0,   0.0,   0.0},
        {12, 1,     -0.2,    -1.3,   0.0,   0.0},
        {12, 2,      0.3,     0.7,   0.0,   0.0},
        {12, 3,      1.2,     1.0,   0.0,  -0.1},
        {12, 4,     -1.3,    -1.4,   0.0,   0.1},
        {12, 5,      0.6,     0.0,   0.0,   0.0},
        {12, 6,      0.6,     0.6,   0.1,   0.0},
        {12, 7,      0.5,    -0.1,   0.0,   0.0},
        {12, 8,     -0.1,     0.8,   0.0,   0.0},
        {12, 9,     -0.4,     0.1,   0.0,   0.0},
        {12, 10,    -0.2,    -1.0,  -0.1,   0.0},
        {12, 11,    -1.3,     0.1,   0.0,   0.0},
        {12, 12,    -0.7,     0.2,  -0.1,  -0.1},
    };

    double lat_clamped = std::clamp(latitude_deg, -89.99, 89.99);
    double dt = std::clamp(decimal_year - 2025.0, -5.0, 10.0);

    // WGS-84 ellipsoid parameters (km)
    static constexpr double A_WGS = 6378.137;
    static constexpr double F_WGS = 1.0 / 298.257223563;
    static constexpr double E2_WGS = F_WGS * (2.0 - F_WGS);
    static constexpr double A_REF = 6371.2;

    double phi = deg_to_rad(lat_clamped);
    double lam = deg_to_rad(longitude_deg);
    double sin_phi = std::sin(phi);
    double cos_phi = std::cos(phi);

    double rc = A_WGS / std::sqrt(1.0 - E2_WGS * sin_phi * sin_phi);
    double xp = (rc + altitude_km) * cos_phi;
    double zp = (rc * (1.0 - E2_WGS) + altitude_km) * sin_phi;
    double r = std::hypot(xp, zp);
    double sin_phi_gc = zp / r;
    double cos_phi_gc = xp / r;

    // Schmidt quasi-normalized associated Legendre functions P[n][m] and dP/d(phi_gc)
    double P[MAX_DEG + 1][MAX_DEG + 1] = {};
    double dP[MAX_DEG + 1][MAX_DEG + 1] = {};
    P[0][0] = 1.0;

    for (int n = 1; n <= MAX_DEG; ++n) {
        for (int m = 0; m <= n; ++m) {
            if (m == n) {
                P[n][m] = cos_phi_gc * P[n - 1][m - 1];
                dP[n][m] = cos_phi_gc * dP[n - 1][m - 1] - sin_phi_gc * P[n - 1][m - 1];
                if (n > 1) {
                    double s = std::sqrt((2.0 * n - 1.0) / (2.0 * n));
                    P[n][m] *= s;
                    dP[n][m] *= s;
                }
            } else if (m == n - 1) {
                double s = std::sqrt(2.0 * n - 1.0);
                P[n][m] = s * sin_phi_gc * P[n - 1][m];
                dP[n][m] = s * (sin_phi_gc * dP[n - 1][m] + cos_phi_gc * P[n - 1][m]);
            } else {
                double denom = static_cast<double>((n - m) * (n + m));
                double k1 = std::sqrt(((2.0 * n - 1.0) * (2.0 * n - 1.0)) / denom);
                double k2 = std::sqrt(static_cast<double>((n - 1 - m) * (n - 1 + m)) / denom);
                P[n][m] = k1 * sin_phi_gc * P[n - 1][m] - k2 * P[n - 2][m];
                dP[n][m] = k1 * (sin_phi_gc * dP[n - 1][m] + cos_phi_gc * P[n - 1][m]) - k2 * dP[n - 2][m];
            }
        }
    }

    double cos_m[MAX_DEG + 1];
    double sin_m[MAX_DEG + 1];
    cos_m[0] = 1.0;
    sin_m[0] = 0.0;
    if (MAX_DEG >= 1) {
        cos_m[1] = std::cos(lam);
        sin_m[1] = std::sin(lam);
        for (int m = 2; m <= MAX_DEG; ++m) {
            cos_m[m] = cos_m[m - 1] * cos_m[1] - sin_m[m - 1] * sin_m[1];
            sin_m[m] = sin_m[m - 1] * cos_m[1] + cos_m[m - 1] * sin_m[1];
        }
    }

    double ratio = A_REF / r;
    double rpow[MAX_DEG + 1];
    rpow[0] = ratio * ratio;
    for (int n = 1; n <= MAX_DEG; ++n) {
        rpow[n] = rpow[n - 1] * ratio; // (a_ref / r)^(n + 2)
    }

    double bx_gc = 0.0;
    double by_gc = 0.0;
    double bz_gc = 0.0;

    for (const auto& c : COEFFS) {
        double gnm = c.g + dt * c.dg;
        double hnm = c.h + dt * c.dh;
        double c_term = gnm * cos_m[c.m] + hnm * sin_m[c.m];
        double s_term = gnm * sin_m[c.m] - hnm * cos_m[c.m];
        double rp = rpow[c.n];

        bx_gc -= rp * c_term * dP[c.n][c.m];
        if (std::abs(cos_phi_gc) > 1e-10) {
            by_gc += rp * c.m * s_term * P[c.n][c.m] / cos_phi_gc;
        }
        bz_gc -= rp * (c.n + 1) * c_term * P[c.n][c.m];
    }

    // Rotate from geocentric to geodetic local tangent frame
    double psi = std::atan2(sin_phi_gc, cos_phi_gc) - phi;
    double bx = bx_gc * std::cos(psi) - bz_gc * std::sin(psi);
    double by = by_gc;

    return rad_to_deg(std::atan2(by, bx));
}

} // namespace landscape
