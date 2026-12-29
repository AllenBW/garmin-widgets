import Toybox.Application.Properties;
import Toybox.Application.Storage;
import Toybox.Activity;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;
import Toybox.Time;

// Run No Evil tests for Stretching God: scripts/test.sh stretch [device].
// Sessions are played by feeding milliseconds; nothing needs the sensors.

// The watch's timeline and the generator's lengths agree, every routine, every level
(:test)
function testLengths(logger as Logger) as Boolean {
    for (var r = 0; r < StretchRoutines.COUNT; r++) {
        for (var li = 0; li < 3; li++) {
            var s = new StretchSession(r, StretchSettings.LEVELS[li], false);
            var sec = (s.total + 500) / 1000;
            Test.assertEqualMessage(sec, StretchRoutines.SECONDS[r][li], StretchRoutines.NAMES[r] + " at level " + li);
        }
    }
    return true;
}

// Playing a routine through: phases in order, both sides, the buzzes, the end
(:test)
function testPlay(logger as Logger) as Boolean {
    var s = new StretchSession(StretchRoutines.R_MORNING, 100, false);
    Test.assertEqualMessage(s.phase(), PH_SETUP, "starts setting up");
    Test.assertEqualMessage(s.setKind(), SET_FIRST, "the first stretch");
    Test.assertEqualMessage(s.blend(), 0.0, "in the start pose");
    var buzzes = new Array<Number>[BUZZ_COUNT];
    for (var b = 0; b < BUZZ_COUNT; b++) {
        buzzes[b] = 0;
    }
    var sawRight = false;
    var sawHold = false;
    var steps = 0;
    var lastStep = -1;
    var guard = 0;
    while (!s.done() && guard < 100000) {
        var b = s.tick(100);
        buzzes[b] += 1;
        var t = s.blend();
        Test.assertMessage(t >= 0.0 && t <= 1.0, "blend in range: " + t);
        Test.assertMessage(s.line().length() > 0, "always a line");
        if (s.side() == 1) {
            sawRight = true;
        }
        if (s.phase() == PH_HOLD) {
            sawHold = true;
        }
        if (s.stepIndex() != lastStep) {
            lastStep = s.stepIndex();
            steps++;
        }
        guard++;
    }
    Test.assertMessage(s.done(), "plays to the end");
    Test.assertEqualMessage(guard * 100, s.total + (s.total % 100 == 0 ? 0 : 100 - s.total % 100), "takes the planned time");
    Test.assertEqualMessage(steps, s.steps, "every stretch");
    Test.assertMessage(sawRight && sawHold, "both sides, and holds");
    Test.assertEqualMessage(buzzes[BUZZ_DONE], 1, "one done buzz");
    Test.assertEqualMessage(buzzes[BUZZ_NEXT], s.steps - 1, "a next buzz per new stretch");
    Test.assertMessage(buzzes[BUZZ_SWITCH] > 0 && buzzes[BUZZ_GO] > 0 && buzzes[BUZZ_RELEASE] > 0, "switch, go, release");
    Test.assertMessage(buzzes[BUZZ_TICK] >= 3 * s.steps, "3, 2, 1 before every stretch: " + buzzes[BUZZ_TICK]);
    Test.assertMessage(buzzes[BUZZ_TEN] > 0, "ten seconds left in the long holds");
    Test.assertEqualMessage(s.line(), "Done · nice work", "the last word");
    return true;
}

// Every buzz has a pattern the watch can play, a name and a meaning, and
// the setup shows the stretch before settling in the start pose
(:test)
function testBuzzes(logger as Logger) as Boolean {
    for (var i = 0; i < StretchBuzz.GUIDE.size(); i++) {
        var b = StretchBuzz.GUIDE[i];
        var pat = StretchBuzz.pattern(b);
        Test.assertMessage(pat.size() >= 2 && pat.size() % 2 == 0 && pat.size() <= 16, StretchBuzz.name(b) + " pattern");
        for (var k = 1; k < pat.size(); k += 2) {
            Test.assertMessage(pat[k] > 0 && pat[k - 1] >= 0 && pat[k - 1] <= 100, StretchBuzz.name(b) + " step");
        }
        Test.assertMessage(StretchBuzz.meaning(b).length() > 0, "meaning");
    }
    Test.assertEqualMessage(StretchBuzz.GUIDE.size(), BUZZ_COUNT - 1, "the guide plays every buzz");
    Test.assertEqualMessage(StretchBuzz.BASIC.size(), BUZZ_COUNT - 3, "without contract-relax, all but push and relax");
    Test.assertEqualMessage(StretchBuzz.length(BUZZ_DONE), 1040, "the longest buzz sets the tutorial's scale");
    var s = new StretchSession(StretchRoutines.R_AFTER_RUN, 100, false);
    Test.assertMessage(s.demoing(), "a setup shows the stretch");
    s.tick(2500);
    Test.assertMessage(s.blend() > 0.99, "at full stretch in the demo");
    s.tick(s.remaining() - 2500);
    Test.assertMessage(!s.demoing(), "then the start pose");
    Test.assertEqualMessage(s.blend(), 0.0, "for the last seconds");
    return true;
}

// Go now, skip, skip a stretch, ten seconds more
(:test)
function testControls(logger as Logger) as Boolean {
    var s = new StretchSession(StretchRoutines.R_AFTER_RUN, 100, false);
    s.advance();
    Test.assertEqualMessage(s.phase(), PH_EASE, "go now ends the setup");
    s.tick(StretchSession.EASE);
    Test.assertEqualMessage(s.phase(), PH_HOLD, "then the hold");
    var len = s.phaseLength();
    Test.assertMessage(s.extend(10000), "a hold takes ten seconds more");
    Test.assertEqualMessage(s.phaseLength(), len + 10000, "longer");
    Test.assertEqualMessage(s.skip(), BUZZ_SWITCH, "skip goes to the other side");
    Test.assertEqualMessage(s.side(), 1, "right side");
    Test.assertEqualMessage(s.phase(), PH_SETUP, "setting up");
    Test.assertMessage(!s.extend(10000), "no more time in a setup");
    var step = s.stepIndex();
    Test.assertEqualMessage(s.skipStretch(), BUZZ_NEXT, "skip the stretch");
    Test.assertEqualMessage(s.stepIndex(), step + 1, "the next one");
    Test.assertEqualMessage(s.side(), 0, "from the left");
    s.advance();
    s.tick(1000);
    Test.assertEqualMessage(s.easeOff(), BUZZ_RELEASE, "ease off releases");
    Test.assertEqualMessage(s.phase(), PH_RELEASE, "out of the stretch");
    Test.assertEqualMessage(s.line(), "Sharp pain or tingling? Stop", "and says when to stop");
    Test.assertEqualMessage(s.easeOff(), BUZZ_NONE, "nothing to ease off in a release");
    step = s.stepIndex();
    Test.assertEqualMessage(s.tick(StretchSession.EASED), BUZZ_NEXT, "then the next stretch");
    Test.assertEqualMessage(s.phase(), PH_SETUP, "setting up");
    Test.assertEqualMessage(s.stepIndex(), step + 1, "not the other side of the one that hurt");
    Test.assertEqualMessage(s.side(), 0, "from the left");
    while (!s.done()) {
        s.skipStretch();
    }
    Test.assertMessage(s.done(), "skipping everything ends it");
    return true;
}

// Contract-relax only where the routine and the stretch allow it
(:test)
function testContractRelax(logger as Logger) as Boolean {
    var plain = new StretchSession(StretchRoutines.R_AFTER_RUN, 100, false);
    var pnf = new StretchSession(StretchRoutines.R_AFTER_RUN, 100, true);
    Test.assertMessage(pnf.total > plain.total, "contract-relax adds the push");
    var sawPush = false;
    while (!pnf.done()) {
        pnf.tick(250);
        if (pnf.phase() == PH_PUSH) {
            sawPush = true;
            Test.assertEqualMessage(pnf.line(), StretchData.CUES[pnf.stretch()][4], "the stretch's own push");
        }
    }
    Test.assertMessage(sawPush, "pushes");
    var bed = new StretchSession(StretchRoutines.R_BEDTIME, 100, true);
    var bedPlain = new StretchSession(StretchRoutines.R_BEDTIME, 100, false);
    Test.assertEqualMessage(bed.total, bedPlain.total, "never at bedtime");
    var run = new StretchSession(StretchRoutines.R_BEFORE_RUN, 150, true);
    var runPlain = new StretchSession(StretchRoutines.R_BEFORE_RUN, 100, false);
    Test.assertEqualMessage(run.total, runPlain.total, "nor before a run, nor longer holds");
    return true;
}

// The breath: back a touch on the in-breath, deeper on the out
(:test)
function testBreath(logger as Logger) as Boolean {
    var s = new StretchSession(StretchRoutines.R_AFTER_RUN, 100, false);
    s.advance();
    s.tick(StretchSession.EASE);
    Test.assertEqualMessage(s.phase(), PH_HOLD, "holding");
    Test.assertEqualMessage(s.blend(), 1.0, "full stretch as the hold begins");
    Test.assertMessage(s.breathingIn(), "breathing in first");
    s.tick(5000);
    Test.assertMessage(!s.breathingIn(), "then out");
    Test.assertMessage(s.blend() < 0.95, "eased back on the in-breath");
    s.tick(4900);
    Test.assertMessage(s.blend() > 0.99, "deep again by the end of the out-breath");

    // the slow breath at bedtime: the figure fills and empties with it
    var bed = new StretchSession(StretchRoutines.R_BEDTIME, 100, false);
    bed.advance();
    Test.assertEqualMessage(bed.phase(), PH_BREATHE, "breathing");
    Test.assertEqualMessage(bed.line(), "Breathe in slowly", "in");
    bed.tick(5000);
    Test.assertMessage(bed.blend() > 0.99, "full at the top of the breath");
    Test.assertEqualMessage(bed.line(), "And out, slowly", "out");
    bed.tick(5000);
    Test.assertMessage(bed.blend() < 0.01, "empty at the bottom");
    // then up off the floor to the wall
    bed.skip();
    Test.assertEqualMessage(bed.move(), MOVE_UP, "getting up");
    Test.assertEqualMessage(bed.line(), "Stand up slowly", "said so");
    Test.assertEqualMessage(bed.phaseLength(), StretchSession.SETUP_GET_UP, "time to get up");
    bed.tick(3000);
    Test.assertEqualMessage(bed.line(), StretchData.CUES[bed.stretch()][0], "then the setup");
    return true;
}

// Which routine suits now
(:test)
function testPlan(logger as Logger) as Boolean {
    var h = 3600;
    var wake = 7 * h;
    var sleep = 23 * h;
    var s = StretchPlan.suggest(7 * h + 600, wake, sleep, -1, -1, 0, 99, false);
    Test.assertEqualMessage(s[0], StretchRoutines.R_MORNING, "just up");
    s = StretchPlan.suggest(22 * h, wake, sleep, -1, -1, 0, 99, false);
    Test.assertEqualMessage(s[0], StretchRoutines.R_BEDTIME, "an hour before bed");
    s = StretchPlan.suggest(15 * 60, wake, 23 * h + 1800, -1, -1, 0, 99, false);
    Test.assertEqualMessage(s[0], StretchRoutines.R_BEDTIME, "past midnight, still wind-down");
    s = StretchPlan.suggest(22 * h, wake, sleep, Activity.SPORT_RUNNING, 1800, 0, 99, true);
    Test.assertEqualMessage(s[0], StretchRoutines.R_AFTER_RUN, "after a run, even late");
    Test.assertEqualMessage(StretchPlan.why([s[0], s[1], Activity.SPORT_RUNNING] as Array<Number>), "AFTER YOUR RUN", "why");
    s = StretchPlan.suggest(18 * h, wake, sleep, Activity.SPORT_CYCLING, 600, 0, 0, true);
    Test.assertEqualMessage(s[0], StretchRoutines.R_AFTER_RIDE, "after a ride");
    s = StretchPlan.suggest(18 * h, wake, sleep, Activity.SPORT_CYCLING, 3 * h, 0, 0, true);
    Test.assertEqualMessage(s[0], StretchRoutines.R_QUICK, "a ride hours ago is forgotten");
    s = StretchPlan.suggest(11 * h, wake, sleep, -1, -1, 4, 0, false);
    Test.assertEqualMessage(s[0], StretchRoutines.R_DESK, "sitting too long");
    s = StretchPlan.suggest(15 * h, wake, sleep, -1, -1, 0, 3, false);
    Test.assertEqualMessage(s[0], StretchRoutines.R_FULL, "a rest day afternoon");
    s = StretchPlan.suggest(15 * h, wake, sleep, -1, -1, 0, 1, false);
    Test.assertEqualMessage(s[0], StretchRoutines.R_QUICK, "full body only every other day");
    s = StretchPlan.suggest(15 * h, wake, sleep, -1, -1, 0, 3, true);
    Test.assertEqualMessage(s[0], StretchRoutines.R_QUICK, "not after an active day");
    return true;
}

// The walk of the watch's activities is kept WALK_KEEP seconds, so the idle
// screen, shown again after every menu, walks once; then it walks again, as
// it does when the clock has gone back. (A sport no walk gives marks the
// kept answer.)
(:test)
function testWalkKept(logger as Logger) as Boolean {
    var rows = [] as Array<Array<Number> >;
    var walked = StretchPlan.latest(rows, 1);
    walked[1] = 12345;
    Test.assertEqualMessage(StretchPlan.latest(rows, StretchPlan.WALK_KEEP)[1], 12345, "kept within the minute");
    var again = StretchPlan.latest(rows, 1 + StretchPlan.WALK_KEEP);
    Test.assertMessage(again[1] != 12345, "walked again after it");
    again[1] = 12345;
    Test.assertMessage(StretchPlan.latest(rows, 30)[1] != 12345, "and when the clock has gone back");
    return true;
}

// Days in a row and the week
(:test)
function testStreak(logger as Logger) as Boolean {
    var now = Time.now().value();
    var day = 86400;
    var rows = [[now - 3 * day, 0, 400, 1], [now - 2 * day, 0, 400, 1], [now - day, 1, 500, 1]] as Array<Array<Number> >;
    Test.assertEqualMessage(StretchHistory.streak(now, rows), 3, "three days up to yesterday");
    rows.add([now, 0, 300, 1] as Array<Number>);
    Test.assertEqualMessage(StretchHistory.streak(now, rows), 4, "and today");
    Test.assertEqualMessage(StretchHistory.week(now, rows), 4, "four this week");
    Test.assertEqualMessage(StretchHistory.streak(now + 3 * day, rows), 0, "broken");
    Test.assertEqualMessage(StretchText.clock(462000), "7:42", "clock");
    Test.assertEqualMessage(StretchText.clock(-5), "0:00", "never negative");
    var two = [[now - 9 * day, 0, 400, 1], [now - 8 * day, 0, 400, 1], [now - 10 * day, 0, 400, 1],
               [now - 2 * day, 0, 400, 1], [now - day, 0, 400, 1], [now, 0, 400, 1]] as Array<Array<Number> >;
    Test.assertMessage(StretchHistory.readyForMore(now, two, 1), "three a week for two weeks");
    Test.assertMessage(!StretchHistory.readyForMore(now, two, 2), "already deep");
    Test.assertMessage(!StretchHistory.readyForMore(now, rows, 1), "not yet");
    return true;
}

// Every stretch stands on the ground and fits its box, at every blend
(:test)
function testFigures(logger as Logger) as Boolean {
    for (var i = 0; i < StretchData.COUNT; i++) {
        for (var k = 0; k <= 4; k++) {
            var pts = StretchFigure.placed(i, k / 4.0);
            var lo = 9.0;
            for (var j = 1; j < 2 * StretchFigure.JOINTS; j += 2) {
                if (pts[j] < lo) {
                    lo = pts[j];
                }
            }
            Test.assertMessage(lo >= -0.001, StretchData.NAMES[i] + " not below the ground");
            Test.assertMessage(lo < 0.07, StretchData.NAMES[i] + " standing on something");
        }
        var pnf = (StretchData.META[i * StretchFigure.META + 1] & StretchFigure.F_PNF) != 0;
        Test.assertMessage(StretchData.CUES[i].size() == (pnf ? 5 : 4), StretchData.NAMES[i] + " has its cues");
    }
    return true;
}

// Draw every stretch and every screen
(:test)
function testDrawEveryMode(logger as Logger) as Boolean {
    Properties.setValue("Record", false);
    Storage.setValue(StretchText.SAFETY_SEEN, 1);
    var w = 454;
    var h = 454;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();
    for (var i = 0; i < StretchData.COUNT; i++) {
        StretchFigure.draw(dc, i, 0.5, i % 2 == 1, w / 2, 280, 220, 150, 0xFFFFFF, 0x777777, 0xFF8A4C);
        StretchFigure.draw(dc, i, 1.0, false, w / 2, 280, 220, 150, 0x333333, 0x333333, null);
        // round a move that goes round, the dot in front and behind, either way up
        StretchFigure.draw(dc, i, StretchFigure.LOOP + 0.25, false, w / 2, 280, 220, 150, 0xFFFFFF, 0x777777, 0xFF8A4C);
        StretchFigure.draw(dc, i, StretchFigure.LOOP + 0.75, true, w / 2, 280, 220, 150, 0xFFFFFF, 0x777777, 0xFF8A4C);
    }
    var view = new StretchView();
    view.onLayout(dc);
    view.onUpdate(dc);
    for (var r = 0; r < StretchRoutines.COUNT; r++) {
        view.start(r);
        for (var k = 0; k < 40; k++) {
            view.onUpdate(dc);
            view.skip();
        }
        view.finish(false);
        view.onUpdate(dc);
        view.toIdle();
    }
    // first the safety pages (BACK doesn't count as reading them), then
    // the tutorial, every page, then the routine
    Storage.deleteValue(StretchBuzz.SEEN);
    Storage.deleteValue(StretchText.SAFETY_SEEN);
    view.go(0);
    Test.assertEqualMessage(view.state(), STATE_SAFETY, "the first GO says when to stop");
    view.onUpdate(dc);
    view.toIdle();
    view.go(0);
    Test.assertEqualMessage(view.state(), STATE_SAFETY, "until it's been read");
    view.safetyNext();
    view.onUpdate(dc);
    view.safetyNext();
    Test.assertEqualMessage(view.state(), STATE_GUIDE, "then the first GO teaches the buzzes");
    for (var k = 0; k < 20 && view.state() == STATE_GUIDE; k++) {
        view.onUpdate(dc);
        view.guideAgain();
        view.onUpdate(dc);
        view.guideBack();
        view.guideNext();
        view.guideNext();
    }
    Test.assertEqualMessage(view.state(), STATE_RUN, "then the routine");
    view.discard();
    view.go(0);
    Test.assertEqualMessage(view.state(), STATE_RUN, "once only");
    view.discard();
    view.guide(-1, 0);
    view.leaveGuide();
    Test.assertEqualMessage(view.state(), STATE_IDLE, "from the list, BACK goes home");
    view.safety(-1);
    view.safetyNext();
    view.safetyNext();
    Test.assertEqualMessage(view.state(), STATE_IDLE, "from the list, back home");
    Storage.deleteValue(StretchBuzz.SEEN);
    Storage.deleteValue(StretchText.SAFETY_SEEN);
    Properties.setValue("Record", true);
    StretchHistory.clear();   // the routines skipped to the end counted as done
    return true;
}

// For the tests that speak of one stretch
(:test)
module RoundsHelp {
// Which stretch has this name
function named(name as String) as Number {
    for (var i = 0; i < StretchData.COUNT; i++) {
        if (StretchData.NAMES[i].equals(name)) {
            return i;
        }
    }
    Test.assertMessage(false, "no stretch called " + name);
    return 0;
}

// How far (x, y) is from the line between joints a and b
function away(pts as Array<Float>, a as Number, b as Number, x as Float, y as Float) as Float {
    var ax = pts[2 * a];
    var ay = pts[2 * a + 1];
    var dx = pts[2 * b] - ax;
    var dy = pts[2 * b + 1] - ay;
    var t = ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy);
    t = t < 0.0 ? 0.0 : (t > 1.0 ? 1.0 : t);
    var ex = ax + dx * t - x;
    var ey = ay + dy * t - y;
    return Math.sqrt(ex * ex + ey * ey).toFloat();
}

// How many whole turns point k of the figure makes about point c, going once round the move
function turnsAbout(i as Number, k as Number, c as Number) as Float {
    var sum = 0.0;
    var was = 0.0;
    for (var f = 0; f <= 64; f++) {
        var pts = StretchFigure.placed(i, StretchFigure.LOOP + f / 64.0);
        var a = Math.atan2(pts[2 * k + 1] - pts[2 * c + 1], pts[2 * k] - pts[2 * c]).toFloat();
        if (f > 0) {
            var d = a - was;
            if (d > Math.PI) {
                d -= 2 * Math.PI;
            } else if (d < -Math.PI) {
                d += 2 * Math.PI;
            }
            sum += d.toFloat();
        }
        was = a;
    }
    return (sum / (2 * Math.PI)).toFloat();
}
}

// A move that goes round comes back another way than it went: arm circles,
// the shoulder roll and hip circles each drew a swing, out and back along
// the same line, until 2026-12-27
(:test)
function testRounds(logger as Logger) as Boolean {
    var arms = RoundsHelp.named("Arm circles");
    var roll = RoundsHelp.named("Shoulder roll");
    var hips = RoundsHelp.named("Hip circles");
    Test.assertEqualMessage(StretchData.LOOP_OF.size(), 6, "three moves go round");
    Test.assertEqualMessage(StretchData.LOOPS.size(), 3 * StretchFigure.KEYS * StretchFigure.KEY, "eight poses each");
    Test.assertEqualMessage(StretchFigure.loop(RoundsHelp.named("Cat-cow")), -1, "cat-cow goes out and back");
    var all = [arms, roll, hips] as Array<Number>;
    for (var n = 0; n < all.size(); n++) {
        var i = all[n];
        var name = StretchData.NAMES[i];
        Test.assertMessage(StretchFigure.loop(i) >= 0, name + " is a round");
        Test.assertEqualMessage(StretchData.META[i * StretchFigure.META], 1, name + " is counted in reps");
        // the round starts at pose A and has pose B half way, as the tables for every stretch say
        var a = StretchFigure.angles(i, 0.0);
        var b = StretchFigure.angles(i, 1.0);
        var back = StretchFigure.angles(i, StretchFigure.LOOP + 1.0);
        for (var s = 0; s < StretchFigure.SLOTS; s++) {
            Test.assertEqualMessage(a[s], (StretchData.POSES[i * 2 * StretchFigure.SLOTS + s] * 2).toFloat(), name + " starts at its start");
            Test.assertEqualMessage(b[s], (StretchData.POSES[i * 2 * StretchFigure.SLOTS + StretchFigure.SLOTS + s] * 2).toFloat(), name + " half way is its stretch");
            Test.assertEqualMessage(back[s], a[s], name + " ends where it began");
        }
        Test.assertEqualMessage(StretchFigure.angles(i, 0.5)[2], StretchFigure.angles(i, StretchFigure.LOOP + 0.25)[2], name + ": a blend is the first half of the round");
        // all the way round: on the ground, inside the box the figure is scaled to
        var m = StretchData.META;
        var x0 = (m[i * StretchFigure.META + 6] - 128) / 100.0;
        var x1 = (m[i * StretchFigure.META + 7] - 128) / 100.0;
        var top = m[i * StretchFigure.META + 8] / 100.0;
        var lift = m[i * StretchFigure.META + 9] / 100.0;
        for (var f = 0; f < 48; f++) {
            var pts = StretchFigure.placed(i, StretchFigure.LOOP + f / 48.0);
            var lo = 9.0;
            for (var j = 0; j < StretchFigure.JOINTS; j++) {
                if (pts[2 * j + 1] < lo) {
                    lo = pts[2 * j + 1];
                }
                if (pts[2 * j + 1] - lift > -0.01) {
                    Test.assertMessage(pts[2 * j] > x0 - 0.02 && pts[2 * j] < x1 + 0.02, name + " inside its box sideways at " + f);
                    Test.assertMessage(pts[2 * j + 1] - lift < top + 0.02, name + " under its box's top at " + f);
                }
            }
            Test.assertMessage(lo >= -0.001 && lo < 0.07, name + " on the ground at " + f);
        }
    }
    // arm circles: each hand goes once round its shoulder, and a quarter of
    // the way round is not three quarters (it was: arms level in front, twice)
    Test.assertMessage((RoundsHelp.turnsAbout(arms, StretchFigure.J_N + StretchFigure.HA, StretchFigure.J_N + StretchFigure.SO).abs() - 1.0).abs() < 0.01, "the near hand goes once round the shoulder");
    Test.assertMessage((RoundsHelp.turnsAbout(arms, StretchFigure.J_F + StretchFigure.HA, StretchFigure.J_F + StretchFigure.SO).abs() - 1.0).abs() < 0.01, "the far hand too");
    var q1 = StretchFigure.placed(arms, StretchFigure.LOOP + 0.25);
    var q3 = StretchFigure.placed(arms, StretchFigure.LOOP + 0.75);
    Test.assertMessage(q1[2 * (StretchFigure.J_N + StretchFigure.HA)] > q1[2 * StretchFigure.J_SH] + 0.2, "a quarter round: the hand out in front");
    Test.assertMessage(q3[2 * (StretchFigure.J_N + StretchFigure.HA)] < q3[2 * StretchFigure.J_SH] - 0.2, "three quarters: behind");
    // the shoulder roll: the shoulder itself goes once round a point above where it rests
    // (up in front, back over the top, down behind), by a few hundredths of a body height
    var rest = StretchFigure.placed(roll, StretchFigure.LOOP);
    var up = StretchFigure.placed(roll, StretchFigure.LOOP + 0.5);
    var fore = StretchFigure.placed(roll, StretchFigure.LOOP + 0.25);
    var aft = StretchFigure.placed(roll, StretchFigure.LOOP + 0.75);
    var so = 2 * (StretchFigure.J_N + StretchFigure.SO);
    Test.assertMessage(rest[so] == rest[2 * StretchFigure.J_SH] && rest[so + 1] == rest[2 * StretchFigure.J_SH + 1], "at rest the shoulder sits on the spine's top");
    var rise = up[so + 1] - up[2 * StretchFigure.J_SH + 1];
    Test.assertMessage(rise > 0.03 && rise < 0.07, "half way the shoulders are lifted: " + rise);
    Test.assertMessage(fore[so] - fore[2 * StretchFigure.J_SH] > 0.015, "they come up in front");
    Test.assertMessage(aft[so] - aft[2 * StretchFigure.J_SH] < -0.015, "and go down behind");
    Test.assertMessage(up[2 * StretchFigure.J_HEAD + 1] - rest[2 * StretchFigure.J_HEAD + 1] < 0.005, "the head does not rise with them");
    // hip circles: the hips go from one side to the other and the flags ask for the dot and the turn
    var flags = StretchFigure.loopFlags(StretchFigure.loop(hips));
    Test.assertEqualMessage(flags, StretchFigure.LF_TURN | StretchFigure.LF_ORBIT, "hip circles: turn half way, and the dot");
    Test.assertEqualMessage(StretchFigure.loopFlags(StretchFigure.loop(arms)), 0, "arm circles: neither");
    Test.assertEqualMessage(StretchFigure.loopFlags(-1), 0, "no round, no flags");
    var left = StretchFigure.placed(hips, StretchFigure.LOOP);
    var right = StretchFigure.placed(hips, StretchFigure.LOOP + 0.5);
    Test.assertMessage(right[2 * StretchFigure.J_HIP] - left[2 * StretchFigure.J_HIP] > 0.08, "the hips cross from side to side");
    Test.assertMessage((right[2 * (StretchFigure.J_N + StretchFigure.AN)] - left[2 * (StretchFigure.J_N + StretchFigure.AN)]).abs() < 0.001, "the feet stay put");
    // the place on a round never leaves it
    Test.assertEqualMessage(StretchFigure.place(-1.0), 0.0, "below");
    Test.assertEqualMessage(StretchFigure.place(StretchFigure.LOOP + 3.0), 1.0, "above");
    Test.assertEqualMessage(StretchFigure.place(1.0), 0.5, "the stretch is half way");
    return true;
}

// The dot that goes round the hips is seen on its way back too: behind the
// figure, but its middle clear of the trunk, the hips and both legs at five,
// six and seven eighths of the round. It passed at the height of the hips
// themselves, and was lost there (the review, 2026-12-28)
(:test)
function testOrbitSeenBehind(logger as Logger) as Boolean {
    var hips = RoundsHelp.named("Hip circles");
    var half = 0.052 / 2;     // half a limb's width (StretchFigure.draw's pen)
    for (var e = 5; e <= 7; e++) {
        var u = e / 8.0;
        var pts = StretchFigure.placed(hips, StretchFigure.LOOP + u);
        var at = StretchFigure.orbit(u);
        var feet = (pts[2 * (StretchFigure.J_N + StretchFigure.AN)] + pts[2 * (StretchFigure.J_F + StretchFigure.AN)]) / 2;
        var x = feet + at[0];
        var y = pts[2 * StretchFigure.J_HIP + 1] - at[1];
        var parts = [[StretchFigure.J_HIP, StretchFigure.J_MID, half * 1.6],
                     [StretchFigure.J_N + StretchFigure.HO, StretchFigure.J_F + StretchFigure.HO, half],
                     [StretchFigure.J_N + StretchFigure.HO, StretchFigure.J_N + StretchFigure.KN, half],
                     [StretchFigure.J_F + StretchFigure.HO, StretchFigure.J_F + StretchFigure.KN, half]] as Array< Array<Number or Float> >;
        for (var k = 0; k < parts.size(); k++) {
            var d = RoundsHelp.away(pts, parts[k][0] as Number, parts[k][1] as Number, x, y);
            Test.assertMessage(d > parts[k][2], "the dot is hidden " + e + " eighths round, by part " + k + ": " + d);
        }
    }
    // in front for the first half, lower than on the way back: a ring, not a line
    Test.assertMessage(StretchFigure.orbit(0.25)[1] > StretchFigure.orbit(0.75)[1] + 0.05, "lower in front");
    Test.assertMessage((StretchFigure.orbit(0.0)[0] + StretchFigure.orbit(0.5)[0]).abs() < 0.001, "as far to either side");
    return true;
}

// The session takes a round once round a rep, the other way for hip circles'
// second half, and leaves every other stretch on its blend
(:test)
function testRoundsPlayed(logger as Logger) as Boolean {
    var hips = RoundsHelp.named("Hip circles");
    var arms = RoundsHelp.named("Arm circles");
    var s = new StretchSession(StretchRoutines.R_MORNING, 100, false);
    var sawHips = 0;
    var sawArms = 0;
    var sawDemo = false;
    var guard = 0;
    while (!s.done() && guard < 100000) {
        s.tick(100);
        guard++;
        var at = s.figureAt();
        var st = s.stretch();
        if (StretchFigure.loop(st) < 0) {
            Test.assertEqualMessage(at, s.blend(), StretchData.NAMES[st] + " is on its blend");
            continue;
        }
        if (s.phase() == PH_SETUP && s.demoing()) {
            Test.assertMessage(at >= StretchFigure.LOOP && at <= StretchFigure.LOOP + 1.0, "a setup shows the round");
            if (at > StretchFigure.LOOP + 0.6) {
                sawDemo = true;   // past half way: it is coming back the other way
            }
        }
        if (s.phase() != PH_REPS) {
            continue;
        }
        Test.assertMessage(at >= StretchFigure.LOOP && at <= StretchFigure.LOOP + 1.0, "a rep is on the round: " + at);
        var tempo = StretchData.META[st * StretchFigure.META + 5] * 100;
        var u = (s.phaseMs() % tempo).toFloat() / tempo;
        if (st == arms) {
            sawArms++;
            Test.assertMessage((at - StretchFigure.LOOP - u).abs() < 0.001, "arm circles keep going the one way");
        } else if (st == hips) {
            sawHips++;
            var late = s.rep() > s.repCount() / 2;
            Test.assertMessage((at - StretchFigure.LOOP - (late ? 1.0 - u : u)).abs() < 0.001,
                "hip circles turn half way: rep " + s.rep() + " at " + at);
        }
    }
    Test.assertMessage(s.done(), "the routine ends");
    Test.assertMessage(sawArms > 100 && sawHips > 100, "both were played: " + sawArms + ", " + sawHips);
    Test.assertMessage(sawDemo, "a setup showed a round past half way");
    return true;
}

// The lying twist starts as its cue says, knees bent: both knees, by a good
// angle, and they fall further to the same side (the start drew straight
// legs until 2026-12-27)
(:test)
function testLyingTwistStart(logger as Logger) as Boolean {
    var i = RoundsHelp.named("Lying twist");
    Test.assertEqualMessage(StretchData.CUES[i][0], "Lie on your back, knees bent", "the cue");
    var a = StretchFigure.angles(i, 0.0);
    var b = StretchFigure.angles(i, 1.0);
    for (var s = 0; s < 2; s++) {
        var knee = a[6 + 2 * s] - a[7 + 2 * s];
        while (knee > 180.0) {
            knee -= 360.0;
        }
        while (knee < -180.0) {
            knee += 360.0;
        }
        Test.assertMessage(knee >= 45.0 && knee <= 120.0, "the start's knee is bent: " + knee);
        var fell = b[6 + 2 * s] - a[6 + 2 * s];
        Test.assertMessage(fell > 30.0, "and the thigh falls on to the side: " + fell);
    }
    return true;
}
