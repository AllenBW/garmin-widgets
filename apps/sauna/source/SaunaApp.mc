import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Sauna (designs/README.md, design #10): a sauna visit, round by round,
// with the door noticed by the watch's own thermometer, the heart-rate
// recovery after each round, and the visit saved to Garmin Connect. The
// glance is the last visit; the app records a new one.
(:glance)
class SaunaApp extends Application.AppBase {

    private var _view as SaunaView?;
    private var _glance as SaunaGlance?;

    function initialize() {
        AppBase.initialize();
    }

    // Left out of the sample build (the simulator opens an app with a
    // glance on its glance; sample.jungle)
    (:glanceview, :typecheck(disableBackgroundCheck))
    function getGlanceView() as [GlanceView] or [GlanceView, GlanceViewDelegate] or Null {
        var glance = new SaunaGlance();
        _glance = glance;
        return [glance];
    }

    function getGlanceTheme() as AppBase.GlanceTheme {
        return AppBase.GLANCE_THEME_RED;
    }

    (:typecheck(disableGlanceCheck))
    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new SaunaView();
        _view = view;
        return news([view, new SaunaDelegate(view)]);
    }

    // after an update, what it brought first (Lib.News); a watch with visits kept has used it before
    (:live, :typecheck(disableGlanceCheck))
    function news(app as [Views, InputDelegates]) as [Views, InputDelegates] {
        Lib.News.set(Rez.Strings.AppName, Rez.Strings.Version, Rez.Strings.WhatsNew, SaunaView.EMBER_COLOUR);
        return Lib.News.first(Application.Storage.getValue(SaunaHistory.KEY) != null, app);
    }

    // The sample build's captures open on the app itself, never on What's new
    (:sample, :typecheck(disableGlanceCheck))
    function news(app as [Views, InputDelegates]) as [Views, InputDelegates] {
        Lib.News.set(Rez.Strings.AppName, Rez.Strings.Version, Rez.Strings.WhatsNew, SaunaView.EMBER_COLOUR);
        return app;
    }

    // Settings edited on the phone while the app or the glance is open
    (:typecheck(disableGlanceCheck))
    function onSettingsChanged() as Void {
        var glance = _glance;
        if (glance != null) {
            glance.reload();
            WatchUi.requestUpdate();
        }
        var view = _view;
        if (view != null) {
            view.reloadSettings();
            WatchUi.requestUpdate();
        }
    }

    // Leaving the app mid-visit keeps the recording rather than losing it
    (:typecheck(disableGlanceCheck))
    function onStop(state as Dictionary?) as Void {
        var view = _view;
        if (view != null) {
            view.shutdown();
        }
    }
}
