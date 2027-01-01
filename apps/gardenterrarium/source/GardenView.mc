// Installed by designs/gen_garden.py from designs/garden/mc/GardenView.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Terrarium's frames; the Bed is the garden and draws (Plot is its layout).
//
// A start's first frame is the time and the date alone (their fonts the
// only load). The garden comes in the frames after, a part a frame: the
// ground, then the plants, then whoever is visiting, and last standby's
// outlines, decoded while the watch is awake. What is made is kept: a
// minute, and a wake, set it down again and draw the time over it, and it
// is made again only when the plants have grown a stage, the day has
// turned, the evening has come or the region is changed. A standby frame
// draws the outlines held and a hollow time, shifted each minute.
//
// In the watch's own face editor (Lib.Editor) a frame comes only when the
// wearer does something there, and one the face asks for does not: there a
// frame is the face whole, a start's first too. Every part of the garden is
// made in the frame there is, and nothing is put off to the one after.
class GardenView extends WatchUi.WatchFace {

    private var _bed as Bed;
    private var _awake as Boolean = true;
    private var _burnIn as Boolean = false;
    private var _first as Boolean = true;         // a start's first frame: the time alone
    private var _woke as Boolean = false;         // a wake's first frame is the next one

    // How quickly the face lights, for the watch's log
    private var _log as Lib.Timing.Log;

    function initialize() {
        WatchFace.initialize();
        _log = new Lib.Timing.Log("Terrarium");
        _burnIn = Lib.Aod.required();
        _bed = new Plot();
        memory("at the start");
    }

    // What the face holds of its 128 KB, for the log: a face loads with
    // its code and every picture's name already counted, and the unit
    // tests run with more room than a face gets, so only a run as a face
    // says whether it fits
    (:debug)
    function memory(when as String) as Void {
        var stats = System.getSystemStats();
        Lib.Timing.say("Terrarium: memory " + when + ": " + stats.usedMemory + " of " + stats.totalMemory + " bytes, " + stats.freeMemory + " free");
    }

    (:release)
    function memory(when as String) as Void {
    }

    function bed() as Bed {
        return _bed;
    }

    function onLayout(dc as Dc) as Void {
        _bed.layout(dc);
    }

    function reloadSettings() as Void {
        _bed.reloadSettings();
    }

    (:live)
    function held() as Boolean {
        return false;
    }

    // Standby held for its capture: the sample page says (Sample.mc)
    (:sample)
    function held() as Boolean {
        return Sample.PAGE[6] as Boolean;
    }

    // For the tests
    function setAwake(awake as Boolean) as Void {
        _awake = awake;
        _burnIn = true;
    }

    function onEnterSleep() as Void {
        _awake = false;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        Lib.Device.woke();                   // the settings held answer the wake's first frame, unasked
        Lib.Editor.woke();                   // a wake is the wrist again
        _awake = true;
        _woke = true;
        _log.wake();
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var started = System.getTimer();
        var bed = _bed;
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if ((!_awake && _burnIn) || held()) {
            bed.refreshTime();
            if (held()) {
                // the capture's standby has had no waking frames to make the garden in
                bed.refresh();
                while (!bed.complete() && bed.make()) {
                }
            }
            var off = Lib.Aod.offset(System.getClockTime().min, bed.AOD_STEP);
            bed.drawStandby(dc, off[0], off[1]);
            _log.standby(started);
            return;
        }
        bed.refresh();
        var more = false;
        var whole = Lib.Editor.on;               // the editor has the face: no frame but this one
        var lighting = _first || _woke;          // a start's first frame, or a wake's
        var thin = _first && !whole;
        _first = false;
        _woke = false;
        if (thin) {
            // the time now; the garden in the frames after
            more = !bed.complete();
        } else if (!bed.complete()) {
            var making = System.getTimer();
            more = bed.make();
            while (whole && more) {
                more = bed.make();               // every part, now
            }
            _log.part = System.getTimer() - making;
            if (!more) {
                memory("with the garden made");
            }
        }
        bed.lighting(lighting && !whole);
        bed.draw(dc);
        if (more || bed.owes()) {
            WatchUi.requestUpdate();         // the garden's next part, or what a lighting frame put off
        } else if (!lighting) {
            // The watch's settings asked afresh (12 or 24 hours may have
            // changed), in a frame that is not lighting the face and has
            // nothing to make: Lib.Device asks at most once in five seconds
            Lib.Device.settings();
        }
        _log.frame(started, !more && !Lib.Look.shown());
    }
}
