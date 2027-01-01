// Installed by designs/gen_opus.py from designs/opus/mc/Leaf.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Leaflight's branch: its shadow on the wall, over the light that is the
// time. It is no class of the picture but a picture of its own, black in its
// alpha as a shadow is, one for each month (Rez.Drawables.M1 to M12): bare in
// January, in blossom in March, in full leaf in June, with plums in
// September, and one leaf left in December. The southern half of the world
// has it six months round (the Seasons setting).
//
// It hangs from the twig's end off the screen's edge (HANG) and a breeze
// turns it about there as you raise your wrist, a few degrees, dying away:
// one picture turned a frame, some 10 ms on the watch. Still, it is one
// picture copied. Through the day it moves a little across the wall, as the
// Sun goes over. Not in a start's first frame, which is the time's alone, and
// not in the high visibility and low light looks. In the watch's own face
// editor, where a frame is all of it, it is there in the first and hangs still.
class LeafView extends TextureView {

    const SPAN_X = 0.53;               // the picture's corner, of the width
    const SPAN_Y = 0.08;
    const HANG_X = 1.045;              // and where the twig hangs from
    const HANG_Y = 0.17;
    const DRIFT = 0.036;                 // how far it goes across the wall from morning to evening
    const SEASONS = "Seasons";

    private var _branch as BitmapResource? = null;
    private var _noBranch as Boolean = false;    // the watch had no room for it
    private var _month as Number = 0;    // whose picture is held
    private var _monthAt as Number = -1; // the minute the month was last looked at
    private var _breeze as Number = -1;  // ms into the breeze (-1: none)
    private var _south as Number = -1;   // the setting, as read (-1: not yet)
    private var _turnBy as Graphics.AffineTransform? = null;
    private var _how as Dictionary = {};

    function initialize() {
        TextureView.initialize();
    }

    function onExitSleep() as Void {
        Lib.Device.woke();                   // the wake's first frame draws with the watch's settings as held
        TextureView.onExitSleep();
        _breeze = 0;
    }

    function onEnterSleep() as Void {
        _breeze = -1;
        TextureView.onEnterSleep();
    }

    function onHide() as Void {
        _breeze = -1;
        TextureView.onHide();
    }

    function reloadSettings() as Void {
        TextureView.reloadSettings();
        _south = -1;
        _monthAt = -1;
    }

    // A frame in the watch's own face editor: no breeze, none of whose frames would come
    protected function edited() as Void {
        TextureView.edited();
        _breeze = -1;
    }

    // For the tests: a breeze though nothing woke
    function blow() as Void {
        _breeze = 0;
    }

    function blowing() as Boolean {
        return _breeze >= 0;
    }

    // The month whose branch it is: the north's, or the one half a year on
    static function season(month as Number, south as Boolean) as Number {
        return south ? (month + 5) % 12 + 1 : month;
    }

    private function south() as Boolean {
        if (_south < 0) {
            var v = null;
            try {
                v = Application.Properties.getValue(SEASONS);
            } catch (e) {
                v = null;
            }
            _south = (v instanceof Number && v == 1) ? 1 : 0;
        }
        return _south == 1;
    }

    static function shadow(month as Number) as ResourceId {
        switch (month) {
            case 1: return Rez.Drawables.M1;
            case 2: return Rez.Drawables.M2;
            case 3: return Rez.Drawables.M3;
            case 4: return Rez.Drawables.M4;
            case 5: return Rez.Drawables.M5;
            case 6: return Rez.Drawables.M6;
            case 7: return Rez.Drawables.M7;
            case 8: return Rez.Drawables.M8;
            case 9: return Rez.Drawables.M9;
            case 10: return Rez.Drawables.M10;
            case 11: return Rez.Drawables.M11;
        }
        return Rez.Drawables.M12;
    }

    // The branch's picture, looked at again each minute; loaded only in a frame that is not lighting the
    // face and has not drawn the ground (either is a frame's worth of decoding by itself), but in the
    // watch's own face editor, where it is this frame or none
    private function hung(lighting as Boolean) as BitmapResource? {
        var laid = _laid && !Lib.Editor.on;
        _laid = false;
        if (!lighting && !laid && _monthAt != _minute) {
            _monthAt = _minute;
            var month = season(monthNow(), south());
            if (month != _month) {
                _month = month;
                _branch = null;
                _branch = pictured(shadow(month));
                _noBranch = _branch == null;
            }
        }
        return _branch;
    }

    (:live)
    private function monthNow() as Number {
        return Gregorian.info(Time.now(), Time.FORMAT_SHORT).month as Number;
    }

    (:sample)
    private function monthNow() as Number {
        return LeafSample.MONTH;
    }

    // How far the breeze has the branch turned `t` ms into it, in radians: a slow swing with a quicker one in it,
    // up in half a second and died away at LASTS
    static const LASTS = 5600;

    static function bent(t as Number) as Float {
        if (t <= 0 || t >= LASTS) {
            return 0.0;
        }
        var left = 1.0 - t.toFloat() / LASTS;
        var up = (t < 500) ? t / 500.0 : 1.0;
        return (0.046 * up * left * Math.sqrt(left) * (Math.sin(t * 0.00262) + 0.30 * Math.sin(t * 0.0071))).toFloat();
    }

    protected function also(dc as Dc, map as Graphics.BufferedBitmap, step as Number, lighting as Boolean) as Boolean {
        if (_look >= Face.LOOKS) {           // high visibility and low light: nothing is to dim a digit
            _breeze = -1;
            return false;
        }
        var branch = hung(lighting);
        if (branch == null) {
            return !_noBranch;               // the next frame's, or the watch had no room for it: the wall alone
        }
        // morning light throws it one way and evening's the other
        var over = (Hours.minute() - Hours.rise).toFloat() / (Hours.set - Hours.rise);
        over = (over < 0.0 || over > 1.0) ? 0.5 : over;
        var x = ((SPAN_X + DRIFT * (0.5 - over)) * _w + 0.5).toNumber();
        var y = (SPAN_Y * _w + 0.5).toNumber();
        if (_breeze >= 0 && !lighting) {
            _breeze += _still ? 100 : step;
            if (_breeze >= LASTS || !moves()) {
                _breeze = -1;
            }
        }
        if (_breeze > 0) {
            turned(dc, branch, x, y, bent(_breeze));
        } else {
            dc.drawBitmap(x, y, branch);
        }
        return _breeze >= 0;
    }

    // The branch turned about where it hangs
    private function turned(dc as Dc, branch as BitmapResource, x as Number, y as Number, by as Float) as Void {
        var t = _turnBy;
        if (t == null) {
            t = new Graphics.AffineTransform();
            _turnBy = t;
            _how = {:transform => t, :filterMode => Graphics.FILTER_MODE_BILINEAR};
        }
        var hx = (HANG_X - SPAN_X) * _w;
        var hy = (HANG_Y - SPAN_Y) * _w;
        t.initialize();
        t.translate(hx, hy);
        t.rotate(by);
        t.translate(-hx, -hy);
        dc.drawBitmap2(x, y, branch, _how as {:transform as Graphics.AffineTransform, :filterMode as Graphics.FilterMode});
    }
}

// The sample builds' month, whatever the day a capture is made
(:sample, :restshot)
module LeafSample {
    const MONTH = 7;
}
(:sample, :standbyshot)
module LeafSample {
    const MONTH = 7;
}
(:sample, :fluttershot)
module LeafSample {
    const MONTH = 7;
}
(:sample, :aloneshot)
module LeafSample {
    const MONTH = 7;
}
(:sample, :turnshot)
module LeafSample {
    const MONTH = 7;
}
(:sample, :lowshot)
module LeafSample {
    const MONTH = 7;
}
(:sample, :nightshot)
module LeafSample {
    const MONTH = 7;
}
(:sample, :januaryshot)
module LeafSample {
    const MONTH = 1;
}
(:sample, :marchshot)
module LeafSample {
    const MONTH = 3;
}
(:sample, :augustshot)
module LeafSample {
    const MONTH = 8;
}
(:sample, :octobershot)
module LeafSample {
    const MONTH = 10;
}
(:sample, :decembershot)
module LeafSample {
    const MONTH = 12;
}
