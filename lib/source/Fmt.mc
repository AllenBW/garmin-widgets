import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

module Lib {

    // Text formatting: numbers, durations, units. Glance-safe (see CLAUDE.md).
    (:fmt, :glance)
    module Fmt {

        // 8412 -> "8,412"
        function thousands(n as Number) as String {
            if (n < 0) {
                return "-" + thousands(-n);
            }
            if (n < 1000) {
                return n.toString();
            }
            return thousands(n / 1000) + "," + (n % 1000).format("%03d");
        }

        // A count short enough for a small column: 8412 -> "8412",
        // 12345 -> "12.3k", 123456 -> "123k"
        function compact(n as Number) as String {
            if (n.abs() < 10000) {
                return n.toString();
            }
            if (n.abs() < 100000) {
                return (n / 1000.0).format("%.1f") + "k";
            }
            return (n / 1000).toString() + "k";
        }

        // Hours -> "6d 4h", "14h", "45m"
        function duration(hours as Float) as String {
            if (hours < 1.0) {
                return (hours * 60).toNumber().toString() + "m";
            }
            var whole = hours.toNumber();
            if (whole < 24) {
                return whole.toString() + "h";
            }
            return (whole / 24).toString() + "d " + (whole % 24).toString() + "h";
        }

        // Seconds -> "6h 48m", "48m", "1d 2h"; "now" when none are left
        function countdown(seconds as Number) as String {
            if (seconds < 60) {
                return "now";
            }
            var minutes = seconds / 60;
            if (minutes < 60) {
                return minutes.toString() + "m";
            }
            var hours = minutes / 60;
            if (hours < 24) {
                return hours.toString() + "h " + (minutes % 60).format("%02d") + "m";
            }
            return (hours / 24).toString() + "d " + (hours % 24).toString() + "h";
        }

        // Unix seconds -> "17:41" in local time
        function clockAt(unix as Number) as String {
            return clock(localSeconds(unix));
        }

        // A moment as wall-clock seconds after the local midnight at dayStart,
        // past 86400 for tomorrow: an hour's label stays right across a clock change
        function wallSeconds(unix as Number, dayStart as Number) as Number {
            var wall = localSeconds(unix);
            var days = Math.round((unix - dayStart - wall).toFloat() / 86400.0).toNumber();
            return days * 86400 + wall;
        }

        // Unix seconds -> seconds since local midnight
        function localSeconds(unix as Number) as Number {
            var info = Gregorian.info(new Time.Moment(unix), Time.FORMAT_SHORT);
            return info.hour * 3600 + info.min * 60 + info.sec;
        }

        // Moment -> "Sun 2 Nov"
        function shortDate(moment as Time.Moment) as String {
            var info = Gregorian.info(moment, Time.FORMAT_MEDIUM);
            return Lang.format("$1$ $2$ $3$", [info.day_of_week, info.day, info.month]);
        }

        // Seconds since midnight -> "6:52" or "17:41", following the 12/24 h setting
        function clock(secondsSinceMidnight as Number) as String {
            var secs = wrapDay(secondsSinceMidnight);
            var hour = secs / 3600;
            var min = (secs / 60) % 60;
            if (!Device.flag(Device.IS24)) {
                hour = hour % 12;
                if (hour == 0) {
                    hour = 12;
                }
            }
            return Lang.format("$1$:$2$", [hour.format("%d"), min.format("%02d")]);
        }

        // Seconds into 0 .. 86399: yesterday's -600 is 23:50, tomorrow's 86700 is 00:05
        function wrapDay(seconds as Number) as Number {
            var secs = seconds % 86400;
            return (secs < 0) ? secs + 86400 : secs;
        }

        // Seconds since midnight -> "07:05" or "17:41", always 24-hour
        function clock24(secondsSinceMidnight as Number) as String {
            var secs = wrapDay(secondsSinceMidnight);
            var hour = secs / 3600;
            var min = (secs / 60) % 60;
            return Lang.format("$1$:$2$", [hour.format("%02d"), min.format("%02d")]);
        }

        // Centimetres -> "3.2 km" or "2.0 mi", following the device setting
        function distance(cm as Number) as String {
            return distanceValue(cm) + " " + distanceUnit();
        }

        // Centimetres -> "3.2" or "2.0" (no unit), following the device setting
        function distanceValue(cm as Number) as String {
            var metric = Device.flag(Device.DISTANCE_METRIC);
            var value = metric ? cm / 100000.0 : cm / 160934.4;
            return value.format("%.1f");
        }

        // "km" or "mi", following the device setting
        function distanceUnit() as String {
            return Device.flag(Device.DISTANCE_METRIC) ? "km" : "mi";
        }

        // Celsius -> "18°" or "64°", following the device setting
        function temperature(celsius as Numeric) as String {
            return temperatureValue(celsius) + "°";
        }

        // Celsius -> "18°C" or "64°F", following the device setting
        function temperatureWithUnit(celsius as Numeric) as String {
            return temperatureValue(celsius) + temperatureUnit();
        }

        // "°C" or "°F", following the device setting
        function temperatureUnit() as String {
            return Device.flag(Device.TEMP_METRIC) ? "°C" : "°F";
        }

        // Celsius -> "18" or "64" (no unit), following the device setting
        function temperatureValue(celsius as Numeric) as String {
            var metric = Device.flag(Device.TEMP_METRIC);
            var value = metric ? celsius : celsius * 9.0 / 5.0 + 32.0;
            return Math.round(value).toNumber().toString();
        }

        // A TrueType font at `size` pixels, or `fallback` when the device has no
        // vector fonts. Face names on the fenix 8 family (SDK 9.3 simulator):
        // RobotoRegular, RobotoMedium, RobotoCondensedRegular, RobotoCondensedBold,
        // BionicMedium, BionicBold.
        function vectorFont(face as String, size as Number, fallback as FontType) as FontType {
            if (!(Graphics has :getVectorFont)) {
                return fallback;
            }
            try {
                var font = Graphics.getVectorFont({:face => faces(face), :size => size});
                return (font != null) ? font : fallback;
            } catch (e) {
                return fallback;
            }
        }

        // The face, then the faces other watches have in its place, nearest
        // width first: getVectorFont takes the first the watch has. The
        // fenix 8 family has every face the apps ask for; the Forerunner
        // 570 and 970 have no Bionic, the Venu 3 only Roboto Regular,
        // Yantramanav (within 3 % of Roboto Condensed's width) and Pridi.
        function faces(face as String) as Array<String> {
            if (face.equals("RobotoCondensedBold") || face.equals("RobotoCondensedRegular")) {
                return [face, "YantramanavRegular", "RobotoRegular"] as Array<String>;
            }
            if (face.equals("BionicBold") || face.equals("BionicMedium")) {
                return [face, "BionicBold", "RobotoCondensedBold", "YantramanavRegular", "RobotoRegular"] as Array<String>;
            }
            if (face.equals("RobotoMedium")) {
                return [face, "RobotoRegular", "RobotoCondensedBold", "YantramanavRegular"] as Array<String>;
            }
            if (face.equals("PridiRegular")) {
                return [face, "PridiRegularGarmin", "YantramanavRegular", "RobotoRegular"] as Array<String>;
            }
            return [face] as Array<String>;
        }

        // A vector font for words (labels, units, dates, names) in a
        // full-screen view `h` pixels tall: `frac` of the screen as laid out
        // for the fēnix 8, grown on a smaller AMOLED screen and for a wearer
        // who asked for larger text (Lib.Size.grow), never past `most` of
        // `h`, the room its line has. A line that could run out of room is
        // fitted to it: fitFont(dc, s, [wordFont(..), wordFloor(..)], room),
        // the room from Lib.Size.chord or its column; the always-on view
        // takes standbyFont. Link `size`.
        (:size)
        function wordFont(face as String, h as Number, frac as Float, most as Float, fallback as FontType) as FontType {
            return vectorFont(face, Lib.Size.wordSize(h, frac, most, Lib.Size.grow(h)), fallback);
        }

        // The least that word may be, the last font a fitted line falls
        // back to: the pixels it has on the fēnix 8 (Lib.Size.floorSize),
        // but never more than wordFont's own size (a wearer who chose
        // smaller text, a room smaller than the floor)
        (:size)
        function wordFloor(face as String, h as Number, frac as Float, most as Float, fallback as FontType) as FontType {
            var word = Lib.Size.wordSize(h, frac, most, Lib.Size.grow(h));
            var least = Lib.Size.floorSize(h, frac);
            return vectorFont(face, (least < word) ? least : word, fallback);
        }

        // A word's font in the always-on view: the plain fraction of the
        // screen, ungrown, so the standby picture keeps the share of lit
        // pixels its preview counted (at most 10 %)
        (:size)
        function standbyFont(face as String, h as Number, frac as Float, fallback as FontType) as FontType {
            return vectorFont(face, (h * frac).toNumber(), fallback);
        }

        // The first font in `fonts` that fits `text` within maxWidth pixels,
        // or the last one if none does.
        function fitFont(dc as Dc, text as String, fonts as Array<FontType>, maxWidth as Number) as FontType {
            for (var i = 0; i < fonts.size(); i++) {
                if (dc.getTextWidthInPixels(text, fonts[i]) <= maxWidth) {
                    return fonts[i];
                }
            }
            return fonts[fonts.size() - 1];
        }
    }
}
