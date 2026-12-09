import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

// The battery log: written by the background service, read by the glance
// and the app. Stored flat in Application.Storage as
// [time, level, state, time, level, state, ...]: Unix seconds, whole
// percent, and ON (on the charger), OFF, or AFTER (off it, the first reading
// after a charge whose readings the log gave up); oldest first; at most
// MAX_SAMPLES (eight days of half-hourly readings).
//
// The seven days the app shows are always there, however often the watch
// charges. On the charger the background reads every five minutes to time
// the charge (BatteryCharge), but the log keeps no more than one reading a
// half hour of it, and the latest: of three readings in a row in the same
// state, the middle one goes when the outer two are no further apart than
// SAMPLE_MINUTES (readings taken by hand thin the same way). Off the charger
// that leaves at most one reading a half hour, 342 in KEEP. And when the log
// is full while its oldest reading is still one the week needs, a reading on
// the charger goes instead: the drain is measured off the charger only
// (BatteryModel), and the reading after a charge is marked AFTER when the
// charge's last reading goes, so no drain is measured across it.
(:background, :glance)
module BatteryLog {

    const KEY = "log";
    const STRIDE = 3;
    const SAMPLE_MINUTES = 30;
    const MAX_SAMPLES = 8 * 24 * 60 / SAMPLE_MINUTES;   // 384
    const KEEP = 7 * 86400 + 3 * 3600;   // seconds: the seven days back to the midnight six days ago, and the reading before it (BatteryModel.GAP)
    const OFF = 0;
    const ON = 1;
    const AFTER = 2;

    (:live)
    function samples() as Array<Number> {
        var value = Storage.getValue(KEY);
        if (value instanceof Array) {
            return value as Array<Number>;
        }
        return [] as Array<Number>;
    }

    // The sample build's log (sample.jungle), for the store screenshot: seven
    // and a half days of readings every half hour, about 12 % a day, twice
    // that the day before yesterday, a charge to full three days ago.
    // Normal builds leave it out.
    (:sample)
    function samples() as Array<Number> {
        var now = Time.now().value();
        var steps = 7 * 48 + 24;
        var clock = System.getClockTime();
        var heavyDay = now - (clock.hour * 3600 + clock.min * 60 + clock.sec) - 2 * 86400;
        var out = new [steps * STRIDE] as Array<Number>;
        var level = 92.0;
        for (var i = 0; i < steps; i++) {
            var t = now - (steps - 1 - i) * SAMPLE_MINUTES * 60;
            var hour = ((t / 3600) % 24).toNumber();
            var charging = (i >= 4 * 48 + 20 && i < 4 * 48 + 24);
            if (charging) {
                level = (level + 14.0 < 100.0) ? level + 14.0 : 100.0;
            } else {
                var drain = (hour >= 23 || hour < 7) ? 0.12 : ((hour >= 17 && hour < 19) ? 0.55 : 0.26);
                level -= (t >= heavyDay && t < heavyDay + 86400) ? 2 * drain : drain;
            }
            out[i * STRIDE] = t;
            out[i * STRIDE + 1] = (level + 0.5).toNumber();
            out[i * STRIDE + 2] = charging ? 1 : 0;
        }
        return out;
    }

    function count() as Number {
        return samples().size() / STRIDE;
    }

    // Append one sample: thinned, and at most MAX_SAMPLES (see above)
    function record(time as Number, level as Number, charging as Boolean) as Void {
        var log = samples();
        var flag = charging ? ON : OFF;
        var n = log.size() / STRIDE;
        if (n >= 2 && log[n * STRIDE - 1] == flag && (log[(n - 1) * STRIDE - 1] == ON) == charging
                && time - log[(n - 2) * STRIDE] <= SAMPLE_MINUTES * 60) {
            log = log.slice(0, (n - 1) * STRIDE);   // the last one is between the one before and this
            n--;
        }
        if (n >= MAX_SAMPLES) {
            if (n > MAX_SAMPLES) {
                log = log.slice((n - MAX_SAMPLES) * STRIDE, null);   // never more than MAX_SAMPLES; one of them goes
                n = MAX_SAMPLES;
            }
            var k = (log[0] < time - KEEP) ? 0 : spare(log);
            if (log[k * STRIDE + 2] == ON && log[(k + 1) * STRIDE + 2] == OFF) {
                log[(k + 1) * STRIDE + 2] = AFTER;   // the charge's last reading goes
            }
            log = (k == 0) ? log.slice(STRIDE, null) : log.slice(0, k * STRIDE).addAll(log.slice((k + 1) * STRIDE, null));
        }
        log.add(time);
        log.add(level);
        log.add(flag);
        Storage.setValue(KEY, log as Array<Storage.ValueType>);
    }

    // The reading a full log gives up while its oldest is still needed: the
    // oldest on the charger between two others on it, else the oldest on the
    // charger, never the newest; else the oldest
    function spare(log as Array<Number>) as Number {
        var n = log.size() / STRIDE;
        var first = -1;
        for (var k = 0; k < n - 1; k++) {
            if (log[k * STRIDE + 2] == ON) {
                if (k > 0 && log[k * STRIDE - 1] == ON && log[k * STRIDE + 5] == ON) {
                    return k;
                }
                if (first < 0) {
                    first = k;
                }
            }
        }
        return (first < 0) ? 0 : first;
    }

    // Append the battery level right now; returns the number of samples
    function recordNow() as Number {
        var now = BatteryCharge.reading();
        record(Time.now().value(), (now[0] + 0.5).toNumber(), now[1]);
        return count();
    }

    // The battery as a whole percent
    function currentLevel() as Number {
        return (BatteryCharge.reading()[0] + 0.5).toNumber();
    }

    function clear() as Void {
        Storage.deleteValue(KEY);
    }
}
