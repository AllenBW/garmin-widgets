import Toybox.Activity;
import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.Position;
import Toybox.Time;
import Toybox.Weather;

module Lib {

    // The last known position, as [latitude, longitude] in degrees: the
    // weather observation point when the phone has synced, else the activity's
    // location, else the watch's last GPS fix (Position.getInfo(): the app
    // needs the Positioning permission, but nothing is switched on), else what
    // the app saved last time. Null until one of those has ever existed.
    // The weather's point once it is STALE old (the phone away while the
    // watch travelled) gives way to the activity's location, or to a fix
    // newer than it. Glance-safe (see CLAUDE.md).
    (:location, :glance)
    module Location {

        const LAT_KEY = "lat";
        const LON_KEY = "lon";
        const KEY = "where";             // [lat, lon]: one read, where the two keys were two (a read is 5 ms on the fēnix 8)
        const STALE = 3 * 3600;          // seconds: the weather's point older than this may be somewhere else

        // The record as last saved or read in this run, so that a call
        // that finds the place where it was reads nothing: get() is called
        // once a minute, in standby too, and remember() read the record
        // each time to see whether the place had moved. Null until the
        // first save or read (the tests set it back to null).
        var _kept as [Float, Float]? = null;

        function get() as [Float, Float]? {
            var fresh = live();
            if (fresh != null) {
                remember(fresh);
                // the kept one where it has not moved past what is kept: a
                // face starts from that, and what is worked out for a place
                // (the Sun's day, 110 ms) was worked out and written again
                // for each of the two at every start
                var kept = _kept;
                return (kept != null) ? kept : fresh;
            }
            return saved();
        }

        // The place as saved, without asking the watch: for a face's first
        // frame, which should not wait on the weather (21 ms the first time
        // on the fēnix 8) and the save's check; get() in a frame after.
        // Saved as one record; an app that saved it as two keys before
        // reads those until it next saves.
        function saved() as [Float, Float]? {
            var kept = _kept;
            if (kept == null) {
                kept = record();
            }
            if (kept != null) {
                return kept;
            }
            var lat = Storage.getValue(LAT_KEY);
            var lon = Storage.getValue(LON_KEY);
            if (lat instanceof Float && lon instanceof Float) {
                return [lat, lon];
            }
            return null;
        }

        function live() as [Float, Float]? {
            var position = null;
            var seen = 0;                // when the weather's point was observed, unix seconds; 0 not known
            if (Toybox has :Weather) {
                var conditions = Weather.getCurrentConditions();
                if (conditions != null) {
                    position = conditions.observationLocationPosition;
                    var at = conditions.observationTime;
                    seen = (at != null) ? at.value() : 0;
                }
            }
            var old = position != null && stale(seen, Time.now().value());
            if (position == null || old) {
                var info = Activity.getActivityInfo();
                var here = (info != null) ? info.currentLocation : null;
                if (here != null) {
                    position = here;
                    old = false;
                }
            }
            if ((position == null || old) && (Toybox has :Position)) {
                var fix = Position.getInfo();
                if (fix.accuracy != null && fix.accuracy != Position.QUALITY_NOT_AVAILABLE) {
                    var when = fix.when;
                    if (position == null) {
                        position = fix.position;
                    } else if (fix.position != null && when != null && when.value() > seen) {
                        position = fix.position;   // a fix newer than the weather's point
                    }
                }
            }
            if (position == null) {
                return null;
            }
            var degrees = position.toDegrees();
            return [degrees[0].toFloat(), degrees[1].toFloat()];
        }

        // Whether the weather's point, observed at `seen` (unix seconds, 0
        // not known), is STALE old at `now`
        function stale(seen as Number, now as Number) as Boolean {
            return seen > 0 && now - seen >= STALE;
        }

        // Save a position when it has moved about 5 km from the saved one:
        // storage writes are slow flash writes, and sun times move only
        // seconds over that distance, so a drive does not write every minute.
        // The saved one is the record as kept in this run (read once, the
        // first time, if nothing was saved or read before it).
        function remember(where as [Float, Float]) as Void {
            var was = _kept;
            if (was == null) {
                was = record();
            }
            if (was != null && (was[0] - where[0]).abs() < 0.05 && (was[1] - where[1]).abs() < 0.05) {
                return;
            }
            Storage.setValue(KEY, [where[0], where[1]] as Array<Application.Storage.ValueType>);
            _kept = [where[0], where[1]];
        }

        // The record as saved, read from Storage and kept; null when there
        // is none (an app that saved the two keys before reads those in
        // saved() until it next saves)
        function record() as [Float, Float]? {
            var where = Storage.getValue(KEY);
            if (where instanceof Array && where.size() == 2 && where[0] instanceof Float && where[1] instanceof Float) {
                _kept = [where[0] as Float, where[1] as Float];
                return _kept;
            }
            return null;
        }
    }
}
