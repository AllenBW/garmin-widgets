import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;
import Toybox.Weather;

// Field: the time large and legible, plus the handful of things checked all
// day. Every position is a fraction of the screen size so it survives other
// round AMOLED devices.
//
// Active:    bezel ring (a 24 h daylight dial by default; step goal, battery
//            or off in settings), a row of signals that only appear when they
//            matter (rain ahead, pressure falling, phone disconnected, do not
//            disturb), date, time, three slots (settings), footer with the
//            next sun event plus the moon at night (or weather and
//            notifications, or off).
// Holding the time steps through the looks (Lib.Look): the settings, high
// visibility (the ring fluorescent orange, the time and text white and
// brighter), low light (ember and cream), and the day's persona (an accent,
// the time in it for the fluorescent ones); the date shows the look's name
// for a moment.
// Always-on: hollow time, dim date, the next sun event, a 2 px hairline ring,
//            everything shifted a few pixels each minute. Well under 10 % of
//            pixels lit.
//
// System font heights measured in the simulator at 454x454 (getFontHeight,
// which includes line spacing; the ink is roughly 70 % of it):
//   XTINY 37, TINY 47, SMALL 53, MEDIUM 61, LARGE 71,
//   NUMBER_MILD 113, NUMBER_MEDIUM 153, NUMBER_HOT 173, NUMBER_THAI_HOT 210.
// "10:08" is 264 px wide in NUMBER_MEDIUM; "8,412" is 109 px wide in SMALL.
class FieldView extends WatchUi.WatchFace {

    // Palette
    private const WHITE = 0xF2F2F2;
    private const GRAY = 0x8A8A8A;
    private const DIM = 0x5A5A5A;
    private const TRACK = 0x262626;
    private const NIGHT = 0x1A2A4A;
    private const AMBER = 0xFFB020;
    private const ORANGE = 0xFF7A3D;
    private const CYAN = 0x3EC6E0;
    private const RED = 0xFF4D4D;
    // The personas, the next each day: [the accent, the time's colour]
    private const DAYS = [
        [AMBER, WHITE], [CYAN, WHITE], [0x46D18A, WHITE], [Lib.Look.BLAZE, Lib.Look.BLAZE],
        [Lib.Look.VOLT, Lib.Look.VOLT], [Lib.Look.FLARE, Lib.Look.FLARE]
    ] as Array<Array<Number>>;
    private const DAY_NAMES = ["AMBER", "CYAN", "GREEN", "BLAZE", "VOLT", "FLARE"] as Array<String>;

    // What the bezel ring shows (resources/settings/properties.xml "Ring")
    private const RING_STEPS = 0;
    private const RING_BATTERY = 1;
    private const RING_OFF = 2;
    private const RING_DAYLIGHT = 3;

    // What the footer shows ("Footer")
    private const FOOTER_SUN = 0;
    private const FOOTER_WEATHER = 1;
    private const FOOTER_OFF = 2;

    // The sun (Lib.Icons.sun) of a sunrise or sunset, as a fraction of the
    // screen: a slot's in place of its label, its ink about the labels' cap
    // height; the footer's beside the time (XTINY), about the digits'. Each
    // is centred on its text's line, where the caps' and digits' middles are
    private const SUN_SIZE = 0.036;
    private const SUN_COUNT = 0.225;     // the most a count to the sun may take of the width, a slot being 0.26 from the next
    private const FOOTER_SUN_SIZE = 0.048;

    // Signals
    private const RAIN_CHANCE = 40;          // percent, within the next 3 hours
    private const RAIN_WINDOW = 3 * 3600;    // seconds
    private const PRESSURE_WINDOW = 3 * 3600;
    private const PRESSURE_DROP = -400.0;    // pascals over the window: 4 hPa, the usual storm-alert setting
    private const PRESSURE_EVERY = 10;       // minutes between reads of the three hours' history

    private var _awake as Boolean = true;
    private var _low as Boolean = false;     // the last frame since the face woke was asked in low power (or off)
    private var _burnIn as Boolean = false;

    // Settings
    private var _accent as Number = AMBER;
    private var _look as Number = Lib.Look.YOURS;
    private var _day as Number = 0;                // the day it was read on: a new day, a new daily look
    private var _time as Number = WHITE;     // the time
    private var _text as Number = GRAY;      // the date and the footer
    private var _label as Number = DIM;      // the slots' labels
    private var _countFont as FontType? = null;   // a sun slot's long count's, made when one is first shown (countFit)
    private var _timeBox as Array<Number> = [] as Array<Number>;   // [x, y, half width, half height], awake
    private var _ring as Number = RING_DAYLIGHT;
    private var _footer as Number = FOOTER_SUN;
    private var _signals as Boolean = true;
    private var _slots as Array<Number> = [Slots.HEART_RATE, Slots.STEPS, Slots.BODY_BATTERY];

    // Hit areas of the three slots, [x, y, halfWidth, halfHeight], filled in
    // by drawActive so the delegate can map a press to a slot.
    private var _slotBoxes as Array<Array<Number>> = [] as Array<Array<Number>>;

    // Slot labels: a condensed vector font, 0.048 of the screen on the fēnix 8
    // (21 px; XTINY, the smallest system font, is 37 px and too wide for "BODY
    // BATT" in a 118 px column), grown for the wrist on a smaller screen
    // (Lib.Size: 25 px on the Venu 4 41 mm, 23 on the Forerunner 265S) to at
    // most LABEL_MOST, the room between the time and the values. The three
    // share one font: the grown one where the row fits it (rowFits), else
    // the fēnix 8's pixels (_labelFloor), worked out when the slots or the
    // layout change, never each frame.
    private const LABEL = 0.048;
    private const LABEL_MOST = 0.065;
    private const LABEL_PITCH = 0.26;     // between the columns' centres, of the screen's width
    private const LABEL_GAP = 0.02;       // the least between two neighbours' labels
    private const LABEL_MARGIN = 0.06;    // the ring and a gap inside it, each side of the screen's chord
    private var _labelFont as FontType = Graphics.FONT_XTINY;
    // The fēnix 8's pixels, where the grown label is larger (null where the
    // two are the same, as on the fēnix 8 at the default text size)
    private var _labelFloor as FontType? = null;
    private var _labelRow as FontType? = null;   // the row's font as fitted (null: to be fitted)
    // The labels' sizes in pixels: as laid out for the fēnix 8 (the fraction
    // of this screen), grown, and the floor; and how much the row grew, for
    // the sun drawn in a label's place, which grows with the labels
    private var _labelPlain as Number = 1;
    private var _labelGrown as Number = 1;
    private var _labelLeast as Number = 1;
    private var _labelGrow as Float = 1.0;

    // Signals are refreshed once a minute, not on every redraw
    private var _signalMinute as Number = -1;
    // Today's sunrise and sunset, read once a minute rather than every frame
    private var _sunMinute as Number = -1;
    private var _sunTimes as [Number?, Number?] = [null, null];
    private var _rainChance as Number? = null;
    private var _pressureFalling as Boolean = false;
    private var _pressureMinute as Number = -PRESSURE_EVERY;   // Unix minutes of the last read

    // What the history and the forecast give, kept rather than read on
    // every update: the slots' Body Battery,
    // stress, the day's high and low and the sun's times, and the footer's
    // current conditions, read again each minute; the pressure history every
    // PRESSURE_EVERY minutes
    (:live) private var _slotText as Array<String?> = [null, null, null] as Array<String?>;
    (:live) private var _weather as [String, String]? = null;   // the footer's [temperature and sky, temperature]
    (:live) private var _readMinute as Number = -1;      // Unix minutes those are for
    var reads as Number = 0;                             // how often they were read (the tests)

    // How quickly the face lights, for the watch's log
    private var _log as Lib.Timing.Log;

    function initialize() {
        WatchFace.initialize();
        _log = new Lib.Timing.Log("Field");
        _burnIn = Lib.Aod.required();
        reloadSettings();
    }

    function onLayout(dc as Dc) as Void {
        var h = dc.getHeight();
        var face = "RobotoCondensedRegular";
        _labelFont = Lib.Fmt.wordFont(face, h, LABEL, LABEL_MOST, Graphics.FONT_XTINY);
        var plain = (h * LABEL).toNumber();
        var grown = Lib.Size.wordSize(h, LABEL, LABEL_MOST, Lib.Size.grow(h));
        var least = Lib.Size.floorSize(h, LABEL);
        _labelPlain = (plain > 0) ? plain : 1;
        _labelGrown = grown;
        _labelLeast = (least < grown) ? least : grown;
        _labelFloor = (grown > least) ? Lib.Fmt.wordFloor(face, h, LABEL, LABEL_MOST, Graphics.FONT_XTINY) : null;
        _labelRow = null;
        Lib.Icons.setWidth(dc.getWidth());       // the sun icon's line weights
    }

    function reloadSettings() as Void {
        var editor = Choices.editor();
        _accent = Choices.number(editor, "AccentColor", AMBER);
        _ring = Choices.number(editor, "Ring", RING_DAYLIGHT);
        _footer = numberProperty("Footer", FOOTER_SUN);
        var signals = Application.Properties.getValue("Signals");
        _signals = (signals instanceof Boolean) ? signals : true;
        _slots = [
            numberProperty("Slot1", Slots.HEART_RATE),
            numberProperty("Slot2", Slots.STEPS),
            numberProperty("Slot3", Slots.BODY_BATTERY)
        ];
        _look = Lib.Look.mode();
        _day = Lib.Look.today();
        _time = WHITE;
        _text = GRAY;
        _label = DIM;
        if (Lib.Look.bright(_look)) {
            _accent = Lib.Look.blaze(_look);
            _time = Lib.Look.WHITE;
            _text = Lib.Look.WHITE;
            _label = GRAY;
        } else if (_look == Lib.Look.LOW) {
            _accent = Lib.Look.GLOW;
            _time = Lib.Look.CREAM;
            _text = Lib.Look.CREAM;
            _label = 0x8A7A62;
        } else if (_look == Lib.Look.DAILY) {
            var p = DAYS[Lib.Look.day(DAYS.size())];
            _accent = p[0];
            _time = p[1];
        }
        _signalMinute = -1;
        _labelRow = null;       // the slots' labels fitted again
        forget();
    }

    // The accent and the ring as drawn (the tests)
    function chosen() as [Number, Number] {
        return [_accent, _ring];
    }

    // Whether (x, y) is on the time, where a hold steps to the next look
    function timeAt(x as Number, y as Number) as Boolean {
        var b = _timeBox;
        return b.size() == 4 && (x - b[0]).abs() <= b[2] && (y - b[1]).abs() <= b[3];
    }

    function onUpdate(dc as Dc) as Void {
        if (_look == Lib.Look.DAILY && Lib.Look.today() != _day) {
            reloadSettings();                  // past midnight: the new day's look
        }
        displayMode();           // first: a wake it finds is timed from here
        var started = System.getTimer();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        _timeBox = [] as Array<Number>;

        if (!_awake && _burnIn) {
            drawAlwaysOn(dc);
            _log.standby(started);
        } else {
            drawActive(dc);
            _log.frame(started, true);
        }
    }

    // Lit or standby from the display itself, where the watch can say: it
    // asks for frames before it calls onEnterSleep and onExitSleep. A frame
    // asked in low power (or off) is drawn standby whatever the callbacks
    // said (a lit face in always-on can make the watch turn always-on off
    // until the face restarts), and one asked lit straight after one in low
    // power is the wake, come before onExitSleep. One asked lit after
    // onEnterSleep, with none in low power between, stays standby as the
    // callback said.
    private function displayMode() as Void {
        if (!(System has :getDisplayMode)) {
            return;
        }
        var lit = System.getDisplayMode() == System.DISPLAY_MODE_HIGH_POWER;
        if (!lit) {
            _awake = false;
        } else if (_low && !_awake) {
            wake();
        }
        _low = !lit;
    }

    function onEnterSleep() as Void {
        _awake = false;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        if (!_awake) {           // not woken already by a frame asked lit
            wake();
        }
        WatchUi.requestUpdate();
    }

    private function wake() as Void {
        Lib.Device.woke();       // the wake's first frame takes the phone and do not disturb as held
        _awake = true;
        _low = false;            // a low-power frame before this wake is not one before the next sleep
        _log.wake();
    }

    // The slot kind under (x, y), or null if the point is outside every slot.
    function slotAt(x as Number, y as Number) as Number? {
        for (var i = 0; i < _slotBoxes.size(); i++) {
            var b = _slotBoxes[i];
            if ((x - b[0]).abs() <= b[2] && (y - b[1]).abs() <= b[3]) {
                return _slots[i];
            }
        }
        return null;
    }

    // ---------------------------------------------------------------- active

    private function drawActive(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        // Bezel ring
        var ringR = w * 0.471;
        var ringW = (w * 0.022).toNumber();
        if (_ring == RING_DAYLIGHT) {
            drawDaylightRing(dc, cx, cy, ringR, ringW, w);
        } else {
            var fraction = ringFraction();
            if (fraction != null) {
                Lib.Arcs.drawGauge(dc, cx, cy, ringR, 0, 360, fraction, ringW, TRACK, _accent);
            }
        }

        // Signals row at the top, only what applies right now
        if (_signals) {
            refreshSignals();
            drawSignals(dc, cx, (h * 0.13).toNumber(), w);
        }

        // Date (TINY: 47 px box, sits above the time box)
        dc.setColor(_text, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.22).toNumber(), Graphics.FONT_TINY, Lib.Look.shown() ? Lib.Look.title(_look, DAY_NAMES) : dateText(true), center);

        // Time (NUMBER_MEDIUM: 153 px box, ink about 105 px, 264 px wide)
        dc.setColor(_time, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.452).toNumber(), Graphics.FONT_NUMBER_MEDIUM, timeString(), center);
        _timeBox = [cx, (h * 0.452).toNumber(), (w * 0.3).toNumber(), (h * 0.11).toNumber()];

        // Three slots, 118 px apart at 454: condensed label over a SMALL value;
        // a sunrise or sunset has a rising or setting sun in the label's place
        // and colour, about the labels' cap height, never the word
        var xs = [w * 0.24, w * 0.5, w * 0.76];
        var labelY = (h * 0.655).toNumber();
        var valueY = (h * 0.735).toNumber();
        var boxes = [] as Array<Array<Number>>;
        var labelFont = labelRow(dc, w, h, labelY);
        for (var i = 0; i < 3; i++) {
            var kind = _slots[i];
            var x = xs[i].toNumber();
            dc.setColor(_label, Graphics.COLOR_TRANSPARENT);
            var sun = Slots.sunIcon(kind);
            if (sun != 0) {
                Lib.Icons.sun(dc, x.toFloat(), labelY.toFloat(), w * SUN_SIZE * _labelGrow, sun > 0);
            } else {
                dc.drawText(x, labelY, labelFont, Slots.label(kind), center);
            }
            dc.setColor(Slots.color(kind), Graphics.COLOR_TRANSPARENT);
            var value = slotValue(i, kind);
            var font = Graphics.FONT_SMALL;
            if (sun != 0) {
                var fit = countFit(dc, value, w);
                font = fit[0];
                value = fit[1];
            }
            dc.drawText(x, valueY, font, value, center);
            boxes.add([x, (labelY + valueY) / 2, (w * 0.13).toNumber(), (h * 0.10).toNumber()]);
        }
        _slotBoxes = boxes;

        // Footer (XTINY, 37 px box); at most about 240 px wide here to clear
        // the ring on both sides.
        var footerY = (h * 0.85).toNumber();
        var maxWidth = (w * 0.53).toNumber();
        if (_footer == FOOTER_OFF) {
            // nothing
        } else if (_footer == FOOTER_SUN) {
            drawSunFooter(dc, cx, footerY, w, _text, AMBER, ORANGE);
        } else if (_footer == FOOTER_WEATHER) {
            var text = footerText(true);
            if (dc.getTextWidthInPixels(text, Graphics.FONT_XTINY) > maxWidth) {
                text = footerText(false);
            }
            if (text.length() > 0) {
                dc.setColor(_text, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, footerY, Graphics.FONT_XTINY, text, center);
            }
        }
    }

    // The slots' labels' font: the grown one, or where the row does not fit
    // it, the fēnix 8's pixels. Measured only when the slots or the layout
    // change, and not at all where the two are the same (the fēnix 8 at the
    // default text size).
    private function labelRow(dc as Dc, w as Number, h as Number, labelY as Number) as FontType {
        var font = _labelRow;
        if (font == null) {
            font = _labelFont;
            var size = _labelGrown;
            var floor = _labelFloor;
            if (floor != null && !rowFits(dc, w, h, labelY, font)) {
                font = floor;
                size = _labelLeast;
            }
            _labelRow = font;
            _labelGrow = size.toFloat() / _labelPlain;
        }
        return font;
    }

    // Whether the three labels fit their row in `font`: each two neighbours'
    // halves and a gap within the columns' pitch, and the outer two inside
    // the ring, at the labels' foot (Lib.Size.chord). One long label beside
    // short ones keeps the grown size ("BODY BATT" by "STEPS"); two side by
    // side ("NEXT EVENT", "BODY BATT") take the floor.
    private function rowFits(dc as Dc, w as Number, h as Number, labelY as Number, font as FontType) as Boolean {
        var a = dc.getTextWidthInPixels(Slots.label(_slots[0]), font);
        var b = dc.getTextWidthInPixels(Slots.label(_slots[1]), font);
        var c = dc.getTextWidthInPixels(Slots.label(_slots[2]), font);
        var pitch = (w * LABEL_PITCH).toNumber();
        var most = pitch - (w * LABEL_GAP).toNumber();
        var room = Lib.Size.chord(w, h, labelY + dc.getFontHeight(font) / 2, LABEL_MARGIN);
        return (a + b) / 2 <= most && (b + c) / 2 <= most && 2 * pitch + ((a > c) ? a : c) <= room;
    }

    // A 24 h dial with noon at the top: night in navy, daylight in the accent
    // colour from sunrise to sunset, and a sun marker at the current time.
    private function drawDaylightRing(dc as Dc, cx as Number, cy as Number, r as Float, width as Number, w as Number) as Void {
        dc.setColor(NIGHT, Graphics.COLOR_TRANSPARENT);
        Lib.Arcs.drawClockwise(dc, cx, cy, r, 0, 360, width);

        var times = sunTimes();
        var rise = times[0];
        var set = times[1];
        if (rise != null && set != null && set != rise) {
            dc.setColor(_accent, Graphics.COLOR_TRANSPARENT);
            Lib.Arcs.drawClockwise(dc, cx, cy, r, Lib.Sun.dialDegrees(rise), Lib.Sun.until(set, rise) * 360.0 / 86400.0, width);   // past midnight, far north
        }

        var now = nowSeconds();
        var sun = Lib.Arcs.point(cx, cy, r, Lib.Sun.dialDegrees(now));
        var markerR = (w * 0.016).toNumber();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(sun[0], sun[1], markerR + 2);
        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(sun[0], sun[1], markerR);
    }

    // How much of the bezel ring to fill (0..1), or null when the ring is off.
    (:live)
    private function ringFraction() as Float? {
        if (_ring == RING_OFF) {
            return null;
        }
        if (_ring == RING_BATTERY) {
            return System.getSystemStats().battery / 100.0;
        }
        if (_ring == RING_STEPS) {
            var day = Slots.day();
            var steps = day[0];
            var goal = day[1];
            if (steps == null || goal == null || goal <= 0) {
                return 0.0;
            }
            return steps.toFloat() / goal;
        }
        return null;
    }

    (:sample)
    private function ringFraction() as Float? {
        if (_ring == RING_OFF) {
            return null;
        }
        if (_ring == RING_BATTERY) {
            return 0.87;
        }
        if (_ring == RING_STEPS) {
            return 6214.0 / 8000.0;
        }
        return null;
    }

    // Today's sunrise and sunset (Slots.sunTimes: the watch's own), refreshed each minute
    private function sunTimes() as [Number?, Number?] {
        var minute = System.getClockTime().min;
        if (minute != _sunMinute) {
            _sunMinute = minute;
            _sunTimes = Slots.sunTimes();
            sample();
        }
        return _sunTimes;
    }

    // --------------------------------------------------------------- signals

    private function refreshSignals() as Void {
        var minute = System.getClockTime().min;
        if (minute == _signalMinute) {
            return;
        }
        _signalMinute = minute;
        _rainChance = rainAhead();
        var now = Time.now().value() / 60;
        if (now - _pressureMinute >= PRESSURE_EVERY || now < _pressureMinute) {
            _pressureMinute = now;
            _pressureFalling = pressureFalling();
            reads++;
        }
        sample();
    }

    // The readings of the store screenshot (sunrise 7:12, sunset 19:22, rain
    // 60 % within three hours); the sample build (sample.jungle) swaps them
    // in here and in the draw-time getters below
    (:live)
    private function sample() as Void {
    }

    (:sample)
    private function sample() as Void {
        _sunTimes = [7 * 3600 + 12 * 60, 19 * 3600 + 22 * 60] as [Number?, Number?];
        _rainChance = 60;
        _pressureFalling = false;
    }

    // Highest precipitation chance in the next few hours, when it is worth
    // mentioning; otherwise null.
    private function rainAhead() as Number? {
        if (!(Toybox has :Weather) || !(Weather has :getHourlyForecast)) {
            return null;
        }
        var hours = Weather.getHourlyForecast();
        if (hours == null) {
            return null;
        }
        var now = Time.now().value();
        var worst = 0;
        for (var i = 0; i < hours.size(); i++) {
            var when = hours[i].forecastTime;
            var chance = hours[i].precipitationChance;
            if (when == null || chance == null) {
                continue;
            }
            var t = when.value();
            if (t >= now - 1800 && t <= now + RAIN_WINDOW && chance > worst) {
                worst = chance;
            }
        }
        return (worst >= RAIN_CHANCE) ? worst : null;
    }

    // True when the barometer has dropped by the storm-alert amount over the
    // window: the oldest sample in the window against the newest, each read
    // from its own end rather than walking the whole history
    private function pressureFalling() as Boolean {
        if (!(Toybox has :SensorHistory) || !(Toybox.SensorHistory has :getPressureHistory)) {
            return false;
        }
        var window = new Time.Duration(PRESSURE_WINDOW);
        var newest = firstPressure(SensorHistory.getPressureHistory({:period => window, :order => SensorHistory.ORDER_NEWEST_FIRST}));
        var oldest = firstPressure(SensorHistory.getPressureHistory({:period => window, :order => SensorHistory.ORDER_OLDEST_FIRST}));
        if (newest == null || oldest == null) {
            return false;
        }
        return (newest - oldest) <= PRESSURE_DROP;
    }

    // The first sample with data, giving up after a few empty ones
    private function firstPressure(iterator as SensorHistory.SensorHistoryIterator) as Float? {
        for (var i = 0; i < 5; i++) {
            var sample = iterator.next();
            if (sample == null) {
                return null;
            }
            var data = sample.data;
            if (data != null) {
                return (data as Numeric).toFloat();
            }
        }
        return null;
    }

    // Glyphs for whatever applies, centred on cx: rain (droplet + chance),
    // pressure falling (red triangle + "hPa"), phone disconnected (red dot),
    // do not disturb (circle with a bar).
    private function drawSignals(dc as Dc, cx as Number, y as Number, w as Number) as Void {
        var settings = Lib.Device.settings();
        var phoneOff = !settings.phoneConnected;
        var dnd = (settings has :doNotDisturb) && settings.doNotDisturb;
        var rain = _rainChance;

        var font = Graphics.FONT_XTINY;
        var glyph = (w * 0.035).toNumber();   // 16 px
        var gap = (w * 0.012).toNumber();     // 5 px
        var between = (w * 0.04).toNumber();  // 18 px

        var rainText = (rain != null) ? rain.toString() + "%" : "";
        var total = 0;
        if (rain != null) {
            total += glyph + gap + dc.getTextWidthInPixels(rainText, font) + between;
        }
        if (_pressureFalling) {
            total += glyph + gap + dc.getTextWidthInPixels("hPa", font) + between;
        }
        if (phoneOff) {
            total += glyph + between;
        }
        if (dnd) {
            total += glyph + between;
        }
        if (total == 0) {
            return;
        }
        total -= between;

        var x = cx - total / 2;
        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        if (rain != null) {
            drawDroplet(dc, x + glyph / 2, y, glyph, CYAN);
            dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + glyph + gap, y, font, rainText, left);
            x += glyph + gap + dc.getTextWidthInPixels(rainText, font) + between;
        }
        if (_pressureFalling) {
            var half = glyph / 2;
            var mx = x + half;
            dc.setColor(RED, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[mx, y + half], [mx - half, y - half], [mx + half, y - half]] as Array<Graphics.Point2D>);
            dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + glyph + gap, y, font, "hPa", left);
            x += glyph + gap + dc.getTextWidthInPixels("hPa", font) + between;
        }
        if (phoneOff) {
            dc.setColor(RED, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x + glyph / 2, y, glyph / 4);
            x += glyph + between;
        }
        if (dnd) {
            var r = glyph / 2 - 1;
            dc.setPenWidth(2);
            dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(x + glyph / 2, y, r);
            dc.drawLine(x + glyph / 2 - r + 3, y, x + glyph / 2 + r - 2, y);
            x += glyph + between;
        }
    }

    // A water drop: a triangle on top of a circle
    private function drawDroplet(dc as Dc, x as Number, y as Number, size as Number, color as ColorType) as Void {
        var r = (size * 0.3).toNumber();
        var cy = y + (size * 0.18).toNumber();
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, cy, r);
        dc.fillPolygon([[x, y - size / 2], [x - r, cy - 1], [x + r, cy - 1]] as Array<Graphics.Point2D>);
    }

    // ---------------------------------------------------------------- footer

    (:sample)
    private function footerText(withSky as Boolean) as String {
        return withSky ? "46° Partly cloudy  ·  1 notification" : "46°  ·  1 notif";
    }

    (:live)
    private function footerText(withSky as Boolean) as String {
        var parts = [] as Array<String>;
        var weather = conditions();
        var temp = weather[withSky ? 0 : 1];
        if (temp.length() > 0) {
            parts.add(temp);
        }
        var n = Lib.Device.settings().notificationCount;
        if (n > 0) {
            parts.add(n.toString() + (withSky ? (n == 1 ? " notification" : " notifications") : " notif"));
        }
        var text = "";
        for (var i = 0; i < parts.size(); i++) {
            text += (i > 0 ? "  ·  " : "") + parts[i];
        }
        return text;
    }

    // The current conditions as the footer words them, [with the sky,
    // without], "" when the watch has none; read once a minute
    (:live)
    private function conditions() as [String, String] {
        fresh();
        var weather = _weather;
        if (weather == null) {
            weather = ["", ""] as [String, String];
            if (Toybox has :Weather) {
                var cc = Weather.getCurrentConditions();
                var celsius = (cc != null) ? cc.temperature : null;
                if (cc != null && celsius != null && !Slots.stale(cc)) {      // none of hours ago shown as now
                    var temp = Lib.Fmt.temperature(celsius);
                    var sky = WeatherText.describe(cc.condition);
                    weather = [sky.length() > 0 ? temp + " " + sky : temp, temp] as [String, String];
                }
            }
            _weather = weather;
            reads++;
        }
        return weather;
    }

    // A sun slot's count, [its font, as it is written]. With its hours it
    // names its minutes ("4h44m", "10h07m") and is wider than its column at
    // the slots' size: the first size that keeps its widest inside (every
    // digit as wide as the next), and under the smallest of the watch's own,
    // that one brought down to the column. Where the watch has no such size
    // a count of ten hours and more is its hours alone ("10h"), never its
    // minutes unnamed. Public for the tests.
    function countFit(dc as Dc, value as String, w as Number) as [FontType, String] {
        var n = value.length();
        var cut = value.find("h");
        if (n < 5 || cut == null) {
            return [Graphics.FONT_SMALL, value];
        }
        var widest = (n > 5) ? "00h00m" : "0h00m";
        var room = (w * SUN_COUNT).toNumber();
        var least = Graphics.FONT_XTINY;
        var font = Lib.Fmt.fitFont(dc, widest, [Graphics.FONT_SMALL, Graphics.FONT_TINY, least] as Array<FontType>, room);
        var wide = dc.getTextWidthInPixels(widest, font);
        if (wide > room) {
            var under = _countFont;
            if (under == null) {
                var px = dc.getFontHeight(least) * room / wide;
                under = Lib.Fmt.vectorFont("RobotoRegular", px, least);
                if (dc.getTextWidthInPixels(widest, under) > room) {
                    under = Lib.Fmt.vectorFont("RobotoRegular", px - 1, least);
                }
                _countFont = under;
            }
            font = under;
            if (n > 5 && dc.getTextWidthInPixels(widest, font) > room) {
                return [Graphics.FONT_SMALL, value.substring(0, cut + 1) as String];
            }
        }
        return [font, value];
    }

    // The next sun event only, counted down (a rising sun and "5h12m" before
    // sunrise, a setting one and "4h44m" during the day), with the moon's
    // phase beside it while the sun is down. Centred on cx.
    private function drawSunFooter(dc as Dc, cx as Number, y as Number, w as Number,
                                   textColor as ColorType, riseColor as ColorType, setColor as ColorType) as Void {
        var next = nextSun();
        if (next == null) {
            return;
        }
        var night = next[0];
        var font = Graphics.FONT_XTINY;
        var text = Lib.Sun.left(next[1], nowSeconds());
        var s = w * FOOTER_SUN_SIZE;
        var gap = (w * 0.018).toNumber();
        var moonR = (w * 0.022).toNumber();
        var moonSpace = night ? (2 * moonR + (w * 0.03).toNumber()) : 0;
        var x = cx - (moonSpace + sunWidth(s) + gap + dc.getTextWidthInPixels(text, font)) / 2;
        if (night) {
            Lib.Moon.draw(dc, x + moonR, y, moonR, Lib.Moon.phase(), GRAY, DIM);
            x += moonSpace;
        }
        drawSunTime(dc, x, y, night, text, s, gap, font, night ? riseColor : setColor, textColor);
    }

    // Lib.Icons.sun's width at size s: its horizon, end to end
    private function sunWidth(s as Float) as Number {
        return Math.ceil(s * 1.04).toNumber();
    }

    // A sun, rising for a sunrise and setting for a sunset (Lib.Icons.sun,
    // size s), and the time, never the word; left-aligned at x and centred
    // on y. Returns the width drawn.
    private function drawSunTime(dc as Dc, x as Number, y as Number, isRise as Boolean, text as String,
                                 s as Float, gap as Number, font as FontType,
                                 iconColor as ColorType, textColor as ColorType) as Number {
        var iw = sunWidth(s);
        dc.setColor(iconColor, Graphics.COLOR_TRANSPARENT);
        Lib.Icons.sun(dc, x + iw / 2.0, y.toFloat(), s, isRise);
        dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + iw + gap, y, font, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        return iw + gap + dc.getTextWidthInPixels(text, font);
    }

    // ------------------------------------------------------------- always-on

    private function drawAlwaysOn(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        // Walk a 5x5 grid of offsets, one step per minute (±12 px at 454)
        var off = Lib.Aod.offset(System.getClockTime().min, (w * 0.013).toNumber());
        var cx = w / 2 + off[0];
        var cy = h / 2 + off[1];

        // 2 px hairline ring in a quarter-brightness accent
        var ringR = w * 0.454;
        if (_ring == RING_DAYLIGHT) {
            var times = sunTimes();
            var rise = times[0];
            var set = times[1];
            if (rise != null && set != null && set > rise) {
                dc.setColor(Lib.Aod.dim(_accent), Graphics.COLOR_TRANSPARENT);
                Lib.Arcs.drawClockwise(dc, cx, cy, ringR, Lib.Sun.dialDegrees(rise), (set - rise) * 360.0 / 86400.0, 2);
            }
            var sun = Lib.Arcs.point(cx, cy, ringR, Lib.Sun.dialDegrees(nowSeconds()));
            dc.setPenWidth(2);
            dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(sun[0], sun[1], (w * 0.016).toNumber());
        } else {
            var fraction = ringFraction();
            if (fraction != null && fraction > 0.0) {
                dc.setColor(Lib.Aod.dim(_accent), Graphics.COLOR_TRANSPARENT);
                Lib.Arcs.drawClockwise(dc, cx, cy, ringR, 0, 360.0 * fraction, 2);
            }
        }

        // Short date, dim
        dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.29).toNumber() + off[1], Graphics.FONT_XTINY, dateText(false), center);

        // Hollow time: only the glyph outlines are lit
        Lib.Aod.drawHollowText(dc, cx, (h * 0.485).toNumber() + off[1],
            Graphics.FONT_NUMBER_MEDIUM, timeString(), GRAY, center);

        // Next sun event, dim
        var next = nextSun();
        if (next != null) {
            var font = Graphics.FONT_XTINY;
            var text = Lib.Sun.left(next[1], nowSeconds());
            var s = w * FOOTER_SUN_SIZE;
            var gap = (w * 0.018).toNumber();
            var x = cx - (sunWidth(s) + gap + dc.getTextWidthInPixels(text, font)) / 2;
            drawSunTime(dc, x, (h * 0.72).toNumber() + off[1], next[0], text, s, gap, font, DIM, DIM);
        }
    }

    // ---------------------------------------------------------------- shared

    private function timeString() as String {
        return Lib.Fmt.clock(nowSeconds());
    }

    // The time of day, the date, a slot's value and the next sun event are
    // read at draw time; the sample build answers for the screenshot
    (:live)
    private function nowSeconds() as Number {
        var clock = System.getClockTime();
        return clock.hour * 3600 + clock.min * 60;
    }

    (:sample)
    private function nowSeconds() as Number {
        return 14 * 3600 + 38 * 60;
    }

    (:live)
    private function dateText(long as Boolean) as String {
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        if (long) {
            return Lang.format("$1$ $2$ $3$", [info.day_of_week, info.day, info.month]).toUpper();
        }
        return Lang.format("$1$ $2$", [info.day_of_week, info.day]).toUpper();
    }

    (:sample)
    private function dateText(long as Boolean) as String {
        return long ? "FRI 31 OCT" : "FRI 31";
    }

    // The slot's value: the history and forecast readings and the sun's
    // times kept for the minute, the rest (heart rate, steps) as they are
    (:live)
    private function slotValue(i as Number, kind as Number) as String {
        var sun = Slots.sunIcon(kind);
        if (sun == 0 && kind != Slots.BODY_BATTERY && kind != Slots.STRESS && kind != Slots.HIGH_LOW) {
            return Slots.value(kind);
        }
        fresh();
        var text = _slotText[i];
        if (text == null) {
            // a sunrise or sunset from the minute's times the dial keeps (sunTimes)
            text = (sun != 0) ? Slots.sunText(sunTimes()[(sun > 0) ? 0 : 1], nowSeconds()) : Slots.value(kind);
            _slotText[i] = text;
            reads++;
        }
        return text;
    }

    // A settings change reads them all again
    (:live)
    private function forget() as Void {
        _readMinute = -1;
    }

    (:sample)
    private function forget() as Void {
    }

    // Forget the kept readings when the minute has turned
    (:live)
    private function fresh() as Void {
        var minute = Time.now().value() / 60;
        if (minute != _readMinute) {
            _readMinute = minute;
            _slotText = [null, null, null] as Array<String?>;
            _weather = null;
        }
    }

    (:sample)
    private function slotValue(i as Number, kind as Number) as String {
        switch (kind) {
            case Slots.HEART_RATE:   return "72";
            case Slots.STEPS:        return "6,214";
            case Slots.BODY_BATTERY: return "82";
            case Slots.CALORIES:     return "1,850";
            case Slots.FLOORS:       return "8";
            case Slots.DISTANCE:     return "3.4 mi";
            case Slots.STRESS:       return "28";
            case Slots.SUNRISE:      return Lib.Sun.left(7 * 3600 + 12 * 60, nowSeconds());
            case Slots.SUNSET:       return Lib.Sun.left(19 * 3600 + 22 * 60, nowSeconds());
            case Slots.CALENDAR:     return "15:30";
            case Slots.RECOVERY:     return "14h";
            case Slots.SLEEP:        return "82";
            case Slots.HIGH_LOW:     return "52/38°";
        }
        return "--";
    }

    (:live)
    private function nextSun() as [Boolean, Number]? {
        return Lib.Sun.next(sunTimes());
    }

    (:sample)
    private function nextSun() as [Boolean, Number]? {
        return [false, 19 * 3600 + 22 * 60] as [Boolean, Number];
    }

    private function numberProperty(key as String, fallback as Number) as Number {
        var value = Application.Properties.getValue(key);
        return (value instanceof Number) ? value : fallback;
    }
}
