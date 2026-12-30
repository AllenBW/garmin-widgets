// Installed by designs/gen_classic.py from designs/classic/parts/NoUnder.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;

// Nothing of this dial's own moves under the hands
module Under {

    function key() as Number {
        return 0;
    }

    function draw(dc as Dc, c as Float, w as Float, hour as Number, minute as Number, paper as Paper, pictured as Boolean) as Void {
    }

    function standby(dc as Dc, x as Float, y as Float, w as Float, hour as Number, minute as Number, paper as Paper) as Void {
    }
}
