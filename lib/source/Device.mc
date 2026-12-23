import Toybox.Application;
import Toybox.Lang;
import Toybox.System;

module Lib {

    // The watch's settings (12 or 24 hours, units, notifications, the
    // phone), asked for at most once every KEEP ms. One call to
    // System.getDeviceSettings() took 27 ms on a fēnix 8 (2026-11-27,
    // firmware 24.20), and a face that formats a time, a temperature and a
    // distance used to make one for each, every update. Everything here
    // that needs a setting takes it from settings(); so should a view.
    // What it returns may be KEEP ms old: a notification count is that
    // late at most. Asleep (the display in low power) and in a wake's
    // first WAKE ms, it is as old as the last asking: there the 27 ms, and
    // 170 to 190 after a pause, would be most of the frame, so a face asks
    // afresh in the frames after its wake's first. In every app that links
    // the barrel, glances too.
    (:glance)
    module Device {

        const KEEP = 5000;
        const WAKE = 1000;             // ms after woke() in which the settings held answer

        var asked as Number = 0;       // how often the watch was really asked (the tests)
        var _held as System.DeviceSettings? = null;
        var _at as Number = 0;
        var _woke as Number? = null;   // when the face last woke (System.getTimer), or null

        function settings() as System.DeviceSettings {
            var now = System.getTimer();
            var held = _held;
            if (held == null || ((now - _at > KEEP || now < _at) && !resting(now))) {
                held = System.getDeviceSettings();
                _held = held;
                _at = now;
                asked++;
                keep(held);
            }
            return held;
        }

        // From a face's onExitSleep, first thing: for WAKE ms the settings
        // held answer however old, so the frame that lights the wake draws
        // without asking the watch, and a frame after it asks afresh
        function woke() as Void {
            _woke = System.getTimer();
        }

        // Whether the settings held answer however old: in the WAKE ms after
        // woke(), and while the display is in low power (asleep, where a
        // face draws once a minute). A watch with no System.getDisplayMode
        // (the MIP ones) asks asleep as it did.
        function resting(now as Number) as Boolean {
            var w = _woke;
            if (w != null && now >= w && now - w < WAKE) {
                return true;
            }
            return lowPower();
        }

        function lowPower() as Boolean {
            return (System has :getDisplayMode) && System.getDisplayMode() == System.DISPLAY_MODE_LOW_POWER;
        }

        // The settings as last asked for, however old (asked for now if
        // never): for a wake's first frame, which should not wait 27 ms
        // and more to hear again what it knew a minute ago. Whoever draws
        // with these asks afresh, with settings(), in a frame after.
        function last() as System.DeviceSettings {
            var held = _held;
            return (held != null) ? held : settings();
        }

        // Ask afresh at the next call (the owner changed a setting)
        function forget() as Void {
            _held = null;
        }

        // What a face's first frame needs of them, kept in Storage from the
        // last time they were asked for (a read is 5 ms, the asking 27 to
        // 33): flag(i) answers from the settings when they have been asked
        // for in this run, else from the kept ones, else asks. A face that
        // starts from the kept ones asks afresh with settings() in a frame
        // after, which keeps them anew where they changed.
        const QUICK = "DevQuick";
        // SCALE is the wearer's text size in hundredths (a Number, the
        // rest are Booleans): textScale()
        enum { IS24, FEET, TEMP_METRIC, DISTANCE_METRIC, BURN_IN, SCALE, FLAGS }
        var _kept as Array? = null;            // what was read from Storage: null not yet, [] none kept

        function flags(held as System.DeviceSettings) as Array {
            return [held.is24Hour, held.elevationUnits == System.UNIT_STATUTE, held.temperatureUnits == System.UNIT_METRIC,
                    held.distanceUnits == System.UNIT_METRIC,
                    (held has :requiresBurnInProtection) && held.requiresBurnInProtection,
                    (scaleOf(held) * 100 + 0.5).toNumber()] as Array;
        }

        // How much larger the wearer asked text to be. Where the watch has
        // DeviceSettings.fontScale (API 5.0.1: the fēnix 8, Venu 4,
        // vívoactive 6, Forerunner 570 and 970), that: "typically in the
        // range of 0.8 to 1.2" (the SDK), at most 1.35 on the fēnix 8 and
        // 1.4 on the Venu 4 (their device files). Where it has instead
        // Enhanced Readability Mode (API 4.2.3: the Forerunner 265S, Venu 3,
        // epix 2, Forerunner 165 and 265), READABLE when it is on: Garmin
        // gives that mode's own scale nowhere, so READABLE is ours, the top
        // of fontScale's usual range. Else 1.0 (the MARQ 2 and Approach S70
        // have neither setting).
        const READABLE = 1.2;

        function scaleOf(held as System.DeviceSettings) as Float {
            if (held has :fontScale) {
                var f = held.fontScale;
                if (f != null && f > 0.0) {
                    return f;
                }
            }
            if ((held has :isEnhancedReadabilityModeEnabled) && held.isEnhancedReadabilityModeEnabled) {
                return READABLE;
            }
            return 1.0;
        }

        // The wearer's text scale as the settings last said: kept in Storage
        // with the flags, so a face's onLayout need not ask the watch (27 ms)
        // before its first frame; asked afresh as flag() is
        function textScale() as Float {
            var held = _held;
            if (held == null) {
                var k = kept();
                var now = System.getTimer();
                if (_keptSince < 0) {
                    _keptSince = now;
                }
                if (k != null && now - _keptSince <= KEEP && now >= _keptSince && (k[SCALE] instanceof Number)) {
                    return (k[SCALE] as Number) / 100.0;
                }
                held = settings();
            }
            return scaleOf(held);
        }

        function kept() as Array? {
            var k = _kept;
            if (k == null) {
                var read = null;
                try {
                    read = Application.Storage.getValue(QUICK);
                } catch (e) {
                    read = null;
                }
                k = (read instanceof Array && read.size() == FLAGS) ? read as Array : [] as Array;
                _kept = k;
            }
            return (k.size() == FLAGS) ? k : null;
        }

        // The kept ones answer for KEEP ms from the first time they do, so
        // an app that never asks settings() itself still asks within seconds
        var _keptSince as Number = -1;

        function flag(i as Number) as Boolean {
            var held = _held;
            if (held == null) {
                var k = kept();
                var now = System.getTimer();
                if (_keptSince < 0) {
                    _keptSince = now;
                }
                if (k != null && now - _keptSince <= KEEP && now >= _keptSince) {
                    return k[i] as Boolean;
                }
                held = settings();
            }
            return flags(held)[i] as Boolean;
        }

        // [is24Hour, elevation in feet] as kept, or null: a face's first frame
        function quick() as Array? {
            var k = kept();
            return (k != null) ? [k[IS24], k[FEET]] as Array : null;
        }

        function keep(held as System.DeviceSettings) as Void {
            var kept = _kept;
            if (kept == null) {                // nothing here asked for the kept ones this run
                return;
            }
            var now = flags(held);
            var same = kept.size() == FLAGS;
            for (var i = 0; same && i < FLAGS; i++) {
                same = kept[i] == now[i];
            }
            if (!same) {
                try {
                    Application.Storage.setValue(QUICK, now as Array<Application.Storage.ValueType>);
                } catch (e) {
                }
                _kept = now;
            }
        }
    }
}
