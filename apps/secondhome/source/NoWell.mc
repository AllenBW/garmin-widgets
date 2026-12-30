// Installed by designs/gen_classic.py from designs/classic/parts/NoWell.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;

// No small seconds on this dial: its second hand is the big one (Seconds)
module Well {

    function under(deg as Float) as Boolean {
        return false;
    }

    function hand(dc as Dc, c as Float, w as Float, deg as Float, paper as Paper) as Void {
    }
}
