import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;

// Ridge's colours: the sets (Land.SETS, and any that Extras adds), which
// one is chosen, and what each look (Lib.Look) makes of them. A set is the
// land's deep and pale colours by day, the mountain's crest and the time
// (what the hour makes of the land is Scene.landColours); the Sun stays
// amber and the Moon pale in all of them.
module Sets {

    enum { DEEP, PALE, CREST, TIME }

    const KEY = "Colours";       // the phone's setting for the set; the editor's is its style
    const TIME_KEY = "TimeColour";   // the phone's for the time; the editor's is its accent colour
    // Two settings, each in the phone app (and the menu on the watch) and in
    // the editor (its style; its accent colour for the time), each taking the
    // place it was changed last on its own, as Fathom's do: an editor edit of
    // the set leaves the time's colour as it was, and the reverse
    // (designs/pro/REVIEW-1.md fix 1). In Storage: [set, time] as each source
    // had them when last looked at, and which the editor holds (true) rather
    // than the phone. (Lib.Config needs the complications permission, which
    // this face has no use for.)
    const ED_SEEN = "EdSeen";
    const PH_SEEN = "PhSaid";      // "PhSeen" until 2026-12-23, kept only while the face ran: not to be compared with
    const TAKE = "EdTake";
    // Before the time's colour, one record of which was changed last, for
    // the set alone: read once, to begin with the source it names
    const SOURCE = "Source";
    const PHONE = "phone";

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
    // saying; the set stays with the source the old record named (the
    // editor's unless the phone was changed last), the time with the phone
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
            var editorSet = !PHONE.equals(Application.Storage.getValue(SOURCE));
            Application.Storage.setValue(TAKE, [editorSet, false] as Array<Application.Storage.ValueType>);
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

    // Setting i (0 the set, 1 the time) as chosen: the phone's, or the
    // editor's where it was changed there last; `count` its choices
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
    function chosen(count as Number) as Number {
        return choice(0, count);
    }

    // The time's colour chosen: 0 the set's own, else Land.TIME_COLOURS[it - 1]
    function timeChosen() as Number {
        return choice(1, Land.TIME_COLOURS.size() + 1);
    }

    // The look's colours (colours()) with the time in its own colour where
    // one is chosen (time: 0 the set's own), over your set and the daily
    // one; high visibility and low light keep their own time
    function withTime(c as Array<Number>, look as Number, time as Number) as Array<Number> {
        if (Lib.Look.bright(look) || look == Lib.Look.LOW || time < 1 || time > Land.TIME_COLOURS.size()) {
            return c;
        }
        var out = [] as Array<Number>;
        out.addAll(c);
        out[TIME] = Land.TIME_COLOURS[time - 1];
        return out;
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

    // Every set: the face's own, then Extras'
    function all() as Array<Array<Number>> {
        var out = [] as Array<Array<Number>>;
        out.addAll(Land.SETS);
        var more = Extras.looks();
        for (var i = 0; i < more.size(); i++) {
            var m = more[i];
            out.add([m[1] as Number, m[2] as Number, m[3] as Number, m[4] as Number] as Array<Number>);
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

    // [deep, pale, crest, time] as the look has them: your set, a
    // high visibility colour under white, low light's warm cream, or the
    // day's set
    function colours(look as Number, set as Number, day as Number, sets as Array<Array<Number>>) as Array<Number> {
        if (Lib.Look.bright(look)) {
            var c = Lib.Look.blaze(look);
            return [scale(c, 0.34), scale(c, 0.72), Lib.Look.WHITE, Lib.Look.WHITE] as Array<Number>;
        }
        if (look == Lib.Look.LOW) {
            return [scale(Lib.Look.GLOW, 0.24), scale(Lib.Look.GLOW, 0.50), scale(Lib.Look.CREAM, 0.90),
                    Lib.Look.CREAM] as Array<Number>;
        }
        if (look == Lib.Look.DAILY) {
            return sets[Lib.Look.dayOf(day, sets.size())];
        }
        return sets[(set >= 0 && set < sets.size()) ? set : 0];
    }
}
