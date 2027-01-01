import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;

// Fathom's colours: the sets (Land.SETS, and any that Extras adds), which
// one is chosen, the time's colour apart from the set, and what each look
// (Lib.Look) makes of them. A set is the sea from far to near and the time
// (FAR is the surface, MIDDLE the floor's far line, FORE its middle line,
// NEAR its near one: Ridge's names, so a face built on any of them reads
// them alike); the light stays amber by day and blue-grey by the Moon in
// all of them.
//
// Two settings, each in the phone app (and the menu on the watch) and in
// the editor (its style, and its accent colour for the time): each takes
// the place it was changed last, on its own, so an editor edit of the set
// leaves the time's colour as it was, and the reverse (designs/pro/REVIEW-1.md
// fix 1). Kept here rather than through Lib.Config, which needs the
// complications permission this face has no use for.
module Sets {

    enum { FAR, MIDDLE, FORE, NEAR, TIME }

    const KEY = "Colours";       // the phone's setting for the set; the editor's is its style
    const TIME_KEY = "TimeColour";   // the phone's for the time; the editor's is its accent colour
    // [set, time] as each source had them when last looked at, and which the
    // editor holds (true) rather than the phone
    const ED_SEEN = "EdSeen";
    const PH_SEEN = "PhSaid";      // "PhSeen" until 2026-12-23, kept only while the face ran: not to be compared with
    const TAKE = "EdTake";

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

    // ------------------------------------------------------------ which was changed last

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

    // The phone's (or the watch menu's) [set, time colour]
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

    // An editor colour as a time choice: 0 the set's own, i + 1 for
    // Land.TIME_COLOURS[i]
    function timeIndex(colour as Number) as Number {
        for (var i = 0; i < Land.TIME_COLOURS.size(); i++) {
            if (Land.TIME_COLOURS[i] == colour) {
                return i + 1;
            }
        }
        return 0;
    }

    // The first time: what each source says now is what it was last seen
    // saying, and the phone holds both
    function prime() as Void {
        if (Application.Storage.getValue(TAKE) instanceof Array) {   // written last: the others are there
            return;
        }
        if (!(Application.Storage.getValue(ED_SEEN) instanceof Array)) {
            Application.Storage.setValue(ED_SEEN, editor() as Array<Application.Storage.ValueType>);
        }
        if (!(Application.Storage.getValue(PH_SEEN) instanceof Array)) {
            Application.Storage.setValue(PH_SEEN, phone() as Array<Application.Storage.ValueType>);
        }
        if (!(Application.Storage.getValue(TAKE) instanceof Array)) {
            Application.Storage.setValue(TAKE, [false, false] as Array<Application.Storage.ValueType>);
        }
    }

    // From onWatchFaceConfigEdited: the settings the editor changed are its.
    // One changed there is to show as it is chosen, so where the look that
    // is on draws its own in that setting's place (the day's set; high
    // visibility's and low light's colours, the time's too), the wearer's
    // own look goes on. Only for a setting that moved: the editor sends an
    // event as its pages open, with nothing chosen
    function changedInEditor() as Void {
        prime();
        var now = editor();
        var seen = Application.Storage.getValue(ED_SEEN) as Array<Number>;
        var take = Application.Storage.getValue(TAKE) as Array<Boolean>;
        for (var i = 0; i < 2; i++) {
            if (now[i] >= 0 && now[i] != seen[i]) {
                take[i] = true;
                var look = Lib.Look.mode();
                if (look != Lib.Look.YOURS && (i == 0 || look != Lib.Look.DAILY)) {
                    Lib.Look.take(Lib.Look.YOURS);
                }
            }
        }
        Application.Storage.setValue(ED_SEEN, now as Array<Application.Storage.ValueType>);
        Application.Storage.setValue(TAKE, take as Array<Application.Storage.ValueType>);
        Application.Storage.setValue(PH_SEEN, phone() as Array<Application.Storage.ValueType>);     // what the phone's list says as the editor takes it (given)
    }

    // From onSettingsChanged: the phone app or the menu on the watch; the
    // settings it changed are its
    function changedOnPhone() as Void {
        Lib.Look.changedOnPhone();
        prime();
        var take = given(Application.Storage.getValue(TAKE) as Array<Boolean>);     // what moved is let go of
        var i = KEY.equals(Lib.Look.picked) ? 0 : 1;
        if (take[i] && (i == 0 || TIME_KEY.equals(Lib.Look.picked))) {              // picked in the watch's menu where it already stood
            take[i] = false;
            Application.Storage.setValue(TAKE, take as Array<Application.Storage.ValueType>);
        }
    }

    // Setting i (0 the set, 1 the time) as chosen: the phone's, or the
    // editor's where it was changed there last; `count` its choices. For the
    // tests, as the two below: the face asks for both at once
    (:debug)
    function choice(i as Number, count as Number) as Number {
        prime();
        return pick(i, count, given(Application.Storage.getValue(TAKE) as Array<Boolean>));
    }

    // Both settings as chosen, [set, time], from one read of the store (a
    // read is 5 to 12 ms on the fēnix 8, and a start pays for each)
    function both(count as Number) as [Number, Number] {
        var take = Application.Storage.getValue(TAKE);
        if (!(take instanceof Array)) {          // the first time: prime, then read what it wrote
            prime();
            take = Application.Storage.getValue(TAKE);
        }
        take = given(take as Array<Boolean>);
        return [pick(0, count, take), pick(1, Land.TIME_COLOURS.size() + 1, take)];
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

    // The set chosen, of `count`
    (:debug)
    function chosen(count as Number) as Number {
        return choice(0, count);
    }

    // The time's colour chosen: 0 the set's own, else Land.TIME_COLOURS[it - 1]
    (:debug)
    function timeChosen() as Number {
        return choice(1, Land.TIME_COLOURS.size() + 1);
    }

    // ------------------------------------------------------------ the sets

    // Every set: the face's own, then Extras'
    function all() as Array<Array<Number>> {
        var out = [] as Array<Array<Number>>;
        out.addAll(Land.SETS);
        var more = Extras.looks();
        for (var i = 0; i < more.size(); i++) {
            var m = more[i];
            out.add([m[1] as Number, m[2] as Number, m[3] as Number, m[4] as Number, m[5] as Number] as Array<Number>);
        }
        return out;
    }

    function names() as Array<String> {
        var out = [] as Array<String>;
        out.addAll(Land.NAMES);
        var more = Extras.looks();
        for (var i = 0; i < more.size(); i++) {
            out.add(more[i][0] as String);
        }
        return out;
    }

    // [surface, far, middle, near, time] as the look has them: your set, a
    // high visibility colour under white, low light's warm cream, or the
    // day's set; with your look and the daily one, the time in its own
    // colour where one is chosen (time: 0 the set's own). High visibility
    // and low light keep their own time.
    function colours(look as Number, set as Number, day as Number, sets as Array<Array<Number>>, time as Number) as Array<Number> {
        if (Lib.Look.bright(look)) {
            var c = Lib.Look.blaze(look);
            return [scale(c, 0.30), scale(c, 0.48), scale(c, 0.72), Lib.Look.WHITE, Lib.Look.WHITE] as Array<Number>;
        }
        if (look == Lib.Look.LOW) {
            return [scale(Lib.Look.GLOW, 0.22), scale(Lib.Look.GLOW, 0.36), scale(Lib.Look.GLOW, 0.55),
                    scale(Lib.Look.CREAM, 0.90), Lib.Look.CREAM] as Array<Number>;
        }
        var chosen = (look == Lib.Look.DAILY) ? sets[Lib.Look.dayOf(day, sets.size())] : sets[(set >= 0 && set < sets.size()) ? set : 0];
        if (time < 1 || time > Land.TIME_COLOURS.size()) {
            return chosen;
        }
        return [chosen[0], chosen[1], chosen[2], chosen[3], Land.TIME_COLOURS[time - 1]] as Array<Number>;
    }
}
