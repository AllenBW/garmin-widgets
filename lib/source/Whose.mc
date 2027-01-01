import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;

module Lib {

    // Which of a face's settings are the watch face editor's and which the
    // phone app's (or the watch's own menu's, which writes the phone's
    // properties), each setting on its own: whichever moved it last has it.
    // One record in storage, SOURCE, a row a setting: what the phone's list
    // said of it and what the editor said when last looked at, and whether
    // it is the editor's. At a look, one the phone's list has moved since is
    // the phone's, whether the face was running or not (Connect IQ calls
    // onSettingsChanged only while it runs: a colour chosen on the phone
    // during an activity did nothing until the next change made with the
    // face up); at the look after an edit, one the editor has moved is the
    // editor's, and the rest stay whose they were (every event of the editor,
    // its closing too, used to take them all).
    // Before 2026-12-23 the record was one word for all of them, "phone" or
    // "editor"; the first look makes the rows from it, all as they were. With
    // no word at all neither had been used with the face up: a colour or a
    // style the phone's list has off what the face comes with is the phone's,
    // the rest the editor's. Uses Look, so a face links that too.
    (:whose)
    module Whose {

        const SOURCE = "Source";
        const PHONE = "phone";
        const EDITOR = "editor";

        // Where the editor keeps a setting: its style, its accent colour, its
        // data colour, its reading n (SLOT + n)
        const STYLE = 0;
        const ACCENT = 1;
        const DATA = 2;
        const SLOT = 2;
        const UNASKED = "";                     // in a row: the editor not asked yet

        var _edited as Boolean = false;         // the editor said something since the last look

        // How the editor's reading n is read, set by a face that has them (Config.read):
        // a complication's type is told only to a face with the permission, which no other asks for
        var readings as Method? = null;

        // Whether each of `keys`, the properties of every setting the editor
        // has too, is the editor's now; `kinds` says where it keeps each. A
        // face asks with all of them, in every look it has. Reads the store
        // once, the properties, and the editor only at the look after an edit
        // or for a new row; writes only when a row has moved.
        // For a face whose colours and styles all come as 0, and whose readings
        // the editor leaves empty; one with others says what each comes as
        // (editorsFrom)
        function editors(keys as Array<String>, kinds as Array<Number>) as Array<Boolean> {
            return editorsFrom(keys, kinds, null);
        }

        // `comes`: what each property is before anyone has touched it, as
        // properties.xml has it, a reading too where the editor comes with
        // one of its own
        function editorsFrom(keys as Array<String>, kinds as Array<Number>, comes as Array<Number>?) as Array<Boolean> {
            var out = [] as Array<Boolean>;
            var kept = Application.Storage.getValue(SOURCE);
            var rows = ((kept instanceof Dictionary) ? kept : {}) as Dictionary<String, Array>;
            var config = null as WatchFaceConfig.Settings?;
            var asked = false;
            var moved = false;
            for (var i = 0; i < keys.size(); i++) {
                var phone = property(keys[i]);
                if (phone == null) {
                    out.add(false);                    // the face has no such setting
                    continue;
                }
                var row = rows.get(keys[i]);
                if (!(row instanceof Array)) {
                    row = null;
                }
                var unasked = row != null && UNASKED.equals(row[1] as Object?);
                if ((_edited || row == null || unasked) && !asked) {
                    config = WatchFaceConfig.getSettings(null);
                    asked = true;
                }
                if (row == null) {
                    var its = !PHONE.equals(kept)
                              && (kept != null || ((comes != null) ? phone.equals(comes[i]) : (kinds[i] > DATA || phone.equals(0))));
                    row = [phone, says(config, kinds[i]), its];
                    rows.put(keys[i], row);
                    moved = true;
                } else {
                    if (unasked) {
                        row[1] = says(config, kinds[i]);
                        moved = true;
                    }
                    var now = _edited ? says(config, kinds[i]) : null;
                    if (now != null && !now.equals(row[1] as Object?)) {
                        row[0] = phone;
                        row[1] = now;
                        row[2] = true;
                        moved = true;
                    } else if (!phone.equals(row[0] as Object?)) {
                        row[0] = phone;
                        row[2] = false;
                        moved = true;
                    }
                }
                out.add(row[2] as Boolean);
            }
            _edited = false;
            if (moved) {
                keep(rows);
            }
            return out;
        }

        // What the editor says of a setting: a number, or null for nothing
        function says(config as WatchFaceConfig.Settings?, kind as Number) as Number? {
            if (config == null) {
                return null;
            }
            if (kind == STYLE) {
                return config.styleId;
            }
            if (kind <= DATA) {
                var colour = (kind == ACCENT) ? config.accentColor : config.complicationColor;
                return (colour != null) ? colour.color as Number? : null;
            }
            var its = readings;
            return (its != null) ? its.invoke(config, kind - SLOT) as Number? : null;
        }

        // From onSettingsChanged: what the phone's list moved is found at the
        // next look; a choice picked in the watch's menu is the phone's even
        // where the list stood there all along (Look.picked), and a look
        // picked there, which the editor hasn't, moves none of these
        function changedOnPhone() as Void {
            var kept = Application.Storage.getValue(SOURCE);
            var key = Look.picked;
            if (Look.KEY.equals(key)) {
                return;
            }
            if (kept instanceof Dictionary) {
                var row = (key != null) ? kept.get(key) : null;
                if (row instanceof Array && (row[2] as Boolean)) {
                    row[0] = property(key as String);
                    row[2] = false;
                    keep(kept as Dictionary<String, Array>);
                } else if (key != null && row == null) {
                    // a second pick before that first look; or a setting the editor hasn't, whose row nobody asks for
                    var rows = kept as Dictionary<String, Array>;
                    rows.put(key, [property(key), UNASKED, false] as Array);
                    keep(rows);
                }
            } else if (key != null && EDITOR.equals(kept)) {
                // picked in the menu before the face has looked once since the rows: this one's, and the rest stay the editor's
                keep({key => [property(key), UNASKED, false] as Array} as Dictionary<String, Array>);
            } else if (!PHONE.equals(kept)) {
                Application.Storage.setValue(SOURCE, PHONE);
            }
        }

        // From onWatchFaceConfigEdited: what the editor moved is found at the
        // next look, which the app asks for at once
        function changedInEditor() as Void {
            _edited = true;
        }

        function keep(rows as Dictionary<String, Array>) as Void {
            Application.Storage.setValue(SOURCE, rows as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>);
        }

        // Whether the editor is still to be told which reading the face shows
        // in each place (Editor.tell): once a start, when the face is first
        // left or dims, and at once whenever the phone's list or the editor
        // moves. The face that tells it says so here.
        (:editortell)
        var untold as Boolean = true;

        // The editor's readings as the face itself has just set them: `now`
        // is what Editor.tell returned, a type a slot and -1 for none, and
        // `keys` the readings' properties in the slots' order. Each is noted
        // as the editor's last word and nothing more, so the look after the
        // editor's next event finds nothing moved there. Whose each reading
        // is, and what the phone's list said of it, stay as they were: the
        // face's own telling is never a choice made in the editor.
        (:editortell)
        function told(keys as Array<String>, now as Array<Number>) as Void {
            var kept = Application.Storage.getValue(SOURCE);
            if (!(kept instanceof Dictionary)) {
                return;                        // no rows yet: the first look asks the editor itself
            }
            var rows = kept as Dictionary<String, Array>;
            var moved = false;
            for (var i = 0; i < keys.size() && i < now.size(); i++) {
                var row = rows.get(keys[i]);
                if (!(row instanceof Array)) {
                    continue;
                }
                var word = (now[i] >= 0) ? now[i] : null;
                var was = row[1] as Object?;
                if ((word != null) ? !word.equals(was) : (was != null)) {
                    row[1] = word;
                    moved = true;
                }
            }
            if (moved) {
                keep(rows);
            }
        }

        // The configuration the editor is at, as a start or the editor's last
        // event named it: a watch may keep several of a face, and the one the
        // editor has open need not be the one in use. A face that tells the
        // editor its readings reads and tells this one, or another kept
        // version's places would be written over with the ones in use. Not
        // kept past the process: a start that names none reads the one in use.
        (:editortell)
        var named as WatchFaceConfig.Id? = null;

        // From AppBase.onStart (its state) and from each event of the
        // editor's (its options): the configuration it names, where it does
        (:editortell)
        function names(from as Dictionary?) as Void {
            var id = (from != null) ? from[:configId] : null;
            if (id != null) {
                named = id as WatchFaceConfig.Id;
            }
        }

        // The settings of the configuration named; of the one in use where
        // none is named, or the watch has none by that name. Asked only
        // where the watch has the editor (Application has :WatchFaceConfig)
        (:editortell)
        function settings() as WatchFaceConfig.Settings? {
            var id = named;
            var config = (id != null) ? WatchFaceConfig.getSettings(id) : null;
            return (config != null) ? config : WatchFaceConfig.getSettings(null);
        }

        // editorsFrom for a face that tells the editor its readings: the same
        // look in every line but one, the configuration asked, which is the
        // one named (settings) where editorsFrom asks the one in use. Kept
        // apart so that a face without the telling carries none of it.
        (:editortell)
        function editorsNamed(keys as Array<String>, kinds as Array<Number>, comes as Array<Number>?) as Array<Boolean> {
            var out = [] as Array<Boolean>;
            var kept = Application.Storage.getValue(SOURCE);
            var rows = ((kept instanceof Dictionary) ? kept : {}) as Dictionary<String, Array>;
            var config = null as WatchFaceConfig.Settings?;
            var asked = false;
            var moved = false;
            for (var i = 0; i < keys.size(); i++) {
                var phone = property(keys[i]);
                if (phone == null) {
                    out.add(false);                    // the face has no such setting
                    continue;
                }
                var row = rows.get(keys[i]);
                if (!(row instanceof Array)) {
                    row = null;
                }
                var unasked = row != null && UNASKED.equals(row[1] as Object?);
                if ((_edited || row == null || unasked) && !asked) {
                    config = settings();
                    asked = true;
                }
                if (row == null) {
                    var its = !PHONE.equals(kept)
                              && (kept != null || ((comes != null) ? phone.equals(comes[i]) : (kinds[i] > DATA || phone.equals(0))));
                    row = [phone, says(config, kinds[i]), its];
                    rows.put(keys[i], row);
                    moved = true;
                } else {
                    if (unasked) {
                        row[1] = says(config, kinds[i]);
                        moved = true;
                    }
                    var now = _edited ? says(config, kinds[i]) : null;
                    if (now != null && !now.equals(row[1] as Object?)) {
                        row[0] = phone;
                        row[1] = now;
                        row[2] = true;
                        moved = true;
                    } else if (!phone.equals(row[0] as Object?)) {
                        row[0] = phone;
                        row[2] = false;
                        moved = true;
                    }
                }
                out.add(row[2] as Boolean);
            }
            _edited = false;
            if (moved) {
                keep(rows);
            }
            return out;
        }

        // For the tests: every setting the editor's, as the record of a
        // version before the rows said it; the next look makes the rows
        (:debug)
        function handOver() as Void {
            Application.Storage.setValue(SOURCE, EDITOR);
        }

        // For the tests: whether the setting is the phone's as the record stands;
        // on a watch with no such editor all are, and no record is kept
        (:debug)
        function phones(key as String) as Boolean {
            if (!(Application has :WatchFaceConfig)) {
                return true;
            }
            var kept = Application.Storage.getValue(SOURCE);
            var row = (kept instanceof Dictionary) ? kept.get(key) : null;
            return PHONE.equals(kept) || (row instanceof Array && !(row[2] as Boolean));
        }

        // A property, or null where the face has none
        function property(key as String) as Application.Properties.ValueType or Null {
            try {
                return Application.Properties.getValue(key);
            } catch (e) {
                return null;
            }
        }
    }
}
