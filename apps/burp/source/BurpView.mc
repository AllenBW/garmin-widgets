import Toybox.Application;
import Toybox.Attention;
import Toybox.Background;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// The app's one screen: "Sides" (designs/preview_burp.py draws it; the
// fractions in LAYOUT are its L). Her two sides as an enormous L and R: the
// one she is feeding on filled, the one picked next outlined in cream with
// NEXT over it, the other a dim outline. The time of day at the top, then a
// label and the timer; a bottle is the band at the foot, filled while she
// has it. Amber is the burp and nothing else.
//
// Worked with one hand or none. Mid-feed nothing is needed (the timer
// runs, the cues buzz and light the screen, a break left alone ends the
// feed). A touch anywhere does the obvious thing, so a knuckle or a chin
// will do: the letters are half the screen each and always mean that
// breast, the band above them and the gutter between them do the picked
// thing (what START would), the foot is the bottle. (A bottle's break once
// gave every touch below the timer to the bottle, and a bottle could only
// lead to more bottle: the owner found it on the Venu 4, 2026-11-30.) While feeding a single touch does nothing
// and a double tap is Burp, so a brush by the baby's hand is harmless; a
// double tap on the letter she is on pauses (the bottle: its foot), and a
// touch on it then carries on (the owner, 2026-11-30).
// Touches are ignored for a moment after the screen changes, so a
// tap-tap cannot do two things. BACK opens the feed's menu and never
// throws anything away. The feed lives in the store (BurpLog.keep), not in
// this view: leaving the app leaves it running.
class BurpView extends WatchUi.View {

    static const DONE = 3;          // a choice beside the three sides
    static const ASK = "ask";       // a bottle feed whose amount is still to be asked
    static const NEW_FEED = 5 * 60; // a break this long after both breasts, and a latch is a new feed (a cluster)
    static const UNDO_FOR = 10;     // seconds an ended feed can be taken back
    static const NOTE_FOR = 20;     // seconds a cue's words stay up
    static const CARRYING = "CARRYING ON THE LAST FEED";   // the note when a feed is carried on
    static const DOUBLE = 600;      // ms: two taps this close while feeding are a burp
    static const SETTLE_MS = 800;   // ms: touches ignored after the screen changes
    static const WORDS_FOR = 4;     // seconds the buttons' words show after a change, a touch or a press; their arcs stay

    // Fractions of the screen (designs/preview_burp.py, L)
    static const X = 0.5;           // one axis for the clock, label, timer and foot: the screen's own (the buttons' words come and go)
    static const CLOCK_Y = 0.075;
    static const CLOCK_EM = 0.050;
    static const LABEL_Y = 0.18;
    static const LABEL_EM = 0.050;
    static const HERO_Y = 0.30;
    static const HERO_EM = 0.22;
    static const UNIT_EM = 0.075;
    static const UNIT_GAP = 0.009;  // by advance; the glyphs' side bearings make it the preview's 0.022 by ink
    static const LEFT_X = 0.325;    // the letters a mirror of each other about the middle
    static const RIGHT_X = 0.675;
    static const LETTERS_BASE = 0.81;   // up a little, and the bottle down: more air between them (the owner, 2026-11-30)
    static const LETTERS_EM = 0.53;
    static const HAD_Y = 0.425;
    static const HAD_X = [0.235, 0.559];   // where each letter's ink begins, measured on the watch: the word over it starts there
    static const HAD_EM = 0.042;
    static const FOOT_Y = 0.935;
    static const FOOT_EM = 0.046;
    static const CUE_EM = 0.046;    // the buttons' words
    static const TRACK = 0.005;

    // Words are sized for the wrist (Lib.Fmt.wordFont): the fractions
    // above as laid out for the fēnix 8, grown on a smaller screen and for
    // larger text, to no more than these, the room each line has, of the
    // screen. The time of day between the rim and the label; the label
    // between it and the timer; the unit beside the timer's digits, smaller
    // than they are; the word over a letter between the timer and the
    // letters; a button's word in its pill inside the ring. At these the
    // time of day, the units and the words over the letters fit their room
    // on every screen (measured from 360 to 454 px); the label, the foot's
    // word and the top button's word, which the timer reaches under, are
    // fitted (sizes, cueFit).
    static const CLOCK_MOST = 0.08;
    static const LABEL_MOST = 0.08;
    static const UNIT_MOST = 0.12;
    static const HAD_MOST = 0.07;
    static const CUE_MOST = 0.075;
    static const SPLIT = 0.5;       // touch: Left of this, Right beyond it
    static const GUTTER = 0.05;     // touch: this close to the split, the picked thing
    static const TOP = 0.40;        // touch: above this, the picked thing (Undo just after a save)
    static const FOOT = 0.865;      // touch: below this, Bottle between feeds (midway between the letters and the pill)

    // Day, and night (a dim ember: the room stays dark)
    static const DAY = [0xF2ECE2, 0xF2D9A0, 0xFFB84D, 0x8A8A8A, 0x5A5A5A, 0xB8B2A8];
    static const NIGHT = [0xD8573A, 0xC04A30, 0xC08A30, 0x9A3A26, 0x642618, 0x9A3A26];
    private var _ink as Number = 0xF2ECE2;
    private var _milk as Number = 0xF2D9A0;
    private var _amber as Number = 0xFFB84D;
    private var _quiet as Number = 0x8A8A8A;
    private var _dim as Number = 0x5A5A5A;
    private var _cue as Number = 0xB8B2A8;
    private var _stroke as Number = 4;

    private var _plan as BurpPlan;
    private var _session as BurpSession;
    private var _timer as Timer.Timer? = null;
    private var _choices as Array<Number> = [] as Array<Number>;
    private var _pick as Number = 0;
    private var _note as String = "";
    private var _noteUntil as Number = 0;
    private var _before as Array<Number>? = null;   // the feed as it was before it was ended, while it can be taken back
    private var _saved as Number = 0;               // seconds of feeding in the feed just saved
    private var _carriedBefore as Object? = null;   // the feed it had carried on, while it can be undone
    private var _starting as Boolean = false;       // ending a feed to begin the next
    private var _undoUntil as Number = 0;
    private var _act as Object?;
    private var _seen as Number = 0;                // when the store was last told the app is open
    private var _syncAt as Number = 0;              // when to look next for news for the sheet
    private var _pull as Boolean = true;            // ask the sheet even with none: the other watch's feeds
    private var _sending as Boolean = false;
    private var _pulledAt as Number = 0;
    private var _tapAt as Number = -10000;          // System.getTimer of the last single tap while feeding
    private var _tapWhere as Number = -3;           // and where it fell: -1 above the letters, a side, -2 between
    private var _changedAt as Number = -10000;      // System.getTimer of the last change of state
    private var _wordsUntil as Number = 0;          // the buttons' words show until then

    // What the screen shows between feeds, kept: read from the store when
    // it can have changed (a change made here, the sheet's answer, the
    // screen shown again) and every KEEP_FOR seconds, never in onUpdate.
    // A read is 5 to 11 ms on the fēnix 8 (measured on the watch), and drawing
    // and the tick between them made seventeen a second.
    static const KEEP_FOR = 30;
    private var _last as Array<Number>? = null;     // BurpStore.last
    private var _who as String = "";                // BurpStore.who
    private var _upright as Number = 0;             // when the upright time ends, 0 for none
    private var _uprightAll as Number = 0;          // and how long it is in all, seconds
    private var _feedEvery as Number = 0;           // the feed reminder's interval, seconds; 0 off
    private var _ounces as Boolean = false;
    private var _reminders as Array<[Number, Number]>? = null;   // BurpService.reminders; null: to be read
    private var _readAt as Number = 0;
    private var _shown as Boolean = false;          // onShow has run once (the start has just read everything)
    private var _drawn as Array<Number> = [-1, -1, -1] as Array<Number>;   // the minutes the screen between feeds last showed

    private var _w as Number = 454;
    private var _h as Number = 454;
    private var _clockFont as FontType = Graphics.FONT_XTINY;
    private var _heroFont as FontType = Graphics.FONT_NUMBER_HOT;
    private var _unitFont as FontType = Graphics.FONT_SMALL;
    private var _letterFont as FontType = Graphics.FONT_NUMBER_THAI_HOT;
    // the buttons' words in each of their sizes (cueFit), and where this
    // frame's timer ends on the right: 0 none, -1 _heroOne's, measured
    // only while the words show
    private var _cueFonts as Array<FontType> = [Graphics.FONT_XTINY] as Array<FontType>;
    private var _heroRight as Number = 0;
    private var _heroOne as String = "";
    // the small capitals' two fonts (the label's and the words over the
    // letters, which the foot's pill uses too) in each of their sizes
    // (sizes: grown, at their least, as they were before), each one's
    // letters' widths as measured, and each one's size in pixels; and the
    // two as a fraction of this screen made them before. A size no smaller
    // than the one before it (the fēnix 8 at its default text size) is the
    // same font, with the same kept widths.
    enum { CAP_LABEL, CAP_HAD }
    static const LEAST = 2;     // + a CAP_: the next of its sizes (at its least, then as before)
    private var _capFonts as Array<FontType> = [Graphics.FONT_XTINY, Graphics.FONT_XTINY, Graphics.FONT_XTINY,
        Graphics.FONT_XTINY, Graphics.FONT_XTINY, Graphics.FONT_XTINY] as Array<FontType>;
    private var _capWidths as Array<Dictionary<Char, Number> > = [{}, {}, {}, {}, {}, {}] as Array<Dictionary<Char, Number> >;
    private var _capPx as Array<Number> = [0, 0, 0, 0, 0, 0] as Array<Number>;
    private var _capPlain as Array<Number> = [0, 0] as Array<Number>;
    // Words drawn larger than this screen's own fraction (a screen smaller
    // than the fēnix 8's, or larger text): the foot's line is then raised
    // to keep its word clear of the rim. Not where it is false (the fēnix 8
    // at its default text size).
    private var _grown as Boolean = false;
    private var _labelRoom as Array<Number> = [0, 0, 0] as Array<Number>;    // the label's line across, in each of its sizes
    private var _pillY as Number = 424;     // the foot's line: the pill's, and BOTTLE's in the bar
    private var _barY as Number = 424;
    private var _barCap as Number = CAP_LABEL;  // and which of _capFonts BOTTLE is in the bar
    // The label and the foot's word as last fitted (only when they change):
    // what was asked and in which of _capFonts it is drawn
    private var _fitFor as String = "";
    private var _fitPad as Number = 0;
    private var _fitCap as Number = CAP_LABEL;
    private var _footFor as String = "";
    private var _footCap as Number = CAP_HAD;
    private var _footY as Number = 424;

    function initialize(act as Object?) {
        View.initialize();
        _act = act;
        _plan = BurpSettings.plan();
        _ounces = BurpSettings.ounces();
        _session = new BurpSession(_plan);
        var kept = BurpLog.now();
        if (kept != null) {
            _session.load(kept);
        }
        settle();
    }

    function onLayout(dc as Dc) as Void {
        _w = dc.getWidth();
        _h = dc.getHeight();
        var h = _h;
        _clockFont = Lib.Fmt.wordFont("RobotoCondensedBold", h, CLOCK_EM * ROBOTO, CLOCK_MOST, Graphics.FONT_XTINY);
        _heroFont = Lib.Fmt.vectorFont("BionicBold", em(HERO_EM, BIONIC), Graphics.FONT_NUMBER_HOT);
        _unitFont = Lib.Fmt.wordFont("RobotoCondensedBold", h, UNIT_EM * ROBOTO, UNIT_MOST, Graphics.FONT_SMALL);
        _letterFont = Lib.Fmt.vectorFont("BionicBold", em(LETTERS_EM, BIONIC), Graphics.FONT_NUMBER_THAI_HOT);
        _cueFonts = fonts("RobotoCondensedRegular", h, CUE_EM * ROBOTO, CUE_MOST, Graphics.FONT_XTINY);
        // the small capitals in each of their sizes; past the last a size
        // is the one before it
        _capWidths = [{}, {}, {}, {}, {}, {}] as Array<Dictionary<Char, Number> >;
        var fracs = [LABEL_EM * ROBOTO, HAD_EM * ROBOTO] as Array<Float>;
        var mosts = [LABEL_MOST, HAD_MOST] as Array<Float>;
        for (var k = CAP_LABEL; k <= CAP_HAD; k++) {
            var all = sizes(h, fracs[k], mosts[k]);
            var made = fonts("RobotoCondensedRegular", h, fracs[k], mosts[k], Graphics.FONT_XTINY);
            _capPlain[k] = (h * fracs[k]).toNumber();
            for (var i = 0; i <= 2; i++) {
                var which = k + i * LEAST;
                if (i < all.size()) {
                    _capFonts[which] = made[i];
                    _capPx[which] = all[i];
                } else {
                    _capFonts[which] = _capFonts[which - LEAST];
                    _capWidths[which] = _capWidths[which - LEAST];
                    _capPx[which] = _capPx[which - LEAST];
                }
            }
        }
        _grown = _capPx[CAP_LABEL] > _capPlain[CAP_LABEL];
        // the label's line across at its capitals' top, inside the ring's
        // inner edge as the foot's pill keeps (a margin of the screen's
        // width at each end, as Lib.Size.chord takes, is narrower than the
        // ring's band this high: a label it let through reached the ring)
        var inner = BurpRing.radius(dc) - BurpRing.pen(dc) / 2 - 1;
        for (var i = 0; i <= 2; i++) {
            var dy = _h / 2 - px(LABEL_Y) + capHalf(CAP_LABEL + i * LEAST);
            _labelRoom[i] = (dy < inner) ? 2 * Math.sqrt((inner * inner - dy * dy).toFloat()).toNumber() : 0;
        }
        _fitFor = "";
        _footFor = "";
        foot(dc);
    }

    // A word's sizes in pixels, largest first, each smaller than the one
    // before it: grown for the wrist (Lib.Size.wordSize, as Lib.Fmt.wordFont
    // makes it), at its least (the fēnix 8's pixels, Lib.Size.floorSize, as
    // Lib.Fmt.wordFloor), and the size it had before words were sized for
    // the wrist (the plain fraction of the screen). A word that is fitted
    // takes the first that fits its room, and the last where none does: so
    // it never runs further past its room than it did before, nor is it
    // smaller than it was, and it is never said in other words. On the
    // fēnix 8 at its default text size the three are one. The menus, the
    // buttons' words (cueFit) and the amount's buttons are fitted by these
    // too.
    static function sizes(h as Number, frac as Float, most as Float) as Array<Number> {
        var word = Lib.Size.wordSize(h, frac, most, Lib.Size.grow(h));
        var out = [word] as Array<Number>;
        var least = Lib.Size.floorSize(h, frac);
        if (least < word) {
            out.add(least);
        }
        var plain = (h * frac).toNumber();
        if (plain < out[out.size() - 1]) {
            out.add(plain);
        }
        return out;
    }

    // Those sizes' fonts in `face`, one for each, in the same order: grown
    // (Lib.Fmt.wordFont), at its least (wordFloor), and as it was before
    // (standbyFont, which is the plain fraction of the screen)
    static function fonts(face as String, h as Number, frac as Float, most as Float, fallback as FontType) as Array<FontType> {
        var all = sizes(h, frac, most);
        var least = Lib.Size.floorSize(h, frac);
        var out = [Lib.Fmt.wordFont(face, h, frac, most, fallback)] as Array<FontType>;
        for (var i = 1; i < all.size(); i++) {
            out.add((all[i] == least) ? Lib.Fmt.wordFloor(face, h, frac, most, fallback)
                                      : Lib.Fmt.standbyFont(face, h, frac, fallback));
        }
        return out;
    }

    // A button's word in the first of its fonts (fonts: grown, at its
    // least, as it was before) whose black pill (BurpRing.word, its right
    // edge at x) begins no further left than `right`, where the timer beside
    // it ends (0: no timer); else the last, the size it had before, which
    // covers the timer's end as far as it always did (on the fēnix 8 BOTTLE
    // covers the last of a running m:ss, as it always has). The timer
    // reaches under the top button's word on every screen; the grown words
    // ran further over it (BURP over a running feed's last digit on 390 and
    // 360 px, where it had cleared it).
    static function cueFit(dc as Dc, fonts as Array<FontType>, word as String, x as Number, right as Number) as FontType {
        if (right <= 0) {
            return fonts[0];
        }
        var pad = (dc.getWidth() * 0.011).toNumber() + 1;   // BurpRing.word's
        for (var i = 0; i < fonts.size() - 1; i++) {
            if (x - dc.getTextWidthInPixels(word, fonts[i]) - pad >= right) {
                return fonts[i];
            }
        }
        return fonts[fonts.size() - 1];
    }

    // A vector font's size is its whole height (ascent and descent), not
    // its em as the preview's are: 1.173 em for Roboto, 1.276 for Bionic
    static const ROBOTO = 1.173;
    static const BIONIC = 1.276;     // (the pump screen sizes its fonts by these too)

    private function em(frac as Float, height as Float) as Number {
        return (_w * frac * height).toNumber();
    }

    // Half a small capital's height in one of _capFonts
    private function capHalf(which as Number) as Number {
        return (_capPx[which] * BurpRing.CAP / 2).toNumber();
    }

    // The foot's line. Where the words grew, BOTTLE at its size would reach
    // the ring (in its pill) or the black band the bottle's bar ends in (in
    // the bar) at FOOT_Y: so it is raised as far as that needs, never above
    // the touch line FOOT (the pill) or the bar's top (the bar); in the bar
    // it takes the first of its sizes that is then inside the band, else the
    // last, as high as it may go. Elsewhere it is FOOT_Y, as it was.
    private function foot(dc as Dc) as Void {
        _pillY = px(FOOT_Y);
        _barY = px(FOOT_Y);
        _barCap = CAP_LABEL;
        if (!_grown) {
            return;
        }
        var mid = _h / 2;
        // the pill: the centres of its round ends inside the ring's inner edge by half its height
        var ph = pillHeight(CAP_HAD);
        var half = (capsWidth(dc, CAP_HAD, "BOTTLE") + 2 * px(0.035) - ph) / 2;
        var r = BurpRing.radius(dc) - BurpRing.pen(dc) / 2 - 1 - ph / 2;
        var y = (r > half) ? mid + Math.sqrt((r * r - half * half).toFloat()).toNumber() : 0;
        var top = px(FOOT) + ph / 2 + 1;
        if (y < _pillY) {
            _pillY = (y > top) ? y : top;
        }
        // the bar: the word's lower corners inside the black band
        r = _w / 2 - BurpRing.band(dc) - 1;
        for (var i = 0; i <= 2; i++) {
            _barCap = CAP_LABEL + i * LEAST;
            half = wide(dc, _barCap, "BOTTLE") / 2;
            y = (r > half) ? mid + Math.sqrt((r * r - half * half).toFloat()).toNumber() - capHalf(_barCap) : 0;
            top = px(FOOT + 0.01) + capHalf(_barCap) + 1;
            _barY = (y < top) ? top : ((y < px(FOOT_Y)) ? y : px(FOOT_Y));
            if (y >= top) {
                return;
            }
        }
    }

    // A pill's height round a word in one of _capFonts: as laid out for
    // the fēnix 8, and taller by as much as its capitals grew
    private function pillHeight(which as Number) as Number {
        return px(0.06) + ((_capPx[which] - _capPlain[which % LEAST]) * BurpRing.CAP).toNumber();
    }

    function onShow() as Void {
        if (_timer == null) {
            var timer = new Timer.Timer();
            timer.start(method(:tick), 1000, true);
            _timer = timer;
        }
        var asked = _act;
        _act = ACT_OPEN;
        words();
        _pull = true;
        _syncAt = 0;
        _changedAt = System.getTimer();     // a tap carried over from the screen just closed must not act here
        Storage.setValue(BurpStore.OPEN, now());
        _seen = now();
        if (_shown) {
            read();     // back from a menu, the amount or the pump: any of them may have changed the log
        }
        _shown = true;
        tick();         // first: a feed that ended by itself while closed is ended before anything answers it
        answer();       // then a question still open is answered by opening the app
        BurpApp.listen();   // and waiting notification buttons are heard last, on an up-to-date feed
        act(asked);
        askAmount();
        if (BurpPumps.now() != null && _session.phase == PHASE_IDLE) {
            WatchUi.pushView(new BurpPumpView(), new BurpPumpDelegate(), WatchUi.SLIDE_IMMEDIATE);   // pumping when the app was left
        }
    }

    // A bottle feed that ended by itself (the break ran out, nobody
    // answered) never asked how much: it is asked the next time the app is
    // looked at, for the newest such feed
    private function askAmount() as Void {
        var n = Storage.getValue(ASK);
        if (!(n instanceof Number) || _session.phase != PHASE_IDLE) {
            return;     // kept until it can be asked: between feeds
        }
        Storage.deleteValue(ASK);
        var entry = BurpLog.entry(n);
        if (entry != null && entry[BurpSession.BOTTLE] > 0 && entry[BurpSession.AMOUNT] <= 0
            && entry[BurpSession.FIRST] != BurpSession.GONE) {
            WatchUi.pushView(new BurpAmountView(n), new BurpAmountDelegate(n), WatchUi.SLIDE_UP);
        }
    }

    // Off screen (a menu over it, the app left): the service says the cues
    // from here, so a cue due under a menu is not lost
    function onHide() as Void {
        var timer = _timer;
        if (timer != null) {
            timer.stop();
            _timer = null;
        }
        Storage.deleteValue(BurpStore.OPEN);
        _seen = 0;
        schedule();
    }

    // Any sign of a parent (a button, a swipe, the app opened) answers
    // "Still feeding?"
    function answer() as Void {
        if (_session.asking(now())) {
            _session.still();
            BurpLog.keep(_session);
            schedule();
        }
    }

    // The app is closing: the cues are the service's from here
    function shutdown() as Void {
        onHide();
    }

    // The store, read for the screen between feeds
    private function read() as Void {
        var t = now();
        _last = BurpStore.last(t);
        _who = BurpStore.who();
        var up = Storage.getValue(BurpStore.UPRIGHT);
        _upright = (up instanceof Number) ? up : 0;
        _uprightAll = BurpSettings.minutes("Upright", 0) * 60;
        _feedEvery = BurpSettings.minutes("FeedEvery", 0) * 60;
        _reminders = null;
        _readAt = t;
    }

    // The timings changed on the phone or in the menu
    function reload() as Void {
        _plan = BurpSettings.plan();
        _ounces = BurpSettings.ounces();
        _session.plan = _plan;
        settle();
    }

    function session() as BurpSession {
        return _session;
    }

    private function now() as Number {
        return Time.now().value();
    }

    // Once a second: say what has fallen due, end a feed whose break ran out
    function tick() as Void {
        var t = now();
        if (t - _seen >= BurpStore.OPEN_FOR - 60) {
            Storage.setValue(BurpStore.OPEN, t);
            _seen = t;
        }
        var said = false;
        for (var cue = _session.poll(t); cue != null; cue = _session.poll(t)) {
            said = true;
            if (cue[1] == CUE_BREAK_OVER) {
                end(false);
                break;
            }
            // one that fell due while the app was closed has been said by the service
            if (cue[1] != CUE_UNANSWERED && t - cue[0] <= 5) {
                _note = BurpText.cue(cue[1], _session.side, _session.minutesFor(cue[1], cue[0]))[0].toUpper();
                _noteUntil = t + NOTE_FOR;
                say(cue[1]);
            }
        }
        if (said) {
            settle();
        }
        if (_session.phase == PHASE_IDLE) {
            if (t - _readAt >= KEEP_FOR) {
                read();
            }
            var all = _reminders;
            if (all == null) {
                all = BurpService.reminders(t);
                _reminders = all;
            }
            for (var i = 0; i < all.size(); i++) {
                if (all[i][0] <= t && t - all[i][0] < BurpService.LATE) {
                    BurpService.sayOnce(all[i][1], all[i][0], t);
                    _note = BurpService.words(all[i][1], t)[0].toUpper();
                    _noteUntil = t + NOTE_FOR;
                    _reminders = null;  // said: read again without it
                    felt([35, 150]);    // gentle: she may be asleep on a shoulder
                }
            }
        }
        if (t - _pulledAt >= BurpSender.SYNC_MINUTES * 60) {
            _pull = true;       // left open between feeds, it still hears the other watch's
        }
        sync(t);
        // between feeds the screen changes with the minute: drawn again
        // only when what it shows has, or while something on it runs
        var last = _last;
        var minutes = [t / 60, (last != null) ? (t - last[0]) / 60 : -1,
                       (last != null && last[4] > t) ? (last[4] - t) / 60 : -1] as Array<Number>;
        if (_session.phase != PHASE_IDLE || _upright > t - 2 || t <= _undoUntil + 1 || t <= _noteUntil + 1
            || t <= _wordsUntil + 1 || minutes[0] != _drawn[0] || minutes[1] != _drawn[1] || minutes[2] != _drawn[2]) {
            _drawn = minutes;
            WatchUi.requestUpdate();
        }
    }

    // The sheet: asked when the app opens, told a little after every
    // change, and looked at again every so often while the app is open
    private function sync(t as Number) as Void {
        if (_sending || t < _syncAt) {
            return;
        }
        _syncAt = t + 20;
        if (_pull || BurpSender.news(t)) {
            _pull = false;
            _pulledAt = t;
            _sending = new BurpSender(method(:synced)).send();
        }
    }

    function synced(ok as Boolean) as Void {
        _sending = false;
        if (!ok) {
            _syncAt = now() + 60;
        } else {
            read();     // the other watch's feed, and the next breast after it
        }
        WatchUi.requestUpdate();
    }

    // After every change to the feed: into the store, the service's next
    // waking set, the choices for the new state and the one picked
    private function settle() as Void {
        BurpLog.keep(_session);
        schedule();
        _syncAt = now() + 2;
        _changedAt = System.getTimer();     // a tap that made the change records its own time instead
        words();
        var s = _session;
        _pick = 0;
        if (s.phase == PHASE_IDLE) {
            _choices = [SIDE_LEFT, SIDE_RIGHT, SIDE_BOTTLE] as Array<Number>;
            read();
            var last = _last;                    // the next breast as either watch last worked it out
            if (last != null && last[2] >= 0) {
                _pick = last[2];
            }
            // a watch that only gives bottles (Dad's), or whose last feed was a bottle, offers the bottle
            var mine = BurpLog.latest(1)[1];
            if (BurpSettings.minutes("Gives", 0) == 1
                || (mine.size() > 0 && mine[0][BurpSession.LEFT] + mine[0][BurpSession.RIGHT] == 0)) {
                _pick = 2;
            }
        } else if (s.phase == PHASE_FEED) {
            _choices = [] as Array<Number>;
        } else if (s.side == SIDE_BOTTLE) {
            // back to the bottle after each burp, however many a reflux baby needs; Done is in the menu, or happens by itself
            _choices = [SIDE_BOTTLE, DONE, SIDE_LEFT, SIDE_RIGHT] as Array<Number>;
        } else if (!s.burping) {
            _choices = [s.side, s.other(), SIDE_BOTTLE, DONE] as Array<Number>;   // a pause: carry on where she was
        } else {
            _choices = [s.other(), DONE, s.side, SIDE_BOTTLE] as Array<Number>;
            _pick = s.both() ? 1 : 0;
        }
        palette();
        WatchUi.requestUpdate();
    }

    private function schedule() as Void {
        if (!(Toybox has :Background)) {
            return;
        }
        BurpService.plan(now(), 0);
    }

    // Night is the ember palette: from the setting, or on Auto from 21:00 to 7:00
    private function palette() as Void {
        var night = BurpSettings.minutes("Night", 0);
        if (night == 0) {
            var hour = System.getClockTime().hour;
            night = (hour >= 21 || hour < 7) ? 1 : 2;
        }
        var c = (night == 1) ? NIGHT : DAY;
        _ink = c[0];
        _milk = c[1];
        _amber = c[2];
        _quiet = c[3];
        _dim = c[4];
        _cue = c[5];
        _stroke = (_w * ((night == 1) ? 0.007 : 0.0045)).toNumber() + 1;
    }

    // A buzz, one pattern per meaning, felt without looking: [strength, ms, ...] pairs
    private function buzz(pattern as Array<Number>) as Void {
        if ((Toybox has :Attention) && (Attention has :vibrate)) {
            var vibes = [] as Array<Attention.VibeProfile>;
            for (var i = 0; i + 1 < pattern.size(); i += 2) {
                vibes.add(new Attention.VibeProfile(pattern[i], pattern[i + 1]));
            }
            Attention.vibrate(vibes);
        }
    }

    // A touch's own buzz (a start, a stop, saved, the tick), unless the
    // setting has them off: the cues still buzz
    private function felt(pattern as Array<Number>) as Void {
        if (BurpSettings.minutes("TouchBuzz", 1) == 1) {
            buzz(pattern);
        }
    }

    // A cue: its own buzz, and the screen lit so that the next touch counts.
    // At night the notes (a long side, a long feed) only show: the watch may
    // be under her head; the burp cues still buzz.
    private function say(cue as Number) as Void {
        var night = _ink == (NIGHT[0] as Number);
        if (night && cue == CUE_SIDE_LONG) {
            return;     // a note only, at night: the watch may be under her head
        }
        if (night && cue == CUE_FEED_LONG) {
            buzz([50, 300]);    // never silent: left unanswered it ends the feed
            return;
        }
        if (cue == CUE_BURP_DUE) {
            buzz([100, 200, 0, 150, 100, 200, 0, 150, 100, 200]);
        } else if (cue == CUE_MILK_OLD) {
            buzz([100, 500, 0, 200, 100, 500]);
        } else if (cue == CUE_SIDE_TIME) {
            buzz([100, 300, 0, 150, 100, 300]);     // the parents asked for it: firm, at night too
        } else if (cue == CUE_SIDE_LONG || cue == CUE_FEED_LONG) {
            buzz([60, 300, 0, 200, 60, 300]);
        } else if (cue == CUE_BURP_TRIED) {
            buzz([35, 150]);
        }
        if ((Toybox has :Attention) && (Attention has :backlight)) {
            try {
                Attention.backlight(0.25f);
            } catch (e) {
                // a watch that guards its screen against burn-in refuses
            }
        }
    }

    // ---- what the buttons and the touches do ----

    // The buttons' words for a moment: what they do now, then out of the way
    function words() as Void {
        _wordsUntil = now() + WORDS_FOR;
        WatchUi.requestUpdate();
    }

    // START: the picked thing; while feeding, the burp
    function press() as Void {
        words();
        answer();
        if (_session.phase == PHASE_FEED) {
            burp();
        } else if (_pick < _choices.size()) {
            choose(_choices[_pick]);
        }
    }

    // UP and DOWN, or a swipe: the pick moves through the choices; while
    // feeding it moves the start a minute back (she was already feeding
    // when the watch was told), and the label says when that now is
    function move(by as Number) as Void {
        words();
        answer();
        if (_session.phase == PHASE_FEED) {
            // UP (a swipe down) moves the start a minute earlier, DOWN a minute later
            if (by < 0) {
                earlier(1);
            } else {
                _session.later(60, now());
                settle();
            }
            felt([25, 40]);
            _note = "BEGAN " + Lib.Fmt.clockAt(_session.since);
            _noteUntil = now() + 5;
            return;
        }
        if (_session.phase == PHASE_IDLE && by < 0 && now() < _undoUntil) {
            undo();     // the undo a button can reach, as well as the touch
            return;
        }
        var n = _choices.size();
        if (n > 0) {
            _pick = (_pick + by + n) % n;
            WatchUi.requestUpdate();
        }
    }

    // The screen has only just changed: a second press of START straight
    // after one (Done, then START) must not start a feed
    function settling() as Boolean {
        return System.getTimer() - _changedAt < SETTLE_MS;
    }

    function picked() as Number {
        return (_pick < _choices.size()) ? _choices[_pick] : -1;
    }

    function choose(choice as Number) as Void {
        if (choice == DONE) {
            end(true);
        } else {
            start(choice);
        }
    }

    // Feed from `side`; a feed begun soon after the last one carries it on
    function start(side as Number) as Void {
        var t = now();
        var carried = false;
        // (not a pause carried on where she was: that is the feed she was told to wait for)
        if (_session.phase == PHASE_BREAK && side != SIDE_BOTTLE && _session.both() && _session.stretch(t) >= NEW_FEED
            && (_session.burping || side != _session.side)) {
            _starting = true;   // its bottle's amount, if it had one, is asked later, not over the feed beginning now
            end(false);         // a cluster: both breasts, a while apart, and she latches again: that one is done
            _starting = false;
        }
        if (_session.phase == PHASE_IDLE) {
            var latest = BurpLog.latest(1);
            if (latest[0].size() > 0 && latest[0][0] == BurpLog.count() - 1) {
                if (BurpStats.carries(latest[1][0], side, t, _plan.gap)) {
                    var entry = BurpLog.undo();
                    if (entry != null) {
                        // kept beside the feed: discarding what is begun now must not lose it
                        Storage.setValue(BurpLog.CARRIED, entry as Array<Application.Storage.ValueType>);
                        _session.reopen(entry, side, t);
                        BurpLog.summarize();
                        carried = true;
                    }
                }
            }
        }
        if (!carried) {
            _session.feed(side, t);
        }
        if (side == SIDE_BOTTLE && _session.milkGood == 0) {
            // most likely what the last bottle held: formula is good an hour from the first sip, breast milk two (CDC)
            _session.milkGood = BurpStats.goodFor(BurpStats.lastMilk(BurpLog.latest(10)[1]));
        }
        Storage.deleteValue(BurpStore.UPRIGHT);
        _undoUntil = 0;
        _note = carried ? CARRYING : "";
        _noteUntil = t + 6;
        // one, two or three short pulses: left, right, a bottle
        var pulses = [100, 100] as Array<Number>;
        for (var i = 0; i < side; i++) {
            pulses.addAll([0, 120, 100, 100] as Array<Number>);
        }
        felt(pulses);
        settle();
    }

    function burp() as Void {
        _session.burp(now());
        _note = "";
        felt([100, 400]);       // feeding stopped
        settle();
    }

    function pause() as Void {
        _session.pause(now());
        felt([100, 400]);
        settle();
    }

    // She was already feeding when the watch was told
    function earlier(minutes as Number) as Void {
        var latest = BurpLog.latest(1);
        var floor = (latest[1].size() > 0) ? latest[1][0][BurpSession.END] : 0;
        _session.earlier(minutes * 60, floor);
        settle();
    }

    // The feed is over: into the log, and for a bottle, how much she had.
    // `touched` is false when a break left alone ended it: no buzz then,
    // the baby may be asleep.
    function end(touched as Boolean) as Void {
        var t = now();
        var before = _session.save();
        var entry = _session.finish(t);
        if (entry == null) {
            return;
        }
        var n = BurpLog.add(entry);
        BurpLog.summarize();
        BurpStore.queue(n, t + BurpSender.SETTLE);
        _carriedBefore = Storage.getValue(BurpLog.CARRIED);   // put back if this is undone
        var upright = BurpSettings.minutes("Upright", 0) * 60;
        if (upright > 0 && entry[BurpSession.END] + upright > t) {
            Storage.setValue(BurpStore.UPRIGHT, entry[BurpSession.END] + upright);
        }
        Storage.deleteValue(BurpLog.CARRIED);
        _before = before;
        _saved = entry[BurpSession.LEFT] + entry[BurpSession.RIGHT] + entry[BurpSession.BOTTLE];
        _undoUntil = touched ? t + UNDO_FOR : 0;
        _note = "";
        if (touched) {
            felt([100, 100, 0, 100, 100, 400]);
        }
        settle();
        if (entry[BurpSession.BOTTLE] > 0) {
            if (touched || (_timer != null && !_starting)) {
                // on screen: asked now (a break that ran out under her eyes too)
                WatchUi.pushView(new BurpAmountView(n), new BurpAmountDelegate(n), WatchUi.SLIDE_UP);
            } else {
                Storage.setValue(ASK, n);   // asked when somebody next looks
            }
        }
    }

    // Ended by mistake: the feed is as it was, and the clock never stopped
    function undo() as Void {
        var before = _before;
        var gone = (before == null || now() >= _undoUntil) ? null : BurpLog.undo();
        if (before == null || gone == null) {
            return;
        }
        BurpStore.unqueue(BurpLog.count());
        Storage.deleteValue(BurpStore.UPRIGHT);
        var carried = _carriedBefore;
        if (carried instanceof Array) {
            // the feed this one carried on is again kept beside it, so a Discard now puts it back
            Storage.setValue(BurpLog.CARRIED, carried as Array<Application.Storage.ValueType>);
        }
        _session.load(before);
        if (gone[BurpSession.AMOUNT] > 0) {
            // a bottle's amount, what it held and whether some was left, given before the undo, are kept
            _session.amount = gone[BurpSession.AMOUNT];
            _session.milk = gone[BurpSession.MILK];
            _session.kept = gone[BurpSession.KEPT];
        }
        _before = null;
        _undoUntil = 0;
        BurpLog.summarize();
        settle();
    }

    // Started by mistake: nothing is logged, and a feed it was carrying
    // on goes back in the log as it was
    function discard() as Void {
        var t = now();
        var carried = Storage.getValue(BurpLog.CARRIED);
        _session.finish(t);
        if (carried instanceof Array && carried.size() == BurpLog.WIDTH) {
            BurpStore.queue(BurpLog.add(carried as Array<Number>), t);
            BurpLog.summarize();
        }
        Storage.deleteValue(BurpLog.CARRIED);
        settle();
    }

    // A notification's button: [what, the start of the feed it was about]
    // (a bare number from an older build). Acted on only when this screen
    // is on top, and only for that feed: "Done" on yesterday's
    // notification must not end today's feed.
    function act(asked as Object?) as Void {
        var what = ACT_OPEN;
        if (asked instanceof Array && asked.size() >= 2) {
            // for this feed: begun after the last saved one ended, and near
            // this one's start (moved by a swipe or "Began earlier" since
            // the notification was posted, its buttons still count)
            var latest = BurpLog.latest(1);
            var lastEnd = (latest[1].size() > 0) ? latest[1][0][BurpSession.END] : 0;
            var began = asked[1] as Number;
            if (_session.phase == PHASE_IDLE || began <= lastEnd || (began - _session.start).abs() > 30 * 60) {
                return;
            }
            what = asked[0] as Number;
        } else if (asked instanceof Number) {
            what = asked;
        }
        var top = WatchUi.getCurrentView()[0] as Object?;
        if (what == ACT_OPEN || top instanceof WatchUi.Menu2 || top instanceof WatchUi.Confirmation
            || top instanceof BurpAmountView || top instanceof BurpPumpView) {
            return;     // not under a menu or a question: its screen would be left on top of the wrong one
        }
        answer();
        if (what == ACT_STILL) {
            return;
        }
        if (what == ACT_BURP && _session.phase == PHASE_FEED) {
            burp();
        } else if (what == ACT_OTHER && _session.phase == PHASE_BREAK && _session.side != SIDE_BOTTLE) {
            start(_session.other());
        } else if (what == ACT_DONE && _session.phase != PHASE_IDLE) {
            end(true);
        }
    }

    // A touch at (x, y), `ms` its System.getTimer
    function tap(x as Number, y as Number, ms as Number) as Void {
        var shown = now() < _wordsUntil;   // were the buttons' words on screen when it was touched?
        words();
        if (ms - _changedAt < SETTLE_MS) {
            return;             // the screen has only just changed: a tap-tap must not do two things
        }
        if (_session.phase == PHASE_FEED) {
            // a double tap above the letters is a burp, a double tap on the
            // other letter a switch without one; a single tap, or two brushes
            // anywhere else, only says someone is there ("Still feeding?" answered)
            var fx = x.toFloat() / _w;
            var fy = y.toFloat() / _h;
            var where = (fy < TOP) ? -1 : ((fx < SPLIT - GUTTER) ? SIDE_LEFT : ((fx > SPLIT + GUTTER) ? SIDE_RIGHT : -2));
            if (fy > FOOT && _session.side == SIDE_BOTTLE) {
                where = SIDE_BOTTLE;    // the bottle's own place
            }
            if (where == _session.side && BurpSettings.minutes("PauseTap", 0) == 1) {
                pause();                // the setting: one tap on her own side pauses
                _changedAt = ms;
                return;
            }
            if (ms - _tapAt <= DOUBLE && where == _tapWhere) {
                _tapAt = -10000;
                if (where == -1) {
                    burp();
                    _changedAt = ms;
                } else if (where == _session.side) {
                    pause();            // her own side: a pause; a touch on it carries on
                    _changedAt = ms;
                } else if (where >= 0) {
                    start(where);       // from a bottle to the breast too: the letters always mean the breast
                    _changedAt = ms;
                }
            } else {
                _tapAt = ms;
                _tapWhere = where;
                answer();           // (the store is written only when there was a question)
                felt([25, 40]);     // a faint tick: heard, and nothing done
            }
            return;
        }
        if (shown && Lib.Cues.at(x, y, _w, _h) == Lib.Cues.TAP_BACK
            && (x - _w / 2) * (x - _w / 2) + (y - _h / 2) * (y - _h / 2) > (_w * 0.39) * (_w * 0.39)) {
            return;             // a touch on the word MENU, while it shows, does not start Right; the rest of the R does
        }
        if (touch(x.toFloat() / _w, y.toFloat() / _h)) {
            _changedAt = ms;
        }
    }

    // What a touch does between feeds or in a break; false when nothing
    private function touch(fx as Float, fy as Float) as Boolean {
        var s = _session;
        if (fy < TOP) {
            if (s.phase == PHASE_IDLE && now() < _undoUntil) {
                undo();
            } else {
                press();
            }
        } else if (fy > FOOT) {
            start(SIDE_BOTTLE);     // the foot is the bottle: a feed of one, a top-up, or back to it after its burp (Done is never a knuckle from Right)
        } else if ((fx - SPLIT).abs() < GUTTER) {
            press();
        } else {
            start(fx < SPLIT ? SIDE_LEFT : SIDE_RIGHT);
        }
        return true;
    }

    // ---- drawing ----

    private function px(frac as Float) as Number {
        return (_w * frac).toNumber();
    }

    // Small capitals tracked by TRACK, centred on x (or from x when `from`)
    // (each letter's width is measured once and kept, _capWidths: a
    // measure is 0.24 ms on the fēnix 8 and there were some forty a frame)
    private function caps(dc as Dc, x as Number, y as Number, which as Number, s as String, color as Number, from as Boolean) as Void {
        var chars = s.toCharArray();
        var font = _capFonts[which];
        var known = _capWidths[which];
        var track = _w * TRACK;
        var total = 0.0;
        var widths = [] as Array<Number>;
        for (var i = 0; i < chars.size(); i++) {
            var w = known[chars[i]];
            if (w == null) {
                w = dc.getTextWidthInPixels(chars[i].toString(), font);
                known[chars[i]] = w;
            }
            widths.add(w);
            total += w;
        }
        total += track * (chars.size() - 1);
        var cx = from ? x.toFloat() : x - total / 2;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < chars.size(); i++) {
            dc.drawText(cx, y, font, chars[i].toString(), Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            cx += widths[i] + track;
        }
    }

    private function capsWidth(dc as Dc, which as Number, s as String) as Number {
        return dc.getTextWidthInPixels(s, _capFonts[which]) + (_w * TRACK * (s.length() - 1)).toNumber();
    }

    // The small capitals' width as caps sets them, from the kept widths
    private function wide(dc as Dc, which as Number, s as String) as Number {
        var chars = s.toCharArray();
        var known = _capWidths[which];
        var total = _w * TRACK * (chars.size() - 1);
        for (var i = 0; i < chars.size(); i++) {
            var w = known[chars[i]];
            if (w == null) {
                w = dc.getTextWidthInPixels(chars[i].toString(), _capFonts[which]);
                known[chars[i]] = w;
            }
            total += w;
        }
        return total.toNumber();
    }

    // The label in the first of its sizes that fits its line, else in the
    // last, the size it had before: a label too long for the screen on the
    // fēnix 8 (CARRYING, the bottle's note, the other watch's with a long
    // name) runs past its line there as it always has, and on a smaller
    // screen by no more than it did before. Always in its own words.
    // `pad` is a pill's ends round it. Fitted when the label changes, from
    // the kept widths, so a label that is the same is not measured again.
    private function fitLabel(dc as Dc, label as String, pad as Number) as Void {
        if (label.equals(_fitFor) && pad == _fitPad) {
            return;
        }
        _fitFor = label;
        _fitPad = pad;
        for (var i = 0; i <= 2; i++) {
            _fitCap = CAP_LABEL + i * LEAST;
            if (wide(dc, _fitCap, label) + pad <= _labelRoom[i]) {
                return;
            }
        }
    }

    // The size in pixels the label's line draws `label` in (the tests)
    function labelSize(dc as Dc, label as String) as Number {
        fitLabel(dc, label, 0);
        return _capPx[_fitCap];
    }

    // The foot's word (BOTTLE, or the leftover's) in the first of its sizes
    // whose pill keeps inside the ring at the foot's line, else in the last,
    // the size it had before. A leftover's pill is wider than the foot has
    // room for on every watch (on the fēnix 8 its ends reach the rim, as
    // they always have): where the words grew, its line rises, no higher
    // than the touch line, until its letters at least are inside the ring.
    private function fitFoot(dc as Dc, word as String) as Void {
        if (word.equals(_footFor)) {
            return;
        }
        _footFor = word;
        _footY = _pillY;
        var dy = _pillY - _h / 2;
        var r = BurpRing.radius(dc) - BurpRing.pen(dc) / 2 - 1;
        for (var i = 0; i <= 2; i++) {
            _footCap = CAP_HAD + i * LEAST;
            var ph = pillHeight(_footCap);
            var ends = (capsWidth(dc, _footCap, word) + 2 * px(0.035) - ph) / 2;
            if (ends * ends + dy * dy <= (r - ph / 2) * (r - ph / 2)) {
                return;
            }
        }
        if (!_grown) {
            return;
        }
        var half = wide(dc, _footCap, word) / 2;
        var y = (r > half) ? _h / 2 + Math.sqrt((r * r - half * half).toFloat()).toNumber() - capHalf(_footCap) : 0;
        var top = px(FOOT) + pillHeight(_footCap) / 2 + 1;
        if (y < _footY) {
            _footY = (y > top) ? y : top;
        }
    }

    // An outlined pill round a word that can be touched
    private function pill(dc as Dc, y as Number, which as Number, s as String, color as Number) as Void {
        var w = capsWidth(dc, which, s) + 2 * px(0.035);
        var h = pillHeight(which);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(px(0.004) + 1);
        dc.drawRoundedRectangle(px(X) - w / 2, y - h / 2, w, h, h / 2);
        dc.setPenWidth(1);
    }

    // The timer: running m:ss, or a duration with its unit ("1 H 20", "19 MIN")
    private function hero(dc as Dc, parts as Array, color as Number) as Void {
        var y = px(HERO_Y);
        if (parts.size() == 1) {
            _heroRight = -1;    // measured by cue, if its word shows
            _heroOne = parts[0] as String;
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.drawText(px(X), y, _heroFont, parts[0] as String, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var gap = px(UNIT_GAP);
        // Bionic's "1" carries more side bearing than the other digits
        // (0.167 em on its right and 0.103 on its left, against 0.04), so
        // next to a unit it is pulled in by the difference: "1 H 20", not "1  H 20"
        var em = _w * HERO_EM;
        var widths = [] as Array<Number>;
        var total = 0;
        for (var i = 0; i < parts.size(); i++) {
            var s = parts[i] as String;
            var w = dc.getTextWidthInPixels(s, (i % 2 == 0) ? _heroFont : _unitFont);
            if (i % 2 == 0 && i + 1 < parts.size() && s.toCharArray()[s.length() - 1] == '1') {
                w -= (em * 0.127).toNumber();
            }
            if (i % 2 == 0 && i > 0 && s.toCharArray()[0] == '1') {
                w -= (em * 0.063).toNumber();
            }
            widths.add(w);
            total += w + ((i > 0) ? gap : 0);
        }
        // on one baseline: the digits centred on HERO_Y, the unit's foot on theirs
        var base = y + (Graphics.getFontAscent(_heroFont) - Graphics.getFontDescent(_heroFont)) / 2;   // where VCENTER puts the baseline
        var x = px(X) - total / 2;
        _heroRight = x + total;
        for (var i = 0; i < parts.size(); i++) {
            var s = parts[i] as String;
            var font = (i % 2 == 0) ? _heroFont : _unitFont;
            var pull = (i % 2 == 0 && i > 0 && s.toCharArray()[0] == '1') ? (em * 0.063).toNumber() : 0;
            dc.setColor((i % 2 == 0) ? color : _quiet, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x - pull, base - Graphics.getFontAscent(font), font, s, Graphics.TEXT_JUSTIFY_LEFT);
            x += widths[i] + gap;
        }
    }

    // "1 H 20", "48 MIN", "2 D": how long, as hero's parts
    private function span(seconds as Number) as Array {
        var minutes = (seconds < 0) ? 0 : seconds / 60;
        if (minutes < 60) {
            return [minutes.toString(), "MIN"];
        }
        if (minutes < 24 * 60) {
            return [(minutes / 60).toString(), "H", (minutes % 60).format("%02d")];
        }
        return [(minutes / (24 * 60)).toString(), "D"];
    }

    // A letter: filled, or outlined in `color` (the glyph drawn round its
    // own position, then black over the middle)
    private function letter(dc as Dc, ch as String, x as Number, color as Number, filled as Boolean, fill as Number) as Void {
        var top = px(LETTERS_BASE) - Graphics.getFontAscent(_letterFont);
        var centre = Graphics.TEXT_JUSTIFY_CENTER;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (!filled || fill != color) {
            var d = _stroke;
            var e = (d * 0.7).toNumber();
            dc.drawText(x - d, top, _letterFont, ch, centre);
            dc.drawText(x + d, top, _letterFont, ch, centre);
            dc.drawText(x, top - d, _letterFont, ch, centre);
            dc.drawText(x, top + d, _letterFont, ch, centre);
            dc.drawText(x - e, top - e, _letterFont, ch, centre);
            dc.drawText(x + e, top - e, _letterFont, ch, centre);
            dc.drawText(x - e, top + e, _letterFont, ch, centre);
            dc.drawText(x + e, top + e, _letterFont, ch, centre);
            dc.setColor(filled ? fill : Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        }
        dc.drawText(x, top, _letterFont, ch, centre);
    }

    function onUpdate(dc as Dc) as Void {
        var t = now();
        var s = _session;
        var on = (s.phase == PHASE_FEED) ? s.side : -1;
        var choice = picked();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        var centre = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        // the time of day: a status line
        dc.setColor(_quiet, Graphics.COLOR_TRANSPARENT);
        dc.drawText(px(X), px(CLOCK_Y), _clockFont, Lib.Fmt.clockAt(t), centre);

        // the label and the timer
        var label = "";
        var pilled = false;
        var labelInk = _quiet;
        var parts = [] as Array;
        var heroInk = _ink;
        if (s.phase == PHASE_IDLE) {
            var last = _last;
            if (t >= _undoUntil && _upright > t) {
                label = "UPRIGHT";
                parts = [BurpText.timer(_upright - t)];
            } else if (t < _undoUntil) {
                label = "SAVED · UNDO";
                labelInk = _ink;
                pilled = true;
                parts = span(_saved);
            } else if (last == null) {
                label = "NO FEEDS YET";
            } else if (last[6] == 1 && last[1] == 0) {
                var who = _who;
                label = ((who.length() > 0) ? who.toUpper() : "OTHER WATCH") + " IS FEEDING";
                parts = span(t - last[0]);
            } else {
                var who = _who;
                label = (last[6] == 1) ? "SINCE " + ((who.length() > 0) ? who.toUpper() : "THE OTHER WATCH") + " FED" : "SINCE FED";
                if (last[6] == 1 && last.size() >= 8 && last[7] > 0) {
                    // the other watch's bottle, and how much
                    label = "SINCE " + ((who.length() > 0) ? who.toUpper() : "OTHER WATCH") + " · "
                          + BurpStats.amount(last[7], _ounces).toUpper();
                }
                parts = span(t - last[0]);
            }
        } else if (s.phase == PHASE_FEED) {
            var before = s.feeding(t) - s.stretch(t);
            label = (before > 0) ? (s.feeding(t) / 60).toString() + " MIN IN ALL"
                                 : ((s.side == SIDE_BOTTLE) ? "BOTTLE" : BurpText.side(s.side).toUpper() + " SIDE");
            var target = (s.side <= SIDE_RIGHT) ? _plan.sideTime[s.side] : 0;
            if (target > 0) {
                // a time set for this side: down to zero, then on past it
                var left = target - s.on(s.side, t);
                parts = [(left >= 0) ? BurpText.timer(left) : "+" + BurpText.timer(-left)];
                if (before == 0) {
                    label = BurpText.side(s.side).toUpper() + " · " + (target / 60).toString() + " MIN";
                }
            } else {
                parts = [BurpText.timer(s.on(s.side, t))];
            }
        } else if (s.burping) {
            var left = s.burpLeft(t);
            label = (left > 0) ? "BURP" : "NO BURP IS FINE";
            labelInk = _amber;
            parts = [BurpText.timer((left > 0) ? left : s.stretch(t))];
            heroInk = (left > 0) ? _amber : _quiet;
        } else {
            // a pause: her side's own number held where it stopped, dimmed,
            // and how long the pause has been beside the word
            label = "PAUSED · " + BurpText.timer(s.stretch(t));
            var target = (s.side <= SIDE_RIGHT) ? _plan.sideTime[s.side] : 0;
            var left = target - s.fed[s.side];
            parts = [(target <= 0) ? BurpText.timer(s.fed[s.side]) : ((left >= 0) ? BurpText.timer(left) : "+" + BurpText.timer(-left))];
            heroInk = _quiet;
        }
        if (t < _noteUntil && _note.length() > 0) {
            label = _note;
            labelInk = _ink;
        }
        if (s.asking(t)) {
            label = "STILL FEEDING? TAP";     // until answered: left alone it ends the feed where it was asked
            labelInk = _ink;
        }
        fitLabel(dc, label, pilled ? 2 * px(0.035) : 0);
        if (pilled) {
            pill(dc, px(LABEL_Y), _fitCap, label, _dim);
        }
        caps(dc, px(X), px(LABEL_Y), _fitCap, label, labelInk, false);
        _heroRight = 0;
        if (parts.size() > 0) {
            hero(dc, parts, heroInk);
        }

        // her two sides
        var xs = [px(LEFT_X), px(RIGHT_X)] as Array<Number>;
        for (var k = SIDE_LEFT; k <= SIDE_RIGHT; k++) {
            var feeding = on == k;
            var paused = s.phase == PHASE_BREAK && !s.burping && s.side == k;
            var next = choice == k;
            var ink = (feeding || next) ? _milk : _dim;
            letter(dc, (k == SIDE_LEFT) ? "L" : "R", xs[k], ink, feeding || paused, paused ? _dim : ink);
            var over = "";
            if (next) {
                over = "NEXT";
            } else if (!feeding && s.phase != PHASE_IDLE && s.fed[k] > 0) {
                over = ((s.fed[k] + 30) / 60).toString() + " MIN";
            }
            if (over.length() > 0) {
                caps(dc, px(HAD_X[k] as Float), px(HAD_Y), CAP_HAD, over, next ? _milk : _quiet, true);
            }
        }

        // the bottle, at the foot
        if (on == SIDE_BOTTLE) {
            var y0 = FOOT + 0.01;
            var half = px(Math.sqrt(0.25 - (y0 - 0.5) * (y0 - 0.5)).toFloat() - 0.03);
            dc.setColor(_milk, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(_w / 2 - half, px(y0), 2 * half, _h, px(0.04));
            caps(dc, _w / 2, _barY, _barCap, "BOTTLE", Graphics.COLOR_BLACK, false);
            BurpRing.clear(dc);     // the bar ends short of the ring, which is drawn after it
        } else if (s.phase != PHASE_FEED) {
            var word = "BOTTLE";
            var last = _last;
            if (s.phase == PHASE_IDLE && last != null && last[4] > t) {
                word = "LEFTOVER " + ((last[4] - t) / 60).toString() + " MIN";   // what is left in the last bottle, and for how long
            }
            var ink = (choice == SIDE_BOTTLE) ? _milk : _dim;
            fitFoot(dc, word);
            pill(dc, _footY, _footCap, word, ink);
            caps(dc, px(X), _footY, _footCap, word, (choice == SIDE_BOTTLE) ? _milk : _quiet, false);
        }

        ring(dc, t);

        // what the buttons do now
        var word = (s.phase == PHASE_FEED) ? "BURP" : ((choice == DONE) ? "DONE" : ((choice >= 0) ? BurpText.side(choice).toUpper() : ""));
        cue(dc, Lib.Cues.START, word, _ink);
        cue(dc, Lib.Cues.BACK, "MENU", _quiet);
    }

    // The ring round the edge (BurpRing), clockwise from twelve: a side's
    // set time draining (all amber once it is past); a side or a bottle
    // counting up a sweep, since there is no end to fill towards; a burp
    // draining in amber; a pause draining towards the 15 minutes that end
    // the feed; between feeds the upright time draining, then, with a feed
    // reminder set, the time since the last feed filling towards it (all
    // amber once it is due). Nothing otherwise.
    private function ring(dc as Dc, t as Number) as Void {
        var s = _session;
        var f = -1.0f;
        var ink = _milk;
        if (s.phase == PHASE_FEED) {
            var target = (s.side <= SIDE_RIGHT) ? _plan.sideTime[s.side] : 0;
            var had = s.on(s.side, t);
            if (target <= 0) {
                BurpRing.sweep(dc, had, _milk, _dim);
                return;
            }
            f = (had <= target) ? (target - had).toFloat() / target : 1.0f;
            ink = (had <= target) ? _milk : _amber;
        } else if (s.phase == PHASE_BREAK) {
            if (s.burping) {
                var left = s.burpLeft(t);
                f = (left > 0 && _plan.burpTry > 0) ? left.toFloat() / _plan.burpTry : 0.0f;
                ink = _amber;
            } else if (_plan.gap > 0) {
                f = 1.0f - s.stretch(t).toFloat() / _plan.gap;
                ink = _quiet;
            }
        } else if (t >= _undoUntil) {
            var last = _last;
            if (_upright > t && _uprightAll > 0) {
                f = (_upright - t).toFloat() / _uprightAll;
            } else if (_feedEvery > 0 && last != null && !(last[6] == 1 && last[1] == 0)) {
                // (not while the other watch is feeding her: nothing is due)
                var gone = t - last[0];
                f = (gone < _feedEvery) ? gone.toFloat() / _feedEvery : 1.0f;
                ink = (gone < _feedEvery) ? _milk : _amber;
            }
        }
        if (f >= 0.0f) {
            BurpRing.arc(dc, f, ink, _dim);
        }
    }

    // What a button does: its arc on the ring's band (at Lib.Cues'
    // bearing), always, and for WORDS_FOR seconds the word, set as the
    // preview sets it (its right edge 0.02 short of the point at r 0.455
    // on the button's bearing), edged in black since the centred letters
    // reach under it; the top one's in the first of its sizes that keeps
    // clear of the timer (cueFit), the bottom one's grown (the ring is its
    // room)
    private function cue(dc as Dc, angle as Number, word as String, arc as Number) as Void {
        BurpRing.button(dc, angle, Lib.Cues.SPAN, arc);
        if (now() >= _wordsUntil || word.length() == 0) {
            return;
        }
        var a = Math.toRadians(angle);
        var x = _w / 2 + (_w * 0.455 * Math.sin(a)).toNumber() - px(0.02);
        var right = 0;
        if (angle == Lib.Cues.START && _cueFonts.size() > 1) {
            right = _heroRight;
            if (right < 0) {
                right = px(X) + dc.getTextWidthInPixels(_heroOne, _heroFont) / 2;
            }
        }
        BurpRing.word(dc, x, _h / 2 - (_h * 0.455 * Math.cos(a)).toNumber(), cueFit(dc, _cueFonts, word, x, right), word, _cue);
    }
}

class BurpDelegate extends WatchUi.BehaviorDelegate {

    private var _view as BurpView;

    function initialize(view as BurpView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onNextPage() as Boolean {
        _view.move(1);
        return true;
    }

    function onPreviousPage() as Boolean {
        _view.move(-1);
        return true;
    }

    // The behaviours are offered first, and one that returns false is then
    // delivered raw, as onKey for a button or onTap for a touch: so
    // onSelect declines, and a touch is not taken for START
    function onSelect() as Boolean {
        return false;
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        var key = evt.getKey();
        if (key == WatchUi.KEY_ENTER || key == WatchUi.KEY_START) {
            if (!_view.settling()) {
                _view.press();
            }
            return true;
        }
        return false;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        var c = evt.getCoordinates();
        _view.tap(c[0], c[1], System.getTimer());
        return true;
    }

    // BACK never throws a feed away: between feeds it opens Burp's menu
    // (the settings live there, and a two-button watch has no menu button:
    // the owner could not find it on the Venu 4, 2026-11-30), and BACK
    // again from that menu leaves the app; during a feed it opens the
    // feed's menu
    function onBack() as Boolean {
        _view.answer();
        if (_view.session().phase == PHASE_IDLE) {
            BurpMenus.main(_view);
        } else {
            BurpMenus.feed(_view);
        }
        return true;
    }

    // MENU, or a hold on the screen where the watch has no such button
    function onMenu() as Boolean {
        _view.answer();
        if (_view.session().phase == PHASE_IDLE) {
            BurpMenus.main(_view);
        } else {
            BurpMenus.feed(_view);
        }
        return true;
    }
}
