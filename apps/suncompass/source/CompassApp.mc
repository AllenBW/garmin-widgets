import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Sun Compass (designs/README.md, design #8): a compass rose that turns
// with the watch, with today's sun path drawn across the sky inside it.
// The glance says where the sun is now; the app adds the live heading.
(:glance)
class CompassApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    // Left out of the sample build (sample.jungle), so the simulator opens the app
    (:glanceview)
    function getGlanceView() as [GlanceView] or [GlanceView, GlanceViewDelegate] or Null {
        return [new CompassGlance()];
    }

    function getGlanceTheme() as AppBase.GlanceTheme {
        return AppBase.GLANCE_THEME_GOLD;
    }

    (:typecheck(disableGlanceCheck))
    function getInitialView() as [Views] or [Views, InputDelegates] {
        return news([new CompassView(), new Lib.News.Opener()]);
    }

    // after an update, what it brought first (Lib.News), and MENU shows it again; a place kept means it has been opened
    (:live, :typecheck(disableGlanceCheck))
    function news(app as [Views, InputDelegates]) as [Views, InputDelegates] {
        Lib.News.set(Rez.Strings.AppName, Rez.Strings.Version, Rez.Strings.WhatsNew, 0xFFB020);
        return Lib.News.first(Application.Storage.getValue(Lib.Location.KEY) != null, app);
    }

    // The sample build's captures open on the app itself, never on What's new
    (:sample, :typecheck(disableGlanceCheck))
    function news(app as [Views, InputDelegates]) as [Views, InputDelegates] {
        Lib.News.set(Rez.Strings.AppName, Rez.Strings.Version, Rez.Strings.WhatsNew, 0xFFB020);
        return app;
    }
}
