// Installed by designs/gen_texture.py from designs/texture/mc/Sink.mc; change it there, never in an app.
import Toybox.Lang;

// The pins going home and coming out, for the face whose changes are that
// (Face.DEPTHS; Pins). On a new minute, and on a press and hold, the time's
// pins sink all together and the new ones rise. (The owner, 2026-12-21: "I'm
// wondering, for the pins one during transition, if the pins should retract,
// and that's how the transition is handled"; and of that and a ripple across
// each digit, "All together".)
//
// It is the palette and nothing else. A pixel's class is what it does as its
// pin goes home, and a colouring has a palette for each of DEPTHS + 1 depths,
// from out (its palette at rest) to home (its lifts): a frame is the two
// either side of the depth, blended. The old digits and the new look the same
// with their pins home, so the picture is changed then, unseen, and a hold's
// colouring with it.
//
// designs/gen_texture.py's sink_depth and sink_palette are the same sums in
// Python. Apart from any drawing, so the tests can feed it.
module Sink {

    const DOWN = 450;                    // ms the pins take to sink
    const HOME = 100;                    // ms they are home
    const UP = 600;                      // ms they take to rise
    const LASTS = 1150;                  // and all of it

    // How far home the pins are `t` ms into a change, in 1024ths: let go and
    // slowing as they land; pushed out quick, and settling
    function depth(t as Number) as Number {
        if (t <= 0 || t >= LASTS) {
            return 0;
        }
        if (t < DOWN) {
            var x = t.toFloat() / DOWN;
            return (1024 * x * x * (3.0 - 2.0 * x) + 0.5).toNumber();
        }
        if (t < DOWN + HOME) {
            return 1024;
        }
        var y = (t - DOWN - HOME).toFloat() / UP;
        return (1024 * (1.0 - y) * (1.0 - y) * (1.0 + 2.0 * y) + 0.5).toNumber();
    }

    // The moment on the way down at which the pins are as far home as they are
    // `t` ms into a change: where one that begins in the middle of another sets out from
    function again(t as Number) as Number {
        var d = depth(t);
        var at = 0;
        while (at < DOWN && depth(at) < d) {
            at += 10;
        }
        return at;
    }
}
