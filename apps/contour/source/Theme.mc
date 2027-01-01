import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;

// Which of the map's colour sets (Palettes) the face draws, and the time's
// colour apart from the set (the digits' outline). The wearer's own of each
// is chosen in the phone app or the menu on the watch (the Theme and
// TimeColour properties) or in the fēnix 8's watch face editor (its style,
// and its accent colour for the time), each taking the place it was changed
// last on its own: an editor edit of the set leaves the time's colour as it
// was, and the reverse (designs/pro/REVIEW-1.md fix 1). The look (Lib.Look)
// can put another set in its place.
module Theme {

    const KEY = "Theme";              // the phone's setting for the set
    const TIME_KEY = "TimeColour";    // and for the time
    // In Storage: [set, time] as each source had them when last looked at,
    // and which the editor holds (true) rather than the phone
    const ED_SEEN = "EdSeen";
    const PH_SEEN = "PhSaid";      // "PhSeen" until 2026-12-23, kept only while the face ran: not to be compared with
    const TAKE = "EdTake";
    // Before the time's colour, one record of which was changed last, for
    // the set alone: read once, to begin with the source it names
    const SOURCE = "Source";
    const PHONE = "phone";

    // The palettes after the sets to choose from (Palettes.SETS on): Lib.Look's
    const BRIGHT = 0;
    const BRIGHT_BLUE = 1;
    const BRIGHT_GREEN = 2;
    const LOW = 3;

    // The editor's [style, time colour] (-1 where it says nothing)
    function editor() as Array<Number> {
        var style = editorStyle();
        var time = editorTime();
        return [(style != null) ? style : -1, (time != null) ? time : -1] as Array<Number>;
    }

    // The editor's style and its accent colour as a time choice, on a watch
    // that has the editor
    (:live)
    function editorStyle() as Number? {
        if (Application has :WatchFaceConfig) {
            var config = WatchFaceConfig.getSettings(null);
            if (config != null) {
                return config.styleId;
            }
        }
        return null;
    }

    (:live)
    function editorTime() as Number? {
        if (Application has :WatchFaceConfig) {
            var config = WatchFaceConfig.getSettings(null);
            var picked = (config != null) ? config.accentColor : null;
            if (picked != null && picked.color != null) {
                return timeIndex(picked.color as Number);
            }
        }
        return null;
    }

    // The sample build (sample.jungle) takes the settings alone: the
    // simulator's editor always reports its first style, so a capture of
    // another set is the sample build with that set as Theme's default
    // (designs/gen_contour.py --settings --set)
    (:sample)
    function editorStyle() as Number? {
        return null;
    }

    (:sample)
    function editorTime() as Number? {
        return null;
    }

    // An editor colour as a time choice: 0 the set's own, i + 1 for
    // Palettes.TIME_COLOURS[i]
    function timeIndex(colour as Number) as Number {
        for (var i = 0; i < Palettes.TIME_COLOURS.size(); i++) {
            if (Palettes.TIME_COLOURS[i] == colour) {
                return i + 1;
            }
        }
        return 0;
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

    // From onSettingsChanged: the phone app or the menu on the watch; the
    // settings it changed are its (and a new Look there is taken up)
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

    // From onWatchFaceConfigEdited: the settings the editor changed are its.
    // One changed there is to show as it is chosen, so where the look that
    // is on draws its own in that setting's place (the day's set; high
    // visibility's and low light's palettes, the time's colour too), the
    // wearer's own look goes on. Only for a setting that moved: the editor
    // sends an event as its pages open, with nothing chosen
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
        return [pick(0, count, take), pick(1, Palettes.TIME_COLOURS.size() + 1, take)];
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

    // The set chosen
    function chosen() as Number {
        return choice(0, Palettes.SETS);
    }

    // The time's colour chosen: 0 the set's own, else Palettes.TIME_COLOURS[it - 1]
    function timeChosen() as Number {
        return choice(1, Palettes.TIME_COLOURS.size() + 1);
    }

    // The palette the look `mode` draws: `yours` in the wearer's own look,
    // the set of day `day` (Lib.Look.today()) in the daily one
    function palette(mode as Number, yours as Number, day as Number) as Number {
        if (mode == Lib.Look.BRIGHT) {
            return Palettes.SETS + BRIGHT;
        }
        if (mode == Lib.Look.BRIGHT_BLUE) {
            return Palettes.SETS + BRIGHT_BLUE;
        }
        if (mode == Lib.Look.BRIGHT_GREEN) {
            return Palettes.SETS + BRIGHT_GREEN;
        }
        if (mode == Lib.Look.LOW) {
            return Palettes.SETS + LOW;
        }
        if (mode == Lib.Look.DAILY) {
            return Lib.Look.dayOf(day, Palettes.SETS);
        }
        return yours;
    }
}
