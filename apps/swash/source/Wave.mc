// Installed by designs/gen_opus.py from designs/opus/mc/Wave.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

// Swash's sea. It is clear water over the sand and the numerals, and it is
// the hour's: on the hour it lies at the screen's foot, it comes in minute by
// minute, and before the next hour it is over the whole of the minutes' row.
//
// What makes it water is that what is under it wavers: the picture there is
// copied in rows, each a little aside, as a moving surface bends what is seen
// through it (waver). Over that lie (designs/gen_opus_sea.py) the light in the
// shallows, the ripples of the surface with the sky on them, and the foam at
// its edge, which opens as it ages and has its shadow on the sand. The colours
// under the water are the palette's: a pixel's group (Face.GROUPS) is how far
// up from the sea it is, and a group the water covers goes to the colours it
// has down there, where the numerals are lighter and the sand darker, so the
// time reads as well through the water as beside it. A group the water has
// left is wet, and dries.
//
// A minute's wave runs in from below, over the water there is, and breaks up
// the sand past the minutes' row; under its foam the digit that changes is
// written anew, from the foot up, as the foam goes by. A new hour's takes all
// of it, and goes out to where the tide begins again. A press and hold sends
// one over everything, in the next colouring's water. The front of a wave is
// drawn in strips, each a little ahead of or behind its neighbours, so that
// its shape changes as it runs (foam). As you raise your wrist the water only
// swells and falls back, and the light goes on moving a while: nothing hides
// the time while you look for it. With the Motion setting off it all lies
// still, and the tide still comes in. In the watch's own face editor, where
// a frame is all of it, the sea is in from the first and lies still.
class WaveView extends TextureView {

    static const LOW = 0.075;              // the water's edge, up from the screen's foot, of the width: on the hour,
    static const HIGH = 0.505;             // and as the next one comes
    static const AWAY = -0.10;              // out of sight
    static const UP = 1000;                 // ms into a wave it is at its top,
    static const STAY = 150;                // stays
    static const DOWN = 1900;               // and goes back
    static const LASTS = 3050;
    static const BENDS = 1700;              // its front bends till then
    static const DRIES = 900;               // the sand it left takes to dry
    static const COMES = 1600;              // a start's: the sea comes in to where the hour has it
    static const LAPS = 4600;               // a wake's two swells,
    static const WASH = 8000;               // and how long the light moves
    static const SWELL = 0.055;             // how high the first is
    static const HALF = 0.604;             // how high the minutes' row takes a wave, and everything
    static const WHOLE = 1.17;
    static const CUTS = [0.16, 0.251, 0.343, 0.435, 0.527, 0.618, 0.71, 0.802, 0.894] as Array<Float>;       // how high each group ends
    static const EDGE = 0.075;             // the edge's middle down from a picture's top
    static const SLOPE = 0.13;             // the edge is as much higher on the right as this, of the width
    static const NEXT = 0.275;             // from one of the surface down to the next
    static const ROWS = 2;                  // and how many: further out it has none
    static const WAVER = 0.007;           // how far aside what is under water is seen, at the most
    static const TALLEST = 12;              // px: its rows are 3, and twice that and again on a watch that is slow at them
    static const RUNNING = 6;               // px: and at least so tall in a wave, whose frames have the most to draw
    static const PATIENCE = 40;             // ms: what it may take of a frame
    private var _row as Number = 3;
    private var _slow as Number = 0;                     // frames in a row it took longer
    static const SIDE = 0.075;              // how much wider than the screen it is, each side
    static const UNDER = 0.055;             // a digit is written anew this far behind the foam's front
    static const COLUMNS = 8;               // and, with the ground, in this many columns, for the front slopes
    static const STRIPS = 38;               // a running front's
    static const LAYERS = 5;                // the pictures: the foam's three, the last at rest; the shallows; the surface

    private var _layers as Array<BitmapResource?> = [null, null, null, null, null] as Array<BitmapResource?>;
    private var _got as Number = 0;                      // how many have been asked for
    private var _noSea as Boolean = false;               // the watch had no room for them: the sand alone
    private var _in as Boolean = false;                  // the sea has come in
    private var _level as Float = AWAY;                  // where it lies
    private var _lay as Float = AWAY;                    // and lay in the last frame at rest: a wave begins there
    private var _soaks as Array<Array<Number> >? = null; // the colouring's wet palette and its palette under water,
    private var _soaksOf as Number = -1;                 // and which colouring's they are
    private var _tidal as Array<Number>? = null;         // the palette at rest with the water where it lies: made of
    private var _tidalOf as Array<Number>? = null;       // this one
    private var _tidalAt as Float = AWAY;                // and for this level
    private var _dry as Array<Number> = [] as Array<Number>;      // each group: -2 dry, -1 wet, or when the water left it (ms into the wave)
    private var _made as Array<Number> = [] as Array<Number>;     // and its state as last painted, so what has not changed is not made again
    private var _water as Array<Number>? = null;         // the palette at work, for a swell's
    private var _wash as Number = -1;                    // ms into a wake's swells (-1: none, -2: owed)
    private var _coming as Boolean = false;              // or a start's coming in
    private var _drift as Float = 0.0;                   // s the light has moved
    private var _old as Number = 1;                      // the colouring a hold leaves
    private var _written as Array<Number> = [] as Array<Number>;  // how far up each changed digit, or each column, is written anew
    private var _sand as BitmapResource? = null;         // the ground, while a wave that takes it runs
    private var _to as Array<Number> = [] as Array<Number>;       // the time a minute's wave is writing

    function initialize() {
        TextureView.initialize();
    }

    protected function calm() as Boolean {
        return !moves();
    }

    protected function sweeps() as Boolean {
        return _drawn[2] != -2 && !_owing;
    }

    function flutterLasts() as Number {
        return LASTS;
    }

    function turnLasts() as Number {
        return LASTS;
    }

    // ------------------------------------------------- where the water is

    // How high the sea lies at a minute
    static function tide(minute as Number) as Float {
        return LOW + (HIGH - LOW) * minute / 60.0;
    }

    // A wave's front `t` ms after it sets out: quick from out of sight, slowing to its top
    static function front(t as Number, top as Float) as Float {
        if (t >= UP) {
            return top;
        }
        var x = 1.0 - ((t < 0) ? 0 : t).toFloat() / UP;
        return top - (top - AWAY) * x * (0.35 + 0.65 * x);
    }

    // And the water's edge from its top on: back to `to`, slow, quicker, and settling
    static function back(t as Number, top as Float, to as Float) as Float {
        if (t <= UP + STAY) {
            return top;
        }
        if (t >= LASTS) {
            return to;
        }
        var y = (t - UP - STAY).toFloat() / DOWN;
        return top - (top - to) * y * y * (3.0 - 2.0 * y);
    }

    // A wake's swells, over where the sea lies
    static function swell(t as Number) as Float {
        var half = LAPS / 2;
        if (t <= 0 || t >= LAPS) {
            return 0.0;
        }
        var s = Math.sin(3.14159 * (t % half) / half).toFloat();
        return ((t < half) ? SWELL : 0.55 * SWELL) * s * s;
    }

    // Which of the foam's pictures it is, `t` ms into a wave: its bubbles open once it is up
    static function age(t as Number) as Number {
        var past = t - UP;
        return (past < 350) ? 0 : ((past < 1150) ? 1 : 2);
    }

    protected function readTime() as Void {
        TextureView.readTime();
        var page = page();
        if (page != null && _got == 0 && ((page[4] as Number) >= 0 || (page.size() > 6 && (page[6] as Number) >= 0))) {
            while (_got < LAYERS) {          // a capture's moment of a wave: the sea is there before it
                fetch();
            }
            settle();
        }
        if (_in && _flutter < 0 && _wipe < 0) {
            _level = tide(_minute);
        }
    }

    // A frame in the watch's own face editor: the sea's pictures, every one, and the sea where the hour has it, lying
    // still. On the wrist they come a picture a frame and the sea comes in over its own; there none of those frames would
    protected function edited() as Void {
        TextureView.edited();
        while (_awake && _got < LAYERS) {
            fetch();
        }
        endWash();
        settle();
    }

    // The sea is where the hour has it, at once
    private function settle() as Void {
        if (!_noSea && _got >= LAYERS) {
            _in = true;
            _level = tide(_minute);
            _lay = _level;
            _coming = false;
        }
    }

    // ------------------------------------------------------- the palettes

    // The colouring at rest, with what is under water as it is there
    protected function rest() as Array<Number> {
        var dry = TextureView.rest();
        if (!_in) {
            return dry;
        }
        var tidal = _tidal;
        var of = _tidalOf;
        if (tidal == null || of == null || !(of as Object).equals(dry) || _tidalAt != _level) {
            tidal = dry.slice(0, null);
            var soaks = soaks();
            for (var b = 0; b < Face.GROUPS; b++) {
                var k = covered(b, _level) * 16;
                if (k > 0) {                 // what of it is not under water is wet
                    blend(tidal, soaks[0], soaks[1], Face.GROUND + b * Face.GROUP, Face.GROUP, k);
                    blend(tidal, soaks[0], soaks[1], Face.FIGURE + b * Face.GROUP, Face.GROUP, k);
                }
            }
            _tidal = tidal;
            _tidalOf = dry;
            _tidalAt = _level;
        }
        return tidal;
    }

    // The worn colouring's wet palette, and its palette under water
    private function soaks() as Array<Array<Number> > {
        var soaks = _soaks;
        var of = Face.worn(_look);
        if (soaks == null || _soaksOf != of) {
            soaks = WatchUi.loadResource(Face.lifts(_look)) as Array<Array<Number> >;
            _soaks = soaks;
            _soaksOf = of;
        }
        return soaks;
    }

    // How much of group `b` is under water with its edge at `high`, in eighths
    static function covered(b as Number, high as Float) as Number {
        var near = (b == 0) ? 0.0 : CUTS[b - 1];
        var far = (b < Face.GROUPS - 1) ? CUTS[b] : near + 0.1;
        var k = ((high - (near + far) / 2.0 - 0.01) * 80.0).toNumber();
        return (k < 0) ? 0 : ((k > 8) ? 8 : k);
    }

    // Nothing is painted yet, and nothing wet
    private function afresh() as Void {
        _dry = [] as Array<Number>;
        _made = [] as Array<Number>;
        for (var b = 0; b < Face.GROUPS; b++) {
            _dry.add(-2);
            _made.add(-1);
        }
    }

    // The palette with the water's edge at `high`, `t` ms into a wave, into `to`: a group under it as it is there, one it
    // has left wet, and drying, all of it dry `ends` ms into the wave, when it is over. `begun`: the first of a wave.
    function paint(to as Array<Number>, dry as Array<Number>, soaks as Array<Array<Number> >, high as Float, t as Number, ends as Number, begun as Boolean) as Void {
        var n = Face.GROUP;
        if (begun || _dry.size() != Face.GROUPS) {
            afresh();
        }
        for (var b = 0; b < Face.GROUPS; b++) {
            var u = covered(b, high);
            if (u > 0) {
                _dry[b] = -1;
            } else if (_dry[b] == -1) {
                _dry[b] = t;
            }
            var d = 8;                       // how dry
            if (_dry[b] == -1) {
                d = 0;
            } else if (_dry[b] >= 0) {
                d = (t - _dry[b]) * 8 / DRIES;
                var by = (t - ends + DRIES) * 8 / DRIES;
                d = (by > d) ? by : d;
                d = (d > 8) ? 8 : ((d < 0) ? 0 : d);
            }
            if (_made[b] == u * 9 + d) {
                continue;
            }
            _made[b] = u * 9 + d;
            for (var part = 0; part < 2; part++) {
                var at = ((part == 0) ? Face.GROUND : Face.FIGURE) + b * n;
                if (u == 8) {
                    blend(to, dry, soaks[1], at, n, 128);
                } else {
                    blend(to, soaks[0], dry, at, n, d * 16);
                    if (u > 0) {
                        blend(to, to, soaks[1], at, n, u * 16);
                    }
                }
            }
        }
    }

    // ---------------------------------------------------- the water itself

    // One picture more, in a frame that does nothing else that costs; the ones at rest first
    private function fetch() as Void {
        var order = [2, 3, 4, 1, 0] as Array<Number>;
        var i = order[_got];
        var it = null;
        switch (i) {
            case 0: it = pictured(Rez.Drawables.Foam0); break;
            case 1: it = pictured(Rez.Drawables.Foam1); break;
            case 2: it = pictured(Rez.Drawables.Foam2); break;
            case 3: it = pictured(Rez.Drawables.Shallows); break;
            case 4: it = pictured(Rez.Drawables.Surface); break;
        }
        _layers[i] = it;
        if (it == null) {
            // no room for it: the sea is what there is of it, less the last, for the digits are to be loaded too
            if (_got > 0) {
                _layers[order[_got - 1]] = null;
            }
            _noSea = _got < 2;
            _got = LAYERS;
        } else {
            _got++;
        }
    }

    // What is under the water with its edge at `high`, seen through its surface: the bitmap in the frame's palette, in rows,
    // each a little aside; those that go as far aside as each other in one draw. Only where the numerals are, not above the
    // edge, which comes in from the right, and not at the rim, where the bitmap ends. A clipped copy of a bitmap is quick on
    // the fēnix 8 (0.15 ms and what it covers) and slow in the simulator (7 ms, however little it covers), and no other
    // watch is measured: so it is timed, and one that takes too long over it has taller rows, and in the end none.
    private function waver(dc as Dc, map as Graphics.BufferedBitmap, high as Float, running as Boolean) as Void {
        if (_row > TALLEST) {
            return;
        }
        var began = System.getTimer();
        var w = _w;
        var row = (running && _row < RUNNING) ? RUNNING : _row;
        var top = (1.0 - high - 0.065) * w;
        var y = (top < 0.12 * w) ? (0.12 * w).toNumber() : top.toNumber();
        var end = (0.88 * w).toNumber();
        // two sines, each turned on by a row at a time
        var angle = 50.0 * y / w + 2.1 * _drift;
        var s1 = Math.sin(angle).toFloat();
        var c1 = Math.cos(angle).toFloat();
        var ds1 = Math.sin(50.0 * row / w).toFloat();
        var dc1 = Math.cos(50.0 * row / w).toFloat();
        angle = 87.0 * y / w - 3.0 * _drift + 1.0;
        var s2 = Math.sin(angle).toFloat();
        var c2 = Math.cos(angle).toFloat();
        var ds2 = Math.sin(87.0 * row / w).toFloat();
        var dc2 = Math.cos(87.0 * row / w).toFloat();
        var most = WAVER * w / 1.4;
        var full = 0.10 * w;
        var from = y;
        var last = 0;
        while (from < end) {
            var by = 0;
            if (y < end) {
                var deep = (y - top) / full;
                by = (((deep < 1.0) ? deep : 1.0) * most * (s1 + 0.5 * s2) + 100.5).toNumber() - 100;
                var turned = s1 * dc1 + c1 * ds1;
                c1 = c1 * dc1 - s1 * ds1;
                s1 = turned;
                turned = s2 * dc2 + c2 * ds2;
                c2 = c2 * dc2 - s2 * ds2;
                s2 = turned;
            }
            if (by != last || y >= end) {
                if (last != 0) {
                    aside(dc, map, from, (y < end) ? y : end, last, high);
                }
                from = y;
                last = by;
            }
            y += row;
        }
        dc.clearClip();
        var took = System.getTimer() - began;
        _slow = (took > PATIENCE) ? _slow + ((took > 4 * PATIENCE) ? 2 : 1) : 0;
        if (page() == null && _slow >= 3) {      // one slow frame may be the watch's own doing: three in a row, or two very slow
            _slow = 0;
            _row = row * 2;
            say("Swash: " + took + " ms of a frame on the water's rows of " + row + " px");
        }
    }

    // The bitmap's rows from `y` to `end`, `by` to the right
    private function aside(dc as Dc, map as Graphics.BufferedBitmap, y as Number, end as Number, by as Number, high as Float) as Void {
        var c = _w / 2.0;
        var off = (c - y > end - c) ? c - y : end - c;
        var half = Math.sqrt(c * c - off * off) - ((by < 0) ? -by : by) - 1;
        var x0 = c + (1.054 - high - y.toFloat() / _w) / SLOPE * _w;
        x0 = ((x0 > c - half) ? x0 : c - half).toNumber();
        var x1 = (c + half).toNumber();
        if (x1 > x0) {
            dc.setClip(x0, y, x1 - x0, end - y);
            dc.drawBitmap(by, 0, map);
        }
    }

    // The light in the shallows and the surface, the water's edge at `high`, in a colouring's tints
    private function light(dc as Dc, high as Float, tints as Array<Number>) as Void {
        var top = 1.0 - high - EDGE;
        var thin = _layers[3];
        if (thin != null) {
            dc.drawBitmap2(0, round(top), thin, {:tintColor => tints[0]});
        }
        var surface = _layers[4];
        for (var k = 0; surface != null && k < ROWS && top + k * NEXT < 1.0; k++) {
            var x = 0.030 * Math.sin(0.7 * _drift + 2 * k).toFloat();
            var y = 0.010 * Math.sin(0.9 * _drift).toFloat() - SLOPE * x;
            dc.drawBitmap2(round(x - SIDE), round(top + k * NEXT + y), surface, {:tintColor => tints[1]});
        }
    }

    // The foam with its front at `high`: a picture as it is, or while it runs in strips, `bend` of the most each may be
    // ahead or behind
    private function foam(dc as Dc, high as Float, stage as Number, tint as Number, bend as Float) as Void {
        var foam = _layers[stage];
        for (var i = stage + 1; foam == null && i < 3; i++) {
            foam = _layers[i];
        }
        if (foam == null) {
            return;
        }
        var top = 1.0 - high - EDGE;
        if (bend < 0.05) {
            dc.drawBitmap2(0, round(top), foam, {:tintColor => tint});
            return;
        }
        // each through a clip: a part of a picture asked for by drawBitmap2's own :bitmapX came out in bars (the simulator,
        // 2026-12-23)
        var how = {:tintColor => tint};
        var tall = foam.getHeight();
        var a = bend * 0.016;
        var c = bend * 0.007;
        var x0 = 0;
        var last = 0;
        for (var i = 0; i <= STRIPS; i++) {
            var x = (i + 0.5) / STRIPS;
            var y = (i == STRIPS) ? last : round(top + a * Math.sin(7.0 * x + 1.7 * _drift + 0.6).toFloat() + c * Math.sin(14.0 * x - 2.3 * _drift).toFloat());
            if (i == 0) {
                last = y;
            }
            if (y != last || i == STRIPS) {  // those as high as each other in one draw
                var x1 = i * _w / STRIPS;
                if (last < _w && last + tall > 0) {
                    dc.setClip(x0, (last < 0) ? 0 : last, x1 - x0, tall);
                    dc.drawBitmap2(0, last, foam, how);
                }
                x0 = x1;
                last = y;
            }
        }
        dc.clearClip();
    }

    private function round(part as Numeric) as Number {
        return Math.round(part * _w).toNumber();
    }

    // The bitmap with the time in it. Where the watch's pool has no room to draw it, the water gives up its own and it is
    // tried again: the sand and the time come before the sea.
    protected function scene(moving as Boolean) as Graphics.BufferedBitmap? {
        var running = _wipe >= 0;
        var map = TextureView.scene(moving);
        if (map == null && _got > 0 && !_noSea) {
            _layers = [null, null, null, null, null] as Array<BitmapResource?>;
            _got = LAYERS;
            _noSea = true;
            _in = false;
            _coming = false;
            _wash = -1;
            _level = AWAY;
            _lay = AWAY;
            _sand = null;
            _plain = false;
            map = TextureView.scene(false);
        }
        if (_wipe >= 0) {
            if (!running) {
                _to = _want;
            } else if (!sameTime(_to, _want)) {
                _owing = true;               // the clock was put right in the middle of a wave: the time is drawn again after it
            }
        }
        return map;
    }

    private function sameTime(a as Array<Number>, b as Array<Number>) as Boolean {
        for (var p = 0; p < PLACES; p++) {
            if (a[p] != b[p]) {
                return false;
            }
        }
        return true;
    }

    // How much a wave's front bends: as it runs in and breaks. Going back it is of a piece, for each strip is a picture drawn.
    private function bend(t as Number) as Float {
        return (t <= 0 || t >= BENDS) ? 0.0 : Math.sin(3.14159 * t / BENDS).toFloat();
    }

    protected function also(dc as Dc, map as Graphics.BufferedBitmap, step as Number, lighting as Boolean) as Boolean {
        var laid = _laid;
        _laid = false;
        var tints = Face.WATER[Face.worn(_look)];
        if (_flutter >= 0) {
            _drift += step / 1000.0;
            if (_flutter < UP) {             // the next colouring's comes in over the one there is
                var old = Face.WATER[_old];
                var at = front(_flutter, WHOLE);
                waver(dc, map, (_level > at) ? _level : at, true);
                if (_level > at) {
                    light(dc, _level, old);
                }
                light(dc, at, tints);
                if (_level > at) {
                    foam(dc, _level, 2, old[2], 0.0);
                }
                foam(dc, at, 0, tints[2], bend(_flutter));
            } else {
                run(dc, map, tints, _flutter, WHOLE);
            }
            return false;
        }
        if (_wipe >= 0) {
            _drift += step / 1000.0;
            var top = height();
            if (_wipe < UP) {
                var at = front(_wipe, top);
                waver(dc, map, (_lay > at) ? _lay : at, true);
                light(dc, (_lay > at) ? _lay : at, tints);
                if (_lay > at) {
                    foam(dc, _lay, 2, tints[2], 0.0);
                }
                foam(dc, at, 0, tints[2], bend(_wipe));
            } else {
                run(dc, map, tints, _wipe, top);
            }
            return false;
        }
        if (_got < LAYERS && !lighting) {
            if (!laid) {
                fetch();
            }
            if (_got < LAYERS) {
                return true;                 // the next frame's
            }
            if (!_in && !_noSea) {
                if (page() != null || !moves()) {
                    settle();                // a capture, or a sea that lies still: there at once
                    return true;
                }
                _coming = true;
                _wash = 0;
                _water = null;
            }
        }
        if (_noSea || (!_in && !_coming)) {
            _wash = -1;
            return false;
        }
        var busy = _wash != -1;
        var moved = busy && !lighting && !(_wash == -2 && owes());
        if (moved) {
            busy = washed(dc, map, step);
        }
        var high = _level;
        var stage = 2;
        var bends = 0.0;
        if (moved) {
            if (_coming) {
                var x = 1.0 - _wash.toFloat() / COMES;
                high = tide(_minute) - (tide(_minute) - AWAY) * x * x;
                stage = (_wash < COMES * 2 / 3) ? 1 : 2;
                bends = x;
            } else if (busy) {
                high += swell(_wash);
            }
        }
        if (!lighting) {                     // a wake's first frame is the time's: it wavers from the next on
            waver(dc, map, high, false);
        }
        light(dc, high, tints);
        foam(dc, high, stage, tints[2], bends);
        _lay = _level;
        return busy || lighting;
    }

    // A wave from its top on, going back to where the hour has the sea
    private function run(dc as Dc, map as Graphics.BufferedBitmap, tints as Array<Number>, t as Number, top as Float) as Void {
        var at = back(t, top, home());
        waver(dc, map, at, true);
        light(dc, at, tints);
        foam(dc, at, age(t), tints[2], bend(t));
    }

    private function home() as Float {
        return (_got < LAYERS || _noSea) ? AWAY : tide(_minute);
    }

    // How high a minute's wave comes: past the row, or the water, that it changes
    private function height() as Float {
        if (_whole || _parts[0] != null || _parts[1] != null || _parts[4] != null) {
            return WHOLE;
        }
        return HALF;
    }

    // ------------------------------------------- a hold's, and a new minute's

    function press(x as Number, y as Number) as Void {
        endWash();
        _old = Face.worn(_look);
        TextureView.press(x, y);
        var lifts = _newLifts;
        if (_flutter >= 0 && lifts != null) {
            _soaks = lifts;                  // the next colouring's: loaded once
            _soaksOf = Face.worn(_look);
        }
    }

    // The wave over all of it: the old colouring goes under the new one's water
    protected function drawFlutter(dc as Dc, map as Graphics.BufferedBitmap) as Boolean {
        var work = _work;
        var from = _from;
        if (work == null || from == null || _flutter >= LASTS) {
            endFlutter();
            settle();
            map.setPalette(rest());
            dc.drawBitmap(0, 0, map);
            return false;
        }
        var t = _flutter;
        if (_gone == 0) {
            _gone = 1;
            afresh();
        }
        if (t < UP) {
            var under = soaks()[1];
            var at = front(t, WHOLE);
            for (var b = 0; b < Face.GROUPS; b++) {
                var u = covered(b, at);
                if (u > 0 && _made[b] != u) {
                    _made[b] = u;
                    blend(work, from, under, Face.GROUND + b * Face.GROUP, Face.GROUP, u * 16);
                    blend(work, from, under, Face.FIGURE + b * Face.GROUP, Face.GROUP, u * 16);
                }
            }
        } else {
            var dry = TextureView.rest();
            var begun = _gone < 2;
            if (begun) {                     // everything is under water: the new colouring, all of it
                _gone = 2;
                for (var i = 0; i < Face.CLASSES; i++) {
                    work[i] = dry[i];
                }
            }
            paint(work, dry, soaks(), back(t, WHOLE, home()), t, LASTS, begun);
        }
        map.setPalette(work);
        dc.drawBitmap(0, 0, map);
        return true;
    }

    // The wave as high as what changed, which is written anew under its foam
    protected function drawWipe(dc as Dc, map as Graphics.BufferedBitmap) as Boolean {
        var work = _turn;
        endWash();
        if (work == null || _wipe >= LASTS) {
            endWipe();
            settle();
            map.setPalette(rest());
            dc.drawBitmap(0, 0, map);
            return false;
        }
        _level = _lay;                       // where the water was, till the wave is over
        var begun = _turned == 0;
        if (begun && _whole && _sand == null) {
            // the ground, in a frame of its own before the wave sets out: a pixel of it drawn, for that is what costs
            _wipe = 0;
            var sand = pictured(Face.ground());
            _sand = sand;
            if (sand == null) {              // it can't be had: the time is drawn afresh in the next frame
                _parts = [null, null, null, null, null] as Array<BitmapResource?>;
                endWipe();
            } else {
                dc.setClip(0, 0, 1, 1);
                dc.drawBitmap(0, 0, sand);
                dc.clearClip();
            }
            map.setPalette(rest());
            dc.drawBitmap(0, 0, map);
            return true;
        }
        _turned = 1;
        if (begun) {
            _written = [] as Array<Number>;
            for (var i = 0; i < COLUMNS; i++) {
                _written.add(_w);
            }
        }
        var high = _lay;
        var top = height();
        if (_wipe < UP) {
            var at = front(_wipe, top);
            write(map, at);
            high = (at > high) ? at : high;
        } else {
            if (!_swapped) {
                swap();
            }
            high = back(_wipe, top, home());
        }
        paint(work, TextureView.rest(), soaks(), high, _wipe, LASTS, begun);
        map.setPalette(work);
        dc.drawBitmap(0, 0, map);
        return true;
    }

    // The new digits into the bitmap as far up as the foam's front, at `at`, hides where they meet the old
    private function write(map as Graphics.BufferedBitmap, at as Float) as Void {
        try {
            var bdc = map.getDc();
            map.setPalette(canon());
            var sand = _whole ? _sand : null;
            var n = (sand != null) ? COLUMNS : PLACES;
            for (var i = 0; i < n; i++) {
                var part = (sand != null) ? null : _parts[i];
                if (sand == null && part == null) {
                    continue;
                }
                var x0 = (part != null) ? _boxes[i * 2] : i * _w / COLUMNS;
                var x1 = (part != null) ? x0 + part.getWidth() : (i + 1) * _w / COLUMNS;
                var y0 = (part != null) ? _boxes[i * 2 + 1] : 0;
                var y1 = (part != null) ? y0 + part.getHeight() : _w;
                var from = (_written[i] < y1) ? _written[i] : y1;
                var to = ((1.0 - at + UNDER) * _w - SLOPE * ((x0 + x1) / 2.0 - _w / 2.0)).toNumber();
                to = (to < y0) ? y0 : to;
                if (to >= from) {
                    continue;
                }
                _written[i] = to;
                bdc.setClip(x0, to, x1 - x0, from - to);
                if (part != null) {
                    bdc.drawBitmap(x0, y0, part);
                } else if (sand != null) {
                    bdc.drawBitmap(0, 0, sand);
                    for (var p = 0; p < PLACES; p++) {
                        var one = _parts[p];
                        if (one != null && _boxes[p * 2] < x1 && _boxes[p * 2] + one.getWidth() > x0) {
                            bdc.drawBitmap(_boxes[p * 2], _boxes[p * 2 + 1], one);
                        }
                    }
                }
            }
            bdc.clearClip();
        } catch (e) {                        // all of it is drawn again when the wave is up (swap), or after it
            map.getDc().clearClip();
            _owing = true;
        }
    }

    // All of what is new, at once: with the ground, where that is
    protected function swap() as Void {
        var sand = _sand;
        var map = _map;
        if (!_swapped && _whole && map != null) {
            if (sand == null) {
                _owing = true;               // the next frame draws the ground, and the time over it
            } else {
                try {
                    map.setPalette(canon());
                    var bdc = map.getDc();
                    bdc.drawBitmap(0, 0, sand);
                } catch (e) {
                    _owing = true;
                }
            }
        }
        _sand = null;
        TextureView.swap();
    }

    // ------------------------------------------------------- a wake's swells

    function onExitSleep() as Void {
        Lib.Device.woke();                   // the wake's first frame draws with the watch's settings as held
        TextureView.onExitSleep();
        endWash();
        _wash = _in ? -2 : -1;
    }

    function onEnterSleep() as Void {
        endWash();
        TextureView.onEnterSleep();
    }

    function onHide() as Void {
        endWash();
        TextureView.onHide();
    }

    private function endWash() as Void {
        if (_coming) {
            settle();                        // cut short: it is in
        }
        _wash = -1;
        _water = null;
    }

    function reloadSettings() as Void {
        endWash();
        TextureView.reloadSettings();
        _made = [] as Array<Number>;         // in a wave: every group is painted again, in what is worn now
        _dry = [] as Array<Number>;
    }

    // For the tests: one though nothing woke
    function wash() as Void {
        _wash = -2;
    }

    function washing() as Boolean {
        return _wash != -1;
    }

    // Whether the sea has come in
    function afloat() as Boolean {
        return _in;
    }

    // For the tests: whether what each place has in the bitmap is the time
    function wrote() as Boolean {
        for (var p = 0; p < PLACES; p++) {
            if (_drawn[p] != _want[p]) {
                return false;
            }
        }
        return _sand == null;
    }

    // For the tests: where it lies
    function level() as Float {
        return _level;
    }

    // A frame of the swells, or of a start's coming in: the sand as the water has it. True while it runs.
    private function washed(dc as Dc, map as Graphics.BufferedBitmap, step as Number) as Boolean {
        if (!moves()) {
            endWash();
            return false;
        }
        var by = _still ? 100 : step;
        _drift += by / 1000.0;
        _wash = (_wash < 0) ? 0 : _wash + by;
        if (_wash >= (_coming ? COMES : WASH)) {
            var came = _coming;
            endWash();
            if (came) {                      // and the light moves on, as after a wake's
                map.setPalette(rest());
                dc.drawBitmap(0, 0, map);
                _wash = LAPS;
            }
            return came;
        }
        if (!_coming && _wash >= LAPS) {
            _water = null;
            return true;                     // the light alone: the sand is as at rest, under this
        }
        var water = _water;
        var dry = TextureView.rest();
        var begun = water == null;
        if (water == null) {
            water = dry.slice(0, null);
            _water = water;
        }
        var high = _level + swell(_wash);
        if (_coming) {
            var x = 1.0 - _wash.toFloat() / COMES;
            high = tide(_minute) - (tide(_minute) - AWAY) * x * x;
        }
        paint(water, dry, soaks(), high, _wash, LAPS, begun);
        map.setPalette(water);
        dc.drawBitmap(0, 0, map);
        return true;
    }
}
