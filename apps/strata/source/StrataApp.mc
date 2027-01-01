import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Strata: the Today list drawn into a field of soil layers (designs/README.md, design #12).
class StrataApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    private var _view as StrataView?;

    // The watch's own face editor says so when it is the one starting the face;
    // and a start names the configuration the watch shows the face with
    function onStart(state as Dictionary?) as Void {
        Lib.Editor.begun(state);
        Lib.Whose.names(state);
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new StrataView();
        if (Lib.Editor.on) {
            view.tell();               // the editor's page of readings names the ones the face shows
        }
        _view = view;
        return [view, new StrataDelegate(view)];
    }

    // The settings on the watch itself, for every watch: the phone app's
    // list as a menu (Lib.WatchMenu, Choices)
    function getSettingsView() as [Views] or [Views, InputDelegates] or Null {
        return Lib.WatchMenu.view(WatchUi.loadResource(Rez.Strings.AppName) as String, Choices.entries());
    }

    // A choice made in the phone app or the watch's settings menu wins over
    // the last hold and over the watch face editor, until the editor is used
    // again (Choices.editor)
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
