import Toybox.Application.Properties;
import Toybox.Attention;
import Toybox.Audio;
import Toybox.Audio.Capture;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// The pages, turned with UP and DOWN
enum {
    SCREEN_LIVE,
    SCREEN_TREND,
    SCREEN_COUNT
}

// The app: the microphone runs while the app is on screen and every
// window of sound becomes a level; nothing is kept. LIVE is the number,
// big, in the colour of its band, with the danger range under it; TREND
// is the last two minutes; Calibrate (from the menu) adjusts the offset
// with UP and DOWN while showing the live number, for matching a phone
// meter. Every screen cues what each button does.
class SoundView extends WatchUi.View {

    private const GREEN = 0x34C759;
    private const AMBER = 0xFFB020;
    private const ORANGE = 0xFF6A1F;
    private const RED = 0xD0021B;
    private const ACCENT = 0x5AC8FA;
    private const WHITE = 0xF2F2F2;
    private const GRAY = 0x9A9A9A;
    private const DIM = 0x4A4A4A;
    private const BAND = 0x2A2A2A;

    private const STRIDE = 4;            // every fourth sample is decoded: 2,048 decodes take 6 ms in the simulator, so raise this first if the watchdog trips
    private const STALE_AFTER = 5;       // seconds without a window before the number dims
    private const DRAW_EVERY = 250;      // ms: the windows redraw the screen at most four times a second
    private const SCALE_LO = 30;         // the bar and the chart run from here
    private const SCALE_HI = 130;        // to here

    private const SCREEN_NAMES = ["LIVE", "TREND"] as Array<String>;

    private var _session as SoundSession = new SoundSession();
    private var _timer as Timer.Timer? = null;
    private var _screen as Number = SCREEN_LIVE;
    private var _calibrating as Boolean = false;
    private var _demo as Boolean = false;
    private var _demoTicks as Number = 0;
    private var _mic as SoundMic;
    private var _captureError as String? = null;   // for good: no microphone at all
    private var _seen as Number = 0;               // windows received since the app opened
    private var _lastStarts as Number = 0;         // the microphone's starts when the last window came
    private var _pending as Number = EVENT_NONE;   // a buzz to give on the next tick, never inside a callback
    private var _sinceStart as Number = 0;         // seconds since the app came on screen
    private var _sinceData as Number = 0;
    private var _lastDraw as Number = 0;           // System.getTimer() at the last redraw a window asked for
    (:debug) private var _logged as Number = 0;             // windows seen at the last status line
    private var _buzz as Boolean = true;
    private var _settingsLoaded as Boolean = false;

    private var _w as Number = 454;
    private var _h as Number = 454;
    private var _bandFit as Array<FontType> = [Graphics.FONT_SMALL] as Array<FontType>;   // the band's title, largest first
    private var _bigFont as FontType = Graphics.FONT_NUMBER_HOT;
    private var _valueFont as FontType = Graphics.FONT_NUMBER_MEDIUM;
    private var _lineFont as FontType = Graphics.FONT_SMALL;
    private var _limitFit as Array<FontType> = [Graphics.FONT_SMALL] as Array<FontType>;  // the daily limit, between two button words
    private var _statFit as Array<FontType> = [Graphics.FONT_TINY] as Array<FontType>;    // the two lines at the foot
    private var _labelFont as FontType = Graphics.FONT_XTINY;
    private var _cueFont as FontType = Graphics.FONT_XTINY;      // the button words
    private var _calFont as FontType = Graphics.FONT_XTINY;      // calibrating's last line, low on the screen
    private var _calMidFont as FontType = Graphics.FONT_XTINY;   // and its middle one, between the words by DOWN and BACK
    private var _calSpread as Float = 1.0;                       // calibrating's lines further apart, as their words grew
    // Lines fitted to their room, measured only when their words change (the
    // foot's when their length does: Roboto's digits are all one width)
    private var _fitKey as Array<String or Number> = ["", "", -1, -1] as Array<String or Number>;
    private var _fitFont as Array<FontType> = [Graphics.FONT_SMALL, Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_TINY] as Array<FontType>;
    private const FIT_BAND = 0;
    private const FIT_LIMIT = 1;
    private const FIT_STAT1 = 2;
    private const FIT_STAT2 = 3;

    function initialize() {
        View.initialize();
        _mic = new SoundMic(new MicPort(), method(:onWindow));
    }

    // Words sized for the wrist (Lib.Size): on a smaller screen the band's
    // title grows as far as the round edge leaves room for its words, the
    // lines and the foot by up to 15 %, the labels by up to 26 % (the
    // fēnix 8's pixels on the 360 px watches; the calibrating lines further
    // apart with them), the button words by 10 % (their place by the bezel);
    // a line near the rim or between two button words falls back to the size
    // it had. The number and the scale fill their room as before. On the
    // fēnix 8 every size is as it was.
    function onLayout(dc as Dc) as Void {
        var h = dc.getHeight();
        _w = dc.getWidth();
        _h = h;
        var bold = "RobotoCondensedBold";
        var regular = "RobotoCondensedRegular";
        _bandFit = [Lib.Fmt.wordFont(bold, h, 0.062, 0.062 * 1.35, Graphics.FONT_SMALL),
                    Lib.Fmt.wordFloor(bold, h, 0.062, 0.062 * 1.35, Graphics.FONT_SMALL),
                    Lib.Fmt.wordFont(bold, h, 0.062, 0.062, Graphics.FONT_SMALL)] as Array<FontType>;
        _bigFont = Lib.Fmt.vectorFont(bold, (h * 0.25).toNumber(), Graphics.FONT_NUMBER_HOT);
        _valueFont = Lib.Fmt.vectorFont(bold, (h * 0.125).toNumber(), Graphics.FONT_NUMBER_MEDIUM);
        _lineFont = Lib.Fmt.wordFont(regular, h, 0.072, 0.072 * 1.15, Graphics.FONT_SMALL);
        _limitFit = [_lineFont, Lib.Fmt.wordFont(regular, h, 0.072, 0.072, Graphics.FONT_SMALL)] as Array<FontType>;
        _statFit = [Lib.Fmt.wordFont(regular, h, 0.056, 0.056 * 1.15, Graphics.FONT_TINY),
                    Lib.Fmt.wordFloor(regular, h, 0.056, 0.056 * 1.15, Graphics.FONT_TINY),
                    Lib.Fmt.wordFont(regular, h, 0.056, 0.056, Graphics.FONT_TINY)] as Array<FontType>;
        _labelFont = Lib.Fmt.wordFont(regular, h, 0.046, 0.046 * 1.26, Graphics.FONT_XTINY);
        _cueFont = Lib.Fmt.wordFont(regular, h, 0.046, 0.046 * 1.10, Graphics.FONT_XTINY);
        _calSpread = Lib.Size.wordSize(h, 0.046, 0.046 * 1.26, Lib.Size.grow(h)) / (h * 0.046);
        if (_calSpread < 1.0) {
            _calSpread = 1.0;
        }
        var calFit = [_labelFont, Lib.Fmt.wordFloor(regular, h, 0.046, 0.046 * 1.26, Graphics.FONT_XTINY),
                      Lib.Fmt.wordFont(regular, h, 0.046, 0.046, Graphics.FONT_XTINY)] as Array<FontType>;
        _calFont = fitted(dc, "Not A-weighted, not a certified meter", calY(0.80), calFit, 0);
        // the middle line runs level with the words by DOWN and BACK (-1 and
        // DONE), whose black patches would cut it
        _calMidFont = Lib.Fmt.fitFont(dc, "UP and DOWN move it a decibel", calFit, (_w * 0.57).toNumber());
        _fitKey = ["", "", -1, -1] as Array<String or Number>;
    }

    // The largest of `fonts` whose words fit their room: the round screen's
    // width at the line's edge nearer the rim (4 px in from it), or `room`
    // when that is less
    private function fitted(dc as Dc, t as String, y as Number, fonts as Array<FontType>, room as Number) as FontType {
        var size = dc.getFontHeight(fonts[0]);
        var edge = y < _h / 2 ? y - size / 3 : y + size / 2;
        var chord = Lib.Size.chord(_w - 8, _h - 8, edge - 4, 0.0);
        return Lib.Fmt.fitFont(dc, t, fonts, (room > 0 && room < chord) ? room : chord);
    }

    // A line's font, fitted again only when its key (its words, or their length) changes
    private function fittedLine(dc as Dc, slot as Number, key as String or Number, t as String, y as Number,
                                fonts as Array<FontType>, room as Number) as FontType {
        if (!key.equals(_fitKey[slot])) {
            _fitKey[slot] = key;
            _fitFont[slot] = fitted(dc, t, y, fonts, room);
        }
        return _fitFont[slot];
    }

    // Calibrating's lines below the offset, further apart as their words grew
    // (as laid out on the fēnix 8)
    private function calY(y as Float) as Number {
        return (_h * y).toNumber() + ((_calSpread - 1.0) * (y - 0.665) * _h).toNumber();
    }

    function onShow() as Void {
        if (!_settingsLoaded) {
            reloadSettings();
        }
        startTimer();
        _sinceStart = 0;
        if (!_demo) {
            if (!(Toybox has :Audio) || !(Audio has :Capture)) {
                _captureError = "No microphone on this watch";
            } else {
                _mic.show();
            }
        }
        sample();
    }

    // The sample build (sample.jungle): the microphone never starts, the
    // session holds a made-up two minutes at about 62 dB, and the timer is
    // stopped so the picture stands still. Normal builds do nothing here.
    (:live)
    private function sample() as Void {
    }

    (:sample)
    private function sample() as Void {
        _mic.hide();
        _session.seedSample();
        _captureError = null;
        _sinceData = 0;
        _screen = sampleScreen();
        stopTimer();
    }

    // The screen the sample build opens on (an extra jungle picks the trend)
    (:sample, :shotlive)
    private function sampleScreen() as Number {
        return SCREEN_LIVE;
    }

    (:sample, :shottrend)
    private function sampleScreen() as Number {
        return SCREEN_TREND;
    }

    // Off screen (the menu counts): the microphone stops; the timer keeps
    // running while the app is open so a stop in progress is seen through
    function onHide() as Void {
        _mic.hide();
    }

    private function startTimer() as Void {
        if (_timer == null) {
            var timer = new Timer.Timer();
            timer.start(method(:onTick), 1000, true);
            _timer = timer;
        }
    }

    private function stopTimer() as Void {
        var timer = _timer;
        if (timer != null) {
            timer.stop();
            _timer = null;
        }
    }

    // The settings from the phone: the calibration offset and the buzz
    function reloadSettings() as Void {
        _settingsLoaded = true;
        _session.offset = offsetSetting().toFloat();
        _buzz = true;
        try {
            var v = Properties.getValue("Buzz");
            if (v instanceof Boolean) {
                _buzz = v;
            }
        } catch (e) {
        }
    }

    private function offsetSetting() as Number {
        try {
            var v = Properties.getValue("Calibration");
            if (v instanceof Number && v >= 50 && v <= 130) {
                return v;
            }
            if (v instanceof Float && v >= 50 && v <= 130) {
                return v.toNumber();
            }
        } catch (e) {
        }
        return 90;
    }

    // One window from the microphone. SoundMic calls this from its onData
    // and catches anything it throws; nothing here may touch the
    // microphone, buzz, or write to storage, and it must stay cheap: the
    // watch enforces a watchdog per callback that the simulator does not.
    // The first moments after every start read loud whatever the room
    // (about -13 dBFS in the first 4096 bytes on the watch), and the
    // session's half-second warm-up drops them.
    function onWindow(audioData as ByteArray, hertz as Number) as Void {
        if (_demo) {
            return;
        }
        var starts = _mic.starts;
        if (starts != _lastStarts) {
            _lastStarts = starts;
            _session.restarted();
        }
        var offset = SoundMeter.headerOffset(audioData);
        var samples = (audioData.size() - offset) / 2;
        if (samples < 1) {
            return;
        }
        var level = SoundMeter.dbfs(SoundMeter.rms(audioData, offset, STRIDE));
        var clipped = SoundMeter.lastMax >= SoundMeter.CLIP;
        _sinceData = 0;
        _seen++;
        var event = _session.addSamples(level, samples.toFloat() / (hertz > 0 ? hertz : 8000), clipped);
        if (event != EVENT_NONE) {
            _pending = event;
        }
        var now = System.getTimer();
        if (now - _lastDraw >= DRAW_EVERY) {
            _lastDraw = now;
            WatchUi.requestUpdate();
        }
    }

    // Once a second: the chart, the staleness, the demo's own sound, the
    // microphone's housekeeping and the log. Nothing may throw out of a
    // timer callback, so a fault is logged and the next tick tries again.
    function onTick() as Void {
        try {
            if (_demo) {
                for (var i = 0; i < 4; i++) {
                    react(_session.demoWindow(_demoTicks, 0.25));
                }
                _demoTicks++;
                _sinceData = 0;
            } else {
                _sinceData++;
                _sinceStart++;
            }
            _mic.tick();
            _session.tick();
            if (_pending != EVENT_NONE) {
                react(_pending);
                _pending = EVENT_NONE;
            }
            logStatus();
        } catch (e) {
            var m = e.getErrorMessage();
            SoundLog.say("sound: tick failed: " + (m == null ? "?" : m));
        }
        WatchUi.requestUpdate();
    }

    // A status line for the watch's log: the first seconds of sound, then
    // every ten minutes; a development build's only (SoundLog)
    (:release)
    private function logStatus() as Void {
    }

    (:debug)
    private function logStatus() as Void {
        if (_seen == _logged || (_sinceStart > 5 && _sinceStart % 600 != 0)) {
            return;
        }
        _logged = _seen;
        var l = _session.level;
        SoundLog.say("sound: " + _seen + " windows at " + _mic.hertz + " Hz, level "
            + (l == null ? "--" : l.format("%.1f")) + (_session.overRange() ? " (over range)" : "") + ", " + _mic.faults + " faults");
    }

    // The buzz as a line is crossed: short for 85, long for 100
    private function react(event as Number) as Void {
        if (!_buzz || event == EVENT_NONE) {
            return;
        }
        if (event == EVENT_LOUD) {
            buzz(pattern([600, 200, 600, 200, 600]));
        } else {
            buzz(pattern([250, 150, 250]));
        }
    }

    private function pattern(ms as Array<Number>) as Array<Attention.VibeProfile> {
        var out = [] as Array<Attention.VibeProfile>;
        for (var i = 0; i < ms.size(); i++) {
            out.add(new Attention.VibeProfile(i % 2 == 0 ? 100 : 0, ms[i]));
        }
        return out;
    }

    private function buzz(vibes as Array<Attention.VibeProfile>) as Void {
        if ((Toybox has :Attention) && (Attention has :vibrate)) {
            Attention.vibrate(vibes);
        }
    }

    // The last reading, for the glance (not the demo's), timed when its sound came
    private function remember() as Void {
        var l = _session.level;
        if (l != null && !_demo) {
            SoundStore.save(SoundMeter.whole(l), Time.now().value() - _sinceData, SoundMeter.name(l));
        }
    }

    function shutdown() as Void {
        _mic.exit();
        stopTimer();
        remember();
        if (_calibrating) {
            finishCalibrate();
        }
    }

    // The demo: the microphone off, a made-up two minutes behind, and a level that walks the bands
    function startDemo() as Void {
        _mic.hide();
        _demo = true;
        _demoTicks = 0;
        _session.seedDemo();
        _captureError = null;
        _screen = SCREEN_LIVE;
        _calibrating = false;
    }

    // The menu is still on screen here; onShow, when it closes, uses the microphone's data again
    function endDemo() as Void {
        _demo = false;
        _session.reset();
    }

    function demo() as Boolean {
        return _demo;
    }

    function listening() as Boolean {
        return _mic.phase == MIC_RUNNING;
    }

    function mic() as SoundMic {
        return _mic;
    }

    function session() as SoundSession {
        return _session;
    }

    function clearSession() as Void {
        _session.reset();
    }

    // Calibrate: UP and DOWN move the offset a decibel, BACK keeps it
    function calibrate() as Void {
        _calibrating = true;
    }

    function calibrating() as Boolean {
        return _calibrating;
    }

    function adjust(delta as Number) as Void {
        var v = SoundMeter.whole(_session.offset) + delta;
        if (v < 50) { v = 50; }
        if (v > 130) { v = 130; }
        setOffset(v);
    }

    function resetOffset() as Void {
        setOffset(90);
    }

    // Kept in memory while calibrating; written once, when calibrating ends
    private function setOffset(v as Number) as Void {
        _session.offset = v.toFloat();
    }

    function finishCalibrate() as Void {
        _calibrating = false;
        try {
            if (offsetSetting() != offset()) {
                Properties.setValue("Calibration", offset());
            }
        } catch (e) {
        }
    }

    function offset() as Number {
        return SoundMeter.whole(_session.offset);
    }

    function screen() as Number {
        return _screen;
    }

    function nextScreen() as Void {
        _screen = (_screen + 1) % SCREEN_COUNT;
    }

    function previousScreen() as Void {
        _screen = (_screen + SCREEN_COUNT - 1) % SCREEN_COUNT;
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (_calibrating) {
            drawCalibrate(dc);
        } else if (_screen == SCREEN_TREND) {
            drawTrend(dc);
            drawDots(dc);
        } else {
            drawLive(dc);
            drawDots(dc);
        }
        drawCues(dc);
    }

    // Green under 70, amber to 85, orange to 100, red past it
    function colour(db as Float) as Number {
        if (db < SoundMeter.BUSY) { return GREEN; }
        if (db < SoundMeter.RISK) { return AMBER; }
        if (db < SoundMeter.LOUD) { return ORANGE; }
        return RED;
    }

    // The band across the top of every screen
    private function drawBand(dc as Dc, text as String, textColour as Number) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var bandH = (h * 0.2).toNumber();
        dc.setColor(BAND, BAND);
        dc.fillRectangle(0, 0, w, bandH);
        dc.setColor(textColour, Graphics.COLOR_TRANSPARENT);
        var y = (bandH * 0.62).toNumber();
        dc.drawText(w / 2, y, fittedLine(dc, FIT_BAND, text, text, y, _bandFit, 0), text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Two dots at the foot, the current page bright
    private function drawDots(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var gap = (w * 0.04).toNumber();
        var x = w / 2 - gap * (SCREEN_COUNT - 1) / 2;
        var y = (h * 0.945).toNumber();
        for (var i = 0; i < SCREEN_COUNT; i++) {
            dc.setColor(i == _screen ? WHITE : DIM, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x + i * gap, y, i == _screen ? 5 : 3);
        }
    }

    private function fit(dc as Dc, text as String, font as FontType, width as Number) as String {
        var fitted = Graphics.fitTextToArea(text, font, width, Graphics.getFontHeight(font), true);
        return fitted == null ? text : fitted;
    }

    // Is the number worth believing right now
    private function stale() as Boolean {
        return !_demo && (_sinceData > STALE_AFTER || _mic.phase == MIC_DONE);
    }

    // What is going on with the microphone, for under "Listening" or a dim number
    private function waitingText() as String {
        return SoundMeter.waiting(_sinceStart);
    }

    private function drawLive(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var centre = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        drawBand(dc, _demo ? "DEMO" : "SOUND LEVEL", ACCENT);
        var level = _session.level;
        var error = _captureError != null ? _captureError : _mic.error;
        if (error != null && !_demo) {
            dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, (h * 0.45).toNumber(), _lineFont, fit(dc, error, _lineFont, (w * 0.8).toNumber()), centre);
            dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, (h * 0.58).toNumber(), _labelFont,
                _captureError != null ? "Demo is in the menu" : "Press BACK, then open it again", centre);
            return;
        }
        if (level == null) {
            dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, (h * 0.39).toNumber(), _valueFont, "Listening", centre);
            dc.drawText(cx, (h * 0.52).toNumber(), _statFit[0], fit(dc, waitingText(), _statFit[0], (w * 0.8).toNumber()), centre);
            drawScale(dc, null);
            return;
        }
        var dim = stale();
        var over = _session.overRange() && !dim;
        var tone = dim ? DIM : (over ? RED : colour(level));
        var number = SoundMeter.whole(level).toString();
        dc.setColor(tone, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.37).toNumber(), _bigFont, over ? number + "+" : number, centre);
        dc.setColor(dim ? GRAY : tone, Graphics.COLOR_TRANSPARENT);
        var line = dim ? waitingText() : (over ? "at least " + number + " dB · too loud to measure" : SoundMeter.describe(level));
        dc.drawText(cx, (h * 0.52).toNumber(), _lineFont, fit(dc, line, _lineFont, (w * 0.84).toNumber()), centre);
        drawScale(dc, level);
        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        // between the button words at four and eight o'clock: the size it had when the grown one is too wide
        var limit = SoundMeter.limit(level, over);
        var y = (h * 0.75).toNumber();
        var font = fittedLine(dc, FIT_LIMIT, limit, limit, y, _limitFit, (w * 0.55).toNumber());
        dc.drawText(cx, y, font, fit(dc, limit, font, (w * 0.84).toNumber()), centre);
        drawStats(dc, (h * 0.825).toNumber(), (h * 0.885).toNumber());
    }

    // "max 94 · avg 71 · 4 min" and "dose 12% while open"; "max 89+" and
    // "dose at least 12%" once part of it was louder than the microphone reads
    private function drawStats(dc as Dc, y1 as Number, y2 as Number) as Void {
        var cx = dc.getWidth() / 2;
        var centre = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var peak = _session.peak;
        var avg = _session.average();
        var over = _session.everClipped;
        dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
        var top = "max " + (peak == null ? "--" : SoundMeter.whole(peak).toString() + (over ? "+" : "")) + " · avg " + (avg == null ? "--" : SoundMeter.whole(avg).toString())
            + " · " + SoundMeter.spell(_session.seconds.toNumber());
        dc.drawText(cx, y1, fittedLine(dc, FIT_STAT1, top.length(), top, y1, _statFit, 0), top, centre);
        var dose = (over ? "dose at least " : "dose ") + doseText() + " while open";
        dc.drawText(cx, y2, fittedLine(dc, FIT_STAT2, dose.length(), dose, y2, _statFit, 0), dose, centre);
    }

    // The day's dose used so far, to a tenth under one percent
    private function doseText() as String {
        var d = _session.dosePercent;
        if (d < 0.05) {
            return "0%";
        }
        if (d < 10.0) {
            return d.format("%.1f") + "%";
        }
        return SoundMeter.whole(d) + "%";
    }

    // The bar: 30 to 130 dB in the bands' colours up to the level, dim past
    // it, a white mark at the level, the lines at 70, 85, 100 and 120 labelled
    private function drawScale(dc as Dc, level as Float?) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var x0 = (w * 0.17).toNumber();
        var x1 = (w * 0.83).toNumber();
        var y = (h * 0.615).toNumber();
        var thick = (h * 0.045).toNumber();
        var edges = [SCALE_LO, SoundMeter.BUSY, SoundMeter.RISK, SoundMeter.LOUD, SCALE_HI] as Array<Number>;
        var colours = [GREEN, AMBER, ORANGE, RED] as Array<Number>;
        var at = level == null ? SCALE_LO : SoundMeter.whole(level);
        if (at > SCALE_HI) { at = SCALE_HI; }
        if (at < SCALE_LO) { at = SCALE_LO; }
        var fillTo = scaleX(at, x0, x1);
        for (var i = 0; i < colours.size(); i++) {
            var a = scaleX(edges[i], x0, x1);
            var b = scaleX(edges[i + 1], x0, x1);
            dc.setColor(DIM, DIM);
            dc.fillRectangle(a, y - thick / 2, b - a, thick);
            if (fillTo > a) {
                dc.setColor(colours[i], colours[i]);
                dc.fillRectangle(a, y - thick / 2, (fillTo < b ? fillTo : b) - a, thick);
            }
        }
        var marks = [SoundMeter.BUSY, SoundMeter.RISK, SoundMeter.LOUD, SoundMeter.PAIN] as Array<Number>;
        var centre = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        for (var i = 0; i < marks.size(); i++) {
            var x = scaleX(marks[i], x0, x1);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.fillRectangle(x - 1, y - thick / 2, 2, thick);
            dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y + thick / 2 + (h * 0.035).toNumber(), _labelFont, marks[i].toString(), centre);
        }
        if (level != null) {
            dc.setColor(WHITE, WHITE);
            dc.fillRectangle(fillTo - 2, y - thick, 4, thick * 2);
        }
    }

    private function scaleX(db as Number, x0 as Number, x1 as Number) as Number {
        return x0 + ((x1 - x0) * (db - SCALE_LO)) / (SCALE_HI - SCALE_LO);
    }

    // The last two minutes, with the 70, 85 and 100 lines across it
    private function drawTrend(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var centre = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        drawBand(dc, "LAST 2 MIN", WHITE);
        var n = _session.trendCount();
        // the chart keeps clear of the cues at nine, eight and four o'clock
        var left = (w * 0.24).toNumber();
        var right = (w * 0.76).toNumber();
        var top = (h * 0.3).toNumber();
        var bottom = (h * 0.76).toNumber();
        var lo = SCALE_LO;
        var hi = SoundMeter.PAIN;
        var guides = [SoundMeter.BUSY, SoundMeter.RISK, SoundMeter.LOUD] as Array<Number>;
        var guideColours = [AMBER, ORANGE, RED] as Array<Number>;
        dc.setPenWidth(1);
        for (var i = 0; i < guides.size(); i++) {
            var y = bottom - ((bottom - top) * (guides[i] - lo)) / (hi - lo);
            dc.setColor(guideColours[i], Graphics.COLOR_TRANSPARENT);
            dc.drawLine(left, y, right, y);
            dc.drawText(left - (w * 0.01).toNumber(), y, _labelFont, guides[i].toString(), Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
        var have = 0;
        for (var i = 0; i < n; i++) {
            if (_session.trendAt(i) != null) {
                have++;
            }
        }
        if (have < 2) {
            dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, (h * 0.53).toNumber(), _lineFont, "Nothing yet", centre);
        } else {
            dc.setPenWidth(3);
            var px = -1;
            var py = -1;
            for (var i = 0; i < n; i++) {
                var v = _session.trendAt(i);
                if (v == null) {
                    px = -1;
                    continue;
                }
                var f = v as Float;
                var clamped = f < lo ? lo.toFloat() : (f > hi ? hi.toFloat() : f);
                var x = right - ((right - left) * (n - 1 - i)) / (SoundMeter.TREND_POINTS - 1);
                var y = bottom - (((bottom - top) * (clamped - lo)) / (hi - lo)).toNumber();
                dc.setColor(colour(f), Graphics.COLOR_TRANSPARENT);
                if (px >= 0) {
                    dc.drawLine(px, py, x, y);
                }
                px = x;
                py = y;
            }
            dc.setPenWidth(1);
        }
        drawStats(dc, (h * 0.825).toNumber(), (h * 0.885).toNumber());
    }

    // The live number again, and the offset under it, for matching a phone meter
    private function drawCalibrate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var centre = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        drawBand(dc, "CALIBRATE", WHITE);
        var level = _session.level;
        if (level == null) {
            dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, (h * 0.40).toNumber(), _valueFont, "Listening", centre);
            dc.drawText(cx, (h * 0.49).toNumber(), _labelFont, fit(dc, waitingText(), _labelFont, (w * 0.8).toNumber()), centre);
        } else {
            dc.setColor(stale() ? DIM : colour(level), Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, (h * 0.40).toNumber(), _bigFont, SoundMeter.whole(level).toString(), centre);
        }
        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.575).toNumber(), _lineFont, "offset " + offset() + " dB", centre);
        dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, calY(0.665), _labelFont, "Match a phone sound meter", centre);
        dc.drawText(cx, calY(0.715), _calMidFont, "UP and DOWN move it a decibel", centre);
        dc.drawText(cx, calY(0.80), _calFont, "Not A-weighted, not a certified meter", centre);
    }

    // What each button does right now
    function startCue() as String {
        return _calibrating ? "RESET" : "MENU";
    }

    function backCue() as String {
        return _calibrating ? "DONE" : "EXIT";
    }

    // UP names the page before, DOWN the page after; the first and last
    // pages leave the other side blank (the buttons still wrap round)
    function upCue() as String {
        if (_calibrating) {
            return "+1";
        }
        return _screen > 0 ? SCREEN_NAMES[_screen - 1] : "";
    }

    function downCue() as String {
        if (_calibrating) {
            return "-1";
        }
        return _screen < SCREEN_COUNT - 1 ? SCREEN_NAMES[_screen + 1] : "";
    }

    function cueAt(x as Number, y as Number) as Number {
        return Lib.Cues.at(x, y, _w, _h);
    }

    private function drawCues(dc as Dc) as Void {
        var side = _calibrating ? WHITE : GRAY;
        var sideArc = _calibrating ? WHITE : DIM;
        Lib.Cues.draw(dc, Lib.Cues.START, startCue(), _cueFont, _calibrating ? ACCENT : WHITE, _calibrating ? ACCENT : WHITE);
        Lib.Cues.draw(dc, Lib.Cues.BACK, backCue(), _cueFont, _calibrating ? GREEN : GRAY, _calibrating ? GREEN : GRAY);
        if (!upCue().equals("")) {
            Lib.Cues.draw(dc, Lib.Cues.UP, upCue(), _cueFont, sideArc, side);
        }
        if (!downCue().equals("")) {
            Lib.Cues.draw(dc, Lib.Cues.DOWN, downCue(), _cueFont, sideArc, side);
        }
    }
}

// Buttons: UP and DOWN turn the pages (or move the offset while
// calibrating), START opens the menu (or resets the offset), BACK leaves
// the app (or ends calibrating). A touch near a cue does what that
// button does; taps elsewhere do nothing.
class SoundDelegate extends WatchUi.BehaviorDelegate {

    private var _view as SoundView;

    function initialize(view as SoundView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onNextPage() as Boolean {
        if (_view.calibrating()) {
            _view.adjust(-1);
        } else {
            _view.nextScreen();
        }
        WatchUi.requestUpdate();
        return true;
    }

    function onPreviousPage() as Boolean {
        if (_view.calibrating()) {
            _view.adjust(1);
        } else {
            _view.previousScreen();
        }
        WatchUi.requestUpdate();
        return true;
    }

    // The behaviours are offered first; onSelect declines so the raw key
    // reaches onKey, and a touch reaches onTap, where it maps to a cue
    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        var key = evt.getKey();
        if (key == WatchUi.KEY_ENTER || key == WatchUi.KEY_START) {
            pressStart();
            return true;
        }
        return false;
    }

    function onSelect() as Boolean {
        return false;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        var c = evt.getCoordinates();
        var tap = _view.cueAt(c[0], c[1]);
        if (tap == Lib.Cues.TAP_START) {
            pressStart();
        } else if (tap == Lib.Cues.TAP_BACK) {
            if (!onBack()) {
                System.exit();
            }
        } else if (tap == Lib.Cues.TAP_UP) {
            onPreviousPage();
        } else if (tap == Lib.Cues.TAP_DOWN) {
            onNextPage();
        }
        return true;
    }

    function onMenu() as Boolean {
        openMenu();
        return true;
    }

    // A watch without a MENU button (Venu 4, vivoactive 6): a hold on the
    // screen stands in for it
    function onHold(evt as WatchUi.ClickEvent) as Boolean {
        if (Lib.Cues.hasMenu()) {
            return false;
        }
        openMenu();
        return true;
    }

    function onBack() as Boolean {
        if (_view.calibrating()) {
            _view.finishCalibrate();
            WatchUi.requestUpdate();
            return true;
        }
        return false;
    }

    function pressStart() as Void {
        if (_view.calibrating()) {
            _view.resetOffset();
            WatchUi.requestUpdate();
        } else {
            openMenu();
        }
    }

    function openMenu() as Void {
        var menu = new WatchUi.Menu2({:title => "Sound Level"});
        if (_view.demo()) {
            menu.addItem(new WatchUi.MenuItem("End demo", "back to the microphone", :enddemo, null));
        } else {
            menu.addItem(new WatchUi.MenuItem("Demo", "every band, made-up numbers", :demo, null));
        }
        menu.addItem(new WatchUi.MenuItem("Calibrate", "match a phone meter", :calibrate, null));
        menu.addItem(new WatchUi.MenuItem("Clear session", "max, average and dose", :clear, null));
        menu.addItem(Lib.News.item());
        WatchUi.pushView(menu, new SoundMenuDelegate(_view), WatchUi.SLIDE_UP);
    }
}

class SoundMenuDelegate extends WatchUi.Menu2InputDelegate {

    private var _view as SoundView;

    function initialize(view as SoundView) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (Lib.News.picked(id)) {
            return;
        }
        if (id == :demo) {
            _view.startDemo();
        } else if (id == :enddemo) {
            _view.endDemo();
        } else if (id == :calibrate) {
            _view.calibrate();
        } else if (id == :clear) {
            _view.clearSession();
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}
