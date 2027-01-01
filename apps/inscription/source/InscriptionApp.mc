import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Inscription: the time struck large like a coin, your readings round the
// rim, and a standby that stays on (designs/README.md, design #17).
class InscriptionApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    private var _view as InscriptionView?;

    // The watch's own face editor says so when it is the one starting the face;
    // and a start names the configuration the watch shows the face with
    function onStart(state as Dictionary?) as Void {
        Lib.Editor.begun(state);
        Lib.Whose.names(state);
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new InscriptionView();
        if (Lib.Editor.on) {
            view.tell();               // the editor's page of readings names the ones the face shows
        }
        _view = view;
        return [view, new InscriptionDelegate(view)];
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
