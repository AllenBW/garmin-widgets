import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Sound Level (designs/README.md, design #14): an approximate sound
// level meter from the watch microphone, with the danger range from the
// NIOSH exposure limit and a cue by every button. The glance is the last
// reading; the app listens while it is open and keeps no audio.
(:glance)
class SoundApp extends Application.AppBase {

    private var _view as SoundView?;

    function initialize() {
        AppBase.initialize();
    }

    // Left out of the sample build (the simulator opens an app with a
    // glance on its glance; sample.jungle)
    (:glanceview, :typecheck(disableBackgroundCheck))
    function getGlanceView() as [GlanceView] or [GlanceView, GlanceViewDelegate] or Null {
        return [new SoundGlance()];
    }

    function getGlanceTheme() as AppBase.GlanceTheme {
        return AppBase.GLANCE_THEME_BLUE;
    }

    (:typecheck(disableGlanceCheck))
    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new SoundView();
        _view = view;
        return news([view, new SoundDelegate(view)]);
    }

    // after an update, what it brought first (Lib.News); a kept loudest moment means it has been used
    (:live, :typecheck(disableGlanceCheck))
    function news(app as [Views, InputDelegates]) as [Views, InputDelegates] {
        Lib.News.set(Rez.Strings.AppName, Rez.Strings.Version, Rez.Strings.WhatsNew, 0x5AC8FA);
        return Lib.News.first(Application.Storage.getValue(SoundStore.KEY) != null, app);
    }

    // The sample build's captures open on the app itself, never on What's new
    (:sample, :typecheck(disableGlanceCheck))
    function news(app as [Views, InputDelegates]) as [Views, InputDelegates] {
        Lib.News.set(Rez.Strings.AppName, Rez.Strings.Version, Rez.Strings.WhatsNew, 0x5AC8FA);
        return app;
    }

    // Settings edited on the phone while the app is open
    (:typecheck(disableGlanceCheck))
    function onSettingsChanged() as Void {
        var view = _view;
        if (view != null) {
            view.reloadSettings();
            WatchUi.requestUpdate();
        }
    }

    // Leaving the app: stop the microphone, keep the last reading for the glance
    (:typecheck(disableGlanceCheck))
    function onStop(state as Dictionary?) as Void {
        var view = _view;
        if (view != null) {
            view.shutdown();
        }
    }
}
