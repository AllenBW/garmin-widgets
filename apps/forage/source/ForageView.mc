import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;
import Toybox.Weather;

// Forage: the date, the time in 24-hour form, what the bees are doing now
// with the temperature, when to open the hive, the next twelve hours as a
// strip of comb (capped: open the hive; honey: flying; empty: home; a drop:
// rain), and the beekeeper's year along the bottom of the bezel.
//
// Always-on: the hollow time and the verdict, dim, shifted each minute.
//
// The colours are a honey's and a hive's: the honey (Honey: clover, acacia,
// heather, buckwheat or manuka) is the capped cells, the flows on the bezel,
// the bee and the verdict; the time is cream, beeswax, smoke, propolis or
// lavender (TimeColor). Holding the time steps through the looks
// (Lib.Look): your colours, high visibility (the honey fluorescent, the
// text white), low light (ember and cream), and a honey a day; the date
// shows the look's name for a moment.
class ForageView extends WatchUi.WatchFace {

    private const CREAM = 0xF2ECE2;
    private const GRAY = 0x8A8A8A;
    private const DIM = 0x5A5A5A;
    private const TRACK = 0x262626;
    private const CELL = 0x3A3A3A;
    private const CYAN = 0x3EC6E0;
    // The honeys, one per Honey setting (Clover, Acacia, Heather, Buckwheat,
    // Manuka): [the capped wax, its rim, the honey, the verdict always-on];
    // the wax is the editor's swatch (Choices.HONEY)
    private const HONEYS = [
        [0xFFC94A, 0xFFE3A0, 0xB8730F, 0x7A5A20], [0xF0E06A, 0xF8F0B8, 0x9A8A2A, 0x6E6428],
        [0xF0A040, 0xF8CC90, 0xA0501E, 0x734D1F], [0xE08A3C, 0xF0BC88, 0x7A3E16, 0x6B4220],
        [0xE8B870, 0xF4DAB0, 0x96642A, 0x6F5835]
    ] as Array<[Number, Number, Number, Number]>;
    // The daily look: a honey a day, each with its time colour (Choices.TIME_COLOR)
    private const DAY_NAMES = ["CLOVER", "ACACIA", "HEATHER", "BUCKWHEAT", "MANUKA"] as Array<String>;
    private const PERSONA_TIMES = [0, 1, 4, 2, 3] as Array<Number>;

    // The colours as set and as the look has them
    private var _look as Number = Lib.Look.YOURS;
    private var _day as Number = 0;                // the day it was read on: a new day, a new daily look
    private var _wax as Number = 0xFFC94A;
    private var _rim as Number = 0xFFE3A0;
    private var _honey as Number = 0xB8730F;
    private var _dimHoney as Number = 0x7A5A20;
    private var _time as Number = CREAM;     // the time
    private var _cream as Number = CREAM;    // the temperature, today's dot, this hour's cell
    private var _gray as Number = GRAY;      // the date, the hive line, the season
    private var _dim as Number = DIM;        // an empty cell's hour
    private const WING = 0xB9B4AC;
    private const STALE = 3 * 3600;     // seconds: current conditions older than this are ignored

    private var _awake as Boolean = true;
    private var _burnIn as Boolean = false;
    private var _minute as Number = -1;
    private var _outlook as ForageOutlook = new ForageOutlook();
    private var _now as Number = BEES_UNKNOWN;
    private var _verdict as String = "";
    private var _sunKey as String = "";            // the day and place the sun times below are for
    private var _rise as Number? = null;           // seconds after today's midnight
    private var _set as Number? = null;
    private var _tomorrowRise as Number? = null;
    private var _temp as String = "";
    private var _windText as String = "";
    private var _date as String = "";
    private var _dayOfYear as Number = 1;

    // Words sized for the wrist (Lib.Fmt.wordFont): each a fraction of the
    // screen as laid out for the fēnix 8, grown on a smaller screen to at
    // most the room its line has (the _MOST, a fraction of h; an hour's
    // number to about its cell's radius, 0.044 w, which keeps the fēnix 8's
    // 16 px on the 360 px watch), and each line that could run out of room
    // fitted to it when its words change
    private const VERDICT = 0.072;
    private const VERDICT_MOST = 0.098;
    private const SMALL = 0.057;
    private const SMALL_MOST = 0.077;
    private const LABEL = 0.054;
    private const LABEL_MOST = 0.073;
    private const CELL_FONT = 0.036;
    private const CELL_MOST = 0.045;
    private const DATE_Y = 0.176;
    private const VERDICT_Y = 0.496;
    private const WINDOW_Y = 0.577;
    private const SEASON_Y = 0.85;

    private var _timeFont as FontType = Graphics.FONT_NUMBER_MEDIUM;
    private var _verdictFonts as Array<FontType> = [Graphics.FONT_TINY, Graphics.FONT_TINY] as Array<FontType>;   // grown, least
    private var _smallFonts as Array<FontType> = [Graphics.FONT_XTINY, Graphics.FONT_XTINY] as Array<FontType>;
    private var _labelFonts as Array<FontType> = [Graphics.FONT_XTINY, Graphics.FONT_XTINY] as Array<FontType>;
    private var _standbyFont as FontType = Graphics.FONT_XTINY;   // the always-on line, ungrown
    private var _cellFont as FontType = Graphics.FONT_XTINY;
    // Each fitted line: [its words, its font, its room], kept until its words change
    private var _dateFit as Array = ["", Graphics.FONT_XTINY, 0];
    private var _verdictFit as Array = ["", Graphics.FONT_TINY, 0, ""];   // and the reading beside the words
    private var _windowFit as Array = ["", Graphics.FONT_XTINY, 0];
    private var _seasonFit as Array = ["", Graphics.FONT_XTINY, 0];

    // How quickly the face lights, for the watch's log
    private var _log as Lib.Timing.Log;

    function initialize() {
        WatchFace.initialize();
        _log = new Lib.Timing.Log("Forage");
        _burnIn = Lib.Aod.required();
        reloadSettings();
    }

    // The honey and the time's colour from the phone app, the watch's menu
    // or the watch face editor, whichever was changed last (Choices.editor),
    // then the look
    function reloadSettings() as Void {
        var editor = Choices.editor();
        var honey = Choices.number(editor, "Honey", 0);
        var time = Choices.number(editor, "TimeColor", 0);
        _look = Lib.Look.mode();
        _day = Lib.Look.today();
        if (_look == Lib.Look.DAILY) {
            honey = Lib.Look.day(DAY_NAMES.size());
            time = PERSONA_TIMES[honey];
        }
        var h = HONEYS[(honey >= 0 && honey < HONEYS.size()) ? honey : 0];
        _wax = h[0];
        _rim = h[1];
        _honey = h[2];
        _dimHoney = h[3];
        _time = Choices.TIME_COLOR[(time >= 0 && time < Choices.TIME_COLOR.size()) ? time : 0];
        _cream = CREAM;
        _gray = GRAY;
        _dim = DIM;
        if (Lib.Look.bright(_look)) {
            _wax = Lib.Look.blaze(_look);
            _rim = Lib.Look.WHITE;
            _honey = Lib.Config.scale(_wax, 0.6);
            _dimHoney = Lib.Config.scale(_wax, 0.45);
            _time = Lib.Look.WHITE;
            _cream = Lib.Look.WHITE;
            _gray = Lib.Look.WHITE;
            _dim = GRAY;
        } else if (_look == Lib.Look.LOW) {
            _wax = Lib.Look.GLOW;
            _rim = 0xFFC890;
            _honey = 0x9A4A14;
            _dimHoney = 0x6A3A18;
            _time = Lib.Look.CREAM;
            _cream = Lib.Look.CREAM;
            _gray = 0x8A7A62;
        }
    }

    // The capped wax and the time's colour as drawn (the tests)
    function colors() as [Number, Number] {
        return [_wax, _time];
    }

    // Whether (x, y) is on the time or the date, above the readings, where
    // a hold steps to the next look
    function timeAt(x as Number, y as Number) as Boolean {
        return targetAt(x, y) == null;
    }

    function onLayout(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        // getVectorFont sizes a font by its whole height, about 1.17 ems
        _timeFont = Lib.Fmt.vectorFont("RobotoCondensedBold", (h * 0.33).toNumber(), Graphics.FONT_NUMBER_HOT);
        // Each as grown, and its least; where no word grew (the fēnix 8 at
        // the default text size) they are one font, and the always-on
        // line's is the hive line's, the plain fraction both
        var g = Lib.Size.grow(h);
        var verdict = Lib.Fmt.wordFont("RobotoCondensedBold", h, VERDICT, VERDICT_MOST, Graphics.FONT_TINY);
        var small = Lib.Fmt.wordFont("RobotoCondensedRegular", h, SMALL, SMALL_MOST, Graphics.FONT_XTINY);
        var label = Lib.Fmt.wordFont("RobotoCondensedRegular", h, LABEL, LABEL_MOST, Graphics.FONT_XTINY);
        _verdictFonts = [verdict, verdict] as Array<FontType>;
        _smallFonts = [small, small] as Array<FontType>;
        _labelFonts = [label, label] as Array<FontType>;
        _standbyFont = small;
        if (g > 1.0) {
            _verdictFonts[1] = Lib.Fmt.wordFloor("RobotoCondensedBold", h, VERDICT, VERDICT_MOST, Graphics.FONT_TINY);
            _smallFonts[1] = Lib.Fmt.wordFloor("RobotoCondensedRegular", h, SMALL, SMALL_MOST, Graphics.FONT_XTINY);
            _labelFonts[1] = Lib.Fmt.wordFloor("RobotoCondensedRegular", h, LABEL, LABEL_MOST, Graphics.FONT_XTINY);
        }
        if (g != 1.0) {
            _standbyFont = Lib.Fmt.standbyFont("RobotoCondensedRegular", h, SMALL, Graphics.FONT_XTINY);
        }
        _cellFont = Lib.Fmt.wordFont("RobotoCondensedBold", h, CELL_FONT, CELL_MOST, Graphics.FONT_XTINY);

        // Each line's room, the screen's width at its edge nearer the rim;
        // the season's, inside the year on the bezel
        var verdictH = dc.getFontHeight(_verdictFonts[0]) / 2;
        var smallH = dc.getFontHeight(_smallFonts[0]) / 2;
        var labelH = dc.getFontHeight(_labelFonts[0]) / 2;
        _dateFit = ["", _labelFonts[0], Lib.Size.chord(w, h, (h * DATE_Y).toNumber() - labelH, 0.04)];
        _verdictFit = ["", _verdictFonts[0], Lib.Size.chord(w, h, (h * VERDICT_Y).toNumber() - verdictH, 0.04), ""];
        _windowFit = ["", _smallFonts[0], Lib.Size.chord(w, h, (h * WINDOW_Y).toNumber() + smallH, 0.04)];
        var year = w * 0.476 - ((w * 0.011).toNumber() + 1) / 2.0 - w * 0.01;   // the year's inner edge, less a gap
        var dy = (h * SEASON_Y).toNumber() + labelH - h / 2;
        _seasonFit = ["", _labelFonts[0], (dy < year) ? (2 * Math.sqrt(year * year - dy * dy)).toNumber() : 0];
    }

    // The font `fit` keeps for `text`: the first of `fonts` that fits its
    // room, measured again only when the words change, not every frame, and
    // never where the fonts are one (nothing grew)
    private function fitted(dc as Dc, fit as Array, text as String, fonts as Array<FontType>) as FontType {
        if (fonts[0] == fonts[1]) {
            return fonts[0];
        }
        if (!text.equals(fit[0] as String)) {
            fit[0] = text;
            fit[1] = Lib.Fmt.fitFont(dc, text, fonts, fit[2] as Number);
        }
        return fit[1] as FontType;
    }

    function onUpdate(dc as Dc) as Void {
        if (_look == Lib.Look.DAILY && Lib.Look.today() != _day) {
            reloadSettings();                  // past midnight: the new day's look
        }
        var started = System.getTimer();
        refresh();
        _log.part = System.getTimer() - started;   // the readings: the face's costly part
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (!_awake && _burnIn) {
            drawAlwaysOn(dc);
        } else {
            drawActive(dc);
            _log.frame(started, true);
        }
    }

    function onEnterSleep() as Void {
        _awake = false;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        Lib.Device.woke();     // the wake's first frame takes the units as held
        _awake = true;
        _log.wake();
        WatchUi.requestUpdate();
    }

    // What a press and hold at (x, y) opens: the weather widget below the time
    function targetAt(x as Number, y as Number) as Complications.Type? {
        var h = Lib.Device.settings().screenHeight;
        return (y > h * 0.45) ? Complications.COMPLICATION_TYPE_CURRENT_WEATHER : null;
    }

    // ----------------------------------------------------------------- data

    // Once a minute: the weather now and the forecast into the outlook
    function refresh() as Void {
        var clock = System.getClockTime();
        var now = Time.now();
        if (now.value() / 60 == _minute) {
            return;
        }
        _minute = now.value() / 60;
        var nowSecs = clock.hour * 3600 + clock.min * 60;
        var dayStart = now.value() - (nowSecs + clock.sec);

        var info = Gregorian.info(now, Time.FORMAT_MEDIUM);
        _date = Lang.format("$1$ $2$ $3$", [info.day_of_week, info.month, info.day]).toUpper();
        var short = Gregorian.info(now, Time.FORMAT_SHORT);
        _dayOfYear = ForageModel.dayOfYear(short.month as Number, short.day);

        sunTimes(dayStart);
        var rise = _rise;
        var set = _set;
        var tomorrowRise = _tomorrowRise;

        var hours = [] as Array<ForageHour>;
        var current = null;
        var snowing = false;
        _temp = "";
        _windText = "";
        if (Toybox has :Weather) {
            if (Weather has :getHourlyForecast) {
                var forecast = Weather.getHourlyForecast();
                if (forecast != null) {
                    for (var i = 0; i < forecast.size(); i++) {
                        var f = forecast[i];
                        var when = f.forecastTime;
                        if (when != null) {
                            hours.add(new ForageHour(Lib.Fmt.wallSeconds(when.value(), dayStart), f.temperature, f.precipitationChance,
                                f.windSpeed, (f has :cloudCover) ? f.cloudCover : null, f.condition));
                        }
                    }
                }
            }
            // The conditions now, unless the phone has been away for hours
            var cc = Weather.getCurrentConditions();
            var seen = (cc != null) ? cc.observationTime : null;
            if (cc != null && (seen == null || now.value() - seen.value() < STALE)) {
                current = new ForageHour(nowSecs, cc.temperature, cc.precipitationChance, cc.windSpeed,
                    (cc has :cloudCover) ? cc.cloudCover : null, cc.condition);
                snowing = ForageModel.snow(cc.condition);
                var celsius = cc.temperature;
                if (celsius != null) {
                    _temp = Lib.Fmt.temperature(celsius) + (metricTemp() ? "C" : "F");
                }
                var wind = cc.windSpeed;
                if (wind != null) {
                    _windText = metricDistance()
                        ? Math.round(wind * 3.6).toNumber().toString() + " KM/H"
                        : Math.round(wind * 2.237).toNumber().toString() + " MPH";
                }
            }
        }
        _outlook = ForageModel.build(nowSecs, current, hours, rise, set, tomorrowRise,
            ForageModel.winter(short.month as Number));
        _now = _outlook.now;
        _verdict = (_now == BEES_RAIN && snowing) ? "SNOW, BEES HOME" : ForageModel.verdict(_now);
        sample();
    }

    // Nothing, or in a sample build (sample.jungle) a mild bright afternoon
    // in place of the live weather: Friday 31 October, 14:38, 66 °F with a
    // light breeze and hardly any rain chance, so the bees fly and the hive
    // can be opened until 16:00; cooling into the evening, night from 19:22
    (:live)
    private function sample() as Void {
    }

    (:sample)
    private function sample() as Void {
        _date = "FRI OCT 31";
        _dayOfYear = 304;
        var rise = 7 * 3600 + 12 * 60;
        var set = 19 * 3600 + 22 * 60;
        var now = 14 * 3600 + 38 * 60;
        var temps = [18.9, 18.5, 17.0, 15.0, 13.5, 11.0, 9.5, 8.5, 8.0, 7.5, 7.0, 6.5] as Array<Float>;
        var hours = [] as Array<ForageHour>;
        for (var k = 0; k < 12; k++) {
            hours.add(new ForageHour(14 * 3600 + k * 3600, temps[k], 10, 1.3, 30, 0));
        }
        _outlook = ForageModel.build(now, new ForageHour(now, 18.9, 10, 1.3, 30, 0), hours, rise, set, 86400 + rise + 60, false);
        _now = _outlook.now;
        _verdict = ForageModel.verdict(_now);
        _temp = Lib.Fmt.temperature(18.9) + (metricTemp() ? "C" : "F");
        _windText = metricDistance() ? "5 KM/H" : "3 MPH";
    }

    // Sunrise, sunset and tomorrow's sunrise as seconds after today's
    // midnight, worked out once a day (and again when the place changes):
    // the sun maths from the last known location, else the watch's own figures
    private function sunTimes(dayStart as Number) as Void {
        var where = Lib.Location.get();
        var key = dayStart.toString() + ((where != null) ? where[0].format("%.2f") + where[1].format("%.2f") : "");
        if (key.equals(_sunKey)) {
            return;
        }
        _sunKey = key;
        if (where == null) {
            var times = Lib.Sun.today();
            _rise = times[0];
            _set = times[1];
            _tomorrowRise = (_rise != null) ? _rise + 86400 : null;
            return;
        }
        var t = Lib.Solar.riseSet(where[0], where[1], dayStart);
        _rise = t[0];
        _set = t[1];
        _tomorrowRise = t[2];
    }

    // The clock, or in a sample build 14:38
    (:live)
    private function clockSeconds() as Number {
        var clock = System.getClockTime();
        return clock.hour * 3600 + clock.min * 60;
    }

    (:sample)
    private function clockSeconds() as Number {
        return 14 * 3600 + 38 * 60;
    }

    private function metricTemp() as Boolean {
        return Lib.Device.settings().temperatureUnits == System.UNIT_METRIC;
    }

    private function metricDistance() as Boolean {
        return Lib.Device.settings().distanceUnits == System.UNIT_METRIC;
    }

    // --------------------------------------------------------------- active

    private function drawActive(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(_gray, Graphics.COLOR_TRANSPARENT);
        var date = Lib.Look.shown() ? Lib.Look.title(_look, DAY_NAMES) : _date;
        dc.drawText(cx, (h * DATE_Y).toNumber(), fitted(dc, _dateFit, date, _labelFonts), date, center);
        dc.setColor(_time, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.335).toNumber(), _timeFont, ForageModel.clock24(clockSeconds()), center);

        drawVerdict(dc, cx, (h * VERDICT_Y).toNumber(), w);
        var window = ForageModel.windowText(_outlook);
        if (window.length() > 0) {
            dc.setColor(_gray, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, (h * WINDOW_Y).toNumber(), fitted(dc, _windowFit, window, _smallFonts), window, center);
        }
        drawComb(dc, cx, (h * 0.709).toNumber(), w * 0.044);
        dc.setColor(_gray, Graphics.COLOR_TRANSPARENT);
        var season = ForageModel.season(_dayOfYear);
        dc.drawText(cx, (h * SEASON_Y).toNumber(), fitted(dc, _seasonFit, season, _labelFonts), season, center);
        drawYear(dc, w, h);
    }

    // A bee, the verdict, then the temperature (or the wind when that is the reason), centred
    private function drawVerdict(dc as Dc, cx as Number, y as Number, w as Number) as Void {
        var words = _verdict;
        var flying = _now == BEES_FLY || _now == BEES_OPEN || _now == BEES_CLEANSE;
        var extra = (_now == BEES_WIND) ? _windText : _temp;
        var bee = (w * 0.058).toNumber();
        var gap = (w * 0.022).toNumber();
        // The whole line, bee and reading too, fitted to its room when its
        // words change: the first font it fits in, else the least
        if (_verdictFonts[0] == _verdictFonts[1]) {   // one font where nothing grew
            _verdictFit[1] = _verdictFonts[0];
        } else if (!words.equals(_verdictFit[0] as String) || !extra.equals(_verdictFit[3] as String)) {
            _verdictFit[0] = words;
            _verdictFit[3] = extra;
            _verdictFit[1] = _verdictFonts[_verdictFonts.size() - 1];
            for (var i = 0; i < _verdictFonts.size(); i++) {
                if (verdictWidth(dc, words, extra, flying, _verdictFonts[i], bee, gap) <= (_verdictFit[2] as Number)) {
                    _verdictFit[1] = _verdictFonts[i];
                    break;
                }
            }
        }
        var font = _verdictFit[1] as FontType;
        var total = verdictWidth(dc, words, extra, flying, font, bee, gap);
        var x = cx - total / 2;
        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        if (flying) {
            drawBee(dc, x + bee / 2, y, bee);
            x += bee + gap;
        }
        dc.setColor(flying ? _wax : _gray, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, words, left);
        x += dc.getTextWidthInPixels(words, font) + gap;
        if (extra.length() > 0) {
            dc.setColor(_cream, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, font, extra, left);
        }
    }

    // The verdict line's width in `font`: the bee when flying, the words, the reading
    private function verdictWidth(dc as Dc, words as String, extra as String, flying as Boolean,
                                  font as FontType, bee as Number, gap as Number) as Number {
        var total = dc.getTextWidthInPixels(words, font);
        if (flying) {
            total += bee + gap;
        }
        if (extra.length() > 0) {
            total += gap + dc.getTextWidthInPixels(extra, font);
        }
        return total;
    }

    // A bee seen from above, `size` wide: two pale wings, a striped body
    private function drawBee(dc as Dc, x as Number, y as Number, size as Number) as Void {
        var wing = size * 0.22;
        dc.setColor(WING, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x - size * 0.18, y - size * 0.3, wing);
        dc.fillCircle(x + size * 0.18, y - size * 0.3, wing);
        dc.setColor(_wax, Graphics.COLOR_TRANSPARENT);
        dc.fillEllipse(x, y, size * 0.45, size * 0.3);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        var stripe = (size * 0.09).toNumber() + 1;
        dc.fillRectangle(x - size * 0.1, y - size * 0.3, stripe, size * 0.6);
        dc.fillRectangle(x + size * 0.14, y - size * 0.27, stripe, size * 0.54);
    }

    // Twelve cells zig-zagging like comb, the current hour outlined
    private function drawComb(dc as Dc, cx as Number, cy as Number, r as Numeric) as Void {
        var o = _outlook;
        var pitch = 1.5 * r;
        var x0 = cx - pitch * 5.5;
        var dy = Math.sqrt(3) / 4 * r;
        var inner = r - 2;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        for (var k = 0; k < 12; k++) {
            var x = x0 + k * pitch;
            var y = cy + ((k % 2 == 0) ? -dy : dy);
            var kind = o.kinds[k];
            if (k == 0) {
                fillHex(dc, x, y, r + 1, _cream);
                fillHex(dc, x, y, r - 1, Graphics.COLOR_BLACK);
            }
            var label = _dim;
            if (kind == BEES_OPEN) {
                fillHex(dc, x, y, inner, _wax);
                fillHex(dc, x, y, inner - 4, _rim);
                fillHex(dc, x, y, inner - 5.5, _wax);
                label = Graphics.COLOR_BLACK;
            } else if (kind == BEES_FLY) {
                fillHex(dc, x, y, inner, _honey);
                label = Graphics.COLOR_BLACK;
            } else {
                fillHex(dc, x, y, inner, (kind == BEES_CLEANSE) ? _honey : CELL);
                fillHex(dc, x, y, inner - 2, Graphics.COLOR_BLACK);
            }
            if (kind == BEES_RAIN) {
                drawDrop(dc, x, y, r * 0.75);
            } else if (kind != BEES_UNKNOWN) {
                dc.setColor(label, Graphics.COLOR_TRANSPARENT);
                dc.drawText(x, y, _cellFont, ((o.hourStart / 3600 + k) % 24).format("%02d"), center);
            }
        }
    }

    // A flat-topped hexagon of radius r
    private function fillHex(dc as Dc, x as Numeric, y as Numeric, r as Numeric, color as ColorType) as Void {
        var pts = new [6] as Array<Graphics.Point2D>;
        for (var i = 0; i < 6; i++) {
            var a = Math.PI / 3 * i;
            pts[i] = [x + r * Math.cos(a), y + r * Math.sin(a)];
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(pts);
    }

    private function drawDrop(dc as Dc, x as Numeric, y as Numeric, size as Numeric) as Void {
        var r = size * 0.3;
        var cy = y + size * 0.18;
        dc.setColor(CYAN, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, cy, r);
        dc.fillPolygon([[x, y - size / 2], [x - r, cy - 1], [x + r, cy - 1]] as Array<Graphics.Point2D>);
    }

    // The year along the bottom of the bezel, January at the left, with the
    // nectar flows on it and a dot at today
    private function drawYear(dc as Dc, w as Number, h as Number) as Void {
        var cx = w / 2;
        var cy = h / 2;
        var r = w * 0.476;
        var pen = (w * 0.011).toNumber() + 1;
        dc.setPenWidth(pen);
        dc.setColor(TRACK, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, r, Graphics.ARC_COUNTER_CLOCKWISE, yearAngle(1), yearAngle(365));
        var flows = ForageModel.flows();
        for (var i = 0; i < flows.size(); i++) {
            dc.setColor(flows[i][2] ? _wax : _honey, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, cy, r, Graphics.ARC_COUNTER_CLOCKWISE, yearAngle(flows[i][0]), yearAngle(flows[i][1]));
        }
        var a = Math.toRadians(yearAngle(_dayOfYear));
        var x = cx + r * Math.cos(a);
        var y = cy - r * Math.sin(a);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, w * 0.013 + 2);
        dc.setColor(_cream, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, w * 0.013);
        dc.setPenWidth(1);
    }

    // Day of the year -> drawArc degrees (counter-clockwise from 3 o'clock):
    // 1 January at the lower left (224°), 31 December at the lower right (316°)
    private function yearAngle(day as Number) as Float {
        return 224.0 + 92.0 * (day - 1) / 364.0;
    }

    // ------------------------------------------------------------ always-on

    private function drawAlwaysOn(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var clock = System.getClockTime();
        var off = Lib.Aod.offset(clock.min, (w * 0.013).toNumber());
        var cx = w / 2 + off[0];
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        Lib.Aod.drawHollowText(dc, cx, (h * 0.375).toNumber() + off[1], _timeFont,
            ForageModel.clock24(clockSeconds()), GRAY, center);
        var line = _verdict;
        if (_temp.length() > 0) {
            line += " · " + _temp;
        }
        var flying = _now == BEES_FLY || _now == BEES_OPEN || _now == BEES_CLEANSE;
        dc.setColor(flying ? _dimHoney : DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.542).toNumber() + off[1], _standbyFont, line, center);
    }
}
