"""The Terrain faces' sky, as the watch works it out: Lib.Solar's Sun (the
NOAA equations), Lib.SunPath's frame, phases and next event, and Lib.Sky's
Moon, line for line. The previews draw from this, and the unit tests'
reference values are printed by it:

    python3 -I designs/terrain/sky.py

Angles are degrees, times Unix seconds, as in the barrel.
"""
import calendar
import math

RISE_SET = -0.833      # Lib.Solar.RISE_SET
LOW = 12.0             # under this the Sun goes orange
TWILIGHT = -6.0        # under this it is night
TILT = 23.44           # the Sun's furthest declination
MARGIN = 4.0           # degrees of sky past the year's widest sunrise

DAY, LOWSUN, GLOW, NIGHT = 0, 1, 2, 3


def norm360(d):
    return d - 360.0 * math.floor(d / 360.0)


def century(unix):
    return (unix / 86400.0 - 10957.5) / 36525.0


def position(t):
    """[declination, equation of time in minutes] at century t"""
    l0 = norm360(280.46646 + t * (36000.76983 + t * 0.0003032))
    m = norm360(357.52911 + t * (35999.05029 - 0.0001537 * t))
    e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
    mr = math.radians(m)
    c = (math.sin(mr) * (1.914602 - t * (0.004817 + 0.000014 * t)) + math.sin(2 * mr) * (0.019993 - 0.000101 * t)
         + math.sin(3 * mr) * 0.000289)
    omega = math.radians(125.04 - 1934.136 * t)
    lam = l0 + c - 0.00569 - 0.00478 * math.sin(omega)
    eps0 = 23.0 + (26.0 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60.0) / 60.0
    eps = math.radians(eps0 + 0.00256 * math.cos(omega))
    decl = math.degrees(math.asin(math.sin(eps) * math.sin(math.radians(lam))))
    y = math.tan(eps / 2) ** 2
    l0r = math.radians(l0)
    eot = 4.0 * math.degrees(y * math.sin(2 * l0r) - 2 * e * math.sin(mr) + 4 * e * y * math.sin(mr) * math.cos(2 * l0r)
                             - 0.5 * y * y * math.sin(4 * l0r) - 1.25 * e * e * math.sin(2 * mr))
    return decl, eot


def alt_az(lat, lon, unix):
    decl, eot = position(century(unix))
    minutes = (unix % 86400) / 60.0
    ha = math.radians(norm360((minutes + eot + 4.0 * lon) / 4.0) - 180.0)
    la, de = math.radians(lat), math.radians(decl)
    sin_el = max(-1.0, min(1.0, math.sin(la) * math.sin(de) + math.cos(la) * math.cos(de) * math.cos(ha)))
    az = math.degrees(math.atan2(math.sin(ha), math.cos(ha) * math.sin(la) - math.tan(de) * math.cos(la))) + 180.0
    return math.degrees(math.asin(sin_el)), norm360(az)


def crossing(lat, lon, utc_midnight, altitude, side):
    estimate = utc_midnight + 43200
    for _ in range(2):
        decl, eot = position(century(estimate))
        la, de = math.radians(lat), math.radians(decl)
        cos_h = (math.sin(math.radians(altitude)) - math.sin(la) * math.sin(de)) / (math.cos(la) * math.cos(de))
        if cos_h > 1.0 or cos_h < -1.0:
            return None
        h = math.degrees(math.acos(cos_h))
        noon = 720.0 - 4.0 * lon - eot
        estimate = utc_midnight + int((noon + side * 4.0 * h) * 60.0)
    return estimate


def crossings(lat, lon, day_start, altitude=RISE_SET):
    utc_midnight = ((day_start + int(lon * 240.0) + 43200) // 86400) * 86400
    return crossing(lat, lon, utc_midnight, altitude, -1.0), crossing(lat, lon, utc_midnight, altitude, 1.0)


# ---------------------------------------------------------------- Lib.SunPath

def top(lat):
    """The highest the Sun ever stands here: the top of the sky"""
    return min(90.0, 90.0 - abs(lat) + TILT)


def span(lat):
    """Half the width of the sky, in degrees of bearing either side of the
    Sun's noon: the year's widest sunrise and a margin; all the way round
    where the Sun can circle the sky."""
    c = math.sin(math.radians(TILT)) / max(math.cos(math.radians(lat)), 1e-6)
    if c >= 1.0:
        return 180.0
    return min(180.0, 180.0 - math.degrees(math.acos(c)) + MARGIN)


def faces_north(lat, lon, day_start):
    """The picture faces the Sun's noon: south where the Sun passes south of
    overhead today, north where it passes north. Outside the tropics that is
    always towards the equator; inside, it turns on the days the Sun is overhead."""
    return position(century(day_start + 43200))[0] > lat


def across(az, lat, north):
    """Where a bearing lies across the sky: -1 the left edge, 0 the Sun's
    noon, 1 the right. East is on the left facing south, on the right facing north."""
    rel = norm360(az - (0.0 if north else 180.0) + 180.0) - 180.0
    return rel / span(lat)


def phase(alt):
    return DAY if alt > LOW else LOWSUN if alt > RISE_SET else GLOW if alt > TWILIGHT else NIGHT


def next_event(lat, lon, unix, day_start):
    """(is a sunrise, its Unix time), or None where the Sun doesn't rise or set"""
    rise, sets = crossings(lat, lon, day_start)
    if rise is None or sets is None:
        return None
    if unix < rise:
        return True, rise
    if unix < sets:
        return False, sets
    tomorrow = crossings(lat, lon, day_start + 86400)[0]
    return None if tomorrow is None else (True, tomorrow)


def now(lat, lon, unix, day_start):
    """Everything the faces draw the Sun from"""
    alt, az = alt_az(lat, lon, unix)
    north = faces_north(lat, lon, day_start)
    return {"alt": alt, "az": az, "climbing": alt_az(lat, lon, unix + 120)[0] > alt, "phase": phase(alt), "north": north,
            "x": across(az, lat, north), "y": alt / top(lat), "next": next_event(lat, lon, unix, day_start)}


def path(lat, lon, start, end, n, north):
    """n + 1 points of the Sun's way from start to end: (unix, x, y)"""
    out = []
    for i in range(n + 1):
        t = start + (end - start) * i // n
        alt, az = alt_az(lat, lon, t)
        out.append((t, across(az, lat, north), alt / top(lat)))
    return out


# ---------------------------------------------------------------- Lib.Sky's Moon

def _orbit(n, i, w, a, e, m):
    s, c = lambda d: math.sin(math.radians(d)), lambda d: math.cos(math.radians(d))
    ea = m + math.degrees(e * s(m) * (1.0 + e * c(m)))
    for _ in range(4):
        ea = ea - (ea - math.degrees(e * s(ea)) - m) / (1.0 - e * c(ea))
    x, y = a * (c(ea) - e), a * math.sqrt(1.0 - e * e) * s(ea)
    v, r = math.degrees(math.atan2(y, x)), math.hypot(x, y)
    vw = v + w
    return r * (c(n) * c(vw) - s(n) * s(vw) * c(i)), r * (s(n) * c(vw) + c(n) * s(vw) * c(i)), r * s(vw) * s(i)


def _moon_ecliptic(unix):
    """The Moon's ecliptic longitude and latitude, the Sun's true longitude
    and the day number: Lib.Sky.moon's first half"""
    s, c = lambda d: math.sin(math.radians(d)), lambda d: math.cos(math.radians(d))
    d = unix / 86400.0 - 10956.0
    n, w, m = 125.1228 - 0.0529538083 * d, 318.0634 + 0.1643573223 * d, norm360(115.3654 + 13.0649929509 * d)
    p = _orbit(n, 5.1454, w, 60.2666, 0.054900, m)
    lo = norm360(math.degrees(math.atan2(p[1], p[0])))
    la = math.degrees(math.atan2(p[2], math.hypot(p[0], p[1])))
    ms = norm360(356.0470 + 0.9856002585 * d)
    ls = norm360(ms + 282.9404 + 4.70935e-5 * d)
    lm = norm360(m + w + n)
    dd, f = norm360(lm - ls), norm360(lm - n)
    lo += (-1.274 * s(m - 2 * dd) + 0.658 * s(2 * dd) - 0.186 * s(ms) - 0.059 * s(2 * m - 2 * dd) - 0.057 * s(m - 2 * dd + ms)
           + 0.053 * s(m + 2 * dd) + 0.046 * s(2 * dd - ms) + 0.041 * s(m - ms) - 0.035 * s(dd) - 0.031 * s(m + ms)
           - 0.015 * s(2 * f - 2 * dd) + 0.011 * s(m - 4 * dd))
    la += (-0.173 * s(f - 2 * dd) - 0.055 * s(m - f - 2 * dd) - 0.046 * s(m + f - 2 * dd) + 0.033 * s(f + 2 * dd)
           + 0.017 * s(2 * m + f))
    return lo, la, norm360(ls + 1.915 * s(ms) + 0.020 * s(2 * ms)), d


def moon_alt_az(lat, lon, unix):
    """The Moon's altitude and bearing: Lib.Sky.moon and Lib.Sky.altAz, less
    the parallax (the Moon is near enough to stand up to a degree lower)"""
    s, c = lambda d: math.sin(math.radians(d)), lambda d: math.cos(math.radians(d))
    lo, la, _, d = _moon_ecliptic(unix)
    x, y, z = c(lo) * c(la), s(lo) * c(la), s(la)
    ecl = 23.4393 - 3.563e-7 * d
    yq, zq = y * c(ecl) - z * s(ecl), y * s(ecl) + z * c(ecl)
    ra, dec = norm360(math.degrees(math.atan2(yq, x))), math.degrees(math.atan2(zq, math.hypot(x, yq)))
    lst = norm360(280.46061837 + 360.98564736629 * (unix / 86400.0 - 10957.5) + lon)
    h = math.radians(lst - ra)
    sin_alt = max(-1.0, min(1.0, s(dec) * s(lat) + c(dec) * c(lat) * math.cos(h)))
    alt = math.degrees(math.asin(sin_alt))
    az = norm360(math.degrees(math.atan2(math.sin(h), math.cos(h) * s(lat) - math.tan(math.radians(dec)) * c(lat))) + 180.0)
    return alt - 0.95 * c(alt), az


def moon_phase(unix):
    """The Moon's actual phase, 0 new, 0.25 first quarter, 0.5 full: how far
    round the sky it stands from the Sun, from where they both really are
    (Lib.MoonPath.phase)."""
    lo, _, sun, _ = _moon_ecliptic(unix)
    return norm360(lo - sun) / 360.0


# Lib.Moon.phaseAt's series: the Moon's largest longitude terms (Meeus table 47.A) less the Sun's
# equation of centre, each [elongation, Sun's anomaly, Moon's anomaly, argument of latitude, degrees]
_MOON_TERMS = ((0, 0, 1, 0, 6.288774), (2, 0, -1, 0, 1.274027), (2, 0, 0, 0, 0.658314), (0, 0, 2, 0, 0.213618),
               (0, 1, 0, 0, -2.099718), (0, 0, 0, 2, -0.114332), (2, 0, -2, 0, 0.058793), (2, -1, -1, 0, 0.057066),
               (2, 0, 1, 0, 0.053322), (2, -1, 0, 0, 0.045758), (0, 1, -1, 0, -0.040923), (1, 0, 0, 0, -0.034720),
               (0, 1, 1, 0, -0.030383), (0, 2, 0, 0, -0.019993))


def lib_moon_phase(unix):
    """Lib.Moon.phaseAt: the same phase from a short series, for the faces that take it from
    Lib.Moon rather than Lib.MoonPath (Field, Rings, Strata, Today, Night Sky); the US Naval
    Observatory's 2020 to 2035 phases within 9 minutes. The watch works it in floats from 2026,
    within 2 minutes of this"""
    d = (unix + 69) / 86400.0 - 10957.5
    e, m, n, f = (math.radians(norm360(a + r * d)) for a, r in (
        (297.8501921, 12.190749114), (357.5291092, 0.985600281), (134.9633964, 13.064992950), (93.2720950, 13.229350450)))
    lon = sum(k * math.sin(a * e + b * m + c * n + g * f) for a, b, c, g, k in _MOON_TERMS)
    return (e / (2 * math.pi) + lon / 360.0) % 1.0


def moon_lit(unix):
    """The share of the disc that is lit, 0 to 1"""
    return (1.0 - math.cos(2 * math.pi * moon_phase(unix))) / 2.0


def moon_tilt(lat, lon, unix):
    """Which way the lit limb points as you look at the Moon: degrees from
    straight up, clockwise (towards growing bearing). It points at the Sun,
    so the same number serves either hemisphere and any hour."""
    a1, z1 = moon_alt_az(lat, lon, unix)
    a2, z2 = alt_az(lat, lon, unix)
    a1, a2, dz = math.radians(a1), math.radians(a2), math.radians(z2 - z1)
    return math.degrees(math.atan2(math.cos(a2) * math.sin(dz), math.sin(a2) * math.cos(a1) - math.cos(a2) * math.sin(a1) * math.cos(dz)))


def unix(y, mo, d, h, mi, zone):
    """A local clock time in a zone of whole hours from UTC"""
    return calendar.timegm((y, mo, d, h, mi, 0)) - zone * 3600


def main():
    def clock(t, zone):
        t += zone * 3600
        return "%02d:%02d" % (t % 86400 // 3600, t % 3600 // 60)

    for name, lat, lon, zone, y, mo, d in (("39.1 N 77.6 W, 15 December", 39.1, -77.6, -5, 2026, 12, 15), ("39.1 N, 21 June", 39.1, -77.6, -5, 2026, 6, 21),
                                           ("33.9 S 18.4 E, 15 December", -33.9, 18.4, 2, 2026, 12, 15), ("1.3 N 103.8 E, 21 June", 1.3, 103.8, 8, 2026, 6, 21),
                                           ("1.3 N, 15 December", 1.3, 103.8, 8, 2026, 12, 15), ("69.6 N 19.0 E, 21 June", 69.6, 19.0, 1, 2026, 6, 21),
                                           ("69.6 N, 15 December", 69.6, 19.0, 1, 2026, 12, 15), ("69.6 N, 20 March", 69.6, 19.0, 1, 2026, 3, 20)):
        day = unix(y, mo, d, 0, 0, zone)
        rise, sets = crossings(lat, lon, day)
        print("%s  day %d  top %.2f  span %.2f  north %s  rise %s set %s" % (
            name, day, top(lat), span(lat), faces_north(lat, lon, day), rise and clock(rise, zone), sets and clock(sets, zone)))
        for h, mi in ((0, 30), (7, 25), (10, 37), (12, 0), (15, 20), (16, 40), (17, 5), (21, 5)):
            t = day + h * 3600 + mi * 60
            s = now(lat, lon, t, day)
            nx = s["next"]
            print("  %02d:%02d %d  alt %6.2f az %6.2f  x %+.3f y %+.3f  %s phase %d  next %s" % (
                h, mi, t, s["alt"], s["az"], s["x"], s["y"], "up" if s["climbing"] else "down", s["phase"],
                nx and ("rise " if nx[0] else "set ") + clock(nx[1], zone) + " %d" % nx[1]))
    day = unix(2026, 12, 15, 0, 0, -5)
    noon = min(range(day + 39600, day + 46800, 10), key=lambda t: -alt_az(39.1, -77.6, t)[0])
    print("solar noon at 39.1 N 77.6 W on 15 December: %d (%s)" % (noon, clock(noon, -5)))
    for dt in (-300, 300):
        print("  %+d s climbing %s" % (dt, now(39.1, -77.6, noon + dt, day)["climbing"]))
    t = unix(2026, 12, 15, 21, 5, -5)
    print("Moon at 21:05: alt %.1f az %.1f phase %.3f (Lib.Moon says %.3f) lit %.0f %% limb %.0f" % (
        *moon_alt_az(39.1, -77.6, t), moon_phase(t), lib_moon_phase(t), 100 * moon_lit(t), moon_tilt(39.1, -77.6, t)))
    # the almanac's phases for December 2026 (UTC): how near the actual phase comes, and the mean one
    for name, want, when in (("new 9th 00:52", 0.0, (2026, 12, 9, 0, 52)), ("first quarter 17th 05:43", 0.25, (2026, 12, 17, 5, 43)),
                             ("full 24th 01:28", 0.5, (2026, 12, 24, 1, 28)), ("last quarter 30th 18:59", 0.75, (2026, 12, 30, 18, 59))):
        t = calendar.timegm(when + (0,))
        off = lambda ph: ((ph - want + 0.5) % 1 - 0.5) * 29.53 * 24
        print("  %s: Lib.MoonPath %+.1f h, Lib.Moon %+.1f h" % (name, off(moon_phase(t)), off(lib_moon_phase(t))))


if __name__ == "__main__":
    main()
