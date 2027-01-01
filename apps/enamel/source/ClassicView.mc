// Installed by designs/gen_classic.py from designs/classic/mc/ClassicView.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// The classical faces' view, the same for every one of them.
//
// What stands still is drawn once each ten seconds into a screen-sized
// bitmap: the dial's picture, the hands' shadows on it, the markers that
// stand up out of those shadows, then the hour and the minute hand. Each
// frame is that bitmap copied, and the second hand over it with its own
// shadow. The minute hand creeps as a watch's does: ten seconds on, a sixth
// of a minute further.
//
// How it lights quickly: a start's first frame is the whole watch drawn in
// lines and flat metal (Dial.plain) on the dial's own colour, straight to the
// screen. The dial's picture comes in four strips, one a frame, for a
// picture's first draw is the slow one (1.5 ms for each thousand pixels),
// into the bitmap where nobody sees it half done; then the watch is composed
// and stays. A wake with nothing changed is one copy and the second hand.
//
// The second hand sweeps (twenty frames a second, all the watch has), ticks,
// or is off. Frames are asked for only while the screen is lit, and with a
// tick only while the hand trembles.
//
// Where the graphics pool has no room for the bitmap or the picture, the
// watch in lines stands in, and is asked again after a minute.
//
// Standby (always-on): the hands and the markers in thin light on black,
// moved each minute (Lib.Aod), and no second hand.
class ClassicView extends WatchUi.WatchFace {

    private const FRAME = 50;                  // ms between frames: the least the watch gives
    private const MOST_FRAMES = 4;
    private const STEP = 10;                   // s the minute hand stands before it creeps on
    private const SHIFT = 0.005;               // standby's step each minute
    private const RETRY = 60000;               // ms before the graphics pool is asked again

    private var _w as Float = 454.0;
    private var _c as Float = 227.0;
    private var _awake as Boolean = true;
    private var _burnIn as Boolean = false;
    private var _late as Boolean = true;       // a start's first frame

    private var _hour as Number = 10;
    private var _minute as Number = 9;
    private var _second as Number = 36;
    private var _fixed as Boolean = false;     // the tests and the sample pages set the time
    private var _ms as Float = 36000.0;        // into the minute, for the second hand

    private var _paper as Paper;
    private var _look as Number = 0;           // Lib.Look's: kept, for asking reads the store, 5 ms and more
    private var _lookDay as Number = 0;
    private var _seconds as Number = 0;

    // The dial's picture, in strips from the top
    private var _strips as Array<BitmapType> = [] as Array<BitmapType>;
    private var _ready as Boolean = false;     // all of them decoded
    private var _bitmap as Graphics.BufferedBitmap? = null;
    private var _refusedAt as Number? = null;
    private var _shows as Number = -1;         // what the bitmap holds, in one number; -1: nothing
    private var _over as Graphics.BufferedBitmap? = null;      // what of the hands lies over the small seconds,
    private var _covered as Boolean = false;                   // when any does (Well)
    private var _under as Number = 0;          // what of the dial's own moves under them (Under)
    private var _hourEdges as Array<Float> = [] as Array<Float>;
    private var _minuteEdges as Array<Float> = [] as Array<Float>;
    private var _font as FontType? = null;     // the look's name

    // The clock between its seconds: the watch gives whole ones
    private var _zero as Number? = null;       // System.getTimer() at which this minute's second 0 fell
    private var _shown as Float = 0.0;         // where the hand is taken to be from, eased to _zero
    private var _lastSecond as Number = -1;
    private var _lastAt as Number = 0;
    private var _turnedAt as Number = 0;       // when the last second was seen to come

    private var _pacer as Lib.Motion.Pacer;
    private var _log as Lib.Timing.Log;

    function initialize() {
        _log = new Lib.Timing.Log(Face.NAME);
        WatchFace.initialize();
        _pacer = new Lib.Motion.Pacer(FRAME, MOST_FRAMES);
        _burnIn = Lib.Aod.required();
        _paper = Looks.paper();
        reloadSettings();
        sampled();
    }

    // A sample build's page (Sample.mc) in place of the clock
    (:live)
    private function sampled() as Void {
    }

    (:sample)
    private function sampled() as Void {
        var page = Sample.PAGE;
        setTime(page[0], page[1], page[2]);
        if (page[4] >= 0) {
            _seconds = page[4];
        }
        if (page[3] == 1) {
            _awake = false;
            _burnIn = true;
        }
        if (page[5] >= 0) {
            _paper = Face.paper(page[5]);
        }
        if (page[6] >= 0) {
            Lib.Look.take(page[6]);
            _look = page[6];
            _paper = Looks.paper();
        }
    }

    function reloadSettings() as Void {
        _look = Lib.Look.mode();
        _lookDay = Lib.Look.today();
        var was = _paper.finish;
        _paper = Looks.paper();
        _seconds = Looks.seconds();
        if (_paper.finish != was) {
            Turned.letGo();
            _strips = [] as Array<BitmapType>;
            _ready = false;
        }
        _shows = -1;
    }

    function onLayout(dc as Dc) as Void {
        _w = dc.getWidth().toFloat();
        _c = _w / 2.0;
        _font = Lib.Fmt.wordFont("RobotoCondensedRegular", dc.getHeight(), 0.050, 0.066, Graphics.FONT_TINY);
        Dial.load();
        _bitmap = null;
        _shows = -1;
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
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        Lib.Device.woke();
        Lib.Editor.woke();
        _awake = true;
        _log.wake();
        _pacer.onExitSleep();
        WatchUi.requestUpdate();
    }

    // ------------------------------------------------------------ the time

    private function read(now as Number) as Void {
        if (_fixed) {
            return;
        }
        var clock = System.getClockTime();
        _hour = clock.hour;
        _minute = clock.min;
        _second = clock.sec;
        tell(now, clock.sec);
    }

    // Where between two seconds the clock is. It gives whole ones, so the
    // moment one turns into the next is what tells: seen between two frames,
    // it is known to within a frame, and kept from then on. Until one has
    // been seen the hand goes by the second alone, and is eased, never
    // jumped, to where it should be.
    function tell(now as Number, second as Number) as Void {
        var gap = now - _lastAt;
        var turned = second != _lastSecond;
        if (turned) {
            _turnedAt = now;
        }
        var zero = _zero;
        var here = now - second * 1000;
        if (zero != null) {
            // kept from the minute before: brought to this one
            var off = here - zero;
            off -= Math.round(off / 60000.0).toNumber() * 60000;
            if ((off < -1200 || off > 1200) && (gap <= 0 || gap >= 160)) {
                zero = null;                    // the clock was set while nobody looked
            } else {
                zero = here - off;
            }
        }
        if (zero == null || (turned && gap > 0 && gap < 160 && (here - zero > 60 + gap || here - zero < 0))) {
            var fresh = (gap > 0 && gap < 160) ? here - gap / 2 : here;
            _shown = (zero == null) ? 0.0 : _shown + (zero - fresh);
            zero = fresh;
        }
        _zero = zero;
        _lastSecond = second;
        _lastAt = now;
        var left = _shown * 0.9;                // what is left of a correction, eased away,
        if (gap > 0 && _shown - left < -0.8 * gap) {
            left = _shown + 0.8 * gap;          // and never so quickly that the hand turns back
        }
        _shown = left;
        if (_shown < 1.0 && _shown > -1.0) {
            _shown = 0.0;
        }
        _ms = (now - zero - _shown).toFloat();
    }

    // The angle of the second hand now
    private function secondAt(now as Number) as Float {
        if (_fixed) {
            return Seconds.at(_ms, Seconds.SWEEP);
        }
        if (_seconds == Seconds.TICK) {
            if (!_pacer.proven()) {
                return _second * 6.0;           // no frame is sure to follow: it stands on its second
            }
            return Seconds.at(_second * 1000.0 + ((now - _turnedAt < 1000) ? now - _turnedAt : 999), Seconds.TICK);
        }
        return Seconds.at(_ms, Seconds.SWEEP);
    }

    // For the tests and the sample pages: a time that stands
    function setTime(hour as Number, minute as Number, ms as Number) as Void {
        _fixed = true;
        _hour = hour;
        _minute = minute;
        _ms = ms.toFloat();
        _second = ms / 1000;
    }

    // For the tests: awake or in standby, as on a watch that has it
    function setAwake(awake as Boolean) as Void {
        _burnIn = true;
        _pacer.setStill();
        if (awake) {
            onExitSleep();
        } else {
            onEnterSleep();
        }
    }

    // For the tests: a dial by number, or with -1 the settings' own
    function setPaper(paper as Paper, seconds as Number) as Void {
        Turned.letGo();
        _strips = [] as Array<BitmapType>;
        _ready = false;
        _paper = paper;
        _seconds = seconds;
        _shows = -1;
    }

    // For the tests: whether the picture is in the bitmap; ms into the minute
    function finished() as Boolean {
        return _shows >= 0 && (_ready || _paper.finish < 0);
    }

    function into() as Float {
        return _ms;
    }

    // ------------------------------------------------------------ drawing

    function onUpdate(dc as Dc) as Void {
        var asleep = !_awake && _burnIn;
        if (_look == Lib.Look.DAILY && Lib.Look.today() != _lookDay) {
            reloadSettings();
        }
        if (Lib.Pool.plain(dc, asleep)) {
            letGo();
            _pacer.want(false);
            return;
        }
        var started = System.getTimer();
        _pacer.step(started);
        read(started);
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        if (asleep) {
            standby(dc);
            if (Lib.Pool.plain(dc, true)) {
                letGo();                        // refused in this frame, the only one this minute: the time alone over it
            }
            _pacer.want(false);
            _log.standby(started);
            standing();
            return;
        }
        var named = Lib.Look.shown();
        // In the watch's own face editor a frame comes only when the wearer does
        // something, and one asked for does not: the dial's picture is loaded
        // whole and drawn in the frame there is, so the dial chosen is the dial seen
        var whole = Lib.Editor.on;
        if (_late) {
            _late = false;
            if (!whole) {
                // a start's first frame: the watch in lines, straight to the screen
                compose(dc, false, false, started);
                second(dc, started);
                WatchUi.requestUpdate();
                _log.frame(started, false);
                _pacer.want(false);
                return;
            }
        }
        var made = _bitmap != null || whole;
        var bitmap = buffer(dc, started);
        var loading = bitmap != null && !_ready && _paper.finish >= 0 && _refusedAt == null;
        if (loading) {
            nextStrip();
            while (whole && !_ready && _refusedAt == null) {
                nextStrip();
            }
        }
        if (bitmap == null || !made || (loading && !_ready)) {
            // no bitmap, or one only now made, or its picture not in yet: the
            // watch in lines again, straight to the screen. Into the bitmap it
            // took up to five times as long (Three Dials, the Surface, 2026-12-29)
            compose(dc, false, named, started);
            second(dc, started);
            _log.frame(started, bitmap == null);
            _pacer.want(false);
            if (bitmap != null) {
                WatchUi.requestUpdate();        // the next strip, or the bitmap filled
            }
            return;
        }
        var shows = ((((_hour % 12) * 60 + _minute) * 60 + creep()) * 2 + (named ? 1 : 0)) * 2 + (_ready ? 1 : 0);
        var under = Under.key();
        if (shows != _shows || under != _under) {
            _under = under;
            var bdc = bitmap.getDc();
            if (bdc has :setAntiAlias) {
                bdc.setAntiAlias(true);
            }
            compose(bdc, _ready, named, null);
            _shows = shows;
        }
        dc.drawBitmap(0, 0, bitmap);
        if (Face.WELL.size() == 0) {
            second(dc, started);
        } else {
            small(dc, started);
        }
        _log.frame(started, true);
        _pacer.want(!_fixed && _awake && moving(started));
        filmed(started);
    }

    // A film build (film.jungle): the clock as it runs, and a line as the watch
    // stands whole, "film 1 <ms>", for scripts/simdo.py --film to photograph it by;
    // then how evenly the frames came, over a time that has the minute hand's step in it
    (:nofilm)
    private function filmed(now as Number) as Void {
    }

    (:film)
    private const REEL = 12000;
    (:film)
    private var _reel as Array<Number> = [-1, 0, 0, 0, 0, 0] as Array<Number>;   // began, frames, the last, the longest gap, its second, times the hand turned back
    (:film)
    private var _reelAt as Float = 0.0;        // ms into the minute, the frame before
    (:film)
    private function filmed(now as Number) as Void {
        var r = _reel;
        if (!_ready || r[0] == -2) {
            return;
        }
        if (r[0] == -1) {
            Lib.Timing.say("film 1 " + (REEL + 800));      // till past the line below
            r[0] = now;
        } else if (now - r[2] > r[3]) {
            r[3] = now - r[2];
            r[4] = _second;
        }
        if (_ms < _reelAt && _reelAt - _ms < 30000.0) {
            r[5]++;                             // not a new minute
        }
        _reelAt = _ms;
        r[1]++;
        r[2] = now;
        if (now - r[0] >= REEL) {
            Lib.Timing.say("film over: " + r[1] + " frames in " + (now - r[0]) + " ms, the longest gap " + r[3] + " ms, at second " + r[4]
                + ", turned back " + r[5] + " times");
            r[0] = -2;
        }
    }

    // A sample's standby page says that it is drawn: with no line about it, the
    // page before it, still on the screen, was taken for it (2026-12-28)
    (:live)
    private function standing() as Void {
    }

    (:sample)
    private function standing() as Void {
        Lib.Timing.say("standby drawn");
    }

    // Whether the second hand asks for another frame
    private function moving(now as Number) as Boolean {
        if (_seconds == Seconds.SWEEP) {
            return true;
        }
        return _seconds == Seconds.TICK && now - _turnedAt < Seconds.RING;
    }

    // The second of the minute the minute hand stands at
    private function creep() as Number {
        return (_seconds == Seconds.OFF) ? 0 : _second / STEP * STEP;
    }

    // Everything but the second hand, from the dial up; and, straight to the
    // screen (`now`: then), a small second hand in its place under the others
    private function compose(dc as Dc, pictured as Boolean, named as Boolean, now as Number?) as Void {
        var c = _c;
        var w = _w;
        var paper = _paper;
        var degs = Hands.angles(_hour, _minute, creep());
        var hour = Geo.along(degs[0]);
        var minute = Geo.along(degs[1]);
        if (pictured) {
            var y = 0;
            if (_strips[0].getWidth() < w) {
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);       // strips no wider than the round is there
                dc.clear();
            }
            for (var i = 0; i < _strips.size(); i++) {
                dc.drawBitmap((w.toNumber() - _strips[i].getWidth()) / 2, y, _strips[i]);
                y += _strips[i].getHeight();
            }
        } else {
            dc.setColor(paper.ground, paper.ground);
            dc.clear();
            Dial.plain(dc, c, w, paper);
        }
        Under.draw(dc, c, w, _hour, _minute, paper, pictured);         // first, so the hands' shadows fall on it too
        if (named) {
            name(dc, degs);
        }
        if (paper.depth && pictured) {
            if (!Turned.shades(dc, c, w, degs)) {
                Hands.shadows(dc, c, w, hour, minute);
            }
            Dial.raised(dc, c, w, degs[1], minute, paper);
        }
        if (Face.WELL.size() > 0) {
            if (now == null) {
                cover(degs, hour, minute);
            } else if (_seconds != Seconds.OFF && _awake) {
                Well.hand(dc, c, w, secondAt(now), paper);
            }
        }
        _hourEdges = Geo.edges(Geo.turned(Face.HOUR, hour, c, c + Face.HOUR_AT * w, w, 0.0));
        if (!Turned.hands(dc, c, w, degs, minute, _hourEdges, paper, pictured)) {
            Hands.draw(dc, c, w, degs, hour, minute, _hourEdges, paper);
        }
        _minuteEdges = Geo.edges(Geo.turned(Face.MINUTE, minute, c, c, w, 0.0));
    }

    // The small second hand over the bitmap, and over it what lies over it.
    // Where the pool has no room for that, it isn't drawn while a hand is there
    private function small(dc as Dc, now as Number) as Void {
        var over = _over;
        if (_seconds == Seconds.OFF || !_awake || (_covered && over == null)) {
            return;
        }
        Well.hand(dc, _c, _w, secondAt(now), _paper);
        if (_covered && over != null) {
            var half = over.getWidth() / 2;
            dc.drawBitmap(_c.toNumber() - half, (_c + Face.WELL[0] * _w).toNumber() - half, over);
        }
    }

    // The hands again, those that lie over the small seconds, on a bitmap of
    // its size that is clear where they are not
    private function cover(degs as [Float, Float], hour as [Float, Float], minute as [Float, Float]) as Void {
        var hours = Face.HOUR_AT == 0.0 && Well.under(degs[0]);
        var minutes = Well.under(degs[1]);
        _covered = hours || minutes;
        if (!_covered || _seconds == Seconds.OFF) {
            return;
        }
        var half = Math.ceil(Face.WELL[1] * _w).toNumber();
        if (_over == null) {
            try {
                _over = Graphics.createBufferedBitmap({:width => 2 * half, :height => 2 * half, :alphaBlending => Graphics.ALPHA_BLENDING_FULL}).get() as Graphics.BufferedBitmap?;
            } catch (e) {
                _over = null;
            }
        }
        var over = _over;
        if (over == null) {
            return;
        }
        var dc = over.getDc();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_TRANSPARENT, Graphics.COLOR_TRANSPARENT);
        dc.clear();
        var x = _c - (_c.toNumber() - half);
        var y = _c - ((_c + Face.WELL[0] * _w).toNumber() - half);
        Hands.over(dc, x, y, _w, degs, hour, minute, hours, minutes, _paper);
    }

    private function second(dc as Dc, now as Number) as Void {
        if (_seconds != Seconds.OFF && _awake && Face.WELL.size() == 0) {     // a solar watch asleep draws once a minute
            var deg = secondAt(now);
            if (!_ready || !Turned.second(dc, _c, _w, deg, _hourEdges, _minuteEdges, _paper)) {
                Seconds.draw(dc, _c, _w, deg, _hourEdges, _minuteEdges, _paper);
            }
        }
    }

    // The look's name on the dial, under the hands, below the centre or
    // above it, whichever is further from where they point, where this dial has
    // room for it (Face.NAMED)
    private function name(dc as Dc, degs as [Float, Float]) as Void {
        var font = Lib.Pool.font(_font);
        if (font == null) {
            return;
        }
        var below = 0;
        below += (degs[0] > 90.0 && degs[0] < 270.0) ? 1 : -1;
        below += (degs[1] > 90.0 && degs[1] < 270.0) ? 1 : -1;
        dc.setColor(_paper.ink, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_c, _c + Face.NAMED[(below > 0) ? 0 : 1] * _w, font, Looks.title(),
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // The next strip of the dial's picture: loaded, and drawn once where it
    // will not be seen, into a bitmap of one pixel (Turning's way)
    private function nextStrip() as Void {
        var i = _strips.size();
        var it = null as Object?;
        try {
            var got = WatchUi.loadResource(Face.strip(_paper.finish, i)) as Object?;
            it = (got instanceof Graphics.ResourceReference) ? got.get() as Object? : got;
        } catch (e) {
            it = null;
        }
        if (it == null) {
            refused();
            return;
        }
        var strip = it as BitmapType;
        var one = dot();
        if (one != null) {
            one.getDc().drawBitmap(0, 0, strip);
        }
        Turned.next(_paper.finish, (one != null) ? one.getDc() : null);
        _strips.add(strip);
        _ready = _strips.size() == Face.STRIPS;
    }

    private function dot() as Graphics.BufferedBitmap? {
        if (!(Graphics has :createBufferedBitmap)) {
            return null;
        }
        try {
            return Graphics.createBufferedBitmap({:width => 1, :height => 1}).get() as Graphics.BufferedBitmap?;
        } catch (e) {
            return null;
        }
    }

    // The bitmap, or null: the pool has no room for it, or had none less
    // than a minute ago
    private function buffer(dc as Dc, now as Number) as Graphics.BufferedBitmap? {
        var at = _refusedAt;
        if (at != null) {
            if (now >= at && now - at < RETRY) {
                return _bitmap;
            }
            _refusedAt = null;
        }
        if (_bitmap == null && (Graphics has :createBufferedBitmap)) {
            try {
                // the bitmap itself, not its reference: held so, the pool can't take it back
                _bitmap = Graphics.createBufferedBitmap({:width => dc.getWidth(), :height => dc.getHeight()}).get() as Graphics.BufferedBitmap?;
            } catch (e) {
                _bitmap = null;
            }
            if (_bitmap == null) {
                refused();
            }
            _shows = -1;
        }
        return _bitmap;
    }

    // The pool had no room: what was loaded of the picture is let go, so
    // there is room for the rest
    private function refused() as Void {
        Turned.letGo();
        _strips = [] as Array<BitmapType>;
        _ready = false;
        _refusedAt = System.getTimer();
    }

    private function letGo() as Void {
        refused();
        _bitmap = null;
        _over = null;
        _shows = -1;
    }

    // Always-on: once a minute, all in lines
    private function standby(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        var off = Lib.Aod.offset(_minute, Math.round(SHIFT * _w).toNumber());
        var x = _c + off[0];
        var y = _c + off[1];
        var degs = Hands.angles(_hour, _minute, 0);
        Dial.standby(dc, x, y, _w, _paper);
        Under.standby(dc, x, y, _w, _hour, _minute, _paper);
        if (Face.LIT) {
            Hands.glowing(dc, Face.HOUR_GLOW, Geo.along(degs[0]), x, y + Face.HOUR_AT * _w, _w, _paper.line);
            Hands.glowing(dc, Face.MINUTE_GLOW, Geo.along(degs[1]), x, y, _w, _paper.line);
        } else {
            Hands.thin(dc, Face.HOUR, Geo.along(degs[0]), x, y + Face.HOUR_AT * _w, _w, _paper.line, true);
            Hands.thin(dc, Face.MINUTE, Geo.along(degs[1]), x, y, _w, _paper.line, false);
        }
    }
}
