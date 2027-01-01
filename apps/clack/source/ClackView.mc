import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Timer;
import Toybox.WatchUi;

// Clack: a split-flap clock with no case. Four leaves, one per digit, dark
// plastic split by the slot with the pivot pins at its ends, the digits as
// large as the circle allows. The original view sets the leaves across the
// middle; the zoomed-in view runs them off the screen top and bottom so the
// bezel cuts them, the numbers whole, in League Gothic, Antonio Bold, Bebas
// Neue (bitmap fonts made from the TTFs) or Roboto. After sunset an amber
// lamp from the upper left lights the hour leaves and leaves the minutes in
// shadow.
//
// The colours: the leaves' plastic and the digits' ink, a few of each as a
// split-flap display comes (Choices, from the settings generator); the
// plastics other than black are shaded as the black is, and warmed by the
// lamp after sunset. The looks (Lib.Look, a hold on the face): your leaves;
// high visibility, the hours' digits in the fluorescent colour and the
// minutes' white, the lamp off; low light, the lamp on all day; a new
// plastic and ink each day (Choices.PERSONAS). The look's name stands in for
// the date for a moment after a hold.
//
// The roll: awake, the face draws at twenty frames a second while a leaf
// moves or is about to (a timer, started only once the watch has shown it is
// in high power mode: onExitSleep, or the system's own once-a-second updates;
// Timer.start in low power mode kills a face; stopped when the leaves are
// still, the system's updates drawing the face each second until the next
// minute nears) and the leaves flip as the mechanism does (Roll, Drops): the push off
// the stop, the fall, the bounce; the next leaf in view behind the falling
// flap from the moment it lifts, the flap's back bringing the new lower half
// down. The flips keep the clock's time, not the frame count, so a slow frame
// skips motion rather than stretching it. A wake rolls every missed minute up
// to four. Standby cannot animate:
// the digits as edges (the hour leaves' upper flaps filled in the original
// view and in zoomed Roboto, eroded), the hinge across the face, shifted
// each minute (Lib.Aod), under ten percent lit (designs/preview_clack.py).
//
// Midnight, the New Year (NewYear): on 31
// December the date line counts down to midnight while the leaves keep the
// time; at midnight, or on the first wake in the first hour of 1 January,
// the leaves roll to the new year's digits for about a minute and back to
// the time, by the same steps as any minute. Every other day is untouched.
class ClackView extends WatchUi.WatchFace {

    // The palettes (designs/preview_clack.py DAY and NIGHT)
    enum Pal { TOP, MID, SHADE, BOT, EDGE, PIN, PIN_HL, STACK, INK, INK_LIT, DATE }
    private const DAY = [0x2C2C2C, 0x1A1A1A, 0x0E0E0E, 0x202020, 0x4E4E4E, 0x3C3C3C, 0x787878, 0x282828, 0xE8E8E8, 0xE8E8E8, 0xAAAAAA]
                        as Array<Number>;
    private const NIGHT = [0x1A0F07, 0x0E0804, 0x060302, 0x120A05, 0x78461C, 0x3C240E, 0xAA6E32, 0x2C1A0A, 0x966030, 0xFFDAA0, 0xD69654]
                          as Array<Number>;
    private const LIT = 0x5C3412;                // the lamp's tint on the plastic
    private const LIT_SHARE = 0.44;              // how far the plastic goes toward it under the lamp at full
    private const SPILL = 0xFF963C;              // the lamp's pool on the black
    private const SPILL_SHARE = 0.17;
    private const SPILL_RINGS = 20;
    private const AOD_DAY = 0x808080;
    private const AOD_NIGHT = 0x966836;
    private const AOD_STEP = 4;                  // Lib.Aod.offset's step on 454
    private const AOD_INK = 0.55;                // standby's digits: an ink at this (AOD_DAY of the white)
    private const AOD_BRIGHT = 0.7;              // and a fluorescent colour at this
    // A plastic's shades for TOP..STACK, of its own (the black's: DAY), and
    // how far toward NIGHT's the lamp takes them after sunset
    private const SHADES = [1.0, 0.59, 0.32, 0.73, 1.77, 1.36, 2.73, 0.91] as Array<Float>;
    private const LAMP_PLASTIC = 0.6;
    private const INK_SHADOW = 0.59;             // after sunset an ink in shadow, of its lit (NIGHT's INK of INK_LIT)
    private const DATE_DAY = 0.73;               // the captions, of the ink (DAY's DATE of INK)
    private const DATE_NIGHT = 0.84;
    private const DARK_DAY = 0.35;               // the falling flap's darkening, turned from the lamp
    private const DARK_NIGHT = 0.6;
    private const EM_HEIGHT = 1.173;             // Roboto Condensed's height per em (Lib.Ink.HEIGHT)
    // The original view's digit face: Roboto Condensed Bold, or where a watch lacks it (the Venu 3)
    // the nearest it has, set when the fonts are made
    private var _face as Number = Lib.Ink.CONDENSED_BOLD;
    private const TRACK = 0.10;                  // the captions' letter spacing, of their em
    private const LINE = 1.3;                    // a two-line caption's line step, of its em (Midnight)
    private const PERIOD = 1000 / Roll.FPS;      // ms between frames
    private const MOST_FRAMES = 4;               // frames one drawn frame may move the flips: a stall skips, never stretches
    private const QUICK = 1500;                  // ms: an update this soon after the last is the system's once-a-second one
    private const QUICK_RUN = 2;                 // quick gaps in a row that prove high power mode
    private const ASLEEP_GAP = 5000;             // ms without an update: low power mode, when nothing has said otherwise
    // s before the minute the frames start again when the leaves are still:
    // the minute's push starts Roll.CREEP_HI at most before it, the system's
    // own updates come a second apart, and the second's fraction (toBoundary)
    // needs a second of frames to be found, so the push begins from frames
    // as it does when they never stopped
    private const LEAD = 5.0;

    // Settings
    private var _style as Number = 1;
    private var _date as Boolean = true;
    private var _look as Number = -1;            // none yet: the first reloadSettings sets the colours
    private var _leaf as Number = 0;             // the plastic, its place in Choices.LEAVES
    private var _digit as Number = 0;            // the ink, in Choices.DIGITS
    private var _day as Number = 0;              // the daily look's day
    private var _pal as Array<Number> = DAY;     // the colours drawn: DAY or NIGHT, or the chosen plastic and ink
    private var _hourInk as Number = 0xE8E8E8;   // the hour leaves' digits by day (high visibility: fluorescent)
    private var _aod as Number = AOD_DAY;        // standby's hour digits
    private var _titled as Boolean = false;      // the look's name standing in for the date

    // The layout for this device and style (Layout.table)
    private var _w as Number = 454;
    private var _h as Number = 454;
    private var _t as Array<Number> = Layout.W454[1];
    private var _leafW as Number = 97;
    private var _leafH as Number = 479;
    private var _y0 as Number = -13;
    private var _hinge as Number = 227;
    private var _x as Array<Number> = [21, 123, 233, 336] as Array<Number>;
    private var _cx as Array<Number> = [69, 172, 282, 385] as Array<Number>;
    private var _zoomed as Boolean = true;
    private var _lamp as Array<Float> = [0.3, 0.2, 0.08, 0.01] as Array<Float>;
    // The stacks' edges on the screen, per leaf, as [x0, y, x1] triples
    // (none in the zoomed view, where they fall off the screen)
    private var _stackLines as Array<Array<Number>> = [[], [], [], []] as Array<Array<Number>>;
    private var _stacks as Boolean = false;
    private var _tint as Boolean = false;        // drawBitmap2 (its tint darkens the falling flap)
    private var _scaled as Boolean = false;      // drawScaledBitmap (not on the Forerunner 165, 165 Music, 70)
    private var _xf as Graphics.AffineTransform? = null;   // the flap's foreshortening, one object reused

    // Fonts
    private var _digitFont as FontType = Graphics.FONT_NUMBER_HOT;
    private var _bitmapDigits as Boolean = false;
    private var _standbyFont as FontType? = null;
    // The captions are words, sized for the wrist (Lib.Fmt.wordFont): the
    // table's em as laid out (Layout SMALL, Roboto Condensed's height per em
    // over it), grown on a smaller screen and for a larger text size, to no
    // more than SMALL_MOST of the screen; each caption fitted to its room
    // (on a leaf, by the rim) when its text changes, the fēnix 8's pixels
    // (wordFloor) where the grown one runs over. The fēnix 8 is as it was.
    private const SMALL_MOST = 0.075;            // the captions' line: well clear of the digits and the leaves' foot
    private const LEAF_ROOM = 0.88;              // a caption on a lower flap keeps to this much of the leaf's width
    private const RIM_PAD = 0.015;               // and one by the rim this far (of the width) from it
    enum Caption { CAP_DATE, CAP_FLAG, CAP_TITLE, CAP_COUNT }    // the count: Midnight's date line on the 31st
    private const PLAIN = 2;                     // the captions' size as laid out, for a count too wide for the floor (smallFont)
    private var _plain as FontType? = null;
    private var _smalls as Array<FontType> = [Graphics.FONT_XTINY, Graphics.FONT_XTINY] as Array<FontType>;   // grown, then the floor
    private var _tracks as Array<Float> = [2.0, 2.0] as Array<Float>;     // their letter spacing, px
    private var _rooms as Array<Number> = [0, 0, 0, 0] as Array<Number>;     // each caption's room (Caption), px
    private var _fitText as Array<String?> = [null, null, null, null] as Array<String?>;   // the text each was last fitted to
    private var _fit as Array<Number> = [0, 0, 0, 0] as Array<Number>;       // and the font it got: 0 grown, 1 the floor
    private var _em as Float = 0.0;              // Roboto's em, when the digits are the vector font
    private var _laidOut as Boolean = false;

    // Awake or in low power mode: told by onExitSleep and onEnterSleep; until
    // the first of those, inferred from the updates' cadence (every second
    // awake, every minute asleep)
    private var _awake as Boolean = true;
    private var _powerKnown as Boolean = false;
    private var _burnIn as Boolean = false;
    private var _proven as Boolean = false;      // high power mode shown (a wake, or the cadence): the timer may start
    // When the face last woke, until the readings of the minute are taken
    // again past Lib.Device.WAKE: the wake's first frames draw with the
    // watch's settings as last asked, and one after asks afresh
    private var _wokeAt as Number? = null;
    private var _ask as Boolean = false;         // the minute's format was taken from the settings as last asked (format)

    // The once-a-minute state
    private var _minute as Number = -1;
    private var _is24 as Boolean = true;
    private var _dusk as Boolean = false;        // after sunset
    private var _night as Boolean = false;       // the lamp on: after sunset, or all day in low light
    private var _dateText as String = "";

    // The leaves: the digit each shows, its halves as bitmaps, the flip in progress
    private var _leaves as Array<String> = ["2", "1", "0", "5"] as Array<String>;
    private var _top as Array<BufferedBitmap?> = [null, null, null, null] as Array<BufferedBitmap?>;
    private var _bot as Array<BufferedBitmap?> = [null, null, null, null] as Array<BufferedBitmap?>;
    private var _flips as Array<Roll.Flip?> = [null, null, null, null] as Array<Roll.Flip?>;
    private var _nextTop as Array<BufferedBitmap?> = [null, null, null, null] as Array<BufferedBitmap?>;
    private var _nextBot as Array<BufferedBitmap?> = [null, null, null, null] as Array<BufferedBitmap?>;
    // The halves are held, not only their references: the pool purges a
    // bitmap nothing holds, and get() then makes a blank one
    private var _dirty as Boolean = true;        // the bitmaps need remaking (style, lamp or format changed)
    private var _made as Number = 8;             // the halves made since, in order, upper then lower, leaf by leaf (makeLeaves)
    private var _flat as Boolean = true;         // the next frame draws the leaves flat, none made yet: a start's first lights at once
    private var _spill as BufferedBitmap? = null; // the lamp's pool on the black, drawn once
    private var _pouring as BufferedBitmap? = null; // the lamp's pool while its rings go in, a few a frame
    private var _rings as Number = 0;            // the rings in it so far
    private const RINGS_A_FRAME = 5;
    private const DEPTH = 16;                    // bits a pixel in the graphics pool: the fenix 8's own
    private const BAND = 8;                      // rows a band of a half's gradient covers (half)
    private const NEXT_BOT_AT = 2;               // frames into a push when the next lower half is built (advance)

    // The schedule: the minute the leaves show or roll toward, the missed
    // minutes still to roll, the next minute's push once drawn, frames of
    // rest between catch-up steps
    private var _shownMinute as Number = -1;
    private var _queue as Array<Number> = [] as Array<Number>;
    private var _creep as Float = 0.0;
    private var _armed as Number = -1;
    private var _hold as Number = 0;
    private var _timer as Timer.Timer? = null;
    private var _running as Boolean = false;
    private var _still as Boolean = false;       // the tests: no timer, no frames from onUpdate
    private var _gradual as Boolean = true;      // the leaves and the lamp's pool made over frames (the tests: at once)
    private var _lastSec as Number = -1;
    private var _secStart as Number = 0;
    // The frames' clock: the last frame's time and the milliseconds not yet
    // turned into frames; the updates' cadence (quick ones in a row prove
    // high power mode)
    private var _lastFrame as Number = 0;
    private var _carry as Number = 0;
    private var _lastUpdate as Number = 0;
    private var _quick as Number = 0;
    private var _noSpill as Boolean = false;     // the pool had no room for the lamp's pool

    // How quickly the face lights: its part is making
    // the leaves' halves and the lamp's pool
    private var _timing as Lib.Timing.Log;

    // Midnight (NewYear): on the 30th, 31st and
    // 1st, today's date, from the watch's clock or a fixed moment (a sample
    // build, the tests); the new year on the leaves until the last minute it
    // holds (-1 when it is not on them), and the last year rolled, kept so a
    // restarted face does not roll it again; the date of the minute the
    // leaves roll to, and the caption each leaf's latest lower half carries,
    // so a changed date line flips its leaf (captionDue)
    private const YEAR_KEY = "Year";
    private var _fixed as Time.Moment? = null;
    private var _year as Number = 0;
    private var _month as Number = 0;
    private var _monthDay as Number = 0;
    private var _season as Boolean = false;
    private var _eve as Boolean = false;
    private var _yearLast as Number = -1;
    private var _yearDigits as Array<String> = ["", "", "", ""] as Array<String>;
    private var _yearDone as Number = 0;
    private var _atMinute as Number = -1;
    private var _atEve as Boolean = false;
    private var _atYear as Number = 0;
    private var _atText as String = "";
    private var _caps as Array<String?> = [null, null, null, null] as Array<String?>;

    function initialize() {
        WatchFace.initialize();
        _timing = new Lib.Timing.Log("Clack");
        _burnIn = Lib.Aod.required();
        _fixed = fixedMoment();
        reloadSettings();
    }

    // ------------------------------------------------------------ settings

    function reloadSettings() as Void {
        var s = ClackSettings.read();
        var style = s[0];
        var date = ClackSettings.date();
        var changed = style != _style || date != _date;
        _style = style;
        _date = date;
        var look = Lib.Look.mode();
        var c = [s[1], s[2]] as [Number, Number];
        _day = Lib.Look.today();
        if (look == Lib.Look.DAILY) {
            c = Choices.PERSONAS[Lib.Look.dayOf(_day, Choices.PERSONAS.size())];
        } else if (look != Lib.Look.YOURS) {
            c = [0, 0] as [Number, Number];
        }
        if (look != _look || c[0] != _leaf || c[1] != _digit) {
            _look = look;
            _leaf = c[0];
            _digit = c[1];
            lamp();
            _dirty = true;
        }
        if (changed && _laidOut) {
            relayout();
        }
    }

    // The lamp, by the sun and the look, and the colours under it
    private function lamp() as Void {
        _night = (_look == Lib.Look.LOW) || (_dusk && !Lib.Look.bright(_look));
        var pal = (_night ? NIGHT : DAY).slice(0, null);
        if (_leaf > 0) {
            var plastic = (Choices.LEAVES[_leaf] >> 1) & 0x7F7F7F;     // the editor shows it at twice its shade
            for (var k = TOP; k <= STACK; k++) {
                var c = scale(plastic, SHADES[k]);
                pal[k] = _night ? mix(c, NIGHT[k], LAMP_PLASTIC) : c;
            }
        }
        var bright = Lib.Look.bright(_look);
        if (bright) {
            pal[INK] = 0xFFFFFF;
            pal[INK_LIT] = 0xFFFFFF;
            pal[DATE] = Lib.Look.blaze(_look);
        } else if (_digit > 0) {
            var ink = Choices.DIGITS[_digit];
            if (_night) {
                var lit = mix(ink, NIGHT[INK_LIT], 0.5);
                pal[INK_LIT] = lit;
                pal[INK] = scale(lit, INK_SHADOW);
                pal[DATE] = scale(lit, DATE_NIGHT);
            } else {
                pal[INK] = ink;
                pal[INK_LIT] = ink;
                pal[DATE] = scale(ink, DATE_DAY);
            }
        }
        _pal = pal;
        _hourInk = bright ? Lib.Look.blaze(_look) : pal[INK];
        _aod = bright ? scale(Lib.Look.blaze(_look), AOD_BRIGHT)
                      : ((_digit > 0) ? scale(_night ? pal[INK_LIT] : pal[INK], AOD_INK) : (_night ? AOD_NIGHT : AOD_DAY));
    }

    // A leaf's digit colour: under the lamp by how much of it reaches the
    // leaf, else the hours' or the minutes' ink
    private function inkOf(i as Number, f as Float) as Number {
        if (_night) {
            return mix(_pal[INK], _pal[INK_LIT], f);
        }
        return (i < 2) ? _hourInk : _pal[INK];
    }

    // ------------------------------------------------------------ layout

    function onLayout(dc as Dc) as Void {
        _w = dc.getWidth();
        _h = dc.getHeight();
        _tint = dc has :drawBitmap2;
        _scaled = dc has :drawScaledBitmap;
        relayout();
        _laidOut = true;
    }

    private function relayout() as Void {
        var t = Layout.table(_w, _style);
        _t = t;
        _leafW = t[Layout.LEAF_W];
        _leafH = t[Layout.LEAF_H];
        _y0 = t[Layout.Y0];
        _hinge = t[Layout.HINGE];
        _x = [t[Layout.X0], t[Layout.X1], t[Layout.X2], t[Layout.X3]] as Array<Number>;
        _cx = [t[Layout.CX0], t[Layout.CX1], t[Layout.CX2], t[Layout.CX3]] as Array<Number>;
        _zoomed = t[Layout.ZOOMED] == 1;
        _lamp = Layout.lamp(_w, _zoomed);
        _stackLines = stackLines();
        _stacks = _stackLines[0].size() > 0;
        makeFonts();
        _dirty = true;
        dropLeaves();
    }

    // The halves made for another layout: the leaves flat until remade
    private function dropLeaves() as Void {
        _top = [null, null, null, null] as Array<BufferedBitmap?>;
        _bot = [null, null, null, null] as Array<BufferedBitmap?>;
        _nextTop = [null, null, null, null] as Array<BufferedBitmap?>;
        _nextBot = [null, null, null, null] as Array<BufferedBitmap?>;
        _flat = true;
    }

    // The leaves yet to fall and the fallen ones: their edges above and
    // below each leaf, those on the screen (off it in the zoomed view),
    // worked out once so a frame only draws them
    private function stackLines() as Array<Array<Number>> {
        var step = _t[Layout.STEP];
        var inset = _w * 4 / 1000;
        var r = _t[Layout.CORNER];
        var all = [] as Array<Array<Number>>;
        for (var i = 0; i < 4; i++) {
            var lines = [] as Array<Number>;
            for (var k = 1; k <= 3; k++) {
                var x0 = _x[i] + inset * k + r * 2 / 5;
                var x1 = _x[i] + _leafW - inset * k - r * 2 / 5;
                var below = _y0 + _leafH + step * k;
                if (below < _h) {
                    lines.addAll([x0, below, x1] as Array<Number>);
                }
                var above = _y0 - step * k;
                if (k <= 2 && above >= 0) {
                    lines.addAll([x0, above, x1] as Array<Number>);
                }
            }
            all.add(lines);
        }
        return all;
    }

    private function makeFonts() as Void {
        var t = _t;
        var font = t[Layout.FONT];
        if (font == Layout.ROBOTO) {
            _face = Lib.Ink.resolve(Lib.Ink.CONDENSED_BOLD);
            _em = Lib.Ink.em(_face, t[Layout.DIGIT].toFloat());
            _digitFont = Lib.Ink.font(_face, _em, Graphics.FONT_NUMBER_HOT);
            _bitmapDigits = false;
        } else {
            _bitmapDigits = true;
            if (font == Layout.LEAGUE) {
                _digitFont = WatchUi.loadResource(Rez.Fonts.LeagueDigits) as FontResource;
            } else if (font == Layout.ANTONIO) {
                _digitFont = WatchUi.loadResource(Rez.Fonts.AntonioDigits) as FontResource;
            } else {
                _digitFont = WatchUi.loadResource(Rez.Fonts.BebasDigits) as FontResource;
            }
        }
        _standbyFont = null;
        if (_zoomed) {
            if (font == Layout.LEAGUE) {
                _standbyFont = WatchUi.loadResource(Rez.Fonts.LeagueStandby) as FontResource;
            } else if (font == Layout.ANTONIO) {
                _standbyFont = WatchUi.loadResource(Rez.Fonts.AntonioStandby) as FontResource;
            } else if (font == Layout.BEBAS) {
                _standbyFont = WatchUi.loadResource(Rez.Fonts.BebasStandby) as FontResource;
            } else {
                _standbyFont = WatchUi.loadResource(Rez.Fonts.RobotozoomStandby) as FontResource;
            }
        }
        captionFonts(t);
    }

    // The captions' fonts, their letter spacing and each caption's room for
    // this layout: the grown font (Lib.Fmt.wordFont, the table's size on the
    // fēnix 8) and its floor, the fēnix 8's pixels, made apart only where the
    // two differ (a smaller screen, a larger text size)
    private function captionFonts(t as Array<Number>) as Void {
        var frac = t[Layout.SMALL] * EM_HEIGHT / _h;
        var g = Lib.Size.grow(_h);
        var word = Lib.Fmt.wordFont("RobotoCondensedRegular", _h, frac, SMALL_MOST, Graphics.FONT_XTINY);
        var floor = (g > 1.0) ? Lib.Fmt.wordFloor("RobotoCondensedRegular", _h, frac, SMALL_MOST, Graphics.FONT_XTINY) : word;
        _smalls = [word, floor] as Array<FontType>;
        // the letter spacing grows with the letters (on the fēnix 8, the table's own)
        var grown = (frac * g > SMALL_MOST) ? SMALL_MOST / frac : g;
        var least = (_h < 454) ? 454.0 / _h : 1.0;
        var track = t[Layout.SMALL] * TRACK;
        _tracks = [track * grown, track * ((least < grown) ? least : grown)] as Array<Float>;
        // the rooms: on a lower flap (zoomed), the leaf; under the leaves
        // (original), the rim's at the line's foot, the edge nearer it; the
        // look's name across the face, the rim's
        var foot = t[Layout.CAPTION_Y] + Lib.Size.wordSize(_h, frac, SMALL_MOST, g) / 2;
        var across = Lib.Size.chord(_w, _h, foot, RIM_PAD);
        if (_zoomed) {
            var leaf = (_leafW * LEAF_ROOM).toNumber();
            _rooms = [leaf, leaf, across, leaf] as Array<Number>;
        } else {
            _rooms = [byRim((_cx[2] + _cx[3]) / 2, across / 2), byRim((_cx[0] + _cx[1]) / 2, across / 2), across,
                      (_w + across) / 2 - _cx[1]] as Array<Number>;
        }
        _fitText = [null, null, null, null] as Array<String?>;
        _plain = null;
    }

    // The room for a line centred on x between the rim's two sides, `half`
    // either side of the middle
    private function byRim(x as Number, half as Number) as Number {
        var right = _w / 2 + half - x;
        var left = x - (_w / 2 - half);
        var room = 2 * ((right < left) ? right : left);
        return (room > 0) ? room : 0;
    }

    // ------------------------------------------------------------ state

    // The once-a-minute readings: the format, the lamp, the date
    function refresh() as Void {
        var clock = System.getClockTime();
        if (clock.min == _minute) {
            return;
        }
        _minute = clock.min;
        var is24 = format();
        var next = Lib.Sun.next(Lib.Sun.today());
        var night = next != null && next[0];
        if (is24 != _is24 || night != _dusk) {
            _is24 = is24;
            _dusk = night;
            _dirty = true;
        }
        dated();
        sample();
        lamp();
        if (_look == Lib.Look.DAILY && Lib.Look.today() != _day) {
            reloadSettings();                      // the next day's plastic and ink
        }
    }

    // The date line: the date, or on the 31st the count to midnight. Only a
    // 30th, 31st or 1st asks for the month and the year (NewYear.season)
    private function dated() as Void {
        var now = clockNow();
        var info = Gregorian.info(now, Time.FORMAT_MEDIUM);
        var date = (info.day_of_week + " " + info.day).toUpper();
        var before = _season;
        _season = false;
        _eve = false;
        if (info.day >= 30 || info.day == 1) {
            var today = Gregorian.info(now, Time.FORMAT_SHORT);
            _year = today.year;
            _month = today.month as Number;
            _monthDay = today.day;
            _season = NewYear.season(_month, _monthDay);
            _eve = NewYear.eve(_month, _monthDay);
        }
        _atMinute = -1;
        if (!_season) {
            _yearLast = -1;
        } else if (!before) {
            var done = Application.Storage.getValue(YEAR_KEY);
            _yearDone = (done instanceof Number) ? done : 0;
        }
        if (_eve) {
            date = NewYear.caption(nowMinute(), _year + 1);
        }
        if (!date.equals(_dateText)) {
            _dateText = date;
            if (!_season || !before) {
                _dirty = true;                     // it is on a leaf that may not turn for ten minutes yet
            }                                      // (in the new year's days its leaf turns to bring it: captionDue)
        }
    }

    // The 12 or 24 hours from the watch's settings. While the frames run (the
    // minute's push starts as it turns) the settings as last asked: an ask is
    // 27 ms on the fēnix 8, most of a frame of the push; they are asked
    // afresh in the first frame after with the leaves still (onUpdate)
    private function format() as Boolean {
        _ask = _running;
        return (_running ? Lib.Device.last() : Lib.Device.settings()).is24Hour;
    }

    // The moment now: the watch's clock, or the fixed one of a sample build
    // or a test
    private function clockNow() as Time.Moment {
        var f = _fixed;
        return (f != null) ? f : Time.now();
    }

    // A moment at a local date and time (Gregorian.moment takes UTC)
    private function local(year as Number, month as Number, day as Number, hour as Number, minute as Number,
                           second as Number) as Time.Moment {
        var utc = Gregorian.moment({:year => year, :month => month, :day => day, :hour => hour, :minute => minute, :second => second});
        return utc.add(new Time.Duration(-System.getClockTime().timeZoneOffset));
    }

    (:live)
    private function fixedMoment() as Time.Moment? {
        return null;
    }

    // The ordinary samples' day, a Saturday the 31st: theirs whatever day
    // they are captured on, the new year's among them
    (:sample, :night)
    private function fixedMoment() as Time.Moment? {
        return local(2026, 10, 31, 21, 5, 0);
    }

    (:sample, :day)
    private function fixedMoment() as Time.Moment? {
        return local(2026, 10, 31, 14, 38, 0);
    }

    // Midnight's screenshots: 21:48 on 31 December (sample-eve.jungle), the
    // date line counting down, and 00:00:30 on 1 January
    // (sample-newyear.jungle), the leaves rolled from 23:57 to the new year
    (:sample, :eve)
    private function fixedMoment() as Time.Moment? {
        return local(2026, 12, 31, 21, 48, 0);
    }

    (:sample, :newyear)
    private function fixedMoment() as Time.Moment? {
        return local(2027, 1, 1, 0, 0, 30);
    }

    (:live)
    private function sample() as Void {
    }

    // The screenshots' time (sample.jungle: 21:05 after sunset, the lamp on;
    // sample-day.jungle: 14:38 by day), the leaves three minutes behind so the
    // face rolls to it on load (and again each real minute), as a wake does
    (:sample, :night)
    private function sample() as Void {
        _dusk = true;
        _dateText = "SAT 31";
        roll();
    }

    (:sample, :day)
    private function sample() as Void {
        _dusk = false;
        _dateText = "SAT 31";
        roll();
    }

    (:sample, :eve)
    private function sample() as Void {
        _dusk = true;
        roll();
    }

    (:sample, :newyear)
    private function sample() as Void {
        _dusk = true;
        roll();
    }

    (:sample)
    private function roll() as Void {
        _yearDone = 0;                            // the new year rolls on every load of the sample
        _yearLast = -1;
        _dirty = true;
        _shownMinute = (sampleMinute() - 3 + Roll.MINUTES) % Roll.MINUTES;
        _leaves = Roll.digits(_shownMinute, _is24);
        _queue = [] as Array<Number>;
        _flips = [null, null, null, null] as Array<Roll.Flip?>;
        standbySample();
    }

    // The standby screenshot (sample-standby.jungle): low power mode held,
    // which the simulator cannot be put into from a script
    (:sample, :standby)
    private function standbySample() as Void {
        _awake = false;
        _powerKnown = true;
        _burnIn = true;
    }

    (:sample, :lit)
    private function standbySample() as Void {
    }

    (:live)
    private function sampleMinute() as Number {
        return -1;
    }

    (:sample, :night)
    private function sampleMinute() as Number {
        return 21 * 60 + 5;
    }

    (:sample, :day)
    private function sampleMinute() as Number {
        return 14 * 60 + 38;
    }

    (:sample, :eve)
    private function sampleMinute() as Number {
        return 21 * 60 + 48;
    }

    (:sample, :newyear)
    private function sampleMinute() as Number {
        return 0;
    }

    // The minute of the day now, and the seconds to the next one
    private function nowMinute() as Number {
        var fixed = sampleMinute();
        if (fixed >= 0) {
            return fixed;
        }
        var f = _fixed;
        if (f != null) {
            var info = Gregorian.info(f, Time.FORMAT_SHORT);
            return info.hour * 60 + info.min;
        }
        var clock = System.getClockTime();
        return clock.hour * 60 + clock.min;
    }

    private function toBoundary() as Float {
        if (sampleMinute() >= 0) {
            return 30.0;
        }
        var clock = System.getClockTime();
        var now = System.getTimer();
        if (clock.sec != _lastSec) {
            _lastSec = clock.sec;
            _secStart = now;
        }
        var frac = (now - _secStart) / 1000.0;
        if (frac > 0.999) {
            frac = 0.999;
        }
        return 60.0 - clock.sec - frac;
    }

    // For the tests: a fixed time, format and lamp, the leaves showing it
    function setState(hours as Number, minutes as Number, night as Boolean, is24 as Boolean) as Void {
        refresh();
        _is24 = is24;
        _dusk = night;
        lamp();
        _dateText = "SAT 31";
        _shownMinute = hours * 60 + minutes;
        _leaves = Roll.digits(_shownMinute, is24);
        _flips = [null, null, null, null] as Array<Roll.Flip?>;
        _queue = [] as Array<Number>;
        _armed = -1;
        _dirty = true;
    }

    // For the tests: leaf i mid-flip to `to` at `angle` degrees
    function setFlip(i as Number, to as String, angle as Number) as Void {
        makeLeaves(8);
        var before = _flips[i];
        _flips[i] = new Roll.Flip(_leaves[i], to, [angle.toFloat()] as Array<Float>, 0);
        if (before == null || !before.to.equals(to) || _nextTop[i] == null) {
            _nextTop[i] = half(i, to, true);
            _nextBot[i] = half(i, to, false);
        }
    }

    // For the tests: let the pool go
    function release() as Void {
        _top = [null, null, null, null] as Array<BufferedBitmap?>;
        _bot = [null, null, null, null] as Array<BufferedBitmap?>;
        _nextTop = [null, null, null, null] as Array<BufferedBitmap?>;
        _nextBot = [null, null, null, null] as Array<BufferedBitmap?>;
        _flips = [null, null, null, null] as Array<Roll.Flip?>;
        _spill = null;
        _pouring = null;
        _dirty = true;
    }

    // For the tests: roll from the minute shown to `minute` as a wake does,
    // one frame at a time; returns the frames it took
    function rollTo(minute as Number) as Number {
        enqueue(minute);
        var frames = 0;
        while ((_queue.size() > 0 || busy() || _hold > 0) && frames < 400) {
            schedule(1);
            advance(1);
            frames++;
        }
        return frames;
    }

    function shows() as Array<String> {
        return _leaves;
    }

    // For the tests: the colours drawn, the hours' ink by day, standby's
    function colors() as Array<Number> {
        var out = _pal.slice(0, null);
        out.addAll([_hourInk, _aod] as Array<Number>);
        return out;
    }

    function setAwake(awake as Boolean) as Void {
        _awake = awake;
        _powerKnown = true;
        _burnIn = true;
    }

    // For the tests: no timer, and no frames from onUpdate, so a state set
    // stays as set while it is drawn
    function setStill() as Void {
        _still = true;
        _gradual = false;
    }

    // For the tests: the clock held at a local date and time (Midnight), the
    // leaves showing it
    (:debug)
    function setMoment(year as Number, month as Number, day as Number, hour as Number, minute as Number, night as Boolean,
                       is24 as Boolean) as Void {
        setClock(year, month, day, hour, minute);
        _is24 = is24;
        _dusk = night;
        lamp();
        _shownMinute = hour * 60 + minute;
        _leaves = Roll.digits(_shownMinute, is24);
        _flips = [null, null, null, null] as Array<Roll.Flip?>;
        _queue = [] as Array<Number>;
        _armed = -1;
        _dirty = true;
        _yearLast = -1;
    }

    // For the tests: the clock moved on while the leaves stay as they are,
    // as when the watch sleeps; the format and the lamp as the test set them
    (:debug)
    function setClock(year as Number, month as Number, day as Number, hour as Number, minute as Number) as Void {
        _fixed = local(year, month, day, hour, minute, 0);
        _minute = System.getClockTime().min;
        dated();
    }

    // For the tests: the date line under the leaves, the caption on leaf i's
    // lower flap, and the digits a step to `minute` rolls to (armed: the next
    // minute's push, as frame makes it; else a wake's step, as schedule does)
    (:debug)
    function dateLine() as String {
        return _dateText;
    }

    (:debug)
    function captionOf(i as Number) as String? {
        return leafCaption(i);
    }

    (:debug)
    function targetOf(minute as Number, armed as Boolean) as Array<String> {
        _shownMinute = minute;
        return target(minute, armed);
    }

    // For the tests: the caption leaf i's latest lower half was made with;
    // and in the new year's days, how much room the countdown has to spare at
    // the size it is drawn, the least of its lines' (on the leaf, by the rim)
    (:debug)
    function printed(i as Number) as String? {
        return _caps[i];
    }

    (:debug)
    function countSpare(d as Dc) as Number {
        var text = _zoomed ? NewYear.flap(_shownMinute, _year + 1) : _dateText;
        var cut = text.find("\n");
        var foot = (cut != null) ? text.substring(cut + 1, text.length()) as String : text;
        var k = captionFit(d, foot, CAP_COUNT);
        var width = widthIn(d, foot, k);
        var least = _rooms[CAP_COUNT] - width;
        var cx = (_zoomed ? _cx[2] : countX(d)).toFloat();
        var y = _t[Layout.CAPTION_Y] + ((cut != null) ? lineStep(k) : 0.0) + d.getFontHeight(smallFont(k)) * 0.35;
        var dy = y - _h / 2.0;
        var rim = _w / 2.0 + Math.sqrt(_w * _w / 4.0 - dy * dy) - (cx + width / 2.0);
        least = (rim < least) ? rim : least;
        if (cut != null) {
            var top = _leafW - widthIn(d, text.substring(0, cut) as String, k);
            least = (top < least) ? top : least;
        }
        return least.toNumber();
    }

    // ------------------------------------------------------------ the roll

    // Shown: in either power mode (the watch has shown the face in low power
    // mode, CIQ_LOG.YML 2026-11-07), so no timer yet; the updates' cadence
    // decides (cadence)
    function onShow() as Void {
        _minute = -1;
        _quick = 0;
        _lastUpdate = 0;
        WatchUi.requestUpdate();
    }

    function onHide() as Void {
        stop();
    }

    // A wake: high power mode for certain, the timer may run. The watch's
    // settings are not asked in the wake's first frames (Lib.Device.woke:
    // 27 ms a call on the fēnix 8, and 170 to 190 after a pause), but once
    // the leaves are still past them (onUpdate)
    function onExitSleep() as Void {
        Lib.Device.woke();
        Lib.Editor.woke();
        _wokeAt = System.getTimer();
        _awake = true;
        _powerKnown = true;
        _proven = true;
        _minute = -1;
        _timing.wake();
        start("wake");
    }

    function onEnterSleep() as Void {
        _awake = false;
        _powerKnown = true;
        stop();
        WatchUi.requestUpdate();
    }

    // The frames' timer. Timer.start kills a watch face in low power mode
    // ("Permission Required: Symbol 'start' not available to 'Watch Face'"),
    // so it is called only from onExitSleep, once the system's own
    // once-a-second updates have shown the face awake (cadence), and in a
    // frame after either, before onEnterSleep or onHide, while the display
    // says it is in high power mode (pace)
    private function start(why as String) as Void {
        if (_running || _still) {
            return;
        }
        var timer = _timer;
        if (timer == null) {
            timer = new Timer.Timer();
            _timer = timer;
        }
        timer.start(method(:tick), PERIOD, true);
        _running = true;
        _lastFrame = System.getTimer();
        _carry = 0;
        log("timer on: " + why);
        WatchUi.requestUpdate();
    }

    private function stop() as Void {
        var timer = _timer;
        if (timer != null && _running) {
            timer.stop();
            log("timer off");
        }
        _running = false;
        _proven = false;
        _quick = 0;
        settle();
    }

    // Frames while a leaf moves or is about to, none after: the timer runs
    // while a flip moves, a step is queued or resting, a half or the lamp's
    // pool is being made or the look's name shows, and from LEAD s before
    // each minute; between, the system's once-a-second updates draw the face
    private function pace(still as Boolean) as Void {
        if (_still) {
            return;
        }
        if (still && !_titled && toBoundary() > LEAD) {
            var timer = _timer;
            if (timer != null && _running) {
                timer.stop();
                log("timer off: still");
            }
            _running = false;
        } else if (_proven && _awake && !_running && !dim()) {
            start("moving");
        }
    }

    // Whether the display has already left high power mode: going to sleep,
    // the watch asks for frames in low power before it calls onEnterSleep,
    // and a timer started in one of them kills the face
    private function dim() as Boolean {
        return (System has :getDisplayMode) && System.getDisplayMode() != System.DISPLAY_MODE_HIGH_POWER;
    }

    // A leaf caught mid-flip lands
    private function settle() as Void {
        for (var i = 0; i < 4; i++) {
            var flip = _flips[i];
            if (flip != null) {
                land(i, flip);
            }
        }
        _hold = 0;
    }

    // The timer's tick: a redraw. The frame itself happens in onUpdate, so
    // the flips move only when the watch draws: after a wake it draws
    // nothing for a moment, and a roll that ran on the clock alone went by
    // unseen (the watch's log, 2026-11-07)
    function tick() as Void {
        WatchUi.requestUpdate();
    }

    // A frame: the clock, the schedule, the flips on by the frames the clock
    // has passed since the last drawn frame (none when it came early, four
    // at most: a stall skips motion rather than stretching the roll; one
    // when the timer was stopped for still leaves, whose second passed
    // nothing by)
    private function frame() as Void {
        var now = System.getTimer();
        var gap = now - _lastFrame;
        if (_lastFrame == 0 || gap < 0 || gap > 2000 || (_proven && !_running)) {
            gap = PERIOD;
        }
        _lastFrame = now;
        _carry += gap;
        var frames = _carry / PERIOD;
        _carry -= frames * PERIOD;
        if (frames > MOST_FRAMES) {
            frames = MOST_FRAMES;
        }
        var m = nowMinute();
        if (_shownMinute < 0) {
            _shownMinute = m;                  // the first frame ever: show now, no roll
            _leaves = Roll.digits(m, _is24);
            _dirty = true;
        }
        if (_season && _yearLast < 0 && _yearDone != _year && NewYear.due(_month, _monthDay, m, false)
            && _proven && lit() && !busy() && _queue.size() == 0 && _hold == 0) {
            _queue.add(m);                     // awake in the new year's first hour with nothing to roll (a start):
        }                                      // a step to the year (target), once the face has lit
        enqueue(m);
        schedule(frames);
        if (!busy() && _queue.size() == 0 && _hold == 0) {
            // arm the next minute: its push must end on the minute, so it starts a push's length before
            var next = (m + 1) % Roll.MINUTES;
            if (_armed != next) {
                _armed = next;
                _creep = Roll.between(Roll.CREEP_LO, Roll.CREEP_HI);
            }
            if (toBoundary() <= _creep) {
                _shownMinute = next;
                step(target(next, true), _creep, false);
                _armed = -1;
            }
        }
        advance(frames);
    }

    // A frame in the watch's own face editor, where the watch draws the face
    // only as the wearer moves and a frame asked for does not come
    // (Lib.Editor): no leaf rolls there. The leaves show now, a flip caught
    // midway or a step waiting is dropped, and the frame makes every half
    // and the lamp's pool at once (drawAwake), so a plastic, an ink or a
    // view chosen shows as it is chosen. The new year's roll is the wrist's:
    // here its digits stay while they are up, and are not rolled to.
    private function whole() as Void {
        var m = nowMinute();
        var digits = (_yearLast >= 0) ? target(m, false) : Roll.digits(m, _is24);
        var moved = busy() || m != _shownMinute;
        for (var i = 0; i < 4 && !moved; i++) {
            moved = !digits[i].equals(_leaves[i]);
        }
        if (_queue.size() > 0) {
            _queue = [] as Array<Number>;
        }
        _hold = 0;
        _armed = -1;
        if (moved) {
            _flips = [null, null, null, null] as Array<Roll.Flip?>;
            _nextTop = [null, null, null, null] as Array<BufferedBitmap?>;
            _nextBot = [null, null, null, null] as Array<BufferedBitmap?>;
            _shownMinute = m;
            _leaves = digits.slice(0, null);
            _dirty = true;
        }
    }

    // The digits the leaves roll to for a minute: the time, or from the new
    // year's first minute (NewYear.due: midnight, or the first wake in the
    // first hour of 1 January) the year, held through NewYear.last and then
    // back to the time with the next minute's roll. `armed`: the next
    // minute's push, landing on its boundary; else a step to a minute come.
    private function target(minute as Number, armed as Boolean) as Array<String> {
        if (_season) {
            var m = ((minute % Roll.MINUTES) + Roll.MINUTES) % Roll.MINUTES;
            if (_yearLast >= 0) {
                if (m <= _yearLast) {
                    return _yearDigits;
                }
                _yearLast = -1;
            } else {
                var year = _eve ? _year + 1 : _year;
                if (_yearDone != year && NewYear.due(_month, _monthDay, m, armed)) {
                    _yearDone = year;
                    Application.Storage.setValue(YEAR_KEY, year);
                    _yearDigits = NewYear.digits(year);
                    _yearLast = armed ? m : NewYear.last(nowMinute(), toBoundary());
                    log("the new year: " + year + " through minute " + _yearLast);
                    return _yearDigits;
                }
            }
        }
        return Roll.digits(minute, _is24);
    }

    // The minutes the clock passed that the leaves have not shown or been
    // sent toward: queued to roll, each of them up to four, else now alone
    private function enqueue(m as Number) as Void {
        var last = (_queue.size() > 0) ? _queue[_queue.size() - 1] : _shownMinute;
        var steps = Roll.steps(last, m);
        if (steps.size() == 0) {
            return;
        }
        _queue.addAll(steps);
        if (_queue.size() > Roll.MOST_STEPS) {
            _queue = [m] as Array<Number>;
        }
        _armed = -1;
    }

    // The next queued step starts when the leaves are idle and rested
    private function schedule(frames as Number) as Void {
        if (busy()) {
            return;
        }
        if (_hold > 0) {
            _hold = (_hold > frames) ? _hold - frames : 0;
            return;
        }
        if (_queue.size() > 0) {
            var minute = _queue[0];
            _queue = _queue.slice(1, null);
            _shownMinute = minute;
            step(target(minute, false), Roll.between(Roll.CATCHUP_LO, Roll.CATCHUP_HI), true);
            _hold = Roll.HOLD;
            note("step to " + minute + ", " + _queue.size() + " more queued");
        }
    }

    (:live)
    private function note(s as String) as Void {
    }

    (:sample)
    private function note(s as String) as Void {
        Lib.Timing.say("clack: " + s);
    }

    // Both builds, in development: the watch writes it to
    // GARMIN/Apps/LOGS/CLACK.TXT. A release build writes nothing (Lib.Timing)
    (:debug)
    private function log(s as String) as Void {
        Lib.Timing.say("clack: " + s);
    }

    (:release)
    private function log(s as String) as Void {
    }

    // Nothing moving and nothing left to make: no flip, none queued or
    // resting, the leaves made, the lamp's pool made after sunset
    private function settled() as Boolean {
        return !busy() && _queue.size() == 0 && _hold == 0 && lit();
    }

    // Every half made and, after sunset, the lamp's pool
    function lit() as Boolean {
        return !_dirty && _made == 8 && (!_night || _spill != null || _noSpill);
    }

    // For the tests: the halves and the lamp's pool made over frames, as on the watch
    function setGradual() as Void {
        _gradual = true;
    }

    // For the tests: the halves made so far
    function halvesMade() as Number {
        return _dirty ? 0 : _made;
    }

    private function busy() as Boolean {
        for (var i = 0; i < 4; i++) {
            if (_flips[i] != null) {
                return true;
            }
        }
        return false;
    }

    // One minute's flips: the units leaf, the tens leaf with the same push
    // two frames behind, the hour leaves a beat after the minutes slip
    private function step(digits as Array<String>, creep as Float, catchup as Boolean) as Void {
        makeLeaves(8);
        var slip = Roll.pushFrames(creep);
        var beat = Roll.between(Roll.BEAT_LO.toFloat(), Roll.BEAT_HI.toFloat()).toNumber();
        var hours = catchup ? Roll.HOUR_CATCHUP : Roll.HOUR_CREEP;
        flip(3, digits[3], creep, 0);
        flip(2, digits[2], creep, Roll.TENS_LAG);
        flip(1, digits[1], hours, slip + beat);
        flip(0, digits[0], hours, slip + beat + Roll.TENS_LAG);
    }

    private function flip(i as Number, to as String, creep as Float, delay as Number) as Void {
        if (to.equals(_leaves[i]) && !captionDue(i)) {
            return;
        }
        var current = _flips[i];
        if (current != null) {
            land(i, current);
        }
        _flips[i] = new Roll.Flip(_leaves[i], to, Roll.profile(creep, Roll.table()), delay);
        _nextTop[i] = null;                     // built on the flip's first moving frame (advance), so a step
        _nextBot[i] = null;                     // of four leaves spreads its bitmaps over the frames
    }

    // On the 30th, 31st and 1st the zoomed view's minute leaves carry the
    // date line (the countdown, the new date): a leaf whose caption would
    // change flips to the same digit, so the line too changes only by a flap.
    // Every other day the captions change as they always have.
    private function captionDue(i as Number) as Boolean {
        if (!_season || !_zoomed || i < 2) {
            return false;
        }
        var want = leafCaption(i);
        var have = _caps[i];
        if (want == null || have == null) {
            return want != have;
        }
        return !want.equals(have);
    }

    // The flips `frames` on; a flip that is over lands
    private function advance(frames as Number) as Void {
        for (var i = 0; i < 4; i++) {
            var f = _flips[i];
            if (f == null) {
                continue;
            }
            f.k += frames;
            // the next leaf's halves, one a frame: the upper as the push
            // begins (in view behind the flap from the moment it lifts),
            // the lower a frame later (in view once the flap passes flat)
            if (f.k >= 0 && _nextTop[i] == null) {
                var t0 = System.getTimer();
                _nextTop[i] = half(i, f.to, true);
                built(System.getTimer() - t0);
            } else if (f.k >= NEXT_BOT_AT && _nextBot[i] == null) {
                var t0 = System.getTimer();
                _nextBot[i] = half(i, f.to, false);
                built(System.getTimer() - t0);
            }
            if (f.done()) {
                land(i, f);
            }
        }
    }

    private function land(i as Number, f as Roll.Flip) as Void {
        _leaves[i] = f.to;
        var top = _nextTop[i];
        _top[i] = (top != null) ? top : half(i, f.to, true);
        var bot = _nextBot[i];
        _bot[i] = (bot != null) ? bot : half(i, f.to, false);
        _nextTop[i] = null;
        _nextBot[i] = null;
        _flips[i] = null;
    }

    // ------------------------------------------------------------ the leaves

    // Every leaf's halves as bitmaps, when something changed them: `most`
    // halves this call, in order (a frame after a start makes one, so no
    // frame makes all eight; a flip makes the rest first). A leaf shows
    // flat until both its halves are made. Returns whether it made any.
    private function makeLeaves(most as Number) as Boolean {
        if (_dirty) {
            _dirty = false;
            _made = 0;
        }
        var any = false;
        for (var n = 0; n < most && _made < 8; n++) {
            var i = _made / 2;
            var top = _made % 2 == 0;
            var f = _flips[i];
            if (top) {
                _top[i] = half(i, _leaves[i], true);
                _nextTop[i] = (f != null) ? half(i, f.to, true) : _nextTop[i];
            } else {
                _bot[i] = half(i, _leaves[i], false);
                _nextBot[i] = (f != null) ? half(i, f.to, false) : _nextBot[i];
            }
            _made++;
            any = true;
        }
        return any;
    }

    // One half of leaf i showing `digit`: black plastic lit from above, the
    // upper half brightest at its top, the lower half in the upper half's
    // shadow just under the slot; rounded corners; the digit centred on the
    // hinge, so each half shows its share; the lit edge where the upper half
    // ends; zoomed, the caption printed on the lower flap. Under the lamp the
    // plastic and the ink warm by how much of the lamp reaches the leaf.
    private function half(i as Number, digit as String, top as Boolean) as BufferedBitmap? {
        var w = _leafW;
        var hh = top ? _hinge - _y0 : _y0 + _leafH - _hinge;
        var b = pool({:width => w, :height => hh, :colorDepth => DEPTH});
        if (b == null) {
            return null;
        }
        var d = b.getDc();
        d.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        d.clear();
        if (d has :setAntiAlias) {
            d.setAntiAlias(true);
        }
        var pal = _pal;
        var f = _lamp[i];
        var slot = _t[Layout.SLOT];
        var r = _t[Layout.CORNER];
        var c0 = top ? pal[TOP] : pal[SHADE];
        var c1 = top ? pal[MID] : pal[BOT];
        if (_night) {
            c0 = mix(c0, LIT, LIT_SHARE * f);
            c1 = mix(c1, LIT, LIT_SHARE * f);
        }
        var y0 = top ? 0 : slot;
        var y1 = top ? hh - slot : hh;
        var n = y1 - y0;
        // the gradient in bands: the plastic's shades are a few levels apart
        // over the whole half, so a band of BAND rows shows no step; the
        // rounded corners in rows of two. Each band is a handful of calls,
        // and a frame that remakes every half (the first, sunset) has only
        // a few thousand before the watchdog (CLAUDE.md)
        var y = y0;
        while (y < y1) {
            var step = (y < y0 + r || y + BAND > y1 - r) ? 2 : BAND;
            if (y + step > y1) {
                step = y1 - y;
            }
            var t = (y - y0).toFloat() / n;
            if (!top) {
                t = Math.pow(t, 0.6).toFloat();
            }
            var dy = (y < y0 + r) ? (y0 + r - y) : ((y >= y1 - r) ? (y + 1 - (y1 - r)) : 0);
            var inset = (dy > 0) ? (r - Math.sqrt((r * r - dy * dy).toFloat())).toNumber() : 0;
            ink(d, mix(c0, c1, t));
            d.fillRectangle(inset, y, w - 2 * inset, step);
            y += step;
        }
        drawDigit(d, digit, w / 2, top ? hh : 0, inkOf(i, f));
        ink(d, pal[EDGE]);
        d.fillRectangle(r / 2, (top ? hh - slot : hh) - 1, w - r, 1);
        if (!top && _zoomed) {
            var text = leafCaption(i);
            _caps[i] = text;
            if (text != null) {
                var cy = (_t[Layout.CAPTION_Y] - _hinge).toFloat();
                var cut = text.find("\n");              // Midnight's count over its year
                if (cut != null) {
                    var year = text.substring(cut + 1, text.length()) as String;
                    var k = captionFit(d, year, CAP_COUNT);     // both at one size, the wider's
                    line(d, text.substring(0, cut) as String, k, (w / 2).toFloat(), cy, pal[DATE]);
                    line(d, year, k, (w / 2).toFloat(), cy + lineStep(k), pal[DATE]);
                } else {
                    spaced(d, text, (i == 2) ? CAP_DATE : CAP_FLAG, (w / 2).toFloat(), cy, pal[DATE]);
                }
            }
        }
        // the pivot pins, half in each half: a falling flap carries its
        // squashed share over the next leaf's whole one, so they look
        // fixed, and a frame draws no circles
        pinsOn(d, 0, top ? hh : 0, pal);
        return b;
    }

    // The caption printed on leaf i's lower flap in the zoomed view: the
    // date on the minute tens leaf, the AM/PM flag on the hour units leaf
    private function leafCaption(i as Number) as String? {
        if (_titled) {
            return null;                           // the look's name is over the leaves (drawAwake)
        }
        if (_season && _date && i >= 2) {
            return seasonCaption(i);
        }
        if (i == 2 && _date) {
            return _dateText;
        }
        if (i == 1 && !_is24 && _yearLast < 0) {     // no AM or PM under the new year
            return Roll.flag(_shownMinute, false);
        }
        return null;
    }

    // The minute tens leaf's caption on the 30th, 31st and 1st, by the date
    // of the minute it rolls to (the leaves fall a moment before it comes):
    // on the 31st the count to midnight over the year ("2H12" "TO 2027"),
    // the leaf flipping to its own digit each minute to bring the next
    // (captionDue); else the date
    private function seasonCaption(i as Number) as String? {
        if (i != 2) {
            return null;
        }
        dateOfShown();
        return _atEve ? NewYear.flap(_shownMinute, _atYear + 1) : _atText;
    }

    // The date at the minute the leaves show or roll to: today's, or the
    // day's either side when that minute is across midnight from now
    private function dateOfShown() as Void {
        var m = ((_shownMinute % Roll.MINUTES) + Roll.MINUTES) % Roll.MINUTES;
        if (m == _atMinute) {
            return;
        }
        _atMinute = m;
        var delta = m - nowMinute();
        if (delta < -720) {
            delta += Roll.MINUTES;
        } else if (delta >= 720) {
            delta -= Roll.MINUTES;
        }
        var at = clockNow().add(new Time.Duration(delta * 60));
        var short = Gregorian.info(at, Time.FORMAT_SHORT);
        _atEve = NewYear.eve(short.month as Number, short.day);
        _atYear = short.year;
        var medium = Gregorian.info(at, Time.FORMAT_MEDIUM);
        _atText = (medium.day_of_week + " " + medium.day).toUpper();
    }

    // A digit with its ink centred on (cx, hingeY): the bitmap fonts' cells
    // are their ink, Roboto's placed by its bearings (Lib.Ink)
    private function drawDigit(d as Dc, digit as String, cx as Number, hingeY as Number, color as Number) as Void {
        if (digit.equals("")) {
            return;
        }
        ink(d, color);
        if (_bitmapDigits) {
            var font = Lib.Pool.font(_digitFont);     // the watch's own numerals while the graphics pool has no room for it
            d.drawText(cx, hingeY, (font != null) ? font : Graphics.FONT_NUMBER_THAI_HOT, digit,
                       Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var face = _face;
        var left = Lib.Ink.left(face, digit, _em);
        var ink = d.getTextWidthInPixels(digit, _digitFont) - left - Lib.Ink.right(face, digit, _em);
        d.drawText(cx - ink / 2 - left, Lib.Ink.top(face, _digitFont, hingeY.toFloat(), _em), _digitFont, digit,
                   Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Small spaced capitals centred on (cx, y): caption `which` (Caption),
    // in the font that fits its room
    private function spaced(d as Dc, text as String, which as Number, cx as Float, y as Float, color as Number) as Void {
        line(d, text, captionFit(d, text, which), cx, y, color);
    }

    // The same in the captions' font k (smallFont)
    private function line(d as Dc, text as String, k as Number, cx as Float, y as Float, color as Number) as Void {
        var font = smallFont(k);
        var track = trackOf(k);
        var chars = text.toCharArray();
        var width = d.getTextWidthInPixels(text, font) + track * ((chars.size() > 1) ? chars.size() - 1 : 0);
        var x = cx - width / 2;
        ink(d, color);
        for (var i = 0; i < chars.size(); i++) {
            var ch = chars[i].toString();
            d.drawText(x, y, font, ch, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            x += d.getTextWidthInPixels(ch, font) + track;
        }
    }

    // Which font caption `which` takes, 0 the grown or 1 the floor: the grown
    // where `text`, spaced, fits the caption's room. Measured only when its
    // text changes (or the layout), never a frame at a time
    private function captionFit(d as Dc, text as String, which as Number) as Number {
        var last = _fitText[which];
        if (last != null && last.equals(text)) {
            return _fit[which];
        }
        var k = 0;
        if (_smalls[1] != _smalls[0]) {
            if (widthIn(d, text, 0) > _rooms[which]) {
                k = 1;
            }
        }
        if (which == CAP_COUNT && widthIn(d, text, k) > _rooms[which]) {
            k = PLAIN;                             // the countdown is wider than a date: the size as laid out
        }
        _fitText[which] = text;
        _fit[which] = k;
        return k;
    }

    // `text` spaced, in the captions' font k: its width
    private function widthIn(d as Dc, text as String, k as Number) as Float {
        var gaps = text.length() - 1;
        return d.getTextWidthInPixels(text, smallFont(k)) + trackOf(k) * ((gaps > 0) ? gaps : 0);
    }

    // The captions' font k: the grown, its floor, or the size as laid out
    // (PLAIN), made only when the countdown needs it
    private function smallFont(k as Number) as FontType {
        if (k < PLAIN) {
            return _smalls[k];
        }
        var font = _plain;
        if (font == null) {
            font = Lib.Fmt.standbyFont("RobotoCondensedRegular", _h, _t[Layout.SMALL] * EM_HEIGHT / _h, Graphics.FONT_XTINY);
            _plain = font;
        }
        return font;
    }

    // Its letter spacing, and the step to a second line of it
    private function trackOf(k as Number) as Float {
        return (k < PLAIN) ? _tracks[k] : _t[Layout.SMALL] * TRACK;
    }

    private function lineStep(k as Number) as Float {
        return trackOf(k) / TRACK * LINE;
    }

    // The original view's countdown ("34 MIN TO 2027") is twice as wide as
    // the date it replaces: its centre, under the minute pair or as far left
    // of it as clears the rim
    private function countX(d as Dc) as Float {
        var cx = (_cx[2] + _cx[3]) / 2.0;
        var half = widthIn(d, _dateText, captionFit(d, _dateText, CAP_COUNT)) / 2;
        var edge = (_w + _rooms[CAP_TITLE]) / 2.0;
        return (cx + half > edge) ? edge - half : cx;
    }

    // ------------------------------------------------------------ drawing

    function onUpdate(dc as Dc) as Void {
        var started = System.getTimer();
        cadence(started);
        var woke = _wokeAt;
        if (woke != null && _awake && !_running && (started - woke >= Lib.Device.WAKE || started < woke)) {
            _wokeAt = null;                        // past a wake's first frames, the leaves still: the
            _minute = -1;                          // watch's settings asked afresh (refresh)
        }
        if (_ask && _awake && !_running && _minute >= 0) {
            _ask = false;                          // the leaves still after the minute's push: the
            var is24 = Lib.Device.settings().is24Hour;   // format asked afresh
            if (is24 != _is24) {
                _is24 = is24;
                _dirty = true;
            }
        }
        refresh();
        if (_shownMinute < 0) {
            _shownMinute = nowMinute();
            _leaves = Roll.digits(_shownMinute, _is24);
            _dirty = true;
        }
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        paint(dc, 0x000000);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (!_awake && _burnIn) {
            drawStandby(dc);
        } else {
            if (Lib.Editor.on) {
                whole();
            } else if (!_still) {
                frame();
            }
            drawAwake(dc);
            var still = settled();
            _timing.frame(started, still);
            pace(still);
        }
        measure(started);
    }

    // The updates' cadence tells the power mode when onEnterSleep and
    // onExitSleep have not: awake, the system redraws the face every second;
    // asleep, once a minute. Three updates in quick succession prove the face
    // awake, when the timer may start; a long gap, before either call has
    // spoken, means asleep
    private function cadence(now as Number) as Void {
        var gap = (_lastUpdate > 0) ? now - _lastUpdate : -1;
        _lastUpdate = now;
        if (gap < 0) {
            return;
        }
        if (gap <= QUICK) {
            if (_quick < QUICK_RUN) {
                _quick++;
            }
        } else {
            _quick = 0;
            if (gap > ASLEEP_GAP && !_powerKnown) {
                _awake = false;
                _proven = false;
            }
        }
        if (_quick >= QUICK_RUN && !_proven) {
            if (!_powerKnown) {
                _awake = true;
            }
            if (_awake && !dim()) {
                _proven = true;
                start("cadence");
            }
        }
    }

    // The live build reports each roll to the log: the frames drawn while a
    // leaf moved, the time they took, the longest draw, the longest build of
    // a leaf's next halves
    (:live) private var _rollFrames as Number = 0;
    (:live) private var _rollStart as Number = 0;
    (:live) private var _rollDrawMax as Number = 0;
    (:live) private var _rollBuildMax as Number = 0;

    (:live)
    private function measure(started as Number) as Void {
        var draw = System.getTimer() - started;
        if (busy()) {
            if (_rollFrames == 0) {
                _rollStart = started;
                _rollDrawMax = 0;
            }
            _rollFrames++;
            if (draw > _rollDrawMax) {
                _rollDrawMax = draw;
            }
        } else if (_rollFrames > 0) {
            log("roll: " + _rollFrames + " frames in " + (started - _rollStart) + " ms, draw max " + _rollDrawMax
                + " ms, halves max " + _rollBuildMax + " ms");
            _rollFrames = 0;
            _rollBuildMax = 0;
        }
    }

    (:live)
    private function built(ms as Number) as Void {
        if (ms > _rollBuildMax) {
            _rollBuildMax = ms;
        }
    }

    (:sample)
    private function built(ms as Number) as Void {
    }

    // The screenshot build reports the frame rate and the draw time every
    // 64 frames, as the roll spike did
    (:sample) private var _frames as Number = 0;
    (:sample) private var _last as Number = 0;
    (:sample) private var _gapSum as Number = 0;
    (:sample) private var _gapMax as Number = 0;
    (:sample) private var _drawSum as Number = 0;
    (:sample) private var _drawMax as Number = 0;
    (:sample) private var _moveMax as Number = 0;
    (:sample) private var _moving as Number = 0;

    (:sample)
    private function measure(started as Number) as Void {
        var now = System.getTimer();
        var draw = now - started;
        if (_last > 0) {
            var gap = started - _last;
            _gapSum += gap;
            _gapMax = (gap > _gapMax) ? gap : _gapMax;
        }
        _last = started;
        _drawSum += draw;
        _drawMax = (draw > _drawMax) ? draw : _drawMax;
        if (busy()) {
            _moving++;
            _moveMax = (draw > _moveMax) ? draw : _moveMax;
        }
        _frames++;
        if (_frames % 64 == 0) {
            Lib.Timing.say("clack: " + _frames + " frames, gap avg/max " + (_gapSum / 63) + "/" + _gapMax + " ms, draw avg/max "
                           + (_drawSum / 64) + "/" + _drawMax + " ms; " + _moving + " moving, their draw max " + _moveMax + " ms");
            _gapSum = 0;
            _gapMax = 0;
            _drawSum = 0;
            _drawMax = 0;
            _moving = 0;
            _moveMax = 0;
        }
    }

    // The face awake: the lamp's pool, the stacks' edges, each leaf whole or
    // mid-flip, the pins, and in the original view the captions under the leaves
    private function drawAwake(dc as Dc) as Void {
        // A start's first frame draws the leaves flat (flatLeaf), so the time
        // is on the screen before any bitmap is made; each frame after makes
        // one half (a leaf shows flat until both of its are made), then the
        // lamp's pool a few rings a frame, and asks for the next
        // (the time first, no long frame). The tests make them all at once,
        // and so does the watch's own face editor, where the frames asked
        // for here do not come (Lib.Editor).
        var titled = Lib.Look.shown();
        if (titled != _titled) {
            _titled = titled;
            if (!titled && _zoomed && !_dirty) {
                recaption();
            }
        }
        var made = System.getTimer();
        var spare = true;                          // this frame may make the lamp's pool
        var gradual = _gradual && !Lib.Editor.on;
        if (!gradual) {
            makeLeaves(8);
        } else if (_flat) {
            spare = false;
        } else if (makeLeaves(1)) {
            spare = false;
        }
        _flat = false;
        var pal = _pal;
        if (_night) {
            if (_spill == null && !_noSpill && spare && _made == 8 && !_dirty) {
                pour(gradual ? RINGS_A_FRAME : SPILL_RINGS);
            }
        }
        _timing.part = System.getTimer() - made;
        var glow = _night ? _spill : null;
        if (glow != null) {
            dc.drawBitmap(0, 0, glow);
        }
        if (_gradual && !lit()) {
            WatchUi.requestUpdate();
        }
        if (!_zoomed && !_titled) {
            // the captions under the leaves, before any fill tool is set
            var y = _t[Layout.CAPTION_Y].toFloat();
            if (_date) {
                if (_eve) {
                    spaced(dc, _dateText, CAP_COUNT, countX(dc), y, pal[DATE]);
                } else {
                    spaced(dc, _dateText, CAP_DATE, ((_cx[2] + _cx[3]) / 2).toFloat(), y, pal[DATE]);
                }
            }
            if (!_is24 && _yearLast < 0) {
                spaced(dc, Roll.flag(_shownMinute, false), CAP_FLAG, ((_cx[0] + _cx[1]) / 2).toFloat(), y, pal[DATE]);
            }
        }
        if (_stacks) {
            ink(dc, pal[STACK]);
            for (var i = 0; i < 4; i++) {
                stack(dc, i);
            }
        }
        for (var i = 0; i < 4; i++) {
            var f = _flips[i];
            var top = _top[i];
            var bot = _bot[i];
            if (top == null || bot == null) {
                flatLeaf(dc, i, pal);              // the pool is short: the leaf plain, no flip
            } else if (f == null || f.angle() <= 0.0) {
                dc.drawBitmap(_x[i], _y0, top);
                dc.drawBitmap(_x[i], _hinge, bot);
            } else {
                flapFrame(dc, i, f, top, bot, pal);
            }
        }
        if (_titled) {
            paint(dc, pal[DATE]);
            spaced(dc, Lib.Look.title(_look, Choices.NAMES), CAP_TITLE, (_w / 2).toFloat(), _t[Layout.CAPTION_Y].toFloat(), pal[DATE]);
        }
    }

    // The look's name gone: the captions back on the leaves that print them
    private function recaption() as Void {
        for (var i = 1; i <= 2; i++) {
            if (_flips[i] == null && _bot[i] != null) {
                _bot[i] = half(i, _leaves[i], false);
            }
        }
    }

    // Leaf i mid-flip (preview_clack.flap_frame): the next leaf whole, in
    // view behind the flap from the moment it lifts; the current lower half
    // until the flap's back lands on it; the flap foreshortened by the cosine
    // of its angle, turning from the lamp as it falls, its back with a shadow
    // under it as it lands; the edge of the flap a line
    private function flapFrame(dc as Dc, i as Number, f as Roll.Flip, top as BufferedBitmap, bot as BufferedBitmap,
                               pal as Array<Number>) as Void {
        var nextTop = _nextTop[i];
        if (nextTop == null) {
            dc.drawBitmap(_x[i], _y0, top);
            dc.drawBitmap(_x[i], _hinge, bot);
            return;
        }
        var theta = f.angle();
        // the next lower half is under the current one until the flap
        // passes flat; built a frame after the upper (advance), or here
        // when a stall skipped that frame
        var nextBot = null as BufferedBitmap?;
        if (theta > 90.0) {
            nextBot = _nextBot[i];
            if (nextBot == null) {
                nextBot = half(i, f.to, false);
                _nextBot[i] = nextBot;
            }
            if (nextBot == null) {
                dc.drawBitmap(_x[i], _y0, top);
                dc.drawBitmap(_x[i], _hinge, bot);
                return;
            }
        }
        var x = _x[i];
        var w = _leafW;
        var rad = Math.toRadians(theta);
        var c = Math.cos(rad);
        var s = Math.sin(rad);
        var hT = _hinge - _y0;
        var hB = _y0 + _leafH - _hinge;
        dc.drawBitmap(x, _y0, nextTop);
        dc.drawBitmap(x, _hinge, bot);
        // the darkening: drawBitmap2's tint multiplies the bitmap as it is
        // drawn, in the one call that also foreshortens it; without
        // drawBitmap2, a translucent fill over the flap by the fill tool
        var tint = _tint;
        if (theta < 90.0) {
            var fh = (hT * c).toNumber();
            if (fh < 1) {
                fh = 1;
            }
            var dark = ((_night ? DARK_NIGHT : DARK_DAY) * s).toFloat();
            if (tint) {
                var xf = _xf;
                if (xf == null) {
                    xf = new Graphics.AffineTransform();
                    _xf = xf;
                }
                xf.setToScale(1.0, fh.toFloat() / hT);
                dc.drawBitmap2(x, _hinge - fh, top, {:tintColor => grey(1.0 - dark), :transform => xf});
            } else {
                if (_scaled) {
                    dc.drawScaledBitmap(x, _hinge - fh, w, fh, top);
                } else {
                    dc.drawBitmap(x, _hinge - fh, top);
                }
                var alpha = (dark * 255).toNumber();
                if (alpha > 0) {
                    shade(dc, alpha);
                    dc.fillRectangle(x, _hinge - fh, w, fh);
                }
            }
            if (theta > 15.0) {
                dc.setColor(scale(pal[EDGE], s.toFloat()), Graphics.COLOR_TRANSPARENT);
                dc.drawLine(x, _hinge - fh, x + w, _hinge - fh);
            }
        } else if (theta > 90.0) {
            var fh = (hB * -c).toNumber();
            if (fh < 1) {
                fh = 1;
            }
            var t = (theta - 90.0) / 90.0;
            // the Forerunner 165, 165 Music and 70 have no drawScaledBitmap
            // (their SDK device files): there it is drawBitmap2's transform,
            // as the top flap. Every watch Clack lists has drawBitmap2; the
            // last branch, the flap drawn whole, is for none of them
            if (_scaled) {
                dc.drawScaledBitmap(x, _hinge, w, fh, nextBot as BufferedBitmap);
            } else if (_tint) {
                var xf = _xf;
                if (xf == null) {
                    xf = new Graphics.AffineTransform();
                    _xf = xf;
                }
                xf.setToScale(1.0, fh.toFloat() / hB);
                dc.drawBitmap2(x, _hinge, nextBot as BufferedBitmap, {:transform => xf});
            } else {
                dc.drawBitmap(x, _hinge, nextBot as BufferedBitmap);
            }
            if (_hinge + fh + 1 < _y0 + _leafH) {
                var sh = (0.12 * _leafH * (1.0 - t) + 0.01 * _leafH).toNumber();
                var a0 = 0.7 * (1.0 - t) + 0.1;
                var bands = 4;
                var band = sh / bands;
                if (band < 1) {
                    band = 1;
                }
                for (var k = 0; k < bands; k++) {
                    var a = (a0 * (1.0 - k.toFloat() / bands)).toFloat();
                    var by = fh + k * band;            // the band's top in the lower half
                    if (tint) {
                        var bh = (by + band > hB) ? hB - by : band;
                        if (bh > 0) {
                            dc.drawBitmap2(x, _hinge + by, bot, {:bitmapY => by, :bitmapHeight => bh, :tintColor => grey(1.0 - a)});
                        }
                    } else {
                        shade(dc, (a * 255).toNumber());
                        dc.fillRectangle(x, _hinge + by, w, band);
                    }
                }
            }
            dc.setColor(pal[EDGE], Graphics.COLOR_TRANSPARENT);
            dc.drawLine(x, _hinge + fh, x + w, _hinge + fh);
        } else {
            paint(dc, pal[EDGE]);
            dc.fillRectangle(x, _hinge - 1, w, 2);
        }
    }

    // The pivot pins at the slot's ends, with a highlight, on a leaf whose
    // left edge is x and hinge y: a half's bitmap (half) or the screen
    // (flatLeaf)
    private function pinsOn(d as Dc, x as Number, y as Number, pal as Array<Number>) as Void {
        var r = _t[Layout.PIN];
        var xs = [x + r * 6 / 5, x + _leafW - r * 6 / 5] as Array<Number>;
        for (var k = 0; k < 2; k++) {
            paint(d, pal[PIN]);
            d.fillCircle(xs[k], y, r);
            paint(d, pal[PIN_HL]);
            d.fillCircle(xs[k] - r * 15 / 100, y - r * 40 / 100, r * 40 / 100);
        }
    }

    // Leaf i with no bitmaps (the graphics pool short): plain plastic, the
    // digit on it, the slot; it changes with the minute but cannot flip
    private function flatLeaf(dc as Dc, i as Number, pal as Array<Number>) as Void {
        var x = _x[i];
        var w = _leafW;
        var f = _lamp[i];
        var up = _night ? mix(pal[MID], LIT, LIT_SHARE * f) : pal[MID];
        var down = _night ? mix(pal[BOT], LIT, LIT_SHARE * f) : pal[BOT];
        paint(dc, up);
        dc.fillRectangle(x, _y0, w, _hinge - _y0);
        paint(dc, down);
        dc.fillRectangle(x, _hinge, w, _y0 + _leafH - _hinge);
        drawDigit(dc, _leaves[i], x + w / 2, _hinge, inkOf(i, f));
        paint(dc, pal[EDGE]);
        dc.fillRectangle(x, _hinge - 1, w, 2);
        pinsOn(dc, x, _hinge, pal);
    }

    // A bitmap made and allocated in the graphics pool (on the reference's
    // first get()): null when the pool has no room for it, or the making
    // throws: the face then does without it (a leaf drawn flat, no lamp's
    // pool) rather than stop
    private function pool(options as {:width as Number, :height as Number, :colorDepth as Number}) as BufferedBitmap? {
        try {
            var b = Graphics.createBufferedBitmap(options).get();
            if (b instanceof BufferedBitmap) {
                return b;
            }
        } catch (e instanceof Lang.Exception) {
            log("graphics pool: " + e.getErrorMessage());
        }
        return null;
    }

    // The colour for the next fills and text: setColor, the watch's fast
    // path (24-bit colours; its alpha the watch draws opaque)
    private function ink(d as Dc, color as Number) as Void {
        d.setColor(color, Graphics.COLOR_TRANSPARENT);
    }

    // An opaque colour for the next fills on the screen: the fill tool too,
    // which once set (shade) takes precedence over setColor
    // for every fill. The screen's opaque fills are small (the pins, the
    // slot); the leaves' own fills happen on their bitmaps, through ink
    private function paint(dc as Dc, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (dc has :setFill) {
            dc.setFill(Graphics.createColor(255, (color >> 16) & 0xFF, (color >> 8) & 0xFF, color & 0xFF));
        }
    }

    // Translucent black for the next fills: the fill tool (setFill takes
    // 0xAARRGGBB, the documented translucent fill). Costly on the watch, so
    // only where drawBitmap2's tint cannot darken instead
    // (asked with `has`: the Forerunner 165, 165 Music and 70 have no setFill;
    // they have drawBitmap2, so this is not reached there today)
    private function shade(dc as Dc, alpha as Number) as Void {
        if (dc has :setFill) {
            dc.setFill(Graphics.createColor(alpha, 0, 0, 0));
        }
    }

    // Grey at f of white, opaque, as drawBitmap2's tint: it multiplies the
    // bitmap's colours, so this darkens a flap by 1 - f
    private function grey(f as Float) as Number {
        var g = clamp((f * 255.0).toNumber());
        return Graphics.createColor(255, g, g, g);
    }

    // Leaf i's stack edges (stackLines), in the colour set
    private function stack(dc as Dc, i as Number) as Void {
        var lines = _stackLines[i];
        for (var j = 0; j < lines.size(); j += 3) {
            dc.drawLine(lines[j], lines[j + 1], lines[j + 2], lines[j + 1]);
        }
    }

    // The lamp's pool on the black after sunset, `most` rings more into its
    // bitmap; shown once they are all in
    private function pour(most as Number) as Void {
        var b = _pouring;
        if (b == null) {
            b = pool({:width => _w, :height => _h, :colorDepth => DEPTH});
            if (b == null) {
                _noSpill = true;
                return;
            }
            b.getDc().setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            b.getDc().clear();
            _pouring = b;
            _rings = 0;
        }
        var to = (_rings + most > SPILL_RINGS) ? SPILL_RINGS : _rings + most;
        spill(b.getDc(), _rings, to);
        _rings = to;
        if (_rings >= SPILL_RINGS) {
            _spill = b;
            _pouring = null;
        }
    }

    // Rings from..to-1 of the lamp's pool on the black after sunset: a
    // radial falloff from the upper left, out of frame, as rings from the
    // outside in
    private function spill(dc as Dc, from as Number, to as Number) as Void {
        var cx = _w * 4 / 100;
        var cy = -_w * 6 / 100;
        var radius = _w * 75 / 100;
        for (var k = SPILL_RINGS - from; k > SPILL_RINGS - to; k--) {
            var r = radius * k / SPILL_RINGS;
            var t = 1.0 - k.toFloat() / SPILL_RINGS;
            var share = Math.pow(t, 2.2).toFloat() * SPILL_SHARE;
            ink(dc, scale(SPILL, share));
            dc.fillCircle(cx, cy, r);
        }
    }

    // Standby: the lamp turned down. The digits as edges, the hour leaves'
    // brighter (and their upper flaps filled, eroded, where the budget allows:
    // the original view and zoomed Roboto), the hinge across the face,
    // shifted each minute (Lib.Aod.offset), the captions off
    private function drawStandby(dc as Dc) as Void {
        var off = Lib.Aod.offset(System.getClockTime().min, AOD_STEP * _w / 454);
        var dx = off[0];
        var dy = off[1];
        var col = _aod;
        var dim = scale(col, 0.8);
        var fill = _t[Layout.AOD_FILL] == 1;
        var standby = Lib.Pool.font(_standbyFont);
        if (standby == null && _standbyFont != null) {
            standby = Graphics.FONT_NUMBER_HOT;       // no room for it in the graphics pool: the watch's own
            fill = false;
        }
        var digits = Roll.digits(nowMinute(), _is24);     // the clock's, not the leaves': those roll to it on the wake
        for (var i = 0; i < 4; i++) {
            var digit = digits[i];
            if (digit.equals("")) {
                continue;
            }
            var x = _cx[i] + dx;
            var y = _hinge + dy;
            var hours = i < 2;
            if (standby != null) {
                var text = digit;
                if (hours && fill) {
                    var n = digit.toNumber();
                    text = (65 + ((n != null) ? n : 0)).toChar().toString();   // 'A' to 'J': the filled upper flap
                }
                ink(dc, hours ? col : dim);
                dc.drawText(x, y, standby, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
                continue;
            }
            // the original view: Roboto, the vector font
            var face = _face;
            var left = Lib.Ink.left(face, digit, _em);
            var ink = dc.getTextWidthInPixels(digit, _digitFont) - left - Lib.Ink.right(face, digit, _em);
            var tx = x - ink / 2 - left;
            var ty = Lib.Ink.top(face, _digitFont, y.toFloat(), _em);
            if (hours) {
                dc.setClip(0, 0, _w, y);
                dc.setColor(col, Graphics.COLOR_TRANSPARENT);
                dc.drawText(tx, ty, _digitFont, digit, Graphics.TEXT_JUSTIFY_LEFT);
                dc.setClip(0, y, _w, _h - y);
                Lib.Aod.drawHollowText(dc, tx, ty, _digitFont, digit, dim, Graphics.TEXT_JUSTIFY_LEFT);
                dc.clearClip();
            } else {
                Lib.Aod.drawHollowText(dc, tx, ty, _digitFont, digit, dim, Graphics.TEXT_JUSTIFY_LEFT);
            }
        }
        dc.setColor(scale(col, 0.5), Graphics.COLOR_TRANSPARENT);
        dc.drawLine(0, _hinge + dy + 1, _w, _hinge + dy + 1);
    }

    // ------------------------------------------------------------ colours

    // c0 toward c1 by t
    private function mix(c0 as Number, c1 as Number, t as Float) as Number {
        var r = (((c0 >> 16) & 0xFF) + (((c1 >> 16) & 0xFF) - ((c0 >> 16) & 0xFF)) * t).toNumber();
        var g = (((c0 >> 8) & 0xFF) + (((c1 >> 8) & 0xFF) - ((c0 >> 8) & 0xFF)) * t).toNumber();
        var b = ((c0 & 0xFF) + ((c1 & 0xFF) - (c0 & 0xFF)) * t).toNumber();
        return (clamp(r) << 16) | (clamp(g) << 8) | clamp(b);
    }

    private function scale(color as Number, f as Float) as Number {
        return mix(0x000000, color, f);
    }

    private function clamp(v as Number) as Number {
        return (v < 0) ? 0 : ((v > 255) ? 255 : v);
    }
}
