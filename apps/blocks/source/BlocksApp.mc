import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Blocks: a face made of numbers, sized by importance and coloured by family
// (designs/README.md, design #21).
class BlocksApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    private var _view as BlocksView?;

    // The watch's own face editor says so when it is the one starting the face
    function onStart(state as Dictionary?) as Void {
        Lib.Editor.begun(state);
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new BlocksView();
        _view = view;
        return [view, new BlocksDelegate(view)];
    }

    // The settings on the watch itself, for every watch: the phone app's
    // list as a menu (Lib.WatchMenu, Choices)
    function getSettingsView() as [Views] or [Views, InputDelegates] or Null {
        return Lib.WatchMenu.view(WatchUi.loadResource(Rez.Strings.AppName) as String, Choices.entries());
    }

    // The settings changed in the phone app or the watch's settings menu:
    // they win over the watch face editor until it is next used, and a new
    // look chosen there wins over the last hold
    function onSettingsChanged() as Void {
        Lib.Config.changedOnPhone();
        var view = _view;
        if (view != null) {
            view.reloadSettings();
        }
        WatchUi.requestUpdate();
    }
}
