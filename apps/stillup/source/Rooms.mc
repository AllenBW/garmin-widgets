// Installed by designs/gen_opus.py from designs/opus/mc/Rooms.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Still Up's rooms. No two windows have the same thing in them
// (designs/gen_opus_rooms.py), and in about half of them something moves
// while you look: a cat's tail, a fan, somebody at the piano, a kettle's
// steam. Each of those has a strip of its moments, one under another; the
// next goes into the bitmap, class for class, through a clip the size of its
// glass, a few windows a frame as each one's time comes. They
// begin once the time is lit and all of it is drawn, and stop when the wrist
// goes down. A strip is loaded when its light is on, one a frame. Every room
// has a clock of its own: it begins anywhere in its round and goes at a pace
// it changes each time round, so that no two keep step and the building is
// hardly ever the same twice.
//
// Five windows are between the minutes' digits, which no time ever lights.
// Now and then, once the time has long been read, one of the night owls who
// live there has a lamp on for a moment, dimmer than the time.
//
// On a new minute only the rooms that differ change, one after another: those
// of the old digit go dark, then those of the new one light. Each is the new
// digit's own patch let into the bitmap through a clip the size of its
// window, one or two a frame. A press and hold is the shared one: the
// building goes over to the next colouring lot by lot, each lot's lights off
// on the way. With the Motion setting off, changes are there at once and
// nothing moves; nor in the watch's own face editor, where a frame is all of
// it.
class RoomsView extends TextureView {

    // Each numeral's windows, three across and five floors
    static const BITS = ["111101101101111", "010110010010010", "111001111100111", "111001111001111", "101101111001001", "111100111001111", "111100111101111", "111001001001001", "111101111101111", "111101111001111"] as Array<String>;
    static const CELL_X = 0.0935;              // a window's share of the width, and of its height
    static const CELL_Y = 0.068;
    static const EACH_ROOM = 90;                // ms between one switch and the next,
    static const ALL_ROOMS = 1300;              // and the most they take between them
    static const MOMENT = 160;                  // ms a face that is drawn once a second gives them each time
    static const MOMENTS = 8;                   // how many moments a moving room has,
    static const QUICK = 120;                   // and how long it stays as it is, ms: this at least,
    static const VARIES = 121;                  // and less than so much more
    static const SELDOM = 12;                   // a night owl has a lamp on in one wake of so many,
    static const LATE = 3000;                   // so many ms into it at least,
    static const VISIT = 20;                    // for so many moments
    static const LINGERS = 190;                 // of so many ms
    static const LIVES = 12000;                 // ms they move for after a wake: past them, a moment each time the face is drawn

    private var _rooms2 as Array<Number>? = null;    // the switches of a change: place * 16 + window
    private var _next as Number = 0;
    private var _life as Number = -1;    // ms into it (-1: not begun, -2: owed)
    private var _lit2 as Array<Number>? = null;      // the moving rooms whose lights are on, by their place in Face.MOVING
    private var _litOf as Array<Number> = [-3, -3, -3, -3, -3] as Array<Number>;     // the digits they are of
    private var _had as Array<Number> = [] as Array<Number>;       // those before a change
    private var _strips as Array<BitmapResource?> = [] as Array<BitmapResource?>;       // and each one's strip,
    private var _shown as Array<Number> = [] as Array<Number>;                          // the moment it is at (-1: none yet),
    private var _dueAt as Array<Number> = [] as Array<Number>;                            // when the next is, by _life,
    private var _pace as Array<Number> = [] as Array<Number>;                           // and how long it stays at each
    private var _owl as Number = -1;                 // the night owl of this wake, by its place in Face.OWLS
    private var _owlDue as Number = 0;               // when its next moment is, by _life,
    private var _owlAt as Number = -1;               // the one it is at (-1: its lamp is not on)
    private var _owlStrip as BitmapResource? = null;
    private var _dull as Boolean = false;            // the watch had no room for them: they stand still

    function initialize() {
        TextureView.initialize();
    }

    protected function calm() as Boolean {
        return !moves();
    }

    // The windows to switch from one digit to another: those that go dark, then those that light
    static function switches(old as Number, now as Number) as Array<Number> {
        var a = BITS[old].toCharArray();
        var b = BITS[now].toCharArray();
        var out = [] as Array<Number>;
        for (var i = 0; i < 15; i++) {
            if (a[i] == '1' && b[i] != '1') {
                out.add(i);
            }
        }
        for (var i = 0; i < 15; i++) {
            if (a[i] != '1' && b[i] == '1') {
                out.add(i);
            }
        }
        return out;
    }

    // A window's line on the screen: the left of column c, or the top of floor r (designs/gen_opus.py's rooms_at)
    private function column(c as Number) as Number {
        return Math.floor(_w / 2.0 + (c - 3.5) * CELL_X * _w + 0.5).toNumber();
    }

    private function floor(r as Number) as Number {
        return Math.floor(_w / 2.0 + (r - 5.5) * CELL_Y * _w + 0.5).toNumber();
    }

    private function due() as Array<Number> {
        var rooms = _rooms2;
        if (rooms == null) {
            rooms = [] as Array<Number>;
            for (var p = 0; p < PLACES; p++) {
                if (_parts[p] != null && _drawn[p] >= 0 && _want[p] >= 0) {
                    var some = switches(_drawn[p], _want[p]);
                    for (var i = 0; i < some.size(); i++) {
                        rooms.add(p * 16 + some[i]);
                    }
                }
            }
            _rooms2 = rooms;
            _next = 0;
        }
        return rooms;
    }

    protected function drawWipe(dc as Dc, map as Graphics.BufferedBitmap) as Boolean {
        var rooms = due();
        var n = rooms.size();
        var lasts = n * EACH_ROOM;
        lasts = (lasts > ALL_ROOMS) ? ALL_ROOMS : lasts;
        if (n == 0 || _wipe >= lasts) {
            _rooms2 = null;
            endWipe();
            map.setPalette(rest());
            dc.drawBitmap(0, 0, map);
            return false;
        }
        var upto = _wipe * n / lasts + 1;
        if (_next < upto) {
            map.setPalette(canon());
            var bdc = map.getDc();
            try {
                while (_next < upto && _next < n) {
                    let(bdc, rooms[_next] / 16, rooms[_next] % 16);
                    _next++;
                }
            } catch (e) {
                _wipe = ALL_ROOMS;           // a digit's picture that would not go in: the end of it, which asks again and gives up softly
            }
            bdc.clearClip();
        }
        map.setPalette(rest());
        dc.drawBitmap(0, 0, map);
        return true;
    }

    // One window of a place's new patch into the bitmap
    private function let(bdc as Dc, p as Number, i as Number) as Void {
        var part = _parts[p];
        if (part == null) {
            return;
        }
        var c = acrossOf(p) + i % 3;
        var r = ((p == 2 || p == 3) ? 6 : 0) + i / 3;
        var x = column(c);
        var y = floor(r);
        bdc.setClip(x, y, column(c + 1) - x, floor(r + 1) - y);
        bdc.drawBitmap(_boxes[p * 2], _boxes[p * 2 + 1], part);
    }

    // A place's first column
    private function acrossOf(p as Number) as Number {
        return (p == 4) ? 2 : ((p % 2 == 1) ? 4 : 0);
    }

    // ------------------------------------------------------- what moves in them

    function onExitSleep() as Void {
        Lib.Device.woke();                   // the wake's first frame draws with the watch's settings as held
        TextureView.onExitSleep();
        _life = -2;
        Math.srand(System.getTimer() ^ Time.now().value());
        if (Math.rand() % SELDOM == 0 && page() == null) {
            visited(Math.rand() % Face.OWLS.size());
        }
    }

    function onEnterSleep() as Void {
        _life = -1;
        goodNight();
        _rooms2 = null;
        TextureView.onEnterSleep();
    }

    function onHide() as Void {
        _life = -1;
        goodNight();
        empty();
        _rooms2 = null;
        TextureView.onHide();
    }

    // A frame in the watch's own face editor: the rooms stand as they are, and a night owl's lamp is off before the
    // building is drawn, for no frame after would show it so
    protected function edited() as Void {
        TextureView.edited();
        if (_life != -1) {
            _life = -1;
            goodNight();
        }
    }

    // A change cut short (a hold) leaves no switches for the next
    protected function endWipe() as Void {
        _rooms2 = null;
        TextureView.endWipe();
    }

    private function empty() as Void {
        _lit2 = null;
        _had = [] as Array<Number>;
        _strips = [] as Array<BitmapResource?>;
        _shown = [] as Array<Number>;
        _dueAt = [] as Array<Number>;
        _pace = [] as Array<Number>;
    }

    // -------------------------------------------------------- the night owls

    // One of them will have a lamp on, this wake
    function visited(n as Number) as Void {
        goodNight();
        _owl = n;
        _owlDue = LATE + Math.rand() % 2000;
    }

    // Its lamp off at once, if it is on, and nobody else's this wake
    private function goodNight() as Void {
        var map = _map;
        var strip = _owlStrip;
        if (_owlAt >= 0 && map != null && strip != null) {
            try {
                map.setPalette(canon());
                owlInto(map.getDc(), strip, VISIT);
            } catch (e) {
                _owing = true;                   // the ground again, and the time over it
            }
            map.getDc().clearClip();
            map.setPalette(rest());
        }
        _owl = -1;
        _owlAt = -1;
        _owlStrip = null;
    }

    // A moment of its visit into the bitmap; the one after the last is its window dark, as the ground has it
    private function owlInto(bdc as Dc, strip as BitmapResource, at as Number) as Void {
        paint(bdc, Face.OWLS[_owl], strip, at, VISIT + 1);
    }

    // For the tests: the moment a night owl is at, -1 where no lamp is on
    function owlAt() as Number {
        return _owlAt;
    }

    // Moment `at` of `of` of a strip into the bitmap, in the window at `where`
    private function paint(bdc as Dc, where as Number, strip as BitmapResource, at as Number, of as Number) as Void {
        var c = where % 16;
        var r = where / 16;
        var wide = strip.getWidth();
        var high = strip.getHeight() / of;
        var x = column(c) + (column(c + 1) - column(c) - wide) / 2;
        var y = floor(r) + (floor(r + 1) - floor(r) - high) / 2;
        bdc.setClip(x, y, wide, high);
        bdc.drawBitmap(x, y - at * high, strip);
    }

    // Whether the light in column c of floor r is on, at the time the bitmap has
    function litAt(c as Number, r as Number) as Boolean {
        for (var p = 0; p < PLACES; p++) {
            var d = _drawn[p];
            var i = c - acrossOf(p);
            var j = r - ((p == 2 || p == 3) ? 6 : 0);
            if (d >= 0 && i >= 0 && i < 3 && j >= 0 && j < 5 && BITS[d].toCharArray()[j * 3 + i] == '1') {
                return true;
            }
        }
        return false;
    }

    // The moving rooms that are lit; those that were lit before go on as they were. Asked by the digits the bitmap has,
    // however they came into it: over some frames, at once, or with the ground.
    private function lively() as Array<Number> {
        var lit = _lit2;
        for (var p = 0; p < PLACES && lit != null; p++) {
            if (_litOf[p] != _drawn[p]) {
                lit = null;
            }
        }
        if (lit == null) {
            _litOf = _drawn.slice(0, null);
            lit = [] as Array<Number>;
            var strips = [] as Array<BitmapResource?>;
            var shown = [] as Array<Number>;
            var due = [] as Array<Number>;
            var pace = [] as Array<Number>;
            var had = _had;
            for (var n = 0; n < Face.MOVING.size(); n++) {
                if (litAt(Face.MOVING[n] % 16, Face.MOVING[n] / 16)) {
                    var at = had.indexOf(n);
                    var kept = at >= 0 && at < _strips.size();
                    lit.add(n);
                    strips.add(kept ? _strips[at] : null);
                    shown.add(kept ? _shown[at] : -1);
                    due.add(kept ? _dueAt[at] : 0);
                    pace.add(kept ? _pace[at] : QUICK);
                }
            }
            _strips = strips;
            _shown = shown;
            _dueAt = due;
            _pace = pace;
            _lit2 = lit;
            _had = lit;
        }
        return lit;
    }

    // For the tests: on though nothing woke, whether they move, and how many
    function stirRooms() as Void {
        _life = -2;
    }

    function living() as Boolean {
        return _life >= 0 && _life < LIVES;
    }

    function stirred() as Array<Number> {
        var lit = _lit2;
        return (lit == null) ? [] as Array<Number> : lit;
    }

    function moments() as Array<Number> {
        return _shown.slice(0, null);
    }

    function lights() as Number {
        var n = 0;
        for (var i = 0; i < _strips.size(); i++) {
            n += (_strips[i] != null) ? 1 : 0;
        }
        return n;
    }

    // Each moving room's next moment into the bitmap, which the next frame shows
    protected function also(dc as Dc, map as Graphics.BufferedBitmap, step as Number, lighting as Boolean) as Boolean {
        if (_life == -1 || _dull || _flutter >= 0 || _wipe >= 0) {
            return false;                    // a hold or a new minute has the building to itself
        }
        if (lighting || (_life == -2 && owes())) {
            return true;
        }
        if (!moves()) {
            _life = -1;
            goodNight();
            return false;
        }
        var waking = _life == -2;
        _life = waking ? 0 : (_life + (_still ? 100 : ((_life >= LIVES) ? MOMENT : step)));
        var lit = lively();
        for (var i = 0; waking && i < lit.size(); i++) {
            _dueAt[i] = Math.rand() % QUICK;   // each goes on from where it was, not all at once
        }
        var laid = _laid;
        _laid = false;
        try {
            if (_owl >= 0 && _owlStrip == null && !laid && _life >= LATE - 1000) {
                _owlStrip = pictured(Face.visit(_owl));
                laid = true;                 // one a frame, of either
                if (_owlStrip == null) {
                    _owl = -1;               // no room for it: another night
                }
            }
            for (var i = 0; i < lit.size() && !laid; i++) {
                if (_strips[i] == null) {
                    _strips[i] = pictured(Face.moments(lit[i]));
                    _dull = _strips[i] == null;      // the watch has no room for it: they stand as they are
                    break;                   // one a frame
                }
            }
            var bdc = null;
            for (var i = 0; i < lit.size(); i++) {
                var strip = _strips[i];
                if (strip == null || _life < _dueAt[i]) {
                    continue;
                }
                var at = _shown[i] + 1;
                if (at == 0) {
                    at = Math.rand() % MOMENTS;      // its light has just come on: anywhere in its round
                    _pace[i] = QUICK + Math.rand() % VARIES;
                } else if (at == MOMENTS) {
                    at = 0;
                    _pace[i] = QUICK + Math.rand() % VARIES;
                }
                _dueAt[i] = _life + _pace[i];
                if (bdc == null) {
                    map.setPalette(canon());
                    bdc = map.getDc();
                }
                _shown[i] = at;
                paint(bdc, Face.MOVING[lit[i]], strip, at, MOMENTS);
            }
            var owl = _owlStrip;
            if (owl != null && _life >= _owlDue) {
                if (bdc == null) {
                    map.setPalette(canon());
                    bdc = map.getDc();
                }
                _owlAt++;
                _owlDue = _life + LINGERS;
                owlInto(bdc, owl, _owlAt);
                if (_owlAt >= VISIT) {
                    _owl = -1;               // and good night
                    _owlAt = -1;
                    _owlStrip = null;
                }
            }
            if (bdc != null) {
                bdc.clearClip();
                map.setPalette(rest());
            }
        } catch (e) {
            _dull = true;
            map.getDc().clearClip();
            map.setPalette(rest());
        }
        if (_dull) {
            goodNight();
            empty();
        }
        return _life < LIVES && !_dull;
    }
}
