// Installed by designs/gen_garden.py from designs/garden/mc/GardenApp.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Garden (design #83): six plants of a region on its horizon, under a Sun
// that crosses the screen from the watch's own sunrise to its sunset. They grow with the day's steps, flower and fruit
// past the goal, and one new plant comes each day. The time, the date and
// the garden: no readings (the Pro has those).
class GardenApp extends Application.AppBase {

    private var _view as GardenView?;

    function initialize() {
        AppBase.initialize();
    }

    // The watch's own face editor says so when it is the one starting the face
    function onStart(state as Dictionary?) as Void {
        Lib.Editor.begun(state);
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new GardenView();
        _view = view;
        return [view, new GardenDelegate(view)];
    }

    // The settings on the watch itself, for every watch: the phone app's
    // list as a menu (Lib.WatchMenu, Choices)
    function getSettingsView() as [Views] or [Views, InputDelegates] or Null {
        return Lib.WatchMenu.view(WatchUi.loadResource(Rez.Strings.AppName) as String, Choices.entries());
    }

    // A choice made in the phone app or the watch's settings menu wins over
    // the last hold and over the watch face editor, setting by setting
    function onSettingsChanged() as Void {
        Lib.Garden.changedOnPhone();
        var view = _view;
        if (view != null) {
            view.bed().phoneChanged();
            view.reloadSettings();
        }
        WatchUi.requestUpdate();
    }
}
