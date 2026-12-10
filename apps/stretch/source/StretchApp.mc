import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Stretching God (designs/README.md, design #20): guided stretching, each
// stretch drawn as a moving figure and coached through the hold, the
// release and both sides, strung into routines for the morning, before
// and after an activity, the desk and bedtime. The glance suggests the
// routine for now; the app plays it.
(:glance)
class StretchApp extends Application.AppBase {

    private var _view as StretchView?;

    function initialize() {
        AppBase.initialize();
    }

    (:glanceview)
    function getGlanceView() as [GlanceView] or [GlanceView, GlanceViewDelegate] or Null {
        return [new StretchGlance()];
    }

    function getGlanceTheme() as AppBase.GlanceTheme {
        return AppBase.GLANCE_THEME_GOLD;
    }

    (:typecheck(disableGlanceCheck))
    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new StretchView();
        _view = view;
        return news([view, new StretchDelegate(view)]);
    }

    // after an update, what it brought first (Lib.News); the safety pages read means it has been opened
    (:live, :typecheck(disableGlanceCheck))
    function news(app as [Views, InputDelegates]) as [Views, InputDelegates] {
        Lib.News.set(Rez.Strings.AppName, Rez.Strings.Version, Rez.Strings.WhatsNew, 0xFF8A4C);
        return Lib.News.first(Application.Storage.getValue(StretchText.SAFETY_SEEN) != null, app);
    }

    // The sample build's captures open on the app itself, never on What's new
    (:sample, :typecheck(disableGlanceCheck))
    function news(app as [Views, InputDelegates]) as [Views, InputDelegates] {
        Lib.News.set(Rez.Strings.AppName, Rez.Strings.Version, Rez.Strings.WhatsNew, 0xFF8A4C);
        return app;
    }

    (:typecheck(disableGlanceCheck))
    function onSettingsChanged() as Void {
        WatchUi.requestUpdate();
    }

    // Leaving mid-routine keeps what was done
    (:typecheck(disableGlanceCheck))
    function onStop(state as Dictionary?) as Void {
        var view = _view;
        if (view != null) {
            view.shutdown();
        }
    }
}
