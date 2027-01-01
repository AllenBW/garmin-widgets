// Installed by designs/gen_garden.py from designs/garden/mc/Bed.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// A Garden face's garden, the part every one of them has: what it shows
// (the region, the day's six plants, the stage the day has grown them to,
// day or evening), the pictures of that, and the time and the date over
// it. The plants are pictures baked offline (designs/gen_garden.py:
// Plants.mc has their ids, Rez.JsonData.At<region> where each goes at this
// width); nothing here draws a plant. Where the plants stand and what is
// round them is the layout's (Plot.mc, which extends this).
//
// A plant's stages are several to a picture (a picture costs the face some
// 30 bytes of its memory by its name alone, and there were 2,000): a stage
// is a cell of its sheet, found by cell() and set down by stamp(), which
// draws the sheet through a clip.
//
// The garden is kept in one bitmap the size of the screen, in the graphics
// pool: the ground, the plants and their visitors (by evening a firefly in
// each one's place). make() adds one part to it a call, a frame apart, so
// no frame decodes more than a picture or two; draw() copies it and sets
// the time and the date over it. Standby's outlines are loaded last and
// held, so a standby frame decodes nothing: it shows the garden as it
// stood at the last look. (A layout whose garden moves by the minute keeps
// no bitmap: it holds its pictures and sets them down each frame.)
class Bed {

    const AOD_STEP = 2;                  // standby's shift each minute, px (Lib.Aod.offset)
    const BED_INK = 0x5A4634;            // standby: the line of earth a plant stands on
    const FIREFLY = 0xE6F06A;
    const STAR = 0x8A8F9A;
    // The evening, by the clock, for a face that asks the watch for nothing
    // but the time and the steps and so has no sunset to go by
    const EVENING = 20;
    const MORNING = 6;

    // The layout's own, set by Plot before layout(): fractions of the width
    protected var _timeY as Float = 0.290;
    protected var _digits as Float = 0.150;
    protected var _dateY as Float = 0.135;
    protected var _dateEm as Float = 0.058;
    protected var _dateMargin as Float = 0.020;      // the date's room: the round screen's width at its line, less this a side
    protected var _bold as Boolean = false;          // the time in Bionic Bold, else Medium
    protected var _keeps as Boolean = true;          // the garden kept in one bitmap
    protected var _spots as Number = 6;              // places a plant stands in (the line-up again past its six)

    protected var _w as Number = 0;
    protected var _pick as Number = 0;               // the region chosen (a face may offer more choices than regions)
    protected var _region as Number = 0;             // the region shown
    protected var _time as Number = 0;               // the time's colour chosen (Lib.Garden.TIME)
    protected var _look as Number = 0;
    protected var _grows as Number = 0;              // what it grows with (Lib.Garden.STEPS, ...) and the steps' goal (0: the watch's)
    protected var _target as Number = 0;

    // What the garden is now, and what was made for it
    protected var _day as Number = 0;
    protected var _stage as Number = 0;
    protected var _night as Boolean = false;
    protected var _made as Number = -1;              // what is made, as one number (key()); -1 nothing
    protected var _step as Number = 0;               // how much of it is made, of full()

    protected var _at as Dictionary<String, Array>? = null;   // this region's places at this width
    protected var _atFor as Number = -1;
    // The plants' cells and their outlines', each held only for the parts
    // that read it (a region's are some 3 KB and 2 KB of the face's memory)
    protected var _p as Array<Number>? = null;
    protected var _o as Array<Number>? = null;
    protected var _line as Array<Number> = [] as Array<Number>;     // the six plants out, as places in the region's list

    protected var _sceneRef as Graphics.BufferedBitmapReference?;
    protected var _scene as Graphics.BufferedBitmap?;
    protected var _noPool as Number? = null;         // when the pool last refused the bitmap
    protected var _gap as Number? = null;            // and a picture: what is made goes without it (picture())
    private const RETRY = 60000;
    // Standby's outlines, held: each one's sheet, where it goes (x, y) and its cell there (x, y, width, height)
    protected var _lines as Array<WatchUi.BitmapResource?> = [null, null, null, null, null, null, null, null] as Array<WatchUi.BitmapResource?>;
    protected var _linesAt as Array<Number> = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] as Array<Number>;
    protected var _cut as Array<Number> = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] as Array<Number>;

    protected var _face as Number = 0;
    protected var _timeFont as Graphics.FontType = Graphics.FONT_NUMBER_MEDIUM;
    protected var _timeTop as Float = 0.0;
    protected var _dateFont as Graphics.FontType = Graphics.FONT_XTINY;
    protected var _dateFloor as Graphics.FontType? = null;     // the fēnix 8's pixels, where the grown date is larger
    protected var _dateUse as Graphics.FontType = Graphics.FONT_XTINY;     // the one the words shown were fitted to
    protected var _dated as String? = null;                    // and those words
    protected var _dateTop as Float = 0.0;

    protected var _clock as String = "";
    protected var _date as String = "";
    protected var _minute as Number = -1;            // the minute the day was last read in
    protected var _pinned as Boolean = false;

    function initialize() {
    }

    // ------------------------------------------------------------ the settings

    function layout(dc as Dc) as Void {
        _w = dc.getWidth();
        var w = _w.toFloat();
        // Bionic for the time where the watch has it. A layout whose time
        // is light takes Bionic Medium and, where the watch has not got it
        // (the Forerunners, the Venu 4 41 mm, the Venu 3), a thin face
        // still, Roboto Condensed Regular or the nearest to it, never
        // Bionic's bold sibling. The date in Roboto Condensed Bold.
        if (_bold) {
            _face = Lib.Ink.resolve(Lib.Ink.BIONIC_BOLD);
        } else {
            _face = Lib.Ink.present(Lib.Ink.BIONIC_MEDIUM) ? Lib.Ink.BIONIC_MEDIUM : Lib.Ink.resolve(Lib.Ink.CONDENSED_REGULAR);
        }
        var em = Lib.Ink.em(_face, _digits * w);
        _timeFont = Lib.Ink.font(_face, em, Graphics.FONT_NUMBER_MEDIUM);
        _timeTop = Lib.Ink.top(_face, _timeFont, _timeY * w, em);
        // The date's words sized for the wrist (Lib.Size): the fēnix 8's em
        // of the width, grown on a smaller screen and for a wearer's larger
        // text, to at most twice it, which keeps it clear of the time in
        // every layout; and, where that grew it past the fēnix 8's pixels,
        // those, for words too long for their line (fitDate)
        var small = Lib.Ink.resolve(Lib.Ink.CONDENSED_BOLD);
        var h = dc.getHeight();
        var words = _dateEm * w;
        _dateFont = Lib.Ink.wordFont(small, h, words, 2 * words, Graphics.FONT_XTINY);
        _dateFloor = (Lib.Size.grow(h) > ((h < 454) ? 454.0 / h : 1.0)) ? Lib.Ink.wordFloor(small, h, words, 2 * words, Graphics.FONT_XTINY) : null;
        _dateUse = _dateFont;
        _dateTop = _dateY * w - Graphics.getFontHeight(_dateFont) / 2.0;
        _dated = null;
        reloadSettings();
    }

    // The date's font for these words, and where it goes: grown, or the
    // fēnix 8's pixels where they would run past the room their line has
    // (the round screen's width at its edge nearer the rim, less
    // _dateMargin a side). Only when the words change: a day, a look's name.
    protected function fitDate(dc as Dc, words as String) as Void {
        _dated = words;
        var font = _dateFont;
        var floor = _dateFloor;
        if (floor != null) {
            var tall = Graphics.getFontHeight(font);
            var edge = (_dateY * _w - tall / 2.0).toNumber();
            if (_dateY > 0.5) {
                edge += tall;
            }
            if (dc.getTextWidthInPixels(words, font) > Lib.Size.chord(_w, _w, edge, _dateMargin)) {
                font = floor;
            }
        }
        _dateUse = font;
        _dateTop = _dateY * _w - Graphics.getFontHeight(font) / 2.0;
    }

    function reloadSettings() as Void {
        var chosen = Lib.Garden.chosen(choices());
        _pick = chosen[0];
        var held = sampleRegion();
        if (held >= 0) {
            _pick = held;
        }
        _region = regionOf(_pick, _day);
        _time = chosen[1];
        _look = Lib.Look.mode();
        var grows = Lib.Garden.grows();
        if (grows[0] != _grows || grows[1] != _target) {
            _grows = grows[0];
            _target = grows[1];
            _minute = -1;                // read the day again by the new measure
        }
    }

    // How many choices the Region setting has
    function choices() as Number {
        return Plants.REGIONS;
    }

    // The region a choice shows on a day
    function regionOf(pick as Number, day as Number) as Number {
        return (pick >= 0 && pick < Plants.REGIONS) ? pick : 0;
    }

    // What the day has come to, as the stage is taken from it: [how far, the goal]
    function grown(steps as Number, goal as Number) as [Number, Number] {
        return [steps, goal];
    }

    (:live)
    function sampleRegion() as Number {
        return -1;
    }

    // A sample page may hold its own region (Sample.mc)
    (:sample)
    function sampleRegion() as Number {
        return Sample.PAGE[7] as Number;
    }

    function region() as Number {
        return _region;
    }

    function stage() as Number {
        return _stage;
    }

    function night() as Boolean {
        return _night;
    }

    // A frame that lights the face (a start's first, a wake's first) draws
    // what the garden holds: whatever would have to be read or set out
    // again waits a frame, and owes() says so, so the view asks for it
    protected var _lighting as Boolean = false;

    function lighting(on as Boolean) as Void {
        _lighting = on;
    }

    function owes() as Boolean {
        return false;
    }

    // ------------------------------------------------------------ what it shows

    // The time and the date; once a minute what grows the garden, the day and the hour
    function refresh() as Void {
        refreshTime();
        var clock = System.getClockTime();
        // the minute since 1970, not of the hour: standby reads the time alone, and a wake eight hours on in the
        // same minute showed last night's date, garden and evening until the minute turned
        var minute = Time.now().value() / 60;
        if (minute != _minute && !_pinned) {
            _minute = minute;
            readDay(clock);
        }
    }

    // The day held as given, whatever the watch says: for the tests
    function pin(date as String, steps as Number, goal as Number, day as Number, night as Boolean) as Void {
        _pinned = true;
        setDay(date, steps, goal, day, night);
    }

    // 12 or 24 hours is as the watch last said (Lib.Device.flag: kept from
    // the last run at a start, never asked for here): asked after a pause
    // the fēnix 8 takes 170 to 190 ms to answer, and a wake's first frame
    // and every standby frame would wait for it. The view asks afresh once
    // the face is drawn and awake (GardenView.onUpdate).
    (:live)
    function refreshTime() as Void {
        var clock = System.getClockTime();
        var hour = clock.hour;
        if (!Lib.Device.flag(Lib.Device.IS24)) {
            hour = hour % 12;
            hour = (hour == 0) ? 12 : hour;
        }
        _clock = hour.toString() + ":" + clock.min.format("%02d");
    }

    (:sample)
    function refreshTime() as Void {
        _clock = Sample.PAGE[0] as String;
    }

    // The minutes since midnight
    (:live)
    function minuteNow() as Number {
        var clock = System.getClockTime();
        return clock.hour * 60 + clock.min;
    }

    // The sample page's time
    (:sample)
    function minuteNow() as Number {
        var s = Sample.PAGE[0] as String;
        var colon = s.find(":");
        if (colon == null) {
            return 0;
        }
        var h = s.substring(0, colon).toNumber();
        var m = s.substring(colon + 1, s.length()).toNumber();
        return ((h != null) ? h : 0) * 60 + ((m != null) ? m : 0);
    }

    // Whether it is evening: by the clock here
    function evening(clock as System.ClockTime) as Boolean {
        return clock.hour >= EVENING || clock.hour < MORNING;
    }

    (:live)
    protected function readDay(clock as System.ClockTime) as Void {
        var grown = Lib.Garden.read(_grows, _target);      // steps, floors, active minutes or the hours: [how far, the goal]
        var today = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        setDay((today.day_of_week as String).toUpper() + " " + today.day, grown[0], grown[1],
               Lib.Garden.today(), evening(clock));
    }

    (:sample)
    protected function readDay(clock as System.ClockTime) as Void {
        var page = Sample.PAGE;
        setDay(page[1] as String, page[2] as Number, page[3] as Number, page[4] as Number, page[5] as Boolean);
    }

    // The day as read: how far what grows the garden has come, of its goal
    function setDay(date as String, steps as Number, goal as Number, day as Number, night as Boolean) as Void {
        _date = date;
        _day = day;
        _region = regionOf(_pick, day);
        var g = grown(steps, goal);
        _stage = Lib.Garden.stage(g[0], g[1]);
        _night = night;
    }

    function setClock(clock as String) as Void {
        _clock = clock;
    }

    // The garden as one number: the region, the stage, day or evening and
    // the day. (One comparison where a chain of them over an array's
    // elements stalled monkeyc 9.3.0's type checker for half an hour.)
    protected function key() as Number {
        return ((_day % 100000) * 8 + _region) * 18 + _stage * 2 + (_night ? 1 : 0);
    }

    // How many parts the garden is made in: the ground, six plants, the
    // visitors, and standby's lines two plants at a time (a part decodes a
    // sheet or two, never more)
    function full() as Number {
        return 11;
    }

    // Whether what is made is the garden as it is now, and standby's lines are held
    function complete() as Boolean {
        if (_step < full() || (_keeps && _scene == null) || again()) {
            return false;
        }
        return _made == key();
    }

    // Whether what is made went without a picture the pool refused RETRY
    // ago or more: then it is all made again (make())
    protected function again() as Boolean {
        var gap = _gap;
        return gap != null && System.getTimer() - gap >= RETRY;
    }

    // ------------------------------------------------------------ the pictures

    // A picture, or null where the graphics pool has no room for it: get()
    // decodes it into the pool, which is shared with whatever ran before (a
    // heavy face, an activity's map), and answers null or throws when the
    // pool is short. A refusal is held (_gap): nothing more is asked of the
    // pool for what is being made, which goes without its pictures from
    // there (every caller leaves a null out), and it is made again RETRY
    // after. The time and the date are drawn all the while.
    protected function picture(id as ResourceId) as WatchUi.BitmapResource? {
        if (_gap != null) {
            return null;
        }
        var got = null;
        try {
            got = WatchUi.loadResource(id);
            if (got instanceof Graphics.BitmapReference) {
                got = (got as Graphics.BitmapReference).get();
            }
        } catch (e) {
            got = null;
        }
        if (got instanceof WatchUi.BitmapResource) {
            return got as WatchUi.BitmapResource;
        }
        _gap = System.getTimer();
        return null;
    }

    // This region's places at this width, loaded once a region
    protected function places() as Dictionary<String, Array> {
        var at = _at;
        if (at == null || _atFor != _region) {
            _at = null;                  // let the last region's go before this one's is read
            at = WatchUi.loadResource(Plants.at(_region)) as Dictionary<String, Array>;
            _at = at;
            _atFor = _region;
        }
        return at;
    }

    // The region's plants' cells (plant, size, stage), read when first asked for
    protected function cells() as Array<Number> {
        var p = _p;
        if (p == null) {
            p = WatchUi.loadResource(Plants.cells(_region)) as Array<Number>;
            _p = p;
        }
        return p;
    }

    // and its outlines' (plant, size or place, stage)
    protected function lines() as Array<Number> {
        var o = _o;
        if (o == null) {
            o = WatchUi.loadResource(Plants.lines(_region)) as Array<Number>;
            _o = o;
        }
        return o;
    }

    // One more part of the garden; true while there is more to make.
    // Begins again when what it shows has changed, or RETRY after the pool
    // refused one of its pictures.
    function make() as Boolean {
        if (again()) {
            _gap = null;
            _made = -1;
        }
        var now = key();
        if (_made != now) {
            _made = now;
            _step = 0;
            _p = null;
            _o = null;
            _line = Lib.Garden.lineup(Plants.COUNT[_region], _day);
        }
        if (_keeps && (_scene == null || _sceneRef == null)) {
            var at = _noPool;
            if (at != null && System.getTimer() - at < RETRY) {
                return false;                // no room in the pool lately: the time alone for now
            }
            var scene = null;
            try {
                var ref = Graphics.createBufferedBitmap({:width => _w, :height => _w, :colorDepth => 16});
                var made = ref.get();
                if (made instanceof Graphics.BufferedBitmap) {
                    _sceneRef = ref;
                    scene = made;
                }
            } catch (e) {
            }
            _scene = scene;
            if (scene == null) {
                // the pool has no room for the garden (a heavy face or a
                // map before this one): the time and the date stand alone,
                // and the minute's frame after RETRY asks again
                _sceneRef = null;
                _noPool = System.getTimer();
                return false;
            }
            _noPool = null;
            _step = 0;
        }
        part(places(), _step);
        _step++;
        if (_step >= full()) {
            _p = null;                   // made: the tables are read again when it is next made
            _o = null;
        }
        return _step < full();
    }

    // Part `step` of the garden, into its bitmap
    protected function part(at as Dictionary<String, Array>, step as Number) as Void {
        var scene = _scene;
        if (scene == null) {
            return;
        }
        var dc = scene.getDc();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        if (step == 0) {
            ground(dc, at);
        } else if (step <= Lib.Garden.SHOWN) {
            plant(dc, at, step - 1);
        } else if (step == Lib.Garden.SHOWN + 1) {
            _p = null;                   // the plants are down
            company(dc, at);
        } else {
            var from = 2 * (step - Lib.Garden.SHOWN - 2);
            holdLines(at, from, from + 2);
        }
    }

    // ------------------------------------------------------------ the sheets

    // Which of a plant's pictures holds stage `k`: `firsts` is each one's first stage
    protected function sheetOf(firsts as Array<Number>, k as Number) as Number {
        var n = 0;
        for (var i = 1; i < firsts.size(); i++) {
            if (firsts[i] <= k) {
                n = i;
            }
        }
        return n;
    }

    // A cell of a sheet, from the table of them (two numbers a cell: where
    // its corner goes from the root, and its size): cell `i`, in the row
    // that `first` begins. [x in the sheet, width, height, the corner's x
    // and y from the root]
    protected function cell(table as Array<Number>, first as Number, i as Number) as Array<Number> {
        var x = 0;
        for (var j = first; j < i; j++) {
            x += (table[2 * j + 1] >> 11) + Plants.GAP;
        }
        var at = table[2 * i];
        var size = table[2 * i + 1];
        return [x, size >> 11, size & 2047, (at >> 11) - 1024, (at & 2047) - 1024] as Array<Number>;
    }

    // A cell of a sheet set down with its corner at (x, y): the sheet through a clip
    protected function stamp(dc as Dc, x as Number, y as Number, sheet as WatchUi.BitmapResource,
                             sx as Number, sy as Number, w as Number, h as Number) as Void {
        var left = (x < 0) ? 0 : x;
        var top = (y < 0) ? 0 : y;
        if (w - (left - x) <= 0 || h - (top - y) <= 0) {
            return;
        }
        dc.setClip(left, top, w - (left - x), h - (top - y));
        dc.drawBitmap(x - sx, y - sy, sheet);
        dc.clearClip();
    }

    // What the plants stand on and in: the layout's
    protected function ground(dc as Dc, at as Dictionary<String, Array>) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
    }

    // Where the plant in spot `spot` stands, how big, which of the region's
    // list it is and how far it is turned: [x, y, size, plant, degrees clockwise]
    protected function spotOf(at as Dictionary<String, Array>, spot as Number) as Array<Number> {
        var spots = at["spots"] as Array<Number>;
        return [spots[4 * spot], spots[4 * spot + 1], spots[4 * spot + 2], _line[spot % _line.size()], spots[4 * spot + 3]] as Array<Number>;
    }

    // The plant in a spot, at today's stage, upright
    protected function plant(dc as Dc, at as Dictionary<String, Array>, spot as Number) as Void {
        if (spot >= _line.size()) {
            return;
        }
        var s = spotOf(at, spot);
        var n = sheetOf(Plants.SHEETS, _stage);
        var base = (s[3] * Plants.SIZES + s[2]) * Lib.Garden.STAGES;
        var c = cell(cells(), base + Plants.SHEETS[n], base + _stage);
        var sheet = picture(Plants.pictures(_region, s[3])[s[2] * Plants.SHEETS.size() + n]);
        if (sheet != null) {
            stamp(dc, s[0] + c[3], s[1] + c[4], sheet, c[0], 0, c[1], c[2]);
        }
    }

    // Whoever visits the plants in their last stage: by day themselves,
    // [x, y, then the cell in the region's picture of them: x, y, width,
    // height] each, upright wherever a turned plant has put them; by
    // evening a firefly in each one's place, [x, y] (its middle)
    protected function guests(at as Dictionary<String, Array>) as Array<Array<Number> > {
        var out = [] as Array<Array<Number> >;
        if (_stage < Lib.Garden.STAGES - 1 || _line.size() == 0) {
            return out;
        }
        var all = WatchUi.loadResource(Plants.company(_region)) as Array<Array<Array<Number> > >;     // read here, and let go
        for (var spot = 0; spot < _spots; spot++) {
            var s = spotOf(at, spot);
            var who = all[s[3]][s[2]];
            if (who.size() == 0) {
                continue;
            }
            var cos = 1.0;
            var sin = 0.0;
            if (s[4] != 0) {
                var turn = Math.toRadians(s[4]);
                cos = Math.cos(turn);
                sin = Math.sin(turn);
            }
            for (var v = 0; v + 7 < who.size(); v += 8) {
                var mx = who[v + 2];
                var my = who[v + 3];
                var x = s[0] + Math.round(mx * cos - my * sin).toNumber();
                var y = s[1] + Math.round(mx * sin + my * cos).toNumber();
                if (_night) {
                    out.add([x, y] as Array<Number>);
                } else {
                    out.add([x + who[v] - mx, y + who[v + 1] - my, who[v + 4], who[v + 5], who[v + 6], who[v + 7]] as Array<Number>);
                }
            }
        }
        return out;
    }

    protected function firefly(dc as Dc, x as Number, y as Number) as Void {
        // three pixels across, as the preview draws it (a radius of 2 is five, and read as a lamp)
        dc.setColor(FIREFLY, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 1);
    }

    protected function company(dc as Dc, at as Dictionary<String, Array>) as Void {
        var who = guests(at);
        var sheet = null;
        for (var i = 0; i < who.size(); i++) {
            var g = who[i];
            if (g.size() < 6) {
                firefly(dc, g[0], g[1]);
            } else {
                if (sheet == null) {
                    sheet = picture(Plants.visitors(_region));
                    if (sheet == null) {
                        return;              // no room in the pool for them
                    }
                }
                stamp(dc, g[0], g[1], sheet, g[2], g[3], g[4], g[5]);
            }
        }
    }

    // Standby's outlines for the garden as it stands, loaded while awake:
    // those of the plants in spots `from` up to `to`
    protected function holdLines(at as Dictionary<String, Array>, from as Number, to as Number) as Void {
        var k = Lib.Garden.resting(_stage);
        var n = sheetOf(Plants.LINES, k);
        var table = lines();
        for (var spot = from; spot < to && spot < _lines.size(); spot++) {
            if (spot >= _line.size() || spot >= Lib.Garden.SHOWN) {
                _lines[spot] = null;
                continue;
            }
            var s = spotOf(at, spot);
            var base = (s[3] * Plants.SIZES + s[2]) * Lib.Garden.GROWTH;
            var c = cell(table, base + Plants.LINES[n], base + k);
            _lines[spot] = picture(Plants.outlines(_region, s[3])[s[2] * Plants.LINES.size() + n]);
            _linesAt[2 * spot] = s[0] + c[3];
            _linesAt[2 * spot + 1] = s[1] + c[4];
            _cut[4 * spot] = c[0];
            _cut[4 * spot + 1] = 0;
            _cut[4 * spot + 2] = c[1];
            _cut[4 * spot + 3] = c[2];
        }
    }

    // ------------------------------------------------------------ the drawing

    // The garden as far as it is made
    protected function backdrop(dc as Dc) as Void {
        var scene = _scene;
        if (scene != null && _step > 0) {
            dc.drawBitmap(0, 0, scene);
        }
    }

    // What a face sets over its garden and under the time: nothing here
    protected function over(dc as Dc) as Void {
    }

    // A press and hold at (x, y): true when the face took it for its own
    function pressed(x as Number, y as Number) as Boolean {
        return false;
    }

    // The editor's reading slot at (x, y), or null: none in a face with no readings
    function slotAt(x as Number, y as Number) as Number? {
        return null;
    }

    // The watch face editor changed a setting, or the phone app or the menu
    // on the watch did: a face with settings of its own keeps their record here
    function editorChanged() as Void {
    }

    function phoneChanged() as Void {
    }

    // The colours the wearer chooses that only their own look shows, as one
    // number: the time's (every other look has the time in a colour of its own)
    function inks() as Number {
        return _time;
    }

    // The wearer's own look put on where another is: a colour chosen in the
    // watch face editor is seen in no other
    function yours() as Void {
        if (_look != Lib.Look.YOURS) {
            Lib.Look.take(Lib.Look.YOURS);
            _look = Lib.Look.YOURS;
        }
    }

    // The garden, then the time and the date
    function draw(dc as Dc) as Void {
        backdrop(dc);
        over(dc);
        var day = Lib.Look.today();
        dc.setColor(Lib.Garden.ink(_look, _time, day), Graphics.COLOR_TRANSPARENT);
        dc.drawText(_w / 2, _timeTop, _timeFont, _clock, Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(Lib.Garden.dateInk(_look, _time, day), Graphics.COLOR_TRANSPARENT);
        // a hold's look name stands in the date's place for a moment
        var words = Lib.Look.shown() ? Lib.Look.title(_look, Choices.DAILY) : _date;
        var dated = _dated;
        if (dated == null || !dated.equals(words)) {
            fitDate(dc, words);
        }
        dc.drawText(_w / 2, _dateTop, _dateUse, words, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // Standby's earth under the outlines: the layout's
    protected function restingGround(dc as Dc, at as Dictionary<String, Array>, ox as Number, oy as Number) as Void {
    }

    // One of standby's outlines, its corner at (x, y): its cell of the sheet held
    protected function restingLine(dc as Dc, spot as Number, x as Number, y as Number, line as WatchUi.BitmapResource) as Void {
        stamp(dc, x, y, line, _cut[4 * spot], _cut[4 * spot + 1], _cut[4 * spot + 2], _cut[4 * spot + 3]);
    }

    // What standby shows whether or not the garden is made: the layout's
    protected function restingFrame(dc as Dc, ox as Number, oy as Number) as Void {
    }

    // Standby: the outlines held on their earth and a hollow time, all shifted by (ox, oy)
    function drawStandby(dc as Dc, ox as Number, oy as Number) as Void {
        var at = _at;
        if (at != null && _step >= full()) {
            dc.setPenWidth(1);
            restingGround(dc, at, ox, oy);
            for (var spot = 0; spot < _lines.size(); spot++) {
                var line = _lines[spot];
                if (line != null) {
                    restingLine(dc, spot, _linesAt[2 * spot] + ox, _linesAt[2 * spot + 1] + oy, line);
                }
            }
        }
        dc.setPenWidth(1);
        restingFrame(dc, ox, oy);
        var ink = Lib.Garden.scale(Lib.Garden.ink(_look, _time, Lib.Look.today()), Lib.Garden.HOLLOW);
        Lib.Aod.drawHollowText(dc, _w / 2 + ox, _timeTop + oy, _timeFont, _clock, ink, Graphics.TEXT_JUSTIFY_CENTER);
    }
}
