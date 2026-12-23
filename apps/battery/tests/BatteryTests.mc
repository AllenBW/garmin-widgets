import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.Time;

// Run No Evil tests for the Battery Planner: scripts/test.sh battery [device].
// They write to the app's Storage, so each one clears the log afterwards.

// Seven days of samples every 30 min, draining `perDay` percent a day from
// 100 % six midnights ago, with a two-hour charge back to 100 % on the third
// day. Returns the flat log.
(:test)
class BatteryTestData {
    static function syntheticLog(now as Number, perDay as Number) as Array<Number> {
    var today0 = BatteryModel.dayStart(now);
    var start = today0 - 6 * 86400;
    var chargeStart = start + 3 * 86400 + 10 * 3600;
    var chargeEnd = chargeStart + 2 * 3600;
    var log = [] as Array<Number>;
    var level = 100.0;
    var step = 1800;
    for (var t = start; t <= now; t += step) {
        var charging = (t >= chargeStart && t <= chargeEnd);
        if (charging) {
            level = 100.0;
        } else if (t > start) {
            level -= perDay * step / 86400.0;
        }
        log.add(t);
        log.add(level.toNumber());
        log.add(charging ? 1 : 0);
    }
    return log;
    }
}

(:test)
function testModelPace(logger as Logger) as Boolean {
    var now = Time.now().value();
    var log = BatteryTestData.syntheticLog(now, 12);
    var s = BatteryModel.summarize(log, now, 46);
    logger.debug("pace " + s.pace + " over " + s.paceDays + " days, hours left " + s.hoursLeft);
    var pace = s.pace;
    Test.assertMessage(pace != null, "a week of samples gives a pace");
    Test.assertMessage(pace != null && (pace - 12.0).abs() < 1.5, "pace close to 12 %/day: " + pace);
    Test.assertMessage(s.paceDays >= 5 && s.paceDays <= 7, "five to seven complete days: " + s.paceDays);
    var hours = s.hoursLeft;
    Test.assertMessage(hours != null && (hours - 46 * 24.0 / 12.0).abs() < 12.0, "46 % at 12 %/day is about 92 h: " + hours);
    var by = s.chargeBy;
    Test.assertMessage(by != null, "charge-by date");
    if (by != null) {
        var ahead = by.value() - now;
        // (46 - 10) / 12 = 3 days until the reserve
        Test.assertMessage((ahead - 3 * 86400).abs() < 12 * 3600, "reserve reached in about 3 days: " + ahead);
    }
    for (var i = 0; i < 6; i++) {
        var d = s.drains[i];
        Test.assertMessage(d != null && d > 8.0 && d < 16.0, "day " + i + " drained about 12 %: " + d);
    }
    Test.assertMessage(s.labels[6].length() == 1, "one-letter day labels");
    Test.assertMessage(s.levels.size() >= 2 && s.levels.size() <= BatteryModel.SPARK_POINTS + 1, "sparkline points: " + s.levels.size());
    Test.assertMessage(s.levels[0] == 100, "sparkline starts full");
    Test.assertMessage(BatteryModel.heavyDay(s) == null, "an even week has no heavy day");
    return true;
}

(:test)
function testModelHeavyDay(logger as Logger) as Boolean {
    var now = Time.now().value();
    var log = BatteryTestData.syntheticLog(now, 10);
    // Double the drain two days ago: subtract an extra 10 % spread over that day
    var today0 = BatteryModel.dayStart(now);
    var dayStart = today0 - 2 * 86400;
    var extra = 0;
    for (var k = 0; k < log.size() / 3; k++) {
        var t = log[k * 3];
        if (t > dayStart && t <= dayStart + 86400 && (k % 5) == 0) {
            extra += 1;
        }
        log[k * 3 + 1] = log[k * 3 + 1] - extra;
    }
    var s = BatteryModel.summarize(log, now, 50);
    var heavy = BatteryModel.heavyDay(s);
    logger.debug("drains " + s.drains + " heavy " + heavy);
    Test.assertMessage(heavy != null && heavy == 4, "two days ago is the heavy day: " + heavy);
    Test.assertEqualMessage(BatteryText.paceLine(s), "pace -10%/day", "the pace line");
    var line = BatteryText.heavyLine(s, heavy, 2.0);
    logger.debug(line);
    Test.assertMessage(line.find(" -19%") != null, "the heavy day's drain: " + line);
    Test.assertMessage(line.find("2h activity") != null, "activity hours are mentioned: " + line);
    Test.assertEqualMessage(BatteryText.heavyLine(s, null, 0.0), "", "no heavy day, no line");
    // its hours walk the watch's activities: once for the day, and not on
    // the charger, which shows a new summary every ten seconds
    var view = new BatteryView();
    view.show(s);
    view.show(BatteryModel.summarize(log, now, 50));
    Test.assertEqualMessage(view.walks, 1, "the activities walked once for the heavy day");
    var plugged = BatteryModel.summarize(log, now, 50);
    BatteryModel.plugIn(plugged, now, 50.0, true, BatteryCharge.blank());
    Test.assertMessage(BatteryModel.heavyDay(plugged) != null, "on the charger the log still has its heavy day");
    var charging = new BatteryView();
    charging.show(plugged);
    charging.show(plugged);
    Test.assertEqualMessage(charging.walks, 0, "and not on the charger");
    charging.show(s);
    Test.assertEqualMessage(charging.walks, 1, "until it is off it");
    return true;
}

(:test)
function testModelNoHistory(logger as Logger) as Boolean {
    var now = Time.now().value();
    var s = BatteryModel.summarize([] as Array<Number>, now, 80);
    Test.assertMessage(s.pace == null && s.hoursLeft == null && s.chargeBy == null, "no pace without samples");
    Test.assertEqualMessage(s.levels.size(), 0, "no sparkline");
    for (var i = 0; i < BatteryModel.DAYS; i++) {
        Test.assertMessage(s.drains[i] == null, "no drain for day " + i);
    }
    var headline = BatteryText.headline(s);
    logger.debug("fallback headline: " + headline + " / " + BatteryText.chargeLine(s));
    Test.assertMessage(headline.length() > 0, "fallback headline");

    // Two hours of samples: a rough pace from the span, no complete day
    var log = [now - 7200, 60, 0, now - 3600, 59, 0, now, 58, 0] as Array<Number>;
    s = BatteryModel.summarize(log, now, 58);
    var pace = s.pace;
    Test.assertMessage(pace == null, "two hours is too little for a pace");
    log = [now - 4 * 3600, 60, 0, now - 2 * 3600, 59, 0, now, 58, 0] as Array<Number>;
    s = BatteryModel.summarize(log, now, 58);
    pace = s.pace;
    Test.assertMessage(pace != null && (pace - 12.0).abs() < 0.5, "four hours give a rough 12 %/day: " + pace);
    Test.assertEqualMessage(s.paceDays, 0, "but no complete day");
    return true;
}

(:test)
function testModelHelpers(logger as Logger) as Boolean {
    var now = Time.now().value();
    var today0 = BatteryModel.dayStart(now);
    Test.assertMessage(today0 <= now && now - today0 < 86400, "midnight is within the last day");
    Test.assertEqualMessage(BatteryModel.daysAgo(today0, today0 + 10), 0, "today");
    Test.assertEqualMessage(BatteryModel.daysAgo(today0, today0 - 1), 1, "just before midnight is yesterday");
    Test.assertEqualMessage(BatteryModel.daysAgo(today0, today0 - 86400), 1, "yesterday's midnight is yesterday");
    Test.assertEqualMessage(BatteryModel.daysAgo(today0, today0 - 86401), 2, "two days");
    Test.assertEqualMessage(BatteryModel.median([3.0, 1.0, 2.0] as Array<Float>), 2.0, "odd median");
    Test.assertEqualMessage(BatteryModel.median([4.0, 1.0, 2.0, 3.0] as Array<Float>), 2.5, "even median");
    Test.assertEqualMessage(BatteryModel.median([7.0] as Array<Float>), 7.0, "single");
    var spark = BatteryModel.sparkline([1, 90, 0, 2, 80, 0, 3, 70, 0, 4, 60, 0] as Array<Number>, 2);
    Test.assertMessage(spark.size() == 2 && spark[0] == 90 && spark[1] == 60, "sparkline keeps first and last: " + spark);
    Test.assertMessage(Lib.Fmt.shortDate(new Time.Moment(1706205240)).length() > 5, "short date has day, number and month");
    Test.assertEqualMessage(Lib.Fmt.duration(148.0), "6d 4h", "duration");
    Test.assertEqualMessage(Lib.Fmt.duration(0.5), "30m", "minutes");
    return true;
}

(:test)
function testLogRingBuffer(logger as Logger) as Boolean {
    BatteryLog.clear();
    Test.assertEqualMessage(BatteryLog.count(), 0, "empty after clear");
    var max = BatteryLog.MAX_SAMPLES;
    for (var i = 0; i < max + 10; i++) {
        BatteryLog.record(1000 + i * 1800, 100 - (i % 100), i % 7 == 0);
    }
    Test.assertEqualMessage(BatteryLog.count(), max, "capped at MAX_SAMPLES");
    var log = BatteryLog.samples();
    Test.assertEqualMessage(log[0], 1000 + 10 * 1800, "the oldest ten were dropped");
    Test.assertEqualMessage(log[log.size() - 3], 1000 + (max + 9) * 1800, "the newest is last");
    BatteryLog.clear();
    return true;
}

(:test)
function testSamplerRecords(logger as Logger) as Boolean {
    BatteryLog.clear();
    var sampler = new BatterySampler();
    sampler.onTemporalEvent();   // Background.exit does nothing outside a background process
    Test.assertEqualMessage(BatteryLog.count(), 1, "one sample logged");
    var log = BatteryLog.samples();
    var now = Time.now().value();
    Test.assertMessage((log[0] - now).abs() < 5, "stamped with the current time");
    Test.assertMessage(log[1] >= 0 && log[1] <= 100, "a percentage: " + log[1]);
    logger.debug("sample " + log);
    BatteryLog.clear();
    return true;
}

(:test)
function testChargeLearning(logger as Logger) as Boolean {
    var bands = BatteryCharge.blank();
    Test.assertMessage(BatteryCharge.secondsTo(bands, 20.0, 100.0) == null, "nothing learnt, no estimate");
    Test.assertMessage(BatteryCharge.perHour(bands, 20.0) == null, "nor a speed");

    // 20 % to 30 % in ten minutes: 60 s a percent in that band, and every
    // other band borrows it
    bands = BatteryCharge.learn(bands, 20.0, 30.0, 600);
    Test.assertEqualMessage(bands[2], 60.0, "the band charged through");
    Test.assertEqualMessage(bands[1], 0.0, "the band below is untouched");
    Test.assertEqualMessage(bands[3], 0.0, "the band above is untouched");
    Test.assertMessage(BatteryCharge.secondsTo(bands, 25.0, 100.0) == 75 * 60, "75 % at the one known speed");
    Test.assertMessage(BatteryCharge.perHour(bands, 64.0) == 60.0, "60 % an hour");
    Test.assertMessage(BatteryCharge.secondsTo(bands, 100.0, 100.0) == 0, "full already");

    // The top band is slower: the estimate uses each band's own speed, and
    // the bands between take the nearer one's
    bands = BatteryCharge.learn(bands, 90.0, 100.0, 1800);
    Test.assertEqualMessage(bands[9], 180.0, "the last tenth");
    Test.assertMessage(BatteryCharge.secondsTo(bands, 85.0, 100.0) == 5 * 180 + 10 * 180, "85 % borrows from the band above");
    Test.assertMessage(BatteryCharge.secondsTo(bands, 35.0, 40.0) == 5 * 60, "35 % borrows from the band below");

    // A pair across two bands is shared between them, and a band seen again
    // moves part of the way: 5 % of each at 120 s a percent
    bands = BatteryCharge.learn(BatteryCharge.learn(BatteryCharge.blank(), 20.0, 40.0, 1200), 25.0, 35.0, 1200);
    Test.assertEqualMessage(bands[2], 60.0 + 60.0 * BatteryCharge.WEIGHT * 0.5, "half a band moves it a quarter of the way");
    Test.assertEqualMessage(bands[3], bands[2], "both bands alike");

    // Nonsense teaches nothing: a fall, no time, a clock change
    var before = bands[2];
    bands = BatteryCharge.learn(bands, 28.0, 22.0, 600);
    bands = BatteryCharge.learn(bands, 22.0, 28.0, 0);
    bands = BatteryCharge.learn(bands, 22.0, 28.0, 3);
    Test.assertEqualMessage(bands[2], before, "unchanged");
    return true;
}

(:test)
function testChargeObserved(logger as Logger) as Boolean {
    BatteryCharge.clear();
    var t = 1000000;
    BatteryCharge.observe(t, 40.0, true);
    Test.assertMessage(BatteryCharge.secondsTo(BatteryCharge.profile(), 40.0, 100.0) == null, "one reading is not a speed");
    BatteryCharge.observe(t + 30, 40.4, true);     // too small a gain: keep measuring from the first
    BatteryCharge.observe(t + 120, 42.0, true);    // 2 % in 120 s
    var bands = BatteryCharge.profile();
    Test.assertEqualMessage(bands[4], 60.0, "60 s a percent from the first reading to the third");
    BatteryCharge.observe(t + 3600, 80.0, true);   // too long a gap: not measured across
    Test.assertEqualMessage(BatteryCharge.profile()[7], 0.0, "nothing learnt across the gap");
    BatteryCharge.observe(t + 3900, 85.0, true);
    Test.assertEqualMessage(BatteryCharge.profile()[8], 60.0, "measuring again after it");
    BatteryCharge.observe(t + 4000, 85.0, false);  // unplugged
    BatteryCharge.observe(t + 4100, 90.0, true);   // and back: a new start
    Test.assertEqualMessage(BatteryCharge.profile()[8], 60.0, "nothing learnt across the unplugging");

    // On the charger the summary counts down to full
    var s = BatteryModel.summarize([] as Array<Number>, t, 85);
    BatteryModel.plugIn(s, t, 85.0, true, BatteryCharge.profile());
    Test.assertMessage(s.charging && !s.full, "charging");
    Test.assertMessage(s.toFull == 15 * 60, "15 % at 60 s each");
    Test.assertMessage(s.fullAt == t + 15 * 60, "and when");
    Test.assertEqualMessage(BatteryText.headline(s), "15m to full", "the headline");
    Test.assertEqualMessage(BatteryText.title(s, "BATTERY"), "CHARGING 85%", "the title");
    Test.assertEqualMessage(BatteryText.speedLine(s), "+60% an hour", "the speed");
    s = BatteryModel.summarize([] as Array<Number>, t, 100);
    BatteryModel.plugIn(s, t, 100.0, true, BatteryCharge.profile());
    Test.assertMessage(s.full && s.toFull == null, "full");
    Test.assertEqualMessage(BatteryText.headline(s), "Full", "the headline when full");
    Test.assertEqualMessage(BatteryText.speedLine(s), "", "a full battery gains nothing");
    s = BatteryModel.summarize([] as Array<Number>, t, 85);
    BatteryModel.plugIn(s, t, 85.0, true, BatteryCharge.blank());
    Test.assertEqualMessage(BatteryText.headline(s), "Charging", "no speed yet");
    BatteryModel.plugIn(s, t, 85.0, false, BatteryCharge.profile());
    Test.assertEqualMessage(BatteryText.title(s, "BATTERY"), "BATTERY", "off the charger");

    BatteryCharge.observe(t + 5000, 90.0, false);  // back to the half-hourly samples
    BatteryCharge.clear();
    return true;
}

(:test)
function testGlanceAndAppDraw(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var screen = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();
    var glanceDc = (Graphics.createBufferedBitmap({:width => (w * 0.77).toNumber(), :height => (h * 0.29).toNumber()}).get() as Graphics.BufferedBitmap).getDc();

    // With no history, then with a week of it
    BatteryLog.clear();
    var glance = new BatteryGlance();
    glance.onLayout(glanceDc);
    glance.onShow();
    glance.onUpdate(glanceDc);
    var view = new BatteryView();
    view.onLayout(screen);
    view.onShow();
    view.onUpdate(screen);

    var now = Time.now().value();
    Storage.setValue(BatteryLog.KEY, BatteryTestData.syntheticLog(now, 11) as Array<Storage.ValueType>);
    glance.onShow();
    glance.onUpdate(glanceDc);
    view.onShow();
    view.onUpdate(screen);
    new BatteryDelegate(view).onSelect();
    view.onUpdate(screen);
    Test.assertEqualMessage(BatteryLog.count(), BatteryTestData.syntheticLog(now, 11).size() / 3 + 1, "select logged a sample");

    // On the charger: timing it, counting down, full; with and without a pace
    var logs = [BatteryTestData.syntheticLog(now, 11), [] as Array<Number>];
    var levels = [64.0, 64.0, 100.0];
    var speeds = [BatteryCharge.blank(), BatteryCharge.learn(BatteryCharge.blank(), 0.0, 100.0, 5400), BatteryCharge.blank()];
    for (var i = 0; i < logs.size(); i++) {
        for (var j = 0; j < levels.size(); j++) {
            var s = BatteryModel.summarize(logs[i], now, levels[j].toNumber());
            BatteryModel.plugIn(s, now, levels[j], true, speeds[j]);
            glance.show(s);
            glance.onUpdate(glanceDc);
            view.show(s);
            view.onUpdate(screen);
        }
    }
    view.onHide();

    var stats = System.getSystemStats();
    logger.debug("memory: " + stats.usedMemory + " of " + stats.totalMemory + " bytes used");
    BatteryLog.clear();
    return true;
}

// The first day's line has a shorter one for a narrow glance, and it fits
// the narrowest row there is (two thirds of the screen)
(:test)
function testShortLine(logger as Logger) as Boolean {
    var w = System.getDeviceSettings().screenWidth;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => w}).get() as Graphics.BufferedBitmap).getDc();
    var s = new BatterySummary();
    Test.assertMessage(dc.getTextWidthInPixels(BatteryText.shortLine(s), Graphics.FONT_XTINY) <= w * 0.67, "first day");
    s.chargeBy = new Time.Moment(Time.now().value());
    Test.assertEqualMessage("charge " + BatteryText.shortLine(s), BatteryText.chargeLine(s), "the date without its verb");
    s.charging = true;
    Test.assertEqualMessage(BatteryText.shortLine(s), BatteryText.chargeLine(s), "so is the charge");
    return true;
}

// The watch's days as the background logs them: every half hour off the
// charger, every five minutes on it, so a charge is first seen at the next
// reading and its end five minutes after it. `charges` a day of `minutes`
// each, spread over fifteen waking hours, for `days` days up to `now`. Each
// reading goes to BatteryLog.record and to the list returned, which keeps
// them all.
(:test)
class BatteryTestDays {
    static function live(now as Number, days as Number, charges as Number, minutes as Number) as Array<Number> {
        var all = [] as Array<Number>;
        var start = now - days * 86400;
        var next = start;
        var level = 80.0;
        for (var t = start; t <= now; t += 300) {
            var ofDay = t % 86400;
            var charging = false;
            for (var c = 0; c < charges; c++) {
                var from = 7 * 3600 + c * (15 * 3600 / charges);
                if (ofDay >= from && ofDay < from + minutes * 60) {
                    charging = true;
                }
            }
            if (charging) {
                level = (level + 0.5 < 99.0) ? level + 0.5 : 99.0;   // short of full, so read every five minutes throughout
            } else {
                level = (level - 0.05 > 5.0) ? level - 0.05 : 80.0;
            }
            if (t >= next) {
                var whole = level.toNumber();
                BatteryLog.record(t, whole, charging);
                all.addAll([t, whole, charging ? 1 : 0]);
                next = t + ((charging && level < BatteryCharge.FULL) ? BatteryCharge.FAST_MINUTES : BatteryLog.SAMPLE_MINUTES) * 60;
            }
        }
        return all;
    }

    // The readings in `log` off the charger from `since` on
    static function off(log as Array<Number>, since as Number) as Number {
        var n = 0;
        for (var k = 0; k < log.size(); k += 3) {
            if (log[k] >= since && log[k + 2] != BatteryLog.ON) {
                n++;
            }
        }
        return n;
    }
}

// However often the watch charges, the log keeps the week: the charger's
// five-minute readings thin to one a half hour and the latest, a full log
// gives up readings on the charger before any the week needs, and the week
// comes out as it would from every reading
(:test)
function testLogKeepsTheWeek(logger as Logger) as Boolean {
    var now = Time.now().value();
    var week = BatteryModel.dayStart(now) - 6 * 86400;
    var runs = [[1, 90], [2, 45], [3, 20], [8, 20], [12, 35], [16, 40], [20, 6]] as Array<[Number, Number]>;
    for (var r = 0; r < runs.size(); r++) {
        BatteryLog.clear();
        var all = BatteryTestDays.live(now, 10, runs[r][0], runs[r][1]);
        var log = BatteryLog.samples();
        var n = log.size() / 3;
        logger.debug(runs[r][0] + " charges a day of " + runs[r][1] + " min: " + all.size() / 3 + " readings, "
            + n + " kept, back " + ((now - log[0]) / 3600) + " h");
        Test.assertMessage(n <= BatteryLog.MAX_SAMPLES, "never more than MAX_SAMPLES: " + n);
        Test.assertMessage(log[0] <= week, "the log reaches the week's first midnight: " + (log[0] - week));
        Test.assertEqualMessage(BatteryTestDays.off(log, week - BatteryModel.GAP), BatteryTestDays.off(all, week - BatteryModel.GAP),
            "every reading off the charger in the week is kept");
        var kept = BatteryModel.summarize(log, now, 50);
        var every = BatteryModel.summarize(all, now, 50);
        for (var i = 0; i < BatteryModel.DAYS; i++) {
            Test.assertEqualMessage("" + kept.drains[i], "" + every.drains[i], "day " + i + "'s drain");
        }
        Test.assertEqualMessage("" + kept.pace, "" + every.pace, "the pace");
        for (var k = 2; k < n; k++) {
            if (log[k * 3 + 2] == 1 && log[(k - 1) * 3 + 2] == 1 && log[(k - 2) * 3 + 2] == 1) {
                Test.assertMessage(log[k * 3] - log[(k - 2) * 3] > BatteryLog.SAMPLE_MINUTES * 60, "one a half hour on the charger, and the latest");
            }
        }
    }
    BatteryLog.clear();
    return true;
}

// A charge keeps its first reading, one a half hour and its latest, and
// readings taken by hand thin the same way; a full log whose oldest reading
// is still needed gives up one on the charger, from inside a charge first
(:test)
function testLogThinning(logger as Logger) as Boolean {
    BatteryLog.clear();
    var t = 1000000;
    BatteryLog.record(t, 50, false);
    for (var m = 5; m <= 60; m += 5) {
        BatteryLog.record(t + m * 60, 50 + m / 5, true);
    }
    var log = BatteryLog.samples();
    logger.debug("an hour on the charger: " + log);
    Test.assertEqualMessage(log.size() / 3, 4, "off, the first on the charger, half an hour on, the latest");
    Test.assertEqualMessage(log[3], t + 5 * 60, "the charge's first reading");
    Test.assertEqualMessage(log[6], t + 35 * 60, "half an hour on");
    Test.assertEqualMessage(log[9], t + 60 * 60, "the latest");
    Test.assertEqualMessage(log[10], 62, "and its level");
    BatteryLog.record(t + 65 * 60, 62, false);
    BatteryLog.record(t + 66 * 60, 62, false);   // by hand
    BatteryLog.record(t + 67 * 60, 61, false);   // and again: the one before goes
    BatteryLog.record(t + 95 * 60, 61, false);   // the next half-hourly one: the second by hand goes too
    BatteryLog.record(t + 125 * 60, 60, false);
    log = BatteryLog.samples();
    logger.debug("and off it: " + log);
    Test.assertEqualMessage(log.size() / 3, 7, "the half-hourly readings off the charger stay");
    Test.assertEqualMessage(log[4 * 3], t + 65 * 60, "the first off the charger");
    Test.assertEqualMessage(log[5 * 3], t + 95 * 60, "half an hour later");

    var spare = [1, 50, 0, 2, 51, 1, 3, 52, 0, 4, 53, 1, 5, 54, 1, 6, 55, 1, 7, 54, 0] as Array<Number>;
    Test.assertEqualMessage(BatteryLog.spare(spare), 4, "inside a charge first");
    spare[4 * 3 + 2] = 0;
    Test.assertEqualMessage(BatteryLog.spare(spare), 1, "else the oldest on the charger");
    Test.assertEqualMessage(BatteryLog.spare([1, 50, 0, 2, 49, 0] as Array<Number>), 0, "else the oldest");
    Test.assertEqualMessage(BatteryLog.spare([1, 50, 0, 2, 49, 0, 3, 50, 1] as Array<Number>), 0, "never the newest");

    // A full log of the last few days, every 20 minutes: a charge of one
    // reading at 10, one of three at 20 to 22
    var max = BatteryLog.MAX_SAMPLES;
    var full = [] as Array<Number>;
    for (var i = 0; i < max; i++) {
        var on = (i == 10 || (i >= 20 && i <= 22));
        full.addAll([t + i * 1200, (i == 11) ? 80 : 90 - i / 10, on ? BatteryLog.ON : BatteryLog.OFF]);
    }
    Storage.setValue(BatteryLog.KEY, full as Array<Storage.ValueType>);
    BatteryLog.record(t + max * 1200, 50, false);
    log = BatteryLog.samples();
    Test.assertEqualMessage(log.size() / 3, max, "still full");
    Test.assertEqualMessage(log[0], t, "the oldest is still needed, and stays");
    Test.assertEqualMessage(log[20 * 3], t + 20 * 1200, "the charge of three keeps its first");
    Test.assertEqualMessage(log[21 * 3], t + 22 * 1200, "and its last: the one inside it went");
    BatteryLog.record(t + (max + 1) * 1200, 50, false);
    log = BatteryLog.samples();
    Test.assertEqualMessage(log[10 * 3], t + 11 * 1200, "then the charge of one");
    Test.assertEqualMessage(log[10 * 3 + 2], BatteryLog.AFTER, "and the reading after it says a charge was there");
    // the week as every reading tells it
    var before = BatteryModel.summarize(full.addAll([t + max * 1200, 50, 0, t + (max + 1) * 1200, 50, 0]), t + max * 1200, 50);
    var after = BatteryModel.summarize(log, t + max * 1200, 50);
    logger.debug("drains " + before.drains + " and " + after.drains);
    for (var i = 0; i < BatteryModel.DAYS; i++) {
        Test.assertEqualMessage("" + after.drains[i], "" + before.drains[i], "no drain measured across the charge that went, day " + i);
    }
    BatteryLog.clear();
    return true;
}

// Every line of words fits the round screen and the glance row, in every
// state, the long times to full among them
(:test)
function testWordsFit(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var screen = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();
    // the glance rows: the 454 px watches' share of the screen, and the narrowest (the fenix 7S, 151 x 63 of 240)
    var rows = [
        (Graphics.createBufferedBitmap({:width => (w * 0.77).toNumber(), :height => (h * 0.29).toNumber()}).get() as Graphics.BufferedBitmap).getDc(),
        (Graphics.createBufferedBitmap({:width => (w * 0.63).toNumber(), :height => (h * 0.26).toNumber()}).get() as Graphics.BufferedBitmap).getDc()
    ] as Array<Dc>;
    var view = new BatteryView();
    view.onLayout(screen);
    var glance = new BatteryGlance();
    var now = Time.now().value();
    var week = BatteryTestData.syntheticLog(now, 11);
    var none = [] as Array<Number>;
    var fast = BatteryCharge.learn(BatteryCharge.blank(), 0.0, 100.0, 5400);
    // off the charger, the first day; on it 59 min, 1h 07m, 1h 20m, 5h 20m and 4d 4h from full; full; timing it
    var states = [
        [week, 46.0, false, fast], [none, 88.0, false, fast],
        [week, 35.0, true, fast], [week, 26.0, true, fast], [week, 11.0, true, fast],
        [week, 11.0, true, BatteryCharge.learn(BatteryCharge.blank(), 0.0, 100.0, 6 * 3600)],
        [week, 0.0, true, BatteryCharge.learn(BatteryCharge.blank(), 0.0, 100.0, 100 * 3600)],
        [week, 100.0, true, fast], [none, 23.0, true, BatteryCharge.blank()], [none, 64.0, true, fast]
    ] as Array<[Array<Number>, Float, Boolean, Array<Float>]>;
    for (var i = 0; i < states.size(); i++) {
        var st = states[i];
        var s = BatteryModel.summarize(st[0], now, st[1].toNumber());
        BatteryModel.plugIn(s, now, st[1], st[2], st[3]);
        view.show(s);
        var lines = view.rows(screen, s);
        for (var j = 0; j < lines.size(); j++) {
            var line = lines[j];
            var width = screen.getTextWidthInPixels(line[3], line[1]);
            var room = view.room(screen, line[0], line[1]);
            logger.debug("FIT " + w + " " + line[3] + " " + width + " of " + room);
            // the heavy day's line (off the charger, last) keeps its own rule, a share of the screen
            if (s.charging || j < lines.size() - 1) {
                Test.assertMessage(width <= room, line[3] + " fits the screen: " + width + " of " + room);
            }
            Test.assertMessage(!s.full || line[3].find("an hour") == null, "no speed when full");
        }
        for (var g = 0; g < rows.size(); g++) {
            var dc = rows[g];
            glance.onLayout(dc);
            var row = glance.layout(dc, s);
            var texts = [row[0], row[2], row[4]] as Array<String>;
            var fonts = [row[1], row[3], row[5]] as Array<FontType>;
            for (var k = 0; k < 3; k++) {
                var width = dc.getTextWidthInPixels(texts[k], fonts[k]);
                logger.debug("FIT glance " + dc.getWidth() + " " + texts[k] + " " + width);
                Test.assertMessage(width <= dc.getWidth(), texts[k] + " fits the glance row: " + width + " of " + dc.getWidth());
            }
        }
    }
    return true;
}
