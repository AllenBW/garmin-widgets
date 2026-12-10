import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// Map's tests: every state drawn on every look, the land made each way it
// can be, and the face's own arithmetic (Light, Scene, Sets) held to the
// values the preview prints (designs/preview_map.py --values). The sky's
// own tests are Ridge's (Lib.SunPath, Lib.MoonPath).

(:test)
module MapTest {

    const DEC15 = 1797310800;    // 39.1 N 77.6 W, 15 December 2026, 00:00 at UTC-5
    const JUN21 = 1781996400;    // Tromsø, 69.6 N 19.0 E, 21 June 2026, 00:00 at UTC+1
    const JUN21_HOME = 1782018000;   // 39.1 N 77.6 W, 21 June 2026, 00:00 at UTC-5 (summer time not kept)

    function screen() as Dc {
        var settings = System.getDeviceSettings();
        return (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
                as Graphics.BufferedBitmap).getDc();
    }

    function near(a as Numeric, b as Numeric, by as Numeric) as Boolean {
        return (a - b).abs() <= by;
    }

    // Two colours within `by` in every channel
    function like(a as Number, b as Number, by as Number) as Boolean {
        return near((a >> 16) & 0xFF, (b >> 16) & 0xFF, by) && near((a >> 8) & 0xFF, (b >> 8) & 0xFF, by) && near(a & 0xFF, b & 0xFF, by);
    }

    function hex(c as Number) as String {
        return "0x" + c.format("%06X");
    }

    // The palette's classes at `picks` against the preview's colours
    function check(palette as Array<Number>, picks as Array<Number>, want as Array<Number>, what as String) as Void {
        for (var i = 0; i < picks.size(); i++) {
            var got = palette[picks[i]];
            Test.assertMessage(like(got, want[i], 1), what + ": class " + picks[i] + " is " + hex(got) + ", the preview's " + hex(want[i]));
        }
    }

    function sun(now as Number, day as Number) as Lib.SunNow {
        return Lib.SunPath.at(39.1, -77.6, now, day);
    }
}

// Every state on every look: day, low Sun, the afterglow, night with the
// Moon up and down, no location, the midnight Sun, and standby of day,
// night and nowhere
(:test)
function testMapDrawsEveryState(logger as Logger) as Boolean {
    var dc = MapTest.screen();
    var view = new MapView();
    view.onLayout(dc);
    var d = MapTest.DEC15;
    var j = MapTest.JUN21;
    // now, the day's start, zone, latitude, longitude, located, awake
    var states = [
        [d + 38220, d, -18000, 39.1, -77.6, 1, 1],     // 10:37, the sample
        [d + 56400, d, -18000, 39.1, -77.6, 1, 1],     // 15:40, the Sun low
        [d + 61500, d, -18000, 39.1, -77.6, 1, 1],     // 17:05, the afterglow
        [d + 75900, d, -18000, 39.1, -77.6, 1, 1],     // 21:05, the Moon up
        [d + 10800, d, -18000, 39.1, -77.6, 1, 1],     // 03:00, the Moon down
        [d + 38220, d, -18000, 39.1, -77.6, 0, 1],     // no location
        [j + 83400, j, 3600, 69.6, 19.0, 1, 1],        // Tromsø, 23:10 in June: the midnight Sun
        [d + 38220, d, -18000, 39.1, -77.6, 1, 0],     // standby by day
        [d + 75900, d, -18000, 39.1, -77.6, 1, 0],     // standby at night
        [d + 38220, d, -18000, 39.1, -77.6, 0, 0]      // standby, no location
    ] as Array<Array<Numeric> >;
    // look, set, day
    var looks = [[Lib.Look.YOURS, 0, 0], [Lib.Look.YOURS, 1, 0], [Lib.Look.YOURS, 2, 0], [Lib.Look.YOURS, 3, 0],
                 [Lib.Look.BRIGHT, 0, 0], [Lib.Look.BRIGHT_BLUE, 0, 0], [Lib.Look.BRIGHT_GREEN, 0, 0], [Lib.Look.LOW, 0, 0],
                 [Lib.Look.DAILY, 0, 0], [Lib.Look.DAILY, 0, 1], [Lib.Look.DAILY, 0, 2], [Lib.Look.DAILY, 0, 3]] as Array<Array<Number> >;
    // a start's first frame is the land and the time: the sky from the next
    view.setMoment(d + 38220, d, -18000, 39.1, -77.6, true, true);
    view.onUpdate(dc);
    Test.assertMessage(view.sun == null && view.light == null && view.landLit(), "a start's first frame: the land unlit, no sky yet");
    var worst = 0;
    for (var l = 0; l < looks.size(); l++) {
        view.setLook(looks[l][0], looks[l][1], looks[l][2]);
        for (var i = 0; i < states.size(); i++) {
            var s = states[i];
            view.setAwake(s[6] == 1);
            view.setMoment(s[0] as Number, s[1] as Number, s[2] as Number, (s[3] as Float).toFloat(), (s[4] as Float).toFloat(), s[5] == 1, l % 2 == 0);
            var started = System.getTimer();
            view.onUpdate(dc);
            var took = System.getTimer() - started;
            worst = (took > worst) ? took : worst;
            Test.assertMessage(view.landLit(), "state " + i + ": the land took its palette");
            Test.assertMessage((view.sun != null) == (s[5] == 1), "state " + i + ": a Sun only where the place is known");
            Test.assertMessage(view.standby == (s[6] == 0), "state " + i + ": standby");
            Test.assertMessage((view.light == null) == (view.standby || s[5] == 0 || i == 4), "state " + i + ": lit by the Sun or the Moon, or not at all");
            if (l == 0) {
                var sun = view.sun;
                var moon = view.moon;
                var light = view.light;
                if (i == 0) {
                    Test.assertMessage(view.hour == 10 && view.minute == 37, "10:37");
                    Test.assertMessage(light != null && MapTest.near(light[0] as Float, 157.67, 0.1) && (light[1] as Float) == 1.0 && (light[2] as Number) == 0xD89533,
                                       "10:37: amber light from 158 degrees, at full strength");
                } else if (i == 2) {
                    Test.assertMessage(sun != null && sun.phase == Lib.SunPath.GLOW, "17:05 is the afterglow");
                    Test.assertMessage(light != null && MapTest.near(light[1] as Float, 0.3501, 0.002) && (light[2] as Number) == Light.scale(0xFF6028, Light.LIGHT),
                                       "the afterglow lights the land red-orange, a third as strong");
                } else if (i == 3) {
                    Test.assertMessage(moon != null && MapTest.near(moon.alt, 20.13, 0.3) && MapTest.near(moon.az, 242.88, 0.3), "21:05: the Moon 20 up in the west-south-west");
                    Test.assertMessage(light != null && MapTest.near(light[0] as Float, 242.88, 0.3) && MapTest.near(light[1] as Float, 0.3235, 0.003)
                                       && (light[2] as Number) == 0x7F92B5 && MapTest.near(light[3] as Float, 0.6927, 0.002),
                                       "and it lights the land blue-grey, as strong as it is lit");
                } else if (i == 4) {
                    Test.assertMessage(moon != null && moon.alt < 0.0, "03:00: the Moon is down, the land dim");
                } else if (i == 6) {
                    Test.assertMessage(sun != null && sun.next == null && sun.alt > 0.0, "the midnight Sun is up and has no label");
                } else if (i == 8) {
                    Test.assertMessage(moon == null, "no Moon is worked out in standby");
                }
            }
        }
    }
    logger.debug("the slowest update of " + (looks.size() * states.size()) + " states: " + worst + " ms");

    // the updates by kind, on a fresh view
    view.release();
    view = new MapView();
    view.onLayout(dc);
    view.setLook(Lib.Look.YOURS, 0, 0);
    view.setAwake(true);
    view.setMoment(d + 75900, d, -18000, 39.1, -77.6, true, true);
    var started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("the first, at night (the land made and unlit, the time): " + (System.getTimer() - started) + " ms");
    started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("the second (the sky and the Moon, the palette): " + (System.getTimer() - started) + " ms");
    started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("nothing new: " + (System.getTimer() - started) + " ms");
    view.setMoment(d + 75960, d, -18000, 39.1, -77.6, true, true);
    started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("a new minute (the sky and the Moon, the palette): " + (System.getTimer() - started) + " ms");
    view.setAwake(false);
    started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("into standby: " + (System.getTimer() - started) + " ms");
    view.release();
    var stats = System.getSystemStats();
    logger.debug("memory: " + stats.usedMemory + " of " + stats.totalMemory + " bytes used");
    return true;
}

// The land made each way: from the picture, drawn into a bitmap of the
// picture's own colours, and not at all (a pool with no room)
(:test)
function testMapLandFallback(logger as Logger) as Boolean {
    var dc = MapTest.screen();
    var view = new MapView();
    view.onLayout(dc);
    view.setLook(Lib.Look.YOURS, 0, 0);
    view.setAwake(true);
    view.setMoment(MapTest.DEC15 + 38220, MapTest.DEC15, -18000, 39.1, -77.6, true, true);
    view.onUpdate(dc);
    logger.debug("the land: " + view.landHow());
    Test.assertMessage(view.landHow() == Relief.FROM_PICTURE && view.landLit(), "made from the picture, with its palette, and relit");
    view.useLand(Relief.DRAWN_IN);
    view.onUpdate(dc);
    Test.assertMessage(view.landHow() == Relief.DRAWN_IN && view.landLit(), "drawn in, and relit");
    view.setAwake(false);
    view.onUpdate(dc);
    Test.assertMessage(view.landLit(), "and its standby palette");
    view.setAwake(true);
    view.useLand(Relief.NONE);
    view.onUpdate(dc);
    Test.assertMessage(view.landHow() == Relief.NONE && !view.landLit(), "no room: no land, and the face still draws");
    view.setMoment(MapTest.DEC15 + 38280, MapTest.DEC15, -18000, 39.1, -77.6, true, true);
    view.onUpdate(dc);
    Test.assertMessage(view.landHow() == Relief.NONE, "tried again at the next minute");
    view.useLand(Relief.FROM_PICTURE);
    view.onUpdate(dc);
    Test.assertMessage(view.landHow() == Relief.FROM_PICTURE && view.landLit(), "and made when there is room");
    view.release();
    for (var i = 0; i < Land.COLOURS; i++) {
        for (var k = 0; k < i; k += 17) {
            Test.assertMessage(Light.canon(i) != Light.canon(k), "the picture's own colours are all different");
        }
    }
    Test.assertMessage(Light.canon(0) == 0 && Light.canon(1) == 0x301020 && Light.canon(240) == 0x10D0E0, "the generator's colours");
    return true;
}

// The palette: each class's colour in a light, against the preview's
(:test)
function testMapPalette(logger as Logger) as Boolean {
    var p = new Array<Number>[Land.COLOURS];
    var ink = Land.SETS[0][Sets.INK];
    var picks = [0, 1, 5, 6, 7, 13, 118, 122, 126, 61, 65, 225, 233] as Array<Number>;
    var amber = Light.scale(Scene.AMBER, Light.LIGHT);
    Test.assertMessage(amber == 0xD89533, "the land's light is the Sun's amber at 0.85");
    Light.palette(p, [180.0, 1.0, amber], ink);
    MapTest.check(p, picks, [0x000000, 0x010100, 0x080603, 0x150F08, 0x120C06, 0x000000, 0xF1A745, 0xF1A745, 0x30210D, 0x23190D, 0x261A0E,
                             0x150F08, 0xF1A745] as Array<Number>, "the light from the south");
    Light.palette(p, [90.0, 1.0, amber], ink);
    MapTest.check(p, picks, [0x000000, 0x070502, 0x23190D, 0x553C20, 0x48331B, 0x000000, 0x553C20, 0x150E08, 0x000000, 0x65461D, 0xF1A745,
                             0x553C20, 0x553C20] as Array<Number>, "the light from the east");
    Light.palette(p, [242.88, 0.3235, 0x7F92B5, 0.6927], ink);
    MapTest.check(p, picks, [0x000000, 0x040404, 0x161516, 0x343335, 0x2C2B2D, 0x000000, 0x4E4E55, 0x1C1C1E, 0x000000, 0x141415, 0x161516,
                             0x343335, 0x4E4E55] as Array<Number>, "the 21:05 Moon, its cast on the ink");
    Test.assertMessage(Light.mix(0xD69652, Light.MOONLIGHT, 0.6927) == 0xA9A5AD, "Topo's ink under that Moon");
    Light.palette(p, null, ink);
    MapTest.check(p, picks, [0x000000, 0x070502, 0x23190D, 0x553C20, 0x48331B, 0x000000, 0x553C20, 0x150E08, 0x000000, 0x23190D, 0x261A0E,
                             0x553C20, 0x553C20] as Array<Number>, "unlit");
    Light.standby(p, ink);
    MapTest.check(p, [0, 6, 118, 224, 225, 240] as Array<Number>, [0, 0, 0, 0, 0x805A31, 0x805A31] as Array<Number>, "standby");

    // Tanaka's rule: a slope facing the light is the brightest, one facing away the darkest
    Light.palette(p, [90.0, 1.0, amber], ink);
    var core = Land.LEVELS;              // an aspect's class for the index contour's middle
    var east = p[1 + 4 * Land.PER + core];
    var west = p[1 + 12 * Land.PER + core];
    var north = p[1 + 0 * Land.PER + core];
    Test.assertMessage(((east >> 8) & 0xFF) > ((north >> 8) & 0xFF) && ((north >> 8) & 0xFF) > ((west >> 8) & 0xFF), "east lit, north half, west in shade");
    // and its index contour wider: the bands further out lit only facing it
    Test.assertMessage(p[1 + 4 * Land.PER + core + 6] != 0 && p[1 + 12 * Land.PER + core + 6] == 0, "1.5 px out: lit facing the light, black facing away");
    // the Moon's light is the Moon's colour on the lit side, the set's ink on the other
    Light.palette(p, [0.0, 1.0, 0x0000FF], 0xFF0000);
    Test.assertMessage((p[1 + core] & 0xFF) > 0 && (p[1 + 8 * Land.PER + core] & 0xFF) == 0 && ((p[1 + 8 * Land.PER + core] >> 16) & 0xFF) > 0,
                       "lit side in the light's colour, shade in the ink's");
    return true;
}

// What lights the land: the Sun to -6 degrees, then the Moon, then nothing
(:test)
function testMapLight(logger as Logger) as Boolean {
    var d = MapTest.DEC15;
    var day = Light.of(MapTest.sun(d + 38220, d), null);
    Test.assertMessage(day != null && MapTest.near(day[0] as Float, 157.67, 0.1) && (day[1] as Float) == 1.0, "10:37: the Sun, at full strength");
    var low = MapTest.sun(d + 56400, d);
    var lit = Light.of(low, null);
    Test.assertMessage(lit != null && MapTest.near(lit[1] as Float, 0.25 + 0.75 * (low.alt + 6.0) / 18.0, 0.001)
                       && (lit[2] as Number) == Light.scale(Scene.sunColour(low.alt), Light.LIGHT), "15:40: weaker, and orange");
    var night = MapTest.sun(d + 75900, d);
    var moon = Lib.MoonPath.at(39.1, -77.6, d + 75900);
    lit = Light.of(night, moon);
    Test.assertMessage(lit != null && MapTest.near(lit[1] as Float, 0.15 + 0.45 * moon.lit, 0.0001) && (lit[2] as Number) == Light.scale(Light.MOONLIGHT, Light.LIGHT),
                       "21:05: the Moon, by how much is lit");
    var gone = Lib.MoonPath.at(39.1, -77.6, d + 10800);
    Test.assertMessage(Light.of(MapTest.sun(d + 10800, d), gone) == null, "03:00: no Moon up, no light");
    Test.assertMessage(Light.of(null, null) == null, "nowhere known, no light");
    Test.assertMessage(Light.scale(0xFF6028, 0.5) == 0x7F3014 && Light.scale(0x808080, 4.0) == 0xFFFFFF, "a colour dimmed, and never past white");
    return true;
}

// Where things go: the Sun's place in its band, the chevron, the Moon's
// place, the Sun's colour, the Moon's shape, the clock, the label
(:test)
function testMapScene(logger as Logger) as Boolean {
    var d = MapTest.DEC15;
    var s = MapTest.sun(d + 38220, d);
    var r = Scene.bandR(s.alt, 39.1);
    var x = Scene.onMapX(r, s.az);
    var y = Scene.onMapY(r, s.az);
    logger.debug("10:37 the Sun " + r + " out, at " + x + ", " + y);
    Test.assertMessage(MapTest.near(r, 0.4505, 0.0005) && MapTest.near(x, 0.6712, 0.001) && MapTest.near(y, 0.9168, 0.001),
                       "10:37: low in the south-south-east, near the rim");
    var later = Lib.Solar.altAz(39.1, -77.6, d + 38220 + 120)[1];
    var turn = Scene.chevronAz(s.az, later);
    Test.assertMessage(MapTest.near(Scene.onMapX(r, turn), 0.7241, 0.001) && MapTest.near(Scene.onMapY(r, turn), 0.8909, 0.001),
                       "the chevron behind it on its way round");
    Test.assertMessage(Scene.chevronAz(10.0, 12.0) == 2.5 && Scene.chevronAz(10.0, 8.0) == 17.5 && Scene.chevronAz(359.0, 1.0) == 351.5,
                       "behind it either way round, and across north");
    // the band: on the bezel at the horizon, BAND in at the year's highest noon, whatever the latitude
    Test.assertMessage(MapTest.near(Scene.bandR(0.0, 39.1), 0.476, 0.0001) && MapTest.near(Scene.bandR(-3.0, 39.1), 0.476, 0.0001)
                       && MapTest.near(Scene.bandR(74.34, 39.1), 0.398, 0.0002) && MapTest.near(Scene.bandR(90.0, 39.1), 0.398, 0.0001),
                       "the band runs from the bezel to 0.398");
    Test.assertMessage(MapTest.near(Scene.bandR(20.0, 39.1), 0.4550, 0.0002) && MapTest.near(Scene.bandR(20.0, 69.6), 0.4404, 0.0002)
                       && MapTest.near(Scene.bandR(20.0, 0.0), 0.4587, 0.0002), "20 degrees is further in where the Sun stands lower");
    s = Lib.SunPath.at(39.1, -77.6, MapTest.JUN21_HOME + 47400, MapTest.JUN21_HOME);
    Test.assertMessage(MapTest.near(Scene.bandR(s.alt, 39.1), 0.4024, 0.0005), "June noon: nearly at the band's inner edge");
    Test.assertMessage(MapTest.near(Scene.onMapX(0.4, 0.0), 0.5, 0.0001) && MapTest.near(Scene.onMapY(0.4, 0.0), 0.1, 0.0001)
                       && MapTest.near(Scene.onMapX(0.4, 90.0), 0.9, 0.0001) && MapTest.near(Scene.onMapY(0.4, 180.0), 0.9, 0.0001),
                       "north up, east right");
    var m = Lib.MoonPath.at(39.1, -77.6, d + 75900);
    r = Scene.bandR(m.alt, 39.1);
    Test.assertMessage(MapTest.near(Scene.onMapX(r, m.az), 0.0951, 0.002) && MapTest.near(Scene.onMapY(r, m.az), 0.7074, 0.002), "21:05: the Moon low on the left");

    Test.assertMessage(Scene.sunColour(30.0) == 0xFFB03C && Scene.sunColour(0.0) == 0xFF6028 && Scene.sunColour(6.0) == 0xFF8828,
                       "amber by day, red-orange on the horizon");
    var lit = Scene.moon(0.0, 0.0, 100.0, 0.25, 0.0);
    Test.assertMessage(lit != null && lit.size() == 2 * (Scene.MOON_STEPS + 1), "the Moon's polygon");
    if (lit != null) {
        Test.assertMessage(MapTest.near(lit[6][0], 0.0, 0.1) && MapTest.near(lit[6][1], -100.0, 0.1), "first quarter, limb up: its middle straight up");
    }
    Test.assertMessage(Scene.moon(0.0, 0.0, 100.0, 0.01, 0.0) == null, "a new Moon is only its rim");
    Test.assertMessage(Scene.clock(38220, true).equals("10:37") && Scene.clock(57900, false).equals("4:05") && Scene.clock(300, false).equals("12:05"), "the clock");
    // the label in its contour: below the time, inside the Sun's band (0.77
    // down, its break cut for the sun icon and the count; 0.68 while it was
    // cut for the count in words, too long for a contour lower down)
    Test.assertMessage(Land.LABEL_Y > 0.62 && Land.LABEL_Y < 0.85 && Land.LABEL_ANGLE.abs() < 45.0, "the label near the bottom, reading across");
    return true;
}

// One clearing for every minute: the widest time fits inside it, 24 and 12 hour
(:test)
function testMapClearing(logger as Logger) as Boolean {
    var dc = MapTest.screen();
    var w = dc.getWidth();
    var font = WatchUi.loadResource(Rez.Fonts.Time) as WatchUi.FontResource;
    var widest = 0;
    var which = "";
    for (var clock = 0; clock < 2; clock++) {
        for (var t = 0; t < 86400; t += 60) {
            var text = Scene.clock(t, clock == 0);
            var wide = dc.getTextWidthInPixels(text, font);
            if (wide > widest) {
                widest = wide;
                which = text;
            }
        }
    }
    var tall = Graphics.getFontHeight(font);
    logger.debug("the widest time " + which + ": " + widest + " px of " + (2 * Land.CLEAR_W * w) + "; " + tall + " px tall of " + (2 * Land.CLEAR_H * w));
    Test.assertMessage(widest < 2 * Land.CLEAR_W * w && tall < 2 * Land.CLEAR_H * w, "the clearing holds every minute");
    Test.assertMessage(Land.TIME_Y + Land.CLEAR_H < Land.LABEL_Y - 0.05, "the label is clear of it");
    return true;
}

// The colour sets and what each look makes of them
(:test)
function testMapSets(logger as Logger) as Boolean {
    var sets = Sets.all();
    var names = Sets.names();
    Test.assertMessage(sets.size() == 4 + Extras.looks().size() && names.size() == sets.size(), "four sets of the face's own");
    Test.assertMessage(names[0].equals("TOPO") && names[3].equals("GRANITE"), "named");
    for (var i = 0; i < sets.size(); i++) {
        Test.assertMessage(sets[i].size() == 3, "ink, time, label");
        var yours = Sets.colours(Lib.Look.YOURS, i, 0, sets);
        Test.assertMessage(yours[Sets.INK] == sets[i][0] && yours[Sets.LABEL] == sets[i][2], "your look is the set chosen");
        Test.assertMessage(Sets.colours(Lib.Look.DAILY, 0, i, sets)[Sets.INK] == sets[i][0], "a new set each day");
    }
    Test.assertMessage(Sets.colours(Lib.Look.DAILY, 0, sets.size(), sets)[Sets.INK] == sets[0][0], "and round again");
    Test.assertMessage(Sets.colours(Lib.Look.YOURS, 99, 0, sets)[Sets.TIME] == sets[0][1], "a set that isn't there is the first");
    var bright = Sets.colours(Lib.Look.BRIGHT, 0, 0, sets);
    Test.assertMessage(bright[Sets.INK] == Lib.Look.BLAZE && bright[Sets.TIME] == 0xFFFFFF && bright[Sets.LABEL] == 0xFFFFFF, "high visibility: white over orange");
    Test.assertMessage(Sets.colours(Lib.Look.BRIGHT_BLUE, 0, 0, sets)[Sets.INK] == Lib.Look.ARC
                       && Sets.colours(Lib.Look.BRIGHT_GREEN, 0, 0, sets)[Sets.INK] == Lib.Look.VOLT, "or blue, or green");
    var low = Sets.colours(Lib.Look.LOW, 0, 0, sets);
    Test.assertMessage(low[Sets.TIME] == Lib.Look.CREAM && low[Sets.INK] == Light.scale(Lib.Look.GLOW, 0.80), "low light: warm cream");
    return true;
}

// Turning on (designs/terrain/STARTUP.md): the land and the time on the
// first frame (made and unlit at a start, as last lit awake at a wake), the
// sky and its light on the second, settled there; a start and a wake alike.
// Each frame's ms, with and without a place.
(:test)
function testMapTurningOn(logger as Logger) as Boolean {
    var dc = MapTest.screen();
    var d = MapTest.DEC15;
    for (var located = 1; located >= 0; located--) {
        var view = new MapView();
        view.onLayout(dc);
        view.setLook(Lib.Look.YOURS, 0, 0);
        view.setAwake(true);
        view.setMoment(d + 38220, d, -18000, 39.1, -77.6, located == 1, true);
        var where = (located == 1) ? "at 39.1 N" : "nowhere known";
        for (var pass = 0; pass < 2; pass++) {
            var started = System.getTimer();
            view.onUpdate(dc);
            var took = System.getTimer() - started;
            Test.assertMessage(view.settling() && view.landLit(), "the first frame: the land lit, still settling");
            Test.assertMessage(pass == 1 || view.light == null, "a start's first frame: the land unlit");
            started = System.getTimer();
            view.onUpdate(dc);
            logger.debug(((pass == 0) ? "a start, " : "a wake five minutes on, ") + where + ": the first frame " + took
                         + " ms, the second " + (System.getTimer() - started) + " ms, settled there");
            Test.assertMessage(!view.settling() && view.landLit(), "settled on the second frame");
            Test.assertMessage((view.sun != null) == (located == 1), "the sky worked out on the second frame");
            if (pass == 0) {
                view.setAwake(false);
                view.onUpdate(dc);
                view.setMoment(d + 38520, d, -18000, 39.1, -77.6, located == 1, true);
                view.onUpdate(dc);
                view.onExitSleep();
            }
        }
        view.release();
    }
    return true;
}

// The time's colour (the owner, 2026-11-26): every colour on every set,
// awake and in standby; over your set and the daily one, not over high
// visibility or low light; the editor's swatches
(:test)
function testMapTimeColours(logger as Logger) as Boolean {
    var dc = MapTest.screen();
    var view = new MapView();
    view.onLayout(dc);
    view.setMoment(MapTest.DEC15 + 38220, MapTest.DEC15, -18000, 39.1, -77.6, true, true);
    var sets = Sets.all();
    for (var set = 0; set < sets.size(); set++) {
        for (var time = 0; time <= Land.TIME_COLOURS.size(); time++) {
            view.setLook(Lib.Look.YOURS, set, 0);
            view.setTimeColour(time);
            view.setAwake(true);
            view.onUpdate(dc);
            var want = (time == 0) ? sets[set][Sets.TIME] : Land.TIME_COLOURS[time - 1];
            Test.assertMessage(view.colours[Sets.TIME] == want, "set " + set + ", time colour " + time);
            Test.assertMessage(view.colours[0] == sets[set][0], "the land is the set's");
            view.setAwake(false);
            view.onUpdate(dc);
        }
        view.release();
    }
    Test.assertMessage(Land.TIME_COLOURS.size() == 8 && Land.TIME_NAMES.size() == 8, "eight colours for the time");
    var daily = Sets.withTime(Sets.colours(Lib.Look.DAILY, 0, 2, sets), Lib.Look.DAILY, 8);
    Test.assertMessage(daily[Sets.TIME] == Land.TIME_COLOURS[7] && daily[0] == sets[2][0], "the daily set: its land, the chosen time");
    Test.assertMessage(Sets.withTime(Sets.colours(Lib.Look.YOURS, 1, 0, sets), Lib.Look.YOURS, 9)[Sets.TIME] == sets[1][Sets.TIME],
                       "a colour that isn't there is the set's own");
    var looks = [Lib.Look.BRIGHT, Lib.Look.BRIGHT_BLUE, Lib.Look.BRIGHT_GREEN, Lib.Look.LOW] as Array<Number>;
    for (var i = 0; i < looks.size(); i++) {
        var own = Sets.colours(looks[i], 0, 0, sets);
        Test.assertMessage(Sets.withTime(own, looks[i], 3)[Sets.TIME] == own[Sets.TIME], "high visibility and low light keep theirs");
    }
    Test.assertMessage(Sets.timeIndex(Land.TIME_OWN) == 0 && Sets.timeIndex(Land.TIME_COLOURS[0]) == 1 && Sets.timeIndex(0x123456) == 0,
                       "the editor's swatches");
    return true;
}

// Which was changed last, setting by setting: the phone's choice of the time
// colour stands through an editor edit of the set, and the reverse
// (designs/pro/REVIEW-1.md fix 1); and the set begins with the source the
// record before the time's colour named
(:test)
function testMapLastChanged(logger as Logger) as Boolean {
    var keep = [Application.Properties.getValue(Sets.KEY), Application.Properties.getValue(Sets.TIME_KEY)] as Array;
    var source = Application.Storage.getValue(Sets.SOURCE);
    var clear = [Sets.ED_SEEN, Sets.PH_SEEN, Sets.TAKE] as Array<String>;
    for (var i = 0; i < clear.size(); i++) {
        Application.Storage.deleteValue(clear[i]);
    }
    Application.Storage.setValue(Sets.SOURCE, "phone");
    Application.Properties.setValue(Sets.KEY, 2);
    Application.Properties.setValue(Sets.TIME_KEY, 0);
    Test.assertMessage(Sets.chosen(4) == 2 && Sets.timeChosen() == 0, "the phone was changed last: its set, the set's own time");
    for (var i = 0; i < clear.size(); i++) {
        Application.Storage.deleteValue(clear[i]);
    }
    Application.Storage.deleteValue(Sets.SOURCE);
    Sets.prime();
    Test.assertMessage((Application.Storage.getValue(Sets.TAKE) as Array<Boolean>)[0], "no record: the editor's set, as before");
    Application.Properties.setValue(Sets.KEY, 1);
    Application.Properties.setValue(Sets.TIME_KEY, 3);
    Sets.changedOnPhone();
    Test.assertMessage(Sets.chosen(4) == 1 && Sets.timeChosen() == 3, "the phone's set and time");
    var ed = Sets.editor();
    if (ed[0] >= 0) {
        Application.Storage.setValue(Sets.ED_SEEN, [(ed[0] + 1) % 4, ed[1]] as Array<Application.Storage.ValueType>);
        Sets.changedInEditor();
        Test.assertMessage(Sets.chosen(4) == ed[0] && Sets.timeChosen() == 3, "an editor edit of the set leaves the phone's time colour");
        Application.Properties.setValue(Sets.TIME_KEY, 5);
        Sets.changedOnPhone();
        Test.assertMessage(Sets.chosen(4) == ed[0] && Sets.timeChosen() == 5, "a phone edit of the time leaves the editor's set");
        logger.debug("the editor here says style " + ed[0] + ", time colour " + ed[1]);
        if (ed[1] >= 0) {
            Application.Storage.setValue(Sets.ED_SEEN, [ed[0], (ed[1] + 1) % 9] as Array<Application.Storage.ValueType>);
            Sets.changedInEditor();
            Test.assertMessage(Sets.timeChosen() == ed[1] && Sets.chosen(4) == ed[0], "the editor's time colour");
            Application.Properties.setValue(Sets.KEY, 2);
            Sets.changedOnPhone();
            Test.assertMessage(Sets.chosen(4) == 2 && Sets.timeChosen() == ed[1], "the phone's set again, the editor's time stays");
        } else {
            Sets.changedInEditor();
            Test.assertMessage(Sets.timeChosen() == 5, "no colour from the editor: the phone's time stays");
        }
    } else {
        logger.debug("no watch face editor on this watch: the phone's alone");
    }
    Application.Properties.setValue(Sets.KEY, (keep[0] instanceof Number) ? keep[0] as Number : 0);
    Application.Properties.setValue(Sets.TIME_KEY, (keep[1] instanceof Number) ? keep[1] as Number : 0);
    for (var i = 0; i < clear.size(); i++) {
        Application.Storage.deleteValue(clear[i]);
    }
    if (source == null) {
        Application.Storage.deleteValue(Sets.SOURCE);
    } else {
        Application.Storage.setValue(Sets.SOURCE, source as String);
    }
    return true;
}

// The Sun's label counts to the next rising or setting by default (the
// owner, 2026-11-26), in whole minutes rounded down: at the minute's
// boundaries, as the day's sunset passes, and after it to tomorrow's
// sunrise; the clock time is the other choice (designs/preview_map.py
// --values: sunset 16:48:45, sunrise 07:23:06 on the sample day). The
// label is the number only; a rising or setting sun beside it says which
// (sun.nextIsRise), never the words (the owner, 2026-11-29)
(:test)
function testMapSunCountdown(logger as Logger) as Boolean {
    Test.assertMessage(Scene.countdown(22305).equals("6H 11M") && Scene.countdown(2520).equals("42M")
                       && Scene.countdown(3600).equals("1H 0M") && Scene.countdown(3599).equals("59M")
                       && Scene.countdown(60).equals("1M") && Scene.countdown(59).equals("NOW")
                       && Scene.countdown(0).equals("NOW") && Scene.countdown(-5).equals("NOW"), "the count");
    var dc = MapTest.screen();
    var view = new MapView();
    view.onLayout(dc);
    view.setLook(Lib.Look.YOURS, 0, 0);
    view.setAwake(true);
    var d = MapTest.DEC15;
    // hh:mm on the sample day (minutes past midnight), what the label says
    // and whether the sun beside it rises
    var at = [[10 * 60 + 37, "6H 11M", false], [15 * 60 + 48, "1H 0M", false], [15 * 60 + 49, "59M", false],
              [16 * 60 + 47, "1M", false], [16 * 60 + 48, "NOW", false], [16 * 60 + 49, "14H 34M", true],
              [23 * 60 + 59, "7H 24M", true], [7 * 60 + 20, "2M", true], [7 * 60 + 21, "1M", true]] as Array<Array>;
    for (var i = 0; i < at.size(); i++) {
        var t = d + (at[i][0] as Number) * 60;
        view.setMoment(t, d, -18000, 39.1, -77.6, true, true);
        view.onUpdate(dc);
        view.onUpdate(dc);           // a start may work the sky out on its second frame (Fathom)
        var said = view.sunLabel();
        var want = at[i][1] as String;
        Test.assertMessage(said != null && said.equals(want), (at[i][0] as Number).toString() + ": " + said + ", not " + want);
        var s = view.sun;
        Test.assertMessage(s != null && s.nextIsRise == (at[i][2] as Boolean), (at[i][0] as Number).toString() + ": the sun's way");
    }
    view.setMoment(d + 38220, d, -18000, 39.1, -77.6, true, true);
    view.setClockLabel(true);
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage("16:48".equals(view.sunLabel()), "the clock time, the other choice: " + view.sunLabel());
    view.setClockLabel(false);
    view.setMoment(d + 38220, d, -18000, 39.1, -77.6, false, true);
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertMessage(view.sunLabel() == null, "nowhere known: no label");
    view.release();
    return true;
}
