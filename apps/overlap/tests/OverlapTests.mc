import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

// Run No Evil tests for Overlap: scripts/test.sh overlap [device]. The Lib
// modules it shares (Slots, Config, Ink) are tested with Vessel.

(:test)
function testOverlapDrawsEveryMode(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();

    var view = new OverlapView();
    view.onLayout(dc);

    // Whatever the simulator provides
    var started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("awake: " + (System.getTimer() - started) + " ms");

    // Nothing yet; long values with units; labels; a one-digit hour; night
    var empty = [["--", "", null, null, 0], ["--", "", null, null, 0]] as Array<Lib.Slots.Reading>;
    view.setState("00", "00", empty, 0, false, false);
    view.onUpdate(dc);
    var wide = [["5280", "FT", null, null, 0], ["1013", "HPA", null, null, 0]] as Array<Lib.Slots.Reading>;
    view.setState("23", "59", wide, 2, false, false);
    view.onUpdate(dc);
    var odd = [["112", "", 0.45, "GLU", 0], ["Mostly", "", null, "?", 0]] as Array<Lib.Slots.Reading>;
    view.setState("8", "05", odd, 1, true, false);
    view.onUpdate(dc);

    // Standby, then the bedside clock with and without an alarm
    view.setAwake(false);
    started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("standby: " + (System.getTimer() - started) + " ms");
    view.setState("23", "59", odd, 1, true, true);
    view.onUpdate(dc);
    view.setState("3", "10", wide, 0, false, true);
    view.onUpdate(dc);
    view.setAwake(true);
    view.onUpdate(dc);

    var stats = System.getSystemStats();
    logger.debug("memory: " + stats.usedMemory + " of " + stats.totalMemory + " bytes used");
    return true;
}

(:test)
function testOverlapTargets(logger as Logger) as Boolean {
    // The targets are laid out in the default look: a look another test left
    // (Lib.Look.next writes the phone's setting too, which the simulator
    // keeps between runs) moves the readings
    Application.Storage.deleteValue(Lib.Look.KEY);
    Application.Storage.deleteValue(Lib.Look.SEEN);
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();

    // The readings open their complications, the date the calendar, the time nothing
    var view = new OverlapView();
    view.onLayout(dc);
    var day = [["72", "", 0.32, null, 0], ["8412", "", 0.84, null, 0]] as Array<Lib.Slots.Reading>;
    view.setState("14", "38", day, 0, false, false);
    view.onUpdate(dc);
    Test.assertEqualMessage(view.slotAt((w * 0.25).toNumber(), (h * 0.855).toNumber()) as Number, 1, "the first reading");
    Test.assertEqualMessage(view.slotAt((w * 0.40).toNumber(), (h * 0.855).toNumber()) as Number, 2, "the second reading");
    Test.assertMessage(view.slotAt((w * 0.25).toNumber(), (h * 0.790).toNumber()) == null, "the date is no slot");
    Test.assertMessage(view.slotAt((w * 0.50).toNumber(), (h * 0.40).toNumber()) == null, "the time is no target");
    Test.assertMessage(view.timeAt((w * 0.50).toNumber(), (h * 0.40).toNumber()), "a hold on the time: the looks");
    var id = view.targetAt((w * 0.25).toNumber(), (h * 0.790).toNumber());
    Test.assertMessage(id != null && id.getType() == Complications.COMPLICATION_TYPE_CALENDAR_EVENTS, "the date opens the calendar");
    id = view.targetAt((w * 0.25).toNumber(), (h * 0.855).toNumber());
    Test.assertMessage(id != null && id.getType() == Complications.COMPLICATION_TYPE_SUNRISE, "the sun by default");

    // No targets in standby
    view.setAwake(false);
    view.onUpdate(dc);
    Test.assertMessage(view.slotAt((w * 0.25).toNumber(), (h * 0.855).toNumber()) == null, "no targets in standby");
    return true;
}

(:test)
function testOverlapPhoneSettings(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();

    // Changed in the phone app last: its reading wins
    Application.Properties.setValue("Reading1", Complications.COMPLICATION_TYPE_STRESS as Number);
    Application.Properties.setValue("Style", 2);
    Lib.Config.changedOnPhone();
    var view = new OverlapView();
    view.onLayout(dc);
    view.onUpdate(dc);
    var id = view.targetAt((w * 0.25).toNumber(), (h * 0.855).toNumber());
    var phone = id != null && id.getType() == Complications.COMPLICATION_TYPE_STRESS;
    var s = Lib.Config.read(3, [Complications.COMPLICATION_TYPE_SUNRISE, Complications.COMPLICATION_TYPE_CURRENT_WEATHER]
                                as Array<Complications.Type>);

    Application.Properties.setValue("Reading1", Complications.COMPLICATION_TYPE_SUNRISE as Number);
    Application.Properties.setValue("Style", 0);
    Application.Storage.deleteValue(Lib.Whose.SOURCE);
    Test.assertMessage(phone, "the phone app's first reading");
    Test.assertEqualMessage(s[0], 2, "the phone's typeface");
    Test.assertEqualMessage((s[3][1] as Complications.Id).getType(), Complications.COMPLICATION_TYPE_CURRENT_WEATHER, "the second at its default");
    return true;
}

// Every look draws, awake and in standby, the look's name over the date
(:test)
function testOverlapLooks(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get()
              as Graphics.BufferedBitmap).getDc();
    var view = new OverlapView();
    view.onLayout(dc);
    Application.Storage.setValue(Lib.Look.KEY, Lib.Look.LOW);
    for (var m = 0; m < Lib.Look.MODES; m++) {
        Test.assertEqualMessage(Lib.Look.next(), Lib.Look.ORDER[(Lib.Look.ORDER.indexOf(Lib.Look.LOW) + m + 1) % Lib.Look.MODES], "the next look");
        view.reloadSettings();
        view.onUpdate(dc);
        view.setAwake(false);
        view.onUpdate(dc);
        view.setAwake(true);
    }
    Application.Storage.deleteValue(Lib.Look.KEY);         // the look back as it was, here and on the phone
    Application.Storage.deleteValue(Lib.Look.SEEN);
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    return true;
}

// Lib.WatchMenu: the settings on the watch are the phone app's list, the
// look first, and a choice there writes the same property, winning over the
// editor; the bedside clock a switch
(:test)
function testOverlapWatchMenu(logger as Logger) as Boolean {
    var entries = Choices.entries();
    Test.assertEqualMessage(entries.size(), 6 + 2, "the look, the typeface, two colours, 2 readings, steps or distance and the bedside clock");
    Test.assertMessage(entries[0][1] == null, "the look first");
    for (var i = 0; i < entries.size(); i++) {
        Test.assertEqualMessage(entries[i][2].size(), entries[i][3].size(), "a label for every choice");
    }
    Test.assertEqualMessage(entries[2][3].size(), Lib.Config.ACCENTS.size(), "every accent offered");
    Test.assertEqualMessage(entries[3][3].size(), Lib.Config.DATA.size(), "every data colour");
    var look = Application.Storage.getValue(Lib.Look.KEY);
    var phone = Application.Properties.getValue(Lib.Look.KEY);    // a look chosen in the menu moves the phone's Look too: put it back
    var seen = Application.Storage.getValue(Lib.Look.SEEN);
    var source = Application.Storage.getValue(Lib.Whose.SOURCE);
    Lib.WatchMenu.choose(entries[2], 5);
    Test.assertEqualMessage(Lib.WatchMenu.current(entries[2]), 5, "the choice is where the setting stands");
    Test.assertEqualMessage(Lib.WatchMenu.label(entries[2]), entries[2][2][5], "and its label shows");
    Test.assertMessage(Lib.Whose.phones(entries[2][1] as String), "a choice on the watch wins over the editor");
    Test.assertEqualMessage(Lib.Config.read(1, [] as Array<Complications.Type>)[1], Lib.Config.lift(Lib.Config.ACCENTS[5]), "and is the accent drawn");
    var reading = entries[4];
    Lib.WatchMenu.choose(reading, 4);
    Test.assertEqualMessage(Application.Properties.getValue("Reading1"), reading[3][4], "a reading written as the phone writes it");
    var bedside = entries[entries.size() - 1];
    Lib.WatchMenu.choose(bedside, 1);
    Test.assertEqualMessage(Application.Properties.getValue("Bedside"), false, "the switch off");
    Test.assertEqualMessage(Lib.WatchMenu.label(bedside), bedside[2][1], "and shown off");
    Lib.WatchMenu.choose(bedside, 0);
    Lib.WatchMenu.choose(entries[0], 4);              // the fifth look in the order: low light
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.LOW, "the look chosen as a hold chooses it");
    Test.assertEqualMessage(Application.Properties.getValue(Lib.Look.KEY), Lib.Look.LOW, "and the phone's setting with it");
    Test.assertMessage(Lib.Look.LOW.equals(Application.Storage.getValue(Lib.Look.SEEN)), "taken as seen");
    Application.Properties.setValue("Accent", 0);
    Application.Properties.setValue("Reading1", 13);
    if (look instanceof Number) {
        Application.Storage.setValue(Lib.Look.KEY, look);
    } else {
        Application.Storage.deleteValue(Lib.Look.KEY);
    }
    if (phone instanceof Number) {
        Application.Properties.setValue(Lib.Look.KEY, phone);
    }
    if (seen instanceof Number) {
        Application.Storage.setValue(Lib.Look.SEEN, seen);
    } else {
        Application.Storage.deleteValue(Lib.Look.SEEN);
    }
    if (source instanceof String) {
        Application.Storage.setValue(Lib.Whose.SOURCE, source);
    } else {
        Application.Storage.deleteValue(Lib.Whose.SOURCE);
    }
    return true;
}

// A count to the sun never sends the temperature away: under ten hours it is
// whole, its minutes named, a size down where the minutes are wide; of ten
// hours and more it is whole or its hours alone, for the whole hour, never
// its minutes unnamed. And the readings end inside their room whatever the
// count, in high visibility too, where the first reading stands alone and large
(:test)
function testOverlapLongCount(logger as Logger) as Boolean {
    Application.Storage.deleteValue(Lib.Look.KEY);
    Application.Storage.deleteValue(Lib.Look.SEEN);
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();
    var view = new OverlapView();
    view.onLayout(dc);
    // the room is what the minutes leave: the wide ones ("04", "24", "42" to "49") leave least
    var minutes = ["38", "04", "24", "42", "44", "46", "48", "49"] as Array<String>;
    var counts = ["4h44m", "9h00m", "10h00m", "20h48m"] as Array<String>;
    for (var look = 0; look < 2; look++) {
        if (look == 1) {
            Application.Storage.setValue(Lib.Look.KEY, Lib.Look.BRIGHT);
            Application.Properties.setValue(Lib.Look.KEY, Lib.Look.BRIGHT);
            view.reloadSettings();
        }
        for (var m = 0; m < minutes.size(); m++) {
            for (var i = 0; i < counts.size(); i++) {
                view.setState("14", minutes[m], [[counts[i], "", 0.62, null, -1], ["46°", "", 0.55, null, 0]] as Array<Lib.Slots.Reading>, 0, false, false);
                view.onUpdate(dc);
                var second = false;
                for (var x = 0.2; x < 0.6; x += 0.02) {
                    var slot = view.slotAt((w * x).toNumber(), (h * 0.855).toNumber());
                    second = second || (slot != null && slot == 2);
                }
                var at = counts[i] + " at :" + minutes[m] + ((look == 1) ? ", high visibility" : "");
                Test.assertMessage(second == (look == 0), "the temperature beside " + at);
                var ends = view.rowEnds();
                Test.assertMessage(ends[0] <= ends[1], at + ": the readings end at " + ends[0] + ", their room at " + ends[1]);
                var now = view.firstReading();
                if (i < 2) {
                    Test.assertEqualMessage(now, counts[i], "under ten hours the count is whole, at :" + minutes[m]);
                } else {
                    Test.assertMessage(now.equals(counts[i]) || now.equals(counts[i].substring(0, 3)), "whole or its hours alone: " + now);
                }
            }
        }
    }
    Application.Storage.deleteValue(Lib.Look.KEY);         // the look back as it was, here and on the phone
    Application.Storage.deleteValue(Lib.Look.SEEN);
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    view.reloadSettings();
    return true;
}

// The count keeps its form from one minute to the next, whatever the minutes'
// width; and it isn't cut to its hours for a reading that has no room even so
(:test)
function testOverlapCountKeepsItsForm(logger as Logger) as Boolean {
    Application.Storage.deleteValue(Lib.Look.KEY);
    Application.Storage.deleteValue(Lib.Look.SEEN);
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();
    var view = new OverlapView();
    view.onLayout(dc);
    var minutes = ["11", "38", "04", "24", "42", "44", "57", "00"] as Array<String>;
    var beside = ["9°", "46°", "102°", "11240", "111111111"] as Array<String>;
    for (var i = 0; i < beside.size(); i++) {
        var first = null as String?;
        for (var m = 0; m < minutes.size(); m++) {
            view.setState("14", minutes[m], [["12h38m", "", 0.62, null, -1], [beside[i], "", 0.55, null, 0]] as Array<Lib.Slots.Reading>, 0, false, false);
            view.onUpdate(dc);
            var now = view.firstReading();
            Test.assertMessage(now.equals("12h38m") || now.equals("12h"), "the count, whole or its hours: " + now);
            Test.assertMessage(first == null || now.equals(first), beside[i] + ": " + now + " at :" + minutes[m] + ", " + first + " before it");
            first = now;
        }
        logger.debug(beside[i] + ": " + first);
    }
    Test.assertEqualMessage(view.firstReading(), "12h38m", "whole where the reading beside it has no room either way");
    return true;
}
