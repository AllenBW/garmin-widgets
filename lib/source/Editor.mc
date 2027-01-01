import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Complications;
import Toybox.Lang;

module Lib {

    // Whether the watch's own face editor has the face (Watch Face >
    // Customize). There the watch draws the face only when the wearer does
    // something: a frame asked for with WatchUi.requestUpdate does not come
    // (a fēnix 8, 2026-12-31: a face that lights a tube a frame was nine
    // frames in eighteen seconds, one to each move the wearer made). So what
    // is chosen there shows as it is chosen only if the one frame after the
    // choice is the face whole, and a face that makes its picture over
    // several frames, or draws the time alone in its first, asks here and
    // makes it in one:
    //
    //     function onStart(state) { Lib.Editor.begun(state); }    // the app
    //     if (Lib.Editor.asked()) { ... }                         // the delegate, in what only the editor
    //                                                             // calls: onWatchFaceConfigEdited,
    //                                                             // getComplicationDrawable, onTap
    //     function onExitSleep() { Lib.Editor.woke(); }           // the view
    //     if (Lib.Editor.on) { ...the whole picture, this frame... }
    //
    // Outside the editor nothing changes: `on` is false from any start the
    // editor did not make, until the editor asks something of the face, and
    // false again at the next wake.
    (:editor)
    module Editor {

        var on as Boolean = false;

        // From AppBase.onStart: the editor says so when it starts the face
        function begun(state as Dictionary?) as Void {
            var by = (state != null) ? state[:launchedFromWatchFaceSettingsEditor] : null;
            on = (by instanceof Boolean) ? (by as Boolean) : false;
        }

        // From a call only the editor makes. True the first time, when the
        // face may be in the middle of something to drop (a light-up, a move)
        function asked() as Boolean {
            if (on) {
                return false;
            }
            on = true;
            return true;
        }

        // From onExitSleep: a wake is the wrist again
        function woke() as Void {
            on = false;
        }

        // The editor told which reading is in each place, so that its page of
        // readings names what the face shows there. A slot that takes any
        // reading can declare no default, and on a watch one never set is
        // the battery in the editor, whatever the face shows in that place
        // from the phone's list (a fēnix 8, 2026-12-31: "It always says
        // battery"). So each slot of the editor's that names another reading
        // than the one shown is set to it: the places with a reading first,
        // then, in a write of their own, the empty ones, which a watch may
        // not keep empty.
        //
        // `shown` is the face's places in the order of the editor's slots (its
        // first is the slot with id 1), a reading or null for none; `named`
        // the configuration the editor is at, where the face knows (else,
        // and where the watch has none by that name, the one in use); `key`
        // a name in Storage for the face's own use here: a write the watch
        // did not keep is noted under it and not made again while the
        // places are the same (forget lets go of it, at a reset).
        //
        // Returns what the editor's slots hold after it, a type each and -1
        // for none, or null when nothing was written. A face that takes an
        // edit by what the editor's slots held when it last looked records
        // this as what it saw: its own telling is never a choice made there.
        // Never in a start's first frames: it reads the configuration.
        (:editortell)
        function tell(named as WatchFaceConfig.Id?, shown as Array<Complications.Id?>, key as String) as Array<Number>? {
            if (!(Application has :WatchFaceConfig)) {
                return null;
            }
            try {
                if (!alone(WatchFaceConfig.getIds() as Array?)) {
                    return null;
                }
            } catch (e) {
                return null;
            }
            // each write by itself: what the first changed is still returned when
            // the second can't be made, or a place it moved would be taken for a
            // choice made in the editor at its next event
            var now = null as Array<Number>?;
            try {
                now = write(named, shown, false, key + "0");
            } catch (e) {
                // a watch whose editor can't be read or written: it says what it says
            }
            try {
                var second = write(named, shown, true, key + "1");
                if (second != null) {
                    now = second;
                }
            } catch (e) {
            }
            return now;
        }

        // Whether the editor is told at all: where the watch keeps one
        // version of the face at most (`kept`, WatchFaceConfig.getIds). A
        // watch may keep several, and a face keeps one record of what it
        // shows: told into a version that record was not made in, that
        // version's places would be written over with it, another app's
        // reading there among them, which nothing brings back. So with more
        // than one kept nothing is told, and the editor says what it says.
        (:editortell)
        function alone(kept as Array?) as Boolean {
            return kept == null || kept.size() < 2;
        }

        // Whether a slot of the editor's is written: in the first write, a
        // place with a reading of the watch's own that the editor names
        // otherwise; in the second, an empty place the editor has a reading
        // of the watch's own in. Another app's reading has no type of its own
        // (0), and the editor's Id is all there is of it: it is never given
        // one (it is the editor's already), and never has one taken out. A
        // face that can't find such a reading just now (its app away, being
        // updated) shows nothing there, and a telling that emptied the slot
        // for that would lose the wearer's choice for good. So a place the
        // phone's list has since emptied can leave the editor naming the
        // other app's reading: the wearer's to take out, there.
        (:editortell)
        function gives(want as Complications.Id?, theirs as Complications.Id?, empty as Boolean) as Boolean {
            if (empty) {
                return want == null && theirs != null && (theirs.getType() as Number) > 0;
            }
            return want != null && (want.getType() as Number) > 0 && (theirs == null || theirs.getType() != want.getType());
        }

        // One write of tell's: the places with a reading, or the empty ones
        (:editortell)
        function write(named as WatchFaceConfig.Id?, shown as Array<Complications.Id?>, empty as Boolean, key as String) as Array<Number>? {
            var config = (named != null) ? WatchFaceConfig.getSettings(named) : null;
            if (config == null) {
                named = null;
                config = WatchFaceConfig.getSettings(null);
            }
            var refs = (config != null) ? config.complicationSettings : null;
            if (config == null || refs == null) {
                return null;
            }
            var count = shown.size();
            var asked = [] as Array<Number>;
            for (var i = 0; i < refs.size(); i++) {
                var slot = refs[i].uniqueIdentifier;
                if (slot == null || slot < 1 || slot > count) {
                    continue;
                }
                var want = shown[slot - 1];
                if (gives(want, refs[i].complicationId, empty)) {
                    refs[i].complicationId = want;
                    asked.add(slot - 1);
                }
            }
            if (asked.size() == 0) {
                return null;
            }
            var types = [] as Array<Number>;
            for (var n = 0; n < count; n++) {
                var id = shown[n];
                types.add((id != null) ? (id.getType() as Number) : -1);
            }
            var deaf = Application.Storage.getValue(key);
            if (deaf instanceof Array && deaf.size() == count) {
                var same = true;
                for (var n = 0; n < count; n++) {
                    same = same && (deaf[n] as Number?) == types[n];
                }
                if (same) {
                    return null;                   // asked before, and not kept
                }
            }
            try {
                WatchFaceConfig.setSettings(named, config);
            } catch (e) {
                // refused: what it holds now says so
            }
            var now = held(named, count);
            var kept = now != null;
            for (var a = 0; now != null && kept && a < asked.size(); a++) {
                kept = now[asked[a]] == types[asked[a]];
            }
            try {
                if (kept) {
                    Application.Storage.deleteValue(key);
                } else {
                    Application.Storage.setValue(key, types as Array<Application.Storage.ValueType>);
                }
            } catch (e) {
                // no room for the note: what the editor holds is returned all the same
            }
            return now;
        }

        // What the editor's slots 1 to `count` hold in the configuration
        // named (else the one in use): a type each, -1 for none; null where
        // the watch has no editor, or the face no slots in it
        (:editortell)
        function held(named as WatchFaceConfig.Id?, count as Number) as Array<Number>? {
            if (!(Application has :WatchFaceConfig)) {
                return null;
            }
            var config = (named != null) ? WatchFaceConfig.getSettings(named) : null;
            if (config == null) {
                config = WatchFaceConfig.getSettings(null);
            }
            var refs = (config != null) ? config.complicationSettings : null;
            if (refs == null) {
                return null;
            }
            var out = [] as Array<Number>;
            for (var n = 0; n < count; n++) {
                out.add(-1);
            }
            for (var i = 0; i < refs.size(); i++) {
                var slot = refs[i].uniqueIdentifier;
                var id = refs[i].complicationId;
                if (slot != null && slot >= 1 && slot <= count && id != null) {
                    out[slot - 1] = id.getType() as Number;
                }
            }
            return out;
        }

        // What tell noted under `key` let go: at a reset, when the watch is
        // asked again
        (:editortell)
        function forget(key as String) as Void {
            Application.Storage.deleteValue(key + "0");
            Application.Storage.deleteValue(key + "1");
        }
    }
}
