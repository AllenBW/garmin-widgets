// Installed by designs/gen_opus.py from designs/texture/mc/TextureView.mc, with more open to its subclasses; change it there, never in an app.
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Leaflight's frames. Sunlight falls on a wall, past a branch, and the time is the light.
//
// A watch face cannot shade a pixel, so the texture is made offline
// (designs/gen_texture.py) as pictures whose pixels are not colours but
// classes: what kind of thing a pixel is, and how much light it has. A
// colouring is a palette of the classes' colours, and so is every moment of
// the flutter. The pictures: the ground (the whole screen with no time on
// it), and a patch for each digit in each of its places, cut to its box.
//
// The face keeps one bitmap the size of the screen, in the pictures' own
// colours (canon), with the ground and the time's four patches drawn into
// it class for class. Awake it is handed the colouring's palette and
// copied to the screen: one draw a frame. A minute draws the patches that
// changed, coming down their boxes over a few frames when the face is
// being looked at.
//
// Whatever moves is the palette. The owner, of the first builds on his
// wrist (2026-12-18): "the color transition can be a little janky", "the
// number change should be a transformation not just an updated image",
// and of the next, which drew discs and turning elements as filled
// shapes: "still pretty janky ... Get creative with how we ensure
// smoothness". Handing the bitmap a palette and copying it to the screen
// is the one thing that is certainly quick on the watch, so a frame of
// anything that moves is that and nothing else: no shapes, no loops over
// the screen, and the bitmap itself changed only when the change cannot be
// seen. A face's classes fall into groups (Face.GROUPS: scales by their
// tilt, sequins and tufts by their lot, pins by how far out they stand,
// facets by their bearing, threads by their sheen), each group's classes
// once as the ground has them and once as the time has them.
//
// A press and hold (press): the next colouring, and after the colourings
// the looks (Looks: high visibility, low light, a colouring a day), each a
// palette too; its name stands across the middle for a moment. The
// flutter: group after group goes over to the new colouring by way of its
// flutter palette (lit), each group's colours blended a little further
// every frame (blend), the groups starting one after another and running
// together. (First a group went over in one step, and the face then ran
// down the flutter palettes: six to nine jumps and a few flashes, however
// quick the frames, and on the wrist "stuttery and not beautiful ... those
// animations across the board appear to have suffered".) The hold's
// settings are written once the flutter is over: a write to storage is
// some twenty milliseconds on the watch.
//
// A minute: in each changed digit's box the time's groups turn away one
// after another (the group on its way lit, then in the ground's colours
// for it), until the box shows no time though the old digit is still in
// the bitmap; the new patches are drawn into the bitmap then, unseen; and
// the groups turn back the other way round, the new digit with them. The
// box is the bitmap copied through a clip in the palette at work, over the
// whole face at rest.
//
// On a face whose elements go in and out (Face.DEPTHS; Sink, Pins' pins) both
// changes are that and not the groups': every pin of the time sinks home,
// the bitmap's digits or the colouring are changed while nothing stands out,
// and the new ones rise. Its setting (MOTION) off, both are there at once.
//
// A wake (a raise of the wrist), on a face that has a motion for it
// (Face.WAKE; Wake): the time is there in the first frame as it always was,
// what is owed is drawn, and then the light goes once round, or the folds
// once across, in the palette alone, and the face is at rest again. A hold, a
// sleep or a screen in front ends it; a minute that changes meanwhile has its
// digits there at once and the motion runs on. Never in standby, and not at
// all where the setting has it off (MOTION).
//
// Standby (always-on): black, and the digits as their brightest points
// only (their own patches), under a tenth of the screen lit whatever the
// time, shifted each minute (Lib.Aod).
//
// Where the watch has no room for the bitmap, the pictures are drawn as
// they are, in the first colouring, and a hold changes nothing; where it has
// none for a picture either, the time is there in the watch's own numerals.
//
// In the watch's own face editor (Lib.Editor) the watch draws the face only
// when the wearer does something there, and a frame the face asks for does
// not come. So there a frame is the face whole: the ground and the time
// together, whatever else is owed with them, nothing moving and nothing left
// for a frame after (edited, onUpdate). On the wrist nothing of this runs.
//
// A face with more to show than the time (its readings) is a class of this
// one: it draws them into the bitmap (extras), so they are in the texture
// and flutter with it, and takes a hold on one (pressed).
class TextureView extends WatchUi.WatchFace {

    static const KEY = "Colour";             // the colouring's property (Looks)
    static const MOTION = "Motion";          // the motion at a wake's, on a face that has one: 0 off

    protected const PLACES = 5;                // hours' tens and units, minutes' tens and units, an hour alone
    protected const FRAME = 50;                // ms a frame of a flutter or of a digit coming down
    protected const MOST_FRAMES = 2;
    protected const TURN = 720;                // ms a changed digit takes: its groups turned away, and back
    protected const FLUTTER = 900;             // ms a flutter takes (and 270 more for each time over one that Face.SETTLE says)
    protected const SPREAD = 65;               // the groups start one after another over this much of it, in hundredths,
    protected const EACH = 35;                 // and each takes this much of it to go over
    protected const SHIFT = 0.005;             // standby's minute shift, a step, of the width
    protected const EDIT = 8;                  // in the watch's face editor, the most that is owed after the first: all in the one frame

    protected var _w as Number = 0;
    protected var _boxes as Array<Number> = [] as Array<Number>;     // each place's patch: x and y
    protected var _awake as Boolean = true;
    protected var _burnIn as Boolean = false;
    protected var _first as Boolean = true;    // a start's first frame
    protected var _woke as Boolean = false;    // a wake's first frame is the next one
    protected var _still as Boolean = false;   // the tests: nothing comes down, it is there
    protected var _fixed as Boolean = false;   // the tests: the time they gave (show), not the clock's
    protected var _forced as Boolean = false;  // the tests: a changed digit comes down, a quarter of the way an update

    // How quickly the face lights, for the watch's log
    protected var _log as Lib.Timing.Log;
    protected var _pacer as Lib.Motion.Pacer;

    // The bitmap, and what is drawn in it at each place (-2: nothing yet, -1: the ground)
    protected var _ref as Graphics.BufferedBitmapReference? = null;
    protected var _map as Graphics.BufferedBitmap? = null;
    protected var _plain as Boolean = false;   // no room for it: the pictures as they are
    protected var _bare as Boolean = false;    // a start's first frame: the time's patches alone
    protected var _owing as Boolean = false;   // the ground is owed to the bitmap: the frame after has it
    protected var _canon as Array<Number>? = null;
    protected var _drawn as Array<Number> = [-2, -2, -2, -2, -2] as Array<Number>;
    protected var _want as Array<Number> = [-1, -1, -1, -1, -1] as Array<Number>;
    protected var _minute as Number = 0;

    // The colouring, and its palette at rest
    protected var _look as Number = 0;
    protected var _rest as Array<Number>? = null;
    protected var _day as Number = 0;          // the day it was chosen on: a new colouring each day turns with it (newDay)

    // The flutter: ms into it (-1: none), the palette at work, the new colouring's flutter palettes,
    // how many steps are taken, and how far the run down to rest has come (-1: not yet)
    protected var _flutter as Number = -1;
    protected var _work as Array<Number>? = null;
    protected var _newLifts as Array<Array<Number> >? = null;
    protected var _from as Array<Number>? = null;      // the colouring it leaves
    protected var _gone as Number = 0;                 // the groups wholly gone over, from the first
    protected var _others as Boolean = false;          // and what is no group's
    protected var _held as Boolean = false;  // a hold's settings are not yet written
    // How a run of frames went (a flutter, or a minute's digits), for the watch's log: its frames, when
    // it began, when the last frame began, and the longest wait for the next
    (:debug)
    protected var _ran as Number = 0;
    (:debug)
    protected var _began as Number = 0;
    (:debug)
    protected var _last as Number = 0;
    (:debug)
    protected var _longest as Number = 0;
    // and the ms the frames themselves took, together and at most
    (:debug)
    protected var _spent as Number = 0;
    (:debug)
    protected var _dearest as Number = 0;

    // A minute's digits turning: ms into it (-1: none), each changed place's new patch, the boxes'
    // palette at work, the colouring's first flutter palette (a group on its way), the steps taken,
    // and whether the patches are in the bitmap yet
    protected var _wipe as Number = -1;
    protected var _parts as Array<BitmapResource?> = [null, null, null, null, null] as Array<BitmapResource?>;
    protected var _turn as Array<Number>? = null;
    protected var _lit as Array<Number>? = null;
    protected var _turned as Number = 0;
    protected var _swapped as Boolean = false;

    // The motion at a wake: owed since the wake, ms into it (-1: none), and the palette at work
    protected var _stirs as Boolean = false;
    protected var _moves as Boolean = true;    // the setting has it on, as last read (moves)
    protected var _asked as Boolean = false;   // and whether it has been read since it may have changed
    protected var _stir as Number = -1;
    protected var _stirred as Array<Number>? = null;

    // The pins going in and out: the colouring whose palettes by depth are held (-1: none), those, and
    // the colouring before's with the pins home, while the one goes over into the other
    protected var _runsOf as Number = -1;
    protected var _runs as Array<Array<Number> >? = null;
    protected var _home as Array<Number>? = null;
    protected var _was as Number = 0;          // the colouring a hold leaves

    // Standby's patches as last drawn, and which digit each is
    protected var _asleep as Array<BitmapResource?> = [null, null, null, null, null] as Array<BitmapResource?>;
    protected var _asleepAt as Array<Number> = [-1, -1, -1, -1, -1] as Array<Number>;

    // The colouring's or the look's name after a hold, and when it was held
    protected var _name as String? = null;
    protected var _named as Number = 0;
    // Its words (nameFonts). Where words do not grow (Lib.Size.grow 1 or less: the fēnix 8 at its
    // default text size), FONT_XTINY on one line, as the face has always drawn it. Where they grow,
    // sized for the wrist: Roboto at FONT_XTINY's 37 px of the fēnix 8 (a height in pixels, the same
    // quantity as getVectorFont's :size for Roboto) grown to at most NAME_MOST, then the fēnix 8's pixels,
    // then FONT_XTINY, the size it had before; made at the first hold, never in a frame. The name as
    // set out for its room (setOut): its lines and their font, for the name they were set out for.
    protected const NAME = 0.0815;
    protected const NAME_MOST = 0.11;
    protected var _nameFonts as Array<FontType>? = null;
    protected var _nameFor as String? = null;
    protected var _nameLines as Array<String> = [] as Array<String>;
    protected var _nameFont as FontType = Graphics.FONT_XTINY;
    protected var _nameWide as Number = 0;     // its longest line's width

    function initialize() {
        WatchFace.initialize();
        _log = new Lib.Timing.Log("Leaflight");
        _pacer = new Lib.Motion.Pacer(FRAME, MOST_FRAMES);
        _burnIn = Lib.Aod.required();
        Looks.started();
        _look = chosen();
        memory("at the start");
    }

    // What the face holds of its 128 KB, for the log
    (:debug)
    function memory(when as String) as Void {
        var stats = System.getSystemStats();
        Lib.Timing.say("Leaflight: memory " + when + ": " + stats.usedMemory + " of " + stats.totalMemory + " bytes, " + stats.freeMemory + " free");
    }

    (:release)
    function memory(when as String) as Void {
    }

    function onLayout(dc as Dc) as Void {
        _w = dc.getWidth();
        _boxes = Face.boxes(_w);
    }

    // ----------------------------------------------------------- settings

    // The palette as set: the look, and in your settings the colouring
    // (Looks). The phone app's list, the watch's menu, the editor and the
    // hold all write the same two settings.
    function chosen() as Number {
        _day = Looks.day();
        return Looks.palette();
    }

    // Past midnight: the colouring of a new day, where the look is a new one each day. The face may run for
    // days, and took it only at a start or a settings change (the opus review, 2026-12-23). Asked in a frame
    // awake with nothing moving, before the time is drawn, so the first look of the day has it; the store is
    // read only when the day has turned.
    protected function newDay() as Void {
        if (_day == Looks.day() || _fixed || _held || _plain || _flutter >= 0 || _wipe >= 0 || _stir >= 0 || page() != null) {
            return;
        }
        var look = chosen();
        if (look != _look) {
            _look = look;
            _rest = null;
        }
    }

    // A colouring or a look chosen anywhere but by a hold: there at once
    function reloadSettings() as Void {
        commit();
        _asked = false;
        if (_stir >= 0 && !moves()) {
            endStir();
        }
        var look = chosen();
        if (look != _look) {
            endFlutter();
            endStir();
            _look = look;
            _rest = null;
        }
    }

    // The phone app or the menu on the watch changed the settings
    function changedOnPhone() as Void {
        commit();
        Looks.changedOnPhone();
        reloadSettings();
    }

    // The watch face editor did
    function changedInEditor() as Void {
        commit();
        Looks.changedInEditor();
        reloadSettings();
    }

    // ------------------------------------- more than the time (a class's)

    // The ground has been drawn into the bitmap again: whatever else was in it is gone
    protected function composed() as Void {
    }

    // A frame at rest: draw into the bitmap what is owed. True while more is.
    protected function extras(map as Graphics.BufferedBitmap) as Boolean {
        return false;
    }

    // Whether anything is owed to the bitmap
    protected function owes() as Boolean {
        return false;
    }

    // A frame's bitmap is on the screen in `palette` (one being changed, if `moving`): whatever a class
    // copies over it
    protected function over(dc as Dc, map as Graphics.BufferedBitmap, palette as Array<Number>, moving as Boolean) as Void {
    }

    // When the settings were last asked for (System.getTimer), and for how many ms that does in a motion
    protected const ASK = 600000;
    protected var _heard as Number = 0;

    // A start's first frame has decoded the digits, and its second, which has the ground, draws them again: they
    // are held between the two, not decoded twice
    protected var _started as Array<BitmapResource?> = [null, null, null, null, null] as Array<BitmapResource?>;
    protected var _startedAt as Array<Number> = [-1, -1, -1, -1, -1] as Array<Number>;
    // The ground was drawn in this frame, which is enough for one: whatever else is to be loaded waits
    protected var _laid as Boolean = false;

    // The day, looked at each minute. The first colouring goes with its light (Hours), and the look that is a new
    // colouring each day has the new one at midnight. The watch's own sunrise and sunset are asked for in a frame that is
    // not lighting the face.
    protected var _light as Number = -1;
    protected var _lightAt as Number = -1;

    protected function followDay() as Void {
        if (!_awake || _flutter >= 0 || _wipe >= 0 || (early() && _look != 0) || (_woke && _late)) {
            return;
        }
        if (!early() && Hours.due()) {
            Hours.ask();
            _lightAt = -1;
        }
        if (_lightAt == _minute) {
            return;
        }
        if (!early()) {
            newDay();
        }
        _lightAt = early() ? -1 : _minute;
        var light = Hours.colouring();
        if (light != _light) {
            _light = light;
            if (_look == 0) {
                _rest = null;
            }
        }
    }

    // A start's or a wake's first frame, or one of a wake's that found a new minute (_late). Never in the watch's own
    // face editor, where a frame is all of it: the day's light is asked for in it too
    protected function early() as Boolean {
        return (_first || _woke || _late) && !Lib.Editor.on;
    }

    // A wake that finds a new minute. The new digit's picture takes the watch some 300 ms to fetch after a sleep (the fēnix
    // 8's own log, 24 December), and the face stood dark until it had. So the first frame is what the bitmap has, the old
    // digit's pixels in the ground's colours, and the new one as standby would show it, drawn as lines (Face.BONES); its
    // picture is fetched in the frame after, one digit a frame. True while the bitmap is behind the time. (Not in the
    // watch's own face editor, where no frame after comes: the digits are fetched in the one there is.)
    protected var _late as Boolean = false;

    protected function tardy() as Boolean {
        if (_plain || _map == null || _ref == null || _owing || _flutter >= 0 || _wipe >= 0 || page() != null || Lib.Editor.on) {
            return false;
        }
        var some = false;
        for (var p = 0; p < PLACES; p++) {
            if (_drawn[p] == -2) {
                return false;
            }
            some = some || _want[p] != _drawn[p];
        }
        return some;
    }

    // The bitmap in such a frame: as it is in the first (`waking`), then with one digit more; a place that fills or empties
    // has the ground drawn again, and with it all of them
    protected function behind(waking as Boolean) as Graphics.BufferedBitmap? {
        var map = _map;
        if (waking || map == null) {
            return map;
        }
        var next = -1;
        for (var p = 0; p < PLACES; p++) {
            if (_want[p] != _drawn[p]) {
                if (_want[p] < 0 || _drawn[p] < 0) {
                    _late = false;
                    return scene(false);
                }
                next = p;                    // the minutes' last digit first: it is the one that is looked for
            }
        }
        if (next >= 0) {
            try {
                map.setPalette(canon());
                map.getDc().drawBitmap(_boxes[next * 2], _boxes[next * 2 + 1], needed(picture(Face.patch(next, _want[next], false))));
                _drawn[next] = _want[next];
            } catch (e) {                    // no room for it: asked for again as any other, which gives up softly
                _late = false;
                return scene(false);
            }
        }
        _late = tardy();
        return map;
    }

    // Each old digit's box over the face, its pixels in the ground's colours
    protected function without(dc as Dc, map as Graphics.BufferedBitmap) as Void {
        var rest = rest();
        var hid = rest.slice(0, null);
        var n = Face.GROUP;
        for (var g = 0; g < Face.GROUPS; g++) {
            var c = rest[Face.GROUND + g * n + Face.USUAL[g]];
            for (var i = Face.FIGURE + g * n; i < Face.FIGURE + g * n + n; i++) {
                hid[i] = c;
            }
        }
        for (var i = Face.LEFT; i < Face.LEFT + Face.LEFTS; i++) {
            hid[i] = rest[Face.WALL];        // and what a digit has besides that the ground never has
        }
        map.setPalette(hid);
        var cells = Face.cells(_w);
        for (var p = 0; p < PLACES; p++) {
            if (_drawn[p] >= 0 && _want[p] != _drawn[p]) {
                dc.setClip(_boxes[p * 2], _boxes[p * 2 + 1], cells[p * 4 + 2], cells[p * 4 + 3]);
                dc.drawBitmap(0, 0, map);
            }
        }
        dc.clearClip();
        map.setPalette(rest);
    }

    // Each new digit that is not in the bitmap yet, as lines
    protected function lined(dc as Dc) as Void {
        if (!_late) {
            return;
        }
        dc.setColor(rest()[Face.INK], Graphics.COLOR_TRANSPARENT);
        for (var p = 0; p < PLACES; p++) {
            if (_want[p] >= 0 && _want[p] != _drawn[p]) {
                strokes(dc, p, 0, 0);
            }
        }
    }

    // The digit a place wants, as lines, so far aside
    protected function strokes(dc as Dc, p as Number, dx as Number, dy as Number) as Void {
        var cells = Face.cells(_w);
        var k = _w / 1000.0;
        var left = cells[p * 4] + dx;
        var top = cells[p * 4 + 1] + dy;
        var bones = Face.BONES[_want[p]];
        var x = 0.0;
        var y = 0.0;
        dc.setPenWidth(Face.THIN * _w);
        dc.setAntiAlias(true);
        for (var i = 0; i < bones.size(); i++) {
            var at = bones[i].abs();
            var x1 = left + (at / 1000 - 100) * k;
            var y1 = top + (at % 1000 - 100) * k;
            if (bones[i] > 0) {
                dc.drawLine(x, y, x1, y1);
            } else if (i + 1 == bones.size() || bones[i + 1] < 0) {
                dc.fillRectangle(x1 - 0.0122 * _w, y1 - 0.0092 * _w, 0.0244 * _w, 0.0184 * _w);
            }
            x = x1;
            y = y1;
        }
        dc.setAntiAlias(false);
        dc.setPenWidth(1);
    }

    // The watch may ask for a standby frame with its screen lit already, on the way to a wake: a new minute's digit is lines
    // there too, for its picture would hold the wake up. Not in a sleep's own first frame, which nobody waits for.
    protected var _dozed as Boolean = false;

    protected function hurried() as Boolean {
        return _dozed && page() == null && (System has :getDisplayMode) && System.getDisplayMode() == System.DISPLAY_MODE_HIGH_POWER;
    }

    // For the tests: whether it is behind, and what digit a place has in the bitmap
    function behindTime() as Boolean {
        return _late;
    }

    function holds(p as Number) as Number {
        return _drawn[p];
    }

    // A picture with its place in the pool taken, or null where the pool has none: get() is what asks for it, and what
    // throws, not the loading
    protected function pictured(id as ResourceId) as BitmapResource? {
        try {
            var one = WatchUi.loadResource(id);
            var it = (one instanceof Graphics.BitmapReference) ? one.get() : one;
            return (it instanceof WatchUi.BitmapResource) ? it : null;
        } catch (e) {
            say("Leaflight: no room for a picture");
        }
        return null;
    }

    // Whether a minute's change that fills or empties a place, and so needs the ground drawn again, is this face's
    // to make over its frames; and whether the one running is such a one
    protected var _whole as Boolean = false;

    protected function sweeps() as Boolean {
        return false;
    }

    // Whether a new minute and a hold are to be there at once: a face whose setting stills them
    protected function calm() as Boolean {
        return false;
    }

    // An awake frame's last: what this face draws over the picture, `step` ms after the frame before it. True while
    // it moves. Not in a start's or a wake's first frame (`lighting`) if it costs anything.
    protected function also(dc as Dc, map as Graphics.BufferedBitmap, step as Number, lighting as Boolean) as Boolean {
        return false;
    }

    // And over all of it, in the frame's palette: a face's readings. True while something of theirs is owed.
    protected function atop(dc as Dc, palette as Array<Number>, lighting as Boolean) as Boolean {
        return false;
    }

    // Standby's own, shifted as the time is
    protected function asleep(dc as Dc, dx as Number, dy as Number) as Void {
    }

    // A press and hold at (x, y) that was for something on the face, not the face
    function pressed(x as Number, y as Number) as Boolean {
        return false;
    }

    // The watch face editor's slot (a complication's id) of a reading's place at (x, y), or null: a
    // face with readings has them (an editor's tap picks one)
    function slotAt(x as Number, y as Number) as Number? {
        return null;
    }

    function look() as Number {
        return _look;
    }

    // ------------------------------------------------------------ the time

    (:live)
    protected function page() as Array<Number or Boolean>? {
        return null;
    }

    // The sample builds' page (Sample.mc) in place of the clock
    (:sample)
    protected function page() as Array<Number or Boolean>? {
        return Sample.PAGE;
    }

    protected function readTime() as Void {
        var page = page();
        if (page != null) {
            _want = Rings.places(page[0] as Number, page[1] as Number, page[2] as Boolean);
            _minute = page[1] as Number;
            if (page.size() > 7 && (page[7] as Number) == -3) {
                // the sample's minute that changes every two seconds
                _minute += System.getTimer() / 2000 % 2;
                _want = Rings.places(page[0] as Number, _minute, page[2] as Boolean);
            }
            var look = page[5] as Number;
            if (look >= 0 && look != _look && _flutter < 0) {
                _look = look;
                _rest = null;
            }
            return;
        }
        if (_fixed) {
            return;
        }
        var clock = System.getClockTime();
        // the settings as last known: asked after a pause (a wake, a standby minute) the watch takes 170 to 190 ms to
        // answer (the estimate, 2026-12-19: every wake and standby frame over budget by it); an ordinary awake
        // frame asks afresh (onUpdate), so a change to 12 or 24 hours shows within seconds of looking
        // (flag: a start's first frame has it as kept from the last run, without asking at all)
        _want = Rings.places(clock.hour, clock.min, !Lib.Device.flag(Lib.Device.IS24));
        _minute = clock.min;
    }

    // For the tests: this time, in this colouring
    function show(hour as Number, minute as Number, twelve as Boolean, look as Number) as Void {
        _fixed = true;
        _want = Rings.places(hour, minute, twelve);
        _minute = minute;
        if (look != _look) {
            endFlutter();
            endStir();
            _look = look;
            _rest = null;
        }
    }

    // For the tests: a changed digit turns though no timer runs
    function setMoving(on as Boolean) as Void {
        _forced = on;
    }

    function comingDown() as Boolean {
        return _wipe >= 0;
    }

    // Whether the face has fallen back to its pictures as they are (no room for the bitmap, or a picture
    // that would not go into it: one made in other colours than the palettes' own)
    function plain() as Boolean {
        return _plain;
    }

    // Whether the ground is still owed to the bitmap (a start's first frame leaves it to the next)
    function owing() as Boolean {
        return _owing;
    }

    function setAwake(awake as Boolean) as Void {
        _awake = awake;
        _burnIn = true;
        _still = true;
        _pacer.setStill();
    }

    // -------------------------------------------------------- the pictures

    protected function colours(id as ResourceId) as Array<Number> {
        return WatchUi.loadResource(id) as Array<Number>;
    }

    // A picture, or null where the graphics pool has no room for it: get() decodes it into the pool, shared with
    // whatever ran before, and answers null or throws when the pool is short; drawn as the reference loadResource
    // gives, it was decoded by the drawing, which threw there instead. Held, what get() gives stays in the pool.
    protected function picture(id as ResourceId) as BitmapResource? {
        var got = null;
        try {
            got = WatchUi.loadResource(id);
            if (got instanceof Graphics.BitmapReference) {
                got = (got as Graphics.BitmapReference).get();
            }
        } catch (e) {
            got = null;
        }
        return (got instanceof WatchUi.BitmapResource) ? got as BitmapResource : null;
    }

    // The same for the bitmap, which goes without it only whole: scene() then draws the pictures as they are
    protected function needed(got as BitmapResource?) as BitmapResource {
        if (got == null) {
            throw new Lang.Exception();
        }
        return got;
    }

    // The ground's picture
    protected function ground() as BitmapResource? {
        return picture(Face.ground());
    }

    protected function rest() as Array<Number> {
        var rest = _rest;
        if (rest == null) {
            rest = colours(Face.rest(_look));
            _rest = rest;
        }
        return rest;
    }

    protected function canon() as Array<Number> {
        var canon = _canon;
        if (canon == null) {
            canon = colours(Face.canon());
            _canon = canon;
        }
        return canon;
    }

    // The bitmap with the time in it, in the pictures' own colours or any
    // palette (the caller hands it one before drawing it); null where the
    // watch has no room for it. `moving`: a digit that changed may come
    // down its box over the next frames.
    protected function scene(moving as Boolean) as Graphics.BufferedBitmap? {
        if (_plain) {
            return null;
        }
        var map = _map;
        if (map == null || _ref == null) {   // the reference keeps the bitmap in the pool
            try {
                var ref = Graphics.createBufferedBitmap({:width => _w, :height => _w, :palette => canon(), :colorDepth => 8});
                var b = ref.get();
                if (b instanceof Graphics.BufferedBitmap) {
                    map = b;
                    _ref = ref;
                    _map = b;
                }
            } catch (e) {
                map = null;
            }
            if (map == null) {
                _plain = true;
                _canon = null;
                say("Leaflight: no room for the bitmap; the pictures as they are");
                return null;
            }
            _drawn = [-2, -2, -2, -2, -2] as Array<Number>;
        }
        if (_wipe >= 0) {
            return map;                      // the digits coming down are drawn as the frame is
        }
        if (_owing && !_bare) {
            _drawn = [-2, -2, -2, -2, -2] as Array<Number>;       // the ground now, and the time over it again
        }
        var whole = false;                   // a place filled or emptied, or nothing drawn yet: the ground again
        var some = false;
        for (var p = 0; p < PLACES; p++) {
            if (_want[p] != _drawn[p]) {
                some = true;
                if (_drawn[p] == -2 || (_want[p] < 0) != (_drawn[p] < 0)) {
                    whole = true;
                }
            }
        }
        if (!some) {
            return map;
        }
        try {
            if ((whole && !sweeps()) || !moving) {
                map.setPalette(canon());
                var bdc = map.getDc();
                if (whole) {
                    if (_bare) {
                        // A start's first frame is the time's alone: its patches on black. The ground is a
                        // picture the size of the screen, and loading it with them made that frame 626 and
                        // 658 ms on the fēnix 8 (Weave, 2026-12-18), against 300 at most.
                        bdc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
                        bdc.clear();
                        _owing = true;
                    } else {
                        bdc.drawBitmap(0, 0, needed(ground()));
                        _laid = true;
                        endStir();           // a wake's motion shows no reading put back: over, they are (10:00 and 1:00 on a 12-hour watch)
                        composed();
                        _owing = false;
                    }
                }
                for (var p = 0; p < PLACES; p++) {
                    if (_want[p] >= 0 && (whole || _want[p] != _drawn[p])) {
                        var kept = _started[p];
                        if (kept == null || _startedAt[p] != _want[p]) {
                            kept = needed(picture(Face.patch(p, _want[p], false)));
                        }
                        bdc.drawBitmap(_boxes[p * 2], _boxes[p * 2 + 1], kept);
                        _started[p] = _bare ? kept : null;
                        _startedAt[p] = _want[p];
                    }
                    _drawn[p] = _want[p];
                }
            } else {
                for (var p = 0; p < PLACES; p++) {
                    _parts[p] = (_want[p] >= 0 && (whole || _want[p] != _drawn[p])) ? needed(picture(Face.patch(p, _want[p], false))) : null;
                }
                if (Face.DEPTHS == 0 && !sweeps()) {
                    _lit = (WatchUi.loadResource(Face.lifts(_look)) as Array<Array<Number> >)[0];
                }
                _whole = whole;
                _turn = rest().slice(0, null);
                _turned = 0;
                _swapped = false;
                _wipe = 0;
            }
        } catch (e) {
            // a picture that would not go into the bitmap: as they are
            _plain = true;
            _map = null;
            _ref = null;
            _wipe = -1;
            say("Leaflight: the pictures not drawn into the bitmap; as they are");
            return null;
        }
        return map;
    }

    (:debug)
    protected function say(line as String) as Void {
        Lib.Timing.say(line);
    }

    (:release)
    protected function say(line as String) as Void {
    }

    // ---------------------------------------------------------- the flutter

    // A press and hold at (x, y): the next colouring or look, by way of
    // the flutter, and its name for a moment
    function press(x as Number, y as Number) as Void {
        commit();                            // an earlier hold's, its flutter still running
        nameFonts();
        var next = (_look + 1) % Face.LOOKS;
        if (page() == null) {                // a capture's flutter leaves the settings alone
            var to = Looks.after(Lib.Look.mode(), Looks.colour());
            next = Looks.index(to[0], to[1], Lib.Look.today());
            _name = Looks.titleOf(to[0], to[1], Face.names());
            _named = System.getTimer();
            _held = true;
        } else {
            _name = Looks.titleOf(Lib.Look.YOURS, next, Face.names());
        }
        if (_plain || _map == null || !_awake || calm()) {
            endWipe();
            endFlutter();
            _look = next;
            _rest = null;
            commit();
            return;
        }
        endWipe();
        if (Face.DEPTHS > 0) {
            // sinking already, for a hold just before: on from where the pins are, in the colouring they have
            var at = 0;
            if (_flutter >= 0) {
                at = Sink.again(_flutter);
                if (_flutter >= Sink.DOWN) {
                    _was = _look;
                }
            } else {
                _was = _look;
            }
            endFlutter();
            _work = rest().slice(0, null);
            _from = (_was == _look) ? rest() : null;
            _look = next;
            _rest = colours(Face.rest(next));
            _flutter = at;
            return;
        }
        var from = rest();
        var stirred = _stirred;
        if (_stir >= 0 && stirred != null) {
            from = stirred;                  // the motion at a wake is cut short: from the colours as they are
        }
        endStir();
        _from = from;
        _work = from.slice(0, null);         // the old colouring, to be changed group by group
        _newLifts = WatchUi.loadResource(Face.lifts(next)) as Array<Array<Number> >;
        _look = next;
        _rest = colours(Face.rest(next));
        _flutter = 0;
        _gone = 0;
        _others = false;
    }

    // A slow frame's parts, for the log: each step's ms as the frame goes (mark), written with the
    // frame's line when it took SLOW or more (marked); timed is a step's end. A development build's only.
    (:debug)
    protected var _marks as String = "";
    (:debug)
    protected var _markAt as Number = 0;

    (:debug)
    protected function timed(what as String) as Void {
        var now = System.getTimer();
        var took = now - _markAt;
        if (took >= 4) {
            _marks += " " + what + " " + took;
        }
        _markAt = now;
    }

    (:release)
    protected function timed(what as String) as Void {
    }

    (:debug)
    protected function marking(started as Number) as Void {
        _marks = "";
        _markAt = started;
    }

    (:release)
    protected function marking(started as Number) as Void {
    }

    (:debug)
    protected function marked(started as Number) as Void {
        if (System.getTimer() - started >= 100 && _marks.length() > 0) {
            _log.note("Leaflight: the frame's parts:" + _marks);
        }
    }

    (:release)
    protected function marked(started as Number) as Void {
    }

    // A frame of a run, begun at `at`: counted, for the log
    (:debug)
    protected function ran(at as Number) as Void {
        if (_ran == 0) {
            _began = at;
        } else if (at - _last > _longest) {
            _longest = at - _last;
        }
        _last = at;
        _ran++;
    }

    // The frame begun at `at` is done: what it took, if it was one of a run's
    (:debug)
    protected function spent(at as Number) as Void {
        if (_ran > 0) {
            var took = System.getTimer() - at;
            _spent += took;
            if (took > _dearest) {
                _dearest = took;
            }
        }
    }

    (:release)
    protected function spent(at as Number) as Void {
    }

    (:release)
    protected function ran(at as Number) as Void {
    }

    // The run is over: how it went, in the log
    (:debug)
    protected function ranOut(what as String) as Void {
        if (_ran > 1) {
            Lib.Timing.say("Leaflight: " + what + ": " + _ran + " frames in " + (_last - _began) + " ms, the longest wait " + _longest + " ms, "
                + (_spent / _ran) + " ms a frame's own work, " + _dearest + " at most");
        }
        _ran = 0;
        _longest = 0;
        _spent = 0;
        _dearest = 0;
    }

    (:release)
    protected function ranOut(what as String) as Void {
    }

    // A hold's settings written (Looks.held steps them as press did)
    function commit() as Void {
        if (_held) {
            _held = false;
            Looks.held();
        }
    }

    protected function endFlutter() as Void {
        if (_flutter >= 0) {
            ranOut("a flutter");             // however it ended: one cut short must not run on into the next one's count
        }
        _flutter = -1;
        _work = null;
        _from = null;
        _newLifts = null;
        endRuns();
    }

    // ------------------------------------------- the pins going in and out

    protected function endRuns() as Void {
        _runs = null;
        _runsOf = -1;
        _home = null;
    }

    // The palette `t` ms into the pins' going home in the colouring `old` and
    // coming out in `next`, into `to`. One colouring's palettes are held at a time:
    // they are some 10 KB of the face's memory.
    protected function sunk(to as Array<Number>, t as Number, old as Number, next as Number) as Void {
        var want = (t < Sink.DOWN) ? old : next;
        var runs = _runs;
        if (runs == null || _runsOf != want) {
            _home = (runs != null) ? runs[Face.DEPTHS - 1] : null;
            _runs = null;                    // let go before the next are loaded, and not by the field alone: this held
            runs = null;                     // them through the loading, 10 KB that a face with readings may not have
            runs = WatchUi.loadResource(Face.lifts(want)) as Array<Array<Number> >;
            runs.addAll(WatchUi.loadResource(Face.lifts(want + Face.PALETTES)) as Array<Array<Number> >);
            _runs = runs;
            _runsOf = want;
            memory("with the pins' depths held");
        }
        var home = _home;
        var n = Face.CLASSES;
        if (t >= Sink.DOWN && t < Sink.DOWN + Sink.HOME) {
            var last = runs[Face.DEPTHS - 1];
            blend(to, (home != null) ? home : last, last, 0, n, (t - Sink.DOWN) * 128 / Sink.HOME);
            return;
        }
        var x = Sink.depth(t) * Face.DEPTHS / 8;     // 128ths of a step
        var i = x >> 7;
        if (i > Face.DEPTHS - 1) {
            i = Face.DEPTHS - 1;
        }
        // a depth's palette: at rest, then the lifts
        blend(to, (i > 0) ? runs[i - 1] : colouring(want), runs[i], 0, n, x - (i << 7));
    }

    // A colouring's palette at rest: the one worn, or a hold's old one, kept as it was
    protected function colouring(look as Number) as Array<Number> {
        var from = _from;
        if (look == _look) {
            return rest();
        }
        if (from == null) {
            from = colours(Face.rest(look));
            _from = from;
        }
        return from;
    }

    function fluttering() as Boolean {
        return _flutter >= 0;
    }

    // For the tests and the sample page: this far into a flutter
    function flutterAt(ms as Number) as Void {
        _flutter = ms;
    }

    // `n` colours from `at` blended into `to`: `k` of 128 of the way from a's to b's, each channel
    // (two channels at a time: 128 keeps the products within a Number)
    protected function blend(to as Array<Number>, a as Array<Number>, b as Array<Number>, at as Number, n as Number, k as Number) as Void {
        var u = 128 - k;
        for (var i = at; i < at + n; i++) {
            var x = a[i];
            var y = b[i];
            to[i] = ((((x & 0xFF00FF) * u + (y & 0xFF00FF) * k) >> 7) & 0xFF00FF) | ((((x & 0x00FF00) * u + (y & 0x00FF00) * k) >> 7) & 0x00FF00);
        }
    }

    // How long a flutter takes
    function flutterLasts() as Number {
        return (Face.DEPTHS > 0) ? Sink.LASTS : FLUTTER + (Face.SETTLE - 1) * 270;
    }

    // How long a changed minute's digits take
    function turnLasts() as Number {
        return (Face.DEPTHS > 0) ? Sink.LASTS : TURN;
    }

    // A frame of the flutter: each group as far over as it is by now. True while it runs.
    protected function drawFlutter(dc as Dc, map as Graphics.BufferedBitmap) as Boolean {
        var lifts = _newLifts;
        var from = _from;
        var work = _work;
        var rest = rest();
        var total = flutterLasts();
        var t = _flutter;
        if (Face.DEPTHS > 0 && work != null && t < total) {
            sunk(work, t, _was, _look);
            map.setPalette(work);
            dc.drawBitmap(0, 0, map);
            return true;
        }
        if (lifts == null || from == null || work == null || t >= total) {
            endFlutter();
            map.setPalette(rest);
            dc.drawBitmap(0, 0, map);
            return false;
        }
        var lit = lifts[0];
        var groups = Face.GROUPS;
        var n = Face.GROUP;
        var each = total * EACH / 100;
        var half = each / 2;
        // g == groups is what is no group's (the cloth, the bed): it goes over in the middle of it all
        for (var g = _gone; g <= groups; g++) {
            if (g == groups && _others) {
                break;
            }
            var start = (g < groups) ? total * SPREAD / 100 * g / (groups - 1) : (total - each) / 2;
            var at = t - start;
            if (at <= 0) {
                continue;
            }
            var a = from;
            var b = lit;
            var k = 128;
            if (at >= each) {
                a = rest;                    // wholly over: the new colouring's own, once
                b = rest;
                if (g < groups) {
                    _gone = g + 1;
                } else {
                    _others = true;
                }
            } else {
                // by way of the lit palette: to it over the first half, from it over the second, eased
                var x = ((at < half) ? at : at - half) * 128 / half;
                k = x * x * (384 - 2 * x) / 16384;
                if (at >= half) {
                    a = lit;
                    b = rest;
                }
            }
            if (g < groups) {
                blend(work, a, b, Face.GROUND + g * n, n, k);
                blend(work, a, b, Face.FIGURE + g * n, n, k);
            } else {
                var others = Face.FIGURE + groups * n + Face.EDGES;
                blend(work, a, b, others, Face.CLASSES - others, k);
            }
        }
        Wake.edges(work, null);              // the numerals' edges, where a face has classes for them, as their groups
        map.setPalette(work);
        dc.drawBitmap(0, 0, map);
        return true;
    }

    // ------------------------------------------------ the motion at a wake

    // Whether the setting has the motion on (a wake's, or the pins going in and out): read once, and again after a change
    protected function moves() as Boolean {
        if (!_asked) {
            _asked = true;
            _moves = true;
            try {
                var m = Application.Properties.getValue(MOTION);
                _moves = !(m instanceof Number) || m != 0;
            } catch (e) {
                _moves = true;
            }
        }
        return _moves;
    }

    protected function beginStir() as Void {
        _stirs = false;
        _stirred = rest().slice(0, null);
        _stir = 0;
    }

    protected function endStir() as Void {
        if (_stir >= 0) {
            ranOut("the motion at a wake");
            memory("after it");
        }
        _stirs = false;
        _stir = -1;
        _stirred = null;
    }

    // A frame of it. True while it runs.
    protected function drawStir(dc as Dc, map as Graphics.BufferedBitmap) as Boolean {
        var work = _stirred;
        if (work == null || _stir >= Face.WAKE) {
            endStir();
            map.setPalette(rest());
            dc.drawBitmap(0, 0, map);
            return false;
        }
        Wake.frame(work, rest(), _stir);
        map.setPalette(work);
        dc.drawBitmap(0, 0, map);
        return true;
    }

    // For the tests: whether it runs, and a wake's one owed though nothing woke
    function stirring() as Boolean {
        return _stir >= 0;
    }

    function stirs() as Void {
        _stirs = Face.WAKE > 0 && (!_asked || _moves);       // not yet read: asked once the time is lit
    }

    // The name a hold gave, across the middle for a moment. True while it shows.
    protected function named(dc as Dc) as Boolean {
        var name = _name;
        if (name == null) {
            return false;
        }
        if (System.getTimer() - _named >= Lib.Look.SHOWN && !_still && page() == null) {
            _name = null;
            return false;
        }
        var lines = _nameLines;
        var from = _nameFor;
        if (from == null || !from.equals(name)) {
            lines = setOut(dc, name);        // once a name, not every frame
        }
        var w = _w;
        var font = _nameFont;
        var h = Graphics.getFontHeight(font);
        var n = lines.size();
        var wide = _nameWide + h;
        var top = (w - n * h) / 2;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.fillRoundedRectangle((w - wide) / 2, top - 2, wide, n * h + 4, h / 2 + 2);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < n; i++) {
            dc.drawText(w / 2, top + i * h, font, lines[i], Graphics.TEXT_JUSTIFY_CENTER);
        }
        return true;
    }

    function naming() as String? {
        return _name;
    }

    // The name's fonts, the largest first. Where words do not grow, FONT_XTINY alone, as it was. Where
    // they grow: sized for the wrist (Lib.Fmt.wordFont), the fēnix 8's pixels (wordFloor), and last
    // FONT_XTINY, the size it had before. Made at the first hold, which is not a frame, and kept.
    function nameFonts() as Array<FontType> {
        var fonts = _nameFonts;
        if (fonts == null) {
            fonts = [Graphics.FONT_XTINY] as Array<FontType>;
            if (Lib.Size.grow(_w) > 1.0) {
                fonts = [Lib.Fmt.wordFont("RobotoRegular", _w, NAME, NAME_MOST, Graphics.FONT_XTINY),
                         Lib.Fmt.wordFloor("RobotoRegular", _w, NAME, NAME_MOST, Graphics.FONT_XTINY),
                         Graphics.FONT_XTINY] as Array<FontType>;
            }
            _nameFonts = fonts;
        }
        return fonts;
    }

    // The name set out across the middle of the round screen, in the first of its grown fonts that
    // fits the screen's width there (nameRoom): on one line, or where that font does not fit on one,
    // on two, broken at the space nearest its middle (a long colouring's name on a 416, 390 or 360 px
    // watch). Where neither fits, and wherever words do not grow, the last, FONT_XTINY, on one line, as
    // the face has always drawn it. Its lines; the font is kept with them.
    function setOut(dc as Dc, name as String) as Array<String> {
        var fonts = nameFonts();
        var last = fonts.size() - 1;
        var lines = [name] as Array<String>;
        var font = fonts[last];
        var cut = breakAt(name);
        var two = lines;
        if (cut > 0) {
            two = [name.substring(0, cut) as String, name.substring(cut + 1, name.length()) as String] as Array<String>;
        }
        for (var i = 0; i < last; i++) {
            var high = Graphics.getFontHeight(fonts[i]);
            if (dc.getTextWidthInPixels(name, fonts[i]) <= nameRoom(high, 1)) {
                font = fonts[i];
                break;
            }
            if (cut > 0 && widest(dc, two, fonts[i]) <= nameRoom(high, 2)) {
                lines = two;
                font = fonts[i];
                break;
            }
        }
        _nameFor = name;
        _nameLines = lines;
        _nameFont = font;
        _nameWide = widest(dc, lines, font);
        return lines;
    }

    // The widest of `lines` in `font`, in pixels
    protected function widest(dc as Dc, lines as Array<String>, font as FontType) as Number {
        var wide = 0;
        for (var i = 0; i < lines.size(); i++) {
            var lw = dc.getTextWidthInPixels(lines[i], font);
            wide = (lw > wide) ? lw : wide;
        }
        return wide;
    }

    // The room for a line of the name, `lines` lines of `high` px across the middle: the round
    // screen's width at the top of its first line (Lib.Size.chord), less a quarter of a line's height
    // at each end. The patch behind it is black, and may reach the rim.
    function nameRoom(high as Number, lines as Number) as Number {
        return Lib.Size.chord(_w, _w, (_w - lines * high) / 2, 0.0) - high / 2;
    }

    // The name's font as set out, for the tests
    function nameFont() as FontType {
        return _nameFont;
    }

    // Where to break a name: its space nearest the middle, or -1
    protected function breakAt(name as String) as Number {
        var chars = name.toCharArray();
        var mid = chars.size() / 2;
        var best = -1;
        for (var i = 0; i < chars.size(); i++) {
            if (chars[i] == ' ' && (best < 0 || (i - mid).abs() < (best - mid).abs())) {
                best = i;
            }
        }
        return best;
    }

    // ---------------------------------------------------- a minute's digits

    // The new patches into the bitmap
    protected function swap() as Void {
        var map = _map;
        if (map != null && !_swapped) {
            try {
                map.setPalette(canon());
                var bdc = map.getDc();
                for (var p = 0; p < PLACES; p++) {
                    var part = _parts[p];
                    if (part != null) {
                        bdc.drawBitmap(_boxes[p * 2], _boxes[p * 2 + 1], part);
                    }
                }
            } catch (e) {
                _owing = true;
            }
        }
        _swapped = true;
    }

    protected function endWipe() as Void {
        if (_wipe < 0) {
            return;
        }
        swap();
        ranOut("a minute's digits");
        for (var p = 0; p < PLACES; p++) {
            _parts[p] = null;
            _drawn[p] = _want[p];
        }
        _wipe = -1;
        _turn = null;
        _lit = null;
        endRuns();
    }

    // A frame of the digits changing: the steps due by now taken in the
    // boxes' palette, and each changed box copied in it over the face at
    // rest. True while it runs.
    protected function drawWipe(dc as Dc, map as Graphics.BufferedBitmap) as Boolean {
        var rest = rest();
        var turn = _turn;
        var lit = _lit;
        var groups = Face.GROUPS;
        var steps = 2 * (groups + 1);
        if (Face.DEPTHS > 0 && turn != null && _wipe < Sink.LASTS) {
            sunk(turn, _wipe, _look, _look);
            if (_wipe >= Sink.DOWN + Sink.HOME / 2 && !_swapped) {
                swap();                      // every pin is home: the new digits go in unseen
            }
            boxed(dc, map, rest, turn);
            return true;
        }
        if (turn == null || lit == null || _wipe >= TURN) {
            endWipe();
            map.setPalette(rest);
            dc.drawBitmap(0, 0, map);
            return false;
        }
        var n = Face.GROUP;
        var due = _wipe * steps / TURN + 1;
        while (_turned < due && _turned < steps) {
            var k = _turned;
            if (k <= groups) {
                // away: group k lit on its way, the one before it in the ground's colours for it
                if (k < groups) {
                    var b = Face.FIGURE + k * n;
                    for (var i = 0; i < n; i++) {
                        turn[b + i] = lit[b + i];
                    }
                }
                if (k > 0) {
                    var b = Face.FIGURE + (k - 1) * n;
                    var a = Face.GROUND + (k - 1) * n;
                    for (var i = 0; i < n; i++) {
                        turn[b + i] = rest[a + i];
                    }
                }
                if (k == groups) {
                    swap();                  // nothing of the time shows in the boxes: the new digits go in unseen
                }
            } else {
                // and back, the last group away the first to return
                var j = k - groups - 1;
                var g = groups - 1 - j;
                if (j < groups) {
                    var b = Face.FIGURE + g * n;
                    for (var i = 0; i < n; i++) {
                        turn[b + i] = lit[b + i];
                    }
                }
                if (j > 0) {
                    var b = Face.FIGURE + (g + 1) * n;
                    for (var i = 0; i < n; i++) {
                        turn[b + i] = rest[b + i];
                    }
                }
            }
            _turned++;
        }
        Wake.edges(turn, null);
        boxed(dc, map, rest, turn);
        return true;
    }

    // The face at rest, and over it each changed box in the boxes' palette
    protected function boxed(dc as Dc, map as Graphics.BufferedBitmap, rest as Array<Number>, turn as Array<Number>) as Void {
        map.setPalette(rest);
        dc.drawBitmap(0, 0, map);
        map.setPalette(turn);
        for (var p = 0; p < PLACES; p++) {
            var part = _parts[p];
            if (part != null) {
                dc.setClip(_boxes[p * 2], _boxes[p * 2 + 1], part.getWidth(), part.getHeight());
                dc.drawBitmap(0, 0, map);
            }
        }
        dc.clearClip();
        map.setPalette(rest);
    }

    // ------------------------------------------------------------ drawing

    function onShow() as Void {
        _pacer.onShow();
    }

    function onHide() as Void {
        _pacer.onHide();
        endWipe();
        endFlutter();
        endStir();
        commit();
        _name = null;
    }

    function onEnterSleep() as Void {
        _awake = false;
        _dozed = false;
        _pacer.onEnterSleep();
        endWipe();
        endFlutter();
        endStir();
        commit();
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        Lib.Device.woke();                   // the wake's first frame draws with the watch's settings as held
        Lib.Editor.woke();                   // and a wake is the wrist again
        _awake = true;
        _woke = true;
        endStir();
        stirs();
        _pacer.onExitSleep();
        _log.wake();
        WatchUi.requestUpdate();
    }

    // A frame in the watch's own face editor begins here. Whatever was moving is over and done, for none of
    // its frames would come: a minute's digits are in, a hold's flutter is in its colouring and its settings
    // written, a wake's motion is at rest, and a hold's name, which only a later frame takes away, is gone.
    // And the watch's settings are asked afresh, where a start's first frame draws with those kept from the
    // last run: no frame after would put a 12 or a 24 hours right.
    protected function edited() as Void {
        endWipe();
        endFlutter();
        endStir();
        commit();
        _name = null;
        Lib.Device.settings();
    }

    // The sample page's standby, or its moment of a flutter
    protected function held() as Boolean {
        var page = page();
        return page != null && (page[3] as Boolean);
    }

    function onUpdate(dc as Dc) as Void {
        var started = System.getTimer();
        marking(started);
        var step = _pacer.step(started);
        var editing = Lib.Editor.on;         // the watch's own face editor has the face: this frame is all of it
        if (editing) {
            edited();
        }
        readTime();
        _late = _awake && !_first && (_late || _woke) && tardy();
        followDay();
        if ((!_awake && _burnIn) || held()) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            drawStandby(dc);
            _log.standby(started);
            return;
        }
        var lighting = (_first || _woke) && !editing;        // a start's first frame, or a wake's: the time at once, nothing coming down
        var starting = _first;
        var waking = _woke;
        var late = _late;                    // a wake that found a new minute: nothing but the time till it is all there
        _first = false;
        _woke = false;
        var page = page();
        if (page != null && (page[4] as Number) >= 0 && _flutter < 0 && _map == null) {
            // the sample's moment of a flutter: from the colouring before, with whatever else the face
            // shows already in the bitmap
            var whole = scene(false);
            for (var n = 0; whole != null && n < 8 && extras(whole); n++) {
            }
            press((0.70 * _w).toNumber(), (0.73 * _w).toNumber());
        }
        var turning = page != null && page.size() > 6 && (page[6] as Number) >= 0;
        if (turning && _map == null && page != null) {
            // the sample's moment of a minute: the minute before is in the bitmap, and this one's digits are part way in
            var now = _want;
            var m = page[1] as Number;
            _want = Rings.places(page[0] as Number, (m + 59) % 60, page[2] as Boolean);
            var before = scene(false);
            for (var n = 0; before != null && n < 8 && extras(before); n++) {
            }
            _want = now;
        }
        var owed = _owing;
        _bare = lighting;                    // a wake's too: at 10:00 and at 1:00 on a 12-hour watch the ground is owed again
        timed("time");
        var map = late ? behind(waking) : scene(!editing && (_forced || turning || (_flutter < 0 && !lighting && !_still && _stir < 0 && _pacer.proven() && !calm())));
        timed("scene");
        lighting = lighting || late;
        _bare = false;
        if (map == null) {
            drawPlain(dc);
            _pacer.want(false);
            _log.frame(started, true);
            return;
        }
        var busy = false;
        if (_flutter >= 0) {
            if (page != null && (page[4] as Number) >= 0) {
                flutterAt(page[4] as Number);
            } else {
                _flutter += _still ? 2 * FRAME : step;       // the tests have no timer: two frames an update
            }
            ran(started);
            busy = drawFlutter(dc, map);
            if (page != null) {
                busy = false;                // a capture stands still
            } else if (!busy) {
                busy = _held || owes();
            }
        } else if (_wipe >= 0) {
            if (turning && page != null) {
                _wipe = page[6] as Number;   // a capture stands still
            } else {
                _wipe += _forced ? turnLasts() / 4 : step;
            }
            ran(started);
            var coming = drawWipe(dc, map);
            busy = (coming && !turning) || owes();
        } else if (_stir >= 0) {
            _stir += _still ? 2 * FRAME : step;
            ran(started);
            busy = drawStir(dc, map) || owes();
        } else if (page != null && page.size() > 7 && (page[7] as Number) >= 0) {
            // the sample's moment of the motion at a wake, standing still
            for (var n = 0; n < 8 && extras(map); n++) {
            }
            beginStir();
            _stir = page[7] as Number;
            drawStir(dc, map);
            _stir = -1;
        } else {
            // a start's first frame and a wake's are the time's alone, and the frame that drew the ground has
            // paid enough: what else is owed comes in the next
            busy = (lighting || (owed && !_owing && !editing)) ? (_owing || owes()) : extras(map);
            for (var n = 0; editing && busy && n < EDIT; n++) {
                busy = extras(map);          // in the editor every one that is owed, now: no frame follows this one
            }
            timed("extras");
            map.setPalette(rest());
            dc.drawBitmap(0, 0, map);
            if (_late) {
                without(dc, map);
            }
            timed("copy");
            commit();                        // a hold's settings, the flutter over and this frame drawn
            if (page != null && page.size() > 7 && !lighting) {
                stirs();                     // the sample's motion, over and over
            }
            if (_stirs && !lighting && !moves()) {
                _stirs = false;
            }
            if (_stirs) {
                // a wake's motion, once the time is lit, all of it is drawn and frames can follow (the timer: _pacer)
                if (!busy && !lighting && (_still || _pacer.proven())) {
                    beginStir();
                }
                busy = true;
            }
        }
        var work = (_stir >= 0) ? _stirred : _work;
        over(dc, map, ((_flutter >= 0 || _stir >= 0) && work != null) ? work : rest(), _flutter >= 0 || _stir >= 0);
        timed("changed");
        if (also(dc, map, step, lighting)) {
            busy = true;
        }
        if (late) {
            busy = true;
            lined(dc);
        }
        timed("its own");
        if (atop(dc, (_flutter >= 0 && work != null) ? work : rest(), lighting)) {
            busy = true;
        }
        if (named(dc)) {
            busy = true;
        }
        timed("over");
        // The watch's settings asked afresh (12 or 24 hours may have changed) once nothing moves; in the middle of a motion
        // only if it is long since, for they hold a frame up. A start's first frame has asked. A wake's first second is
        // answered with those held (Lib.Device.woke), which is not to have asked.
        if (_heard == 0) {
            _heard = started;
        }
        if (_awake && !lighting && _flutter < 0 && _wipe < 0 && (!busy || started - _heard > ASK || started < _heard)) {
            var asked = Lib.Device.asked;
            Lib.Device.settings();
            if (Lib.Device.asked != asked) {
                _heard = started;
            }
            timed("settings");
        }
        _pacer.want(busy);
        spent(started);
        marked(started);
        _log.frame(started, !busy);
        if (starting) {
            memory("with the time drawn");
        }
    }

    // The pictures as they are, in their own colours (the first colouring)
    // (The screen is not cleared before a frame drawn from the bitmap, which covers all of it; standby and this clear it.)
    protected function drawPlain(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        var under = picture(Face.ground());
        if (under != null) {
            dc.drawBitmap(0, 0, under);
        }
        for (var p = 0; p < PLACES; p++) {
            var part = (_want[p] >= 0) ? picture(Face.patch(p, _want[p], false)) : null;
            if (part != null) {
                dc.drawBitmap(_boxes[p * 2], _boxes[p * 2 + 1], part);
            } else if (_want[p] >= 0) {
                dc.clear();
                drawSpelt(dc, 0, 0);
                return;
            }
        }
    }

    // The time in the watch's own numerals: no room in the graphics pool for one of its pictures
    protected function drawSpelt(dc as Dc, dx as Number, dy as Number) as Void {
        var hour = (_want[4] >= 0) ? _want[4] : _want[0] * 10 + _want[1];
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_w / 2 + dx, _w / 2 + dy, Graphics.FONT_NUMBER_HOT, hour + ":" + _want[2] + "" + _want[3],
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Standby's patches are kept from one minute to the next, and from one sleep to the next, and only a changed one
    // is loaded: loaded afresh, each was decoded again every standby frame (the estimate, 2026-12-19: some 165 ms a
    // frame against 30). A picture's pixels are in the graphics pool, not the face's 128 KB.
    protected function drawStandby(dc as Dc) as Void {
        var s = (SHIFT * _w + 0.5).toNumber();
        var off = Lib.Aod.offset(_minute, (s < 1) ? 1 : s);
        for (var p = 0; p < PLACES; p++) {
            if (_want[p] >= 0) {
                var kept = _asleep[p];
                if (kept == null || _asleepAt[p] != _want[p]) {
                    if (hurried()) {
                        dc.setColor(Face.PALE, Graphics.COLOR_TRANSPARENT);
                        strokes(dc, p, off[0], off[1]);
                        continue;
                    }
                    kept = picture(Face.patch(p, _want[p], true));
                    _asleep[p] = kept;
                    _asleepAt[p] = _want[p];
                }
                if (kept == null) {
                    dc.clear();
                    drawSpelt(dc, off[0], off[1]);
                    return;
                }
                dc.drawBitmap(_boxes[p * 2] + off[0], _boxes[p * 2 + 1] + off[1], kept);
            }
        }
        _dozed = true;
        asleep(dc, off[0], off[1]);
    }
}
