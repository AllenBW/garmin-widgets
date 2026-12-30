// Installed by designs/gen_classic.py from designs/classic/parts/NoTurned.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;

// This dial's hands are drawn each time (Hands, Seconds): no pictures of them
module Turned {

    function next(finish as Number, once as Dc?) as Void {
    }

    function letGo() as Void {
    }

    function shades(dc as Dc, c as Float, w as Float, degs as [Float, Float]) as Boolean {
        return false;
    }

    function hands(dc as Dc, c as Float, w as Float, degs as [Float, Float], minute as [Float, Float], edges as Array<Float>, paper as Paper, pictured as Boolean) as Boolean {
        return false;
    }

    function second(dc as Dc, c as Float, w as Float, deg as Float, hour as Array<Float>, minute as Array<Float>, paper as Paper) as Boolean {
        return false;
    }
}
