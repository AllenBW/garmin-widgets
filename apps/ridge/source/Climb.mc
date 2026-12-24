import Toybox.Lang;
import Toybox.SensorHistory;
import Toybox.Time;

// The near ridge is the height you have been today. The watch's elevation
// history (as far back as a day) is read off as CONTROLS heights evenly
// through its span, a few samples an update (Trace), and a smooth curve
// through them is laid over the ridge's fixed roll (near). Pure arithmetic
// but for history(); designs/preview_ridge.py is the same in Python.
module Climb {

    const CONTROLS = 37;         // two points of the ridge a control, Land.NEAR_FROM to Land.NEAR_TO
    const LEAST = 45.72;         // metres (150 ft): less relief than this is drawn as this much
    const RISE = 1500;           // the whole climb's height, in Land.UNIT: the mountain's summit at 0.650
    const SPAN = 86400;          // seconds of history asked for

    // The near ridge's heights (Land.UNIT) from the day's controls, the
    // climb from Land.NEAR_FROM to Land.NEAR_TO (its end, now, inside the
    // bezel) and held level past either end: none, or level ground, is
    // the roll alone
    function near(c as Array<Float>?) as Array<Number> {
        var out = [] as Array<Number>;
        if (c == null || c.size() != CONTROLS) {
            out.addAll(Land.ROLL);
            return out;
        }
        var lo = c[0];
        var hi = c[0];
        for (var i = 1; i < CONTROLS; i++) {
            var v = c[i];
            if (v < lo) {
                lo = v;
            } else if (v > hi) {
                hi = v;
            }
        }
        var k = RISE / (((hi - lo) > LEAST) ? (hi - lo) : LEAST);
        // a quadratic B-spline: two heights a span of controls
        var rise = [] as Array<Number>;
        var a = (c[0] - lo) * k;
        var b = (c[1] - lo) * k;
        for (var i = 0; i < CONTROLS - 2; i++) {
            var d = (c[i + 2] - lo) * k;
            rise.add(((a + b) / 2.0 + 0.5).toNumber());
            rise.add((0.125 * a + 0.75 * b + 0.125 * d + 0.5).toNumber());
            a = b;
            b = d;
        }
        rise.add(((a + b) / 2.0 + 0.5).toNumber());
        var last = rise.size() - 1;
        var roll = Land.ROLL;                  // locals: a module's read is twenty times a local's on the watch
        var from = Land.NEAR_FROM;
        for (var p = 0; p < roll.size(); p++) {
            var j = p - from;
            out.add(roll[p] - rise[(j < 0) ? 0 : ((j > last) ? last : j)]);
        }
        return out;
    }

    // The watch's elevation history, oldest first, or null where it keeps none
    function history() as SensorHistory.SensorHistoryIterator? {
        if ((Toybox has :SensorHistory) && (Toybox.SensorHistory has :getElevationHistory)) {
            return SensorHistory.getElevationHistory({:period => new Time.Duration(SPAN), :order => SensorHistory.ORDER_OLDEST_FIRST});
        }
        return null;
    }

    // Samples read off as controls, a few an update. Feed it the history's
    // iterator, or times and values (the sample build and the tests).
    class Trace {

        var controls as Array<Float> = [] as Array<Float>;

        private var _iterator as SensorHistory.SensorHistoryIterator? = null;
        private var _times as Array<Number>? = null;
        private var _values as Array<Float>? = null;
        private var _at as Number = 0;          // the next of _times
        private var _from as Number = 0;
        private var _to as Number = 0;
        private var _beforeT as Number = 0;     // the samples either side of the control being read
        private var _beforeV as Float = 0.0;
        private var _afterT as Number = 0;
        private var _afterV as Float = 0.0;
        private var _more as Boolean = false;
        private var _empty as Boolean = true;
        private var _ended as Boolean = false;  // the history's end reached (and not only a stretch with no heights: the watch off the wrist)

        function initialize(iterator as SensorHistory.SensorHistoryIterator?, times as Array<Number>?, values as Array<Float>?) {
            _iterator = iterator;
            _times = times;
            _values = values;
            var from = null;
            var to = null;
            if (iterator != null) {
                var oldest = iterator.getOldestSampleTime();
                var newest = iterator.getNewestSampleTime();
                from = (oldest != null) ? oldest.value() : null;
                to = (newest != null) ? newest.value() : null;
            } else if (times != null && times.size() > 0) {
                from = times[0];
                to = times[times.size() - 1];
            }
            if (from != null && to != null && to > from && found() && found()) {
                _from = from;
                _to = to;
                _more = true;
                _empty = false;
            }
        }

        // The first heights, past a stretch of samples without: six pulls' worth
        private function found() as Boolean {
            for (var i = 0; i < 6 && !_ended; i++) {
                if (pull()) {
                    return true;
                }
            }
            return false;
        }

        // The next sample with a height becomes `after`; false where the next
        // eight have none, or at the end (_ended)
        private function pull() as Boolean {
            var t = null;
            var v = null;
            var iterator = _iterator;
            var times = _times;
            var values = _values;
            if (iterator != null) {
                for (var tries = 0; tries < 8 && v == null; tries++) {
                    var sample = iterator.next();
                    if (sample == null) {
                        _ended = true;
                        return false;
                    }
                    var data = sample.data;
                    var when = sample.when;
                    if (data != null && when != null) {
                        v = data.toFloat();
                        t = when.value();
                    }
                }
            } else if (times != null && values != null && _at < times.size()) {
                t = times[_at];
                v = values[_at];
                _at++;
            } else {
                _ended = true;
            }
            if (t == null || v == null) {
                return false;
            }
            _beforeT = _afterT;
            _beforeV = _afterV;
            _afterT = t;
            _afterV = v;
            return true;
        }

        // Read on, at most `budget` samples: true when every control is read
        // (or there was nothing to read)
        function step(budget as Number) as Boolean {
            if (_empty) {
                return true;
            }
            var n = controls.size();
            while (n < CONTROLS) {
                var t = _from + ((_to - _from).toLong() * n / (CONTROLS - 1)).toNumber();
                while (_more && _afterT < t) {
                    if (budget <= 0) {
                        return false;
                    }
                    budget--;
                    _more = pull() || !_ended;
                }
                var f = (_afterT > _beforeT) ? (t - _beforeT).toFloat() / (_afterT - _beforeT) : 1.0;
                f = (f < 0.0) ? 0.0 : ((f > 1.0) ? 1.0 : f);
                controls.add(_beforeV + (_afterV - _beforeV) * f);
                n++;
            }
            _iterator = null;
            return true;
        }

        // Whether there was any history to read
        function any() as Boolean {
            return !_empty;
        }
    }
}
