import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;

// Fathom's hooks, which the view calls: the three readings (Lib.Readings,
// every Terrain face's: two in a row under the sea floor, to begin with the
// heart rate and the weather's temperature, and a third, which is the Sun
// to begin with, drawn by the view as the count over the surface, and any
// other reading as the line under the row; a hold on a reading opens its
// widget). Fathom adds no colour sets.
module Extras {

    // What the readings need to know of Fathom
    class Host extends Lib.Readings.Host {

        private var _view as FathomView;

        function initialize(view as FathomView) {
            Lib.Readings.Host.initialize();
            _view = view;
        }

        function standby() as Boolean {
            return _view.standby;
        }

        function minute() as Number {
            return _view.hour * 60 + _view.minute;
        }

        function ink() as Number {
            return _view.colours[Sets.TIME];
        }

        function ownSun() as Boolean {
            return true;
        }

        // Fathom's own Sun is over the surface, not on the line: the row stands alone
        function rowAlone() as Boolean {
            return true;
        }

        function sunShown() as Boolean {
            var s = _view.sun;
            return s != null && s.next != null;
        }

        function sunReading(r as Lib.Slots.Reading) as Lib.Slots.Reading {
            return _view.sunReading(r) as Lib.Slots.Reading;
        }

        (:sample)
        function read(kind as Number, id as Complications.Id) as Lib.Slots.Reading {
            return Lib.Readings.sample(kind);
        }
    }

    function layout(view as FathomView, w as Number) as Void {
        view.labelY = Lib.Readings.layout(new Host(view), w, view.labelFace, view.labelFont, view.labelEm);
        if (Lib.Readings._fixed == null) {
            reload();
        }
        // The readings leave the row out of a start's first frame and draw it
        // in the one after. In the watch's own face editor the watch draws
        // the face only when the wearer does something, and a frame the face
        // asks for does not come (a fēnix 8, 2026-12-31): there the first
        // frame has the row
        if (byEditor) {
            Lib.Readings._hold = false;
        }
    }

    // Whether the watch's own face editor started the face (FathomApp.onStart).
    // A flag of the face's own, for its memory: the little it needs of this
    // is less than a module linked for it
    var byEditor as Boolean = false;

    // The row, awake only
    function draw(dc as Dc, view as FathomView, sky as Lib.SunNow?) as Void {
        Lib.Readings.draw(dc);
    }

    // The bottom line: true when the readings drew it (or it is None),
    // false when Fathom draws its own there
    function label(dc as Dc, view as FathomView) as Boolean {
        return Lib.Readings.line(dc);
    }

    // Whether the third reading is the Sun: Fathom then draws its count
    // over the surface
    function sunIsOwn() as Boolean {
        return Lib.Readings.ids[Lib.Readings.LINE] != null && Lib.Readings.kinds[Lib.Readings.LINE] == Lib.Slots.SUN;
    }

    function looks() as Array<Array> {
        return [] as Array<Array>;
    }

    function onHold(x as Number, y as Number) as Boolean {
        return Lib.Readings.onHold(x, y);
    }

    function slotAt(x as Number, y as Number) as Number? {
        return Lib.Readings.slotAt(x, y);
    }

    // From the layout: the readings as chosen (Lib.Picks)
    function reload() as Void {
        Lib.Readings.reload(Lib.Picks.chosen(ReadingChoices.DEFAULTS));
    }

    // From onSettingsChanged: the slots the phone (or the watch's menu)
    // changed are the phone's again
    function phoneChanged() as Void {
        Lib.Picks.phoneChanged();
        reload();
    }

    // From onWatchFaceConfigEdited: the slots the editor changed are the
    // editor's; a colour, or a cancel, takes none
    function editorEdited() as Void {
        Lib.Picks.editorEdited();
        reload();
    }
}
