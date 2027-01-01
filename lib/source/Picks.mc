import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Complications;
import Toybox.Lang;

module Lib {

    // Which of the two choices each of the three readings shows: the phone
    // app's (or the watch menu's) Reading1 to Reading3, or the watch face
    // editor's slot, kept slot by slot. A review of the Neon Pro faces found
    // that one shared source, set by
    // any editor edit, a colour or a cancel, emptied every reading (the editor
    // reports no complication in a slot it was never given), and that a phone
    // change of one reading undid the editor's choice of another; Ridge Pro had
    // both. So, in Storage:
    // the editor's three slots when last looked at (ED_SEEN, a type each, -1
    // for empty), the phone's three properties likewise (PH_SEEN), and, per
    // slot, the editor's choice that wins (TAKE: a type, -1 for None), or null
    // where the phone's does. An editor edit takes only the slots it changed; a
    // phone change gives back only the slots it changed. (Ridge's first, then
    // every Terrain face's, with Readings.)
    (:readings)
    module Picks {

        const COUNT = 3;
        const ED_SEEN = "RdEdSeen";
        const PH_SEEN = "RdPhSaid";      // "RdPhSeen" until 2026-12-23, kept only while the face ran: not to be compared with
        const TAKE = "RdTake";

        // The readings as chosen: the phone's (0, unset, is the slot's default),
        // with the editor's taken slots over them; null for None
        function chosen(defaults as Array<Number>) as Array<Complications.Id?> {
            var kept = Application.Storage.getValue(TAKE);   // read once: it is also what is taken (a read is 5 ms on the watch)
            if (!(kept instanceof Array)) {    // there from the first start on
                start();
                kept = null;                   // nothing taken yet
            }
            var ids = [] as Array<Complications.Id?>;
            var phone = phoneTypes();
            for (var n = 0; n < defaults.size(); n++) {
                var type = phone[n];
                ids.add((type < 0) ? null : new Complications.Id(((type > 0) ? type : defaults[n]) as Complications.Type));
            }
            var take = given(takesOf(kept), phone);
            var editor = null;
            for (var n = 0; n < ids.size() && n < COUNT; n++) {
                var t = take[n];
                if (t == null) {
                    continue;
                }
                if (t < 0) {
                    ids[n] = null;
                    continue;
                }
                if (editor == null) {
                    editor = editorIds();
                }
                // the editor's own id where it still holds that choice: another
                // app's complication is known by more than its type (0)
                var id = (editor != null) ? editor[n] : null;
                if (id != null && (id.getType() as Number) == t) {
                    ids[n] = id;
                } else {
                    ids[n] = (t > 0) ? new Complications.Id(t as Complications.Type) : null;
                }
            }
            return ids;
        }

        // The editor's slots, less any whose Reading the phone has moved
        // since: that slot is the phone's again. Asked at every look, so at a
        // start too: Connect IQ calls onSettingsChanged only while the face
        // runs. The phone's record is read only while the editor holds a
        // slot, and written only when one changes hands.
        function given(take as Array<Number?>, phone as Array<Number>) as Array<Number?> {
            if (take[0] == null && take[1] == null && take[2] == null) {
                return take;
            }
            var seen = Application.Storage.getValue(PH_SEEN);
            if (!(seen instanceof Array)) {        // the first look since the record began: as it stands, nothing let go
                store(PH_SEEN, phone);
                return take;
            }
            var moved = false;
            for (var n = 0; n < COUNT && n < seen.size(); n++) {
                if (take[n] != null && !phone[n].equals(seen[n])) {
                    take[n] = null;
                    moved = true;
                }
            }
            if (moved) {
                store(TAKE, take);
                store(PH_SEEN, phone);
            }
            return take;
        }

        // The first time (no record): both sides recorded as they stand,
        // nothing taken
        function start() as Void {
            if (Application.Storage.getValue(ED_SEEN) == null) {
                var editor = editorTypes();
                store(ED_SEEN, (editor != null) ? editor : [-1, -1, -1] as Array<Number>);
                store(PH_SEEN, phoneTypes());
            }
            if (!(Application.Storage.getValue(TAKE) instanceof Array)) {
                store(TAKE, [null, null, null] as Array<Number?>);   // nothing taken; written, so a start reads it alone
            }
        }

        // From onWatchFaceConfigEdited, committed or not
        function editorEdited() as Void {
            var editor = editorTypes();
            if (editor != null) {
                edited(editor);
            }
        }

        // The editor's slots are now `now`: each that differs from when last
        // looked at is taken from the phone
        function edited(now as Array<Number>) as Void {
            var seen = Application.Storage.getValue(ED_SEEN);
            if (!(seen instanceof Array)) {
                start();
                return;
            }
            var take = takes();
            for (var n = 0; n < COUNT; n++) {
                if (n >= seen.size() || !now[n].equals(seen[n])) {
                    take[n] = now[n];
                }
            }
            store(TAKE, take);
            store(ED_SEEN, now);
            store(PH_SEEN, phoneTypes());          // what the phone's list says as the editor takes them (given)
        }

        // A face that tells the editor what it shows reads and tells the
        // configuration the editor names: a start's (AppBase.onStart's state),
        // then each of its events' (onWatchFaceConfigEdited's options); where
        // none is named, or the watch has none by that name, the one in use
        // (Editor.tell, Editor.held). Not kept past the run. With several
        // versions of a face saved the two need not be the same, and a
        // telling of the one in use would write over the places of a version
        // the editor is not changing.
        (:editortell)
        var named as WatchFaceConfig.Id? = null;

        // From AppBase.onStart (its state) and from onWatchFaceConfigEdited
        // (its options): the configuration named there, where one is
        (:editortell)
        function name(said as Dictionary?) as Void {
            var id = (said != null) ? said[:configId] : null;
            if (id != null) {
                named = id as WatchFaceConfig.Id;
            }
        }

        // From onWatchFaceConfigEdited, committed or not, in a face that
        // tells (editorEdited is for one that doesn't): the slots of the
        // configuration the event names, each that differs from when last
        // looked at taken from the phone
        (:editortell)
        function editorSaid(options as Dictionary?) as Void {
            name(options);
            var now = Editor.held(named, COUNT);
            if (now != null) {
                edited(now);
            }
        }

        // The editor told which reading the face shows in each of its three
        // places (Editor.tell: `shown` in the order of the editor's slots,
        // `key` the face's own name in Storage for it), so that its page of
        // readings names them: a slot never set there is the battery,
        // whatever the phone's list has in that place. What the editor then
        // holds is recorded as what was last seen of it, so the face's own
        // telling is never taken for a choice made there. Never in the first
        // frames of a start of the face's own: it reads the configuration.
        (:editortell)
        function tell(shown as Array<Complications.Id?>, key as String) as Void {
            var now = Editor.tell(named, shown, key);
            if (now != null) {
                store(ED_SEEN, now);
            }
        }

        // From onSettingsChanged (the phone app, or the watch's menu)
        function phoneChanged() as Void {
            changed(phoneTypes());
        }

        // The Reading properties are now `now`: each that differs from when
        // last looked at gives its slot back to the phone
        function changed(now as Array<Number>) as Void {
            var seen = Application.Storage.getValue(PH_SEEN);
            if (!(seen instanceof Array)) {
                start();
                seen = now;
            }
            var take = takes();
            for (var n = 0; n < COUNT; n++) {
                if (n >= seen.size() || !now[n].equals(seen[n]) || ("Reading" + (n + 1)).equals(Look.picked)) {
                    take[n] = null;                // moved, or picked in the watch's menu where it already stood
                }
            }
            store(TAKE, take);
            store(PH_SEEN, now);
        }

        // A slot record into Storage (a type each, or null)
        function store(key as String, values as Object) as Void {
            Application.Storage.setValue(key, values as Array<Application.Storage.ValueType>);
        }

        // Which slots the editor has taken: a type, -1 None, or null
        function takes() as Array<Number?> {
            return takesOf(Application.Storage.getValue(TAKE));
        }

        // The same, of a TAKE record already read
        function takesOf(take as Object?) as Array<Number?> {
            var out = [null, null, null] as Array<Number?>;
            if (take instanceof Array) {
                for (var n = 0; n < COUNT && n < take.size(); n++) {
                    var t = take[n];
                    out[n] = (t instanceof Number) ? t : null;
                }
            }
            return out;
        }

        // The three Reading properties as they stand: a type, -1 None, 0 unset
        function phoneTypes() as Array<Number> {
            var out = [] as Array<Number>;
            for (var n = 0; n < COUNT; n++) {
                var type = null;
                try {
                    type = Application.Properties.getValue("Reading" + (n + 1));
                } catch (e) {
                    type = null;
                }
                out.add((type instanceof Number) ? type : 0);
            }
            return out;
        }

        // The editor's three slots: a type each, -1 for empty; null with no editor
        function editorTypes() as Array<Number>? {
            var ids = editorIds();
            if (ids == null) {
                return null;
            }
            var out = [] as Array<Number>;
            for (var n = 0; n < COUNT; n++) {
                var id = ids[n];
                out.add((id != null) ? id.getType() as Number : -1);
            }
            return out;
        }

        // The editor's three slots' complications; null with no editor
        function editorIds() as Array<Complications.Id?>? {
            if (!(Application has :WatchFaceConfig)) {
                return null;
            }
            var out = [null, null, null] as Array<Complications.Id?>;
            var config = WatchFaceConfig.getSettings(null);
            var refs = (config != null) ? config.complicationSettings : null;
            if (refs != null) {
                for (var i = 0; i < refs.size(); i++) {
                    var slot = refs[i].uniqueIdentifier;
                    if (slot != null && slot >= 1 && slot <= COUNT) {
                        out[slot - 1] = refs[i].complicationId;
                    }
                }
            }
            return out;
        }
    }
}
