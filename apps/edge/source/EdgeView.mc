import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// One tube of a strike (Lib.Strike): a numeral, both its lights as one, or
// the date. Where the watch tints bitmaps it carries its own two pictures,
// its halo and its core in their colours on nothing, made once when the
// strike begins; where it draws from fonts (:plain), the digit or the text
// and where it stands.
class EdgeTube {
    var halo as BufferedBitmap? = null;
    var core as BufferedBitmap? = null;
    var haloRef as BufferedBitmapReference? = null;
    var coreRef as BufferedBitmapReference? = null;
    var digit as Number;       // 0 to 9, or -1 for the date
    var text as String;        // the date's text
    var titled as Boolean = false;     // a look's name, in its lines (lines), not the date
    var x as Number;           // the digit's box, or the date's line
    var y as Number;
    var seed as Number;
    var from as Number;        // the motion clock when it is struck, or began to die
    var dying as Boolean;
    var corePercent as Number = 0;
    var haloPercent as Number = 0;

    function initialize(digit_ as Number, text_ as String, x_ as Number, y_ as Number, seed_ as Number, from_ as Number, dying_ as Boolean) {
        digit = digit_;
        text = text_;
        x = x_;
        y = y_;
        seed = seed_;
        from = from_;
        dying = dying_;
    }
}

// Edge: enormous numerals that are not drawn at all. Only their edges
// catch the light, as a figure does between two signs: the hours' tube on
// the edges facing the upper left, the minutes' on those facing the lower
// right, the hours over the minutes, left of centre; the date to their
// right in thin tube in the details' colour.
//
// Everything lit is a tube of one width with round ends, and a lit tube is
// a halo in its colour under a core washed toward white (Lib.Neon). The
// watch cannot blur, so the halos are baked: designs/gen_edge.py draws each
// digit's tubes (designs/edge_runs.py), their halos and the date's
// lettering as white bitmaps whose alpha is the mask, at this screen's
// size, and drawBitmap2's tint colours them, so any tube of the chart
// works. (A bitmap font's mask has four levels at most: steps in a halo.)
// The lit face is laid into a bitmap when the minute, the look or the
// title changes and an update is one blit.
//
// How it stays quick (as Edge Pro): each numeral on
// screen and the date are made once into two small pictures in their
// colours (a strike's EdgeTube) and kept, so the face is laid from them
// with ten plain draws and a minute or a wake loads nothing but a changed
// digit (it loaded ten sheets and tinted some fifty draws each time); a
// struck tube becomes the kept one and a dying one is drawn from the old.
// Where the pool refuses, the sheets as before, logged, tried again a
// minute on. A wake with nothing changed draws nothing again.
//
// What a start waits for is the watch decoding a sheet, which it does when
// the sheet is first drawn and by the sheet's pixels (some 8 ms and 1.2 ms
// a thousand pixels on the fenix 8; the eight sheets of four numerals were
// 0.7 s in one frame). So:
// - a start shows the time at once and then lights it. Its first frame is
//   the numerals as standby's thin tubes, where the lit ones will stand:
//   a font, nothing decoded, no bitmap made. Then one piece of work a
//   frame: a numeral's two sheets decoded, once, into its kept pictures,
//   and that numeral lit while the rest stay thin; then the date's; those
//   frames are drawn straight to the screen (a picture costs a quarter
//   there of what it does into a bitmap), and the lit face's bitmap is laid
//   on the frame after the last, from the kept pictures. A new look, or a
//   minute nothing strikes, lights the same way;
// - the halos' sheets are at half size, a quarter of the pixels, drawn at
//   twice that and smoothed (numeral, letters): a blur has nothing finer
//   in it. The cores are as large as they are drawn, in cells that hold
//   the tube and no more.
//
// The Forerunner 165 and 70 cannot tint a bitmap, and their bitmaps keep
// one bit of alpha. For them (the functions marked :plain; monkey.jungle)
// everything is a font: a halo is three layers of four levels each, drawn
// in the tube's colour at Layout.LAYERS percent, dithered offline so the
// three make one smooth halo (designs/preview_edge.py, layered). Their
// start is the thin tubes too, then the lit face whole from the fonts.
//
// The strike (Lib.Strike): on a wake, a numeral that changed since the face
// was last seen lit flickers on as a tube lights, and the date if the day
// changed; when the minute turns while the face is awake the old numeral
// dies first and the new one is struck in its place. A numeral's two
// lights share one seed, so it comes on as one, and neighbours differ.
// While a strike runs the steady tubes stay in the bitmap and each struck
// numeral is two pictures of its own (its halo and its core, both lights,
// composed once as the strike begins), drawn each frame with a grey tint
// at the strike's brightness: two blits a numeral, nothing loaded. The
// frames come from Lib.Motion's pacer, which starts a timer only once the
// face is known to be awake. Standby never animates.
//
// Holding the face steps through the looks (Lib.Look), the look's name
// standing in for the date for a moment, bent from the same tube.
//
// Standby (always-on): the thin tubes alone, no halo and no date, in
// Lib.Neon.standby's colours, shifted each minute (Lib.Aod); 4 to 6 % of
// the screen lit (designs/preview_edge.py prints it).
class EdgeView extends WatchUi.WatchFace {

    private const DAYS = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"] as Array<String>;
    // A digit's glyphs in the fonts: its tubes facing the upper left, and the lower right
    private const UPPER = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"] as Array<String>;
    private const LOWER = ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J"] as Array<String>;
    private const LEFT = Graphics.TEXT_JUSTIFY_LEFT;
    private const FRAME = 50;          // ms between a strike's frames
    private const MOST_FRAMES = 4;     // a stall moves the strike on by this many at most
    private const DATE = 4;            // the date's place among the hidden, and its seed

    private var _w as Number = 0;                 // the screen's width (onLayout: the watch's settings are 27 ms to ask)
    private var _t as Array<Number> = [] as Array<Number>;            // Layout's table for this screen
    private var _adv as Array<Number> = [] as Array<Number>;          // the digits' advances
    private var _letterAdv as Array<Number> = [] as Array<Number>;    // the lettering's
    private var _hours as String = "";
    private var _minutes as String = "";
    private var _date as String = "";
    private var _minute as Number = -1;           // the clock's minute when last read
    private var _fixed as Boolean = false;        // the tests' time: the clock is not read
    private var _colors as Array<Number> = [0, 0, 0] as Array<Number>;   // the hours', the minutes', the details' tube
    private var _look as Number = Lib.Look.YOURS;
    private var _day as Number = 0;               // the daily look's day
    private var _awake as Boolean = true;
    private var _burnIn as Boolean = false;
    private var _titled as Boolean = false;
    private var _dirty as Boolean = true;         // the lit face's bitmap is out of date
    private var _ref as BufferedBitmapReference? = null;
    private var _lit as BufferedBitmap? = null;   // held itself: the pool purges a bitmap nothing holds
    private var _noBitmap as Boolean = false;     // the pool had no room: draw the lit face each update, and nothing strikes,
    private var _noBitmapAt as Number = 0;        // till _again has passed
    private var _again as Number = 300000;        // ms, twice as long after each time it left no room for the pictures
    private var _thin as FontType? = null;

    // The strike
    private var _pacer as Lib.Motion.Pacer;
    private var _motion as Number = 0;            // ms of drawn frames: the strike's clock
    private var _step as Number? = null;          // the tests' frame, in ms
    private var _shown as Array<String>? = null;  // the hours, the minutes and the date as last drawn lit
    private var _seen as Array<String>? = null;   // and as they stood when the face last slept
    private var _waking as Boolean = false;
    private var _met as Boolean = false;          // this wake's first frame was drawn before the changed numerals' pictures were made
    private var _is24 as Boolean = false;
    private var _ask as Number = 0;               // a wake: 2 until its first frame (drawn with the settings as last known), 1 until they are asked for afresh (a start's first frame too)
    private var _tubes as Array<EdgeTube> = [] as Array<EdgeTube>;    // struck or dying now
    private var _hidden as Array<Boolean> = [false, false, false, false, false] as Array<Boolean>;   // left out of the bitmap: they are _tubes
    private var _until as Number = 0;             // the motion clock when the strike is over
    (:plain)
    private var _fonts as Array<FontType> = [] as Array<FontType>;    // a :plain watch's fonts, held while a strike runs
    (:debug) private var _frames as Number = 0;            // the strike's frames so far, their drawing time and the slowest (the log's)
    (:debug) private var _since as Number = 0;
    (:debug) private var _drawn as Number = 0;
    (:debug) private var _slowest as Number = 0;
    // The numerals on screen and the date, each kept as a strike's tube's
    // two pictures in its colours (by place: the hours' two, the minutes' two)
    private var _kept as Array<EdgeTube?> = [null, null, null, null] as Array<EdgeTube?>;
    private var _words as EdgeTube? = null;
    (:tinted)
    private const RETRY = 60000;                  // ms: pictures the pool had no room for are tried again after this
    (:tinted)
    private var _noPics as Boolean = false;
    (:tinted)
    private var _picsFailed as Number = 0;
    (:tinted)
    private var _noWords as Boolean = false;
    (:tinted)
    private var _wordsFailed as Number = 0;
    private var _late as Boolean = true;          // a start's first frame: the thin tubes, and nothing decoded
    private var _lays as Number = 0;              // how often the lit face's bitmap was laid (the tests')
    private var _loads as Number = 0;             // and how many sheets were loaded
    (:tinted)
    private var _ids as Array<ResourceId>? = null;                    // the sheets' (sheet)
    (:tinted)
    private var _twice as Graphics.AffineTransform? = null;           // a half-size halo's way to the screen (soft)
    (:tinted)
    private var _spare as Array<Number>? = null;                      // the largest sheet's size (ready)
    private var _log as Lib.Timing.Log;           // how quickly it lights, for the watch's log

    function initialize() {
        _log = new Lib.Timing.Log("Edge");
        WatchFace.initialize();
        _burnIn = Lib.Aod.required();
        _pacer = new Lib.Motion.Pacer(FRAME, MOST_FRAMES);
        reloadSettings();
    }

    function reloadSettings() as Void {
        _look = Lib.Look.mode();
        _colors = Lib.Neon.colors(_look);
        _day = Lib.Look.today();
        settle();       // a strike's pictures are in the old colours
        recolor();
    }

    // The kept pictures are in the old colours
    private function recolor() as Void {
        _kept = [null, null, null, null] as Array<EdgeTube?>;
        _words = null;
        _dirty = true;
    }

    // Every bitmap let go, and the face drawn straight to the screen from
    // here: there may be room for its pictures without them
    private function letGo() as Void {
        settle();
        recolor();
        _lit = null;
        _ref = null;
        _again = (_noBitmap || _again > 20000000) ? _again : _again * 2;
        _noBitmap = true;
        _noBitmapAt = System.getTimer();
    }

    function onLayout(dc as Dc) as Void {
        _w = dc.getWidth();
        _t = Layout.table(_w);
        _adv = Layout.advances(_w);
        _letterAdv = Layout.letters(_w);
        _late = true;
        _dirty = true;
    }

    // ------------------------------------------------------------ state

    private function refresh() as Void {
        var clock = System.getClockTime();
        var set = null;
        if (_ask == 1 && !_waking && _tubes.size() == 0) {
            // The wake is over: the settings afresh, and the time again if
            // 12 or 24 hours was changed while the face slept
            _ask = 0;
            set = Lib.Device.settings();
            if (set.is24Hour != _is24) {
                _minute = -1;
            }
        }
        if (clock.min == _minute || _fixed) {
            return;
        }
        _minute = clock.min;
        var was = _hours + ":" + _minutes + ":" + _date;
        var hour = clock.hour;
        if (_ask == 2) {
            // A wake's first frame: the watch takes 27 ms and more to say
            // what it said a minute ago (Lib.Device)
            _ask = 1;
            set = Lib.Device.last();
        } else if (set == null && _late) {
            // A start's first frame: 12 or 24 hours as the last run kept
            // it (Lib.Device.flag), and asked afresh in a frame after, as
            // a wake's are
            _ask = 1;
        } else if (set == null) {
            // Asleep, as last known too: asked after a pause the watch took
            // 170 to 190 ms to answer, and standby asked every minute
            set = _awake ? Lib.Device.settings() : Lib.Device.last();
        }
        _is24 = (set != null) ? set.is24Hour : Lib.Device.flag(Lib.Device.IS24);
        if (_is24) {
            _hours = hour.format("%02d");
        } else {
            hour = hour % 12;
            _hours = ((hour == 0) ? 12 : hour).toString();
        }
        _minutes = clock.min.format("%02d");
        var info = Time.Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        _date = dateText(info.day_of_week as Number, info.day as Number);
        sample();
        if (!was.equals(_hours + ":" + _minutes + ":" + _date)) {
            _dirty = true;          // a wake re-reads the clock; the face is drawn again only if it changed
        }
    }

    // "TUE 15": the lettering has A to Z only, so the weekday is not the
    // system's word (1 is Sunday)
    function dateText(weekday as Number, day as Number) as String {
        return DAYS[(weekday + 6) % 7] + " " + day;
    }

    // The places of `fresh` whose numeral differs from `old`'s: all of them
    // when the count of numerals changed (9 to 10 on a 12-hour clock), since
    // every numeral of the row then moves
    function changed(old as String, fresh as String) as Array<Number> {
        var out = [] as Array<Number>;
        var a = old.toCharArray();
        var b = fresh.toCharArray();
        for (var i = 0; i < b.size(); i++) {
            if (a.size() != b.size() || a[i] != b[i]) {
                out.add(i);
            }
        }
        return out;
    }

    (:live)
    private function sample() as Void {
    }

    // The screenshots' moment (sample.jungle): 10:37 on Tuesday the 15th
    (:sample)
    private function sample() as Void {
        _hours = "10";
        _minutes = "37";
        _date = "TUE 15";
        hold();
    }

    // The standby screenshot (sample-standby.jungle): low power mode held,
    // since it can't be driven from a script
    (:sample, :standby)
    private function hold() as Void {
        _awake = false;
        _burnIn = true;
    }

    (:sample, :lit)
    private function hold() as Void {
    }

    // A strike held at one moment for a capture (sample-strike-1.jungle to
    // -4): the ms since the face woke having last shown 09:26, so all four
    // numerals are struck. -1 in every other build.
    (:still)
    private function strikeAt() as Number {
        return -1;
    }

    (:strike1)
    private function strikeAt() as Number {
        return 100;
    }

    (:strike2)
    private function strikeAt() as Number {
        return 250;
    }

    (:strike3)
    private function strikeAt() as Number {
        return 420;
    }

    (:strike4)
    private function strikeAt() as Number {
        return 600;
    }

    // For the tests: a time and a date, whatever the clock says, from now on
    function setTime(hours as String, minutes as String, date as String) as Void {
        _fixed = true;
        _hours = hours;
        _minutes = minutes;
        _date = date;
        _dirty = true;
    }

    // For the tests: three tubes by number (Lib.Neon.TUBES)
    function setTubes(tubes as Array<Number>) as Void {
        settle();
        _colors = [Lib.Neon.TUBES[tubes[0]], Lib.Neon.TUBES[tubes[1]], Lib.Neon.TUBES[tubes[2]]] as Array<Number>;
        recolor();
    }

    // For the tests: how many numerals on screen are laid from kept
    // pictures, and whether the date is
    function keptNumerals() as Number {
        var n = 0;
        for (var p = 0; p < 4; p++) {
            n += (_kept[p] != null && (_kept[p] as EdgeTube).halo != null) ? 1 : 0;
        }
        return n;
    }

    // For the tests: how many numerals the time has
    function numerals() as Number {
        return _hours.length() + _minutes.length();
    }

    function keptDate() as Boolean {
        var w = _words;
        return w != null && w.halo != null;
    }

    // For the tests: how often the lit face's bitmap has been laid, and
    // how many sheets have been loaded
    function lays() as Number {
        return _lays;
    }

    function loads() as Number {
        return _loads;
    }

    // For the tests: the power mode, and frames of a set length in place of
    // the timer's
    function setAwake(awake as Boolean) as Void {
        _burnIn = true;
        if (awake) {
            onExitSleep();
        } else {
            onEnterSleep();
        }
    }

    function setFrame(ms as Number) as Void {
        _pacer.setStill();
        _step = ms;
    }

    // The tubes being struck or dying now
    function striking() as Number {
        return _tubes.size();
    }

    function onShow() as Void {
        _pacer.onShow();
    }

    function onHide() as Void {
        _pacer.onHide();
    }

    function onEnterSleep() as Void {
        _awake = false;
        _pacer.onEnterSleep();
        _seen = _shown;         // what was last seen lit: what differs on the next wake is struck
        settle();
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        Lib.Device.woke();        // the wake's first frame draws with the settings held, asking nothing
        Lib.Editor.woke();
        _awake = true;
        _waking = true;
        _met = false;
        _ask = 2;
        _minute = -1;
        _log.wake();
        _pacer.onExitSleep();
        WatchUi.requestUpdate();
    }

    // ------------------------------------------------------------ drawing

    function onUpdate(dc as Dc) as Void {
        if (_look == Lib.Look.DAILY && Lib.Look.today() != _day) {
            reloadSettings();     // a new day: the next set
        }
        if (Lib.Pool.plain(dc, !_awake && _burnIn)) {
            letGo();              // something of the face's had no room in the graphics pool: the time alone, for a minute
            _pacer.want(false);
            return;
        }
        var started = System.getTimer();
        var step = _pacer.step(started);
        var frame = _step;
        _motion += (frame != null) ? frame : step;
        // In the watch's own face editor a frame comes only when the wearer
        // does something there, and one asked for does not: each frame is the
        // face whole, every picture made in it and the bitmap laid from them,
        // no thin tubes first and nothing struck
        var whole = Lib.Editor.on;
        if (whole) {
            _late = false;
        }
        refresh();
        if (!_awake && _burnIn) {
            drawThin(dc, true);
            if (Lib.Pool.plain(dc, true)) {
                letGo();          // refused in this frame, the only one this minute: the time alone over it
            }
            _pacer.want(false);
            return;
        }
        var texts = [_hours, _minutes, _date] as Array<String>;
        if (_late) {
            // A start's first frame: the time at once, as the thin tubes
            // standby draws, where the lit numerals will stand. A font:
            // nothing is decoded and no bitmap made. The light comes over
            // the frames after.
            _late = false;
            drawThin(dc, false);
            _shown = texts;
            _log.frame(started, false);
            WatchUi.requestUpdate();
            _pacer.want(false);
            return;
        }
        var titled = _awake && Lib.Look.shown();
        var lit = bitmap();
        if (lit == null) {
            _titled = titled;
            drawLit(dc);
            _log.frame(started, true);
            _pacer.want(false);
            return;
        }

        // What changed: since the face was last seen, on a wake; since the
        // last frame, while awake. A strike needs frames, so nothing is
        // struck until the face is known to be awake.
        var hold = strikeAt();
        if (!whole && _waking && !_met && hold < 0 && titled == _titled && _pacer.proven() && meet(dc, texts, titled)) {
            _met = true;
            _log.frame(started, false);
            WatchUi.requestUpdate();      // the struck numerals' pictures, and the strike
            _pacer.want(false);
            return;
        }
        if (hold >= 0) {
            if (_tubes.size() == 0) {
                _motion = 0;
                begin(["09", "26", _date] as Array<String>, texts, false, titled);
            }
            _motion = hold;       // struck at 0, seen at `hold`, and never settling
        } else if (_waking) {
            _waking = false;
            var seen = _seen;
            _seen = null;
            if (!whole && seen != null && _pacer.proven()) {
                begin(seen, texts, false, titled);
            }
        } else {
            var shown = _shown;
            if (!whole && shown != null && _awake && _pacer.proven()
                && !(shown[0].equals(_hours) && shown[1].equals(_minutes) && shown[2].equals(_date))) {
                settle();
                begin(shown, texts, true, titled);
            }
        }
        _shown = texts;
        if (_tubes.size() > 0 && (_motion >= _until || titled != _titled)) {
            settle();
        }
        // While nothing moves, one piece of work a frame, so that no frame
        // decodes more than two sheets: a numeral's pictures made, or the
        // date's (a look's name first: it is what a hold is answered with)
        var worked = false;
        if (_tubes.size() == 0 || hold >= 0) {       // (or a capture's strike, held)
            if (titled != _titled) {
                _titled = titled;
                _dirty = true;
            }
            if (whole) {
                // in the editor: the numerals' pictures and the date's, all
                // now, and the bitmap laid from them below
                if (numeralsDue() && keepNumerals(4)) {
                    _dirty = true;
                }
                if (wordsDue() && makeWords()) {
                    _dirty = true;
                }
            } else if (titled && wordsDue()) {
                worked = makeWords();
            } else if (numeralsDue()) {
                worked = keepNumerals(1);
            } else if (wordsDue()) {
                worked = makeWords();
            }
        }
        if (worked) {
            // Still lighting: what is made so far straight to the screen,
            // the rest thin, and the bitmap left for the frame after the
            // last picture (it is laid once, with nothing to decode)
            drawLit(dc);
            _dirty = true;
            WatchUi.requestUpdate();      // the next picture
        } else {
            if (_dirty || titled != _titled) {
                _titled = titled;
                drawLit(lit.getDc());
                _lays++;
                _dirty = false;
            }
            dc.drawBitmap(0, 0, lit);
        }
        strike(dc);
        countStrike(started);
        _log.frame(started, (_tubes.size() == 0 || hold >= 0) && !worked);
        _pacer.want(_tubes.size() > 0 && hold < 0);
    }

    // A wake that finds the time changed: its first frame is what still
    // stands, from the kept pictures and straight to the screen, the
    // numerals that changed left out (dark, as their strike begins). Their
    // pictures are made in the frame after: nothing is decoded and the
    // bitmap is not laid before the face is seen lit. (A wake's first frame
    // that did both took 350 to 660 ms on the fēnix 8.) False when nothing
    // changed, and nothing is drawn.
    (:tinted)
    private function meet(dc as Dc, texts as Array<String>, titled as Boolean) as Boolean {
        var seen = _seen;
        if (seen == null || (seen[0].equals(texts[0]) && seen[1].equals(texts[1]) && (titled || seen[2].equals(texts[2])))) {
            return false;
        }
        var hide = [false, false, false, false, !titled && !seen[2].equals(texts[2])] as Array<Boolean>;
        for (var r = 0; r < 2; r++) {
            var which = changed(seen[r], texts[r]);
            for (var k = 0; k < which.size(); k++) {
                hide[r * 2 + which[k]] = true;
            }
        }
        _hidden = hide;
        drawLit(dc);
        _hidden = [false, false, false, false, false] as Array<Boolean>;
        return true;
    }

    // A :plain watch draws from fonts it would load for this frame and
    // again for the strike: it begins the strike at once
    (:plain)
    private function meet(dc as Dc, texts as Array<String>, titled as Boolean) as Boolean {
        return false;
    }

    // The lit face's bitmap; null when the graphics pool has no room for one
    // (and nothing strikes)
    private function bitmap() as BufferedBitmap? {
        var now = System.getTimer();
        if (_noBitmap && now >= _noBitmapAt && now - _noBitmapAt < _again) {
            return null;
        }
        _noBitmap = false;
        var lit = _lit;
        if (lit == null || _ref == null) {
            lit = null;
            try {
                // 16 bits a pixel, as the screen shows: half the room of the default in the graphics pool
                var ref = Graphics.createBufferedBitmap({:width => _w, :height => _w, :colorDepth => 16});
                var b = ref.get();
                if (b instanceof BufferedBitmap) {
                    _ref = ref;
                    lit = b;
                }
            } catch (e instanceof Lang.Exception) {
                Lib.Timing.say("Edge: graphics pool: " + e.getErrorMessage());
            }
            if (lit == null) {
                _noBitmap = true;
                _noBitmapAt = now;
                return null;
            }
            _lit = lit;
            _dirty = true;
        }
        return lit;
    }

    // The face awake, all but the tubes a strike is drawing: every halo
    // first, then the cores over them, as the preview lays them
    // (designs/preview_edge.py, face). Each numeral and the date from its
    // kept pictures (keepNumerals, makeWords). A numeral whose pictures are
    // still to be made is the thin tube standby draws, and the date is left
    // out, so that nothing is decoded here that will be decoded again; only
    // where the pool had no room for them, the numeral from its sheet and
    // the date from the lettering's, each loaded and let go.
    (:tinted)
    private function drawLit(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        var hours = _colors[0];
        var minutes = _colors[1];
        var line = _titled ? Lib.Neon.title(_look) : _date;
        var words = _titled || !_hidden[DATE];
        var kept = _words;
        if (kept != null && (!kept.text.equals(line) || kept.halo == null || kept.core == null)) {
            kept = null;
        }
        var direct = words && kept == null && (_lit == null || _noWords);
        tubes(dc, true, hours, minutes);
        if (words && kept != null) {
            dc.drawBitmap(kept.x, kept.y, kept.halo as BufferedBitmap);
        } else if (direct) {
            letters(dc, true, lines(line), _colors[2], 0, 0);
        }
        tubes(dc, false, Lib.Neon.core(hours), Lib.Neon.core(minutes));
        if (words && kept != null) {
            dc.drawBitmap(kept.x, kept.y, kept.core as BufferedBitmap);
        } else if (direct) {
            letters(dc, false, lines(line), Lib.Neon.core(_colors[2]), 0, 0);
        }
    }

    // The date (or the look's name) is to be made into its pictures:
    // wanted, and not yet made
    (:tinted)
    private function wordsDue() as Boolean {
        if ((!_titled && _hidden[DATE]) || _lit == null) {
            return false;
        }
        if (_noWords) {
            if (System.getTimer() - _wordsFailed < RETRY) {
                return false;
            }
            _noWords = false;
        }
        var kept = _words;
        return kept == null || !kept.text.equals(_titled ? Lib.Neon.title(_look) : _date);
    }

    (:plain)
    private function wordsDue() as Boolean {
        return false;
    }

    // The date, or the look's name, made into its two pictures (as a
    // strike's date is), the old ones let go first; false where the pool
    // had no room
    (:tinted)
    private function makeWords() as Boolean {
        var since = System.getTimer();
        var t = new EdgeTube(-1, _titled ? Lib.Neon.title(_look) : _date, 0, 0, DATE, 0, false);
        t.titled = _titled;
        _words = null;
        var made = ready([t] as Array<EdgeTube>);
        if (made) {
            _words = t;
        } else {
            _noWords = true;
            _wordsFailed = System.getTimer();
            Lib.Timing.say("Edge: no room to keep the date's pictures: drawn from the lettering");
        }
        _log.part += System.getTimer() - since;
        return made;
    }

    (:plain)
    private function makeWords() as Boolean {
        return false;
    }

    // Whether a numeral on screen waits for its pictures
    (:tinted)
    private function numeralsDue() as Boolean {
        if (_lit == null || (_noPics && System.getTimer() - _picsFailed < RETRY)) {
            return false;
        }
        var kept = _kept;
        var hid = _hidden;
        for (var r = 0; r < 2; r++) {
            var chars = ((r == 0) ? _hours : _minutes).toCharArray();
            for (var i = 0; i < chars.size() && i < 2; i++) {
                var k = kept[r * 2 + i];
                if (!hid[r * 2 + i] && (k == null || k.digit != digit(chars[i]) || k.halo == null || k.core == null)) {
                    return true;
                }
            }
        }
        return false;
    }

    (:plain)
    private function numeralsDue() as Boolean {
        return false;
    }

    (:plain)
    private function keepNumerals(most as Number) as Boolean {
        return false;
    }

    // The pictures of the numerals on screen, made for up to `most` not
    // kept (a strike makes its own); places a row doesn't have let go.
    // False where none was made: the pool had no room.
    (:tinted)
    private function keepNumerals(most as Number) as Boolean {
        if (_noPics) {
            if (System.getTimer() - _picsFailed < RETRY) {
                return false;
            }
            _noPics = false;
        }
        var since = System.getTimer();
        var rows = [_hours, _minutes] as Array<String>;
        var missing = [] as Array<EdgeTube>;
        for (var r = 0; r < 2; r++) {
            var chars = rows[r].toCharArray();
            for (var i = 0; i < 2; i++) {
                var p = r * 2 + i;
                if (i >= chars.size()) {
                    _kept[p] = null;
                    continue;
                }
                var d = digit(chars[i]);
                var k = _kept[p];
                if (_hidden[p] || (k != null && k.digit == d && k.halo != null && k.core != null) || missing.size() >= most) {
                    continue;
                }
                _kept[p] = null;
                missing.add(new EdgeTube(d, "", 0, 0, p, 0, false));
            }
        }
        if (missing.size() == 0) {
            return false;
        }
        var made = ready(missing);
        if (made) {
            for (var j = 0; j < missing.size(); j++) {
                _kept[missing[j].seed] = missing[j];
            }
        } else {
            _noPics = true;
            _picsFailed = System.getTimer();
            Lib.Timing.say("Edge: no room to keep the numerals' pictures: drawn from their sheets");
        }
        _log.part += System.getTimer() - since;
        return made;
    }

    // The same on a watch that cannot tint a bitmap: each halo as three
    // font layers, the faintest first, then the cores from a font
    (:plain)
    private function drawLit(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        var hours = _colors[0];
        var minutes = _colors[1];
        var detail = _colors[2];
        var text = _titled ? lines(Lib.Neon.title(_look)) : [_date] as Array<String>;
        var words = _titled || !_hidden[DATE];
        var fonts = (_fonts.size() > 0) ? _fonts : plainFonts();
        for (var n = 0; n < Layout.LAYERS.size(); n++) {
            var level = Layout.LAYERS[n];
            digits(dc, fonts[n], _t[Layout.PAD], 0, 0, Lib.Neon.wash(hours, 0, level), Lib.Neon.wash(minutes, 0, level), false);
            if (words) {
                words(dc, fonts[4 + n], text, Lib.Neon.wash(detail, 0, level));
            }
        }
        digits(dc, fonts[3], _t[Layout.CORE_PAD], 0, 0, Lib.Neon.core(hours), Lib.Neon.core(minutes), false);
        if (words) {
            words(dc, fonts[7], text, Lib.Neon.core(detail));
        }
    }

    // A :plain watch's lit fonts: the digits' three halo layers and their
    // cores, then the lettering's
    (:plain)
    private function plainFonts() as Array<FontType> {
        return [WatchUi.loadResource(Rez.Fonts.EdgeLayer0) as FontResource, WatchUi.loadResource(Rez.Fonts.EdgeLayer1) as FontResource,
                WatchUi.loadResource(Rez.Fonts.EdgeLayer2) as FontResource, WatchUi.loadResource(Rez.Fonts.EdgeCore) as FontResource,
                WatchUi.loadResource(Rez.Fonts.LettersLayer0) as FontResource, WatchUi.loadResource(Rez.Fonts.LettersLayer1) as FontResource,
                WatchUi.loadResource(Rez.Fonts.LettersLayer2) as FontResource,
                WatchUi.loadResource(Rez.Fonts.LettersCore) as FontResource] as Array<FontType>;
    }

    // The hours over the minutes, halos or cores, leaving out the numerals
    // a strike is drawing: each from its kept picture; one not made yet as
    // its thin tube (with the cores, over its neighbours' halos); from its
    // sheet only where the pictures will not be made
    (:tinted)
    private function tubes(dc as Dc, halos as Boolean, upper as Number, lower as Number) as Void {
        var t = _t;
        var adv = _adv;
        var kept = _kept;
        var hid = _hidden;
        var sheets = _lit == null || _noPics;
        var dim = null as Array<Number>?;       // the thin tubes' colours, if any is drawn
        var pad = t[halos ? Layout.PAD : Layout.CORE_PAD];
        for (var r = 0; r < 2; r++) {
            var chars = ((r == 0) ? _hours : _minutes).toCharArray();
            var x = t[Layout.CX] - rowWidth(chars) / 2 - pad;
            var y = t[Layout.Y0 + r] - pad;
            for (var i = 0; i < chars.size(); i++) {
                var d = digit(chars[i]);
                var p = r * 2 + i;
                if (!hid[p]) {
                    var k = kept[p];
                    var picture = (k != null && k.digit == d) ? (halos ? k.halo : k.core) : null;
                    if (picture != null) {
                        dc.drawBitmap(x, y, picture);
                    } else if (sheets) {
                        numeral(dc, halos, d, x, y, upper, lower);
                    } else if (!halos) {
                        if (dim == null) {
                            dim = [Lib.Neon.standby(_colors[0]), Lib.Neon.standby(_colors[1])] as Array<Number>;
                        }
                        glyphs(dc, thin(), d, x, y, dim[0], dim[1]);
                    }
                }
                x += adv[d];
            }
        }
    }

    // A sheet, loaded: the digits' halos (0 to 9), their cores (10 to 19),
    // the lettering's halos and cores (20, 21). The table is made once: a
    // name in Rez is found by a search each time it is read.
    (:tinted)
    private function sheet(n as Number) as Graphics.BitmapType? {
        var ids = _ids;
        if (ids == null) {
            ids = [Rez.Drawables.Glow0, Rez.Drawables.Glow1, Rez.Drawables.Glow2, Rez.Drawables.Glow3, Rez.Drawables.Glow4,
                   Rez.Drawables.Glow5, Rez.Drawables.Glow6, Rez.Drawables.Glow7, Rez.Drawables.Glow8, Rez.Drawables.Glow9,
                   Rez.Drawables.Core0, Rez.Drawables.Core1, Rez.Drawables.Core2, Rez.Drawables.Core3, Rez.Drawables.Core4,
                   Rez.Drawables.Core5, Rez.Drawables.Core6, Rez.Drawables.Core7, Rez.Drawables.Core8, Rez.Drawables.Core9,
                   Rez.Drawables.LettersGlow, Rez.Drawables.LettersCore] as Array<ResourceId>;
            _ids = ids;
        }
        _loads++;
        return Lib.Pool.picture(WatchUi.loadResource(ids[n]) as BitmapResource);
    }

    // How a sheet of halos is drawn: at twice its size, smoothed, in `color`.
    // The halos are baked at half size (a blur has nothing finer in it, and
    // the watch decodes a sheet by its pixels); the picture set at x, y
    // lies from there to twice its width and height.
    (:tinted)
    private function soft(color as Number) as {:tintColor as Graphics.ColorType, :filterMode as Graphics.FilterMode,
                                                :transform as Graphics.AffineTransform} {
        var twice = _twice;
        if (twice == null) {
            twice = new Graphics.AffineTransform();
            twice.setToScale(2.0, 2.0);
            _twice = twice;
        }
        return {:tintColor => color, :filterMode => Graphics.FILTER_MODE_BILINEAR, :transform => twice};
    }

    // One numeral from its sheet of halos or of cores, the cell's corner at
    // x, y: the sheet's left cell is the tubes facing the upper left, its
    // right cell those facing the lower right; a cell is the digit's box
    // with the pad all round. The tint colours the white mask.
    // A sheet of cores is as large as it is drawn. (drawBitmap2 draws the
    // chosen part where it lies in the whole bitmap set at x, y, so a cell
    // goes at x less its place in the sheet.)
    // A sheet of halos is at half size, an odd cell's half rounded up: the
    // whole sheet is drawn at twice its size with the cell wanted on the
    // numeral's place, and the clip keeps the other cell off the screen.
    // Every halo ends in nothing at its cell's edges (designs/gen_edge.py
    // checks it), so the smoothing blends nothing in from the cell beside.
    (:tinted)
    private function numeral(dc as Dc, halos as Boolean, d as Number, x as Number, y as Number, upper as Number, lower as Number) as Void {
        var t = _t;
        var pad = t[halos ? Layout.PAD : Layout.CORE_PAD];
        var cell = _adv[d] + 2 * pad;
        var sheet = sheet(halos ? d : 10 + d);
        if (sheet == null) {
            return;               // no room for it (Lib.Pool)
        }
        if (halos) {
            dc.setClip(x, y, cell, t[Layout.H] + 2 * pad);
            dc.drawBitmap2(x, y, sheet, soft(upper));
            dc.drawBitmap2(x - (cell + 1) / 2 * 2, y, sheet, soft(lower));
            dc.clearClip();
        } else {
            dc.drawBitmap2(x, y, sheet, {:bitmapX => 0, :bitmapWidth => cell, :tintColor => upper});
            dc.drawBitmap2(x - cell, y, sheet, {:bitmapX => cell, :bitmapWidth => cell, :tintColor => lower});
        }
    }

    // Standby: the thin tubes alone, shifted each minute. And a start's
    // first frame (not `shifted`): the same tubes where the lit numerals
    // will stand, so the time is there before anything is decoded.
    private function drawThin(dc as Dc, shifted as Boolean) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        var dx = 0;
        var dy = 0;
        if (shifted) {
            var minute = _minutes.toNumber();
            var off = Lib.Aod.offset((minute != null) ? minute : 0, _t[Layout.SHIFT]);
            dx = off[0];
            dy = off[1];
        }
        digits(dc, thin(), _t[Layout.CORE_PAD], dx, dy, Lib.Neon.standby(_colors[0]), Lib.Neon.standby(_colors[1]), true);
    }

    // The thin tubes' font, loaded once and held
    private function thin() as FontType {
        var thin = _thin;
        if (thin == null) {
            thin = WatchUi.loadResource(Rez.Fonts.EdgeThin) as FontResource;
            _thin = thin;
        }
        return thin;
    }

    // The hours over the minutes from a font (standby's thin tubes; a
    // :plain watch's layers and cores): each digit's glyph of the upper
    // left tubes in one colour and of the lower right in the other. A
    // glyph's cell is the digit's box with `pad` all round. Unless `all`,
    // the numerals a strike is drawing are left out.
    private function digits(dc as Dc, font as FontType, pad as Number, dx as Number, dy as Number,
                            upper as Number, lower as Number, all as Boolean) as Void {
        var rows = [_hours, _minutes] as Array<String>;
        for (var r = 0; r < 2; r++) {
            var chars = rows[r].toCharArray();
            var x = _t[Layout.CX] - rowWidth(chars) / 2 + dx - pad;
            var y = _t[Layout.Y0 + r] + dy - pad;
            for (var i = 0; i < chars.size(); i++) {
                var d = digit(chars[i]);
                if (all || !_hidden[r * 2 + i]) {
                    glyphs(dc, font, d, x, y, upper, lower);
                }
                x += _adv[d];
            }
        }
    }

    // One digit's two glyphs, the cell's corner at x, y
    private function glyphs(dc as Dc, from as FontType, d as Number, x as Number, y as Number, upper as Number, lower as Number) as Void {
        var font = Lib.Pool.font(from);
        if (font == null) {
            return;               // no room for it (Lib.Pool)
        }
        dc.setColor(upper, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, UPPER[d], LEFT);
        dc.setColor(lower, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, LOWER[d], LEFT);
    }

    // A row's width: its digits' advances
    private function rowWidth(chars as Array<Char>) as Number {
        var sum = 0;
        for (var i = 0; i < chars.size(); i++) {
            sum += _adv[digit(chars[i])];
        }
        return sum;
    }

    private function digit(c as Char) as Number {
        var d = c.toNumber() - 48;
        return (d >= 0 && d <= 9) ? d : 0;
    }

    // A title's lines: two where it has a space (HI-VIS / GREEN)
    function lines(s as String) as Array<String> {
        var at = s.find(" ");
        if (at == null) {
            return [s] as Array<String>;
        }
        return [s.substring(0, at) as String, s.substring(at + 1, s.length()) as String] as Array<String>;
    }

    // The lettering's glyph for a character (A to Z, 0 to 9, hyphen), or -1
    // for a space or anything else
    function letter(c as Char) as Number {
        var n = c.toNumber();
        if (n >= 65 && n <= 90) {
            return n - 65;
        }
        if (n >= 48 && n <= 57) {
            return n - 48 + 26;
        }
        return (n == 45) ? 36 : -1;
    }

    // A line of lettering's width
    private function lineWidth(chars as Array<Char>) as Number {
        var width = _t[Layout.LETTER_GAP] * (chars.size() - 1);
        for (var i = 0; i < chars.size(); i++) {
            var g = letter(chars[i]);
            width += (g < 0) ? _t[Layout.SPACE] : _letterAdv[g];
        }
        return width;
    }

    // The date, or a title's lines, centred on the date's place and moved
    // by dx, dy, from the lettering's sheet of halos or of cores: a grid of
    // cells, each the widest letter by the letters' height with a pad all
    // round. The cores' sheet is as large as it is drawn, its pad the
    // cores'. The halos' is at half size with the letters' pad, a cell's
    // half rounded up: the whole sheet is drawn at twice its size with the
    // letter's cell on the letter's place, clipped to it (as numeral does).
    (:tinted)
    private function letters(dc as Dc, halos as Boolean, text as Array<String>, color as Number, dx as Number, dy as Number) as Void {
        var t = _t;
        var adv = _letterAdv;
        var h = t[Layout.LETTER];
        var pad = t[halos ? Layout.LETTER_PAD : Layout.CORE_PAD];
        var gap = t[Layout.LETTER_GAP];
        var space = t[Layout.SPACE];
        var cols = Layout.LETTER_COLS;
        var step = h + t[Layout.LINE_GAP];
        var high = h + 2 * pad;
        var cw = t[Layout.LETTER_CELL] + 2 * pad;      // the grid's step where the sheet is drawn
        var ch = high;
        var options = null;
        if (halos) {
            cw = (cw + 1) / 2 * 2;
            ch = (ch + 1) / 2 * 2;
            options = soft(color);
        }
        var sheet = sheet(halos ? 20 : 21);
        if (sheet == null) {
            return;               // no room for it (Lib.Pool)
        }
        var top = (_w - text.size() * step + t[Layout.LINE_GAP]) / 2 - pad + dy;
        for (var k = 0; k < text.size(); k++) {
            var chars = text[k].toCharArray();
            var x = t[Layout.DATE_X] - lineWidth(chars) / 2 - pad + dx;
            var y = top + k * step;
            for (var i = 0; i < chars.size(); i++) {
                var g = letter(chars[i]);
                if (g >= 0) {
                    var bx = (g % cols) * cw;
                    var by = (g / cols) * ch;
                    if (options != null) {
                        dc.setClip(x, y, adv[g] + 2 * pad, high);
                        dc.drawBitmap2(x - bx, y - by, sheet, options);
                    } else {
                        dc.drawBitmap2(x - bx, y - by, sheet, {
                            :bitmapX => bx, :bitmapY => by, :bitmapWidth => adv[g] + 2 * pad, :bitmapHeight => high,
                            :tintColor => color});
                    }
                }
                x += ((g < 0) ? space : adv[g]) + gap;
            }
        }
        if (options != null) {
            dc.clearClip();
        }
    }

    // A lettering tube's lines: the date in one, a look's name in its own
    private function lettering(t as EdgeTube) as Array<String> {
        return t.titled ? lines(t.text) : [t.text] as Array<String>;
    }

    // The box the date's (or a look's name's) lettering takes, its halos'
    // room all round, as letters lays it: [left, top, width, height]
    private function wordsBox(rows as Array<String>) as Array<Number> {
        var pad = _t[Layout.LETTER_PAD];
        var step = _t[Layout.LETTER] + _t[Layout.LINE_GAP];
        var most = 0;
        for (var k = 0; k < rows.size(); k++) {
            var w = lineWidth(rows[k].toCharArray());
            most = (w > most) ? w : most;
        }
        var y = (_w - rows.size() * step + _t[Layout.LINE_GAP]) / 2 - pad;
        return [_t[Layout.DATE_X] - most / 2 - pad, y, most + 2 * pad, rows.size() * step - _t[Layout.LINE_GAP] + 2 * pad] as Array<Number>;
    }

    // The same from a font of the lettering: a glyph's cell is the letter's
    // box with the pad all round
    (:plain)
    private function words(dc as Dc, from as FontType, text as Array<String>, color as Number) as Void {
        var font = Lib.Pool.font(from);
        if (font == null) {
            return;               // no room for it (Lib.Pool)
        }
        var pad = _t[Layout.LETTER_PAD];
        var gap = _t[Layout.LETTER_GAP];
        var step = _t[Layout.LETTER] + _t[Layout.LINE_GAP];
        var y = (_w - text.size() * step + _t[Layout.LINE_GAP]) / 2 - pad;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        for (var k = 0; k < text.size(); k++) {
            var chars = text[k].toCharArray();
            var x = _t[Layout.DATE_X] - lineWidth(chars) / 2 - pad;
            for (var i = 0; i < chars.size(); i++) {
                var g = letter(chars[i]);
                if (g >= 0) {
                    dc.drawText(x, y + k * step, font, chars[i].toString(), LEFT);
                }
                x += ((g < 0) ? _t[Layout.SPACE] : _letterAdv[g]) + gap;
            }
        }
    }

    // ------------------------------------------------------------ the strike

    // The face changed from `old` to `fresh` (hours, minutes, date): every
    // numeral that differs is struck, and the date if it does. With `death`
    // (the face was awake) the old tubes die first. A tube is made with all
    // it needs, so a frame loads nothing; if the graphics pool has no room
    // for the struck ones, nothing is struck and the face simply changes.
    private function begin(old as Array<String>, fresh as Array<String>, death as Boolean, titled as Boolean) as Void {
        var lit = _lit;
        if (lit == null) {
            return;
        }
        var dying = [] as Array<EdgeTube>;
        var struck = [] as Array<EdgeTube>;
        var hide = [false, false, false, false, false] as Array<Boolean>;
        var born = _motion + (death ? Lib.Strike.DEATH : 0);
        // A dying tube is drawn from the pictures kept of it; a struck one's
        // are made, and kept once it is steady. Where nothing dies the old
        // pictures go first, for room.
        if (!titled && !old[2].equals(fresh[2])) {
            hide[DATE] = true;
            if (death) {
                dying.add(lent(new EdgeTube(-1, old[2], 0, 0, DATE, _motion, true), _words));
            }
            _words = null;
            struck.add(new EdgeTube(-1, fresh[2], 0, 0, DATE, born, false));
        }
        for (var r = 0; r < 2; r++) {
            var which = changed(old[r], fresh[r]);
            if (which.size() == 0) {
                continue;
            }
            var y = _t[Layout.Y0 + r];
            var was = places(old[r]);
            var at = places(fresh[r]);
            var gone = [] as Array<Number>;
            for (var k = 0; k < which.size(); k++) {
                var i = which[k];
                hide[r * 2 + i] = true;
                // the numeral that stood here, or the whole old row when the count of numerals changed
                for (var j = 0; j < was.size(); j++) {
                    if ((was.size() == at.size()) ? j == i : k == 0) {
                        if (death) {
                            dying.add(lent(new EdgeTube(was[j][0], "", was[j][1], y, 0, _motion, true), _kept[r * 2 + j]));
                        }
                        gone.add(r * 2 + j);
                    }
                }
                struck.add(new EdgeTube(at[i][0], "", at[i][1], y, r * 2 + i, born, false));
            }
            for (var j = 0; j < gone.size(); j++) {
                _kept[gone[j]] = null;
            }
        }
        if (struck.size() == 0) {
            return;
        }
        // The struck tubes' pictures first; if there is no room for them
        // beside the dying ones' (four numerals dying and four struck, and
        // the date both, is 2.2 MB at 454 px), the old numerals simply go out.
        // Then the steady tubes into the bitmap, from their kept pictures.
        _hidden = hide;
        _titled = titled;
        var tubes = [] as Array<EdgeTube>;
        var made = ready(struck);
        if (!made && dying.size() > 0) {
            dying = [] as Array<EdgeTube>;
            made = ready(struck);
        }
        if (made) {
            tubes.addAll(struck);
            tubes.addAll(dying);
            for (var i = 0; i < struck.size(); i++) {
                var t = struck[i];
                if (t.digit < 0) {
                    _words = t;
                } else {
                    _kept[t.seed] = t;      // a struck numeral's seed is its place
                }
            }
        }
        dying = [] as Array<EdgeTube>;
        struck = [] as Array<EdgeTube>;
        if (tubes.size() == 0) {
            _hidden = [false, false, false, false, false] as Array<Boolean>;
            _dirty = true;
            return;
        }
        drawLit(lit.getDc());
        _lays++;
        _dirty = false;
        _tubes = tubes;
        _until = born + Lib.Strike.LONGEST;
    }

    // A dying tube given the pictures kept of what it was, if they are its
    private function lent(t as EdgeTube, kept as EdgeTube?) as EdgeTube {
        if (kept != null && kept.digit == t.digit && (t.digit >= 0 || kept.text.equals(t.text))) {
            t.halo = kept.halo;
            t.core = kept.core;
            t.haloRef = kept.haloRef;
            t.coreRef = kept.coreRef;
            if (t.digit < 0) {
                t.x = kept.x;
                t.y = kept.y;
            }
        }
        return t;
    }

    // Each numeral of a row and its box's left edge: [digit, x]
    private function places(text as String) as Array<Array<Number>> {
        var chars = text.toCharArray();
        var out = [] as Array<Array<Number>>;
        var x = _t[Layout.CX] - rowWidth(chars) / 2;
        for (var i = 0; i < chars.size(); i++) {
            var d = digit(chars[i]);
            out.add([d, x] as Array<Number>);
            x += _adv[d];
        }
        return out;
    }

    // What the tubes need before the first frame: each its two pictures,
    // the halo and the core of both its lights in their colours on nothing,
    // which a frame then draws with a grey tint. False if the graphics pool
    // has no room. A sheet that cannot be loaded for want of room ends the
    // app (it cannot be caught), where a bitmap that cannot be made only
    // throws: so every picture is made first, with a bitmap the size of the
    // largest sheet held beside them, and only then, that one let go, are
    // the sheets loaded, one at a time, into the room it kept. (The table
    // and the colours are read into locals: a member or a module's name is
    // a search each time on the watch.)
    (:tinted)
    private function ready(tubes as Array<EdgeTube>) as Boolean {
        var t = _t;
        var adv = _adv;
        var n = tubes.size();
        var h = t[Layout.H];
        var glowPad = t[Layout.PAD];
        var corePad = t[Layout.CORE_PAD];
        var spare = _spare;
        if (spare == null) {
            spare = largest();
            _spare = spare;
        }
        var held = null;
        try {
            held = Graphics.createBufferedBitmap({:width => spare[0], :height => spare[1]}).get();
            for (var i = 0; i < n; i++) {
                var tube = tubes[i];
                var box = null as Array<Number>?;
                if (tube.digit < 0) {
                    box = wordsBox(lettering(tube));
                    tube.x = box[0];
                    tube.y = box[1];
                }
                for (var pass = 0; pass < 2; pass++) {
                    var pad = (pass == 0) ? glowPad : corePad;
                    var wide = (box != null) ? box[2] : adv[tube.digit] + 2 * pad;
                    var high = (box != null) ? box[3] : h + 2 * pad;
                    var ref = Graphics.createBufferedBitmap({:width => wide, :height => high});
                    var b = ref.get();
                    if (!(b instanceof BufferedBitmap)) {
                        throw new Lang.InvalidValueException("no bitmap");
                    }
                    if (pass == 0) {
                        tube.halo = b;
                        tube.haloRef = ref;
                    } else {
                        tube.core = b;
                        tube.coreRef = ref;
                    }
                }
            }
            if (held == null) {
                throw new Lang.InvalidValueException("no bitmap");
            }
        } catch (e) {
            Lib.Timing.say("Edge: no room for a strike's pictures");
            for (var i = 0; i < n; i++) {
                tubes[i].halo = null;
                tubes[i].haloRef = null;
                tubes[i].core = null;
                tubes[i].coreRef = null;
            }
            return false;
        }
        held = null;        // the room the sheets are loaded into
        var colors = _colors;
        var clear = Graphics.COLOR_TRANSPARENT;
        for (var i = 0; i < n; i++) {
            var tube = tubes[i];
            for (var pass = 0; pass < 2; pass++) {
                var halos = pass == 0;
                var b = halos ? tube.halo : tube.core;
                if (b == null) {
                    continue;
                }
                var dc = b.getDc();
                dc.setColor(clear, clear);
                dc.clear();
                if (tube.digit < 0) {
                    // the date (or a look's name, in its lines) stands at the date's place: moved to the picture's corner
                    letters(dc, halos, lettering(tube), halos ? colors[2] : Lib.Neon.core(colors[2]), -tube.x, -tube.y);
                } else if (halos) {
                    numeral(dc, true, tube.digit, 0, 0, colors[0], colors[1]);
                } else {
                    numeral(dc, false, tube.digit, 0, 0, Lib.Neon.core(colors[0]), Lib.Neon.core(colors[1]));
                }
            }
        }
        return true;
    }

    // The largest sheet's width and height, as the pool holds it: the
    // lettering's halos, the widest digit's halos (both at half size) or
    // its cores
    (:tinted)
    private function largest() as Array<Number> {
        var t = _t;
        var pad = t[Layout.LETTER_PAD];
        var wide = Layout.LETTER_COLS * ((t[Layout.LETTER_CELL] + 2 * pad + 1) / 2);
        var high = 4 * ((t[Layout.LETTER] + 2 * pad + 1) / 2);
        pad = t[Layout.PAD];
        var w = 2 * ((_adv[0] + 2 * pad + 1) / 2);
        var h = (t[Layout.H] + 2 * pad + 1) / 2;
        if (w * h > wide * high) {
            wide = w;
            high = h;
        }
        pad = t[Layout.CORE_PAD];
        w = 2 * (_adv[0] + 2 * pad);
        h = t[Layout.H] + 2 * pad;
        if (w * h > wide * high) {
            wide = w;
            high = h;
        }
        return [wide, high] as Array<Number>;
    }

    // A :plain watch draws a struck tube from its fonts each frame: they are
    // held while the strike runs
    (:plain)
    private function ready(tubes as Array<EdgeTube>) as Boolean {
        if (_fonts.size() == 0) {
            _fonts = plainFonts();
        }
        return true;
    }

    // Every tube steady again, and back in the bitmap
    private function settle() as Void {
        if (_tubes.size() > 0) {
            noteStrike();
            _tubes = [] as Array<EdgeTube>;
            _hidden = [false, false, false, false, false] as Array<Boolean>;
            release();
            _dirty = true;
        }
    }

    // What a strike cost, for the watch's log (GARMIN/Apps/LOGS), kept and
    // written when no frame waits for it (Lib.Timing.Lines): each of its
    // frames counted, and the line once it has settled. A development
    // build's only: a release build counts nothing and makes no line
    (:debug)
    private function countStrike(started as Number) as Void {
        if (_tubes.size() > 0) {
            var took = System.getTimer() - started;
            if (_frames == 0) {
                _since = started;
            }
            _frames++;
            _drawn += took;
            _slowest = (took > _slowest) ? took : _slowest;
        }
    }

    (:release)
    private function countStrike(started as Number) as Void {
    }

    (:debug)
    private function noteStrike() as Void {
        if (_frames > 1) {
            _log.note("Edge: a strike of " + _tubes.size() + " tubes, " + _frames + " frames in " + (System.getTimer() - _since)
                + " ms, drawing " + (_drawn / _frames) + " ms a frame, " + _slowest + " at most");
        }
        _frames = 0;
        _drawn = 0;
        _slowest = 0;
    }

    (:release)
    private function noteStrike() as Void {
    }

    // Let a strike's fonts go (the tubes hold a tinting watch's pictures)
    (:tinted)
    private function release() as Void {
    }

    (:plain)
    private function release() as Void {
        _fonts = [] as Array<FontType>;
    }

    // Each tube's brightness now (Lib.Strike): a numeral's two lights are one
    // tube, so they share it
    private function levels() as Void {
        for (var i = 0; i < _tubes.size(); i++) {
            var t = _tubes[i];
            var level = t.dying ? Lib.Strike.dying(_motion - t.from) : Lib.Strike.lit(_motion - t.from, t.seed);
            t.corePercent = level[0];
            t.haloPercent = level[1];
        }
    }

    // A frame of the strike, over the bitmap: each tube's halo, then each
    // tube's core, dimmed to the strike's brightness by a grey tint
    (:tinted)
    private function strike(dc as Dc) as Void {
        var tubes = _tubes;
        var n = tubes.size();
        if (n == 0) {
            return;
        }
        levels();
        for (var i = 0; i < n; i++) {
            var t = tubes[i];
            var halo = t.halo;
            if (t.haloPercent > 0 && halo != null) {
                var pad = (t.digit < 0) ? 0 : _t[Layout.PAD];
                dc.drawBitmap2(t.x - pad, t.y - pad, halo, {:tintColor => Lib.Neon.wash(Graphics.COLOR_WHITE, 0, t.haloPercent)});
            }
        }
        for (var i = 0; i < n; i++) {
            var t = tubes[i];
            var core = t.core;
            if (t.corePercent > 0 && core != null) {
                var pad = (t.digit < 0) ? 0 : _t[Layout.CORE_PAD];
                dc.drawBitmap2(t.x - pad, t.y - pad, core, {:tintColor => Lib.Neon.wash(Graphics.COLOR_WHITE, 0, t.corePercent)});
            }
        }
    }

    // The same from the fonts: each halo layer's colour dimmed by the halo's
    // brightness, each core's by the core's
    (:plain)
    private function strike(dc as Dc) as Void {
        var tubes = _tubes;
        var n = tubes.size();
        if (n == 0 || _fonts.size() == 0) {
            return;
        }
        levels();
        var hours = _colors[0];
        var minutes = _colors[1];
        var detail = _colors[2];
        for (var i = 0; i < n; i++) {
            var t = tubes[i];
            if (t.haloPercent <= 0) {
                continue;
            }
            for (var k = 0; k < Layout.LAYERS.size(); k++) {
                var level = Layout.LAYERS[k] * t.haloPercent / 100;
                if (t.digit < 0) {
                    words(dc, _fonts[4 + k], [t.text] as Array<String>, Lib.Neon.wash(detail, 0, level));
                } else {
                    glyphs(dc, _fonts[k], t.digit, t.x - _t[Layout.PAD], t.y - _t[Layout.PAD],
                           Lib.Neon.wash(hours, 0, level), Lib.Neon.wash(minutes, 0, level));
                }
            }
        }
        for (var i = 0; i < n; i++) {
            var t = tubes[i];
            if (t.corePercent <= 0) {
                continue;
            }
            if (t.digit < 0) {
                words(dc, _fonts[7], [t.text] as Array<String>, Lib.Neon.wash(Lib.Neon.core(detail), 0, t.corePercent));
            } else {
                glyphs(dc, _fonts[3], t.digit, t.x - _t[Layout.CORE_PAD], t.y - _t[Layout.CORE_PAD],
                       Lib.Neon.wash(Lib.Neon.core(hours), 0, t.corePercent), Lib.Neon.wash(Lib.Neon.core(minutes), 0, t.corePercent));
            }
        }
    }
}
