import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;

// Contour's readings (Lib.Readings, every Terrain face's): two in a row
// under the map, to begin with the elevation and the heart rate, and a
// third, which is the Sun to begin with, drawn by the view as the count in
// the map's head, and any other reading as the line under the row. Any
// complication in each, or none; a hold on one opens its widget.
module Extras {

    const ROW_Y = 0.870;         // the row while the Sun's count is in the map's head

    // What the readings need to know of Contour
    class Host extends Lib.Readings.Host {

        private var _view as ContourView;

        function initialize(view as ContourView) {
            Lib.Readings.Host.initialize();
            _view = view;
        }

        function standby() as Boolean {
            return _view.standby();
        }

        function minute() as Number {
            return _view.minuteOfDay();
        }

        function ink() as Number {
            return _view.ink();
        }

        // The Sun's count is Contour's own, a label in the map's head, so
        // the row stands alone under the map while the third reading is it
        function ownSun() as Boolean {
            return true;
        }

        function rowAlone() as Boolean {
            return true;
        }

        // Nearer the map's foot than Ridge's: the Sun rides the rim under it
        function rowAloneY() as Float {
            return ROW_Y;
        }

        function sunShown() as Boolean {
            return _view.sunCount() != null;
        }

        // The Sun as one of the row's readings: the count to its next
        // rising or setting, as the other Terrain faces tell it
        function sunReading(r as Lib.Slots.Reading) as Lib.Slots.Reading {
            var count = _view.sunCount();
            var s = _view.sun;
            if (count == null || s == null) {
                return r;
            }
            return [count, "", r[2], null, s.nextIsRise ? 1 : -1];
        }

        (:sample)
        function read(kind as Number, id as Complications.Id) as Lib.Slots.Reading {
            return Lib.Readings.sample(kind);
        }
    }

    function layout(view as ContourView, w as Number, face as Number, font as FontType, em as Float) as Void {
        Lib.Readings.layout(new Host(view), w, face, font, em);
        if (Lib.Readings._fixed == null) {
            reload();
        }
        // The readings leave the row out of a start's first frame and draw it
        // in the one after. In the watch's own face editor the watch draws
        // the face only when the wearer does something, and a frame the face
        // asks for does not come (a fēnix 8, 2026-12-31): there the first
        // frame has the row, and the editor is told the readings before its
        // pages open
        if (Lib.Editor.on) {
            Lib.Readings._hold = false;
            tell();
        }
    }

    // Whether the editor is still to be told which readings the face shows:
    // once a start, when the face is first hidden or sleeps
    var untold as Boolean = true;

    // The watch's own face editor told which reading is in each place, so
    // that its page of readings names them (Lib.Picks.tell): at once in a
    // start the editor began, after each event of its own, when the phone's
    // list changes, and else once a start, never in its first frames
    function tell() as Void {
        untold = false;
        Lib.Picks.tell(Lib.Readings.ids, "RdTold");
    }

    // Whether the third reading is the Sun: Contour then draws its count
    // in the map's head
    function sunIsOwn() as Boolean {
        return Lib.Readings.ids[Lib.Readings.LINE] != null && Lib.Readings.kinds[Lib.Readings.LINE] == Lib.Slots.SUN;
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
        tell();
    }

    // From onWatchFaceConfigEdited: the slots the editor changed, in the
    // configuration its event names, are the editor's; a colour, or a
    // cancel, takes none
    function editorEdited(options as Dictionary?) as Void {
        Lib.Picks.editorSaid(options);
        reload();
        tell();
    }
}
