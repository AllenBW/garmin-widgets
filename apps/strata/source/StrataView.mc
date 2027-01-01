import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

// Strata: one field of soil layers over the whole face, from the owner's
// laser-cut planter, and the day's readings set into it. The layers part
// round a clearing for each reading, like water round a stone (the field
// is generated offline with the clearings in it), so every reading sits
// on clean black. The time is the largest thing, in clean numerals cut
// out of the layers by a black keyline. Over it, the next sun event: its
// time on the centre line, the sun on the horizon to its left with a
// chevron over it (up for sunrise, down for sunset), and a bell to its
// right while an alarm is set; under that the date. The two share one
// clearing. Below the time four readings in a row, each a number under a
// coloured cue, chosen in the settings (Readings): by default a
// thermometer in the temperature's colour, a raindrop for the chance of
// rain, a heart, and footprints for the distance. The moon at the foot
// with its phase written in it.
//
// The layers are brown by day and graphite by night; every fourth takes
// the outside temperature's colour in a mineral tone, dimmed so it stays
// earth and not neon. From the first mile walked, a dark stone turns up
// in the layers for every quarter mile. Settings change the layers'
// colour, every fourth layer's, the time's, whether night has its own
// colours and whether the stones show (Palette), whether the time is
// filled or in outline (its colour goes to whichever), and what each of
// the four readings is.
//
// Holding the time steps through the looks (Lib.Look): those settings,
// high visibility (the layers dimmed, the time fluorescent orange, the
// text white), low light (soil, ember and sandstone), and the day's
// persona; the date shows the look's name for a moment.
//
// Always-on: one layer in eight, dim, the time in outline, the sun line,
// the date and the moon's lit limb and terminator, shifted each minute
// (Lib.Aod).
class StrataView extends WatchUi.WatchFace {

    // The layout, as fractions of the screen: the same numbers as
    // designs/preview_strata.py and the clearings in designs/gen_strata.py
    private const SUN_Y = 0.150;
    private const DATE_Y = 0.252;
    private const TIME_Y = 0.473;
    private const CUE_Y = 0.657;
    private const ROW_Y = 0.738;                                      // the readings' baseline
    private const ROW_X = [0.186, 0.391, 0.596, 0.801] as Array<Float>; // four reading slots
    private const MOON_Y = 0.862;
    private const MOON_R = 0.074;

    private const WHITE = 0xF2ECE2;          // warm white, like paper
    private const CREAM = 0xE6DCCB;
    private const GRAY = 0x8A8478;
    private const SUNRISE = 0xE9B04F;
    private const SUNSET = 0xE8854A;
    private const HEART = 0xC4584A;          // rosehip
    private const FEET_DAY = 0xB8AD9A;
    private const RAIN = 0x8FB8C8;           // the rain cloud
    private const DEW = 0x7FA8B8;            // the humidity drop
    private const LEAF = 0x9CC07A;           // Body Battery
    private const STONE = 0xB8AD9A;          // the watch's battery
    private const WIND = 0xA8B4BC;
    private const STONE_DAY = 0x4E3E26;
    private const STONE_NIGHT = 0x353B49;
    private const FEET_NIGHT = 0x8A94A6;
    private const MOON_LIT = 0x4E4A42;
    private const MOON_RIM = 0x9C937F;
    private const AOD_DATE = 0x8A8478;
    private const AOD_MOON = 0x6A6458;
    private const AOD_TERMINATOR = 0x5A564E;
    private const AOD_TIME = 0x9A9488;
    private const AOD_SUN = 0x6A6458;

    private const PEBBLE_CM = 40234;         // a quarter mile per stone
    private const PEBBLE_LEAST = 4;          // and none until the first mile
    private const KEYLINE = 3;               // px of black round the time

    // The looks (Lib.Look): [strata, every fourth layer, the time's colour,
    // 1 for the layers dimmed and the text white]
    private const BRIGHT = [Palette.SLATE, Palette.BLAZE, Palette.TIME_ACCENT, 1] as Array<Number>;
    private const BRIGHT_BLUE = [Palette.SLATE, Palette.ARC, Palette.TIME_ACCENT, 1] as Array<Number>;
    private const BRIGHT_GREEN = [Palette.SLATE, Palette.VOLT, Palette.TIME_ACCENT, 1] as Array<Number>;
    private const LOW = [Palette.SOIL, Palette.EMBER, Palette.TIME_SANDSTONE, 0] as Array<Number>;
    // The personas, the next each day: Moss, Clay, Sand, then the time in
    // the accent's colour (Ochre, Lichen, Ember), then the fluorescents
    private const DAYS = [
        [Palette.MOSS, Palette.LICHEN, Palette.TIME_BONE, 0], [Palette.CLAY, Palette.OCHRE, Palette.TIME_SANDSTONE, 0],
        [Palette.SAND, Palette.ACCENT_TONE, Palette.TIME_ACCENT, 0], [Palette.SOIL, Palette.OCHRE, Palette.TIME_ACCENT, 0],
        [Palette.SLATE, Palette.LICHEN, Palette.TIME_ACCENT, 0], [Palette.CLAY, Palette.EMBER, Palette.TIME_ACCENT, 0],
        [Palette.SLATE, Palette.BLAZE, Palette.TIME_ACCENT, 1], [Palette.MOSS, Palette.VOLT, Palette.TIME_ACCENT, 1],
        [Palette.SOIL, Palette.FLARE, Palette.TIME_ACCENT, 1]
    ] as Array<Array<Number>>;
    private const DAY_NAMES = ["MOSS", "CLAY", "SAND", "OCHRE", "LICHEN", "EMBER", "BLAZE", "VOLT", "FLARE"] as Array<String>;
    private const DIMMED = 0.55;             // the layers under fluorescent text
    private const TIME = -1;                 // the time's press target: the looks
    private const EM_HEIGHT = 1.17;          // a vector font's height, in ems

    // Settings (resources/settings)
    private var _strata as Number = 0;
    private var _accent as Number = Palette.ACCENT_TEMPERATURE;
    private var _timeColor as Number = 0;
    private var _timeOutline as Boolean = false;   // the time in outline, not filled (fewer pixels lit)
    private var _dayNight as Boolean = true;
    private var _stones as Boolean = true;
    private var _slots as Array<Number> = Readings.DEFAULTS;   // the kind in each reading slot
    private const TOLD = "Told";                   // in storage: the editor's telling's own notes (Lib.Editor.tell)
    private var _look as Number = Lib.Look.YOURS;
    private var _day as Number = 0;                // the day it was read on: a new day, a new daily look
    private var _earth as Float = 1.0;       // the layers' brightness
    private var _cream as Number = CREAM;    // the date, the sun line and the readings

    private var _awake as Boolean = true;
    private var _burnIn as Boolean = false;
    private var _layers as Layers?;

    // The words are sized for the wrist (Lib.Fmt.wordFont): each one's em
    // as laid out for the fēnix 8 (of the width, as the preview sets it;
    // the watch's font EM_HEIGHT times that), grown on a smaller screen and
    // for a larger text size to no more than its MOST (of the screen, a
    // font's height: the band its line has), then fitted to the clearing the
    // field parts round it (designs/gen_strata.py ISLANDS: the flat of each
    // box with its MARGIN, of the width). The field's clearings scale with
    // the screen and the words now do not, so each word has three sizes
    // (chain), tried in turn: grown, the fēnix 8's pixels (wordFloor), and
    // the plain share it had before words grew (standbyFont); the first
    // that keeps to its room is drawn. A word that overran its room even at
    // the plain share overran it before too (the widest dates and looks'
    // names, on the fēnix 8 as well): it is drawn at that size, as it was.
    // No reading and no unit is left off for room. On the fēnix 8 the three
    // sizes are one and the face is as it was.
    private const SUN_EM = 0.064;            // the sun event's time
    private const DATE_EM = 0.086;           // the date, and a look's name for a moment
    private const VALUE_EM = 0.060;          // a reading's number
    private const UNIT_EM = 0.036;           // and its unit
    private const MOON_EM = 0.034;           // the moon's phase, written in it
    private const AOD_DATE_EM = 0.070;       // always-on's date (Lib.Fmt.standbyFont: ungrown)
    private const SUN_MOST = 0.115;          // the pool's upper box, 0.114 to 0.195 of the height
    private const DATE_MOST = 0.13;          // its lower box, to 0.292: the capitals' foot in it
    private const VALUE_MOST = 0.10;
    private const UNIT_MOST = 0.06;
    private const MOON_MOST = 0.06;          // two lines in the disc
    private const SUN_ROOM = 0.170;          // the time between the sun and the bell: 2 x (0.157 - 0.072)
    private const DATE_ROOM = 0.446;         // the lower box: 2 x (0.211 + 0.012)
    private const ROW_START = 0.106;         // the row's clearing, from the first number's left
    private const ROW_END = 0.929;           // to the last unit's right
    private const ROW_GAP = 0.012;           // and between one reading and the next
    private const CAP = 0.608;               // Roboto Condensed's capitals, of a font's height (0.711 em / 1.17)

    private var _timeFont as FontType = Graphics.FONT_NUMBER_HOT;
    private var _aodDateFont as FontType = Graphics.FONT_XTINY;
    private var _aodSunFont as FontType = Graphics.FONT_TINY;
    // Each word's fonts, in the order they are tried (chain: grown, the
    // fēnix 8's pixels, the plain share; one font where sizes are the same,
    // all three where nothing grew), and the pixels of those the layout
    // needs; fitted only where the words grew
    private var _grown as Boolean = false;
    private var _dateFonts as Array<FontType> = [Graphics.FONT_SMALL, Graphics.FONT_SMALL, Graphics.FONT_SMALL] as Array<FontType>;
    private var _valueFonts as Array<FontType> = [Graphics.FONT_TINY, Graphics.FONT_TINY, Graphics.FONT_TINY] as Array<FontType>;
    private var _unitFonts as Array<FontType> = [Graphics.FONT_XTINY, Graphics.FONT_XTINY, Graphics.FONT_XTINY] as Array<FontType>;
    private var _moonFonts as Array<FontType> = [Graphics.FONT_XTINY, Graphics.FONT_XTINY, Graphics.FONT_XTINY] as Array<FontType>;
    private var _valueSizes as Array<Number> = [31, 31, 31] as Array<Number>;
    private var _moonSizes as Array<Number> = [18, 18, 18] as Array<Number>;
    private var _moonPlain as Number = 18;   // px of the moon's plain share, which its lines' gap was set for
    // What was fitted: the sun's time (once a layout), the date and the
    // moon's phase (when their text changes), and the row (when the
    // minute's readings change)
    private var _sunShown as FontType = Graphics.FONT_TINY;
    // A count with its hours names its minutes too ("4h44m", "10h07m"), and
    // is wider than the sun line's room at the line's size: each has the
    // largest size that keeps its widest inside it
    private var _sunHours as FontType = Graphics.FONT_TINY;
    private var _sunLong as FontType = Graphics.FONT_TINY;
    private var _dateText as String? = null;
    private var _dateShown as FontType = Graphics.FONT_SMALL;
    private var _moonText as String? = null;
    private var _moonShown as Number = 0;    // which of the moon's sizes
    private var _rowShown as Number = 0;     // which of the row's sizes the minute's readings keep to
    private var _cueLift as Number = 0;      // px the cues rise over numbers grown taller
    private var _measured as Boolean = false;
    private var _halves as Array<Number> = [0, 0, 0, 0] as Array<Number>;   // each number's half width

    // Read when the minute changes
    private var _minute as Number = -1;
    private var _time as String = "";
    private var _sun as [Boolean, Number]? = null;
    private var _date as String = "";
    private var _celsius as Float? = null;
    private var _values as Array<[String, String]> = [["--", ""], ["--", ""], ["--", ""], ["--", ""]] as Array<[String, String]>;
    private var _pebbleCount as Number = 0;
    private var _alarms as Number = 0;
    private var _phase as Float = 0.0;

    // Press targets, [complication type, x, y, half width, half height]
    private var _targets as Array<Array<Number>> = [] as Array<Array<Number>>;

    // The layers in a full-screen bitmap in the graphics pool (3 MB on the
    // fenix 8, apart from the 128 KB the face itself gets), filled a batch
    // per frame so no call does more than the watchdog allows and no frame
    // takes long (at most BATCH layers, and no more once LAYER_MS have gone
    // on them: a frame stays inside the watch's 300 ms however quickly it
    // draws lines), then one blit a frame. Without it the layers go
    // straight to the screen. A start's first frame draws the time alone;
    // the layers start on the next.
    private const BATCH = 16;
    private const LAYER_MS = 150;
    private var _lit as Boolean = false;     // a lit frame drawn since the start
    private var _base as Graphics.BufferedBitmapReference? = null;
    // Held for as long as the face runs: the pool may reclaim a bitmap
    // nothing holds, and a fresh blank one from get() would show no field
    private var _bitmap as Graphics.BufferedBitmap? = null;
    private var _key as String = "";
    private var _baseLayer as Number = 0;    // the next layer to draw into the bitmap
    private var _failed as Boolean = false;

    // The pen and colour last set on the dc being drawn, to skip repeats
    private var _pen as Number = 0;
    private var _color as Number = -1;

    // How quickly the face lights: its part is the
    // layers drawn into the bitmap
    private var _timing as Lib.Timing.Log;

    function initialize() {
        WatchFace.initialize();
        _timing = new Lib.Timing.Log("Strata");
        _burnIn = Lib.Aod.required();
        reloadSettings();
    }

    // Read the settings (and again when they change in the phone app, the
    // watch's menu or the editor): the editor's style and colours or the
    // phone's, whichever changed each last (Choices.editor)
    function reloadSettings() as Void {
        Lib.Whose.readings = method(:editorReading);
        var editor = Choices.editor();
        _strata = Choices.number(editor, "Strata", 0);
        _accent = setting("Accent", Palette.ACCENT_TEMPERATURE);
        _timeColor = Choices.number(editor, "TimeColor", 0);
        _timeOutline = Choices.number(editor, "TimeStyle", 0) == 1;
        var slots = [] as Array<Number>;
        for (var n = 0; n < 4; n++) {
            slots.add(Readings.kind(Application.Properties.getValue("Slot" + (n + 1)), n));
        }
        _slots = slots;
        var dayNight = Application.Properties.getValue("DayNight");
        _dayNight = (dayNight instanceof Boolean) ? dayNight : true;
        var stones = Application.Properties.getValue("Stones");
        _stones = (stones instanceof Boolean) ? stones : true;
        readEditor();
        _look = Lib.Look.mode();
        _day = Lib.Look.today();
        var look = (_look == Lib.Look.BRIGHT) ? BRIGHT : (_look == Lib.Look.BRIGHT_BLUE) ? BRIGHT_BLUE
                   : (_look == Lib.Look.BRIGHT_GREEN) ? BRIGHT_GREEN : ((_look == Lib.Look.LOW) ? LOW : null);
        if (_look == Lib.Look.DAILY) {
            look = DAYS[Lib.Look.day(DAYS.size())];
        }
        _earth = 1.0;
        _cream = CREAM;
        if (look != null) {
            _strata = look[0];
            _accent = look[1];
            _timeColor = look[2];
            if (look[3] == 1) {
                _earth = DIMMED;
                _cream = Lib.Look.WHITE;
            }
        }
        _minute = -1;
    }

    // [strata, time colour, the time in outline (1) or filled (0)] as drawn (the tests)
    function chosen() as [Number, Number, Number] {
        return [_strata, _timeColor, _timeOutline ? 1 : 0];
    }

    // Whether (x, y) is on the time, where a hold steps to the next look
    function timeAt(x as Number, y as Number) as Boolean {
        for (var i = 0; i < _targets.size(); i++) {
            var t = _targets[i];
            if (t[0] == TIME && (x - t[1]).abs() <= t[3] && (y - t[2]).abs() <= t[4]) {
                return true;
            }
        }
        return false;
    }

    // The fēnix 8's watch face editor's readings (resources/configs/watchface.xml:
    // data 1 to 4) over the properties', each slot the editor's (Lib.Whose;
    // its style and colours are read with the rest, Choices.editor). Watches without the
    // editor keep the properties.
    private function readEditor() as Void {
        if (!(Application has :WatchFaceConfig)) {
            return;
        }
        var editors = Lib.Whose.editorsNamed(Choices.EDITORS, Choices.PLACES, Choices.COMES);
        var config = (editors.indexOf(true) >= 0) ? Lib.Whose.settings() : null;
        if (config == null) {
            return;
        }
        var refs = config.complicationSettings;
        if (refs != null) {
            for (var i = 0; i < refs.size(); i++) {
                var slot = refs[i].uniqueIdentifier;
                var id = refs[i].complicationId;
                if (slot != null && slot >= 1 && slot <= _slots.size() && id != null && editors[Choices.EDITORS.indexOf("Slot" + slot)]) {
                    var kind = Readings.fromComplication(id.getType());
                    if (kind != null) {
                        _slots[slot - 1] = kind;
                    }
                }
            }
        }
    }

    // The watch face editor is told which reading is in each place, so that
    // its page of readings names what the face shows there: each of its four
    // comes with a reading of its own, whatever the phone's list has in that
    // place. A kind the editor has no name for goes by the one it opens (the
    // chance of rain, the humidity and the wind are its weather, the miles
    // its steps). At once in a start the editor began, after each of its
    // edits and each change on the phone, and otherwise once a start, when
    // the face is first left or dims: never in a start's first frames. What
    // the editor then holds is noted as its last word (Lib.Whose.told), so
    // nothing is taken from the phone's list by it
    function tell() as Void {
        Lib.Whose.untold = false;
        if (!(Application has :WatchFaceConfig)) {
            return;
        }
        var shown = [] as Array<Complications.Id?>;
        var keys = [] as Array<String>;
        for (var n = 0; n < _slots.size(); n++) {
            shown.add(new Complications.Id(Readings.complication(_slots[n])));
            keys.add("Slot" + (n + 1));
        }
        var now = Lib.Editor.tell(Lib.Whose.named, shown, TOLD);
        if (now != null) {
            Lib.Whose.told(keys, now);
        }
    }

    // The tests: the kind in each reading's place
    (:debug)
    function kinds() as Array<Number> {
        return _slots.slice(0, null);
    }

    // What the editor's data `slot` is, a complication's type; null where it has none (Lib.Whose)
    function editorReading(config as WatchFaceConfig.Settings, slot as Number) as Number? {
        var refs = config.complicationSettings;
        for (var i = 0; refs != null && i < refs.size(); i++) {
            var id = refs[i].complicationId;
            if (id != null && refs[i].uniqueIdentifier == slot) {
                return id.getType() as Number;
            }
        }
        return null;
    }

    // The reading slot (1 to 4) at (x, y), for the editor's taps, or null
    function slotAt(x as Number, y as Number) as Number? {
        var w = Lib.Device.settings().screenWidth;
        var h = Lib.Device.settings().screenHeight;
        if ((y - h * (CUE_Y + ROW_Y) / 2).abs() > h * 0.08) {
            return null;
        }
        for (var n = 0; n < ROW_X.size(); n++) {
            if ((x - w * ROW_X[n]).abs() <= w * 0.1) {
                return n + 1;
            }
        }
        return null;
    }

    // The room of reading `slot` (1 to 4), [x, y, wide, high], for the
    // editor's mark of the reading being changed (Lib.Mark): where a tap
    // picks it (slotAt)
    function slotRoom(slot as Number) as Array<Number>? {
        if (slot < 1 || slot > ROW_X.size()) {
            return null;
        }
        var w = Lib.Device.settings().screenWidth;
        var h = Lib.Device.settings().screenHeight;
        return [(w * (ROW_X[slot - 1] - 0.1)).toNumber(), (h * ((CUE_Y + ROW_Y) / 2 - 0.08)).toNumber(),
                (w * 0.2).toNumber(), (h * 0.16).toNumber()] as Array<Number>;
    }

    private function setting(key as String, fallback as Number) as Number {
        var value = Application.Properties.getValue(key);
        return (value instanceof Number) ? value : fallback;
    }

    // The fonts: a vector font's em is a share of the width, as the preview
    // sets it, and the watch sizes one by its whole height, about 1.17 ems
    // (EM_HEIGHT, measured on the simulator against designs/preview_strata.py).
    // The time fills its room as before; each word has its three sizes
    // (chain), a font made only for a size smaller than the one before it
    // (a smaller screen, a larger text size), and always-on's are the plain
    // share.
    function onLayout(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        _timeFont = Lib.Fmt.vectorFont("RobotoCondensedBold", (w * 0.31 * EM_HEIGHT).toNumber(), Graphics.FONT_NUMBER_HOT);
        var g = Lib.Size.grow(h);
        _grown = g > 1.0;
        var sunSizes = chain(h, SUN_EM * EM_HEIGHT, SUN_MOST, g);
        var sun = fonts("RobotoCondensedBold", h, SUN_EM * EM_HEIGHT, SUN_MOST, sunSizes, Graphics.FONT_TINY);
        _dateFonts = fonts("RobotoCondensedRegular", h, DATE_EM * EM_HEIGHT, DATE_MOST,
                           chain(h, DATE_EM * EM_HEIGHT, DATE_MOST, g), Graphics.FONT_SMALL);
        _valueSizes = chain(h, VALUE_EM * EM_HEIGHT, VALUE_MOST, g);
        _valueFonts = fonts("RobotoCondensedBold", h, VALUE_EM * EM_HEIGHT, VALUE_MOST, _valueSizes, Graphics.FONT_TINY);
        _unitFonts = fonts("RobotoCondensedRegular", h, UNIT_EM * EM_HEIGHT, UNIT_MOST,
                           chain(h, UNIT_EM * EM_HEIGHT, UNIT_MOST, g), Graphics.FONT_XTINY);
        _moonSizes = chain(h, MOON_EM * EM_HEIGHT, MOON_MOST, g);
        _moonFonts = fonts("RobotoCondensedRegular", h, MOON_EM * EM_HEIGHT, MOON_MOST, _moonSizes, Graphics.FONT_XTINY);
        _moonPlain = (h * (MOON_EM * EM_HEIGHT)).toNumber();
        _aodDateFont = Lib.Fmt.standbyFont("RobotoCondensedRegular", h, AOD_DATE_EM * EM_HEIGHT, Graphics.FONT_XTINY);
        // always-on's sun line at the plain share: the sun's own last font where that is its size
        _aodSunFont = (sunSizes[2] == (h * (SUN_EM * EM_HEIGHT)).toNumber()) ? sun[2]
                    : Lib.Fmt.standbyFont("RobotoCondensedBold", h, SUN_EM * EM_HEIGHT, Graphics.FONT_TINY);
        // the sun line's size, fitted once to the five characters it had; a count with its hours has its own
        _sunShown = _grown ? Lib.Fmt.fitFont(dc, "00h00", sun, (w * SUN_ROOM).toNumber()) : sun[0];
        _sunHours = countFont(dc, "0h00m", sun, h, (w * SUN_ROOM).toNumber());
        _sunLong = countFont(dc, "00h00m", sun, h, (w * SUN_ROOM).toNumber());
        _dateText = null;
        _moonText = null;
        _measured = false;
        _layers = new Layers(w, h);
    }

    // A word's three sizes in pixels, in the order they are tried: grown
    // (Lib.Fmt.wordFont), the fēnix 8's pixels (wordFloor), and the plain
    // share it had before words grew (as Lib.Fmt.standbyFont makes it);
    // each no larger than the one before, so the last is the least (with a
    // smaller text size the grown one is already less than the plain share)
    private function chain(h as Number, frac as Float, most as Float, g as Float) as Array<Number> {
        var word = Lib.Size.wordSize(h, frac, most, g);
        var least = Lib.Size.floorSize(h, frac);
        var floor = (least < word) ? least : word;
        var plain = (h * frac).toNumber();
        return [word, floor, (plain < floor) ? plain : floor] as Array<Number>;
    }

    // The font of a count as wide as `widest`: the first of the sun line's
    // that keeps it within `room`, and where none does, the plain share
    // brought down to the room, a pixel more where that is still too wide
    private function countFont(dc as Dc, widest as String, sun as Array<FontType>, h as Number, room as Number) as FontType {
        var font = Lib.Fmt.fitFont(dc, widest, sun, room);
        var wide = dc.getTextWidthInPixels(widest, font);
        var frac = SUN_EM * EM_HEIGHT;
        for (var n = 0; n < 3 && wide > room; n++) {
            frac = (n == 0) ? frac * room / wide : frac - 1.0 / h;
            font = Lib.Fmt.standbyFont("RobotoCondensedBold", h, frac, Graphics.FONT_TINY);
            wide = dc.getTextWidthInPixels(widest, font);
        }
        return font;
    }

    // The sun line's font for `time`: a count's own by its length, else `usual`
    private function sunFont(time as String, usual as FontType) as FontType {
        var n = time.length();
        return (n < 5 || time.find("h") == null) ? usual : ((n > 5) ? _sunLong : _sunHours);
    }

    // How wide the sun line's time is drawn awake, and its room (the tests')
    function sunWidth(dc as Dc, time as String) as Array<Number> {
        return [dc.getTextWidthInPixels(time, sunFont(time, _sunShown)), (dc.getWidth() * SUN_ROOM).toNumber()] as Array<Number>;
    }

    // Their fonts: one made for each size smaller than the one before it,
    // the one before again where it is not
    private function fonts(face as String, h as Number, frac as Float, most as Float, px as Array<Number>,
                           fallback as FontType) as Array<FontType> {
        var grown = Lib.Fmt.wordFont(face, h, frac, most, fallback);
        var floor = (px[1] < px[0]) ? Lib.Fmt.wordFloor(face, h, frac, most, fallback) : grown;
        var plain = (px[2] < px[1]) ? Lib.Fmt.standbyFont(face, h, frac, fallback) : floor;
        return [grown, floor, plain] as Array<FontType>;
    }

    (:live)
    private function nowSeconds() as Number {
        var clock = System.getClockTime();
        return clock.hour * 3600 + clock.min * 60;
    }

    (:sample)
    private function nowSeconds() as Number {
        return 14 * 3600 + 38 * 60;
    }

    // The once-a-minute readings
    function refresh() as Void {
        var clock = System.getClockTime();
        if (clock.min == _minute) {
            return;
        }
        _minute = clock.min;
        _time = Lib.Fmt.clock24(nowSeconds());
        _sun = Lib.Sun.next(Lib.Sun.today());
        _date = Lib.Daily.date();
        _celsius = Lib.Daily.temperatureCelsius();
        var values = [] as Array<[String, String]>;
        for (var n = 0; n < _slots.size(); n++) {
            values.add(Readings.read(_slots[n], _celsius));
        }
        _values = values;
        var cm = Lib.Daily.distanceCm();
        _pebbleCount = (cm != null) ? cm / PEBBLE_CM : 0;
        if (_pebbleCount < PEBBLE_LEAST || !_stones) {
            _pebbleCount = 0;
        }
        _alarms = Lib.Daily.alarms();
        _phase = Lib.Moon.phase();
        sample();
        _measured = false;
    }

    // Live builds read the watch; the sample build (sample.jungle) puts in
    // the readings designs/preview_strata.py uses, for screenshots
    (:live)
    private function sample() as Void {
    }

    (:sample)
    private function sample() as Void {
        _sun = [false, 19 * 3600 + 22 * 60] as [Boolean, Number];
        _date = "FRI OCT 30";
        _celsius = 7.8;
        var samples = [["46", "°F"], ["20", "%"], ["72", "bpm"], ["3.4", "mi"], ["64", ""], ["5280", "ft"],
                       ["68", "%"], ["8", "mph"], ["81", "%"], ["8412", ""]] as Array<[String, String]>;
        var values = [] as Array<[String, String]>;
        for (var n = 0; n < _slots.size(); n++) {
            values.add(samples[_slots[n]]);
        }
        _values = values;
        _pebbleCount = 13;
        _alarms = 1;
        _phase = 0.62;
    }

    function onUpdate(dc as Dc) as Void {
        if (_look == Lib.Look.DAILY && Lib.Look.today() != _day) {
            reloadSettings();                  // past midnight: the new day's look
        }
        var started = System.getTimer();
        refresh();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (!_awake && _burnIn) {
            drawAlwaysOn(dc);
        } else {
            drawActive(dc);
            _timing.frame(started, fieldReady());
        }
    }

    function onEnterSleep() as Void {
        _awake = false;
        if (Lib.Whose.untold) {
            tell();                    // once a start, when no frame waits for it
        }
        WatchUi.requestUpdate();
    }

    // Left for something else, the editor perhaps: it names the readings shown
    function onHide() as Void {
        if (Lib.Whose.untold) {
            tell();
        }
    }

    function onExitSleep() as Void {
        Lib.Device.woke();     // the wake's first frame takes the alarm count and units as held
        Lib.Editor.woke();
        _awake = true;
        _minute = -1;
        _timing.wake();
        WatchUi.requestUpdate();
    }

    // The native widget to open for a press at (x, y), or null
    function targetAt(x as Number, y as Number) as Complications.Type? {
        for (var i = 0; i < _targets.size(); i++) {
            var t = _targets[i];
            if (t[0] != TIME && (x - t[1]).abs() <= t[3] && (y - t[2]).abs() <= t[4]) {
                return t[0] as Complications.Type;
            }
        }
        return null;
    }

    // How many stones the day's walking has turned up (for the tests)
    function pebblesShown() as Number {
        var layers = _layers;
        if (layers == null) {
            return 0;
        }
        return (_pebbleCount < layers.pebbles.size()) ? _pebbleCount : layers.pebbles.size();
    }

    // True once the layers are all in the bitmap (for the tests)
    function fieldReady() as Boolean {
        var layers = _layers;
        return _failed || (layers != null && _baseLayer >= layers.count());
    }

    // ---------------------------------------------------------------- active

    private function drawActive(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var layers = _layers as Layers;
        var targets = [] as Array<Array<Number>>;
        var day = isDay();
        var night = !day && _dayNight;
        var earth = Palette.scale(Palette.strata(_strata, night), _earth);
        var fieldAccent = Palette.layerAccent(_accent, _celsius, earth, night);
        var timeColor = Palette.time(_timeColor, _accent, _celsius, earth);
        var timeY = (h * TIME_Y).toNumber();
        // In the watch's own face editor a frame comes only when the wearer
        // does something there, and one asked for does not: a frame there is
        // the face whole, no time alone first and every layer in it (prepare)
        if (!_lit && !Lib.Editor.on) {
            // A start's first frame: the time alone, on black (its keyline
            // would cut nothing), the rest from the next
            _lit = true;
            if (_timeOutline) {
                drawOutline(dc, cx, timeY, _timeFont, _time, timeColor, (w >= 440) ? 3 : 2);
            } else {
                dc.setColor(timeColor, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, timeY, _timeFont, _time, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            }
            _targets = [[TIME, cx, timeY, (w * 0.38).toNumber(), (h * 0.1).toNumber()]] as Array<Array<Number>>;
            WatchUi.requestUpdate();
            return;
        }

        // The field, then the stones the miles turned up
        _lit = true;
        var made = System.getTimer();
        var base = prepare(dc, layers, earth, fieldAccent);
        _timing.part = System.getTimer() - made;
        if (base != null) {
            dc.drawBitmap(0, 0, base);
        } else {
            drawLayers(dc, layers, 0, layers.count(), 0, 0, earth, fieldAccent);
        }
        var shown = pebblesShown();
        dc.setColor(night ? STONE_NIGHT : STONE_DAY, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < shown; i++) {
            var p = layers.pebbles[i];
            dc.fillEllipse(p[0], p[1], p[2], (p[3] * 0.8).toNumber());
        }

        // The time, cut out of the layers
        if (_timeOutline) {
            // A wider keyline clears the layers round the outline; inside it stays black. The
            // outline is 3 px on the big screens, so the time stays heavier than the date.
            var line = (w >= 440) ? 3 : 2;
            drawCutOut(dc, cx, timeY, _timeFont, _time, Graphics.COLOR_BLACK, KEYLINE + line);
            drawOutline(dc, cx, timeY, _timeFont, _time, timeColor, line);
        } else {
            drawCutOut(dc, cx, timeY, _timeFont, _time, timeColor, KEYLINE);
        }
        targets.add([TIME, cx, timeY, (w * 0.38).toNumber(), (h * 0.1).toNumber()]);

        // The next sun event, and any alarm
        var sunY = (h * SUN_Y).toNumber();
        var sun = _sun;
        if (sun != null) {
            drawSunLine(dc, cx, sunY, w, sun[0], Lib.Sun.left(sun[1], nowSeconds()), sun[0] ? SUNRISE : SUNSET, _cream, _alarms);
            var type = sun[0] ? Complications.COMPLICATION_TYPE_SUNRISE : Complications.COMPLICATION_TYPE_SUNSET;
            targets.add([type as Number, cx, sunY, (w * 0.15).toNumber(), (h * 0.04).toNumber()]);
        } else {
            drawSunLine(dc, cx, sunY, w, false, "--", GRAY, GRAY, _alarms);
        }

        // The date
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var dateY = (h * DATE_Y).toNumber();
        var date = Lib.Look.shown() ? Lib.Look.title(_look, DAY_NAMES) : _date;
        dc.setColor(_cream, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, dateY, dateFont(dc, date), date, center);
        targets.add([Complications.COMPLICATION_TYPE_CALENDAR_EVENTS as Number, cx, dateY, (w * 0.26).toNumber(), (h * 0.045).toNumber()]);

        // The four readings the settings chose: a cue over each number
        if (!_measured) {
            measureRow(dc);
        }
        var valueFont = _valueFonts[_rowShown];
        var unitFont = _unitFonts[_rowShown];
        var cueY = (h * CUE_Y).toNumber();
        var rowY = (h * ROW_Y).toNumber();
        var cue = (w * 0.036).toNumber();
        var midY = (cueY + rowY) / 2 - (h * 0.01).toNumber();   // a reading's cue and number together
        for (var n = 0; n < _slots.size() && n < ROW_X.size(); n++) {
            var x = (w * ROW_X[n]).toNumber();
            drawCue(dc, _slots[n], x, cueY - _cueLift, cue, night);
            drawReading(dc, x, rowY, w, valueFont, unitFont, _halves[n], _values[n][0], _values[n][1]);
            targets.add([Readings.complication(_slots[n]) as Number, x, midY, (w * 0.095).toNumber(), (h * 0.065).toNumber()]);
        }

        // The moon at the foot, its phase written in it
        drawMoon(dc, cx, (h * MOON_Y).toNumber(), (w * MOON_R).toNumber());

        _targets = targets;
    }

    // Make the bitmap and fill it a batch of layers per call (all of them
    // in the watch's own face editor, where the next call comes only when
    // the wearer next moves). Returns it once it has something to show,
    // else null.
    private function prepare(dc as Dc, layers as Layers, earth as Number, accent as Number) as Graphics.BufferedBitmap? {
        if (_failed || !(Graphics has :createBufferedBitmap)) {
            return null;
        }
        var base = _bitmap;
        if (base == null) {
            try {
                if (_base == null) {
                    _base = Graphics.createBufferedBitmap({:width => dc.getWidth(), :height => dc.getHeight(), :colorDepth => 16});
                }
                base = (_base as Graphics.BufferedBitmapReference).get() as Graphics.BufferedBitmap?;
            } catch (e) {
                _failed = true;   // no room in the pool: the layers go straight to the screen
                return null;
            }
            if (base == null) {
                _base = null;     // refused, as when it throws: not asked again each frame
                _failed = true;
                return null;
            }
            _bitmap = base;
            _key = "";            // a new bitmap is blank whatever the key said
        }
        var bdc = base.getDc();
        var key = earth.toString() + "/" + accent.toString();
        if (!key.equals(_key)) {
            bdc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            bdc.clear();
            if (bdc has :setAntiAlias) {
                bdc.setAntiAlias(true);
            }
            _key = key;
            _baseLayer = 0;
        }
        var count = layers.count();
        if (_baseLayer < count) {
            var whole = Lib.Editor.on;
            var end = _baseLayer + BATCH;
            if (end > count || whole) {
                end = count;
            }
            var from = _baseLayer;
            var started = System.getTimer();
            while (_baseLayer < end && (whole || _baseLayer == from || System.getTimer() - started < LAYER_MS)) {
                drawLayers(bdc, layers, _baseLayer, _baseLayer + 1, 0, 0, earth, accent);
                _baseLayer++;
            }
            if (_baseLayer < count) {
                WatchUi.requestUpdate();   // keep going
            }
        }
        return base;
    }

    private function setLine(dc as Dc, pen as Number, color as Number) as Void {
        if (pen != _pen) {
            dc.setPenWidth(pen);
            _pen = pen;
        }
        if (color != _color) {
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            _color = color;
        }
    }

    // Pieces from..to-1 of `lines` (always-on's, or the layers'), thin,
    // offset by (ox, oy), in `earth` and the accents in `accent` (all of
    // always-on's are accents)
    private function drawLayers(dc as Dc, layers as Layers, from as Number, to as Number, ox as Number, oy as Number,
                                earth as Number, accent as Number) as Void {
        var step = layers.step;
        var aodFrom = layers.count();
        var chunks = layers.chunks;
        var f = layers.f;
        var size = Field.CHUNK;
        _pen = 0;
        _color = -1;
        for (var k = from; k < to; k++) {
            var isAccent = k >= aodFrom || layers.isAccent(k);
            setLine(dc, 1, isAccent ? accent : earth);
            var at = layers.offsets[k];
            var end = at + layers.length(k);
            var x0 = layers.start(k);
            var x1 = x0 + ox;
            var y1 = chunks[at / size][at % size] * f + oy;
            for (var j = at + 1; j < end; j++) {
                var x2 = x0 + (j - at) * step + ox;
                var y2 = chunks[j / size][j % size] * f + oy;
                dc.drawLine(x1, y1, x2, y2);
                x1 = x2;
                y1 = y2;
            }
        }
    }

    // Day while the next sun event is sunset (and with no sun data at all)
    private function isDay() as Boolean {
        var sun = _sun;
        return sun == null || !sun[0];
    }

    // Text centred on (x, y), cut out of whatever is under it by a black
    // keyline `line` px wide
    private function drawCutOut(dc as Dc, x as Number, y as Number, font as FontType, text as String,
                                color as ColorType, line as Number) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var d = (line * 0.7).toNumber();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x - line, y, font, text, center);
        dc.drawText(x + line, y, font, text, center);
        dc.drawText(x, y - line, font, text, center);
        dc.drawText(x, y + line, font, text, center);
        dc.drawText(x - d, y - d, font, text, center);
        dc.drawText(x + d, y - d, font, text, center);
        dc.drawText(x - d, y + d, font, text, center);
        dc.drawText(x + d, y + d, font, text, center);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, text, center);
    }

    // The sun event's time centred on (cx, y), the sun on its horizon hung
    // to its left and a bell to its right while an alarm is set. Public so
    // the tests can draw it with an alarm: the simulator never has one set.
    function drawSunLine(dc as Dc, cx as Number, y as Number, w as Number, isRise as Boolean, time as String,
                         color as ColorType, textColor as ColorType, alarms as Number) as Void {
        sunLine(dc, sunFont(time, _sunShown), cx, y, w, isRise, time, color, textColor, alarms);
    }

    // The same in `font`: the fitted word awake, the plain share always-on
    private function sunLine(dc as Dc, font as FontType, cx as Number, y as Number, w as Number, isRise as Boolean, time as String,
                             color as ColorType, textColor as ColorType, alarms as Number) as Void {
        var a = w * 0.052;
        var gap = w * 0.020;
        var bell = w * 0.030;
        var half = dc.getTextWidthInPixels(time, font) / 2.0;
        dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, font, time, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        drawSun(dc, cx - half - gap - a / 2.0, y, a, isRise, color);
        if (alarms > 0) {
            drawBell(dc, cx + half + gap + bell / 2.0, y, bell, MOON_RIM);
        }
    }

    // The sun half risen on a horizon `s` long, centred on (cx, cy), and an
    // open chevron over it: up for sunrise, down for sunset
    private function drawSun(dc as Dc, cx as Float, cy as Number, s as Float, isRise as Boolean, color as ColorType) as Void {
        var horizon = cy + s * 0.36;
        var r = s * 0.33;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.fillPolygon(halfDisc(cx, horizon, r));
        dc.drawLine(cx - s / 2.0, horizon, cx + s / 2.0, horizon);
        var c = s * 0.24;
        var near = horizon - r - s * 0.2;
        var far = near - s * 0.22;
        var wing = isRise ? near : far;
        var tip = isRise ? far : near;
        dc.drawLine(cx - c, wing, cx, tip);
        dc.drawLine(cx, tip, cx + c, wing);
    }

    // The upper half of a disc on (cx, cy), as a polygon
    private function halfDisc(cx as Float, cy as Float, r as Float) as Array<Graphics.Point2D> {
        var points = [] as Array<Graphics.Point2D>;
        var steps = 10;
        for (var i = 0; i <= steps; i++) {
            var t = Math.PI * i / steps;
            points.add([cx + r * Math.cos(t), cy - r * Math.sin(t)] as Graphics.Point2D);
        }
        return points;
    }

    // An outline bell `s` tall centred on (cx, cy)
    private function drawBell(dc as Dc, cx as Float, cy as Number, s as Float, color as ColorType) as Void {
        var r = s * 0.32;
        var top = cy - s * 0.14;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawArc(cx, top, r, Graphics.ARC_COUNTER_CLOCKWISE, 0, 180);
        dc.drawLine(cx - r, top, cx - s * 0.36, cy + s * 0.22);
        dc.drawLine(cx + r, top, cx + s * 0.36, cy + s * 0.22);
        dc.drawLine(cx - s * 0.46, cy + s * 0.24, cx + s * 0.46, cy + s * 0.24);
        dc.fillCircle(cx, cy + s * 0.38, s * 0.08);
    }

    // A reading's cue, `s` tall, centred on (x, y): its own shape and colour
    private function drawCue(dc as Dc, kind as Number, x as Number, y as Number, s as Number, night as Boolean) as Void {
        switch (kind) {
            case Readings.TEMPERATURE:
                drawThermometer(dc, x, y, s, Palette.temperature(_celsius));
                break;
            case Readings.RAIN:
                drawCloud(dc, x, y, s, RAIN);
                break;
            case Readings.HEART:
                drawHeart(dc, x, y, (s * 0.85).toNumber(), HEART);
                break;
            case Readings.DISTANCE:
                drawTrail(dc, x, y, s, night ? FEET_NIGHT : FEET_DAY);
                break;
            case Readings.STEPS:
                drawFootprints(dc, x, y, s, night ? FEET_NIGHT : FEET_DAY);
                break;
            case Readings.BODY_BATTERY:
                drawBolt(dc, x, y, s, LEAF);
                break;
            case Readings.ELEVATION:
                drawMountain(dc, x, y, s, night ? FEET_NIGHT : FEET_DAY);
                break;
            case Readings.HUMIDITY:
                drawDrop(dc, x, y, s, DEW);
                break;
            case Readings.WIND:
                drawWind(dc, x, y, s, WIND);
                break;
            case Readings.BATTERY:
                drawBattery(dc, x, y, s, STONE, Lib.Daily.watchBattery());
                break;
        }
    }

    // A raindrop `s` tall (humidity)
    private function drawDrop(dc as Dc, cx as Number, cy as Number, s as Number, color as ColorType) as Void {
        var r = s * 0.27;
        var by = cy + s * 0.5 - r;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        var points = [[cx, cy - s * 0.5]] as Array<Graphics.Point2D>;
        for (var i = 0; i <= 8; i++) {
            var a = Math.PI * (-0.2 + 1.4 * i / 8);   // round the bottom from the right shoulder to the left
            points.add([cx + r * Math.cos(a), by + r * Math.sin(a)] as Graphics.Point2D);
        }
        dc.fillPolygon(points);
    }

    // A cloud with two drops falling from it, `s` tall (chance of rain)
    private function drawCloud(dc as Dc, cx as Number, cy as Number, s as Number, color as ColorType) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx - s * 0.2, cy - s * 0.08, s * 0.2);
        dc.fillCircle(cx + s * 0.06, cy - s * 0.2, s * 0.26);
        dc.fillCircle(cx + s * 0.3, cy - s * 0.06, s * 0.18);
        dc.fillRoundedRectangle(cx - s * 0.4, cy - s * 0.08, s * 0.88, s * 0.2, s * 0.1);
        dc.setPenWidth(2);
        dc.drawLine(cx - s * 0.12, cy + s * 0.26, cx - s * 0.18, cy + s * 0.46);
        dc.drawLine(cx + s * 0.16, cy + s * 0.26, cx + s * 0.1, cy + s * 0.46);
    }

    // A trail of dots winding up to a map pin, `s` tall (distance)
    private function drawTrail(dc as Dc, cx as Number, cy as Number, s as Number, color as ColorType) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        var r = (s * 0.1 < 1.5) ? 1.5 : s * 0.1;
        dc.fillCircle(cx - s * 0.42, cy + s * 0.36, r);
        dc.fillCircle(cx - s * 0.16, cy + s * 0.4, r);
        dc.fillCircle(cx + s * 0.02, cy + s * 0.16, r);
        var px = cx + s * 0.22;
        var py = cy - s * 0.2;
        var pr = s * 0.2;
        dc.fillCircle(px, py, pr);
        dc.fillPolygon([[px - pr * 0.85, py + pr * 0.5], [px + pr * 0.85, py + pr * 0.5], [px, py + pr * 2.1]] as Array<Graphics.Point2D>);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(px, py, pr * 0.4);
    }

    // A solid lightning bolt `s` tall (Body Battery)
    private function drawBolt(dc as Dc, cx as Number, cy as Number, s as Number, color as ColorType) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([
            [cx + s * 0.22, cy - s * 0.5], [cx - s * 0.4, cy + s * 0.08], [cx - s * 0.03, cy + s * 0.08],
            [cx - s * 0.22, cy + s * 0.5], [cx + s * 0.4, cy - s * 0.1], [cx + s * 0.03, cy - s * 0.1]
        ] as Array<Graphics.Point2D>);
    }

    // Two peaks `s` tall (elevation)
    private function drawMountain(dc as Dc, cx as Number, cy as Number, s as Number, color as ColorType) as Void {
        var foot = cy + s * 0.4;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[cx - s * 0.12, cy - s * 0.45], [cx + s * 0.32, foot], [cx - s * 0.56, foot]] as Array<Graphics.Point2D>);
        dc.fillPolygon([[cx + s * 0.28, cy - s * 0.12], [cx + s * 0.56, foot], [cx, foot]] as Array<Graphics.Point2D>);
    }

    // Three gusts `s` tall (wind): the outer two end in a curl, the middle
    // one shorter
    private function drawWind(dc as Dc, cx as Number, cy as Number, s as Number, color as ColorType) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        var lengths = [0.85, 0.6, 0.75] as Array<Float>;
        for (var i = 0; i < 3; i++) {
            var y = cy + (i - 1) * s * 0.3;
            var left = cx - s * 0.5;
            var right = left + s * lengths[i];
            dc.drawLine(left, y, right, y);
            if (i != 1) {
                var r = (s * 0.13).toNumber();
                // From the line's end round three quarters of a circle: up and back for the top gust, down and back for the bottom one
                if (i == 0) {
                    dc.drawArc(right, y - r, r, Graphics.ARC_COUNTER_CLOCKWISE, 270, 180);
                } else {
                    dc.drawArc(right, y + r, r, Graphics.ARC_CLOCKWISE, 90, 180);
                }
            }
        }
    }

    // A battery `s` tall, standing, filled to `level` per cent
    private function drawBattery(dc as Dc, cx as Number, cy as Number, s as Number, color as ColorType, level as Number) as Void {
        var bw = (s * 0.5).toNumber();
        var bh = (s * 0.86).toNumber();
        var left = cx - bw / 2;
        var top = cy - s / 2 + (s * 0.14).toNumber();
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawRoundedRectangle(left, top, bw, bh, 2);
        dc.fillRectangle(cx - bw / 4, cy - s / 2, bw / 2, (s * 0.12).toNumber() + 1);
        var inner = ((bh - 6) * (level < 0 ? 0 : (level > 100 ? 100 : level)) / 100).toNumber();
        dc.fillRectangle(left + 3, top + bh - 3 - inner, bw - 6, inner);
    }

    // A filled thermometer `s` tall: a stem and a bulb
    private function drawThermometer(dc as Dc, cx as Number, cy as Number, s as Number, color as ColorType) as Void {
        var r = s * 0.22;
        var bulb = cy + s * 0.5 - r;
        var stem = s * 0.14;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(cx - stem, cy - s * 0.5, 2 * stem, bulb - (cy - s * 0.5), stem);
        dc.fillCircle(cx, bulb, r);
    }

    // A filled heart `s` tall
    private function drawHeart(dc as Dc, cx as Number, cy as Number, s as Number, color as ColorType) as Void {
        var r = s * 0.27;
        var top = cy - s * 0.30;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx - r, top, r);
        dc.fillCircle(cx + r, top, r);
        dc.fillPolygon([[cx - 2 * r + r * 0.08, top + r * 0.35], [cx + 2 * r - r * 0.08, top + r * 0.35], [cx, cy + s * 0.42]] as Array<Graphics.Point2D>);
    }

    // Two footprints `s` tall, one ahead of the other: a sole and a heel
    private function drawFootprints(dc as Dc, cx as Number, cy as Number, s as Number, color as ColorType) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 2; i++) {
            var x = cx + ((i == 0) ? -0.28 : 0.28) * s;
            var y = cy + ((i == 0) ? 0.08 : -0.08) * s;
            dc.fillEllipse(x, y - s * 0.17, s * 0.18, s * 0.28);   // the sole
            dc.fillEllipse(x, y + s * 0.3, s * 0.13, s * 0.115);   // the heel
        }
    }

    // A number in cream bold centred on x (`half` its half width, measured
    // with the minute's readings), its unit in small grey hung off its
    // right, on one baseline
    private function drawReading(dc as Dc, x as Number, baseline as Number, w as Number, valueFont as FontType, unitFont as FontType,
                                 half as Number, value as String, unit as String) as Void {
        dc.setColor(_cream, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x - half, baseline - Graphics.getFontAscent(valueFont), valueFont, value, Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + half + (w * 0.008).toNumber(), baseline - Graphics.getFontAscent(unitFont), unitFont, unit, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // The date's font: the first of its sizes in which the text keeps to
    // the date's clearing, else the plain share, as it was. Fitted when the
    // text changes (a new day, a look's name for a moment), kept between
    private function dateFont(dc as Dc, text as String) as FontType {
        var last = _dateText;
        if (last != null && last.equals(text)) {
            return _dateShown;
        }
        _dateShown = _grown ? Lib.Fmt.fitFont(dc, text, _dateFonts, (dc.getWidth() * DATE_ROOM).toNumber())
                            : _dateFonts[0];
        _dateText = text;
        return _dateShown;
    }

    // The minute's readings in the first of the row's sizes in which they
    // clear one another and keep to the row's clearing (the plain share, as
    // the row was drawn before, if none does; no unit is left off): each
    // number's half width, and the cues raised by as much as the numbers
    // grew taller than the screen's share. When the readings change (a new
    // minute, a layout, other slots); the row is one size, so it steps down
    // together while one reading would meet the next
    private function measureRow(dc as Dc) as Void {
        _measured = true;
        _rowShown = _grown ? rowFit(dc) : 0;
        var valueFont = _valueFonts[_rowShown];
        var halves = [] as Array<Number>;
        for (var n = 0; n < _values.size(); n++) {
            halves.add(dc.getTextWidthInPixels(_values[n][0], valueFont) / 2);
        }
        _halves = halves;
        var lift = ((_valueSizes[_rowShown] - dc.getHeight() * VALUE_EM * EM_HEIGHT) * CAP).toNumber();
        _cueLift = (lift > 0) ? lift : 0;
    }

    // The first of the row's sizes (grown, the fēnix 8's pixels, the plain
    // share) in which the minute's readings clear one another and keep to
    // the row's clearing; the last (the plain share) where none does
    private function rowFit(dc as Dc) as Number {
        var w = dc.getWidth();
        for (var i = 0; i < 2; i++) {
            if (i > 0 && _valueFonts[i] == _valueFonts[i - 1] && _unitFonts[i] == _unitFonts[i - 1]) {
                continue;   // the size just tried, again
            }
            if (rowClears(dc, w, _values, _valueFonts[i], _unitFonts[i])) {
                return i;
            }
        }
        return 2;
    }

    // Whether the readings, each number centred on its slot and its unit
    // hung off it, clear one another by ROW_GAP and keep to the row's
    // clearing
    private function rowClears(dc as Dc, w as Number, readings as Array<[String, String]>, valueFont as FontType,
                               unitFont as FontType) as Boolean {
        var count = (readings.size() < ROW_X.size()) ? readings.size() : ROW_X.size();
        if (count == 0) {
            return true;
        }
        var halves = [] as Array<Number>;
        for (var n = 0; n < count; n++) {
            halves.add(dc.getTextWidthInPixels(readings[n][0], valueFont) / 2);
        }
        if ((w * ROW_X[0]).toNumber() - halves[0] < (w * ROW_START).toNumber()) {
            return false;
        }
        var pad = (w * 0.008).toNumber();
        var gap = (w * ROW_GAP).toNumber();
        for (var n = 0; n < count; n++) {
            var right = (w * ROW_X[n]).toNumber() + halves[n];
            var limit = (n + 1 < count) ? (w * ROW_X[n + 1]).toNumber() - halves[n + 1] - gap : (w * ROW_END).toNumber();
            var unit = readings[n][1];
            if (right > limit || (unit.length() > 0 && right + pad + dc.getTextWidthInPixels(unit, unitFont) > limit)) {
                return false;
            }
        }
        return true;
    }

    // The moon as it is tonight, its phase written across it in mixed case,
    // in the first of its sizes that fits the disc (moonFit), fitted when
    // the phase's name changes; its two lines as far apart as their letters
    // are tall
    private function drawMoon(dc as Dc, cx as Number, cy as Number, r as Number) as Void {
        Lib.Moon.draw(dc, cx, cy, r, _phase, MOON_LIT, MOON_RIM);
        var name = Lib.Moon.name(_phase);
        var space = name.find(" ");
        var first = name;
        var second = "";
        if (space != null) {
            first = name.substring(0, space) as String;
            second = capitalised(name.substring(space + 1, name.length()) as String);
        }
        var w = dc.getWidth();
        var gap = (w * 0.021).toNumber();
        var font = _moonFonts[0];
        if (_grown) {
            var last = _moonText;
            if (last == null || !last.equals(name)) {
                _moonShown = moonFit(dc, first, second, r);
                _moonText = name;
            }
            font = _moonFonts[_moonShown];
            gap = (w * 0.021 * _moonSizes[_moonShown] / _moonPlain).toNumber();
        }
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        if (second.length() == 0) {
            dc.drawText(cx, cy, font, name, center);
        } else {
            dc.drawText(cx, cy - gap, font, first, center);
            dc.drawText(cx, cy + gap, font, second, center);
        }
    }

    // The first of the moon's sizes in which the wider word fits the disc
    // at the lines' outer edges (each line's centre its gap off the moon's
    // and half its capitals beyond, so the lower line's baseline and the
    // upper's tops stay in the rim); the last (the plain share, as it was)
    // where none does
    private function moonFit(dc as Dc, first as String, second as String, r as Number) as Number {
        var w = dc.getWidth();
        for (var i = 0; i < 2; i++) {
            var size = _moonSizes[i];
            var edge = size * CAP / 2;
            if (second.length() > 0) {
                edge += w * 0.021 * size / _moonPlain;
            }
            var room = (edge < r) ? (2 * Math.sqrt(r * r - edge * edge)).toNumber() : 0;
            var wide = dc.getTextWidthInPixels(first, _moonFonts[i]);
            var other = dc.getTextWidthInPixels(second, _moonFonts[i]);
            if (((wide > other) ? wide : other) <= room) {
                return i;
            }
        }
        return 2;
    }

    // "gibbous" -> "Gibbous"
    private function capitalised(word as String) as String {
        if (word.length() == 0) {
            return word;
        }
        return (word.substring(0, 1) as String).toUpper() + (word.substring(1, word.length()) as String);
    }

    // ------------------------------------------------------------- always-on

    private function drawAlwaysOn(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var off = Lib.Aod.offset(System.getClockTime().min, (w * 0.013).toNumber());
        var cx = w / 2 + off[0];
        var layers = _layers as Layers;

        // One layer in eight, dim, then the time in outline and the sun line
        var night = !isDay() && _dayNight;
        var accent = Palette.layerAccent(_accent, _celsius, Palette.strata(_strata, night), night);
        drawLayers(dc, layers, layers.count(), layers.count() + layers.aodCount(), off[0], off[1], 0, Palette.scale(accent, 0.6));
        drawOutline(dc, cx, (h * TIME_Y).toNumber() + off[1], _timeFont, _time, AOD_TIME, 1);
        var sun = _sun;
        if (sun != null) {
            var left = Lib.Sun.left(sun[1], nowSeconds());
            sunLine(dc, sunFont(left, _aodSunFont), cx, (h * SUN_Y).toNumber() + off[1], w, sun[0], left, AOD_SUN, AOD_SUN, 0);
        }
        dc.setColor(AOD_DATE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * DATE_Y).toNumber() + off[1], _aodDateFont, _date, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        // The moon's lit limb and its terminator
        var c = Math.cos(2.0 * Math.PI * _phase).toFloat();
        if (c < 0.98) {
            var my = (h * MOON_Y).toNumber() + off[1];
            var r = (w * MOON_R).toNumber();
            var start = (_phase < 0.5) ? 270 : 90;
            dc.setPenWidth(2);
            dc.setColor(AOD_MOON, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, my, r, Graphics.ARC_COUNTER_CLOCKWISE, start, (start + 180) % 360);
            dc.setPenWidth(1);
            dc.setColor(AOD_TERMINATOR, Graphics.COLOR_TRANSPARENT);
            var side = (_phase < 0.5) ? 1.0 : -1.0;
            var steps = 12;
            var px = cx.toFloat();
            var py = (my - r).toFloat();
            for (var i = 1; i <= steps; i++) {
                var dy = -r + 2.0 * r * i / steps;
                var x = cx + side * c * Math.sqrt(r * r - dy * dy).toFloat();
                dc.drawLine(px, py, x, my + dy);
                px = x;
                py = my + dy;
            }
        }
        _targets = [] as Array<Array<Number>>;
    }

    // Text centred on (x, y) as an outline `line` px wide: drawn in colour
    // round the spot, then black on it
    private function drawOutline(dc as Dc, x as Number, y as Number, font as FontType, text as String, color as ColorType,
                                 line as Number) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x - line, y - line, font, text, center);
        dc.drawText(x + line, y - line, font, text, center);
        dc.drawText(x - line, y + line, font, text, center);
        dc.drawText(x + line, y + line, font, text, center);
        if (line > 1) {
            dc.drawText(x - line, y, font, text, center);
            dc.drawText(x + line, y, font, text, center);
            dc.drawText(x, y - line, font, text, center);
            dc.drawText(x, y + line, font, text, center);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, text, center);
    }
}
