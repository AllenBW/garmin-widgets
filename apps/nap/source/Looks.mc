// Installed by designs/gen_texture.py from designs/texture/mc/Looks.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;

// Which palette the face wears. Every colouring and every look is a palette
// (Face.rest, Face.lifts): the colourings first (the Colour setting), then
// high visibility in orange, blue and green, then low light. The look
// (Lib.Look) says which: your settings is the colouring chosen, and a new
// one each day is the colourings in turn.
//
// A press and hold steps through all of them in one round: the colourings,
// then the looks, and back to the first colouring. The phone app's list,
// the menu on the watch and the watch face editor write the same two
// settings, and whichever was used last is what the face shows: a
// colouring chosen anywhere puts the look back to your settings, so the
// choice is seen.
module Looks {

    const COLOUR = "Colour";             // the colouring's property
    const COLOUR_SEEN = "ColourSaid";    // in storage: the colouring when last taken up ("ColourSeen" until
                                         // 2026-12-23, kept only while the face ran),
    const MODE_SEEN = "ModeSeen";        // the look then,
    const STYLE_SEEN = "StyleSeen";      // and the editor's style

    // The colouring as set
    function colour() as Number {
        var v = null;
        try {
            v = Application.Properties.getValue(COLOUR);
        } catch (e) {
            v = null;
        }
        return (v instanceof Number && v >= 0 && v < Face.LOOKS) ? v : Face.OPENS;
    }

    // The palette for a look, a colouring and a day
    function index(mode as Number, colour as Number, day as Number) as Number {
        switch (mode) {
            case Lib.Look.BRIGHT:       return Face.LOOKS;
            case Lib.Look.BRIGHT_BLUE:  return Face.LOOKS + 1;
            case Lib.Look.BRIGHT_GREEN: return Face.LOOKS + 2;
            case Lib.Look.LOW:          return Face.LOOKS + 3;
            case Lib.Look.DAILY:        return Lib.Look.dayOf(day, Face.LOOKS);
        }
        return colour;
    }

    // The palette on now
    function palette() as Number {
        return index(Lib.Look.mode(), colour(), day());
    }

    (:live)
    function day() as Number {
        return Lib.Look.today();
    }

    // A capture's day: one whose colouring is the one after the face opens in, so the daily look's picture is
    // never the face as it comes (Scales' was, on the day it was captured: a review, 2026-12-19)
    (:sample)
    function day() as Number {
        return Face.OPENS + 1;
    }

    // What a hold steps to, from this look and colouring: [the look, the
    // colouring]. The colourings in turn from the one the face opens in,
    // then the looks in Lib.Look's order, then that colouring again.
    function after(mode as Number, colour as Number) as [Number, Number] {
        // the colourings from the one the face opens in, round to the one before it (a face that opens
        // in its last colouring went from it straight to the looks: a review, 2026-12-18)
        var last = (Face.OPENS + Face.LOOKS - 1) % Face.LOOKS;
        if (mode == Lib.Look.YOURS && colour != last) {
            return [Lib.Look.YOURS, (colour + 1) % Face.LOOKS];
        }
        var order = Lib.Look.ORDER;
        var next = order[(order.indexOf(mode) + 1) % order.size()];
        return [next, (next == Lib.Look.YOURS) ? Face.OPENS : colour];
    }

    // A press and hold: the next of the round
    function held() as Void {
        var mode = Lib.Look.mode();
        var to = after(mode, colour());
        if (to[0] != mode) {
            // Lib.Look.next() is the look after this one: the round's own order
            Lib.Look.next();
        }
        put(to[1]);
        seen();
    }

    function put(colour as Number) as Void {
        try {
            Application.Properties.setValue(COLOUR, colour);
        } catch (e) {
        }
    }

    // Both settings as they now stand
    function seen() as Void {
        Application.Storage.setValue(COLOUR_SEEN, colour());
        Application.Storage.setValue(MODE_SEEN, Lib.Look.mode());
    }

    // Your settings again: a colouring was chosen, and is to be seen
    function yours() as Void {
        Application.Storage.setValue(Lib.Look.KEY, Lib.Look.YOURS);
        Application.Storage.setValue(Lib.Look.SEEN, Lib.Look.YOURS);
        try {
            Application.Properties.setValue(Lib.Look.KEY, Lib.Look.YOURS);
        } catch (e) {
        }
    }

    // The phone app or the menu on the watch changed something: a new look
    // is the look; a new colouring with the look left alone is shown, in
    // your settings
    function changedOnPhone() as Void {
        Lib.Look.changedOnPhone();
        var was = Application.Storage.getValue(COLOUR_SEEN);
        var mode = Application.Storage.getValue(MODE_SEEN);
        var same = !(mode instanceof Number) || mode == Lib.Look.mode();
        if (same && ((was instanceof Number && was != colour()) || COLOUR.equals(Lib.Look.picked))) {
            yours();
        }
        seen();
    }

    // From a start: a look chosen on the phone while the face was not running is taken up by Lib.Look.mode();
    // a colouring chosen there is seen at once in your settings, and in any other look puts it back to them,
    // as when the face runs (Connect IQ calls onSettingsChanged only while it does). The record is read only
    // in a look that is not your settings, and written only when something was chosen.
    function started() as Void {
        var mode = Lib.Look.mode();
        if (mode == Lib.Look.YOURS) {
            return;
        }
        var was = Application.Storage.getValue(COLOUR_SEEN);
        if (!(was instanceof Number) || was != colour() || !mode.equals(Application.Storage.getValue(MODE_SEEN))) {
            changedOnPhone();
        }
    }

    // The editor's style, a colouring; null where there is none. (Asked in this form, the watch's
    // having an editor tested first, so a capture's build can skip it: the simulator reports the
    // editor's defaults, which would hide the settings a capture is made with.)
    function style() as Number? {
        var style = null;
        if (Application has :WatchFaceConfig) {
            try {
                var config = WatchFaceConfig.getSettings(null);
                style = (config != null) ? config.styleId : null;
            } catch (e) {
                style = null;
            }
        }
        return (style instanceof Number && style >= 0 && style < Face.LOOKS) ? style : null;
    }

    // The watch face editor changed something
    function changedInEditor() as Void {
        edited(style());
    }

    // The editor now shows this style: a new one is the colouring, in your
    // settings. The first one seen is new where it is not the style the
    // editor comes with, the colouring the face opens in: a watch reports
    // that before anyone has used it, and anything else was picked.
    function edited(style as Number?) as Void {
        if (style == null) {
            return;
        }
        var was = Application.Storage.getValue(STYLE_SEEN);
        Application.Storage.setValue(STYLE_SEEN, style);
        if (((was instanceof Number) ? was : Face.OPENS) != style) {
            put(style);
            yours();
            seen();
        }
    }

    // The name a hold shows for a moment: the colouring's, or the look's
    function title(names as Array<String>) as String {
        return titleOf(Lib.Look.mode(), colour(), names);
    }

    function titleOf(mode as Number, colour as Number, names as Array<String>) as String {
        if (mode == Lib.Look.YOURS) {
            return names[colour % names.size()].toUpper();
        }
        var upper = [] as Array<String>;
        for (var i = 0; i < names.size(); i++) {
            upper.add(names[i].toUpper());
        }
        return Lib.Look.title(mode, upper);
    }
}
