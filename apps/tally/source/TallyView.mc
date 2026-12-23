import Toybox.Application;
import Toybox.Attention;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Timer;
import Toybox.WatchUi;

enum TallyPage {
    PAGE_LOG,       // the buttons in a ring round the last entry
    PAGE_RINGS,     // a day per ring, each entry a dot at its time
    PAGE_STRIP,     // a day per row, with what came before
    PAGE_BEFORE     // which names tend to come before the picked one
}

// The app: four pages, up and down between them. The first is the
// buttons shown at this hour, as wedges round a centre holding the last
// entry; a tap logs one, and for UNDO seconds a tap on the centre takes it
// back. A tap on the centre otherwise (or START) opens every button.
class TallyView extends WatchUi.View {

    const DAYS = 14;
    static const UNDO = 6;          // seconds

    // the log page, as fractions of the width
    const R_OUT = 0.480;
    const R_IN = 0.250;
    const GAP = 3;                  // degrees between wedges
    const WEDGE_DIM = 0.22;         // a wedge's fill against its name's colour

    // the rings page
    const RING_IN = 0.240;
    const RING_OUT = 0.355;
    const DIAL = 0.366;
    const DIAL_LABEL = 0.428;

    // the strip page
    const STRIP_X0 = 0.15;
    const STRIP_X1 = 0.85;
    const STRIP_Y0 = 0.30;
    const STRIP_Y1 = 0.65;
    const STRIP_HOURS = 9;

    const WHITE = 0xF2ECE2;
    const GRAY = 0x8A8A8A;
    const FAINT = 0x262626;

    var page as Number = PAGE_LOG;

    private var _buttons as Array<TallyButton> = [] as Array<TallyButton>;
    private var _shown as Array<TallyButton> = [] as Array<TallyButton>;
    private var _days as TallyDays?;
    const PICKED = "picked";                    // the name the pattern pages show (stored)
    private var _undoAt as Number? = null;     // System.getTimer at the tap whose undo window is open, or null
    private var _timer as Timer.Timer?;
    private var _flash as Number = -1;          // the wedge just tapped
    private var _sender as TallySender?;

    private var _w as Number = 454;
    private var _cx as Number = 227;
    private var _big as FontType = Graphics.FONT_MEDIUM;
    private var _tiny as FontType = Graphics.FONT_XTINY;
    // The fonts a line of words may take, largest first (onLayout), and the
    // one each text took in its room (fit)
    private var _lists as Array<Array<FontType>> = [] as Array<Array<FontType>>;
    private var _fits as Dictionary<String, FontType> = {} as Dictionary<String, FontType>;
    const NAMES = 0;                // a wedge's name
    const MID = 1;                  // a name in the middle, a pattern's row
    const SMALL = 2;                // a name under a number
    const HEAD = 3;                 // the name at a page's top
    const TINY = 4;                 // the smallest words

    function initialize() {
        View.initialize();
        TallySample.load();
        page = TallySample.page();
        reload();
    }

    function onLayout(dc as Dc) as Void {
        _w = dc.getWidth();
        _cx = _w / 2;
        // The smallest is the watch's own smallest (FONT_XTINY, 37 px tall
        // on the 454 px screens); the first builds' 22 px was unreadable
        // on the wrist. Condensed, so the words still fit. Words are sized
        // for the wrist (tier): grown on a smaller screen to no more than
        // their pitch, the smallest 0.09 of the width (two of its lines are
        // 0.07 apart on the before page), the names 0.119 (a wedge's count
        // under its name) and 0.123 (a name between two small lines). MID,
        // a before row and the name being undone, takes 0.113: the row's
        // "3/5" reaches below its line, 0.08 of the width above its USUALLY
        // line (3 px clear at 0.123 on the 390 px watches, 7 at 0.113, 9 on
        // the fēnix 8).
        var bold = "RobotoCondensedBold";
        var mid = tier(bold, 0.090, 0.123);
        var small = tier(bold, 0.078, 0.123);
        var tiny = tier("RobotoCondensedRegular", 0.068, 0.09);
        _lists = [
            fonts([tier(bold, 0.090, 0.119), tier(bold, 0.078, 0.119), tier(bold, 0.068, 0.119), tier(bold, 0.060, 0.119)] as Array<Array<Array>>),
            fonts([tier(bold, 0.090, 0.113), tier(bold, 0.078, 0.113), tiny] as Array<Array<Array>>),
            fonts([small, tiny] as Array<Array<Array>>),
            fonts([mid, small] as Array<Array<Array>>),
            fonts([tiny] as Array<Array<Array>>)
        ] as Array<Array<FontType>>;
        _tiny = tiny[0][1] as FontType;
        // the time and the count, sized by their room as before, with a
        // numeral's fallback (FONT_MEDIUM)
        _big = Lib.Fmt.vectorFont(bold, (_w * 0.130 * 1.17).toNumber(), Graphics.FONT_MEDIUM);
        _fits = {} as Dictionary<String, FontType>;
    }

    // A size of words whose capitals' em is `em` of the width (a vector
    // font's size is its full height, about 1.17 em), as [size, font] pairs,
    // each size made once: grown for the wrist (Lib.Fmt.wordFont, to no more
    // than `most` of the width), the fēnix 8's pixels (wordFloor), and the
    // share of the width it always had, as a smaller watch's rooms are
    // smaller by the same share and a long name may still need it. On the
    // fēnix 8 at its default text size the three are one, as before.
    private function tier(face as String, em as Float, most as Float) as Array<Array> {
        var frac = em * 1.17;
        var g = Lib.Size.grow(_w);
        var word = Lib.Size.wordSize(_w, frac, most, g);
        var least = Lib.Size.floorSize(_w, frac);
        var plain = Lib.Size.wordSize(_w, frac, frac, g);
        var out = [[word, Lib.Fmt.wordFont(face, _w, frac, most, Graphics.FONT_SMALL)]] as Array<Array>;
        if (least < word) {
            out.add([least, Lib.Fmt.wordFloor(face, _w, frac, most, Graphics.FONT_SMALL)]);
        }
        if (plain < word && plain < least) {
            out.add([plain, Lib.Fmt.wordFont(face, _w, frac, frac, Graphics.FONT_SMALL)]);
        }
        return out;
    }

    // The fonts of these tiers, largest first, one of each size (the
    // first tier's where two share it: the bolder face)
    private function fonts(tiers as Array<Array<Array>>) as Array<FontType> {
        var sizes = [] as Array<Number>;
        var out = [] as Array<FontType>;
        for (var t = 0; t < tiers.size(); t++) {
            for (var i = 0; i < tiers[t].size(); i++) {
                var size = tiers[t][i][0] as Number;
                var k = 0;
                while (k < sizes.size() && sizes[k] > size) {
                    k++;
                }
                if (k < sizes.size() && sizes[k] == size) {
                    continue;
                }
                sizes = sizes.slice(0, k).addAll([size]).addAll(sizes.slice(k, null)) as Array<Number>;
                out = out.slice(0, k).addAll([tiers[t][i][1] as FontType]).addAll(out.slice(k, null)) as Array<FontType>;
            }
        }
        return out;
    }

    // The first font of list `which` (NAMES .. TINY) that `s` fits within
    // `room` pixels, else its last: measured once for each text and room,
    // not every frame (the undo ring redraws four times a second)
    private function fit(dc as Dc, s as String, which as Number, room as Number) as FontType {
        var key = which + " " + room + " " + s;
        var f = _fits[key];
        if (f == null) {
            if (_fits.size() > 60) {
                _fits = {} as Dictionary<String, FontType>;
            }
            f = Lib.Fmt.fitFont(dc, s, _lists[which], room);
            _fits[key] = f;
        }
        return f;
    }

    function onShow() as Void {
        reload();
        sync();
        if (undoing()) {
            startTimer();       // back within a tap's undo window: send when it closes
        }
    }

    function onHide() as Void {
        stopTimer();
    }

    // The buttons and the log, read again (settings changed, a tap, a page)
    function reload() as Void {
        _buttons = TallyButtons.all();
        var now = Time.now().value();
        _days = new TallyDays(DAYS, now);
        var hour = Lib.Fmt.localSeconds(now) / 3600;
        _shown = TallyButtons.onScreen(_buttons, hour, usualCounts(hour));
        writeLast();
    }

    // Per button, how often it was logged within an hour of this hour
    private function usualCounts(hour as Number) as Array<Number> {
        var d = _days as TallyDays;
        var out = [] as Array<Number>;
        for (var b = 0; b < _buttons.size(); b++) {
            var secs = d.of(_buttons[b].name)[1];
            var n = 0;
            for (var i = 0; i < secs.size(); i++) {
                var off = (secs[i] / 3600 - hour + 24) % 24;
                if (off <= 1 || off == 23) {
                    n++;
                }
            }
            out.add(n);
        }
        return out;
    }

    function buttons() as Array<TallyButton> {
        return _buttons;
    }

    function days() as TallyDays {
        return _days as TallyDays;
    }

    // ---------------------------------------------------------------- logging

    function log(name as String) as Void {
        TallyLog.add(Time.now().value(), name);
        _undoAt = System.getTimer();
        reload();
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(60, 70)] as Array<Attention.VibeProfile>);
        }
        startTimer();
        TallySender.schedule();
        WatchUi.requestUpdate();
    }

    function undoing() as Boolean {
        return undoLeft(_undoAt, System.getTimer()) > 0.0;
    }

    // The undo window's time left, of the whole: 1 at the tap, 0 once it
    // has closed or with none open. Measured from the tap (`at`) by the
    // watch's millisecond timer, which counts smoothly where the clock's
    // whole seconds can't say how far into a second the tap was (the ring
    // jumped back once a second); the difference of two readings stays
    // right when the timer rolls over, as both wrap alike.
    static function undoLeft(at as Number?, now as Number) as Float {
        if (at == null) {
            return 0.0;
        }
        var gone = now - at;
        if (gone < 0 || gone >= UNDO * 1000) {
            return 0.0;
        }
        return (UNDO * 1000 - gone).toFloat() / (UNDO * 1000);
    }

    function undo() as Void {
        _undoAt = null;
        _flash = -1;
        if (TallyLog.undo()) {
            reload();
            if (Attention has :vibrate) {
                Attention.vibrate([new Attention.VibeProfile(40, 40), new Attention.VibeProfile(0, 60),
                                   new Attention.VibeProfile(40, 40)] as Array<Attention.VibeProfile>);
            }
        }
        TallySender.schedule();
        WatchUi.requestUpdate();
    }

    // The glance's line: the newest entry of the button the phone's
    // "Glance shows" names (else of anything), its colour, its days in a row
    private function writeLast() as Void {
        var d = _days as TallyDays;
        var name = null;
        var slot = TallyButtons.number(Properties.getValue("GlanceButton"), 0);
        if (slot > 0) {
            var b = TallyButtons.parse({"name" => Properties.getValue("B" + slot + "Name")});
            if (b != null && d.of(b.name)[0].size() > 0) {
                name = b.name;
            }
        }
        var n = d.which.size();
        if (name == null) {
            if (n == 0) {
                if (TallyLog.count() == 0) {
                    Storage.deleteValue(TallyLog.LAST);
                }
                return;
            }
            name = d.names[d.which[n - 1]];
        }
        var index = d.names.indexOf(name);
        var log = TallyLog.since(Time.now().value() - DAYS * 86400);
        var t = 0;
        for (var i = log[0].size() - 1; i >= 0; i--) {
            if (log[1][i] == index) {
                t = log[0][i];
                break;
            }
        }
        Storage.setValue(TallyLog.LAST, [t, name, TallyButtons.colourOf(name, _buttons), TallyStats.streak(d.of(name)[0])]);
    }

    private function startTimer() as Void {
        if (_timer == null) {
            _timer = new Timer.Timer();
            (_timer as Timer.Timer).start(method(:onTick), 250, true);
        }
    }

    private function stopTimer() as Void {
        if (_timer != null) {
            (_timer as Timer.Timer).stop();
            _timer = null;
        }
    }

    function onTick() as Void {
        if (!undoing()) {
            stopTimer();
            _flash = -1;
            _undoAt = null;
            sync();
        }
        WatchUi.requestUpdate();
    }

    // Send what the sheet hasn't confirmed, once the undo window has
    // closed (onTick calls this the moment it does): then everything logged
    // before now, as after a window long closed
    function sync() as Void {
        if (_sender == null && !undoing()) {
            var sender = new TallySender(method(:onSynced));
            if (sender.send(TallySender.cutoff(Time.now().value(), 0) as Number)) {
                _sender = sender;
            }
        }
    }

    function onSynced(ok as Boolean) as Void {
        _sender = null;
        TallySender.schedule();
        if (ok && (TallyLog.sent() < TallyLog.count() || TallyLog.edits().size() > 0)) {
            sync();     // more than one batch waiting
        }
    }

    // ---------------------------------------------------------------- input

    // A tap on the log page: a wedge logs, the centre undoes or opens every
    // button. True when the tap opened the list (the delegate pushes it).
    function tap(x as Number, y as Number) as Boolean {
        var dx = x - _cx;
        var dy = y - _cx;
        var r = Math.sqrt(dx * dx + dy * dy);
        if (r < _w * R_IN) {
            if (undoing()) {
                undo();
                return false;
            }
            return true;
        }
        var n = _shown.size();
        if (n == 0 || r > _w * 0.5) {
            return false;
        }
        var i = TallyButtons.wedgeAt(_shown, Math.toDegrees(Math.atan2(dx, -dy)).toFloat());
        _flash = i;
        log(_shown[i].name);
        return false;
    }

    // The pattern pages show the next name with entries, the busiest first
    function nextName() as Void {
        var r = ranked();
        if (r.size() > 0) {
            var names = (_days as TallyDays).names;
            var current = pickedName();
            var k = (current != null) ? r.indexOf(names.indexOf(current)) : -1;
            Storage.setValue(PICKED, names[r[(k + 1) % r.size()]]);
        }
        WatchUi.requestUpdate();
    }

    function nextPage(step as Number) as Void {
        page = (page + step + 4) % 4;
        WatchUi.requestUpdate();
    }

    // Names with entries in the last DAYS days, the most entries first
    private function ranked() as Array<Number> {
        var d = _days as TallyDays;
        var counts = d.counts();
        var out = [] as Array<Number>;
        for (var i = 0; i < counts.size(); i++) {
            if (counts[i] > 0) {
                var k = out.size();
                while (k > 0 && counts[out[k - 1]] < counts[i]) {
                    k--;
                }
                out = out.slice(0, k).addAll([i]).addAll(out.slice(k, null));
            }
        }
        return out;
    }

    // The name last picked, while it has entries; else the newest entry's
    private function pickedName() as String? {
        var d = _days as TallyDays;
        var n = d.which.size();
        if (n == 0) {
            return null;
        }
        var picked = Storage.getValue(PICKED);
        var i = (picked instanceof String) ? d.names.indexOf(picked) : -1;
        if (i >= 0 && d.counts()[i] > 0) {
            return d.names[i];
        }
        return d.names[d.which[n - 1]];
    }

    // ---------------------------------------------------------------- drawing

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        if (page == PAGE_LOG) {
            drawLog(dc);
        } else if (page == PAGE_RINGS) {
            drawRings(dc);
        } else if (page == PAGE_STRIP) {
            drawStrip(dc);
        } else {
            drawBefore(dc);
        }
    }

    private function text(dc as Dc, x as Numeric, y as Numeric, f as FontType, s as String, c as Number) as Void {
        dc.setColor(c, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, f, s, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function px(f as Float) as Number {
        return (_w * f).toNumber();
    }

    private function drawLog(dc as Dc) as Void {
        var n = _shown.size();
        var mid = _w * (R_OUT + R_IN) / 2;
        var s = TallyButtons.starts(_shown);
        var place = (s[1] > 0) ? 360.0 / s[1] : 360.0;
        // the first wedge centred at the top; the screen's degrees run
        // anticlockwise from 3 o'clock
        var offset = (n > 0) ? _shown[0].size * place / 2 : 0.0;
        dc.setPenWidth(px(R_OUT - R_IN));
        for (var i = 0; i < n; i++) {
            var b = _shown[i];
            var share = b.size * place;
            var centre = 90 - (s[0][i] * place - offset + share / 2);
            dc.setColor(scale(b.colour, (i == _flash && undoing()) ? 0.55 : WEDGE_DIM), Graphics.COLOR_TRANSPARENT);
            if (n == 1) {
                dc.drawCircle(_cx, _cx, mid);
            } else {
                dc.drawArc(_cx, _cx, mid, Graphics.ARC_CLOCKWISE, centre + share / 2 - GAP / 2.0, centre - share / 2 + GAP / 2.0);
            }
            var a = Math.toRadians(centre);
            var x = _cx + mid * Math.cos(a);
            var y = _cx - mid * Math.sin(a);
            var label = b.name.toUpper();
            var room = (share >= 180) ? _w * 0.40 : 2 * mid * Math.sin(Math.toRadians(share / 2)) - _w * 0.025;
            // a label reads across, so on the side wedges it must also stay
            // between the middle circle and the screen's edge at its height
            var dx = (x - _cx).abs();
            var far = (y - _cx).abs() + _w * 0.03;     // the text's row furthest out
            var near = (y - _cx).abs() - _w * 0.03;    // and nearest the middle
            var edge = _w * 0.485;
            var inner = _w * R_IN;
            var outside = (edge > far) ? Math.sqrt(edge * edge - far * far) - dx : 0.0;
            var inside = (inner > near) ? dx - Math.sqrt(inner * inner - near * near) : _w * 1.0;
            var across = 2 * ((outside < inside) ? outside : inside) - _w * 0.02;
            if (across < room) {
                room = across;
            }
            var today = todayCount(b.name);
            fitted(dc, x, (today > 0) ? y - _w * 0.030 : y, NAMES, label, b.colour, room.toNumber());
            if (today > 0) {
                fitted(dc, x, y + _w * 0.048, TINY, today + " TODAY", scale(b.colour, 0.75), room.toNumber());
            }
        }
        drawCentre(dc);
    }

    private function todayCount(name as String) as Number {
        var days = (_days as TallyDays).of(name)[0];
        var n = 0;
        for (var i = 0; i < days.size(); i++) {
            if (days[i] == 0) {
                n++;
            }
        }
        return n;
    }

    private function drawCentre(dc as Dc) as Void {
        var c = _cx;
        var r = _w * (R_IN - 0.015);
        if (_buttons.size() == 0) {
            fitted(dc, c, c - _w * 0.045, TINY, "ADD BUTTONS", GRAY, chord(r, 0.045 + 0.03));
            fitted(dc, c, c + _w * 0.045, TINY, "ON THE PHONE", GRAY, chord(r, 0.045 + 0.03));
            return;
        }
        var d = _days as TallyDays;
        var n = d.which.size();
        if (undoing() && n > 0) {
            var name = d.names[d.which[n - 1]];
            var colour = TallyButtons.colourOf(name, _buttons);
            fitted(dc, c, c - _w * 0.085, TINY, "LOGGED", GRAY, chord(r, 0.085 + 0.03));
            fitted(dc, c, c, MID, name.toUpper(), colour, chord(r, 0.0));
            fitted(dc, c, c + _w * 0.085, TINY, "TAP: UNDO", GRAY, chord(r, 0.085 + 0.03));
            // the time left to undo, as a shrinking ring
            var left = undoLeft(_undoAt, System.getTimer());
            if (left > 0) {
                dc.setPenWidth(px(0.010));
                dc.setColor(scale(colour, 0.6), Graphics.COLOR_TRANSPARENT);
                dc.drawArc(c, c, _w * (R_IN - 0.014), Graphics.ARC_CLOCKWISE, 90, 90 - 360 * (left > 0.999 ? 0.999 : left));
            }
            return;
        }
        if (n == 0) {
            fitted(dc, c, c - _w * 0.045, TINY, "TAP A BUTTON", GRAY, chord(r, 0.045 + 0.03));
            fitted(dc, c, c + _w * 0.045, TINY, "TO LOG IT", GRAY, chord(r, 0.045 + 0.03));
            return;
        }
        var name = d.names[d.which[n - 1]];
        var colour = TallyButtons.colourOf(name, _buttons);
        var label = (d.day[n - 1] == 0) ? ago(Lib.Fmt.localSeconds(Time.now().value()) - d.sec[n - 1])
                  : (d.day[n - 1] == 1) ? "YESTERDAY" : weekday(d.day[n - 1]);
        fitted(dc, c, c - _w * 0.115, TINY, label, GRAY, chord(r, 0.115 + 0.03));
        text(dc, c, c - _w * 0.005, _big, Lib.Fmt.clock(d.sec[n - 1]), colour);
        fitted(dc, c, c + _w * 0.110, SMALL, name.toUpper(), scale(colour, 0.85), chord(r, 0.110 + 0.035));
    }

    // The width of a circle of radius r at `offset` (a fraction of the
    // width) from its centre
    private function chord(r as Float, offset as Float) as Number {
        var o = _w * offset;
        return (o >= r) ? 0 : (2 * Math.sqrt(r * r - o * o)).toNumber();
    }

    // Text in the first font of list `which` that fits `room` (fit)
    private function fitted(dc as Dc, x as Numeric, y as Numeric, which as Number, s as String, c as Number, room as Number) as Void {
        text(dc, x, y, fit(dc, s, which, room), s, c);
    }

    // "2H 10M AGO", "JUST NOW"
    private function ago(seconds as Number) as String {
        return (seconds < 60) ? "JUST NOW" : Lib.Fmt.countdown(seconds).toUpper() + " AGO";
    }

    private function weekday(ago as Number) as String {
        var info = Gregorian.info(Time.now().subtract(new Time.Duration(ago * 86400)) as Time.Moment, Time.FORMAT_MEDIUM);
        return (info.day_of_week as String).toUpper();
    }

    // A point on a 24-hour dial: midnight at the top, clockwise
    private function dial(r as Float, sec as Number) as [Numeric, Numeric] {
        var a = 2 * Math.PI * sec / 86400.0;
        return [_cx + r * Math.sin(a), _cx - r * Math.cos(a)];
    }

    private function drawRings(dc as Dc) as Void {
        var c = _cx;
        var r0 = _w * RING_IN;
        var r1 = _w * RING_OUT;
        dc.setPenWidth(1);
        dc.setColor(0x1E1E1E, Graphics.COLOR_TRANSPARENT);
        for (var k = 0; k < DAYS; k++) {
            dc.drawCircle(c, c, r0 + (r1 - r0) * k / (DAYS - 1));
        }
        drawDialMarks(dc);
        var name = pickedName();
        if (name == null) {
            fitted(dc, c, c - _w * 0.045, TINY, "NOTHING", GRAY, chord(r0, 0.045 + 0.03));
            fitted(dc, c, c + _w * 0.045, TINY, "LOGGED YET", GRAY, chord(r0, 0.045 + 0.03));
            return;
        }
        var colour = TallyButtons.colourOf(name, _buttons);
        var mine = (_days as TallyDays).of(name);
        var usual = TallyStats.usual(mine[1]);
        if (usual != null && usual[1] >= 3) {
            // the usual two hours, as an arc just outside the rings
            dc.setPenWidth(px(0.010));
            dc.setColor(scale(colour, 0.45), Graphics.COLOR_TRANSPARENT);
            var a0 = 90 - usual[2] * 360.0 / 86400;
            dc.drawArc(c, c, _w * (RING_OUT + 0.006), Graphics.ARC_CLOCKWISE, a0, a0 - TallyStats.WINDOW * 360.0 / 86400);
        }
        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < mine[0].size(); i++) {
            var p = dial(r0 + (r1 - r0) * (DAYS - 1 - mine[0][i]) / (DAYS - 1), mine[1][i]);
            dc.fillCircle(p[0], p[1], _w * 0.0085);
        }
        var r = _w * (RING_IN - 0.012);
        fitted(dc, c, c - _w * 0.110, SMALL, name.toUpper(), colour, chord(r, 0.110 + 0.03));
        if (usual != null && usual[1] >= 3) {
            text(dc, c, c, _big, Lib.Fmt.clock(usual[0]), colour);
            var within = TallyStats.daysWithin(mine[0], mine[1], usual[2], TallyStats.WINDOW);
            fitted(dc, c, c + _w * 0.110, TINY, within + "/" + DAYS + " DAYS", GRAY, chord(r, 0.110 + 0.03));
        } else {
            text(dc, c, c, _big, mine[0].size().toString(), colour);
            fitted(dc, c, c + _w * 0.110, TINY, "IN " + DAYS + " DAYS", GRAY, chord(r, 0.110 + 0.03));
        }
    }

    private function drawDialMarks(dc as Dc) as Void {
        var r = _w * DIAL;
        dc.setPenWidth(px(0.004) > 1 ? px(0.004) : 1);
        dc.setColor(0x3A3A3A, Graphics.COLOR_TRANSPARENT);
        for (var h = 0; h < 24; h++) {
            var p = dial(r, h * 3600);
            var q = dial(r + _w * ((h % 6 == 0) ? 0.022 : 0.012), h * 3600);
            dc.drawLine(p[0], p[1], q[0], q[1]);
        }
        // at the top and bottom as wide as the screen at their outer edge,
        // at the sides twice their way to its edge
        var labels = ["MIDNIGHT", hourLabel(6), "NOON", hourLabel(18)] as Array<String>;
        var rooms = [chord(_w * 0.49, DIAL_LABEL + 0.03), px(2 * (0.5 - DIAL_LABEL))] as Array<Number>;
        for (var k = 0; k < 4; k++) {
            var p = dial(_w * DIAL_LABEL, k * 6 * 3600);
            fitted(dc, p[0], p[1], TINY, labels[k], GRAY, rooms[k % 2]);
        }
    }

    // "6 AM" or "06", following the 12/24 h setting (as Lib.Device keeps
    // it: asking the watch is 27 ms on the fēnix 8, and this is every frame)
    private function hourLabel(h as Number) as String {
        h = h % 24;
        if (Lib.Device.settings().is24Hour) {
            return h.format("%02d");
        }
        var t = h % 12;
        return ((t == 0) ? 12 : t) + ((h < 12) ? " AM" : " PM");
    }

    private function drawStrip(dc as Dc) as Void {
        var c = _cx;
        var name = pickedName();
        if (name == null) {
            fitted(dc, c, c - _w * 0.045, TINY, "NOTHING", GRAY, chord(_w * 0.49, 0.045 + 0.03));
            fitted(dc, c, c + _w * 0.045, TINY, "LOGGED YET", GRAY, chord(_w * 0.49, 0.045 + 0.03));
            return;
        }
        var d = _days as TallyDays;
        var colour = TallyButtons.colourOf(name, _buttons);
        var mine = d.of(name);
        var usual = TallyStats.usual(mine[1]);
        var start = TallyStats.stripStart((usual != null && usual[1] >= 3) ? usual[0] : null,
                                          Lib.Fmt.localSeconds(Time.now().value())) * 3600;
        var span = STRIP_HOURS * 3600;
        var x0 = _w * STRIP_X0;
        var x1 = _w * STRIP_X1;
        var y0 = _w * STRIP_Y0;
        var y1 = _w * STRIP_Y1;

        fitted(dc, c, _w * 0.130, HEAD, name.toUpper(), colour, px(0.56));
        fitted(dc, c, _w * 0.215, TINY, "AND WHAT CAME BEFORE", GRAY, chord(_w * 0.49, 0.5 - 0.215 + 0.03));

        dc.setPenWidth(1);
        dc.setColor(0x1A1A1A, Graphics.COLOR_TRANSPARENT);
        for (var k = 0; k < DAYS; k++) {
            var y = y0 + (y1 - y0) * k / (DAYS - 1);
            dc.drawLine(x0, y, x1, y);
        }
        for (var h = 0; h <= STRIP_HOURS; h += 3) {
            var x = x0 + (x1 - x0) * h / STRIP_HOURS;
            dc.setColor(FAINT, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(x, y0 - _w * 0.02, x, y1 + _w * 0.01);
            text(dc, x, y1 + _w * 0.060, _tiny, shortHour(start / 3600 + h), GRAY);
        }

        // the others first, small and dim, then the picked name on top
        var picked = d.names.indexOf(name);
        var seen = new [d.names.size()] as Array<Number>;
        for (var i = 0; i < seen.size(); i++) {
            seen[i] = 0;
        }
        for (var pass = 0; pass < 2; pass++) {
            for (var i = 0; i < d.which.size(); i++) {
                var mineToo = d.which[i] == picked;
                if (mineToo != (pass == 1)) {
                    continue;
                }
                var off = (d.sec[i] - start) % 86400;
                if (off < 0) {
                    off += 86400;
                }
                if (off >= span) {
                    continue;
                }
                var x = x0 + (x1 - x0) * off / span;
                var y = y0 + (y1 - y0) * (DAYS - 1 - d.day[i]) / (DAYS - 1);
                var col = TallyButtons.colourOf(d.names[d.which[i]], _buttons);
                dc.setColor(mineToo ? col : scale(col, 0.65), Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(x, y, _w * (mineToo ? 0.010 : 0.007));
                if (!mineToo) {
                    seen[d.which[i]] += 1;
                }
            }
        }
        drawLegend(dc, seen);
    }

    // Which names tend to come before the picked one, against the days it
    // didn't happen: a row per name, the clearest first
    private function drawBefore(dc as Dc) as Void {
        var c = _cx;
        var name = pickedName();
        var middle = chord(_w * 0.49, 0.045 + 0.03);
        if (name == null) {
            fitted(dc, c, c - _w * 0.045, TINY, "NOTHING", GRAY, middle);
            fitted(dc, c, c + _w * 0.045, TINY, "LOGGED YET", GRAY, middle);
            return;
        }
        var d = _days as TallyDays;
        var colour = TallyButtons.colourOf(name, _buttons);
        fitted(dc, c, _w * 0.105, TINY, "BEFORE", GRAY, chord(_w * 0.49, 0.5 - 0.105 + 0.03));
        fitted(dc, c, _w * 0.185, HEAD, name.toUpper(), colour, px(0.60));
        var rows = beforeRows(name);
        if (rows.size() == 0) {
            var mine = d.of(name)[0].size();
            fitted(dc, c, c - _w * 0.045, TINY, (mine < 3) ? "LOG IT A FEW" : "NOTHING CAME", GRAY, middle);
            fitted(dc, c, c + _w * 0.045, TINY, (mine < 3) ? "MORE TIMES" : "BEFORE IT OFTEN", GRAY, middle);
        }
        for (var k = 0; k < rows.size(); k++) {
            var r = rows[k];
            var y = _w * (0.345 + 0.275 * k);
            var label = (r[0] as String).toUpper();
            var count = "  " + (r[1] as Number) + "/" + (r[2] as Number);
            var f = fit(dc, label + count, MID, px(0.80));
            var wl = dc.getTextWidthInPixels(label, f);
            var wc = dc.getTextWidthInPixels(count, f);
            var x = c - (wl + wc) / 2;
            var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
            dc.setColor(TallyButtons.colourOf(r[0] as String, _buttons), Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, f, label, left);
            dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + wl, y, f, count, left);
            fitted(dc, c, y + _w * 0.080, TINY, "USUALLY " + gap(r[3] as Number) + " BEFORE", GRAY,
                   chord(_w * 0.49, (0.345 + 0.275 * k + 0.080 - 0.5).abs() + 0.03));
            if ((r[5] as Number) >= 2) {
                fitted(dc, c, y + _w * 0.150, TINY, (r[4] as Number) + "/" + (r[5] as Number) + " DAYS WITHOUT IT",
                       scale(GRAY, 0.8), chord(_w * 0.49, 0.345 + 0.275 * k + 0.150 - 0.5 + 0.03));
            }
        }
    }

    // "45 MIN", "2 H"; the half hours too, past an hour ("2½ H")
    private function gap(seconds as Number) as String {
        var m = seconds / 60;
        if (m < 60) {
            return m + " MIN";
        }
        var halves = (m + 15) / 30;
        return (halves / 2) + ((halves % 2 == 1) ? "½" : "") + " H";
    }

    // [name, hits, of, median gap, control hits, controls] for up to two
    // names that came before `name` at least twice, the clearest first
    private function beforeRows(name as String) as Array<Array> {
        var d = _days as TallyDays;
        var mine = d.of(name);
        var rows = [] as Array<Array>;
        var scores = [] as Array<Float>;
        if (mine[0].size() < 3) {
            return rows;
        }
        var usual = TallyStats.usual(mine[1]);
        var controls = TallyStats.without(d.day, mine[0]);
        var at = (usual != null) ? usual[0] : TallyStats.sorted(mine[1])[mine[1].size() / 2];
        for (var i = 0; i < d.names.size(); i++) {
            var other = d.names[i];
            if (other.equals(name)) {
                continue;
            }
            var theirs = d.of(other);
            if (theirs[0].size() == 0) {
                continue;
            }
            var r = TallyStats.before(mine[0], mine[1], theirs[0], theirs[1], controls, at);
            if (r[0] < 2) {
                continue;
            }
            var score = r[0].toFloat() / r[1] - ((r[4] >= 2) ? r[3].toFloat() / r[4] : 0.0);
            var k = rows.size();
            while (k > 0 && scores[k - 1] < score) {
                k--;
            }
            rows = rows.slice(0, k).addAll([[other, r[0], r[1], r[2], r[3], r[4]]]).addAll(rows.slice(k, null));
            scores = scores.slice(0, k).addAll([score]).addAll(scores.slice(k, null));
        }
        return (rows.size() > 2) ? rows.slice(0, 2) : rows;
    }

    // The three names seen most often in the strip besides the picked one
    private function drawLegend(dc as Dc, seen as Array<Number>) as Void {
        var d = _days as TallyDays;
        var top = [] as Array<Number>;
        for (var k = 0; k < 3; k++) {
            var best = -1;
            for (var i = 0; i < seen.size(); i++) {
                if (seen[i] > 0 && top.indexOf(i) < 0 && (best < 0 || seen[i] > seen[best])) {
                    best = i;
                }
            }
            if (best >= 0) {
                top.add(best);
            }
        }
        var dotGap = _w * 0.026;
        var space = _w * 0.040;
        // the words' size: the largest in which the first name has its room
        var f = (top.size() > 0) ? fit(dc, d.names[top[0]].toUpper(), TINY, (_w * 0.62 - dotGap).toNumber()) : _tiny;
        var total = 0;
        for (var k = 0; k < top.size(); k++) {
            total += dotGap + dc.getTextWidthInPixels(d.names[top[k]].toUpper(), f) + ((k > 0) ? space : 0);
        }
        while (total > _w * 0.62 && top.size() > 1) {
            var last = d.names[top[top.size() - 1]].toUpper();
            total -= dotGap + dc.getTextWidthInPixels(last, f) + space;
            top = top.slice(0, top.size() - 1);
        }
        var x = _cx - total / 2;
        var y = _w * 0.825;
        for (var k = 0; k < top.size(); k++) {
            var label = d.names[top[k]].toUpper();
            var col = TallyButtons.colourOf(d.names[top[k]], _buttons);
            dc.setColor(col, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x + _w * 0.008, y, _w * 0.009);
            dc.setColor(scale(col, 0.85), Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + dotGap, y, f, label, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            x += dotGap + dc.getTextWidthInPixels(label, f) + space;
        }
    }

    // "3P" or "15", for the strip's hour marks (the setting as Lib.Device
    // keeps it, as hourLabel)
    private function shortHour(h as Number) as String {
        h = h % 24;
        if (Lib.Device.settings().is24Hour) {
            return h.format("%02d");
        }
        var t = h % 12;
        return ((t == 0) ? 12 : t) + ((h < 12) ? "A" : "P");
    }

    private function scale(colour as Number, f as Float) as Number {
        var r = ((colour >> 16) & 0xFF) * f;
        var g = ((colour >> 8) & 0xFF) * f;
        var b = (colour & 0xFF) * f;
        return (r.toNumber() << 16) | (g.toNumber() << 8) | b.toNumber();
    }
}

class TallyDelegate extends WatchUi.BehaviorDelegate {

    private var _view as TallyView;

    function initialize(view as TallyView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onNextPage() as Boolean {
        _view.nextPage(1);
        return true;
    }

    function onPreviousPage() as Boolean {
        _view.nextPage(-1);
        return true;
    }

    // The watch offers a touch to the behaviours first (a tap is "select",
    // like START) and only delivers it raw as onTap when they decline. So
    // onSelect declines, onTap acts on where the tap landed, and onKey on
    // the START button. (The simulator calls onTap first, which hid this.)
    function onSelect() as Boolean {
        return false;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        if (_view.page != PAGE_LOG) {
            _view.nextName();
            return true;
        }
        var c = evt.getCoordinates();
        if (_view.tap(c[0], c[1])) {
            TallyAll.open(_view);
        }
        return true;
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        var key = evt.getKey();
        if (key != WatchUi.KEY_ENTER && key != WatchUi.KEY_START) {
            return false;
        }
        if (_view.page != PAGE_LOG) {
            _view.nextName();
        } else if (_view.undoing()) {
            _view.undo();
        } else {
            TallyAll.open(_view);
        }
        return true;
    }

    function onBack() as Boolean {
        if (_view.page != PAGE_LOG) {
            _view.page = PAGE_LOG;
            WatchUi.requestUpdate();
            return true;
        }
        return false;
    }
}
