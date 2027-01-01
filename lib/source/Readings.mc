import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

module Lib {

    // The Terrain faces' readings (Ridge's, then every Terrain face's: the
    // owner, 2026-11-30, "they can all have the same complication support
    // on the bottom"): three, any complication in each or none. Two in a
    // row at ROW_Y, and the line under them at LINE_Y, which is the face's
    // own (a small rising or setting sun and the count, then the weather)
    // while it is the Sun, where the face draws one (Host.ownSun), and
    // otherwise a reading like the others. A hold on a reading opens its
    // widget; in the editor a tap on the row selects its slot. Which is
    // shown in each slot, the phone's or the editor's, is Picks'.
    //
    // A face makes a Host (what the readings need to know of it) and calls
    // layout, draw and line from its view, reload from its layout and its
    // settings changes, onHold and slotAt from its delegate.
    //
    // Words sized for the wrist (Lib.Size): the ems below are the fēnix 8's,
    // and on a smaller screen, or for a wearer who asked for larger text,
    // they grow to no more than their room (the *_MOST), so a face that
    // links `readings` links `size` too.
    (:readings)
    module Readings {

        // Where, as fractions of the width
        const ROW_Y = 0.855;         // the row's centre line
        const ROW_ALONE_Y = 0.895;   // and where a face lets it stand alone (Host.rowAlone), nothing on the line under it
        const LINE_Y = 0.922;        // the bottom line's
        const EM = 0.058;            // the row's em: a step under the line's 0.064
        const EM_SMALL = 0.050;      // for a reading too wide for its room
        const LINE_EM = 0.064;       // the line's em on the fēnix 8, as every Terrain face makes its font
        const ALONE_MOST = 0.080;    // the row's em at most, grown, with nothing on the line under it
        const ROW_MOST = 0.066;      // and with a reading there, ROW_Y and LINE_Y apart: the row's commas (0.18 em under
        const LINE_MOST = 0.072;     // its digits) keep 2 px over the line's capitals on 360 px (at 0.071 and 0.074 they
                                     // all but touched); the line's em at most (the face makes its font: wordFont with it)
        const LINE_MARGIN = 0.012;   // the line's room kept this far inside the round screen at its foot, each side
        const PAIR = 0.085;          // between the row's two readings, side by side, the pair centred
        const ROOM = 0.295;          // the widest a reading in the row may be beside the other
        const ROOM_ONE = 0.56;       // and alone, the other None
        const ROOM_LINE = 0.42;      // the bottom line's, inside the bezel at 0.922
        const GAP = 0.25;            // the space between a value and its word, in ems
        const WORD = 0.66;           // the word's share of the value's colour
        const ICON = 0.70;           // the small sun before a sunrise or sunset, in ems: as tall as the digits draw
        const ICON_LIFT = 0.02;      // (Icons.sun is `s` tall, its arrow's tip to its horizon's foot), and lifted to their rows
        const REACH = 0.045;         // a hold this near a line is on its reading
        const AMBER = 0xFFB03C;      // the small sun: the Sun's own amber
        const SLOTS = 3;             // left, right, the bottom line
        const LINE = 2;

        // How a reading was set at the last draw (the tests read these); OWN:
        // the bottom line left to the face, its own line for the Sun
        enum Form { FULL, SMALL, BARE, NONE, OWN }

        // What the readings need to know of a face
        class Host {
            function initialize() {
            }

            // Standby: no readings (a number that changes would light the
            // same pixels all night)
            function standby() as Boolean {
                return false;
            }

            // The minute of the day: the readings are read once a minute
            function minute() as Number {
                return 0;
            }

            // The time's colour: the readings' values are in it
            function ink() as Number {
                return 0xFFFFFF;
            }

            // Whether the face draws its own line for the Sun (the bottom
            // line while it is the Sun); else the readings draw it
            function ownSun() as Boolean {
                return false;
            }

            // Whether the row stands lower, at ROW_ALONE_Y, when nothing is
            // on the line under it (a face whose own Sun is drawn elsewhere)
            function rowAlone() as Boolean {
                return false;
            }

            // Where it then stands, of the width (Contour's stands higher,
            // clear of the Sun on its rim)
            function rowAloneY() as Float {
                return ROW_ALONE_Y;
            }

            // Whether the face's own line for the Sun has something to say
            // now (a place known, and a next rising or setting)
            function sunShown() as Boolean {
                return false;
            }

            // A reading of the Sun's next rising or setting, as the face
            // tells it (the count, or the clock time)
            function sunReading(r as Slots.Reading) as Slots.Reading {
                return r;
            }

            // A reading: the watch's (Slots.read); a sample build's from
            // Readings.sample
            function read(kind as Number, id as Complications.Id) as Slots.Reading {
                return Slots.read(kind, id);
            }
        }

        var ids as Array<Complications.Id?> = [null, null, null] as Array<Complications.Id?>;
        var kinds as Array<Number> = [Slots.OTHER, Slots.OTHER, Slots.SUN] as Array<Number>;
        var forms as Array<Number> = [NONE, NONE, NONE] as Array<Number>;
        var lefts as Array<Number> = [-1, -1, -1] as Array<Number>;     // each reading's ink from here
        var rights as Array<Number> = [-1, -1, -1] as Array<Number>;    // to here, px; -1 when not drawn
        var _host as Host = new Host();
        var _w as Number = 454;
        var _rowY as Float = 0.0;
        var _lineY as Float = 0.0;
        var _face as Number = Ink.CONDENSED_BOLD;
        var _font as FontType = Graphics.FONT_XTINY;    // the row's, with nothing on the line under it
        var _em as Float = 26.0;
        var _tight as FontType = Graphics.FONT_XTINY;   // and with a reading there
        var _tightEm as Float = 26.0;
        var _small as FontType = Graphics.FONT_XTINY;
        var _smallEm as Float = 22.0;
        var _floor as FontType = Graphics.FONT_XTINY;   // the small size at the fēnix 8's pixels, where that is less
        var _floorEm as Float = 22.0;
        // the sizes the readings had before words were sized for the wrist
        // (size, sized): the row's, the line's and the small one, each made
        // the first time a reading is set in it
        var _before as Array<FontType?> = [null, null, null] as Array<FontType?>;
        var _least as Float = 22.0;                     // the least a reading is set in, px: bare there, it has no smaller size
        var _lineFont as FontType = Graphics.FONT_XTINY;
        var _lineEm as Float = 29.0;
        var _lineRoom as Float = 190.0;                 // the bottom line's room, px
        var _fixed as Array<Slots.Reading>? = null;   // the tests' readings

        // The readings are read at most once a minute while awake, and at
        // once after a settings change; never every update. Each is set out
        // (its font, its place, its two pieces of text) only when it was read
        // different; an update draws it.
        var _readings as Array<Slots.Reading?> = [null, null, null] as Array<Slots.Reading?>;
        var _placed as Array<Array?> = [null, null, null] as Array<Array?>;
        var _due as Boolean = true;          // to be read at the next update: a settings change, a new layout
        var _readAt as Number = -1;          // the minute of the day they were last read in
        var _reads as Number = 0;            // the tests': how often they were read
        var _sunHalf as Number = -1;         // half the width of the face's own line, for a hold on it
        var _own as Array<Number>? = null;   // where the face draws its own Sun, if not on the line: [x0, y0, x1, y1] px
        var _rowNow as Float = 0.0;          // the row's centre line as drawn
        // A start's first frame with the readings sets them out and draws
        // them on the next
        var _hold as Boolean = true;
        var _holding as Boolean = false;
        var _follow as Boolean = false;    // the readings to be followed at the next frame that draws them

        // ------------------------------------------------------------ the face's calls

        // From the view's onLayout: the face, its line's font and em (made
        // with Ink.wordFont and wordEm, to no more than LINE_MOST); the
        // line's centre (LINE_Y of the width), for the face's own line
        function layout(host as Host, w as Number, face as Number, lineFont as FontType, lineEm as Float) as Float {
            _host = host;
            _w = w;
            _rowY = ROW_Y * w;
            _lineY = LINE_Y * w;
            _face = face;
            // EM and EM_SMALL of the width on the fēnix 8, as they were;
            // grown on a smaller screen, the row less where the line under
            // it holds a reading, and a floor at the fēnix 8's pixels after
            // the small size, then the sizes they had before (fit). The
            // second row font, the small one and the floor are made only
            // where they differ.
            _em = wordEm(w, EM * w, ALONE_MOST * w);
            _font = Ink.wordFont(face, w, EM * w, ALONE_MOST * w, Graphics.FONT_XTINY);
            _tightEm = wordEm(w, EM * w, ROW_MOST * w);
            _tight = (_tightEm < _em) ? Ink.wordFont(face, w, EM * w, ROW_MOST * w, Graphics.FONT_XTINY) : _font;
            _smallEm = wordEm(w, EM_SMALL * w, ROW_MOST * w);
            _small = (_smallEm < _tightEm) ? Ink.wordFont(face, w, EM_SMALL * w, ROW_MOST * w, Graphics.FONT_XTINY) : _tight;   // the same on 390 and 360 px
            var small = EM_SMALL * w;
            var least = (w < 454) ? small * 454.0 / w : small;   // as Ink.wordFloor works it out
            _floorEm = (least < _smallEm) ? least : _smallEm;
            _floor = (_floorEm < _smallEm) ? Ink.wordFloor(face, w, EM_SMALL * w, ROW_MOST * w, Graphics.FONT_XTINY) : _small;
            for (var k = 0; k < 3; k++) {
                _before[k] = null;
            }
            _least = (small < _floorEm) ? small : _floorEm;
            _lineFont = lineFont;
            _lineEm = lineEm;
            // the line's room: ROOM_LINE of the width, or where the line's
            // grown foot comes nearer the rim, the round screen's width there
            var room = Size.chord(w, w, (_lineY + Ink.height(face, lineEm) / 2.0).toNumber(), LINE_MARGIN).toFloat();
            _lineRoom = (room < ROOM_LINE * w) ? room : ROOM_LINE * w;
            _sunHalf = -1;
            _own = null;
            _rowNow = _rowY;
            _due = true;
            _hold = true;
            for (var i = 0; i < SLOTS; i++) {
                _placed[i] = null;
            }
            return _lineY;
        }

        // The row, awake only
        function draw(dc as Dc) as Void {
            var shown = 0;
            for (var i = 0; i < SLOTS; i++) {
                forms[i] = NONE;
                lefts[i] = -1;
                rights[i] = -1;
                if (i != LINE && ids[i] != null) {
                    shown++;
                }
            }
            if (_host.standby()) {
                return;
            }
            _holding = _hold;                  // for this frame's bottom line too
            if (_hold) {
                // a start's first frame: the row is neither drawn nor read
                // nor set out (reading, fitting and measuring it were some
                // 30 ms of a start), all of it the frame after, at once, as
                // it was drawn then before
                _hold = false;
                WatchUi.requestUpdate();
                return;
            }
            if (_follow) {
                _follow = false;
                follow();
            }
            fresh();
            var free = ids[LINE] == null || (kinds[LINE] == Slots.SUN && _host.ownSun());
            var y = (_host.rowAlone() && free) ? _host.rowAloneY() * _w : _rowY;
            if (y != _rowNow) {
                _rowNow = y;
                _placed[0] = null;
                _placed[1] = null;
            }
            if (shown == 0) {
                return;
            }
            var font = free ? _font : _tight;  // a reading on the line under it: the row within their pitch
            var em = free ? _em : _tightEm;
            if (shown == 2 && (_placed[0] == null || _placed[1] == null)) {
                // side by side, PAIR apart, the pair centred: each set out to
                // find its width, then at its place
                // (set out once each and moved there: setting one out is its
                // fitting and its widths, four calls to the watch's fonts)
                var room = ROOM * _w;
                var pa = place(dc, 0, 0.5, y, room, room, font, em);
                var pb = place(dc, 1, 0.5, y, room, room, font, em);
                var a = pa[7] as Number;
                var b = pb[7] as Number;
                // Grown, the pair may run past the round screen at the foot
                // of the larger of the two (across): that one (at one size,
                // the bare one, whose word is gone already; else the wider)
                // is set out a step smaller until the two fit. At the sizes
                // they had before words were sized for the wrist there is no
                // limit but each one's own room, as there was none then, so
                // a word is dropped only where it was then. Where one is
                // bare, the other is then set out again in the rest of the
                // room. Seven steps each at most: five sizes with the word,
                // three without.
                var stepped = false;
                for (var n = 0; n < 14; n++) {
                    var ea = pa[13] as Float;
                    var eb = pb[13] as Float;
                    if (a + b <= across(y, (ea > eb) ? ea : eb) - PAIR * _w) {
                        break;
                    }
                    var ca = smaller(pa);
                    var cb = smaller(pb);
                    if (!ca && !cb) {
                        break;
                    }
                    var bareA = pa[1] == BARE;
                    if (ca && (!cb || ea > eb || (ea == eb && ((bareA != (pb[1] == BARE)) ? bareA : a >= b)))) {
                        pa = place(dc, 0, 0.5, y, under(a, room), under(a, room), font, em);
                        a = pa[7] as Number;
                    } else {
                        pb = place(dc, 1, 0.5, y, under(b, room), under(b, room), font, em);
                        b = pb[7] as Number;
                    }
                    stepped = true;
                }
                if (stepped) {
                    // the rest within the round screen at the foot of the
                    // row's own size, the narrowest it can be; never less
                    // than the other has
                    var most = across(y, em) - PAIR * _w;
                    if (pb[1] == BARE && pa[1] != BARE) {
                        pa = place(dc, 0, 0.5, y, rest(most - b, a, room), room, font, em);
                        a = pa[7] as Number;
                    } else if (pa[1] == BARE && pb[1] != BARE) {
                        pb = place(dc, 1, 0.5, y, rest(most - a, b, room), room, font, em);
                        b = pb[7] as Number;
                    }
                }
                var x = _w / 2.0 - (a + PAIR * _w + b) / 2.0;
                _placed[0] = moved(pa, (x + a / 2.0) / _w);
                _placed[1] = moved(pb, (x + a + PAIR * _w + b / 2.0) / _w);
            }
            for (var i = 0; i < LINE; i++) {
                if (ids[i] != null) {
                    var p = _placed[i];
                    if (p == null) {
                        var wide = across(y, em);
                        p = place(dc, i, 0.5, y, (wide < ROOM_ONE * _w) ? wide : ROOM_ONE * _w, ROOM_ONE * _w, font, em);
                        _placed[i] = p;
                    }
                    set(dc, i, p);
                }
            }
        }

        // The room across the row at `y` in em `em`, px: grown (a smaller
        // screen, a larger text size), the round screen's width at its foot
        // less LINE_MARGIN each side, for the row's words grow where the
        // screen narrows; as laid out for the fēnix 8, its readings' own
        // rooms alone, as they always were (more than the screen)
        function across(y as Float, em as Float) as Float {
            if (em <= EM * _w) {
                return 2.0 * _w;
            }
            return Size.chord(_w, _w, (y + Ink.height(_face, em) / 2.0).toNumber(), LINE_MARGIN).toFloat();
        }

        // Whether a reading as set out by place has a smaller size to be
        // set in: with its word, the next size or bare; bare, a smaller one
        function smaller(p as Array) as Boolean {
            return (p[1] as Number) != BARE || (p[13] as Float) > _least;
        }

        // The room a step under a reading `width` px wide, within `room`
        function under(width as Number, room as Float) as Float {
            var r = (width - 1).toFloat();
            return (r < room) ? r : room;
        }

        // The room `left` over for a reading `width` px wide, within `room`:
        // never less than its width
        function rest(left as Float, width as Number, room as Float) as Float {
            var r = (left < room) ? left : room;
            return (r > width) ? r : width.toFloat();
        }

        // From a face that draws its own Sun somewhere other than the line
        // (Ridge: beside the Sun's arc): where, so that a hold there opens
        // the Sun's widget and a tap there in the editor selects the third
        // reading; null when it is not drawn
        function own(box as Array<Number>?) as Void {
            _own = box;
        }

        // The bottom line, before the face draws its own there: true when
        // it is done (a reading, or None), false when the face draws its own
        // (the Sun, where the face has a line for it; a hold's look name)
        function line(dc as Dc) as Boolean {
            forms[LINE] = NONE;
            lefts[LINE] = -1;
            rights[LINE] = -1;
            if (Look.shown()) {
                return false;
            }
            if (ids[LINE] == null) {
                return true;
            }
            if (kinds[LINE] == Slots.SUN && _host.ownSun()) {
                var own = _own;
                if (own != null) {             // where the face drew it, for a hold
                    forms[LINE] = OWN;
                    lefts[LINE] = own[0];
                    rights[LINE] = own[2];
                } else if (_host.sunShown()) { // where the face's line stands
                    if (_sunHalf < 0) {
                        _sunHalf = ((dc.getTextWidthInPixels("00H 00M 000°", _lineFont) + 3 * _lineEm) / 2).toNumber();   // two icons, the count, the weather
                    }
                    forms[LINE] = OWN;
                    lefts[LINE] = _w / 2 - _sunHalf;
                    rights[LINE] = _w / 2 + _sunHalf;
                }
                return false;
            }
            fresh();
            var p = _placed[LINE];
            if (p == null) {
                p = place(dc, LINE, 0.5, _lineY, _lineRoom, ROOM_LINE * _w, _lineFont, _lineEm);
                _placed[LINE] = p;
            }
            set(dc, LINE, p);
            return true;
        }

        // A hold on a reading opens its widget (the weather for a
        // temperature, the Sun's for a sunrise or sunset)
        function onHold(x as Number, y as Number) as Boolean {
            var slot = slotAt(x, y);
            if (!(Toybox has :Complications) || slot == null) {
                return false;
            }
            var pad = (0.02 * _w).toNumber();
            var from = (slot == LINE + 1) ? LINE : 0;
            var to = (slot == LINE + 1) ? LINE : LINE - 1;
            for (var i = from; i <= to; i++) {
                var id = ids[i];
                if (id != null && lefts[i] >= 0 && x >= lefts[i] - pad && x <= rights[i] + pad) {
                    try {
                        Complications.exitTo(Slots.opens(kinds[i], id));
                        return true;
                    } catch (e) {
                        return false;   // no widget for it on this watch: the hold steps the look
                    }
                }
            }
            return false;
        }

        // The room of reading `slot` (1 to 3), [x, y, wide, high] in px, for
        // the editor's mark of the reading being changed (Lib.Mark): the
        // row's left half, its right, the bottom line or wherever the face
        // draws its own Sun; an empty one's too. As slotAt has them, each as
        // high as the row and the line are apart.
        function room(slot as Number) as Array<Number> {
            var own = _own;
            var line = slot == LINE + 1;
            if (line && own != null) {
                return [own[0], own[1], own[2] - own[0], own[3] - own[1]] as Array<Number>;
            }
            var half = ((_lineY - _rowY) / 2).toNumber();
            var wide = ((line ? ROOM_LINE : ROOM) * _w).toNumber();
            var x = line ? (_w - wide) / 2 : ((slot == 1) ? _w / 2 - wide : _w / 2);
            return [x, (line ? _lineY : _rowNow).toNumber() - half, wide, 2 * half] as Array<Number>;
        }

        // The editor's slot under a tap (and the line a hold is on): the
        // row's left half 1, its right 2, the bottom line 3; the nearer
        // line wins
        function slotAt(x as Number, y as Number) as Number? {
            var own = _own;
            var pad = (0.02 * _w).toNumber();
            if (own != null && x >= own[0] - pad && x <= own[2] + pad && y >= own[1] - pad && y <= own[3] + pad) {
                return LINE + 1;               // the face's own Sun, where it stands
            }
            var row = (y - _rowNow).abs();
            var line = (y - _lineY).abs();
            if (row > REACH * _w && line > REACH * _w) {
                return null;
            }
            if (line < row && own == null) {
                return LINE + 1;
            }
            if (row > REACH * _w) {
                return null;
            }
            // left or right of the gap between the two, where both are drawn
            var mid = (rights[0] >= 0 && lefts[1] >= 0) ? (rights[0] + lefts[1]) / 2 : _w / 2;
            return (x < mid) ? 1 : 2;
        }

        // ------------------------------------------------------------ the readings

        // The readings as they are now, if they are due: at most once a
        // minute, and at once after a settings change (each slot's set-out
        // kept unless what it reads changed)
        function fresh() as Void {
            var key = _host.minute();
            if (!_due && key == _readAt) {
                return;
            }
            var all = _due;
            _due = false;
            _readAt = key;
            _reads++;
            var own = _host.ownSun();
            for (var i = 0; i < SLOTS; i++) {
                var r = (ids[i] != null && !(i == LINE && kinds[i] == Slots.SUN && own)) ? reading(i) : null;
                if (r != null && kinds[i] == Slots.SUN) {
                    r = _host.sunReading(r);   // as the face's own line tells it: the count, or the clock time
                }
                if (all || !same(r, _readings[i])) {
                    _placed[i] = null;
                    if (i < LINE) {            // the row's two stand side by side: one wider moves the other
                        _placed[0] = null;
                        _placed[1] = null;
                    }
                }
                _readings[i] = r;
            }
        }

        function reading(i as Number) as Slots.Reading {
            var f = _fixed;
            return (f != null) ? f[i] : _host.read(kinds[i], ids[i] as Complications.Id);
        }

        // Whether two readings are set the same: their value, unit, label and way
        function same(a as Slots.Reading?, b as Slots.Reading?) as Boolean {
            if (a == null || b == null) {
                return a == null && b == null;
            }
            var la = a[3];
            var lb = b[3];
            return a[0].equals(b[0]) && a[1].equals(b[1]) && a[4] == b[4] && ((la == null) ? lb == null : la.equals(lb));
        }

        // Reading `i` set out centred at `centre` (of the width) on the line
        // `y`, in `font` (of em `em` px) if it fits `room`, else smaller (as
        // fit tries them; `was` the room it had before words were sized for
        // the wrist), else bare: [font, Form, first, second, x, top, where
        // the second starts, the width, whether the value is first, the
        // small sun's centre x or -1, whether it rises, its centre y, its
        // size, the em it is set in]
        function place(dc as Dc, i as Number, centre as Float, y as Float, room as Float, was as Float,
                       font as FontType, em as Float) as Array {
            var r = _readings[i];
            var r0 = (r != null) ? r : ["--", "", null, null, 0] as Slots.Reading;
            var parts = words(kinds[i], r0);
            var sun = kinds[i] == Slots.SUN && r0[4] != 0;   // a sunrise or a sunset: its icon before the value
            var fitted = fit(dc, parts, room, was, font, em, i == LINE, sun);
            var f = fitted[0] as FontType;
            var e = fitted[6] as Float;
            var a = fitted[2] as String;
            var b = fitted[3] as String;
            sun = sun && fitted[1] != BARE;                   // the icon is the Sun's word: bare, the value alone
            var icon = sun ? Math.round(ICON * e).toNumber() : 0;
            var gap = (b.length() > 0 && (a.length() > 0 || sun)) ? (GAP * e).toNumber() : 0;
            var wa = (a.length() > 0) ? fitted[4] as Number : icon;
            var total = wa + gap + ((b.length() > 0) ? fitted[5] as Number : 0);
            var x = (centre * _w - total / 2.0).toNumber();
            return [f, fitted[1], a, b, x, Ink.top(_face, f, y, e), x + wa + gap, total, parts[2],
                    sun ? x + icon / 2.0 : -1.0, r0[4] > 0, y - ICON_LIFT * e, icon, e];
        }

        // A reading as set out by place, centred at `centre` instead: its
        // left edge as place works it out, everything after it moved with it
        function moved(p as Array, centre as Float) as Array {
            var x = (centre * _w - (p[7] as Number) / 2.0).toNumber();
            p[6] = (p[6] as Number) + x - (p[4] as Number);
            p[4] = x;
            if ((p[9] as Float) >= 0.0) {
                p[9] = x + (p[12] as Number) / 2.0;
            }
            return p;
        }

        // Reading `i` drawn as set out: the value in the time's colour, its
        // word at WORD of it (none is drawn on a held frame, but it is where
        // it would be, for a hold)
        function set(dc as Dc, i as Number, p as Array) as Void {
            var x = p[4] as Number;
            forms[i] = p[1] as Number;
            lefts[i] = x;
            rights[i] = x + (p[7] as Number);
            if (_holding) {
                return;
            }
            var colour = _host.ink();
            var dim = scale(colour, WORD);
            var f = p[0] as FontType;
            var b = p[3] as String;
            var top = p[5] as Numeric;
            var valueFirst = p[8] as Boolean;
            var icon = p[9] as Float;
            if (icon >= 0.0) {                 // the Sun's: a small rising or setting sun, amber
                dc.setColor(AMBER, Graphics.COLOR_TRANSPARENT);
                Icons.sun(dc, icon, p[11] as Float, (p[12] as Number).toFloat(), p[10] as Boolean);
                dc.setPenWidth(1);
            }
            dc.setColor(valueFirst ? colour : dim, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, top, f, p[2] as String, Graphics.TEXT_JUSTIFY_LEFT);
            if (b.length() > 0) {
                dc.setColor(valueFirst ? dim : colour, Graphics.COLOR_TRANSPARENT);
                dc.drawText(p[6] as Number, top, f, b, Graphics.TEXT_JUSTIFY_LEFT);
            }
        }

        // A colour at `f` of its brightness
        function scale(color as Number, f as Float) as Number {
            var r = (((color >> 16) & 0xFF) * f).toNumber();
            var g = (((color >> 8) & 0xFF) * f).toNumber();
            var b = ((color & 0xFF) * f).toNumber();
            return (((r > 255) ? 255 : r) << 16) | (((g > 255) ? 255 : g) << 8) | ((b > 255) ? 255 : b);
        }

        // For the tests: how often the readings were read
        function reads() as Number {
            return _reads;
        }

        // From the face's layout and its settings changes: the readings as
        // chosen, slot by slot (Picks: the phone's Reading1 to Reading3, a
        // Complications.Type or -1 for None, with the editor's over them in
        // the slots it changed last), read at the next update
        function reload(chosen as Array<Complications.Id?>) as Void {
            Slots.readStepsAs();   // a Steps reading as the steps or the distance walked
            _fixed = null;
            take(chosen);
            _follow = true;        // at the first frame that draws them: not in a start's first
        }

        // Follow the readings, so other apps' keep coming: the callback
        // first, then each subscription in its own try, so one this watch
        // lacks costs only itself
        function follow() as Void {
            if (!(Toybox has :Complications)) {
                return;
            }
            try {
                Complications.registerComplicationChangeCallback(new Lang.Method(Readings, :changed));
            } catch (e) {
                // no callback: the readings are still read once a minute
            }
            try {
                Complications.unsubscribeFromAllUpdates();
            } catch (e) {
                // nothing to let go of
            }
            var own = _host.ownSun();
            for (var i = 0; i < SLOTS; i++) {
                var id = ids[i];
                if (id != null && !(i == LINE && kinds[i] == Slots.SUN && own)) {   // the face works the Sun out itself
                    try {
                        Complications.subscribeToUpdates(id);
                    } catch (e) {
                        // a complication this watch doesn't have: it shows "--"
                    }
                }
            }
        }

        // Another app's reading came in. It is not read now, nor the face
        // drawn for it: the readings are read once a minute while awake (a
        // heart rate calls in every few seconds)
        function changed(id as Complications.Id) as Void {
        }

        function take(chosen as Array<Complications.Id?>) as Void {
            ids = chosen;
            _due = true;
            kinds = [] as Array<Number>;
            for (var i = 0; i < chosen.size(); i++) {
                var id = chosen[i];
                kinds.add((id != null) ? Slots.kindOf(id.getType()) : Slots.OTHER);
            }
        }

        // For the tests: the slots as Complications.Type numbers (-1 None)
        // and what each reads, whatever is chosen
        function fix(types as Array<Number>, readings as Array<Slots.Reading>) as Void {
            var chosen = [] as Array<Complications.Id?>;
            for (var i = 0; i < types.size(); i++) {
                chosen.add((types[i] < 0) ? null : new Complications.Id(types[i] as Complications.Type));
            }
            take(chosen);
            _fixed = readings;
        }

        // The sample builds' readings (the simulator has almost none), for a
        // Host's read in a sample build
        function sample(kind as Number) as Slots.Reading {
            var samples = {
                Slots.ALTITUDE => ["1240", "FT", null, null, 0], Slots.HEART => ["72", "", 0.32, null, 0],
                Slots.STEPS => Slots.sampleSteps("8412", 0.84), Slots.BATTERY => ["81", "%", 0.81, null, 0],
                Slots.BODY => ["64", "", 0.64, null, 0], Slots.STRESS => ["28", "", 0.28, null, 0],
                Slots.TEMPERATURE => ["46°", "", 0.55, null, 0], Slots.SUN => ["16:48", "", 0.62, null, -1],
                Slots.PRESSURE => ["30.04", "INHG", null, null, 1], Slots.CALORIES => ["1846", "", null, null, 0],
                Slots.FLOORS => ["9", "", 0.9, null, 0], Slots.CALENDAR => ["14:30", "", null, null, 0]
            } as Dictionary<Number, Slots.Reading>;
            var r = samples[kind];
            return (r != null) ? r : ["--", "", null, null, 0] as Slots.Reading;
        }

        // A reading as two pieces of text, [first, second, whether the value
        // is first]: "1,240" "FT", "72" "BPM"; for the calendar the word
        // first, "NEXT" "14:30"; for the Sun the value alone, with a small
        // rising or setting sun before it in place of a word (the owner,
        // 2026-11-29: never RISES or SETS spelt out)
        function words(kind as Number, r as Slots.Reading) as Array {
            var value = group(r[0]);
            var unit = r[1];
            var word = (unit.length() > 0) ? unit : Slots.word(kind, r, true);
            if (kind == Slots.SUN) {
                return ["", value, false];
            }
            if (kind == Slots.TEMPERATURE) {   // its degree sign says what it is
                return [value, "", true];
            }
            if (kind == Slots.CALENDAR) {
                return [word, value, false];
            }
            return [value, word, true];
        }

        // A whole number of four digits or more with its thousands marked
        function group(s as String) as String {
            var n = s.toNumber();
            return (n != null && n >= 1000 && n.toString().equals(s)) ? Fmt.thousands(n) : s;
        }

        // [font, Form, first, second, the two's widths, the em]: the reading
        // at the first of its sizes that fits. With its word: in `room`, in
        // `font` (em `em` px), then at EM_SMALL grown as the row is, then
        // at the floor, EM_SMALL at the fēnix 8's pixels (less on a smaller
        // screen); then in `was`, the room it had before words were sized
        // for the wrist, at the sizes it had then, its own (the line's if
        // `line`, else the row's) and EM_SMALL of this screen. Else the
        // value alone, at EM_SMALL grown, then the floor, in `room`, else at
        // EM_SMALL of this screen, as it was then. So a word is dropped only
        // where it was then. A size no smaller than the last tried is not
        // tried, but for a size before where `was` is more than `room` (a
        // reading held to the round screen at its grown foot): on the
        // fēnix 8 at the default text size the sizes before are the same,
        // in the same room, and it is as it was. The widths as measured here
        // (place sets them out with these: each width is a call, 0.26 ms on
        // the watch). `sun`: the Sun's small icon stands before the value,
        // in place of a word, and takes its room.
        function fit(dc as Dc, parts as Array, room as Float, was as Float, font as FontType, em as Float,
                     line as Boolean, sun as Boolean) as Array {
            var a = parts[0] as String;
            var b = parts[1] as String;
            var last = em;
            for (var k = 0; k < 5; k++) {
                var e = (k == 0) ? em : size(k, line);
                if (k > 0 && e >= last && (k < 3 || was <= room)) {
                    continue;
                }
                last = e;
                var f = (k == 0) ? font : sized(k, line);
                var wa = dc.getTextWidthInPixels(a, f);
                var wb = 0;
                var total = (sun && a.length() == 0) ? Math.round(ICON * e).toNumber() : wa;
                if (b.length() > 0) {
                    wb = dc.getTextWidthInPixels(b, f);
                    total += (GAP * e).toNumber() + wb;
                }
                if (total <= ((k < 3) ? room : was)) {
                    return [f, (k == 0) ? FULL : SMALL, a, b, wa, wb, e];
                }
            }
            var bare = (parts[2] as Boolean) ? a : b;
            var bf = _small;
            var be = _smallEm;
            var bw = 0;
            for (var k = 1; k < 5; k++) {         // the small sizes: 1, 2 and 4
                var e = size(k, line);
                if (k == 3 || (k > 1 && e >= be)) {
                    continue;
                }
                be = e;
                bf = sized(k, line);
                bw = dc.getTextWidthInPixels(bare, bf);
                if (bw <= ((k < 3) ? room : was)) {
                    break;
                }
            }
            return [bf, BARE, bare, "", bw, 0, be];
        }

        // The em, px, of a reading's size `k` after its first (fit): 1
        // EM_SMALL grown, 2 the floor, then as before words were sized for
        // the wrist, 3 its own (the line's or the row's) and 4 EM_SMALL
        function size(k as Number, line as Boolean) as Float {
            if (k == 1) {
                return _smallEm;
            }
            if (k == 2) {
                return _floorEm;
            }
            return ((k == 4) ? EM_SMALL : (line ? LINE_EM : EM)) * _w;
        }

        // Its font; one of the sizes before made the first time it is asked
        // for: the word's floor held to the room that size had (fit tries
        // one only where words are not made smaller, a wearer's smaller
        // text, so it is that size)
        function sized(k as Number, line as Boolean) as FontType {
            if (k == 1) {
                return _small;
            }
            if (k == 2) {
                return _floor;
            }
            var j = (k == 4) ? 2 : (line ? 1 : 0);
            var f = _before[j];
            if (f == null) {
                var e = size(k, line);
                var made = Ink.wordFloor(_face, _w, e, e, Graphics.FONT_XTINY);
                _before[j] = made;
                return made;
            }
            return f;
        }

        // The em, px, Ink.wordFont makes a word's font at: `em` (the fēnix
        // 8's, taken at this screen) grown for this screen and the wearer's
        // text size (Lib.Size.grow), to no more than `most`. A Terrain face
        // places its words by it, beside the font from Ink.wordFont.
        function wordEm(w as Number, em as Float, most as Float) as Float {
            var e = em * Size.grow(w);
            return (e > most) ? most : e;
        }
    }
}
