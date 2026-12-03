import Toybox.Activity;
import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.Position;
import Toybox.Weather;

module Lib {

    // The last known position, as [latitude, longitude] in degrees: the
    // weather observation point when the phone has synced, else the activity's
    // location, else the watch's last GPS fix (Position.getInfo(): the app
    // needs the Positioning permission, but nothing is switched on), else what
    // the app saved last time. Null until one of those has ever existed.
    // Glance-safe (see CLAUDE.md).
    (:location, :glance)
    module Location {

        const LAT_KEY = "lat";
        const LON_KEY = "lon";
        const KEY = "where";             // [lat, lon]: one read, where the two keys were two (a read is 5 ms on the fēnix 8)

        function get() as [Float, Float]? {
            var fresh = live();
            if (fresh != null) {
                remember(fresh);
                return fresh;
            }
            return saved();
        }

        // The place as saved, without asking the watch: for a face's first
        // frame, which should not wait on the weather (21 ms the first time
        // on the fēnix 8) and the save's check; get() in a frame after.
        // Saved as one record; an app that saved it as two keys before
        // reads those until it next saves.
        function saved() as [Float, Float]? {
            var where = Storage.getValue(KEY);
            if (where instanceof Array && where.size() == 2 && where[0] instanceof Float && where[1] instanceof Float) {
                return [where[0] as Float, where[1] as Float];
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
            if (Toybox has :Weather) {
                var conditions = Weather.getCurrentConditions();
                if (conditions != null) {
                    position = conditions.observationLocationPosition;
                }
            }
            if (position == null) {
                var info = Activity.getActivityInfo();
                if (info != null) {
                    position = info.currentLocation;
                }
            }
            if (position == null && (Toybox has :Position)) {
                var fix = Position.getInfo();
                if (fix.accuracy != null && fix.accuracy != Position.QUALITY_NOT_AVAILABLE) {
                    position = fix.position;
                }
            }
            if (position == null) {
                return null;
            }
            var degrees = position.toDegrees();
            return [degrees[0].toFloat(), degrees[1].toFloat()];
        }

        // Save a position when it has moved about 5 km from the saved one:
        // storage writes are slow flash writes, and sun times move only
        // seconds over that distance, so a drive does not write every minute
        function remember(where as [Float, Float]) as Void {
            var was = Storage.getValue(KEY);
            if (was instanceof Array && was.size() == 2 && was[0] instanceof Float && was[1] instanceof Float
                && ((was[0] as Float) - where[0]).abs() < 0.05 && ((was[1] as Float) - where[1]).abs() < 0.05) {
                return;
            }
            Storage.setValue(KEY, [where[0], where[1]] as Array<Application.Storage.ValueType>);
        }
    }
}
