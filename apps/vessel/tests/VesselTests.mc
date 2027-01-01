import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

// Run No Evil tests for Vessel and the Lib modules the three faces share
// (Slots, Config, Ink): scripts/test.sh vessel [device].

(:test)
function testSlotArithmetic(logger as Logger) as Boolean {
    Test.assertMessage(Lib.Slots.fraction(null, 100) == null, "no value");
    Test.assertMessage(Lib.Slots.fraction(50, null) == null, "no goal");
    Test.assertMessage(Lib.Slots.fraction(50, 0) == null, "a zero goal");
    Test.assertEqualMessage(Lib.Slots.fraction(2500, 10000) as Float, 0.25, "a quarter");
    Test.assertEqualMessage(Lib.Slots.fraction(12000, 10000) as Float, 1.0, "capped at the goal");
    Test.assertEqualMessage(Lib.Slots.fraction(-5, 100) as Float, 0.0, "never below none");
    Test.assertEqualMessage(Lib.Slots.between(15, 10, 20) as Float, 0.5, "half way between low and high");
    Test.assertMessage(Lib.Slots.between(15, 20, 10) == null, "a range upside down");
    Test.assertEqualMessage(Lib.Slots.between(25, 10, 20) as Float, 1.0, "over the high");
    Test.assertEqualMessage(Lib.Slots.text(null), "--", "nothing yet");
    Test.assertEqualMessage(Lib.Slots.text(112), "112", "a whole number");
    Test.assertEqualMessage(Lib.Slots.text(5.26), "5.3", "a fraction to one place");
    Test.assertEqualMessage(Lib.Slots.text(1013.4), "1013", "a big fraction whole");
    Test.assertEqualMessage(Lib.Slots.text("Mostly cloudy"), "Mostly", "long text cut to six");
    Test.assertEqualMessage(Lib.Slots.label("glucose") as String, "GLUC", "a label in four capitals");
    Test.assertMessage(Lib.Slots.label("") == null, "no label");
    return true;
}

(:test)
function testKinds(logger as Logger) as Boolean {
    Test.assertEqualMessage(Lib.Slots.kindOf(Complications.COMPLICATION_TYPE_HEART_RATE), Lib.Slots.HEART, "heart rate");
    Test.assertEqualMessage(Lib.Slots.kindOf(Complications.COMPLICATION_TYPE_CURRENT_WEATHER), Lib.Slots.TEMPERATURE, "weather shows the temperature");
    Test.assertEqualMessage(Lib.Slots.kindOf(Complications.COMPLICATION_TYPE_SUNSET), Lib.Slots.SUN, "sunset is the sun");
    Test.assertEqualMessage(Lib.Slots.kindOf(Complications.COMPLICATION_TYPE_VO2MAX_BIKE), Lib.Slots.VO2, "either VO2max");
    Test.assertEqualMessage(Lib.Slots.kindOf(Complications.COMPLICATION_TYPE_INVALID), Lib.Slots.OTHER, "another app's");
    Test.assertEqualMessage(Lib.Slots.kindOf(null), Lib.Slots.OTHER, "nothing");
    // Every kind reads without throwing, whatever the simulator has
    var types = [Complications.COMPLICATION_TYPE_HEART_RATE, Complications.COMPLICATION_TYPE_STEPS,
                 Complications.COMPLICATION_TYPE_BATTERY, Complications.COMPLICATION_TYPE_BODY_BATTERY,
                 Complications.COMPLICATION_TYPE_CURRENT_TEMPERATURE, Complications.COMPLICATION_TYPE_STRESS,
                 Complications.COMPLICATION_TYPE_CALORIES, Complications.COMPLICATION_TYPE_FLOORS_CLIMBED,
                 Complications.COMPLICATION_TYPE_INTENSITY_MINUTES, Complications.COMPLICATION_TYPE_ALTITUDE,
                 Complications.COMPLICATION_TYPE_PULSE_OX, Complications.COMPLICATION_TYPE_RESPIRATION_RATE,
                 Complications.COMPLICATION_TYPE_SUNRISE, Complications.COMPLICATION_TYPE_NOTIFICATION_COUNT,
                 Complications.COMPLICATION_TYPE_RECOVERY_TIME, Complications.COMPLICATION_TYPE_VO2MAX_RUN,
                 Complications.COMPLICATION_TYPE_SEA_LEVEL_PRESSURE,
                 Complications.COMPLICATION_TYPE_CALENDAR_EVENTS, Complications.COMPLICATION_TYPE_FORECAST_WEATHER_1DAY]
                as Array<Complications.Type>;
    // the sleep score is an API 6.0.2 value: the API 5 watches have no symbol for it
    if (Complications has :COMPLICATION_TYPE_SLEEP_SCORE) {
        types.add(Complications.COMPLICATION_TYPE_SLEEP_SCORE);
        Test.assertEqualMessage(Lib.Slots.kindOf(Complications.COMPLICATION_TYPE_SLEEP_SCORE), Lib.Slots.SLEEP, "sleep score where the watch has it");
    } else {
        logger.debug("no sleep score complication on this watch");
    }
    for (var i = 0; i < types.size(); i++) {
        var kind = Lib.Slots.kindOf(types[i]);
        var r = Lib.Slots.read(kind, new Complications.Id(types[i]));
        var bulbs = r[2];
        Test.assertMessage(r[0].length() > 0, "a value or dashes");
        Test.assertMessage(bulbs == null || (bulbs >= 0.0 && bulbs <= 1.0), "a fill in range");
        if (kind == Lib.Slots.PRESSURE && !r[0].equals("--")) {
            Test.assertMessage(r[1].equals("HPA") || r[1].equals("INHG"), "pressure in hPa or inHg, never raw pascals");
        }
        logger.debug(r[0] + r[1] + " " + Lib.Slots.word(kind, r, false) + " / " + Lib.Slots.word(kind, r, true));
        Test.assertMessage(Lib.Slots.word(kind, r, true).length() <= Lib.Slots.word(kind, r, false).length(), "a short word is no longer");
    }
    Test.assertEqualMessage(Lib.Slots.word(Lib.Slots.HEART, ["72", "", null, null, 0], false), "BPM", "heart rate's word");
    // the sun has no word, on any face: its icon says it (the owner, 2026-11-29)
    Test.assertEqualMessage(Lib.Slots.word(Lib.Slots.SUN, ["7:12", "", null, null, 1], false), "", "a sunrise: no word");
    Test.assertEqualMessage(Lib.Slots.word(Lib.Slots.SUN, ["19:22", "", null, null, -1], true), "", "a sunset: no word");
    Test.assertEqualMessage(Lib.Slots.word(Lib.Slots.BATTERY, ["81", "%", null, null, 0], true), "BATT", "the battery, short");
    Test.assertEqualMessage(Lib.Slots.word(Lib.Slots.ALTITUDE, ["5280", "FT", null, null, 0], false), "", "the unit says it");
    Test.assertEqualMessage(Lib.Slots.word(Lib.Slots.OTHER, ["112", "", null, "GLU", 0], true), "GLU", "another app's label");
    return true;
}

(:test)
function testBarometerAndWeather(logger as Logger) as Boolean {
    Test.assertEqualMessage(Lib.Slots.trend(null, null), 0, "no history, no trend");
    Test.assertEqualMessage(Lib.Slots.trend(150.0, 2.0), 1, "up 1.5 hPa standing still: rising");
    Test.assertEqualMessage(Lib.Slots.trend(-120.0, null), -1, "down 1.2 hPa: falling");
    Test.assertEqualMessage(Lib.Slots.trend(60.0, 0.0), 0, "under 1 hPa: steady");
    Test.assertEqualMessage(Lib.Slots.trend(-300.0, 25.0), 0, "a climb moves the pressure: no trend");
    var trend = Lib.Slots.pressureTrend();
    Test.assertMessage(trend >= -1 && trend <= 1, "the watch's own trend reads");
    // kept for ten minutes, then read again
    Lib.Slots.trendKept = 1;
    Lib.Slots.trendAt = System.getTimer();
    Test.assertEqualMessage(Lib.Slots.pressureTrend(), 1, "the trend is kept, not read again");
    Lib.Slots.trendAt = System.getTimer() - Lib.Slots.TREND_EVERY;
    Test.assertEqualMessage(Lib.Slots.pressureTrend(), Lib.Slots.readTrend(), "ten minutes on, it is read again");
    Lib.Slots.trendAt = null;
    var temp = new Complications.Id(Complications.COMPLICATION_TYPE_CURRENT_TEMPERATURE);
    Test.assertEqualMessage(Lib.Slots.opens(Lib.Slots.TEMPERATURE, temp).getType(), Complications.COMPLICATION_TYPE_CURRENT_WEATHER,
                            "a hold on the temperature opens the weather");
    var steps = new Complications.Id(Complications.COMPLICATION_TYPE_STEPS);
    Test.assertEqualMessage(Lib.Slots.opens(Lib.Slots.STEPS, steps).getType(), Complications.COMPLICATION_TYPE_STEPS, "the rest open their own");
    // the arrow every way, level and round a rim
    var dc = (Graphics.createBufferedBitmap({:width => 60, :height => 60}).get() as Graphics.BufferedBitmap).getDc();
    for (var way = -1; way <= 1; way++) {
        Lib.Icons.draw(dc, Lib.Slots.PRESSURE, 30.0, 30.0, 18.0, 0xFFFFFF, false, way, 80);
        Lib.Icons.trend(dc, 30.0, 30.0, 18.0, way, 0.0, 1.0, 1.0, 0.0);
    }
    // the sun at every size the faces draw it (12 px in Vessel's standby
    // on a 360 px watch to 27 px in the Terrain faces' line), both ways,
    // on whole and half pixels
    for (var s = 12; s <= 27; s++) {
        Lib.Icons.sun(dc, 30.0, 30.0, s.toFloat(), true);
        Lib.Icons.sun(dc, 30.5, 29.5, s.toFloat(), false);
        Lib.Icons.draw(dc, Lib.Slots.SUN, 30.0, 30.0, s.toFloat(), 0xFFB020, false, (s % 2 == 0) ? 1 : -1, 80);
    }
    return true;
}

(:test)
function testColorsAndInk(logger as Logger) as Boolean {
    Test.assertEqualMessage(Lib.Config.lift(0x000080), 0x9393FF, "navy lifted, still blue");
    Test.assertEqualMessage(Lib.Config.lift(0x000000), 0x939393, "black lifted to a grey that reads");
    Test.assertEqualMessage(Lib.Config.lift(0xFF0000), 0xFF6F6F, "pure red lifted to hold its own beside Bone");
    Test.assertEqualMessage(Lib.Config.lift(0xFF5A36), 0xFF5A36, "Flame left as it is");
    Test.assertEqualMessage(Lib.Config.lift(0xFFB020), 0xFFB020, "Amber left as it is");
    Test.assertEqualMessage(Lib.Config.scale(0xFFFFFF, 0.5), 0x7F7F7F, "half brightness");
    // Ink: a "1" in Roboto Condensed carries far more space on its right than a "0"
    var em = Lib.Ink.em(Lib.Ink.CONDENSED_BOLD, 100.0);
    Test.assertMessage(em > 135.0 && em < 140.0, "digits 100 px tall need an em of about 137 px");
    Test.assertMessage(Lib.Ink.right(Lib.Ink.CONDENSED_BOLD, "21", em) > 3 * Lib.Ink.right(Lib.Ink.CONDENSED_BOLD, "20", em),
                       "the 1's wide right bearing");
    Test.assertEqualMessage(Lib.Ink.left(Lib.Ink.CONDENSED_BOLD, "", em), 0.0, "no text, no bearing");
    Test.assertEqualMessage(Lib.Ink.height(Lib.Ink.BIONIC_BOLD, Lib.Ink.em(Lib.Ink.BIONIC_BOLD, 120.0)), 120.0,
                            "the height an em was made for");
    // Faces other watches lack: resolve gives a face this watch has, and the face itself where it has it
    for (var face = 0; face < Lib.Ink.NAMES.size(); face++) {
        var got = Lib.Ink.resolve(face);
        Test.assertMessage(got >= 0 && got < Lib.Ink.NAMES.size(), "a face index");
        if (Lib.Ink.present(face)) {
            Test.assertEqualMessage(got, face, Lib.Ink.NAMES[face] + " kept where the watch has it");
        } else {
            Test.assertMessage(Lib.Ink.present(got) || got == face, Lib.Ink.NAMES[face] + " stood in for by a face the watch has");
            logger.debug(Lib.Ink.NAMES[face] + " -> " + Lib.Ink.NAMES[got] + " on this watch");
        }
        var font = Lib.Ink.font(got, 100.0, Graphics.FONT_NUMBER_HOT);
        Test.assertMessage(font != Graphics.FONT_NUMBER_HOT || !Lib.Ink.present(got), "the resolved face makes a vector font");
    }
    Test.assertEqualMessage(Lib.Fmt.faces("RobotoCondensedBold")[0], "RobotoCondensedBold", "the face asked for comes first");
    Test.assertMessage(Lib.Fmt.faces("RobotoCondensedBold").size() > 1, "with what other watches have in its place after it");
    Test.assertEqualMessage(Lib.Fmt.faces("NoSuchFace").size(), 1, "an unknown face stands alone");
    return true;
}

(:test)
function testVesselDrawsEveryMode(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();

    var view = new VesselView();
    view.onLayout(dc);

    // Whatever the simulator provides
    var started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("awake: " + (System.getTimer() - started) + " ms");

    // Nothing yet; full and empty glasses; labels and long values; a one-digit hour; night
    var empty = [["--", "", null, null, 0], ["--", "", null, null, 0], ["--", "", null, null, 0]]
                as Array<Lib.Slots.Reading>;
    view.setState("00", "00", empty, 0, false, false);
    view.onUpdate(dc);
    var full = [["100", "", 1.0, null, 0], ["0", "", 0.0, null, 0], ["81", "%", 0.81, null, 0]]
               as Array<Lib.Slots.Reading>;
    view.setState("23", "59", full, 2, false, false);
    view.onUpdate(dc);
    var odd = [["112", "", 0.45, "GLU", 0], ["1013", "HPA", null, null, 0], ["Mostly", "", null, "?", 0]]
              as Array<Lib.Slots.Reading>;
    view.setState("8", "05", odd, 1, true, false);
    view.onUpdate(dc);
    // the foot's sun (the third reading by default): a rising or a setting sun before the time, no word
    var dawn = [["46°", "", 0.55, null, 0], ["72", "", 0.32, null, 0], ["7:12", "", 0.10, null, 1]] as Array<Lib.Slots.Reading>;
    view.setState("6", "40", dawn, 0, true, false);
    view.onUpdate(dc);
    var dusk = [["46°", "", 0.55, null, 0], ["72", "", 0.32, null, 0], ["19:22", "", 0.62, null, -1]] as Array<Lib.Slots.Reading>;
    view.setState("14", "38", dusk, 0, false, false);
    view.onUpdate(dc);

    // Press targets: the readings open their complications, the date the
    // calendar, the time the next look; in the editor the glasses pick their slots
    var day = [["64", "", 0.64, null, 0], ["8412", "", 0.84, null, 0], ["81", "%", 0.81, null, 0]]
              as Array<Lib.Slots.Reading>;
    view.setState("14", "38", day, 1, false, false);
    view.onUpdate(dc);
    Test.assertEqualMessage(view.slotAt((w * 0.50).toNumber(), (h * 0.33).toNumber()) as Number, 1, "the hours' glass");
    Test.assertEqualMessage(view.slotAt((w * 0.50).toNumber(), (h * 0.67).toNumber()) as Number, 2, "the minutes' glass");
    Test.assertEqualMessage(view.slotAt((w * 0.43).toNumber(), (h * 0.870).toNumber()) as Number, 3, "the foot");
    // the date is centred on the glasses' axis (VesselView.AXIS, DATE_Y)
    Test.assertMessage(view.slotAt((w * 0.43).toNumber(), (h * 0.112).toNumber()) == null, "the date is no slot");
    var id = view.targetAt((w * 0.43).toNumber(), (h * 0.112).toNumber());
    Test.assertMessage(id != null && id.getType() == Complications.COMPLICATION_TYPE_CALENDAR_EVENTS, "the date opens the calendar");
    // the hours' reading sits on its waterline, 64 % up the glass (VesselView.MID, DIGITS, ROW_GAP)
    id = view.targetAt((w * 0.75).toNumber(), (h * 0.283).toNumber());
    Test.assertMessage(id != null && id.getType() == Complications.COMPLICATION_TYPE_CURRENT_WEATHER, "the weather by default");
    Test.assertMessage(view.timeAt((w * 0.50).toNumber(), (h * 0.33).toNumber()), "a hold on the hours: the looks");
    Test.assertMessage(view.targetAt((w * 0.50).toNumber(), (h * 0.33).toNumber()) == null, "the time opens nothing");

    // Standby, then the bedside clock with and without an alarm
    view.setAwake(false);
    started = System.getTimer();
    view.onUpdate(dc);
    logger.debug("standby: " + (System.getTimer() - started) + " ms");
    Test.assertMessage(view.slotAt((w * 0.50).toNumber(), (h * 0.33).toNumber()) == null, "no targets in standby");
    view.setState("23", "59", odd, 1, true, true);
    view.onUpdate(dc);
    view.setState("3", "10", full, 0, false, true);
    view.onUpdate(dc);
    view.setAwake(true);
    view.onUpdate(dc);

    var stats = System.getSystemStats();
    logger.debug("memory: " + stats.usedMemory + " of " + stats.totalMemory + " bytes used");
    return true;
}

(:test)
function testPhoneSettings(logger as Logger) as Boolean {
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();

    // Changed in the phone app last: its readings and style win
    Application.Properties.setValue("Reading1", Complications.COMPLICATION_TYPE_STRESS as Number);
    Application.Properties.setValue("Style", 1);
    Application.Properties.setValue("Accent", 99);   // out of range: Amber
    Lib.Config.changedOnPhone();
    var s = Lib.Config.read(3, [Complications.COMPLICATION_TYPE_CURRENT_WEATHER, Complications.COMPLICATION_TYPE_HEART_RATE,
                                Complications.COMPLICATION_TYPE_SUNRISE] as Array<Complications.Type>);
    var view = new VesselView();
    view.onLayout(dc);
    view.onUpdate(dc);
    // the readings on their waterlines, 64 % and 84 % up the glasses
    view.setState("14", "38", [["64", "", 0.64, null, 0], ["72", "", 0.84, null, 0], ["7:12", "", null, null, 1]]
                  as Array<Lib.Slots.Reading>, 0, false, false);
    view.onUpdate(dc);
    var id = view.targetAt((w * 0.75).toNumber(), (h * 0.283).toNumber());
    var phone = id != null && id.getType() == Complications.COMPLICATION_TYPE_STRESS;
    id = view.targetAt((w * 0.75).toNumber(), (h * 0.551).toNumber());
    var kept = id != null && id.getType() == Complications.COMPLICATION_TYPE_HEART_RATE;

    Application.Properties.setValue("Reading1", Complications.COMPLICATION_TYPE_CURRENT_WEATHER as Number);
    Application.Properties.setValue("Style", 0);
    Application.Properties.setValue("Accent", 0);
    Application.Storage.deleteValue(Lib.Whose.SOURCE);
    Test.assertEqualMessage(s[0], 1, "the phone's typeface");
    Test.assertEqualMessage(s[1], 0xFFB020, "an accent out of range is Amber");
    Test.assertMessage(s[4], "the bedside clock on by default");
    Test.assertMessage(phone, "the phone app's reading in the hours' glass");
    Test.assertMessage(kept, "the other slots at their defaults");
    var foot = s[3][2];
    Test.assertEqualMessage(foot.getType(), Complications.COMPLICATION_TYPE_SUNRISE, "the foot: the next sunrise or sunset");
    return true;
}

// Lib.Look, for every face that links it: holding the time steps through
// the looks, the phone's choice wins when it changes, a persona a day
(:test)
function testLooks(logger as Logger) as Boolean {
    Application.Storage.deleteValue(Lib.Look.KEY);
    Application.Storage.deleteValue(Lib.Look.SEEN);
    Application.Properties.setValue("Look", Lib.Look.YOURS);   // the phone's too, which a hold or the menu moves and the simulator keeps between runs
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.YOURS, "your settings to begin with");
    Test.assertMessage(!Lib.Look.shown(), "no name yet");
    Test.assertEqualMessage(Lib.Look.next(), Lib.Look.BRIGHT, "a hold: high visibility");
    Test.assertMessage(Lib.Look.shown(), "its name shows");
    Test.assertEqualMessage(Lib.Look.next(), Lib.Look.BRIGHT_BLUE, "then in blue");
    Test.assertEqualMessage(Lib.Look.next(), Lib.Look.BRIGHT_GREEN, "and green");
    Test.assertEqualMessage(Lib.Look.next(), Lib.Look.LOW, "then low light");
    Test.assertEqualMessage(Lib.Look.next(), Lib.Look.DAILY, "then the day's persona");
    Test.assertEqualMessage(Lib.Look.next(), Lib.Look.YOURS, "and round");

    // the phone: another setting changed leaves the hold's choice, a new look wins
    Lib.Look.next();
    Lib.Look.changedOnPhone();
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.BRIGHT, "another setting changed: the hold's look stays");
    Application.Properties.setValue("Look", Lib.Look.LOW);
    Lib.Look.changedOnPhone();
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.LOW, "the phone's new look");
    Lib.Look.next();
    Lib.Look.changedOnPhone();
    Test.assertEqualMessage(Lib.Look.mode(), Lib.Look.DAILY, "the phone unchanged since: the hold stays");

    // a persona a day, round the week
    Test.assertEqualMessage(Lib.Look.dayOf(0, 7), 0, "day 0");
    Test.assertEqualMessage(Lib.Look.dayOf(20398, 7) == Lib.Look.dayOf(20399, 7), false, "the next day, the next persona");
    Test.assertEqualMessage(Lib.Look.dayOf(-1, 7), 6, "never negative");
    Test.assertEqualMessage(Lib.Look.title(Lib.Look.BRIGHT, Lib.Config.NAMES), "HI-VIS ORANGE", "high visibility's name");
    var today = Lib.Look.title(Lib.Look.DAILY, Lib.Config.NAMES);
    Test.assertMessage(Lib.Config.NAMES.indexOf(today) >= 0, "the day's persona by name: " + today);

    // Lib.Config.look: the fixed looks' colours, a persona's from the table
    var s = Lib.Config.read(3, [Complications.COMPLICATION_TYPE_CURRENT_WEATHER, Complications.COMPLICATION_TYPE_HEART_RATE,
                                Complications.COMPLICATION_TYPE_SUNRISE] as Array<Complications.Type>);
    var b = Lib.Config.look(s, Lib.Look.BRIGHT, [1, 1, 1, 1, 1, 1, 1] as Array<Number>);
    Test.assertMessage(b[0] == 0 && b[1] == Lib.Look.BLAZE && b[2] == Lib.Look.WHITE && b[3] == s[3], "high visibility");
    var p = Lib.Look.day(Lib.Config.PERSONAS.size());
    var d = Lib.Config.look(s, Lib.Look.DAILY, [2, 2, 2, 2, 2, 2, 2] as Array<Number>);
    Test.assertMessage(d[0] == 2 && d[1] == Lib.Config.PERSONAS[p][0] && d[2] == Lib.Config.PERSONAS[p][1], "the day's persona");
    Test.assertEqualMessage(Lib.Config.look(s, Lib.Look.YOURS, [] as Array<Number>), s, "yours as set");
    Test.assertEqualMessage(Lib.Config.quiet(Lib.Look.BRIGHT), 1.0, "icons at full in high visibility");
    var blue = Lib.Config.look(s, Lib.Look.BRIGHT_BLUE, [1, 1, 1, 1, 1, 1, 1] as Array<Number>);
    var green = Lib.Config.look(s, Lib.Look.BRIGHT_GREEN, [1, 1, 1, 1, 1, 1, 1] as Array<Number>);
    Test.assertMessage(blue[1] == Lib.Look.ARC && green[1] == Lib.Look.VOLT && green[2] == Lib.Look.WHITE, "high visibility in blue and green");
    Test.assertMessage(!Lib.Look.bright(Lib.Look.LOW) && Lib.Look.bright(Lib.Look.BRIGHT_GREEN), "which looks are high visibility");

    // the face in each look, with the look's name over the time
    var settings = System.getDeviceSettings();
    var w = settings.screenWidth;
    var h = settings.screenHeight;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();
    var view = new VesselView();
    view.onLayout(dc);
    for (var m = 0; m < Lib.Look.MODES; m++) {
        Application.Storage.setValue(Lib.Look.KEY, m);
        view.reloadSettings();
        view.onUpdate(dc);
        view.setAwake(false);
        view.onUpdate(dc);
        view.setAwake(true);
    }
    Application.Storage.deleteValue(Lib.Look.KEY);
    Application.Storage.deleteValue(Lib.Look.SEEN);
    Application.Properties.setValue("Look", Lib.Look.YOURS);
    return true;
}

// Lib.WatchMenu: the settings on the watch are the phone app's list, the
// look first, and a choice there writes the same property, winning over the
// editor; the bedside clock a switch
(:test)
function testVesselWatchMenu(logger as Logger) as Boolean {
    var entries = Choices.entries();
    Test.assertEqualMessage(entries.size(), 6 + 3, "the look, the typeface, two colours, 3 readings, steps or distance and the bedside clock");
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
    Application.Properties.setValue("Reading1", 8);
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

// A Steps reading as the steps or the distance walked (StepsAs, Lib.Slots
// .distance): the property read, the reading's value, unit and word, the
// bar still the steps against their goal, the sample build's alike, and
// the value as a face that spells only the value spells it
(:test)
function testStepsAsDistance(logger as Logger) as Boolean {
    var id = new Complications.Id(Complications.COMPLICATION_TYPE_STEPS);
    var unit = Lib.Fmt.distanceUnit().toUpper();
    Application.Properties.setValue("StepsAs", 0);
    Lib.Slots.readStepsAs();
    Test.assertMessage(!Lib.Slots.distance, "the steps as the face comes");
    var steps = Lib.Slots.read(Lib.Slots.STEPS, id);
    Test.assertEqualMessage(steps[1], "", "the steps have no unit");
    Test.assertEqualMessage(Lib.Slots.word(Lib.Slots.STEPS, steps, false), "STEPS", "and their word");
    Test.assertEqualMessage(Lib.Slots.shown(Lib.Slots.STEPS, steps), steps[0], "spelt as the value alone");
    Test.assertEqualMessage(Lib.Slots.sampleSteps("8412", 0.84)[0], "8412", "the sample's steps");

    Application.Properties.setValue("StepsAs", 1);
    Lib.Slots.readStepsAs();
    Test.assertMessage(Lib.Slots.distance, "the distance when the setting says so");
    var walked = Lib.Slots.read(Lib.Slots.STEPS, id);
    Test.assertEqualMessage(walked[1], unit, "the distance in the watch's unit: " + walked[1]);
    Test.assertMessage(walked[2] == steps[2], "the bar still the steps against their goal");
    Test.assertEqualMessage(Lib.Slots.word(Lib.Slots.STEPS, walked, false), "", "no word: the unit says it");
    Test.assertEqualMessage(Lib.Slots.shown(Lib.Slots.STEPS, walked), walked[0] + " " + unit, "spelt with its unit");
    var sample = Lib.Slots.sampleSteps("8412", 0.84);
    Test.assertEqualMessage(sample[1], unit, "the sample's distance");
    Test.assertMessage(sample[2] == 0.84, "and its bar");
    Test.assertEqualMessage(Lib.Slots.shown(Lib.Slots.HEART, ["72", "", null, null, 0]), "72", "another reading untouched");

    // the face reads it with its settings, and draws it
    var w = System.getDeviceSettings().screenWidth;
    var h = System.getDeviceSettings().screenHeight;
    var dc = (Graphics.createBufferedBitmap({:width => w, :height => h}).get() as Graphics.BufferedBitmap).getDc();
    Application.Properties.setValue("Reading1", Complications.COMPLICATION_TYPE_STEPS as Number);
    var view = new VesselView();
    view.onLayout(dc);
    view.onUpdate(dc);
    Application.Properties.setValue("StepsAs", 0);
    view.reloadSettings();
    Test.assertMessage(!Lib.Slots.distance, "back to the steps with the settings");
    view.onUpdate(dc);
    Application.Properties.setValue("Reading1", Complications.COMPLICATION_TYPE_CURRENT_WEATHER as Number);
    return true;
}

// Lib.Ink's word fonts (Lib.Size): grown on a smaller AMOLED screen, never
// past their room, and floored at the fēnix 8's pixels
(:test)
function testInkWordFonts(logger as Logger) as Boolean {
    var s = System.getDeviceSettings();
    var h = s.screenHeight;
    var face = Lib.Ink.CONDENSED_BOLD;
    var em = 0.036 * h;                       // a label's em as laid out for the fēnix 8, at this screen
    var plain = Graphics.getFontHeight(Lib.Ink.font(face, em, Graphics.FONT_XTINY));
    var grown = Graphics.getFontHeight(Lib.Ink.wordFont(face, h, em, 0.08 * h, Graphics.FONT_XTINY));
    var floor = Graphics.getFontHeight(Lib.Ink.wordFloor(face, h, em, 0.08 * h, Graphics.FONT_XTINY));
    var standby = Graphics.getFontHeight(Lib.Ink.standbyFont(face, em, Graphics.FONT_XTINY));
    Test.assertMessage(floor <= grown, "the floor is never more than the word");
    Test.assertEqualMessage(standby, plain, "standby keeps the plain em");
    var scale = Lib.Device.textScale();
    if (Lib.Size.grow(h) >= 1.0) {
        Test.assertMessage(grown >= plain, "grown is no smaller than the fraction");
    }
    if (h < 454 && scale >= 1.0) {
        Test.assertMessage(floor > plain, "on a smaller screen the floor is the fēnix 8's pixels, more than the fraction");
        Test.assertMessage(grown >= floor, "and the grown word is at least the floor");
    } else if (h >= 454 && (scale - 1.0).abs() < 0.005) {
        Test.assertMessage(grown == plain && floor == plain, "the fēnix 8 unchanged at the default text size");
    }
    var held = Graphics.getFontHeight(Lib.Ink.wordFont(face, h, em, em, Graphics.FONT_XTINY));
    Test.assertMessage(held <= plain + 1, "held to its room");
    var heldFloor = Graphics.getFontHeight(Lib.Ink.wordFloor(face, h, em, em, Graphics.FONT_XTINY));
    Test.assertMessage(heldFloor <= held, "and the floor with it");
    return true;
}

// A count to the sun in a glass, at every level of either glass: under ten
// hours whole, its minutes named, and ending inside the round screen or no
// further out than the four characters it was; of ten hours and more whole
// or its hours alone, and inside the screen always
(:test)
function testVesselCountInAGlass(logger as Logger) as Boolean {
    Application.Storage.deleteValue(Lib.Look.KEY);
    Application.Storage.deleteValue(Lib.Look.SEEN);
    Application.Properties.setValue(Lib.Look.KEY, Lib.Look.YOURS);
    var settings = System.getDeviceSettings();
    var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
    var view = new VesselView();
    view.onLayout(dc);
    var counts = ["4h44m", "9h59m", "10h00m", "20h48m"] as Array<String>;
    var seen = "";
    for (var i = 0; i < counts.size(); i++) {
        for (var level = 0; level <= 10; level++) {
            var r = [counts[i], "", level / 10.0, null, -1] as Lib.Slots.Reading;
            view.setState("14", "38", [r, r, ["72", "", 0.3, null, 0]] as Array<Lib.Slots.Reading>, 0, false, false);
            view.onUpdate(dc);
            var fits = view.countFits();
            for (var row = 0; row < 2; row++) {
                var fit = fits[row];
                Test.assertMessage(fit != null, "glass " + row + " has its count fitted");
                if (fit != null) {
                    var text = fit[2] as String;
                    var end = fit[3] as Float;
                    var right = fit[4] as Float;
                    var was = fit[5] as Float;
                    var at = counts[i] + " in glass " + row + " at " + level + "/10: as " + text + ", to " + end + " of " + right + " (four characters " + was + ")";
                    if (i < 2) {
                        Test.assertEqualMessage(text, counts[i], "under ten hours the count is whole");
                        Test.assertMessage(end <= right || end <= was, at);
                    } else {
                        Test.assertMessage(text.equals(counts[i]) || text.equals(counts[i].substring(0, 3)), "whole or its hours alone: " + text);
                        Test.assertMessage(end <= right, at);
                    }
                    if (level % 5 == 0) {
                        seen += text + "@" + dc.getFontHeight(fit[0] as Graphics.FontType) + " ";
                    }
                }
            }
        }
    }
    logger.debug("glass 0 then 1, empty, half, full (as written @ its font's height): " + seen);
    view.setAwake(false);
    view.onUpdate(dc);
    view.setAwake(true);
    return true;
}

// The sun's reading is how long until the next one, never the time of it
(:test)
function testSunReadingCounts(logger as Logger) as Boolean {
    var clock = System.getClockTime();
    var now = clock.hour * 3600 + clock.min * 60;
    var next = Lib.Sun.next(Lib.Sun.today());
    Test.assertEqualMessage(Lib.Slots.sun()[0], (next != null) ? Lib.Sun.left(next[1], now) : "--", "the count");
    return true;
}
