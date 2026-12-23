import Toybox.Application;
import Toybox.Lang;
import Toybox.System;

// The words, shared by the app, the glance and the notifications the
// background service posts (which cannot load string resources that are
// not scoped to it, so the cues' words live here)
(:glance, :background)
module BurpText {

    function side(which as Number) as String {
        if (which == SIDE_BOTTLE) {
            return "Bottle";
        }
        return (which == SIDE_LEFT) ? "Left" : "Right";
    }

    // "48 min", "1 h 20", "2 d": how long, to the minute
    function span(seconds as Number) as String {
        var minutes = (seconds < 0) ? 0 : seconds / 60;
        if (minutes < 60) {
            return minutes.toString() + " min";
        }
        if (minutes < 24 * 60) {
            return (minutes / 60).toString() + " h " + (minutes % 60).format("%02d");
        }
        return (minutes / (24 * 60)).toString() + " d";
    }

    // "12:05": a running timer
    function timer(seconds as Number) as String {
        if (seconds < 0) {
            seconds = 0;
        }
        return (seconds / 60).toString() + ":" + (seconds % 60).format("%02d");
    }

    // What a cue says: [the line, the longer one under it]
    function cue(which as Number, on as Number, minutes as Number) as [String, String] {
        if (which == CUE_BURP_DUE) {
            return ["Time to try a burp", (on == SIDE_BOTTLE) ? "About the middle of the bottle." : "Then carry on."];
        }
        if (which == CUE_SIDE_LONG) {
            return [minutes.toString() + " min on the " + side(on).toLower(), "Switch when she is ready."];
        }
        if (which == CUE_FEED_LONG) {
            return ["Still feeding?", minutes.toString() + " minutes so far."];
        }
        if (which == CUE_BURP_TRIED) {
            return ["No burp is fine", "Back to feeding when she is ready."];
        }
        if (which == CUE_SIDE_TIME) {
            return [minutes.toString() + " min on the " + side(on).toLower(), "Burp and switch when she is ready."];
        }
        if (which == CUE_MILK_OLD) {
            return [(minutes <= 60) ? "Formula: an hour since the first sip" : "Milk: 2 hours since the first sip",
                    "Throw out what is left in the bottle."];
        }
        return ["", ""];
    }

    // An amount as the watch shows it: "90 ml", "3 oz", "3.5 oz" (30 ml to
    // the ounce, the sources' own rounding); here so the glance has it
    function amount(ml as Number, ounces as Boolean) as String {
        if (!ounces) {
            return ml.toString() + " ml";
        }
        var halves = (ml * 2 + 15) / 30;
        return (halves / 2).toString() + ((halves % 2 == 1) ? ".5" : "") + " oz";
    }

    // Ounces rather than millilitres: the setting, or with it on Auto the
    // watch's own weight unit (asked of the watch here, as the background
    // service must; the app takes the watch's from BurpSettings.ounces)
    function ounces() as Boolean {
        var unit = units();
        if (unit == 0) {
            return System.getDeviceSettings().weightUnits == System.UNIT_STATUTE;
        }
        return unit == 2;
    }

    // The Units setting: 0 Auto (the watch's), 1 millilitres, 2 ounces
    function units() as Number {
        var unit = null;
        try {
            unit = Properties.getValue("Units");
        } catch (e) {
            // an older install
        }
        return (unit instanceof Number) ? unit : 0;
    }
}
