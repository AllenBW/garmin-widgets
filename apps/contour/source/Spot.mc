import Toybox.Lang;

// The face's arithmetic, fed by the tests: which layer an hour draws (the
// spot height is the readings' now, Lib.Readings).
module Spot {

    // The hours' layer for a clock hour 0 to 23: [the number drawn, alone],
    // where alone means 1 to 9 without a leading zero (a 12-hour clock)
    function hour(hour as Number, is24 as Boolean) as [Number, Boolean] {
        if (is24) {
            return [hour, false];
        }
        var h = hour % 12;
        if (h == 0) {
            h = 12;
        }
        return [h, h < 10];
    }
}
