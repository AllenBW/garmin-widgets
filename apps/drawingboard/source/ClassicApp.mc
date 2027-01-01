// Installed by designs/gen_classic.py from designs/classic/mc/ClassicApp.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Drawing Board, one of the classical faces: a dial, two hands and a second hand,
// lit from one place. The hands, the light, the second hand and the standby
// are the series' own (designs/classic/mc), the same in every face; the dial
// is this one's (Dial.mc, Face.mc).
class ClassicApp extends Application.AppBase {

    private var _view as ClassicView?;

    function initialize() {
        AppBase.initialize();
    }

    // The watch's own face editor says so when it is the one starting the face
    function onStart(state as Dictionary?) as Void {
        Lib.Editor.begun(state);
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new ClassicView();
        _view = view;
        return [view, new ClassicDelegate(view)];
    }

    // The settings on the watch itself, for every watch: the phone app's
    // list as a menu (Lib.WatchMenu, Choices)
    function getSettingsView() as [Views] or [Views, InputDelegates] or Null {
        return Lib.WatchMenu.view(WatchUi.loadResource(Rez.Strings.AppName) as String, Choices.entries());
    }

    // A choice made in the phone app or the watch's settings menu wins over
    // the last hold and over the watch face editor
    function onSettingsChanged() as Void {
        Looks.changedOnPhone();
        var view = _view;
        if (view != null) {
            view.reloadSettings();
        }
        WatchUi.requestUpdate();
    }
}
