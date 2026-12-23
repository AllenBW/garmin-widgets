import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Burp (designs/README.md, design #62): a feed timed from the first latch
// or sip, a burp when she changes breast, the other side, done; which
// breast is next and how long since she was last fed, on the glance. The
// timings follow the published guidance (BurpPlan).
//
// Runs in three places: the background service (BurpService, which says
// the cues when the app is closed), the glance (BurpGlance) and the app.
(:background, :glance)
class BurpApp extends Application.AppBase {

    private var _view as BurpView?;
    private var _glance as BurpGlance?;         // the glance row, when this is the glance
    private var _act as Object? = ACT_OPEN;    // what a notification's button asked for: [what, the feed's start]
    private var _listening as Boolean = false;

    function initialize() {
        AppBase.initialize();
    }

    // Opened from a cue's notification: its button's action comes with it
    function onStart(state as Dictionary?) as Void {
        if (state != null) {
            var act = state.get(:launchedFromNotification) as Object?;
            if (act != null) {
                _act = act;
            }
        }
    }

    (:typecheck(disableGlanceCheck))
    function getServiceDelegate() as [System.ServiceDelegate] {
        return [new BurpService()];
    }

    // Left out of the sample build's captures of the app (the simulator
    // opens an app with a glance on its glance; sample.jungle)
    (:glanceview, :typecheck(disableBackgroundCheck))
    function getGlanceView() as [GlanceView] or [GlanceView, GlanceViewDelegate] or Null {
        var glance = new BurpGlance();
        _glance = glance;
        return [glance];
    }

    function getGlanceTheme() as AppBase.GlanceTheme {
        return AppBase.GLANCE_THEME_GOLD;
    }

    (:typecheck([disableBackgroundCheck, disableGlanceCheck]))
    function getInitialView() as [Views] or [Views, InputDelegates] {
        BurpSample.seed();
        var view = new BurpView(_act);
        _view = view;
        return news([view, new BurpDelegate(view)]);
    }

    // after an update, what it brought first (Lib.News); this install's id means it has been opened
    (:live, :typecheck([disableBackgroundCheck, disableGlanceCheck]))
    function news(app as [Views, InputDelegates]) as [Views, InputDelegates] {
        Lib.News.set(Rez.Strings.AppName, Rez.Strings.Version, Rez.Strings.WhatsNew, 0xF2D9A0);
        return Lib.News.first(Application.Storage.getValue(BurpStore.ID) != null, app);
    }

    // The sample build's captures open on the app itself, never on What's new
    (:sample, :typecheck([disableBackgroundCheck, disableGlanceCheck]))
    function news(app as [Views, InputDelegates]) as [Views, InputDelegates] {
        Lib.News.set(Rez.Strings.AppName, Rez.Strings.Version, Rez.Strings.WhatsNew, 0xF2D9A0);
        return app;
    }

    // The notifications' buttons, heard from when the screen is up (the
    // registration replays any waiting at once: before the first view
    // existed, they pushed screens under it)
    (:typecheck([disableBackgroundCheck, disableGlanceCheck]))
    static function listen() as Void {
        var app = Application.getApp();
        if (app instanceof BurpApp) {
            app.startListening();
        }
    }

    (:typecheck([disableBackgroundCheck, disableGlanceCheck]))
    function startListening() as Void {
        if (!_listening && (Toybox has :Notifications)) {
            _listening = true;
            Toybox.Notifications.registerForNotificationMessages(method(:onNotification));
        }
    }

    // A cue's button pressed while the app is already running
    (:typecheck([disableBackgroundCheck, disableGlanceCheck]))
    function onNotification(message as Toybox.Notifications.NotificationMessage) as Void {
        var view = _view;
        if (view != null && message.type == Toybox.Notifications.NOTIFICATION_MESSAGE_TYPE_SELECTED) {
            view.act(message.action);
        }
    }

    // The timings changed on the phone
    (:typecheck([disableBackgroundCheck, disableGlanceCheck]))
    function onSettingsChanged() as Void {
        var view = _view;
        if (view != null) {
            view.reload();
        }
        WatchUi.requestUpdate();
    }

    // The service has been to the sheet: the other watch may have fed her.
    // A glance on screen reads the store again, as it reads it only once a
    // showing.
    (:typecheck(disableBackgroundCheck))
    function onBackgroundData(data as PersistableType) as Void {
        var glance = _glance;
        if (glance != null) {
            glance.reread();
        }
        WatchUi.requestUpdate();
    }

    // Leaving mid-feed leaves the feed running: the service says the cues
    (:typecheck([disableBackgroundCheck, disableGlanceCheck]))
    function onStop(state as Dictionary?) as Void {
        var view = _view;
        if (view != null) {
            view.shutdown();
        }
    }
}
