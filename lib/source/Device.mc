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
    }
}
