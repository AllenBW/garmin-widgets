import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// The full app: the level, the projection in large type, the charge-by
// date, a bar per day for the last week with the heavy day in orange, and
// the pace underneath. On the charger: the time until it is full and when
// that is, the battery as a bar, the charger's speed and what the charge so
// far is good for. Positions are fractions of the screen.
class BatteryView extends WatchUi.View {

    private const CYAN = 0x3EC6E0;
    private const GREEN = 0x5BD96A;
    private const WHITE = 0xF2F2F2;
    private const GRAY = 0xA8A8A8;

    private const TICK_MS = 10000;   // how often the charger is looked at while the app is open

    private var _orange as Number = 0xFF7A3D;
    private var _dim as Number = 0x7A7A7A;
    private var _track as Number = 0x262626;
    private var _summary as BatterySummary?;
    private var _heavy as Number? = null;
    private var _heavyHours as Float = 0.0;
    private var _hoursFor as Number? = null;     // the heavy day _heavyHours is for (its midnight)
    var walks as Number = 0;                     // how often it walked the activities (the tests)
    private var _bigFont as FontType = Graphics.FONT_LARGE;
    private var _textFont as FontType = Graphics.FONT_SMALL;
    private var _textFloor as FontType = Graphics.FONT_SMALL;
    private var _noteFont as FontType = Graphics.FONT_TINY;
    private var _noteFloor as FontType = Graphics.FONT_TINY;
    private var _labelFont as FontType = Graphics.FONT_XTINY;
    private var _timer as Timer.Timer?;
    private var _rows as Array<[Number, FontType, Number, String]>? = null;   // rows() for _rowsFor, fitted once
    private var _rowsFor as BatterySummary? = null;

    function initialize() {
        View.initialize();
    }

    function onLayout(dc as Dc) as Void {
        var h = dc.getHeight();
        // A MIP screen (64 colours, no burn-in) takes the nearest colour it
        // has: the orange would turn red, the day letters dark grey and the
        // charge bar's track black, so it gets three it can show. The
        // settings as Lib.Device keeps them, so the words' sizes below
        // (Lib.Size.grow) need not ask the watch again.
        var settings = Lib.Device.settings();
        if ((settings has :requiresBurnInProtection) && !settings.requiresBurnInProtection) {
            _orange = 0xFF5500;
            _dim = 0xAAAAAA;
            _track = 0x555555;
        }
        _bigFont = Lib.Fmt.vectorFont("RobotoCondensedBold", (h * 0.19).toNumber(), Graphics.FONT_LARGE);
        // Words sized for the wrist: grown on a smaller AMOLED screen and for
        // a larger text size (Lib.Size; the MIP watches as before), to no
        // more than their line's pitch; rows() fits each line to the round
        // screen, the fēnix 8's pixels (the floor) the least it takes
        _textFont = Lib.Fmt.wordFont("RobotoCondensedRegular", h, 0.075, 0.105, Graphics.FONT_XTINY);
        _textFloor = Lib.Fmt.wordFloor("RobotoCondensedRegular", h, 0.075, 0.105, Graphics.FONT_XTINY);
        _noteFont = Lib.Fmt.wordFont("RobotoCondensedRegular", h, 0.062, 0.09, Graphics.FONT_XTINY);
        _noteFloor = Lib.Fmt.wordFloor("RobotoCondensedRegular", h, 0.062, 0.09, Graphics.FONT_XTINY);
        _labelFont = Lib.Fmt.wordFont("RobotoCondensedBold", h, 0.055, 0.08, Graphics.FONT_XTINY);
        _rows = null;
    }

    function onShow() as Void {
        refresh();
        var timer = new Timer.Timer();
        timer.start(method(:onTick), TICK_MS, true);
        _timer = timer;
    }

    function onHide() as Void {
        var timer = _timer;
        if (timer != null) {
            timer.stop();
        }
        _timer = null;
    }

    // On the charger the screen counts down, and the charge is timed more
    // finely than the background can; plugging in or out changes the screen
    function onTick() as Void {
        var s = _summary;
        if (BatteryCharge.reading()[1] || (s != null && s.charging)) {
            refresh();
            WatchUi.requestUpdate();
        }
    }

    function refresh() as Void {
        BatteryCharge.check();
        show(BatteryModel.current());
    }

    // Draw this summary (the tests' way to every state)
    function show(s as BatterySummary) as Void {
        _summary = s;
        _rows = null;
        _heavy = BatteryModel.heavyDay(s);
        var heavy = _heavy;
        // the heavy day's hours of activity walk up to 100 of the watch's
        // activities (a second on some watches): asked once for a day, and
        // never on the charger, whose screen doesn't show them and which
        // shows a new summary every TICK_MS
        if (heavy != null && !s.charging && _hoursFor != s.dayStarts[heavy]) {
            _heavyHours = BatteryActivity.hoursOn(s.dayStarts[heavy]);
            _hoursFor = s.dayStarts[heavy];
            walks++;
        }
    }

    function onUpdate(dc as Dc) as Void {
        var s = _summary;
        if (s == null) {
            refresh();
            s = _summary as BatterySummary;
        }
        var w = dc.getWidth();
        var h = dc.getHeight();
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        var lines = rows(dc, s);
        for (var i = 0; i < lines.size(); i++) {
            var line = lines[i];
            dc.setColor(line[2], Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, line[0], line[1], line[3], center);
        }
        if (s.charging) {
            drawCharge(dc, s, w, h);
        } else {
            drawBars(dc, s, w, h);
        }
    }

    // Every line of words on the screen, top to bottom: its height, font,
    // colour and text. Each is fitted to its room (fitted) once for each
    // summary shown, not at every update.
    function rows(dc as Dc, s as BatterySummary) as Array<[Number, FontType, Number, String]> {
        var kept = _rows;
        if (kept != null && _rowsFor == s) {
            return kept;
        }
        var h = dc.getHeight();
        var headY = (h * 0.275).toNumber();
        var headline = BatteryText.headline(s);
        var line = BatteryText.chargeLine(s);
        var brief = BatteryText.shortLine(s);
        // "1h 07m to full" is wider than the screen at its height: the time
        // stays in large type and "to full" starts the line under it
        if (BatteryText.splits(s) && dc.getTextWidthInPixels(headline, _bigFont) > room(dc, headY, _bigFont)) {
            headline = BatteryText.countdown(s);
            line = BatteryText.toFullLine(s);
            brief = line;
        }
        var words = [_textFont, _textFloor] as Array<FontType>;
        var notes = [_noteFont, _noteFloor] as Array<FontType>;
        // on the charger the green and the headline say so where "CHARGING
        // 64%" has no room (the 360 px watches)
        var level = s.level.toString() + "%";
        var out = [
            fitted(dc, (h * 0.135).toNumber(), words, s.charging ? GREEN : CYAN, BatteryText.title(s, level), level, false),
            [headY, _bigFont, WHITE, headline],
            fitted(dc, (h * 0.405).toNumber(), words, GRAY, line, brief, false)
        ] as Array<[Number, FontType, Number, String]>;
        if (s.charging) {
            var speed = BatteryText.speedLine(s);
            out.add(fitted(dc, (h * 0.745).toNumber(), words, GREEN, speed, speed, false));
            var lasts = BatteryText.lastsLine(s);
            if (!s.full && lasts.length() > 0) {
                out.add(fitted(dc, (h * 0.845).toNumber(), notes, GRAY, lasts + " now", lasts, false));
            }
        } else {
            var pace = BatteryText.paceLine(s);
            out.add(fitted(dc, (h * 0.815).toNumber(), words, GRAY, pace, pace, false));
            // the heavy day's hours of activity go where the line has no room
            // for them (the Forerunner 255's system font runs wide)
            out.add(fitted(dc, (h * 0.895).toNumber(), notes, _orange,
                           BatteryText.heavyLine(s, _heavy, _heavyHours), BatteryText.heavyLine(s, _heavy, 0.0), true));
        }
        _rows = out;
        _rowsFor = s;
        return out;
    }

    // A line of words at height `y`: `text` in the first of `fonts` (the
    // word grown for the wrist, then the floor) that fits its room, else
    // `brief` in the first that fits, else `brief` in the last. `low`: the
    // heavy day's line, whose room is lowRoom.
    private function fitted(dc as Dc, y as Number, fonts as Array<FontType>, colour as Number, text as String,
                            brief as String, low as Boolean) as [Number, FontType, Number, String] {
        var texts = text.equals(brief) ? [text] as Array<String> : [text, brief] as Array<String>;
        for (var k = 0; k < texts.size(); k++) {
            for (var i = 0; i < fonts.size(); i++) {
                var f = fonts[i];
                if (dc.getTextWidthInPixels(texts[k], f) <= (low ? lowRoom(dc, y, f) : room(dc, y, f))) {
                    return [y, f, colour, texts[k]];
                }
            }
        }
        return [y, fonts[fonts.size() - 1], colour, brief];
    }

    // The width a line in `font` centred at `y` has on the round screen: the
    // chord where the line's box comes nearest the rim, less 3 % of the
    // screen each side
    function room(dc as Dc, y as Number, font as FontType) as Number {
        var r = dc.getWidth() / 2.0;
        var off = (y - dc.getHeight() / 2.0).abs() + dc.getFontHeight(font) / 2.0;
        if (off >= r) {
            return 0;
        }
        return (2.0 * Math.sqrt(r * r - off * off) - dc.getWidth() * 0.06).toNumber();
    }

    // The heavy day's line, the lowest: 60 % of the screen, as it always
    // had, but no wider than the round screen where its letters stand
    // (their baseline), as a line grown for the wrist ran past the rim on
    // the 390 px watches. On the fēnix 8 that is 256 px of the 272, more
    // than its longest line takes.
    function lowRoom(dc as Dc, y as Number, font as FontType) as Number {
        var w = dc.getWidth();
        var foot = y - dc.getFontHeight(font) / 2 + Graphics.getFontAscent(font);
        var rim = Lib.Size.chord(w, dc.getHeight(), foot, 0.0);
        var most = (w * 0.6).toNumber();
        return (rim < most) ? rim : most;
    }

    // The battery as a bar, filled to the level
    private function drawCharge(dc as Dc, s as BatterySummary, w as Number, h as Number) as Void {
        var barW = (w * 0.62).toNumber();
        var barH = (h * 0.11).toNumber();
        var x = (w - barW) / 2;
        var y = (h * 0.52).toNumber();
        var r = barH / 4;
        dc.setColor(_track, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x, y, barW, barH, r);
        var fill = barW * s.level / 100;
        if (fill < 2 * r) {
            fill = 2 * r;
        }
        dc.setColor(GREEN, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x, y, fill, barH, r);
    }

    // One bar per day, oldest on the left; 4 px per percent at 454, capped
    private function drawBars(dc as Dc, s as BatterySummary, w as Number, h as Number) as Void {
        var days = BatteryModel.DAYS;
        var step = (w * 0.085).toNumber();
        var barW = (w * 0.056).toNumber();
        var x0 = w / 2 - (step * (days - 1)) / 2 - barW / 2;
        var base = (h * 0.675).toNumber();
        var maxH = (h * 0.19).toNumber();
        var perPercent = h * 0.0088;
        var heavy = _heavy;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        for (var i = 0; i < days; i++) {
            var x = x0 + i * step;
            var drain = s.drains[i];
            if (drain == null) {
                dc.setColor(_track, Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(x, base - 3, barW, 3);
            } else {
                var barH = (drain * perPercent).toNumber();
                if (barH > maxH) {
                    barH = maxH;
                }
                if (barH < 3) {
                    barH = 3;
                }
                dc.setColor((heavy != null && heavy == i) ? _orange : CYAN, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(x, base - barH, barW, barH, 3);
            }
            dc.setColor(_dim, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + barW / 2, base + (h * 0.05).toNumber(), _labelFont, s.labels[i], center);
        }
    }
}

// Select (or tap) logs a sample right away: handy on the first day, and for
// checking the service on a watch.
class BatteryDelegate extends WatchUi.BehaviorDelegate {

    private var _view as BatteryView;

    function initialize(view as BatteryView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    // MENU (a hold on the Venu 4 and vivoactive 6): this version and what it brought
    function onMenu() as Boolean {
        Lib.News.show();
        return true;
    }

    function onSelect() as Boolean {
        BatteryLog.recordNow();
        _view.refresh();
        WatchUi.requestUpdate();
        return true;
    }
}
