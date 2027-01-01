// Installed by designs/gen_texture.py from designs/texture/mc/TextureApp.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Pins (design #88), one of the Texture faces. A pinscreen fills the screen, and the time is the pins pushed out, shown by their height alone.
// The time is never drawn on top of the texture: it is the texture's own
// elements in another state. A press and hold flutters the texture and
// lands it in its next colouring. The time and the
// texture: no readings.
class TextureApp extends Application.AppBase {

    private var _view as TextureView?;

    function initialize() {
        AppBase.initialize();
    }

    // The watch's own face editor says so when it is the one starting the face
    function onStart(state as Dictionary?) as Void {
        Lib.Editor.begun(state);
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new TextureView();
        if (Lib.Editor.on) {
            // The editor began this start: what it holds is taken before the first frame, as at the event it
            // sends at once with nothing moved, which may have no frame after it
            view.changedInEditor();
        }
        _view = view;
        return [view, new TextureDelegate(view)];
    }

    // The settings on the watch itself, for every watch: the phone app's
    // list as a menu (Lib.WatchMenu, Choices)
    function getSettingsView() as [Views] or [Views, InputDelegates] or Null {
        return Lib.WatchMenu.view(WatchUi.loadResource(Rez.Strings.AppName) as String, Choices.entries());
    }

    // A look or a colouring chosen in the phone app or the watch's settings
    // menu: the face takes it at once, without the flutter (that is the hold's)
    function onSettingsChanged() as Void {
        var view = _view;
        if (view != null) {
            view.changedOnPhone();
        } else {
            Looks.changedOnPhone();         // the menu alone, no face under it
        }
        WatchUi.requestUpdate();
    }
}
