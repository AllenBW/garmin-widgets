import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.Time;
import Toybox.WatchUi;

// Run No Evil tests for Burp: scripts/test.sh burp [device]. The session is
// pure arithmetic, so a whole feed runs on made-up times; the log runs on
// the test app's own object store, emptied first.

(:test)
module BurpTestKit {
    const T = 1800000000;   // any moment
    const M = 60;

    function cue(session as BurpSession, now as Number) as Number {
        var c = session.poll(now);
        return (c == null) ? CUE_NONE : c[1];
    }

    // A finished feed: `left` and `right` minutes from `start`, begun on `first`
    function fed(start as Number, first as Number, left as Number, right as Number) as Array<Number> {
        return [start, start + (left + right) * M, first, left * M, right * M, 0, 1,
                BurpSession.UNKNOWN, BurpSession.MILK_NONE, 0, 0] as Array<Number>;
    }
}

// Left, a burp, right, done: the feed the app is for
(:test)
function testFeedLoop(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var s = new BurpSession(new BurpPlan());
    Test.assertMessage(s.finish(t) == null, "nothing to finish before a feed");
    s.feed(SIDE_LEFT, t);
    Test.assertEqualMessage(s.phase, PHASE_FEED, "feeding");
    Test.assertEqualMessage(s.on(SIDE_LEFT, t + 4 * m), 4 * m, "the running stretch counts");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 10 * m), CUE_NONE, "nothing to say ten minutes in");
    s.burp(t + 10 * m);
    Test.assertEqualMessage(s.phase, PHASE_BREAK, "a burp is a break");
    Test.assertEqualMessage(s.burpLeft(t + 10 * m + 30), 90, "two minutes to try");
    Test.assertEqualMessage(s.feeding(t + 11 * m), 10 * m, "a burp is not feeding");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 11 * m), CUE_NONE, "still trying");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 12 * m), CUE_BURP_TRIED, "tried long enough");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 12 * m + 5), CUE_NONE, "said once");
    Test.assertEqualMessage(s.burpLeft(t + 13 * m), 0, "and no longer counted down");
    Test.assertEqualMessage(s.other(), SIDE_RIGHT, "the other breast is next");
    Test.assertMessage(!s.both(), "one breast so far");
    s.feed(s.other(), t + 13 * m);
    Test.assertMessage(s.both() == false, "the second has only just begun");
    s.burp(t + 21 * m);
    Test.assertMessage(s.both(), "both breasts now");
    var e = s.finish(t + 23 * m) as Array<Number>;
    Test.assertEqualMessage(e.size(), BurpLog.WIDTH, "the log's width");
    Test.assertEqualMessage(e.size(), BurpSession.WIDTH as Number, "which is the session's");
    Test.assertEqualMessage(e[BurpSession.START], t, "began at the latch");
    Test.assertEqualMessage(e[BurpSession.END], t + 21 * m, "ended when the feeding stopped, not after the burp");
    Test.assertEqualMessage(e[BurpSession.FIRST], SIDE_LEFT, "began on the left");
    Test.assertEqualMessage(e[BurpSession.LEFT], 10 * m, "ten on the left");
    Test.assertEqualMessage(e[BurpSession.RIGHT], 8 * m, "eight on the right");
    Test.assertEqualMessage(e[BurpSession.BURPS], 2, "two burps");
    Test.assertEqualMessage(e[BurpSession.AMOUNT], BurpSession.UNKNOWN, "no bottle, no amount");
    Test.assertEqualMessage(s.phase, PHASE_IDLE, "and the watch is idle again");
    return true;
}

// A burp of a few seconds is a brush of the screen or a switch, not a burp
(:test)
function testBrush(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var plan = new BurpPlan();
    plan.burpEvery = 5 * m;
    var s = new BurpSession(plan);
    s.feed(SIDE_LEFT, t);
    s.burp(t + 4 * m);
    s.feed(SIDE_LEFT, t + 4 * m + 6);
    Test.assertEqualMessage(s.burps, 0, "six seconds: not a burp");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 5 * m + 6), CUE_BURP_DUE, "and the gassy cue still counts the feeding before it");
    s.burp(t + 7 * m);
    s.feed(SIDE_RIGHT, t + 7 * m + 3);
    Test.assertEqualMessage(s.burps, 0, "burp then the other side at once: a switch");
    Test.assertEqualMessage(s.on(SIDE_LEFT, t + 8 * m), 7 * m - 6, "the brush itself is not feeding");
    s.burp(t + 9 * m);
    s.feed(SIDE_LEFT, t + 9 * m + 40);
    Test.assertEqualMessage(s.burps, 1, "forty seconds: a burp");
    var r = new BurpSession(plan);
    s.burp(t + 12 * m);
    r.load(s.save());
    r.feed(SIDE_LEFT, t + 12 * m + 5);
    Test.assertEqualMessage(r.burps, 1, "a brush is forgiven after the app restarts too");
    return true;
}

// A change of side with no burp, a pause, and a feed ended while feeding
(:test)
function testSwitchAndPause(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var s = new BurpSession(new BurpPlan());
    s.feed(SIDE_RIGHT, t);
    s.feed(SIDE_RIGHT, t + m);
    Test.assertEqualMessage(s.on(SIDE_RIGHT, t + 2 * m), 2 * m, "the same side again changes nothing");
    s.feed(SIDE_LEFT, t + 6 * m);
    Test.assertEqualMessage(s.burps, 0, "a switch is not a burp");
    s.pause(t + 9 * m);
    Test.assertMessage(!s.burping, "a pause has no countdown");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 12 * m), CUE_NONE, "and nothing to say when two minutes pass");
    s.feed(SIDE_LEFT, t + 14 * m);
    var e = s.finish(t + 16 * m) as Array<Number>;
    Test.assertEqualMessage(e[BurpSession.RIGHT], 6 * m, "six on the right");
    Test.assertEqualMessage(e[BurpSession.LEFT], 5 * m, "three and two on the left, the pause left out");
    Test.assertEqualMessage(e[BurpSession.END], t + 16 * m, "ended while feeding: ended then");
    Test.assertEqualMessage(e[BurpSession.FIRST], SIDE_RIGHT, "began on the right");
    return true;
}

// The notes at the breast: twenty minutes on a side, fifty in the feed and
// again every fifteen, and the gassy baby's burp every five
(:test)
function testBreastCues(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var s = new BurpSession(new BurpPlan());
    s.feed(SIDE_LEFT, t);
    var n = s.next() as [Number, Number];
    Test.assertEqualMessage(n[0], t + 20 * m, "the first thing to say is at twenty minutes");
    Test.assertEqualMessage(n[1], CUE_SIDE_LONG, "that she has been long on this side");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 20 * m - 1), CUE_NONE, "not a second early");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 20 * m), CUE_SIDE_LONG, "twenty on the left");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 30 * m), CUE_NONE, "said once for this side");
    s.burp(t + 30 * m);
    s.feed(SIDE_RIGHT, t + 32 * m);
    // thirty minutes had; the feed is long after twenty more, before this side is
    n = s.next() as [Number, Number];
    Test.assertEqualMessage(n[0], t + 52 * m, "fifty minutes of feeding, the burp left out");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 52 * m), CUE_SIDE_LONG, "twenty on the right");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 52 * m), CUE_FEED_LONG, "and a long feed, in the same second");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 60 * m), CUE_NONE, "then quiet");
    s.still();      // somebody touched the watch: "Still feeding?" is answered
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 67 * m), CUE_FEED_LONG, "and asked again fifteen minutes on");
    s.feed(SIDE_LEFT, t + 70 * m);
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 75 * m), CUE_NONE, "back on a side already noted: not noted twice");

    var plan = new BurpPlan();
    plan.burpEvery = 5 * m;
    plan.sideNote = 0;
    plan.feedNote = 0;
    var g = new BurpSession(plan);
    g.feed(SIDE_LEFT, t);
    Test.assertEqualMessage(BurpTestKit.cue(g, t + 5 * m), CUE_BURP_DUE, "gassy: a burp at five minutes");
    Test.assertEqualMessage(BurpTestKit.cue(g, t + 9 * m), CUE_NONE, "once");
    Test.assertEqualMessage(BurpTestKit.cue(g, t + 10 * m), CUE_BURP_DUE, "and at ten if she was not burped");
    g.burp(t + 11 * m);
    g.feed(SIDE_RIGHT, t + 12 * m);
    Test.assertEqualMessage(BurpTestKit.cue(g, t + 16 * m), CUE_NONE, "counted afresh from the burp");
    Test.assertEqualMessage(BurpTestKit.cue(g, t + 17 * m), CUE_BURP_DUE, "five minutes of feeding after it");
    Test.assertMessage(g.next() != null, "the next one is already due to be said");
    plan.burpEvery = 0;
    g.pause(t + 18 * m);
    plan.gap = 0;
    Test.assertMessage(g.next() == null, "with everything off there is nothing to say");
    return true;
}

// A bottle: its burp midway unless one was tried, its note at twenty
// minutes, its first sip, and a bottle after the breast in one feed
(:test)
function testBottle(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var s = new BurpSession(new BurpPlan());
    s.feed(SIDE_BOTTLE, t);
    Test.assertEqualMessage(s.sip, t, "the first sip");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 8 * m), CUE_BURP_DUE, "a burp midway");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 12 * m), CUE_NONE, "once");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 20 * m), CUE_FEED_LONG, "a bottle should not take more than twenty");
    var e = s.finish(t + 21 * m) as Array<Number>;
    Test.assertEqualMessage(e[BurpSession.BOTTLE], 21 * m, "twenty-one minutes on the bottle");
    Test.assertEqualMessage(e[BurpSession.SIP], t, "the entry keeps the first sip");
    Test.assertEqualMessage(e[BurpSession.LEFT] + e[BurpSession.RIGHT], 0, "and no breast");

    s.feed(SIDE_BOTTLE, t);
    s.burp(t + 5 * m);
    s.feed(SIDE_BOTTLE, t + 7 * m);
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 12 * m), CUE_NONE, "burped already: no midway cue");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 22 * m), CUE_FEED_LONG, "twenty minutes of bottle, the burp left out");
    s.finish(t + 23 * m);

    s.feed(SIDE_LEFT, t);
    s.burp(t + 15 * m);
    s.feed(SIDE_BOTTLE, t + 17 * m);
    Test.assertEqualMessage(s.sip, t + 17 * m, "a top-up's first sip is when the bottle began");
    e = s.finish(t + 25 * m) as Array<Number>;
    Test.assertEqualMessage(e[BurpSession.FIRST], SIDE_LEFT, "the feed began at the breast");
    Test.assertEqualMessage(e[BurpSession.BOTTLE], 8 * m, "eight minutes of top-up");
    return true;
}

// A break left alone ends the feed where the feeding stopped
(:test)
function testBreakOver(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var s = new BurpSession(new BurpPlan());
    s.feed(SIDE_LEFT, t);
    s.burp(t + 12 * m);
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 14 * m), CUE_BURP_TRIED, "the burp's own cue first");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 26 * m), CUE_NONE, "fourteen minutes of break");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 27 * m), CUE_BREAK_OVER, "fifteen: the feed is over");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 28 * m), CUE_BREAK_OVER, "said until the feed is finished");
    var e = s.finish(t + 28 * m) as Array<Number>;
    Test.assertEqualMessage(e[BurpSession.END], t + 12 * m, "it ended when she stopped feeding");
    return true;
}

// She was feeding before the watch was told
(:test)
function testEarlier(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var s = new BurpSession(new BurpPlan());
    s.feed(SIDE_BOTTLE, t);
    s.earlier(2 * m, t - 10 * m);
    Test.assertEqualMessage(s.start, t - 2 * m, "the feed began two minutes sooner");
    Test.assertEqualMessage(s.sip, t - 2 * m, "and so did the bottle");
    Test.assertEqualMessage(s.on(SIDE_BOTTLE, t), 2 * m, "two minutes had");
    s.earlier(20 * m, t - 10 * m);
    Test.assertEqualMessage(s.start, t - 10 * m, "never before the last feed ended");
    s.burp(t + 3 * m);
    s.earlier(m, 0);
    Test.assertEqualMessage(s.stretch(t + 4 * m), m, "a break is not moved");
    s.feed(SIDE_BOTTLE, t + 6 * m);
    s.earlier(5 * m, 0);
    Test.assertEqualMessage(s.on(SIDE_BOTTLE, t + 6 * m), 13 * m + 3 * m, "a later stretch begins no sooner than its break");
    Test.assertEqualMessage(s.start, t - 10 * m, "and the feed's start stays");
    return true;
}

// A feed begun soon after the last one carries it on
(:test)
function testReopen(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var s = new BurpSession(new BurpPlan());
    s.feed(SIDE_LEFT, t);
    s.burp(t + 22 * m);
    var e = s.finish(t + 24 * m) as Array<Number>;
    s.reopen(e, SIDE_RIGHT, t + 30 * m);
    Test.assertEqualMessage(s.phase, PHASE_FEED, "feeding again");
    Test.assertEqualMessage(s.start, t, "the same feed");
    Test.assertEqualMessage(s.on(SIDE_LEFT, t + 31 * m), 22 * m, "what she had is kept");
    Test.assertEqualMessage(s.on(SIDE_RIGHT, t + 31 * m), m, "and the new side counts from now");
    Test.assertEqualMessage(s.burps, 1, "its burp too");
    s.feed(SIDE_LEFT, t + 33 * m);
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 40 * m), CUE_NONE, "the left's long note was given the first time");
    s.earlier(30 * m, 0);
    Test.assertEqualMessage(s.on(SIDE_LEFT, t + 33 * m), 22 * m, "this stretch began after the switch, whatever is asked");
    var again = s.finish(t + 41 * m) as Array<Number>;
    Test.assertEqualMessage(again[BurpSession.START], t, "one feed in the log");
    Test.assertEqualMessage(again[BurpSession.RIGHT], 3 * m, "three on the right");
    Test.assertEqualMessage(again[BurpSession.LEFT], 30 * m, "thirty on the left");
    return true;
}

// The feed in progress outlives the app
(:test)
function testSaveLoad(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var plan = new BurpPlan();
    plan.burpEvery = 5 * m;
    var s = new BurpSession(plan);
    s.feed(SIDE_LEFT, t);
    BurpTestKit.cue(s, t + 5 * m);
    s.burp(t + 7 * m);
    s.feed(SIDE_BOTTLE, t + 9 * m);
    var kept = s.save();
    var r = new BurpSession(plan);
    Test.assertMessage(!r.load([1, 2, 3] as Array<Number>), "not a saved feed");
    Test.assertMessage(r.load(kept), "a saved feed");
    Test.assertEqualMessage(r.phase, PHASE_FEED, "still feeding");
    Test.assertEqualMessage(r.side, SIDE_BOTTLE, "from the bottle");
    Test.assertEqualMessage(r.on(SIDE_LEFT, t + 12 * m), 7 * m, "seven on the left");
    Test.assertEqualMessage(r.sip, t + 9 * m, "the first sip");
    var a = s.next() as [Number, Number];
    var b = r.next() as [Number, Number];
    Test.assertEqualMessage(b[0], a[0], "the same thing to say next");
    Test.assertEqualMessage(b[1], a[1], "at the same time");
    var e = r.finish(t + 14 * m) as Array<Number>;
    Test.assertEqualMessage(e[BurpSession.BURPS], 1, "and the same feed in the end");
    return true;
}

(:test)
function testStats(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var h = 3600;
    var none = [] as Array<Array<Number>>;
    Test.assertEqualMessage(BurpStats.nextSide(none), -1, "no feeds, no side");
    Test.assertEqualMessage(BurpStats.nextSide([BurpTestKit.fed(t, SIDE_LEFT, 12, 0)] as Array<Array<Number>>), SIDE_RIGHT, "left only: right next");
    Test.assertEqualMessage(BurpStats.nextSide([BurpTestKit.fed(t, SIDE_LEFT, 12, 7)] as Array<Array<Number>>), SIDE_RIGHT, "less on the right: right next");
    Test.assertEqualMessage(BurpStats.nextSide([BurpTestKit.fed(t, SIDE_LEFT, 6, 14)] as Array<Array<Number>>), SIDE_LEFT, "less on the left: left next");
    Test.assertEqualMessage(BurpStats.nextSide([BurpTestKit.fed(t, SIDE_RIGHT, 10, 10)] as Array<Array<Number>>), SIDE_LEFT, "level: not the one it began on");
    var bottle = [t, t + 15 * m, SIDE_BOTTLE, 0, 0, 15 * m, 2, 90, BurpSession.MILK_FORMULA, t, 1] as Array<Number>;
    var gone = BurpTestKit.fed(t, SIDE_RIGHT, 20, 0);
    gone[BurpSession.FIRST] = BurpSession.GONE;
    Test.assertEqualMessage(BurpStats.nextSide([bottle, gone, BurpTestKit.fed(t - 3 * h, SIDE_LEFT, 12, 0)] as Array<Array<Number>>), SIDE_RIGHT,
        "a bottle and a deleted feed are looked past");

    Test.assertEqualMessage(BurpStats.cluster([] as Array<Number>), 0, "no feeds, no cluster");
    Test.assertEqualMessage(BurpStats.cluster([t] as Array<Number>), 1, "one feed");
    Test.assertEqualMessage(BurpStats.cluster([t, t - 50 * m, t - 100 * m, t - 4 * h] as Array<Number>), 3, "three within an hour of each other");
    Test.assertEqualMessage(BurpStats.cluster([t, t - 61 * m, t - 90 * m] as Array<Number>), 1, "over an hour apart: not a cluster");

    var d = BurpStats.day([bottle, gone, BurpTestKit.fed(t - h, SIDE_LEFT, 12, 7), BurpTestKit.fed(t - 30 * h, SIDE_LEFT, 9, 9)] as Array<Array<Number>>,
        t - 24 * h, t + 1);
    Test.assertEqualMessage(d[0], 2, "two feeds in the day, the deleted one and yesterday's left out");
    Test.assertEqualMessage(d[1], 12 * m, "twelve on the left");
    Test.assertEqualMessage(d[2], 7 * m, "seven on the right");
    Test.assertEqualMessage(d[3], 15 * m, "fifteen on a bottle");
    Test.assertEqualMessage(d[4], 90, "90 ml");

    Test.assertEqualMessage(BurpStats.goodUntil(bottle), t + h, "formula: an hour from the first sip");
    bottle[BurpSession.MILK] = BurpSession.MILK_BREAST;
    Test.assertEqualMessage(BurpStats.goodUntil(bottle), t + 2 * h, "breast milk: two");
    bottle[BurpSession.KEPT] = 0;
    Test.assertEqualMessage(BurpStats.goodUntil(bottle), 0, "nothing kept, no clock");

    Test.assertEqualMessage(BurpStats.amount(90, false), "90 ml", "millilitres");
    Test.assertEqualMessage(BurpStats.amount(90, true), "3 oz", "ounces");
    Test.assertEqualMessage(BurpStats.amount(105, true), "3.5 oz", "half ounces");
    Test.assertEqualMessage(BurpStats.amount(15, true), "0.5 oz", "half an ounce");
    return true;
}

(:test)
function testLog(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var h = 3600;
    BurpLog.clear();
    Test.assertEqualMessage(BurpLog.count(), 0, "empty");
    Test.assertMessage(BurpLog.undo() == null, "nothing to take back");
    BurpLog.summarize();
    Test.assertMessage(Storage.getValue(BurpStore.LAST) == null, "and nothing for the glance");
    // forty-five feeds, fifty minutes apart: past one chunk
    for (var i = 0; i < 45; i++) {
        var n = BurpLog.add(BurpTestKit.fed(t + i * 3000, (i % 2 == 0) ? SIDE_LEFT : SIDE_RIGHT, 10, 5));
        Test.assertEqualMessage(n, i, "numbered in order");
    }
    Test.assertEqualMessage(BurpLog.count(), 45, "forty-five feeds");
    var e = BurpLog.entry(41) as Array<Number>;
    Test.assertEqualMessage(e[BurpSession.START], t + 41 * 3000, "a feed in the second chunk");
    Test.assertEqualMessage((BurpLog.entry(3) as Array<Number>)[BurpSession.FIRST], SIDE_RIGHT, "and one in the first");
    Test.assertMessage(BurpLog.entry(45) == null, "none past the end");

    e[BurpSession.FIRST] = BurpSession.GONE;
    BurpLog.change(41, e);
    var latest = BurpLog.latest(5);
    Test.assertEqualMessage(latest[0].size(), 5, "five asked for");
    Test.assertEqualMessage(latest[0][0], 44, "newest first");
    Test.assertEqualMessage(latest[0][3], 40, "the deleted feed left out");
    Test.assertEqualMessage(latest[1][3][BurpSession.START], t + 40 * 3000, "with their entries");

    BurpLog.summarize();
    var last = Storage.getValue(BurpStore.LAST) as Array<Number>;
    Test.assertEqualMessage(last[0], t + 44 * 3000, "the glance has the newest feed's start");
    Test.assertEqualMessage(last[2], SIDE_RIGHT, "the breast she had less of");
    Test.assertEqualMessage(last[3], 3, "and its cluster, broken by the deleted feed");

    var back = BurpLog.undo() as Array<Number>;
    Test.assertEqualMessage(back[BurpSession.START], t + 44 * 3000, "the newest feed taken back");
    Test.assertEqualMessage(BurpLog.count(), 44, "and gone from the log");
    for (var k = 0; k < 4; k++) {
        BurpLog.undo();
    }
    Test.assertEqualMessage(BurpLog.count(), 40, "back to a full chunk");
    Test.assertMessage(Storage.getValue("c1") == null, "the emptied chunk is not kept");
    Test.assertEqualMessage(BurpLog.latest(1)[0][0], 39, "and the first chunk is whole");

    var s = new BurpSession(new BurpPlan());
    s.feed(SIDE_LEFT, t + 100 * h);
    BurpLog.keep(s);
    var r = new BurpSession(new BurpPlan());
    Test.assertMessage(r.load(BurpLog.now() as Array<Number>), "the feed in progress is in the store");
    Test.assertEqualMessage(r.start, t + 100 * h, "as it was");
    s.finish(t + 101 * h);
    BurpLog.keep(s);
    Test.assertMessage(BurpLog.now() == null, "and out of it once finished");
    BurpLog.clear();
    Test.assertEqualMessage(BurpLog.count(), 0, "cleared");
    return true;
}

// What is left for the background service: the cues to come if nobody
// touches the watch, without the feed being changed by the asking
(:test)
function testUpcoming(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    BurpLog.clear();
    var s = new BurpSession(new BurpPlan());
    Test.assertEqualMessage(s.upcoming(6).size(), 0, "nothing to come between feeds");
    s.feed(SIDE_LEFT, t);
    var cues = s.upcoming(3);
    Test.assertEqualMessage(cues.size(), 3 * BurpStore.CUE_WIDTH, "three asked for");
    Test.assertEqualMessage(cues[0], t + 20 * m, "twenty minutes on the left first");
    Test.assertEqualMessage(cues[1], CUE_SIDE_LONG, "as a long side");
    Test.assertEqualMessage(cues[2], SIDE_LEFT, "on the left");
    Test.assertEqualMessage(cues[3], 20, "with its minutes");
    Test.assertEqualMessage(cues[4], t + 50 * m, "then the long feed");
    Test.assertEqualMessage(cues[7], 50, "at fifty minutes");
    Test.assertEqualMessage(cues[8], t + 65 * m, "and if nobody answers it, at sixty-five");
    Test.assertEqualMessage(cues[9], CUE_UNANSWERED, "the feed ends where it was asked");
    Test.assertEqualMessage((s.next() as [Number, Number])[0], t + 20 * m, "the feed itself has said nothing yet");

    s.burp(t + 10 * m);
    cues = s.upcoming(6);
    Test.assertEqualMessage(cues.size(), 2 * BurpStore.CUE_WIDTH, "a burp: tried long enough, then the break runs out");
    Test.assertEqualMessage(cues[1], CUE_BURP_TRIED, "tried long enough");
    Test.assertEqualMessage(cues[5], CUE_BREAK_OVER, "and nothing after the feed has ended");
    BurpLog.keep(s);
    var kept = BurpStore.numbers(BurpStore.CUES) as Array<Number>;
    Test.assertEqualMessage(kept.size(), BurpStore.CUE_WIDTH, "the service is left the one worth saying");
    Test.assertEqualMessage(kept[0], t + 12 * m, "two minutes into the burp");

    // the glance and the home screen, from what the app left
    var live = BurpStore.live(t + 11 * m) as Array<Number>;
    Test.assertEqualMessage(live[0], PHASE_BREAK, "a burp in progress");
    Test.assertEqualMessage(live[4], 10 * m, "ten minutes fed so far");
    Test.assertMessage(BurpStore.live(t + 26 * m) == null, "the break has run out: no feed in progress");
    var last = BurpStore.last(t + 26 * m) as Array<Number>;
    Test.assertEqualMessage(last[0], t, "and that feed is the last one, before the app has logged it");
    Test.assertEqualMessage(last[1], t + 10 * m, "ended when she stopped");
    s.pause(t + 10 * m);
    s.finish(t + 11 * m);
    BurpLog.keep(s);
    Test.assertMessage(BurpStore.numbers(BurpStore.CUES) == null, "finished: nothing to say");
    Test.assertMessage(BurpStore.live(t + 11 * m) == null, "and nothing in progress");
    return true;
}

(:test)
function testGlanceLines(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var lines = BurpGlance.lines(null, null, "", false, t);
    Test.assertEqualMessage(lines[0], "No feeds yet", "nothing logged");
    lines = BurpGlance.lines(null, [t - 80 * m, t - 60 * m, SIDE_RIGHT, 3, 0, t - 80 * m, 0] as Array<Number>, "", false, t);
    Test.assertEqualMessage(lines[0], "Fed 1 h 20 ago", "counted from the feed's start");
    Test.assertEqualMessage(lines[1], "Right next · 3 close together", "the next breast and the cluster");
    lines = BurpGlance.lines(null, [t - 30 * m, t - 20 * m, -1, 1, 0, 0, 0] as Array<Number>, "", false, t);
    Test.assertEqualMessage(lines[0], "Fed 30 min ago", "minutes under an hour");
    Test.assertEqualMessage(lines[1], "", "a bottle only: no breast to name");
    lines = BurpGlance.lines(null, [t - 30 * m, t - 20 * m, SIDE_LEFT, 1, t + 30 * m, t - 30 * m, 0] as Array<Number>, "", false, t);
    Test.assertEqualMessage(lines[1], "Bottle good for 30 min", "what is left in the bottle has a clock");
    lines = BurpGlance.lines([PHASE_FEED, SIDE_LEFT, t - 5 * m, 7 * m, 9 * m, t - 20 * m, 0, 0] as Array<Number>, null, "", false, t);
    Test.assertEqualMessage(lines[0], "Left 12 min", "feeding: this side, what she had before counted");
    Test.assertEqualMessage(lines[1], "feeding 14 min", "and the feed");
    lines = BurpGlance.lines([PHASE_BREAK, SIDE_LEFT, t - m, 12 * m, 12 * m, t - 20 * m, t + 14 * m, 1] as Array<Number>, null, "", false, t);
    Test.assertEqualMessage(lines[0], "Burping", "a burp");
    Test.assertEqualMessage(lines[1], "fed 12 min so far", "with what she has had");
    Test.assertEqualMessage(BurpText.timer(605), "10:05", "a running timer");
    Test.assertEqualMessage(BurpText.span(26 * 3600), "1 d", "days");
    Test.assertEqualMessage(BurpText.cue(CUE_SIDE_LONG, SIDE_RIGHT, 20)[0], "20 min on the right", "a cue's words");
    return true;
}

// Every state of the screen drawn, and a whole feed worked by the buttons
// and by touch, on the real clock
(:test)
function testDraw(logger as Logger) as Boolean {
    BurpLog.clear();
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var screen = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();
    var view = new BurpView(ACT_OPEN);
    view.onLayout(screen);
    view.onUpdate(screen);
    Test.assertEqualMessage(view.session().phase, PHASE_IDLE, "between feeds");
    var began = Time.now().value();
    var ms = System.getTimer() + 100000;        // made-up System.getTimer readings, after any real one and far apart
    view.tap(w / 4, (h * 0.6).toNumber(), ms);
    Test.assertEqualMessage(view.session().phase, PHASE_FEED, "a touch on the left half begins a feed");
    Test.assertEqualMessage(view.session().side, SIDE_LEFT, "on the left");
    view.tick();
    var t0 = System.getTimer();
    view.onUpdate(screen);
    logger.debug("the feeding screen: " + (System.getTimer() - t0) + " ms");
    view.tap(w / 2, h / 2, ms + 2000);
    view.tap((w * 0.7).toNumber(), (h * 0.6).toNumber(), ms + 2200);
    Test.assertEqualMessage(view.session().phase, PHASE_FEED, "two brushes in different places while feeding do nothing");
    view.tap(w / 4, (h * 0.6).toNumber(), ms + 2500);
    view.tap(w / 4, (h * 0.6).toNumber(), ms + 2800);
    Test.assertEqualMessage(view.session().phase, PHASE_BREAK, "a double tap on her own side pauses");
    Test.assertMessage(!view.session().burping, "a pause, not a burp");
    view.onUpdate(screen);
    view.tap(w / 4, (h * 0.6).toNumber(), ms + 3600);
    Test.assertEqualMessage(view.session().phase, PHASE_FEED, "and a touch on it carries on");
    Test.assertEqualMessage(view.session().side, SIDE_LEFT, "on the same side");
    view.move(1);
    Test.assertEqualMessage(view.session().phase, PHASE_FEED, "a swipe while feeding moves the start back, nothing else");
    view.tap(w / 2, (h * 0.2).toNumber(), ms + 4500);
    view.tap(w / 2, (h * 0.2).toNumber(), ms + 4800);
    Test.assertEqualMessage(view.session().phase, PHASE_BREAK, "a double tap above the letters is a burp");
    Test.assertMessage(view.session().burping, "a burp, not a pause");
    view.onUpdate(screen);
    Test.assertEqualMessage(view.picked(), SIDE_RIGHT, "the other breast is picked");
    view.tap(w / 2, (h * 0.2).toNumber(), ms + 5100);
    Test.assertEqualMessage(view.session().phase, PHASE_BREAK, "the screen has only just changed: the next tap does nothing");
    view.tap(w / 2, (h * 0.2).toNumber(), ms + 6000);
    Test.assertEqualMessage(view.session().side, SIDE_RIGHT, "the band above the letters does the picked thing");
    Test.assertEqualMessage(view.session().phase, PHASE_FEED, "feeding again");
    view.tap((w * 0.25).toNumber(), (h * 0.6).toNumber(), ms + 8000);
    view.tap((w * 0.25).toNumber(), (h * 0.6).toNumber(), ms + 8300);
    Test.assertEqualMessage(view.session().side, SIDE_LEFT, "a double tap on the other letter is a switch");
    Test.assertEqualMessage(view.session().phase, PHASE_FEED, "without a burp");
    view.tap(w / 2, (h * 0.2).toNumber(), ms + 9500);
    view.tap(w / 2, (h * 0.2).toNumber(), ms + 9800);
    view.tap(w / 2, (h * 0.95).toNumber(), ms + 11000);
    Test.assertEqualMessage(view.session().side, SIDE_BOTTLE, "in a breast's break the foot is a top-up bottle");
    view.press();
    view.tap(w / 2, (h * 0.95).toNumber(), ms + 12000);
    Test.assertEqualMessage(view.session().side, SIDE_BOTTLE, "and after its burp, back to the bottle");
    view.tap((w * 0.75).toNumber(), (h * 0.6).toNumber(), ms + 13000);
    view.tap((w * 0.75).toNumber(), (h * 0.6).toNumber(), ms + 13300);
    Test.assertEqualMessage(view.session().side, SIDE_RIGHT, "a double tap on a letter leaves a bottle for that breast");
    view.tap(w / 2, (h * 0.2).toNumber(), ms + 14200);
    view.tap(w / 2, (h * 0.2).toNumber(), ms + 14500);
    view.tap(w / 2, (h * 0.95).toNumber(), ms + 15500);
    Test.assertEqualMessage(view.session().side, SIDE_BOTTLE, "and the foot goes back to the bottle");
    view.tap(w / 2, (h * 0.95).toNumber(), ms + 16400);
    view.tap(w / 2, (h * 0.95).toNumber(), ms + 16700);
    Test.assertEqualMessage(view.session().phase, PHASE_BREAK, "a double tap on the bottle's foot pauses it");
    Test.assertMessage(!view.session().burping, "a pause");
    view.tap(w / 2, (h * 0.95).toNumber(), ms + 17600);
    Test.assertEqualMessage(view.session().side, SIDE_BOTTLE, "and a touch on the foot carries on with it");
    Test.assertEqualMessage(view.session().phase, PHASE_FEED, "feeding");
    view.tap(w / 2, (h * 0.2).toNumber(), ms + 18500);
    view.tap(w / 2, (h * 0.2).toNumber(), ms + 18800);
    Test.assertEqualMessage(view.session().phase, PHASE_BREAK, "a bottle's burp");
    view.tap((w * 0.75).toNumber(), (h * 0.6).toNumber(), ms + 19700);
    Test.assertEqualMessage(view.session().side, SIDE_RIGHT, "in a bottle's burp the right letter is the right breast");
    Test.assertEqualMessage(view.session().phase, PHASE_FEED, "feeding on it");
    // (this test's feed takes no time, so no side is ever "had": the choice
    // of Done after both sides is BurpSession.both's, tested above)
    view.pause();
    // No time, but for the real clock: the taps' ms are made up, the feed's
    // seconds are the view's own (BurpView.now), and on a busy simulator a
    // second ends between two taps and is counted for the side or the bottle
    // she was on (the sweep of 2026-12-22: one on the bottle, and the feed
    // was not "without the bottle" below; one on each breast and it would
    // not be carried on either). Never more than the clock went by; then
    // they are taken out, here in the pause, where nothing more is counted
    // before the feed ends, so every run is the feed of no time.
    var slipped = view.session().fed;
    Test.assertMessage(slipped[SIDE_LEFT] + slipped[SIDE_RIGHT] + slipped[SIDE_BOTTLE] <= Time.now().value() - began,
                       "no more is counted than the clock went by");
    view.session().fed = [0, 0, 0] as Array<Number>;
    view.onUpdate(screen);
    Test.assertMessage(!view.session().burping, "paused");
    Test.assertEqualMessage(view.picked(), SIDE_RIGHT, "a pause carries on where she was: the right");
    view.move(3);
    Test.assertEqualMessage(view.picked(), BurpView.DONE, "DOWN, or a swipe, moves the pick on to Done");
    view.onUpdate(screen);
    view.press();
    Test.assertEqualMessage(view.session().phase, PHASE_IDLE, "START on Done ends the feed");
    Test.assertEqualMessage(BurpLog.count(), 1, "and it is in the log");
    view.onUpdate(screen);
    // a touch on the band above the letters takes the ending back
    view.tap(w / 2, (h * 0.2).toNumber(), ms + 21000);
    Test.assertEqualMessage(view.session().phase, PHASE_BREAK, "undone: the feed is as it was");
    Test.assertEqualMessage(BurpLog.count(), 0, "and out of the log");
    view.act(ACT_DONE);
    Test.assertEqualMessage(BurpLog.count(), 1, "a notification's Done ends it");
    var was = BurpLog.entry(0) as Array<Number>;
    // begun again at once, it is the same feed carried on
    view.tap(w / 2, (h * 0.95).toNumber(), ms + 30000);
    Test.assertEqualMessage(view.session().side, SIDE_BOTTLE, "the foot between feeds is the bottle");
    Test.assertEqualMessage(BurpLog.count(), 0, "carried on: taken back out of the log");
    Test.assertEqualMessage(view.session().first, SIDE_LEFT, "the feed that began on the left");
    view.onUpdate(screen);
    view.session().since -= 60;     // a minute of the top-up, whatever the clock did: a bottle to be left out
    view.act(ACT_BURP);
    Test.assertMessage(view.session().fed[SIDE_BOTTLE] >= 60, "the top-up's minute is counted while it is open");
    view.onUpdate(screen);
    view.discard();
    Test.assertEqualMessage(BurpLog.count(), 1, "the top-up discarded: the feed it carried on is back in the log");
    var back = BurpLog.entry(0) as Array<Number>;
    Test.assertEqualMessage(back[BurpSession.BOTTLE], 0, "as it was, without the bottle");
    for (var i = 0; i < BurpLog.WIDTH; i++) {
        Test.assertEqualMessage(back[i], was[i], "as it was: every number of it");
    }
    Test.assertMessage(Storage.getValue(BurpLog.CARRIED) == null, "and nothing is left beside it");
    view.start(SIDE_LEFT);
    view.discard();
    Test.assertEqualMessage(BurpLog.count(), 1, "begun again and discarded again: still the one feed");
    BurpLog.clear();
    view.reload();
    view.start(SIDE_LEFT);
    view.discard();
    Test.assertEqualMessage(BurpLog.count(), 0, "a feed of its own discarded: nothing logged");

    var amount = new BurpAmountView(0);
    amount.onLayout(screen);
    amount.onUpdate(screen);
    var before = amount.ml();
    amount.step(1);
    amount.step(1);
    amount.step(-1);
    Test.assertMessage(amount.ml() > before, "a step up");
    amount.onUpdate(screen);

    BurpLog.add(BurpTestKit.fed(Time.now().value() - 3 * 3600, SIDE_LEFT, 12, 7));
    BurpLog.summarize();
    Test.assertEqualMessage(BurpMenus.line(BurpLog.entry(0) as Array<Number>), "L 12 · R 7", "a feed in a line");
    Test.assertEqualMessage(BurpMenus.sums([0, 0, 0, 0, 0] as Array<Number>), "No feeds", "an empty day");
    Test.assertEqualMessage(BurpMenus.sums([3, 62 * 60, 48 * 60, 0, 0] as Array<Number>), "3 feeds · L 62 · R 48", "a day at the breast");
    Test.assertEqualMessage(BurpMenus.sums([1, 0, 0, 900, 0] as Array<Number>), "1 feed · bottle 15", "a bottle with no amount");
    view.reload();
    view.onUpdate(screen);
    var glanceDc = (Graphics.createBufferedBitmap({:width => (w * 0.77).toNumber(), :height => (w * 0.29).toNumber()}).get() as Graphics.BufferedBitmap).getDc();
    var glance = new BurpGlance();
    glance.onLayout(glanceDc);
    glance.onShow();
    glance.onUpdate(glanceDc);
    glance.onUpdate(glanceDc);
    Test.assertEqualMessage(glance.reads, 1, "the glance reads the store once a showing, not each update");
    glance.onShow();
    glance.onUpdate(glanceDc);
    Test.assertEqualMessage(glance.reads, 2, "and again when shown again");
    // the service's news from the sheet (the other watch's feed) is read at once
    var app = Application.getApp() as BurpApp;
    var shown = (app.getGlanceView() as Array)[0] as BurpGlance;
    shown.onLayout(glanceDc);
    shown.onShow();
    shown.onUpdate(glanceDc);
    app.onBackgroundData(null);
    shown.onUpdate(glanceDc);
    Test.assertEqualMessage(shown.reads, 2, "and again when the service has been to the sheet");
    view.shutdown();
    BurpLog.clear();
    return true;
}

// What goes to the family's sheet and what comes back from it
(:test)
function testSheet(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    BurpLog.clear();
    Test.assertEqualMessage(BurpStore.WIDTH, BurpLog.WIDTH, "the service reads the log's feeds at the log's width");
    Test.assertEqualMessage(BurpStore.CHUNK, BurpLog.CHUNK, "and in its chunks");
    Test.assertEqualMessage(BurpStore.status(t), "", "nothing to tell before the first feed");

    var n = BurpLog.add(BurpTestKit.fed(t, SIDE_LEFT, 12, 7));
    BurpLog.summarize();
    Test.assertEqualMessage(BurpStore.line(n) as String, "0|" + t + "|" + (t + 19 * m) + "|0|720|420|0|1|-1|0|0|0", "a feed as the sheet takes it");
    Test.assertMessage(BurpStore.line(5) == null, "none that isn't logged");
    Test.assertEqualMessage(BurpStore.status(t + 3600), t + "|" + (t + 19 * m) + "|1|" + t + "|-1", "its start, end, the right next, from that feed, no bottle");

    BurpStore.queue(n, t + 15);
    Test.assertEqualMessage(BurpStore.due(t, 10).size(), 0, "not while it can still be taken back");
    BurpStore.queue(3, t);
    var due = BurpStore.due(t + 20, 10);
    Test.assertEqualMessage(due.size(), 4, "both are due");
    BurpStore.queue(n, t + 30);
    Test.assertEqualMessage((BurpStore.numbers(BurpStore.OUTBOX) as Array<Number>).size(), 4, "a feed waits once, however often it changes");
    BurpStore.sent(due);
    var waiting = BurpStore.numbers(BurpStore.OUTBOX) as Array<Number>;
    Test.assertEqualMessage(waiting.size(), 2, "what went is done with, but the feed changed while it went waits again");
    Test.assertEqualMessage(waiting[1], t + 30, "as changed");
    BurpStore.unqueue(n);
    Test.assertMessage(BurpStore.numbers(BurpStore.OUTBOX) == null, "taken back: nothing waits");

    // the other watch has fed her since, and worked out the next breast
    BurpStore.heard({"start" => t + 7200, "end" => t + 7200 + 15 * m, "who" => "Dad", "mine" => false,
                     "next" => SIDE_LEFT, "from" => t + 7200} as Dictionary);
    var last = BurpStore.last(t + 10800) as Array<Number>;
    Test.assertEqualMessage(last[0], t + 7200, "the family's newest feed");
    Test.assertEqualMessage(last[6], 1, "is the other watch's");
    Test.assertEqualMessage(BurpStore.who(), "Dad", "and whose");
    Test.assertEqualMessage(last[2], SIDE_LEFT, "with its answer for the next breast");
    var lines = BurpGlance.lines(null, last, BurpStore.who(), false, t + 10800);
    Test.assertEqualMessage(lines[0], "Fed 1 h 00 ago", "the glance counts from the other watch's feed");
    Test.assertEqualMessage(lines[1], "Dad · Left next", "and says whose it was");

    // the newest is this watch's own: its own numbers, the family's next breast only if newer
    BurpStore.heard({"start" => t, "end" => t + 19 * m, "who" => "", "mine" => true, "next" => SIDE_RIGHT, "from" => t} as Dictionary);
    last = BurpStore.last(t + 3600) as Array<Number>;
    Test.assertEqualMessage(last[6], 0, "this watch's own feed");
    Test.assertEqualMessage(last[2], SIDE_RIGHT, "and its own next breast");
    Test.assertEqualMessage(BurpStore.who(), "", "nobody else's");
    BurpLog.clear();
    return true;
}

// Nobody answers "Still feeding?": the feed ended when it was asked
(:test)
function testUnanswered(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    BurpLog.clear();
    var s = new BurpSession(new BurpPlan());
    s.feed(SIDE_LEFT, t);
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 20 * m), CUE_SIDE_LONG, "twenty on the left");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 50 * m), CUE_FEED_LONG, "Still feeding?");
    BurpLog.keep(s);
    var live = BurpStore.numbers(BurpStore.LIVE) as Array<Number>;
    Test.assertEqualMessage(live[6], t + 65 * m, "the glance knows it ends by itself at sixty-five");
    Test.assertEqualMessage(live[8], t + 50 * m, "said to have ended at fifty");
    var last = BurpStore.last(t + 70 * m) as Array<Number>;
    Test.assertEqualMessage(last[1], t + 50 * m, "so after sixty-five the glance counts it as ended at fifty");
    Test.assertMessage(BurpStore.live(t + 70 * m) == null, "and not running");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 64 * m), CUE_NONE, "no more nagging while unanswered");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 65 * m), CUE_UNANSWERED, "fifteen minutes on, nobody answered");
    Test.assertEqualMessage(s.phase, PHASE_BREAK, "the feed stopped when it was asked");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 65 * m), CUE_BREAK_OVER, "and its break has already run out");
    var e = s.finish(t + 65 * m) as Array<Number>;
    Test.assertEqualMessage(e[BurpSession.END], t + 50 * m, "ended at fifty, not sixty-five");
    Test.assertEqualMessage(e[BurpSession.LEFT], 50 * m, "fifty minutes on the left");
    BurpLog.clear();
    return true;
}

// A bottle for a reflux baby: a burp cue every so often, not once
(:test)
function testBottleEvery(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var plan = new BurpPlan();
    plan.burpEvery = 5 * m;
    var s = new BurpSession(plan);
    s.feed(SIDE_BOTTLE, t);
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 5 * m), CUE_BURP_DUE, "five minutes in");
    s.burp(t + 6 * m);
    s.feed(SIDE_BOTTLE, t + 7 * m);
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 11 * m), CUE_NONE, "counted from the burp");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 12 * m), CUE_BURP_DUE, "five minutes of bottle after it");
    return true;
}

// Which new feeds carry on the last, a top-up keeping what the bottle gave,
// and an end put right
(:test)
function testCarryAndTrim(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var left = BurpTestKit.fed(t, SIDE_LEFT, 12, 0);          // ended at t + 12
    var both = BurpTestKit.fed(t, SIDE_LEFT, 12, 9);          // ended at t + 21
    Test.assertMessage(BurpStats.carries(left, SIDE_RIGHT, t + 20 * m, 15 * m), "one breast, back within 15 min: the same feed");
    Test.assertMessage(!BurpStats.carries(left, SIDE_RIGHT, t + 28 * m, 15 * m), "after 15 min: a new feed");
    Test.assertMessage(!BurpStats.carries(both, SIDE_LEFT, t + 25 * m, 15 * m), "both breasts had: a cluster's next feed is new");
    Test.assertMessage(BurpStats.carries(both, SIDE_BOTTLE, t + 45 * m, 15 * m), "a bottle within 30 min of the breast is its top-up");
    Test.assertMessage(!BurpStats.carries(both, SIDE_BOTTLE, t + 52 * m, 15 * m), "and not after 30");
    var bottle = [t, t + 15 * m, SIDE_BOTTLE, 0, 0, 15 * m, 1, 90, BurpSession.MILK_FORMULA, t, 1] as Array<Number>;
    Test.assertMessage(BurpStats.carries(bottle, SIDE_BOTTLE, t + 20 * m, 15 * m), "more bottle within 15 min: the same feed");

    var s = new BurpSession(new BurpPlan());
    s.reopen(bottle, SIDE_BOTTLE, t + 20 * m);
    var e = s.finish(t + 25 * m) as Array<Number>;
    Test.assertEqualMessage(e[BurpSession.AMOUNT], 90, "a top-up keeps the 90 ml given before it");
    Test.assertEqualMessage(e[BurpSession.MILK], BurpSession.MILK_FORMULA, "and what it was");
    s.feed(SIDE_LEFT, t + 60 * m);
    e = s.finish(t + 70 * m) as Array<Number>;
    Test.assertEqualMessage(e[BurpSession.AMOUNT], BurpSession.UNKNOWN, "a new feed starts with no amount");

    var long = BurpTestKit.fed(t, SIDE_LEFT, 20, 35);         // she fell asleep on the right
    var cut = BurpStats.trim(long, 25 * m);
    Test.assertEqualMessage(cut[BurpSession.END], t + 30 * m, "ended 25 minutes earlier");
    Test.assertEqualMessage(cut[BurpSession.RIGHT], 10 * m, "taken off the right, where she was last");
    Test.assertEqualMessage(cut[BurpSession.LEFT], 20 * m, "the left untouched");
    var all = BurpStats.trim(long, 90 * m);
    Test.assertEqualMessage(all[BurpSession.END], t + m, "never before the start");
    Test.assertEqualMessage(long[BurpSession.END], t + 55 * m, "the entry given is not changed");
    return true;
}

// Pumping: its own log, never a feed, and its line for the sheet
(:test)
function testPumps(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    BurpLog.clear();
    BurpPumps.clear();
    Test.assertMessage(BurpPumps.end(t, 120) == -1, "nothing to end");
    BurpPumps.begin(t, BurpPumps.BOTH);
    Test.assertEqualMessage((BurpPumps.now() as Array<Number>)[1], BurpPumps.BOTH, "pumping both sides");
    var n = BurpPumps.end(t + 20 * m, -1);
    Test.assertEqualMessage(n, 0, "the first session");
    Test.assertMessage(BurpPumps.now() == null, "no longer running");
    var e = BurpPumps.entry(n) as Array<Number>;
    e[4] = 140;
    BurpPumps.change(n, e);
    Test.assertEqualMessage(BurpPumps.line(n) as String, "P|0|" + t + "|" + (t + 20 * m) + "|2|140", "its line for the sheet");
    Test.assertEqualMessage(BurpStore.line(-1 - n) as String, BurpPumps.line(n) as String, "waiting in the outbox as -1 - its number");
    BurpPumps.add(t + 3 * 3600, t + 3 * 3600 + 15 * m, BurpPumps.LEFT, 60);
    var sum = BurpPumps.sum(t - 1, t + 86400);
    Test.assertEqualMessage(sum[0], 2, "two sessions");
    Test.assertEqualMessage(sum[1], 200, "200 ml");
    Test.assertEqualMessage(BurpLog.count(), 0, "and not a single feed");
    Test.assertMessage(BurpStore.last(t + 4 * 3600) == null, "nor a \"since fed\"");
    for (var i = 0; i < BurpPumps.KEEP + 5; i++) {
        BurpPumps.add(t + i, t + i + 60, BurpPumps.RIGHT, 10);
    }
    Test.assertEqualMessage(BurpPumps.log().size(), BurpPumps.KEEP * BurpPumps.WIDTH, "the newest 60 kept");
    Test.assertMessage(BurpPumps.entry(0) == null, "the oldest gone from the watch");
    BurpPumps.clear();
    return true;
}

// A bottle added afterwards sits where it belongs, and says what it was
(:test)
function testAddedBottle(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var h = 3600;
    BurpLog.clear();
    BurpLog.add(BurpTestKit.fed(t, SIDE_LEFT, 12, 0));
    BurpLog.add([t - 2 * h, t - 2 * h, SIDE_BOTTLE, 0, 0, 0, 0, 90, BurpSession.MILK_BREAST, t - 2 * h, 0] as Array<Number>);
    var latest = BurpLog.latest(5);
    Test.assertEqualMessage(latest[0][0], 0, "the newest by when it began comes first");
    Test.assertEqualMessage(latest[0][1], 1, "the bottle added afterwards after it");
    Test.assertEqualMessage(BurpMenus.line(latest[1][1]), "Bottle · " + BurpText.amount(90, BurpText.ounces()), "a bottle with no minutes");
    BurpLog.summarize();
    var last = BurpStore.last(t + h) as Array<Number>;
    Test.assertEqualMessage(last[0], t, "since fed counts from the newest feed");
    Test.assertEqualMessage(last[2], SIDE_RIGHT, "and the next breast is still from the breastfeed");
    BurpLog.add([t + h, t + h, SIDE_BOTTLE, 0, 0, 0, 0, 120, BurpSession.MILK_FORMULA, t + h, 0] as Array<Number>);
    BurpLog.summarize();
    last = BurpStore.last(t + 2 * h) as Array<Number>;
    Test.assertEqualMessage(last[0], t + h, "a newer bottle added: since fed counts from it");
    Test.assertEqualMessage(last[7], 120, "with its amount");
    Test.assertEqualMessage(BurpStore.status(t + 2 * h), (t + h) + "|" + (t + h) + "|1|" + t + "|120", "which the other watch is told");
    BurpLog.clear();
    return true;
}

// The other watch's bottle and the family's day, from the sheet
(:test)
function testFamilyAmounts(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    BurpLog.clear();
    BurpStore.heard({"start" => t, "end" => t + 900, "who" => "Dad", "mine" => false, "next" => SIDE_LEFT, "from" => t - 7200,
                     "ml" => 120, "today" => {"feeds" => 8, "ml" => 330, "pumped" => 240, "day" => 20261129}} as Dictionary);
    var last = BurpStore.last(t + 1800) as Array<Number>;
    Test.assertEqualMessage(last[6], 1, "Dad's feed");
    Test.assertEqualMessage(last[7], 120, "and how much he gave");
    var lines = BurpGlance.lines(null, last, BurpStore.who(), BurpGlance.amount(last) && BurpText.ounces(), t + 1800);
    Test.assertEqualMessage(lines[1], "Dad · " + BurpText.amount(120, BurpText.ounces()) + " · Left next", "the glance says so");
    var today = BurpStore.numbers(BurpStore.TODAY) as Array<Number>;
    Test.assertEqualMessage(today[1], 330, "330 ml given today on both watches");
    Test.assertEqualMessage(BurpMenus.familySums(today), "8 feeds · " + BurpText.amount(330, BurpText.ounces()) + " given · "
                            + BurpText.amount(240, BurpText.ounces()) + " pumped", "History's line");
    Test.assertEqualMessage(BurpText.amount(105, true), "3.5 oz", "half ounces");
    Test.assertEqualMessage(BurpSettings.ounces(), BurpText.ounces(), "the app's unit, from the settings Lib.Device keeps, is the glance's");
    BurpLog.clear();
    return true;
}

// A bottle's clock from its first sip, mid-feed; the upright time after a
// feed and a leftover bottle's time, as reminders said once
(:test)
function testMilkAndUpright(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    BurpLog.clear();
    var plan = new BurpPlan();
    plan.bottleNote = 0;
    plan.bottleMid = 0;
    plan.gap = 0;
    var s = new BurpSession(plan);
    s.feed(SIDE_BOTTLE, t);
    s.milkGood = BurpStats.goodFor(BurpSession.MILK_FORMULA);
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 59 * m), CUE_NONE, "not yet");
    s.burp(t + 30 * m);
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 60 * m), CUE_BURP_TRIED, "the burp's own cue comes first");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 60 * m), CUE_MILK_OLD, "formula: an hour from the first sip, even in a break");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 70 * m), CUE_NONE, "said once");
    var e = s.finish(t + 61 * m) as Array<Number>;
    e[BurpSession.MILK] = BurpSession.MILK_BREAST;
    Test.assertEqualMessage(BurpStats.lastMilk([e] as Array<Array<Number>>), BurpSession.MILK_BREAST, "what the last bottle held");
    Test.assertEqualMessage(BurpStats.goodFor(BurpSession.MILK_NONE), 0, "not known: no clock");
    var r = new BurpSession(plan);
    r.reopen(e, SIDE_BOTTLE, t + 65 * m);
    Test.assertEqualMessage(r.milkGood, 2 * 3600, "a top-up of breast milk keeps its two hours");
    Test.assertMessage(r.load(r.save()), "and outlives the app");

    // the upright time, and a leftover, between feeds
    Storage.setValue(BurpStore.UPRIGHT, t + 30 * m);
    BurpLog.add([t, t + 15 * m, SIDE_BOTTLE, 0, 0, 15 * m, 1, 90, BurpSession.MILK_FORMULA, t, 1] as Array<Number>);
    BurpLog.summarize();
    var all = BurpService.reminders(t + 20 * m);
    Test.assertEqualMessage(all.size(), 2, "the upright's end and the leftover's");
    var kinds = 0;
    for (var i = 0; i < all.size(); i++) {
        kinds |= 1 << all[i][1];
        if (all[i][1] == BurpService.LEFTOVER) {
            Test.assertEqualMessage(all[i][0], t + 60 * m, "formula left over: an hour from the first sip");
        }
    }
    Test.assertEqualMessage(kinds, (1 << BurpService.UPRIGHT) | (1 << BurpService.LEFTOVER), "one of each");
    BurpService.sayOnce(BurpService.UPRIGHT, t + 30 * m, t + 30 * m);
    Test.assertEqualMessage(BurpService.reminders(t + 31 * m).size(), 1, "the upright's end is said once");
    Test.assertEqualMessage(BurpService.words(BurpService.UPRIGHT, t)[0], "Upright time is done", "in words");
    Storage.deleteValue(BurpStore.UPRIGHT);
    Storage.deleteValue("said" + BurpService.UPRIGHT);
    Storage.deleteValue("said" + BurpService.LEFTOVER);
    BurpLog.clear();
    return true;
}

// A time set for a side: said at zero in place of the note, once, and
// the menu's words for it and for the burp
(:test)
function testSideTime(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    var plan = new BurpPlan();
    plan.sideTime = [10 * m, 0] as Array<Number>;
    var s = new BurpSession(plan);
    s.feed(SIDE_LEFT, t);
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 10 * m), CUE_SIDE_TIME, "ten minutes on the left: said at zero");
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 20 * m), CUE_NONE, "and not the twenty-minute note as well");
    var cues = new BurpSession(plan);
    cues.feed(SIDE_LEFT, t);
    var up = cues.upcoming(1);
    Test.assertEqualMessage(up[3], 10, "the service says ten minutes");
    s.burp(t + 21 * m);
    s.feed(SIDE_RIGHT, t + 23 * m);
    Test.assertEqualMessage(BurpTestKit.cue(s, t + 43 * m), CUE_SIDE_LONG, "the right counts up: its note at twenty");
    var e = s.finish(t + 44 * m) as Array<Number>;
    var r = new BurpSession(plan);
    r.reopen(e, SIDE_LEFT, t + 50 * m);
    Test.assertEqualMessage(BurpTestKit.cue(r, t + 57 * m), CUE_NONE, "carried on: the left's time was said already");
    Test.assertEqualMessage(BurpTestKit.cue(r, t + 58 * m), CUE_FEED_LONG, "(fifty minutes of feeding, 21 and 21 before, at +58)");
    Test.assertEqualMessage(BurpText.cue(CUE_SIDE_TIME, SIDE_LEFT, 10)[0], "10 min on the left", "its words");

    Properties.setValue("BurpSeconds", 90);
    Test.assertEqualMessage(BurpSettings.burpTryLabel(), "1½ min", "a burp of a minute and a half");
    Test.assertEqualMessage(BurpSettings.plan().burpTry, 90, "in the plan");
    Properties.setValue("LeftTime", 12);
    Test.assertEqualMessage(BurpSettings.plan().sideTime[SIDE_LEFT], 12 * m, "twelve minutes on the left");
    Test.assertEqualMessage(BurpSettings.step("LeftTime", BurpSettings.SIDE_TIMES, 0), 15, "the menu steps on");
    Properties.setValue("BurpSeconds", 120);
    Properties.setValue("LeftTime", 0);
    return true;
}

// The review's fixes (2026-11-30): the feed's end found past any number of
// burp cues; an older saved feed still loads; later(); carry on, Done,
// Undo, Discard keeps both feeds; a notification acts only on its feed
(:test)
function testReviewFixes(logger as Logger) as Boolean {
    var t = BurpTestKit.T;
    var m = BurpTestKit.M;
    BurpLog.clear();
    var plan = new BurpPlan();
    plan.burpEvery = 5 * m;
    var s = new BurpSession(plan);
    s.feed(SIDE_LEFT, t);
    var end = s.ending() as [Number, Number];
    Test.assertEqualMessage(end[1], CUE_UNANSWERED, "with a burp cue every 5 minutes the feed still ends by itself");
    Test.assertEqualMessage(end[0], t + 65 * m, "fifteen minutes after its \"Still feeding?\"");
    BurpLog.keep(s);
    var live = BurpStore.numbers(BurpStore.LIVE) as Array<Number>;
    Test.assertEqualMessage(live[6], t + 65 * m, "and the glance and the other watch know when");
    Test.assertEqualMessage(live[9], SIDE_RIGHT, "with the breast next if it ended now");
    var last = BurpStore.last(t + 70 * m) as Array<Number>;
    Test.assertEqualMessage(last[2], SIDE_RIGHT, "which is what shows once it has ended");

    // an older build's saved feed (19 numbers) loads, the newer fields as a new feed's
    var old = s.save().slice(0, 19);
    var r = new BurpSession(plan);
    Test.assertMessage(r.load(old), "an older saved feed loads");
    Test.assertEqualMessage(r.on(SIDE_LEFT, t + 3 * m), 3 * m, "as it was");
    Test.assertEqualMessage(r.amount, BurpSession.UNKNOWN, "no amount");
    Test.assertMessage(!r.load([1, 2, 3] as Array<Number>), "but not a stranger");

    // later: back toward now, never past it
    s.later(60, t + 10 * m);
    Test.assertEqualMessage(s.start, t + m, "a minute later");
    s.later(30 * m, t + 10 * m);
    Test.assertEqualMessage(s.start, t + 10 * m, "never after now");

    // a pending question is asked, and answered
    var q = new BurpSession(new BurpPlan());
    q.feed(SIDE_LEFT, t);
    BurpTestKit.cue(q, t + 20 * m);
    BurpTestKit.cue(q, t + 50 * m);
    Test.assertMessage(q.asking(t + 55 * m), "\"Still feeding?\" is waiting");
    Test.assertMessage(!q.asking(t + 66 * m), "past its 15 minutes it can no longer be answered: the feed has ended");
    q.still();
    Test.assertMessage(!q.asking(t + 55 * m), "answered");

    // the cue's own minutes
    var p2 = new BurpPlan();
    p2.sideTime = [0, 10 * m] as Array<Number>;
    var w = new BurpSession(p2);
    w.feed(SIDE_LEFT, t);
    w.feed(SIDE_RIGHT, t + 8 * m);
    Test.assertEqualMessage(w.minutesFor(CUE_SIDE_TIME, t + 18 * m), 10, "the right's ten minutes, not the feed's eighteen");

    // trim takes a bottle-first feed's time off the right too
    var mixed = [t, t + 30 * m, SIDE_BOTTLE, 0, 20 * m, 10 * m, 1, 60, BurpSession.MILK_FORMULA, t, 0] as Array<Number>;
    var cut = BurpStats.trim(mixed, 15 * m);
    Test.assertEqualMessage(cut[BurpSession.BOTTLE], 0, "the bottle first");
    Test.assertEqualMessage(cut[BurpSession.RIGHT], 15 * m, "then the right");
    BurpLog.clear();
    return true;
}

// On the screen: carry on, Done, Undo, Discard keeps both feeds; a
// notification's button acts only for its own feed
(:test)
function testReviewScreen(logger as Logger) as Boolean {
    BurpLog.clear();
    var settings = System.getDeviceSettings();
    var screen = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
    var view = new BurpView(ACT_OPEN);
    view.onLayout(screen);
    var now = Time.now().value();
    // a label takes the first of its sizes that fits its line (grown for
    // the wrist, the fēnix 8's pixels, the size it had before), the last
    // where none does, and is never said in other words: so a long one is
    // never smaller than it was, and on the fēnix 8 at its default text
    // size it is just as it was
    var tall = settings.screenHeight;
    var frac = BurpView.LABEL_EM * BurpView.ROBOTO;
    var sizes = BurpView.sizes(tall, frac, BurpView.LABEL_MOST);
    var grow = Lib.Size.grow(tall);
    Test.assertEqualMessage(view.labelSize(screen, "SINCE FED"), sizes[0], "a short label grown");
    var longest = view.labelSize(screen, BurpView.CARRYING);
    Test.assertMessage(sizes.indexOf(longest) >= 0, "a long one in one of its sizes");
    if (grow >= 1.0) {
        Test.assertMessage(longest >= (tall * frac).toNumber(), "and never smaller than it was");
    }
    if (tall == 454 && grow == 1.0) {
        Test.assertEqualMessage(longest, (tall * frac).toNumber(), "the fēnix 8's as it always was");
    }
    for (var k = 1; k < sizes.size(); k++) {
        Test.assertMessage(sizes[k] < sizes[k - 1], "each size smaller than the one before it");
    }
    // the top button's word: grown with no timer beside it, the first size
    // whose pill clears the timer's end, the size it had before where none does
    var cues = BurpView.fonts("RobotoCondensedRegular", tall, BurpView.CUE_EM * BurpView.ROBOTO, BurpView.CUE_MOST, Graphics.FONT_XTINY);
    var x = settings.screenWidth - 10;
    Test.assertMessage(BurpView.cueFit(screen, cues, "BOTTLE", x, 0) == cues[0], "no timer: grown");
    Test.assertMessage(BurpView.cueFit(screen, cues, "BOTTLE", x, x) == cues[cues.size() - 1], "a timer under it all: as it was");
    Test.assertMessage(BurpView.cueFit(screen, cues, "BOTTLE", x, 1) == cues[0], "a timer well clear: grown");
    // a left-only feed a minute ago, carried on
    BurpLog.add(BurpTestKit.fed(now - 13 * 60, SIDE_LEFT, 12, 0));
    BurpLog.summarize();
    view.start(SIDE_RIGHT);
    Test.assertEqualMessage(BurpLog.count(), 0, "carried on");
    view.end(true);
    Test.assertEqualMessage(BurpLog.count(), 1, "done: one feed");
    view.undo();
    Test.assertEqualMessage(BurpLog.count(), 0, "undone");
    view.discard();
    Test.assertEqualMessage(BurpLog.count(), 1, "discarded: the feed it carried on is back, not lost");
    Test.assertEqualMessage((BurpLog.entry(0) as Array<Number>)[BurpSession.LEFT], 12 * 60, "as it was");

    // a notification's Done for another feed does nothing
    BurpLog.clear();        // (a fresh feed, not one carrying on the last)
    view.start(SIDE_LEFT);
    view.act([ACT_DONE, 12345] as Array<Number>);
    Test.assertEqualMessage(view.session().phase, PHASE_FEED, "yesterday's Done does not end today's feed");
    var began = view.session().start;
    view.earlier(1);
    Test.assertMessage(view.session().start != began, "the start moved");
    view.act([ACT_BURP, began] as Array<Number>);
    Test.assertEqualMessage(view.session().phase, PHASE_BREAK, "its own notification's Burp still works after the start moved");
    view.discard();

    // a bottle's amount, given and then undone, is kept on the feed
    view.start(SIDE_BOTTLE);
    view.end(true);         // (asks for the amount: given here straight into the log)
    var n = BurpLog.count() - 1;
    var entry = BurpLog.entry(n) as Array<Number>;
    entry[BurpSession.AMOUNT] = 120;
    entry[BurpSession.MILK] = BurpSession.MILK_FORMULA;
    entry[BurpSession.KEPT] = 1;
    BurpLog.change(n, entry);
    view.undo();
    Test.assertEqualMessage(view.session().phase, PHASE_FEED, "undone");
    Test.assertEqualMessage(view.session().amount, 120, "with its amount");
    Test.assertEqualMessage(view.session().milk, BurpSession.MILK_FORMULA, "what it held");
    Test.assertEqualMessage(view.session().kept, 1, "and that some was left");
    view.discard();
    WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);

    // a pause carried on where she was is the same feed, however long
    // after both breasts; a burp left that long, and a latch, is a new one
    view.start(SIDE_LEFT);
    var s = view.session();
    s.fed = [300, 300, 0] as Array<Number>;
    view.pause();
    s.since -= 6 * 60;
    view.start(SIDE_LEFT);
    Test.assertEqualMessage(BurpLog.count(), 0, "a pause carried on is the same feed");
    Test.assertEqualMessage(view.session().fed[SIDE_RIGHT], 300, "with what she had");
    view.burp();
    view.session().since -= 6 * 60;
    view.start(SIDE_LEFT);
    Test.assertEqualMessage(BurpLog.count(), 1, "a latch 6 minutes after a burp, both breasts had: a new feed");
    view.discard();
    view.onUpdate(screen);
    view.tick();

    // one tap on her letter pauses, for those who set it so; a tap carries on
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var ms = System.getTimer() + 200000;
    view.start(SIDE_RIGHT);
    view.tap((w * 0.75).toNumber(), (h * 0.6).toNumber(), ms);
    Test.assertEqualMessage(view.session().phase, PHASE_FEED, "one tap does nothing as the app comes");
    Properties.setValue("PauseTap", 1);
    view.tap((w * 0.75).toNumber(), (h * 0.6).toNumber(), ms + 2000);
    Test.assertEqualMessage(view.session().phase, PHASE_BREAK, "set to one tap, it pauses");
    Test.assertMessage(!view.session().burping, "a pause");
    view.onUpdate(screen);      // her side's number held, the pause's length beside the word
    view.tap((w * 0.75).toNumber(), (h * 0.6).toNumber(), ms + 4000);
    Test.assertEqualMessage(view.session().phase, PHASE_FEED, "and a tap carries on");
    Properties.setValue("PauseTap", 0);
    view.discard();

    // between feeds, with a feed reminder set, the ring fills towards it
    Properties.setValue("FeedEvery", 180);
    view.reload();
    view.onUpdate(screen);
    Properties.setValue("FeedEvery", 0);
    view.reload();

    // the phone-only settings, stepped from Burp's own menu too, through the phone's own lists
    Properties.setValue("FeedEvery", 0);
    Test.assertEqualMessage(BurpSettings.step("FeedEvery", BurpSettings.FEED_EVERY, 0), 150, "the feed reminder steps to 2½ h");
    Test.assertEqualMessage(BurpSettings.feedEveryLabel(), "2½ h after the last began", "and says so");
    Properties.setValue("FeedEvery", 240);
    Test.assertEqualMessage(BurpSettings.step("FeedEvery", BurpSettings.FEED_EVERY, 0), 0, "and from 4 h back round to off");
    Properties.setValue("Upright", 30);
    Test.assertEqualMessage(BurpSettings.step("Upright", BurpSettings.UPRIGHT, 0), 0, "upright from 30 min to off");
    Properties.setValue("Night", 0);
    Test.assertEqualMessage(BurpSettings.step("Night", BurpSettings.NIGHT, 0), 1, "night colours from Auto to always");
    Test.assertEqualMessage(BurpSettings.nightLabel(), "Always", "and says so");
    Properties.setValue("Night", 0);
    Properties.setValue("Upright", 0);

    // Burp's own menu items draw, with one line and two, the longest line there is, and a value changed in place
    var list = BurpList.menu("History");
    var one = BurpList.item("History", null, :history);
    var two = BurpList.item("Ended 5 min earlier", "She had stopped; the watch had not", :ended);
    list.addItem(one);
    list.addItem(two);
    list.drawTitle(screen);
    one.draw(screen);
    two.draw(screen);
    two.setSubLabel("Count up");
    two.draw(screen);
    Test.assertMessage(two.getId() == :ended, "an item keeps its id for the menu's delegate");
    Test.assertEqualMessage(list.findItemById(:ended), 1, "and the menu finds it");

    // the pump screen, with its sweep
    BurpPumps.begin(Time.now().value() - 70, BurpPumps.BOTH);
    var pump = new BurpPumpView();
    pump.onLayout(screen);
    pump.onShow();
    pump.onUpdate(screen);
    pump.onHide();
    BurpPumps.discard();
    BurpLog.clear();
    return true;
}
