import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

module Lib {

    // What the Garden faces share (design #83): the plants of a region grow
    // with the day's steps through nine pictures, six up to the goal and
    // three past it, and the six that are out turn over by one each day.
    // What "steps" are is a setting (measure: steps, floors, active
    // minutes or the hours). This is the arithmetic of that (designs/gen_garden_plants.py is the
    // same in Python, and bakes the pictures), the two settings every one
    // of them has (the region and the time's colour, each from the phone
    // app, the menu on the watch or the watch face editor, whichever was
    // changed last) and what each look (Lib.Look; link :look too) makes of
    // the time's colour. Each face draws its own garden.
    (:garden)
    module Garden {

        const GROWTH = 6;        // pictures 0 to 5: the day's steps up to the goal
        const FLOWER = 3;        // pictures 6 to 8: past it, to one and a half goals
        const STAGES = 9;
        const SHOWN = 6;         // plants out at once

        // The picture for the day's steps: one more each fifth of the goal,
        // the sixth at the goal itself, then one each sixth of a goal past it
        function stage(steps as Number, goal as Number) as Number {
            if (goal <= 0 || steps <= 0) {
                return 0;
            }
            if (steps < goal) {
                return ((steps.toLong() * (GROWTH - 1)) / goal).toNumber();
            }
            var past = (((steps - goal).toLong() * FLOWER * 2) / goal).toNumber();
            return GROWTH - 1 + ((past > FLOWER) ? FLOWER : past);
        }

        // The picture standby outlines: how far the plant has grown, without
        // its flowers, fruit and visitors (their outlines light too much)
        function resting(k as Number) as Number {
            return (k < GROWTH) ? k : GROWTH - 1;
        }

        // The six of a region's `count` plants that are out on day `day`:
        // the list turned over by one each day, so a region with more than
        // six rests one a day
        function lineup(count as Number, day as Number) as Array<Number> {
            var out = [] as Array<Number>;
            if (count <= 0) {
                return out;
            }
            var first = ((day % count) + count) % count;
            for (var i = 0; i < SHOWN && i < count; i++) {
                out.add((first + i) % count);
            }
            return out;
        }

        // Today as a count of days, the same all day long: the wearer's own
        // date (Look.today(); Time.today() / 86400 fell a day behind east of
        // UTC, and once a year repeated a day where summer time crosses it)
        function today() as Number {
            return Look.today();
        }

        // ------------------------------------------------- what makes it grow

        // What the garden grows with (the owner, 2026-12-14: "I'd also like
        // to change what makes the gardens grow. That should be a
        // setting"): the day's steps against a goal the wearer may set,
        // its floors climbed or its active minutes against the watch's own
        // goals, or nothing the wearer does, the hours of the day. All from
        // ActivityMonitor and the clock: no permission.
        enum { STEPS, FLOORS, MINUTES, HOURS }
        const SOURCES = 4;
        const GROWS_KEY = "Grows";
        const TARGET_KEY = "Target";     // the steps' goal; 0 the watch's own
        const DAWN = 360;                // the hours: the garden starts at 6:00, is grown at
        const DAYLIGHT = 600;            // 16:00, and flowers an hour a stage: the last at 19:00
        const BLOOM = 60;                // (at a sixth of the day a stage it came at 21:00, an hour
                                         // into a clock face's evening: its visitors were never seen by day)

        // [how far, the goal] for a source, from what the watch says.
        // Floors and active minutes fall back to the steps on a watch that
        // has no goal for them (no barometer; no intensity minutes). A day's
        // active minutes are held to a seventh of the week's goal.
        function measure(source as Number, target as Number, steps as Number?, stepGoal as Number?, floors as Number?,
                         floorGoal as Number?, minutes as Number?, weekGoal as Number?, minuteOfDay as Number) as [Number, Number] {
            if (source == HOURS) {
                var since = minuteOfDay - DAWN;
                if (since > DAYLIGHT) {          // past 16:00: a stage each BLOOM minutes, as stage() counts a sixth of the goal
                    since = DAYLIGHT + (since - DAYLIGHT) * DAYLIGHT / (FLOWER * 2 * BLOOM);
                }
                return [(since > 0) ? since : 0, DAYLIGHT];
            }
            if (source == FLOORS && floorGoal != null && floorGoal > 0) {
                return [(floors != null) ? floors : 0, floorGoal];
            }
            if (source == MINUTES && weekGoal != null && weekGoal > 0) {
                return [(minutes != null) ? minutes : 0, (weekGoal + 6) / 7];
            }
            var goal = (target > 0) ? target : ((stepGoal != null) ? stepGoal : 0);
            return [(steps != null) ? steps : 0, goal];
        }

        // The same, read now. In wheelchair mode the steps and their goal
        // are zeroes and the pushes hold the day's count and goal instead
        // (the SDK), and the garden grows with them; only the watches with
        // that mode (the Venu 3 and 4, the vívoactive 6) have the pushes
        function read(source as Number, target as Number) as [Number, Number] {
            var info = ActivityMonitor.getInfo();
            var clock = System.getClockTime();
            var steps = info.steps;
            var stepGoal = info.stepGoal;
            if ((info has :pushes) && (info has :pushGoal) && wheeled(steps, stepGoal, info.pushes, info.pushGoal)) {
                steps = info.pushes;
                stepGoal = info.pushGoal;
            }
            var floors = (info has :floorsClimbed) ? info.floorsClimbed : null;
            var floorGoal = (info has :floorsClimbedGoal) ? info.floorsClimbedGoal : null;
            var minutes = null;
            var weekGoal = null;
            if (info has :activeMinutesDay) {
                var active = info.activeMinutesDay;
                minutes = (active != null) ? active.total : null;
                weekGoal = info.activeMinutesWeekGoal;
            }
            return measure(source, target, steps, stepGoal, floors, floorGoal, minutes, weekGoal,
                           clock.hour * 60 + clock.min);
        }

        // Whether the day's count is the pushes (wheelchair mode): the steps
        // and their goal zeroes, and the pushes or their goal counted. The
        // same test as Lib.Slots.wheeled, here too because a garden with no
        // readings links no slots
        function wheeled(steps as Number?, goal as Number?, pushes as Number?, pushGoal as Number?) as Boolean {
            return (steps == null || steps == 0) && (goal == null || goal == 0)
                && ((pushes != null && pushes > 0) || (pushGoal != null && pushGoal > 0));
        }

        // The two settings: [what it grows with, the steps' goal]
        function grows() as [Number, Number] {
            var source = property(GROWS_KEY);
            var target = property(TARGET_KEY);
            return [(source >= 0 && source < SOURCES) ? source : STEPS, (target > 0) ? target : 0];
        }

        // ---------------------------------------------------- the time's colour

        // The time's colours a wearer may choose (Lib.Config.DATA's five:
        // Bone, Silver, Sand, Ice, Blush)
        const TIME = [0xF2ECE2, 0xB4BAC2, 0xE6CFA0, 0xCFE6FF, 0xF8D2D8] as Array<Number>;
        const DATE = 0.78;       // the date: the time's colour at this
        const HOLLOW = 0.95;     // standby's hollow time

        // The time's colour as the look has it: the wearer's, white in the
        // high visibility looks, cream in low light, the next of the five
        // each day in the daily one
        function ink(look as Number, time as Number, day as Number) as Number {
            if (Lib.Look.bright(look)) {
                return Lib.Look.WHITE;
            }
            if (look == Lib.Look.LOW) {
                return Lib.Look.CREAM;
            }
            if (look == Lib.Look.DAILY) {
                return TIME[((day % TIME.size()) + TIME.size()) % TIME.size()];
            }
            return TIME[(time >= 0 && time < TIME.size()) ? time : 0];
        }

        // The date's colour: the look's own in the high visibility looks,
        // else the time's, quieter
        function dateInk(look as Number, time as Number, day as Number) as Number {
            if (Lib.Look.bright(look)) {
                return Lib.Look.blaze(look);
            }
            return scale(ink(look, time, day), DATE);
        }

        // A colour at `f` of its brightness
        function scale(color as Number, f as Float) as Number {
            var r = (((color >> 16) & 0xFF) * f).toNumber();
            var g = (((color >> 8) & 0xFF) * f).toNumber();
            var b = ((color & 0xFF) * f).toNumber();
            r = (r > 255) ? 255 : r;
            g = (g > 255) ? 255 : g;
            b = (b > 255) ? 255 : b;
            return (r << 16) | (g << 8) | b;
        }

        // ------------------------------------------- which was changed last

        // Two settings, the region and the time's colour, each in the phone
        // app (and the menu on the watch, which writes the same properties)
        // and in the watch face editor (its style; its accent colour), each
        // taking the place it was changed last on its own, as Ridge's do
        // (apps/ridge/source/Sets.mc). In Storage: [region, time] as each
        // source had them when last looked at, and which the editor holds
        // (true) rather than the phone. (Lib.Config would need the
        // complications permission, which a face with no readings has no
        // use for.)
        const KEY = "Region";
        const TIME_KEY = "Colour";
        const ED_SEEN = "EdSeen";
        const PH_SEEN = "PhSaid";      // "PhSeen" until 2026-12-23, kept only while the face ran: not to be compared with
        const TAKE = "EdTake";

        // The editor's [style, time colour] (-1 where it says nothing)
        function editor() as Array<Number> {
            var out = [-1, -1] as Array<Number>;
            if (Application has :WatchFaceConfig) {
                var config = WatchFaceConfig.getSettings(null);
                if (config != null) {
                    var style = config.styleId;
                    if (style != null) {
                        out[0] = style;
                    }
                    var picked = config.accentColor;
                    if (picked != null && picked.color != null) {
                        out[1] = timeIndex(picked.color as Number);
                    }
                }
            }
            return out;
        }

        // The phone's (or the watch menu's) [region, time colour]
        function phone() as Array<Number> {
            return [property(KEY), property(TIME_KEY)] as Array<Number>;
        }

        function property(key as String) as Number {
            try {
                var value = Application.Properties.getValue(key);
                return (value instanceof Number) ? value : 0;
            } catch (e) {
                return 0;
            }
        }

        // An editor colour as a time choice: its place in TIME, 0 for any other
        function timeIndex(colour as Number) as Number {
            for (var i = 0; i < TIME.size(); i++) {
                if (TIME[i] == colour) {
                    return i;
                }
            }
            return 0;
        }

        // The first time: what each source says now is what it was last
        // seen saying, and both settings are the phone's
        function prime() as Void {
            if (Application.Storage.getValue(TAKE) instanceof Array) {   // written last: the others are there
                return;
            }
            Application.Storage.setValue(ED_SEEN, editor() as Array<Application.Storage.ValueType>);
            Application.Storage.setValue(PH_SEEN, phone() as Array<Application.Storage.ValueType>);
            Application.Storage.setValue(TAKE, [false, false] as Array<Application.Storage.ValueType>);
        }

        // From onWatchFaceConfigEdited: the settings the editor changed are its
        function changedInEditor() as Void {
            prime();
            var now = editor();
            var seen = Application.Storage.getValue(ED_SEEN) as Array<Number>;
            var take = Application.Storage.getValue(TAKE) as Array<Boolean>;
            for (var i = 0; i < 2; i++) {
                if (now[i] >= 0 && now[i] != seen[i]) {
                    take[i] = true;
                }
            }
            Application.Storage.setValue(ED_SEEN, now as Array<Application.Storage.ValueType>);
            Application.Storage.setValue(TAKE, take as Array<Application.Storage.ValueType>);
            Application.Storage.setValue(PH_SEEN, phone() as Array<Application.Storage.ValueType>);     // what the phone's list says as the editor takes it (given)
        }

        // From onSettingsChanged: the phone app or the menu on the watch;
        // the settings it changed are its, and a look chosen there wins
        // over the last hold
        function changedOnPhone() as Void {
            Lib.Look.changedOnPhone();
            prime();
            var now = phone();
            var seen = Application.Storage.getValue(PH_SEEN);
            if (!(seen instanceof Array)) {
                seen = now;
            }
            var take = Application.Storage.getValue(TAKE) as Array<Boolean>;
            for (var i = 0; i < 2; i++) {
                if (!now[i].equals(seen[i]) || ((i == 0) ? KEY : TIME_KEY).equals(Lib.Look.picked)) {
                    take[i] = false;            // moved, or picked in the watch's menu where it already stood
                }
            }
            Application.Storage.setValue(PH_SEEN, now as Array<Application.Storage.ValueType>);
            Application.Storage.setValue(TAKE, take as Array<Application.Storage.ValueType>);
        }

        // Both settings as chosen, [region, time colour], from one read of
        // the store (a read is 5 to 12 ms on the fēnix 8, and a start pays
        // for each); `regions` is how many the face has
        function chosen(regions as Number) as [Number, Number] {
            var take = Application.Storage.getValue(TAKE);
            if (!(take instanceof Array)) {          // the first time: prime, then read what it wrote
                prime();
                take = Application.Storage.getValue(TAKE);
            }
            var taken = given(take as Array<Boolean>);
            return [pick(0, regions, taken), pick(1, TIME.size(), taken)];
        }

        // The settings the editor holds, less any the phone has moved since: that
        // one is the phone's again. Asked at every look, so at a start too: Connect
        // IQ calls onSettingsChanged only while the face runs. The phone's record is
        // read only while the editor holds one, and written only when it lets go.
        function given(take as Array<Boolean>) as Array<Boolean> {
            if (!take[0] && !take[1]) {
                return take;
            }
            var now = phone();
            var seen = Application.Storage.getValue(PH_SEEN);
            if (!(seen instanceof Array)) {            // the first look since the record began: as it stands, nothing let go
                Application.Storage.setValue(PH_SEEN, now as Array<Application.Storage.ValueType>);
                return take;
            }
            var moved = false;
            for (var i = 0; i < 2; i++) {
                if (take[i] && (seen[i] as Number) != now[i]) {
                    take[i] = false;
                    moved = true;
                }
            }
            if (moved) {
                Application.Storage.setValue(TAKE, take as Array<Application.Storage.ValueType>);
                Application.Storage.setValue(PH_SEEN, now as Array<Application.Storage.ValueType>);
            }
            return take;
        }

        function pick(i as Number, count as Number, take as Array<Boolean>) as Number {
            var value = phone()[i];
            if (take[i]) {
                var ed = editor()[i];
                if (ed >= 0) {
                    value = ed;
                }
            }
            return (value >= 0 && value < count) ? value : 0;
        }
    }
}
