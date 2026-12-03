import Toybox.Graphics;
import Toybox.Lang;

// The five places a face built on this one adds to it. Here every one is
// empty; a build that leaves this file out (:free) and brings its own
// Extras fills them in. What each may read is MapView's public state.
(:free)
module Extras {

    // Once, at the end of onLayout: the view's layout is set (w, h, labelX,
    // labelY, labelAngle, labelFace, labelEm, labelFont)
    function layout(view as MapView, w as Number) as Void {
    }

    // Every update, after the land and before the time, the label and the
    // Sun, awake and in standby (view.standby: then draw shifted by
    // view.shiftX and view.shiftY, and keep to a few thin lines). sky is
    // null until a location is known.
    function draw(dc as Dc, view as MapView, sky as Lib.SunNow?) as Void {
    }

    // More colour sets, after the face's own: each [its name in capitals,
    // then the contours' ink, the time and the label, as 0xRRGGBB]
    function looks() as Array<Array> {
        return [] as Array<Array>;
    }

    // Every update awake, before the Sun's label is printed in its break in
    // the land at view.labelX, labelY and labelAngle: true when this drew
    // that line itself (or left it empty), so the label is not drawn
    function label(dc as Dc, view as MapView) as Boolean {
        return false;
    }

    // A press and hold at (x, y): true when it was taken, so the look
    // does not step
    function onHold(x as Number, y as Number) as Boolean {
        return false;
    }
}
