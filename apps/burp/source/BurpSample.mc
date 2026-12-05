import Toybox.Application;
import Toybox.Lang;
import Toybox.Time;

// The sample build's made-up day (sample.jungle): the simulator has no
// baby, so the store's screenshots and every design capture come from
// this. Normal builds leave it out and seed() does nothing.
module BurpSample {

    (:live)
    function seed() as Void {
    }

    // An evening of feeds ending in a cluster, and a feed twelve minutes
    // in on the left with one burp cue behind it
    (:sample)
    function seed() as Void {
        var now = Time.now().value();
        var m = 60;
        BurpLog.clear();
        // minutes ago, first side, minutes left, right, on a bottle, burps, ml, milk
        var feeds = [
            [540, SIDE_RIGHT, 9, 11, 0, 1, -1, 0],
            [395, SIDE_LEFT, 14, 6, 0, 1, -1, 0],
            [250, SIDE_BOTTLE, 0, 0, 16, 2, 90, BurpSession.MILK_BREAST],
            [150, SIDE_RIGHT, 8, 12, 0, 1, -1, 0],
            [95, SIDE_LEFT, 11, 0, 0, 1, -1, 0],
            [80, SIDE_RIGHT, 5, 9, 0, 1, -1, 0]
        ] as Array<Array<Number>>;
        for (var i = 0; i < feeds.size(); i++) {
            var f = feeds[i];
            var start = now - f[0] * m;
            var bottle = f[4] > 0;
            BurpLog.add([start, start + (f[2] + f[3] + f[4] + 2 * f[5]) * m, f[1], f[2] * m, f[3] * m, f[4] * m, f[5],
                         f[6], f[7], bottle ? start : 0, 0] as Array<Number>);
        }
        BurpLog.summarize();
        Properties.setValue("Night", (page() == NIGHT) ? 1 : 0);
        BurpPumps.clear();
        BurpPumps.add(now - 300 * m, now - 280 * m, BurpPumps.BOTH, 140);
        if (page() == PUMP) {
            BurpPumps.begin(now - 9 * m - 12, BurpPumps.BOTH);
        }
        var session = new BurpSession(BurpSettings.plan());
        if (page() != HOME && page() != PUMP) {
            session.feed(SIDE_LEFT, now - 12 * m);
        }
        if (page() == BURP) {
            session.burp(now - 40);
        }
        BurpLog.keep(session);
    }

    // The screen the sample build opens on: sample.jungle keeps the feed in
    // progress, sample-home.jungle and sample-burp.jungle the other two,
    // sample-night.jungle the feed in the night colours, sample-pump.jungle
    // a pumping session
    enum { FEED, HOME, BURP, NIGHT, PUMP }

    (:sample, :shotfeed)
    function page() as Number {
        return FEED;
    }

    (:sample, :shotpump)
    function page() as Number {
        return PUMP;
    }

    (:sample, :shotnight)
    function page() as Number {
        return NIGHT;
    }

    (:sample, :shothome)
    function page() as Number {
        return HOME;
    }

    (:sample, :shotburp)
    function page() as Number {
        return BURP;
    }
}
