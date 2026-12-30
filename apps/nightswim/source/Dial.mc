// Installed by designs/gen_classic.py from designs/classic/faces/nightswim/Dial.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;

// Night Swim's dial: the sea a moment after a drop fell in it, under the hands' pin,
// its rings running out to the hours; a bar of light with round ends in a steel
// frame at each, two at twelve; and round the water a ring that has the minutes. All of it is the
// picture (designs/classic/bake/water.py): a shadow falls on the bars as on the
// water, for they lie on it. Here it is in lines, and asleep.
module Dial {

    // A bar: its round ends' middles, and its light's half width
    const BAR = [0.3384, 0.3856, 0.0112] as Array<Float>;
    const TWIN = [0.3374, 0.3866, 0.0104] as Array<Float>;
    const OFF = 0.0188;                        // twelve's two, this far to each side
    const FRAME = 0.0051;                      // the steel round it
    const RING = 0.420;
    const WAVES = [0.105, 0.193, 0.271] as Array<Float>;       // crests of the water, for when it is asleep

    // The corners of all thirteen bars, for the dial in lines. Worked out once
    var _bars as Array<Array<Graphics.Point2D> > = [] as Array<Array<Graphics.Point2D> >;
    var _drawn as Number = 0;                  // times it was drawn so since the face began
    const START = 4;                           // a start's frames before the picture is in

    function load() as Void {
        _drawn = 0;
        _bars = [] as Array<Array<Graphics.Point2D> >;
    }

    function bars(x as Float, y as Float, w as Float, grow as Float) as Array<Array<Graphics.Point2D> > {
        var out = [] as Array<Array<Graphics.Point2D> >;
        var up = Geo.along(0.0);
        var twin = pill(TWIN, grow);
        out.add(Geo.turned(twin, up, x - OFF * w, y, w, 0.0));
        out.add(Geo.turned(twin, up, x + OFF * w, y, w, 0.0));
        var one = pill(BAR, grow);
        for (var k = 1; k < 12; k++) {
            out.add(Geo.turned(one, Geo.along(k * 30.0), x, y, w, 0.0));
        }
        return out;
    }

    // The whole dial in lines, on its own colour. In a start's frames, each a
    // tenth of a second, it leaves out the minutes between the hours: 48 lines
    // take a third of such a frame, and they come with the picture
    function plain(dc as Dc, c as Float, w as Float, paper as Paper) as Void {
        var brief = paper.finish >= 0 && _drawn < START;
        _drawn++;
        Track.minutes(dc, c, w, Light.mix(paper.ground, paper.ink, 0.6), 0.441, 0.459, brief ? 0.0 : 0.0036, 0.437, 0.463, 0.0072);
        dc.drawCircle(c, c, RING * w);
        if (_bars.size() == 0) {
            _bars = bars(c, c, w, FRAME * 0.5);
        }
        Light.ink(dc, (paper.glow >= 0) ? paper.glow : paper.ink);
        for (var i = 0; i < _bars.size(); i++) {
            dc.fillPolygon(_bars[i]);
        }
    }

    // A bar's outline (Geo), `grow` larger all round, its ends round. One
    // shape: with circles for its ends they stood out from it, for the watch
    // rounds a circle up to whole pixels (the Surface's pictures, 2026-12-29)
    const BEND = [0.966, 0.259, 0.707, 0.707, 0.259, 0.966] as Array<Float>;      // out along it, and across: 15, 45 and 75 degrees

    function pill(o as Array<Float>, grow as Float) as Array<Float> {
        var r = o[2] + grow;
        var out = new [12] as Array<Float>;
        for (var i = 0; i < 6; i += 2) {
            out[i] = o[0] - r * BEND[i];
            out[i + 1] = r * BEND[i + 1];
            out[10 - i] = o[1] + r * BEND[i];
            out[11 - i] = r * BEND[i + 1];
        }
        return out;
    }

    // Nothing stands up out of the hands' shadows here
    function raised(dc as Dc, c as Float, w as Float, deg as Float, minute as [Float, Float], paper as Paper) as Void {
    }

    // Standby: the bars' edges alone, in their own light: filled, the minute's
    // step left their middles lit all night; and three of the water's rings
    function standby(dc as Dc, x as Float, y as Float, w as Float, paper as Paper) as Void {
        dc.setPenWidth(1);
        for (var i = 0; i < WAVES.size(); i++) {
            var ring = Light.mix(0x000000, paper.line, 0.42 - 0.11 * i);
            dc.setColor(ring, Graphics.COLOR_TRANSPARENT);
            if (dc has :setStroke) {
                dc.setStroke(Light.full(ring));
            }
            dc.drawCircle(x, y, WAVES[i] * w);
        }
        for (var i = 0; i < 2; i++) {
            Light.ink(dc, (i == 0) ? Light.mix(0x000000, paper.line, 0.62) : 0x000000);
            var all = bars(x, y, w, (i == 0) ? 0.0010 : -0.0036);
            for (var k = 0; k < all.size(); k++) {
                dc.fillPolygon(all[k]);
            }
        }
    }
}
