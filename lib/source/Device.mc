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
    // late at most, and a face asleep for a minute asks afresh when it
    // wakes. In every app that links the barrel, glances too.
    (:glance)
    module Device {

        const KEEP = 5000;

        var asked as Number = 0;       // how often the watch was really asked (the tests)
        var _held as System.DeviceSettings? = null;
        var _at as Number = 0;

        function settings() as System.DeviceSettings {
            var now = System.getTimer();
            var held = _held;
            if (held == null || now - _at > KEEP || now < _at) {
                held = System.getDeviceSettings();
                _held = held;
                _at = now;
                asked++;
                keep(held);
            }
            return held;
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
        enum { IS24, FEET, TEMP_METRIC, DISTANCE_METRIC, BURN_IN, FLAGS }
        var _kept as Array? = null;            // what was read from Storage: null not yet, [] none kept

        function flags(held as System.DeviceSettings) as Array<Boolean> {
            return [held.is24Hour, held.elevationUnits == System.UNIT_STATUTE, held.temperatureUnits == System.UNIT_METRIC,
                    held.distanceUnits == System.UNIT_METRIC,
                    (held has :requiresBurnInProtection) && held.requiresBurnInProtection] as Array<Boolean>;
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
            return flags(held)[i];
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
