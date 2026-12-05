import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

// What a notification's button asks the app to do when it opens
(:glance, :background) const ACT_OPEN = 0;
(:glance, :background) const ACT_BURP = 1;
(:glance, :background) const ACT_OTHER = 2;
(:glance, :background) const ACT_DONE = 3;
(:glance, :background) const ACT_STILL = 4;   // "Still feeding": answers the question, nothing else

// The cues with the app closed. A watch-app opened from the glance list is
// closed by the watch after a while, and nobody holds a watch open through
// a feed, so the next things to say are left in the store (BurpStore.CUES)
// and the watch wakes this service at the first of them. It posts a
// notification with the next step on it and asks to be woken for the one
// after. It changes nothing: the feed is put right when the app opens.
// The same waking does the sheet's round (BurpSender).
(:background)
class BurpService extends System.ServiceDelegate {

    static const LATE = 10 * 60;    // a cue this old is not worth saying
    static const APART = 5 * 60;    // the watch will not wake a service sooner than this after the last time
    static const SOON = 30;         // a cue this near is said now rather than woken for again

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        var now = Time.now().value();
        var open = Storage.getValue(BurpStore.OPEN);
        var shown = (open instanceof Number) && now - open < BurpStore.OPEN_FOR;
        plan(now, SOON);    // first: whatever goes wrong below, the next waking is set
        var cues = BurpStore.numbers(BurpStore.CUES);
        if (cues != null && !shown) {
            var say = -1;
            for (var i = 0; i + BurpStore.CUE_WIDTH <= cues.size() && cues[i] <= now + SOON; i += BurpStore.CUE_WIDTH) {
                say = i;
            }
            if (say >= 0 && now - cues[say] < LATE) {
                try {
                    post(cues[say + 1], cues[say + 2], cues[say + 3]);
                } catch (e) {
                    // the next cue is still woken for
                }
            }
        }
        if (!shown) {
            try {
                remind(now);
            } catch (e) {
                // likewise
            }
        }
        // and the sheet's round, unless the app is open and doing its own
        if (shown || !new BurpSender(method(:done)).send()) {
            Background.exit(null);
        }
    }

    function done(ok as Boolean) as Void {
        Background.exit(ok);
    }

    // When the next feed is due (the setting, from the last feed's start,
    // either watch's), or 0: none set, a feed running, or already said
    static function dueAt(now as Number) as Number {
        var every = 0;
        try {
            var v = Properties.getValue("FeedEvery");
            every = (v instanceof Number) ? v : 0;
        } catch (e) {
            // an older install
        }
        var last = BurpStore.last(now);
        if (every <= 0 || last == null || BurpStore.live(now) != null) {
            return 0;
        }
        var said = Storage.getValue(SAID_DUE);
        if (said instanceof Number && said == last[0]) {
            return 0;
        }
        return last[0] + every * 60;
    }

    static const SAID_DUE = "saidDue";      // the start of the feed whose reminder has been given

    // Between feeds the watch may also have to say: a feed is due (FEED),
    // the upright time after a feed is over (UPRIGHT), what is left in the
    // last bottle should go (LEFTOVER). Each is said once.
    static const FEED = 1;
    static const UPRIGHT = 2;
    static const LEFTOVER = 3;

    // Those not yet said: [time, kind] each
    static function reminders(now as Number) as Array<[Number, Number]> {
        var out = [] as Array<[Number, Number]>;
        var due = dueAt(now);
        if (due > 0) {
            out.add([due, FEED]);
        }
        var up = Storage.getValue(BurpStore.UPRIGHT);
        if (up instanceof Number && up > 0 && !said(UPRIGHT, up)) {
            out.add([up, UPRIGHT]);
        }
        var last = BurpStore.numbers(BurpStore.LAST);
        if (last != null && last.size() >= 5 && last[4] > 0 && !said(LEFTOVER, last[4])) {
            out.add([last[4], LEFTOVER]);
        }
        return out;
    }

    static function said(kind as Number, time as Number) as Boolean {
        var v = Storage.getValue("said" + kind);
        return (v instanceof Number) && v == time;
    }

    // Mark a reminder said; for FEED by the start of the feed it counts from
    static function sayOnce(kind as Number, time as Number, now as Number) as Void {
        if (kind == FEED) {
            var last = BurpStore.last(now);
            if (last != null) {
                Storage.setValue(SAID_DUE, last[0]);
            }
        } else {
            Storage.setValue("said" + kind, time);
        }
    }

    // [the line, the one under it] for a reminder
    static function words(kind as Number, now as Number) as [String, String] {
        if (kind == UPRIGHT) {
            return ["Upright time is done", "She can lie down when she is settled."];
        }
        if (kind == LEFTOVER) {
            return ["Leftover bottle: time is up", "Throw out what is left in it."];
        }
        var last = BurpStore.last(now);
        return ["Time for a feed", (last != null && last[2] >= 0) ? BurpText.side(last[2]) + " next." : ""];
    }

    // What has come due, said as a notification, once
    private function remind(now as Number) as Void {
        var all = reminders(now);
        for (var i = 0; i < all.size(); i++) {
            var at = all[i][0];
            if (at <= now + SOON && now - at < LATE) {
                var w = words(all[i][1], now);
                sayOnce(all[i][1], at, now);
                if (Toybox has :Notifications) {
                    Toybox.Notifications.showNotification("Burp", w[0], {:body => w[1], :data => ACT_OPEN, :dismissPrevious => false});
                } else {
                    Background.requestApplicationWake(w[0]);
                }
            }
        }
    }

    // Set the one waking the watch allows: the next cue while a feed is
    // open; the feed-due reminder when it comes before the sheet's next
    // round; else the sheet's round, every SYNC_MINUTES while there is a
    // link (the other watch may have fed her); else none
    // `soon`: the service says a cue this near at once, so it wakes only
    // for later ones; the app (closing, or hiding under a menu) passes 0,
    // so a cue due in the next seconds is not lost
    static function plan(now as Number, soon as Number) as Void {
        var cues = BurpStore.numbers(BurpStore.CUES);
        if (cues != null) {
            for (var i = 0; i + BurpStore.CUE_WIDTH <= cues.size(); i += BurpStore.CUE_WIDTH) {
                if (cues[i] > now + soon) {
                    wake(cues[i], now);
                    return;
                }
            }
        }
        // no cue left, but a feed open: wake when it ends by itself, so the
        // reminders and the next breast follow it
        var live = BurpStore.numbers(BurpStore.LIVE);
        if (live != null && live.size() >= 9 && live[6] != 0x7FFFFFFF && live[6] + 1 > now + soon) {
            wake(live[6] + 1, now);
            return;
        }
        // the soonest reminder between feeds, when it comes before the sheet's next round
        var all = reminders(now);
        var due = 0;
        for (var i = 0; i < all.size(); i++) {
            if (all[i][0] > now + soon && (due == 0 || all[i][0] < due)) {
                due = all[i][0];
            }
        }
        if (due > 0 && (BurpSender.url().length() == 0 || due < now + BurpSender.SYNC_MINUTES * 60)) {
            wake(due, now);
            return;
        }
        try {
            var set = Background.getTemporalEventRegisteredTime();
            if (BurpSender.url().length() == 0) {
                if (set != null) {
                    Background.deleteTemporalEvent();
                }
            } else if (!(set instanceof Time.Duration)) {
                Background.registerForTemporalEvent(new Time.Duration(BurpSender.SYNC_MINUTES * 60));
            }
        } catch (e) {
            // the app sets it again when it next opens
        }
    }

    // Wake the service at `time`. The watch refuses a waking sooner than
    // APART after the last one (unless the app has been started since), so
    // then it is as soon after `time` as that allows.
    static function wake(time as Number, now as Number) as Void {
        try {
            Background.registerForTemporalEvent(new Time.Moment(time));
        } catch (e) {
            try {
                Background.registerForTemporalEvent(new Time.Moment(now + APART));
            } catch (e2) {
                // the app sets it again when it next opens
            }
        }
    }

    private function post(cue as Number, side as Number, minutes as Number) as Void {
        if (cue == CUE_BREAK_OVER || cue == CUE_UNANSWERED || cue == CUE_NONE) {
            return;     // the feed has ended by itself: nothing to do about it
        }
        if (cue == CUE_SIDE_LONG && night()) {
            return;     // a note only at night, as in the app: the watch may be under her head
        }
        var words = BurpText.cue(cue, side, minutes);
        var live = BurpStore.numbers(BurpStore.LIVE);
        var start = (live != null && live.size() >= 6) ? live[5] : 0;     // which feed the buttons are for
        if (!(Toybox has :Notifications)) {
            Background.requestApplicationWake(words[0]);
            return;
        }
        var actions = [] as Array<Toybox.Notifications.Action>;
        if (cue == CUE_BURP_TRIED) {
            if (side != SIDE_BOTTLE) {
                actions.add({:label => "Other side", :data => [ACT_OTHER, start]});
            }
            actions.add({:label => "Done", :data => [ACT_DONE, start]});
        } else if (cue == CUE_FEED_LONG) {
            // answered here, or the feed is saved as ending when this was asked
            actions.add({:label => "Still feeding", :data => [ACT_STILL, start]});
            actions.add({:label => "Done", :data => [ACT_DONE, start]});
        } else if (cue == CUE_MILK_OLD) {
            actions.add({:label => "Done", :data => [ACT_DONE, start]});
        } else {
            actions.add({:label => "Burp now", :data => [ACT_BURP, start]});
        }
        Toybox.Notifications.showNotification("Burp", words[0],
            {:body => words[1], :data => [ACT_OPEN, start], :actions => actions, :dismissPrevious => true});
    }

    // Night as the app has it: the setting, or on Auto from 21:00 to 7:00
    static function night() as Boolean {
        var v = null;
        try {
            v = Properties.getValue("Night");
        } catch (e) {
            // an older install
        }
        if (v instanceof Number && v != 0) {
            return v == 1;
        }
        var hour = System.getClockTime().hour;
        return hour >= 21 || hour < 7;
    }
}
