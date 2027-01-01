import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;

// Ridge's hooks, which the view calls: the three readings (Lib.Readings,
// every Terrain face's: two in a row under the mountain, to begin with the
// heart rate and the weather's temperature, and a third, which is the Sun
// to begin with, drawn by the view as the count beside its arc, and any
// other reading as the line under the row; a hold on a reading opens its
// widget), and eight more colour sets after the four in Land (MoreLooks).
module Extras {

    // What the readings need to know of Ridge
    class Host extends Lib.Readings.Host {

        private var _view as RidgeView;

        function initialize(view as RidgeView) {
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

        // Ridge's own Sun is beside its arc, not on the line: the row stands alone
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

    // ------------------------------------------------------------ the hooks

    function layout(view as RidgeView, w as Number) as Void {
        Lib.Readings.layout(new Host(view), w, view.labelFace, view.labelFont, view.labelEm);
        if (Lib.Readings._fixed == null) {
            reload();
        }
        // The readings leave the row out of a start's first frame and draw it
        // in the one after. In the watch's own face editor that one comes
        // only when the wearer next does something: there the first has it
        if (byEditor) {
            Lib.Readings._hold = false;
        }
    }

    // Whether the watch's own face editor has the face: from the start it
    // makes (RidgeApp.onStart) and from what only it asks (RidgeDelegate),
    // until the next wake. A flag of the face's own, for its memory: the
    // little it needs of this is less than a module linked for it
    var byEditor as Boolean = false;

    // The row, awake only
    function draw(dc as Dc, view as RidgeView, sky as Lib.SunNow?) as Void {
        Lib.Readings.draw(dc);
    }

    // The bottom line: true when the readings drew it (or it is None),
    // false when Ridge draws its own there
    function label(dc as Dc, view as RidgeView) as Boolean {
        return Lib.Readings.line(dc);
    }

    // Whether the third reading is the Sun: Ridge then draws its count
    // beside the arc
    function sunIsOwn() as Boolean {
        return Lib.Readings.ids[Lib.Readings.LINE] != null && Lib.Readings.kinds[Lib.Readings.LINE] == Lib.Slots.SUN;
    }

    function looks() as Array<Array> {
        return MoreLooks.SETS;
    }

    function onHold(x as Number, y as Number) as Boolean {
        return Lib.Readings.onHold(x, y);
    }

    function slotAt(x as Number, y as Number) as Number? {
        return Lib.Readings.slotAt(x, y);
    }

    // ------------------------------------------------------------ the settings

    // From the layout: the readings as chosen (Lib.Picks), the store's
    // sample builds' as they show them
    function reload() as Void {
        Lib.Readings.reload(shot(Lib.Picks.chosen(ReadingChoices.DEFAULTS)));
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

    // The slots as chosen; the sample builds for the store screens that
    // show the readings are anyone's: -chosen (steps, Body Battery, the
    // next calendar event) and -fewer (the right reading and the bottom
    // line None)
    (:allslots)
    function shot(chosen as Array<Complications.Id?>) as Array<Complications.Id?> {
        return chosen;
    }

    (:fewer)
    function shot(chosen as Array<Complications.Id?>) as Array<Complications.Id?> {
        chosen[1] = null;
        chosen[Lib.Readings.LINE] = null;
        return chosen;
    }

    (:chosen)
    function shot(chosen as Array<Complications.Id?>) as Array<Complications.Id?> {
        return [new Complications.Id(Complications.COMPLICATION_TYPE_STEPS),
                new Complications.Id(Complications.COMPLICATION_TYPE_BODY_BATTERY),
                new Complications.Id(Complications.COMPLICATION_TYPE_CALENDAR_EVENTS)] as Array<Complications.Id?>;
    }
}
