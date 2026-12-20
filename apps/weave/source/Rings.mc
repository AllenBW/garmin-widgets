// Installed by designs/gen_texture.py from designs/texture/mc/Rings.mc; change it there, never in an app.
import Toybox.Lang;

// Which digit goes in which place, apart from any drawing so the tests can
// feed it (designs/gen_texture.py's places is the same in Python).
module Rings {

    // The digit in each place (hours' tens and units, minutes' tens and
    // units, an hour alone) at this time, -1 for an empty place: a 12-hour
    // watch shows an hour below ten alone, in the middle of its row
    function places(hour as Number, minute as Number, twelve as Boolean) as Array<Number> {
        if (twelve) {
            hour = (hour + 11) % 12 + 1;
            if (hour < 10) {
                return [-1, -1, minute / 10, minute % 10, hour] as Array<Number>;
            }
        }
        return [hour / 10, hour % 10, minute / 10, minute % 10, -1] as Array<Number>;
    }
}
