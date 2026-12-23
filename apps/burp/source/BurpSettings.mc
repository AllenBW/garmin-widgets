import Toybox.Application;
import Toybox.Lang;
import Toybox.System;

// The timings as the phone or the watch's own menu set them
// (Application.Properties, in minutes) made into a BurpPlan, and the unit
// a bottle is measured in
module BurpSettings {

    // What each menu row steps through: the burp in seconds, the rest in
    // minutes; 0 is off (for a side: count up)
    const BURP_SECONDS = [30, 60, 90, 120, 180, 240, 300] as Array<Number>;
    const BURP_EVERY = [0, 5, 10] as Array<Number>;
    const SIDE_TIMES = [0, 5, 8, 10, 12, 15, 20] as Array<Number>;
    // and the phone's lists for these (settings.xml), so a watch without the
    // phone's settings (sideloaded, or in review) has them all: the review, 2026-12-05
    const UPRIGHT = [0, 10, 20, 30] as Array<Number>;
    const FEED_EVERY = [0, 150, 180, 240] as Array<Number>;
    const NIGHT = [0, 1, 2] as Array<Number>;

    function minutes(key as String, fallback as Number) as Number {
        var v = null;
        try {
            v = Properties.getValue(key);
        } catch (e) {
            // an older install without this setting
        }
        return (v instanceof Number && v >= 0) ? v : fallback;
    }

    function plan() as BurpPlan {
        var plan = new BurpPlan();
        plan.burpTry = minutes("BurpSeconds", plan.burpTry);
        plan.sideTime = [minutes("LeftTime", 0) * 60, minutes("RightTime", 0) * 60] as Array<Number>;
        plan.burpEvery = minutes("BurpEvery", plan.burpEvery / 60) * 60;
        plan.sideNote = minutes("SideNote", plan.sideNote / 60) * 60;
        plan.feedNote = minutes("FeedNote", plan.feedNote / 60) * 60;
        plan.bottleMid = minutes("BottleMid", plan.bottleMid / 60) * 60;
        plan.bottleNote = minutes("BottleNote", plan.bottleNote / 60) * 60;
        if (plan.burpTry == 0) {
            plan.burpTry = 60;      // a burp with no time to try is not one
        }
        return plan;
    }

    // The next of `steps` after the setting's value, saved; returns it
    function step(key as String, steps as Array<Number>, fallback as Number) as Number {
        var at = steps.indexOf(minutes(key, fallback));
        var next = steps[(at + 1) % steps.size()];
        Properties.setValue(key, next);
        return next;
    }

    // Ounces rather than millilitres: the setting, or with it on Auto the
    // watch's own weight unit, as Lib.Device keeps the watch's settings
    // (History asks for every line with an amount, and the asking is 27 ms
    // on the fēnix 8)
    function ounces() as Boolean {
        var unit = BurpText.units();
        if (unit == 0) {
            return Lib.Device.settings().weightUnits == System.UNIT_STATUTE;
        }
        return unit == 2;
    }

    function burpTryLabel() as String {
        var s = minutes("BurpSeconds", 120);
        if (s < 60) {
            return s.toString() + " seconds";
        }
        return (s / 60).toString() + ((s % 60 == 30) ? "½" : "") + " min";
    }

    // "Count up", "10 min": a side's time
    function sideLabel(key as String) as String {
        var m = minutes(key, 0);
        return (m == 0) ? "Count up" : m.toString() + " min, counting down";
    }

    function pauseTapLabel() as String {
        return (minutes("PauseTap", 0) == 1) ? "One tap on her letter" : "A double tap on her letter";
    }

    function uprightLabel() as String {
        var m = minutes("Upright", 0);
        return (m == 0) ? "Off" : m.toString() + " min after a feed";
    }

    function feedEveryLabel() as String {
        var m = minutes("FeedEvery", 0);
        if (m == 0) {
            return "Off";
        }
        return (m / 60).toString() + ((m % 60 == 30) ? "½" : "") + " h after the last began";
    }

    function nightLabel() as String {
        var n = minutes("Night", 0);
        return (n == 1) ? "Always" : ((n == 2) ? "Never" : "From 9 pm to 7 am");
    }

    function burpEveryLabel() as String {
        var every = minutes("BurpEvery", 0);
        return (every == 0) ? "At the switch only" : "Also every " + every.toString() + " min";
    }
}
