import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Overlap: the hours enormous and quiet, the minutes bright in front,
// and a standby that stays on (designs/README.md, design #18).
class OverlapApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    private var _view as OverlapView?;

    // A start: whether the watch face editor began it, and the configuration
    // the watch shows the face with, where it says
    function onStart(state as Dictionary?) as Void {
        Lib.Editor.begun(state);
        Lib.Whose.names(state);
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new OverlapView();
        if (Lib.Editor.on) {
            view.tell();               // the editor's page of readings names the ones the face shows
        }
        _view = view;
        return [view, new OverlapDelegate(view)];
    }

    // The settings on the watch itself, for every watch: the phone app's
    // list as a menu (Lib.WatchMenu, Choices)
    function getSettingsView() as [Views] or [Views, InputDelegates] or Null {
        return Lib.WatchMenu.view(WatchUi.loadResource(Rez.Strings.AppName) as String, Choices.entries());
    }

    // The settings changed in the phone app, the watch's settings menu (or
    // the simulator's settings editor): they win over the watch face editor
    // until it is next used
    function onSettingsChanged() as Void {
        Lib.Config.changedOnPhone();
        var view = _view;
        if (view != null) {
            view.reloadSettings();
            view.tell();               // and the editor names what is now shown
        }
        WatchUi.requestUpdate();
    }
}
