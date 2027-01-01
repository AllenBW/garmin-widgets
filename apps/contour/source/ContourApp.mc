import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Contour: the time as high ground on a topographic map (design #45).
class ContourApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    private var _view as ContourView?;

    // The watch's own face editor says so when it is the one starting the
    // face: its first frame is then the face whole, and it is told the
    // readings before its pages open (Extras.layout). And a start names the
    // configuration the face is shown with: the one read and told
    function onStart(state as Dictionary?) as Void {
        Lib.Editor.begun(state);
        Lib.Picks.name(state);
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new ContourView();
        _view = view;
        return [view, new ContourDelegate(view)];
    }

    // The settings on the watch itself, for every watch: the phone app's
    // list as a menu (Lib.WatchMenu, Choices)
    function getSettingsView() as [Views] or [Views, InputDelegates] or Null {
        var entries = Choices.entries();
        entries.addAll(ReadingChoices.entries());
        return Lib.WatchMenu.view(WatchUi.loadResource(Rez.Strings.AppName) as String, entries);
    }

    // A choice made in the phone app or the watch's settings menu wins over
    // the last hold and over the watch face editor; of the readings, only
    // the slots the phone changed (Lib.Picks)
    function onSettingsChanged() as Void {
        Theme.changedOnPhone();
        var view = _view;
        if (view != null) {
            view.reloadSettings();
        }
        Extras.phoneChanged();
        WatchUi.requestUpdate();
    }
}
