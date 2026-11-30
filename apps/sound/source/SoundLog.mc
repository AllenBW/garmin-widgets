import Toybox.Lang;
import Toybox.System;

// A line for the watch's log (GARMIN/Apps/LOGS/SOUND.TXT), in a development
// build only: a release build (the store's package) writes nothing. Sound
// Level links no Lib.Timing, so it has its own (the owner, 2026-11-29:
// "strips all logging but keep it in there for dev work").
module SoundLog {

    (:debug)
    function say(text as String) as Void {
        System.println(text);
    }

    (:release)
    function say(text as String) as Void {
    }
}
