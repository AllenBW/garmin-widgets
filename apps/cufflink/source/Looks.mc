// Installed by designs/gen_classic.py from designs/classic/mc/Looks.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;

// What the face is drawn with: a finish of the dial, or a look's (Lib.Look)
class Paper {
    var finish as Number = 0;                  // the dial's picture; -1: none, the dial drawn on black
    var ground as Number = 0x000000;           // the dial's own colour, till its picture is in
    var ink as Number = 0xFFFFFF;              // the minutes painted on it
    var marks as Array<Number> = Face.WHITE;   // the markers' metal (Light.tone)
    var hands as Array<Number> = Face.WHITE;   // the hands'
    var pin as Array<Number> = Face.WHITE;     // the pin's through them
    var edge as Number = 0x000000;             // the hands' dark edge,
    var rim as Float = 0.0022;                 // and how wide it is
    var second as Number = 0xFFFFFF;
    var glow as Number = -1;                   // the lume by day, or the inlay's colour; -1: none
    var line as Number = 0xFFFFFF;             // standby's
    var depth as Boolean = true;               // shadows

    function initialize() {
    }
}

// The settings, from whichever of the phone, the watch's own menu, the watch
// face editor and the hold was used last
module Looks {

    const COLOUR = "Colour";                   // the dial
    const SECONDS = "Seconds";                 // the second hand: Seconds' SWEEP, TICK, OFF

    // A setting's choice, the first where none is made or it is out of range
    function number(key as String, count as Number) as Number {
        var v = null;
        try {
            v = Application.Properties.getValue(key);
        } catch (e) {
            v = null;
        }
        return (v instanceof Number && v >= 0 && v < count) ? v : 0;
    }

    // The dial chosen: the editor keeps it as its style
    function finish() as Number {
        var out = number(COLOUR, Face.FINISHES);
        if (Application has :WatchFaceConfig) {
            var its = Lib.Whose.editors([COLOUR] as Array<String>, [Lib.Whose.STYLE] as Array<Number>);
            var config = its[0] ? WatchFaceConfig.getSettings(null) : null;
            var style = (config != null) ? config.styleId : null;
            if (style != null && style >= 0 && style < Face.FINISHES) {
                out = style;
            }
        }
        return out;
    }

    // The dial the editor holds, whoever's the dial is now. Where it holds
    // none yet it is the first, the one the editor comes with; so too on a
    // watch with no editor
    function style() as Number {
        if (!(Application has :WatchFaceConfig)) {
            return 0;
        }
        var config = WatchFaceConfig.getSettings(null);
        var style = (config != null) ? config.styleId : null;
        return (style != null) ? style : 0;
    }

    function seconds() as Number {
        return number(SECONDS, 3);
    }

    function changedOnPhone() as Void {
        Lib.Look.changedOnPhone();
        Lib.Whose.changedOnPhone();
    }

    // The look's name, for the moment after a hold
    function title() as String {
        return Lib.Look.title(Lib.Look.mode(), Face.NAMES);
    }

    // The colour of a dial's painted numerals: its ink; in a look with a black
    // dial the markers', for low light's ink is too dim to read an hour by
    function figures(paper as Paper) as Number {
        return (paper.finish < 0) ? Light.tone(0.6, paper.marks) : paper.ink;
    }

    // What the look on now is drawn with. High visibility is the same watch
    // with a black dial, white hands and one fluorescent colour; low light
    // the same in warm cream, both without shadows, which only cost contrast.
    function paper() as Paper {
        var mode = Lib.Look.mode();
        if (Lib.Look.bright(mode)) {
            var p = new Paper();
            p.finish = -1;
            p.second = Lib.Look.blaze(mode);
            p.glow = Face.LIT ? 0xFFFFFF : -1;             // an inlay would only thin the hands
            p.pin = Face.DARK;
            p.rim = 0.0060;                    // white on white: black round the hands parts them from the marks
            p.depth = false;
            return p;
        }
        if (mode == Lib.Look.LOW) {
            var p = new Paper();
            p.finish = -1;
            p.ink = Face.EMBER_INK;
            p.marks = Face.EMBER;
            p.hands = Face.EMBER;
            p.pin = Face.DARK;
            p.second = Face.EMBER_SECOND;
            p.glow = Face.LIT ? Face.EMBER_GLOW : -1;
            p.line = 0xA0855F;
            p.rim = 0.0060;
            p.depth = false;
            return p;
        }
        return Face.paper((mode == Lib.Look.DAILY) ? Lib.Look.day(Face.FINISHES) : finish());
    }
}
