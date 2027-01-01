import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Watch faces get one gesture: press and hold. Holding on a reading round
// the rim opens the widget of whatever complication it shows, other apps'
// included, holding on the date opens the calendar, and holding on the
// time steps to the next look (Lib.Look). In the watch face editor, a tap
// on a reading picks its slot, and each edit shows as it is made: whatever
// the editor asks here tells the face the editor has it (Lib.Editor), and
// the frame it then gives is the face whole.
class InscriptionDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as InscriptionView;
    private var _held as String? = null;         // the editor's style and colours at its last event

    function initialize(view as InscriptionView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        var xy = clickEvent.getCoordinates();
        if (_view.timeAt(xy[0], xy[1])) {
            Lib.Look.next();
            _view.reloadSettings();
            WatchUi.requestUpdate();
            return true;
        }
        if (!(Toybox has :Complications)) {
            return false;
        }
        var id = _view.targetAt(xy[0], xy[1]);
        if (id == null) {
            return false;
        }
        try {
            Complications.exitTo(id);
            return true;
        } catch (e) {
            return false;   // no widget for this on this watch
        }
    }

    // In the editor: the mark of the reading being changed (Lib.Mark), its
    // room on the face
    function getComplicationDrawable(complication as WatchFaceConfig.ComplicationRef) as WatchUi.Drawable or WatchUi.ComplicationDrawableRef or Null {
        Lib.Editor.asked();
        var slot = complication.uniqueIdentifier;
        var room = (slot != null) ? _view.slotRoom(slot) : null;
        return (room != null) ? Lib.Mark.of(room) : null;
    }

    // The editor changed the style, a colour or a reading: it wins over the
    // phone app's settings until they are next changed. A style or a colour
    // chosen there shows as it is chosen: the frame the editor then gives is
    // the face whole (InscriptionView), and they are the wearer's own look's,
    // where another look draws its own in their place, so with another look
    // on the wearer's own goes on. Only when one of them moved: the editor's
    // first event, sent as its pages open, moves none, and a reading shows
    // in every look. Once the edit is taken, the editor is told what the
    // face shows in each place: its page of readings names them
    function onWatchFaceConfigEdited(options as {:configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType?,
                                                 :committed as Boolean}) as Void {
        Lib.Editor.asked();                 // the watch draws the face there only as the wearer moves: each frame whole
        Lib.Whose.names(options);          // the configuration the editor is at: the one read and told
        Lib.Config.changedInEditor();
        var now = held();
        var was = _held;
        _held = now;
        if (was != null && now != null && !was.equals(now) && Lib.Look.mode() != Lib.Look.YOURS) {
            Lib.Look.take(Lib.Look.YOURS);
        }
        _view.reloadSettings();
        _view.tell();
        WatchUi.requestUpdate();
    }

    // The editor's style and its two colours as it holds them now, in a
    // word to tell a move by; null on a watch with no such editor
    private function held() as String? {
        var s = (Application has :WatchFaceConfig) ? Lib.Whose.settings() : null;
        if (s == null) {
            return null;
        }
        var accent = s.accentColor;
        var data = s.complicationColor;
        return "" + s.styleId + "/" + ((accent != null) ? accent.color : null) + "/" + ((data != null) ? data.color : null);
    }

    // In the editor: a tap on a reading selects that slot
    function onTap(clickEvent as ClickEvent) as Boolean {
        var xy = clickEvent.getCoordinates();
        var slot = _view.slotAt(xy[0], xy[1]);
        if (slot == null) {
            return false;
        }
        Lib.Editor.asked();
        setSelectedComplication(slot);
        return true;
    }

    // The firmware calls this when onUpdate takes too long in low power mode
    function onPowerBudgetExceeded(powerInfo as WatchFacePowerInfo) as Void {
        Lib.Timing.say("Inscription: power budget exceeded");
    }
}
