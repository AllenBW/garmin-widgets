import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

// Draws the Field face into an off-screen bitmap in every ring, footer and
// slot configuration, awake and in always-on mode, so a runtime error in any
// branch fails the test instead of waiting for that mode on the wrist. Also
// prints the memory the app uses against the device's budget.

(:test)
function testFieldDrawsEveryMode(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var ref = Graphics.createBufferedBitmap({:width => w, :height => h});
    var bitmap = ref.get();
    Test.assertMessage(bitmap instanceof Graphics.BufferedBitmap, "off-screen bitmap allocated");
    var dc = (bitmap as Graphics.BufferedBitmap).getDc();
    Test.assertEqualMessage(dc.getWidth(), w, "bitmap is screen-sized");

    var view = new FieldView();
    view.onLayout(dc);
    Lib.Config.changedOnPhone();             // the settings below are the phone's, changed last

    var rings = [3, 0, 1, 2];
    var footers = [0, 1, 2];
    for (var r = 0; r < rings.size(); r++) {
        for (var f = 0; f < footers.size(); f++) {
            Application.Properties.setValue("Ring", rings[r]);
            Application.Properties.setValue("Footer", footers[f]);
            view.reloadSettings();
            view.onUpdate(dc);
            view.onEnterSleep();
            view.onUpdate(dc);
            view.onExitSleep();
        }
    }
    for (var kind = Slots.HEART_RATE; kind <= Slots.HIGH_LOW; kind++) {
        // words over every reading but the sun's, which has its icon instead
        Test.assertMessage((Slots.label(kind).length() > 0) == (Slots.sunIcon(kind) == 0), "slot " + kind + " has a label or the sun");
        Application.Properties.setValue("Slot2", kind);
        view.reloadSettings();
        view.onUpdate(dc);
        logger.debug(Slots.label(kind) + " = " + Slots.value(kind));
    }
    Application.Properties.setValue("Signals", false);
    view.reloadSettings();
    view.onUpdate(dc);

    // Back to the defaults, then check the press targets
    Application.Properties.setValue("Ring", 3);
    Application.Properties.setValue("Footer", 0);
    Application.Properties.setValue("Signals", true);
    Application.Properties.setValue("Slot2", Slots.STEPS);
    view.reloadSettings();
    view.onUpdate(dc);
    var middle = view.slotAt(w / 2, (h * 0.695).toNumber());
    Test.assertMessage(middle != null && middle == Slots.STEPS, "middle slot");
    var left = view.slotAt((w * 0.24).toNumber(), (h * 0.695).toNumber());
    Test.assertMessage(left != null && left == Slots.HEART_RATE, "left slot");
    Test.assertMessage(view.slotAt(w / 2, h / 2) == null, "the time is not a slot");
    Test.assertMessage(view.timeAt(w / 2, (h * 0.45).toNumber()), "a hold on the time: the looks");

    // Each look, the hold stepping from one to the next
    Application.Storage.deleteValue(Lib.Look.KEY);
    for (var m = 0; m < Lib.Look.MODES; m++) {
        Test.assertEqualMessage(Lib.Look.next(), Lib.Look.ORDER[(m + 1) % Lib.Look.MODES], "the next look");
        view.reloadSettings();
        view.onUpdate(dc);
    }
    Application.Storage.deleteValue(Lib.Look.KEY);
    Application.Storage.deleteValue(Lib.Whose.SOURCE);
    view.reloadSettings();
    Test.assertMessage(view.slotAt(w / 2, (h * 0.9).toNumber()) == null, "the footer is not a slot");

    var stats = System.getSystemStats();
    logger.debug("memory: " + stats.usedMemory + " of " + stats.totalMemory + " bytes used, " + stats.freeMemory + " free");
    return true;
}

(:test)
function testMoonDrawsEveryPhase(logger as Logger) as Boolean {
    var ref = Graphics.createBufferedBitmap({:width => 40, :height => 40});
    var dc = (ref.get() as Graphics.BufferedBitmap).getDc();
    var phases = [0.0, 0.05, 0.25, 0.45, 0.5, 0.55, 0.75, 0.95];
    for (var i = 0; i < phases.size(); i++) {
        Lib.Moon.draw(dc, 20, 20, 10, phases[i], 0x8A8A8A, 0x5A5A5A);
    }
    return true;
}

// The day's sun is the watch's own two complications and nothing else:
// two entries, each a second of the day or null where the watch has none
(:test)
function testSunTimesAreTheWatchsOwn(logger as Logger) as Boolean {
    var times = Slots.sunTimes();
    Test.assertEqualMessage(times.size(), 2, "sunrise and sunset");
    for (var i = 0; i < 2; i++) {
        var at = times[i];
        Test.assertMessage(at == null || (at >= 0 && at < 86400), "a second of the day, or none");
        var clock = System.getClockTime();
        Test.assertEqualMessage(Slots.sunTime(i), Slots.sunText(at, clock.hour * 3600 + clock.min * 60), "the count is to the same reading");
    }
    return true;
}

(:test)
function testWeatherText(logger as Logger) as Boolean {
    Test.assertEqualMessage(WeatherText.describe(Toybox.Weather.CONDITION_CLEAR), "Clear", "clear");
    Test.assertEqualMessage(WeatherText.describe(Toybox.Weather.CONDITION_PARTLY_CLOUDY), "Partly cloudy", "partly cloudy");
    Test.assertEqualMessage(WeatherText.describe(Toybox.Weather.CONDITION_THUNDERSTORMS), "Storm", "storm");
    Test.assertEqualMessage(WeatherText.describe(null), "", "unknown");
    return true;
}

// A hold moves the phone's Look with it, so choosing on the phone the look
// a hold moved away from is taken up, and a change to another setting
// leaves the held look be (Lib.Look, 2026-11-27)
(:test)
function testLookRepick(logger as Logger) as Boolean {
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.DAILY);
    Lib.Look.changedOnPhone();
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.DAILY, "the phone's look");
    Lib.Look.next();
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "a hold steps on");
    Lib.Look.changedOnPhone();
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "another setting changed: the held look stays");
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.DAILY);
    Lib.Look.changedOnPhone();
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.DAILY, "Daily chosen again on the phone is taken");
    Application.Storage.deleteValue(Lib.Look.KEY);
    Application.Storage.deleteValue(Lib.Look.SEEN);
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    return true;
}

// Lib.Timing: a start is timed until it settles, and a wake times again
(:test)
function testTimingLog(logger as Logger) as Boolean {
    var log = new Lib.Timing.Log("Field test");
    Test.assertMessage(log.timing(), "a start is timed");
    log.part = 5;
    log.frame(System.getTimer(), false);
    Test.assertMessage(log.timing(), "still timed until settled");
    Test.assertEqualMessage(log.part, 0, "the part is counted afresh each frame");
    log.frame(System.getTimer(), true);
    Test.assertMessage(!log.timing(), "settled");
    log.frame(System.getTimer(), true);
    Test.assertMessage(!log.timing(), "a settled log stays quiet");
    log.wake();
    Test.assertMessage(log.timing(), "a wake is timed");
    return true;
}

// Lib.Timing: standby frames are counted while the watch sleeps and
// their line comes once the next wake has settled
(:test)
function testTimingStandby(logger as Logger) as Boolean {
    var log = new Lib.Timing.Log("Field test");
    log.frame(System.getTimer(), true);
    log.standby(System.getTimer());
    log.standby(System.getTimer());
    Test.assertEqualMessage(log.asleep(), 2, "two standby frames wait for their line");
    log.wake();
    log.frame(System.getTimer(), false);
    Test.assertEqualMessage(log.asleep(), 2, "they wait until the wake has settled");
    log.frame(System.getTimer(), true);
    Test.assertEqualMessage(log.asleep(), 0, "then the line is written and the count starts again");
    return true;
}

// Lib.Timing: a start's lines are written at once; a wake's are kept, so
// that no frame of the wake waits for the log, and written a second after
// it has settled
(:test)
function testTimingWakeLinesKept(logger as Logger) as Boolean {
    var log = new Lib.Timing.Log("Field test");
    log.frame(System.getTimer(), true);
    Test.assertEqualMessage(log.kept(), 0, "a start's lines are written as they come");
    log.wake();
    log.frame(System.getTimer(), false);
    log.frame(System.getTimer(), true);
    Test.assertEqualMessage(log.kept(), 2, "a wake's first frame and its settling wait");
    log.frame(System.getTimer(), true);
    Test.assertEqualMessage(log.kept(), 2, "and are not written in the frame after");

    var lines = new Lib.Timing.Lines();
    lines.keep("Field test: a kept line");
    lines.write("Field test", 5000);
    Test.assertEqualMessage(lines.waiting(), 1, "nothing is written while the wake is timed");
    lines.settled(5000);
    lines.write("Field test", 5999);
    Test.assertEqualMessage(lines.waiting(), 1, "nor within a second of its settling");
    lines.wake();
    lines.write("Field test", 7000);
    Test.assertEqualMessage(lines.waiting(), 1, "nor once the next wake has begun");
    lines.settled(7000);
    lines.write("Field test", 8000);
    Test.assertEqualMessage(lines.waiting(), 0, "a second after, they are written");
    for (var i = 0; i < 40; i++) {
        lines.keep("Field test: one of many");
    }
    Test.assertEqualMessage(lines.waiting(), lines.MOST, "no more are kept than MOST");
    return true;
}

// Lib.Device: the watch is asked for its settings once, however many
// readings want one, until forget() or its keep runs out
(:test)
function testDeviceSettingsKept(logger as Logger) as Boolean {
    Lib.Device.forget();
    var before = Lib.Device.asked;
    var first = Lib.Device.settings();
    var second = Lib.Device.settings();
    Test.assertEqualMessage(Lib.Device.asked, before + 1, "two readings, one ask");
    Test.assertMessage(first.screenWidth == second.screenWidth, "the same settings");
    Lib.Device.forget();
    Lib.Device.settings();
    Test.assertEqualMessage(Lib.Device.asked, before + 2, "asked again once forgotten");
    Lib.Device.last();
    Test.assertEqualMessage(Lib.Device.asked, before + 2, "the last known are had without asking");
    Lib.Device.forget();
    Lib.Device.last();
    Test.assertEqualMessage(Lib.Device.asked, before + 3, "and asked for when none is known");
    return true;
}

// A start and two updates of the face ask the watch for its settings once
// (four times and three an update before, at 27 ms each on the fenix 8)
(:test)
function testFieldAsksForSettingsOnce(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
    Lib.Device.forget();
    var before = Lib.Device.asked;
    var view = new FieldView();
    view.onLayout(dc);
    view.onUpdate(dc);
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Device.asked, before + 1, "one ask for a start and two updates");
    return true;
}

// The history and the forecast are read once a minute, not on every update
//: Body Battery, stress, the day's high and
// low, the footer's weather and the pressure history
(:test)
function testFieldReadsOnceAMinute(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
    Application.Properties.setValue("Slot1", Slots.BODY_BATTERY);
    Application.Properties.setValue("Slot2", Slots.STRESS);
    Application.Properties.setValue("Slot3", Slots.HIGH_LOW);
    Application.Properties.setValue("Footer", 1);
    var view = new FieldView();
    view.onLayout(dc);
    for (var tries = 0; tries < 2; tries++) {
        var minute = Toybox.Time.now().value() / 60;
        view.reloadSettings();
        view.onUpdate(dc);
        var first = view.reads;
        view.onUpdate(dc);
        view.onExitSleep();
        view.onUpdate(dc);
        if (Toybox.Time.now().value() / 60 == minute) {
            Test.assertMessage(first >= 4, "the first update read the three slots and the weather: " + first);
            Test.assertEqualMessage(view.reads, first, "later updates in the minute, a wake among them, read nothing");
            break;
        }
    }
    Application.Properties.setValue("Slot1", Slots.HEART_RATE);
    Application.Properties.setValue("Slot2", Slots.STEPS);
    Application.Properties.setValue("Slot3", Slots.BODY_BATTERY);
    Application.Properties.setValue("Footer", 0);
    return true;
}

// A sun slot's count keeps inside its column whatever it says, its minutes
// named: under ten hours whole, of ten and more whole or its hours alone
(:test)
function testFieldSunCountInItsColumn(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
    var view = new FieldView();
    view.onLayout(dc);
    var room = (w * 0.225).toNumber();
    var counts = ["--", "1m", "59m", "1h00m", "4h44m", "9h59m", "10h00m", "10h07m", "20h48m", "24h00m"] as Array<String>;
    var wide = "";
    for (var i = 0; i < counts.size(); i++) {
        var fit = view.countFit(dc, counts[i], w);
        var px = dc.getTextWidthInPixels(fit[1], fit[0]);
        Test.assertMessage(px <= room, counts[i] + " is " + px + " px wide as " + fit[1] + " in a column of " + room);
        if (counts[i].length() < 6) {
            Test.assertEqualMessage(fit[1], counts[i], "under ten hours the count is whole");
        } else {
            Test.assertMessage(fit[1].equals(counts[i]) || fit[1].equals(counts[i].substring(0, 3)), "whole or its hours alone: " + fit[1]);
        }
        wide += fit[1] + " " + px + " (" + dc.getFontHeight(fit[0]) + " high)  ";
    }
    logger.debug("the counts in a column of " + room + " px: " + wide);
    return true;
}

// The sunrise and sunset slots take the minute's times the dial keeps, not
// the sun's times asked again on every update
(:test)
function testFieldSunSlotsOnceAMinute(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
    Application.Properties.setValue("Slot1", Slots.SUNRISE);
    Application.Properties.setValue("Slot2", Slots.SUNSET);
    Application.Properties.setValue("Slot3", Slots.STEPS);
    var view = new FieldView();
    view.onLayout(dc);
    for (var tries = 0; tries < 2; tries++) {
        var minute = Toybox.Time.now().value() / 60;
        view.reloadSettings();
        view.onUpdate(dc);
        var first = view.reads;
        view.onUpdate(dc);
        view.onExitSleep();
        view.onUpdate(dc);
        if (Toybox.Time.now().value() / 60 == minute) {
            Test.assertMessage(first >= 2, "the first update read the sunrise and the sunset: " + first);
            Test.assertEqualMessage(view.reads, first, "later updates in the minute, a wake among them, read nothing");
            break;
        }
    }
    Application.Properties.setValue("Slot1", Slots.HEART_RATE);
    Application.Properties.setValue("Slot2", Slots.STEPS);
    Application.Properties.setValue("Slot3", Slots.BODY_BATTERY);
    return true;
}
