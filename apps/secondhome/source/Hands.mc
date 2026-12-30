// Installed by designs/gen_classic.py from designs/classic/mc/Hands.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// The hands: two polished faces either side of a ridge, each mirroring the
// light for the way it is turned, stacked in order over everything on the
// dial. Drawn once each ten seconds into the face's bitmap, with their
// shadows; only the second hand is drawn every frame.
module Hands {

    // How the light falls along a face from the foot of the hand to its tip:
    // how far out (of the width), times this, and this added
    const BANDS = [[1.0, 0.95, 0.0], [0.27, 1.02, 0.01], [0.17, 1.05, 0.012], [0.08, 0.94, 0.004]] as Array<Array<Float> >;

    // Where each hand points: the hour hand, the minute hand
    function angles(hour as Number, minute as Number, second as Number) as [Float, Float] {
        var m = minute + second / 60.0;
        return [((hour % 12) * 60 + m) * 0.5, m * 6.0];
    }

    // Both hands' shadows on the dial
    function shadows(dc as Dc, c as Float, w as Float, hour as [Float, Float], minute as [Float, Float]) as Void {
        Light.cast(dc, Face.HOUR, hour, c, c + Face.HOUR_AT * w, w, Light.HOUR, null);
        Light.cast(dc, Face.MINUTE, minute, c, c, w, Light.MINUTE, null);
    }

    // The hour hand, the minute hand's shadow on it (`edges`: the hour
    // hand's), then the minute hand
    function draw(dc as Dc, c as Float, w as Float, degs as [Float, Float], hour as [Float, Float], minute as [Float, Float],
                  edges as Array<Float>, paper as Paper) as Void {
        hand(dc, Face.HOUR, Face.HOUR_GLOW, degs[0], hour, c, c + Face.HOUR_AT * w, w, paper.rim * w, paper);
        boss(dc, c, c + Face.HOUR_AT * w, w * 0.0205, paper.hands, 0.7);
        if (paper.depth && near(degs, 90.0)) {
            Light.cast(dc, Face.MINUTE, minute, c, c, w, Light.MINUTE - Light.HOUR, edges);
        }
        hand(dc, Face.MINUTE, Face.MINUTE_GLOW, degs[1], minute, c, c, w, paper.rim * w, paper);
        boss(dc, c, c, w * 0.0165, paper.hands, 0.8);
    }

    // Whether the hands point less than `most` degrees apart: past that
    // neither's shadow reaches the other but under the pin
    function near(degs as [Float, Float], most as Float) as Boolean {
        var d = degs[0] - degs[1];
        if (d < 0) {
            d = -d;
        }
        return d < most || d > 360.0 - most;
    }

    // The hands again, those of them asked for, about (x, y): on the patch that
    // lies over the small seconds (ClassicView.cover). They are drawn already,
    // under it, so their dark edge stops inside its own edge there: a smooth
    // edge laid twice is a heavier one
    function over(dc as Dc, x as Float, y as Float, w as Float, degs as [Float, Float], hour as [Float, Float], minute as [Float, Float],
                  hours as Boolean, minutes as Boolean, paper as Paper) as Void {
        var rim = paper.rim * w - 0.6;
        if (hours) {
            hand(dc, Face.HOUR, Face.HOUR_GLOW, degs[0], hour, x, y + Face.HOUR_AT * w, w, rim, paper);
            if (paper.depth) {
                Light.cast(dc, Face.MINUTE, minute, x, y, w, Light.MINUTE - Light.HOUR, Geo.edges(Geo.turned(Face.HOUR, hour, x, y + Face.HOUR_AT * w, w, 0.0)));
            }
        }
        if (minutes) {
            hand(dc, Face.MINUTE, Face.MINUTE_GLOW, degs[1], minute, x, y, w, rim, paper);
        }
    }

    // One hand: its dark edge, `rim` pixels wide; a core of its middle tone, a little smaller
    // than it, so no seam between its faces shows what is under it; each face
    // in bands, side by side; the ridge's glint; and the glowing strip where
    // it has one. No edge is filled twice: a smooth edge filled over itself
    // turns to steps and dots (the first run's pictures, 2026-12-28)
    function hand(dc as Dc, o as Array<Float>, strip as Array<Float>, deg as Float, u as [Float, Float], x as Float, y as Float, w as Float, rim as Float, paper as Paper) as Void {
        if (Face.EDGE == 255 || !paper.depth || !Light.veil(dc, Face.EDGE)) {
            Light.ink(dc, paper.edge);
        }
        dc.fillPolygon(Geo.turned(o, u, x, y, w, rim));
        var tip = o[o.size() - 2];
        var left = Light.facet(Face.FACET, deg, false);
        var right = Light.facet(Face.FACET, deg, true);
        Light.ink(dc, Light.tone((left + right) / 2.0, paper.hands));
        dc.fillPolygon(Geo.turned(o, u, x, y, w, -Light.CORE));
        for (var s = -1; s <= 1; s += 2) {
            var v = (s > 0) ? right : left;
            if (!Face.BANDED) {
                Light.ink(dc, Light.tone(v, paper.hands));
                dc.fillPolygon(Geo.side(o, u, x, y, w, s, o[0], tip));
                continue;
            }
            var to = tip;
            var i = 0;
            while (to > o[0]) {
                var band = BANDS[i];
                i++;
                while (i < BANDS.size() && BANDS[i][0] > tip - 0.02) {
                    i++;
                }
                var from = (i < BANDS.size()) ? BANDS[i][0] : o[0];
                Light.ink(dc, Light.tone(v * band[1] + band[2], paper.hands));
                dc.fillPolygon(Geo.side(o, u, x, y, w, s, from, to));
                to = from;
            }
        }
        Light.ink(dc, Light.tone(0.80, paper.hands));
        var foot = (o[2] < 0.5 * tip) ? o[2] : 0.03;           // from its shoulders; a straight hand has none
        dc.fillPolygon(Geo.turned([foot, 0.0008, tip * 0.96, 0.0006] as Array<Float>, u, x, y, w, 0.0));
        if (strip.size() > 0 && paper.glow >= 0) {
            Light.ink(dc, Light.mix(paper.glow, 0x000000, 0.72));
            dc.fillPolygon(Geo.turned(strip, u, x, y, w, 0.0015 * w));
            Light.ink(dc, paper.glow);
            dc.fillPolygon(Geo.turned(strip, u, x, y, w, 0.0));
        }
    }

    // A turned cap on a hand's pin: dark at its rim, bright toward the light
    function boss(dc as Dc, x as Float, y as Float, r as Float, metal as Array<Number>, shine as Float) as Void {
        for (var i = 0; i < 4; i++) {
            var f = i / 3.0;
            Light.ink(dc, Light.tone(0.16 + (shine - 0.16) * f, metal));
            dc.fillCircle(x - r * 0.30 * f, y - r * 0.34 * f, r * (1.0 - 0.72 * f));
        }
    }

    // A hand in standby: an outline, or filled at half its light. Black
    // round it, so it stands clear of what it crosses
    function thin(dc as Dc, o as Array<Float>, u as [Float, Float], x as Float, y as Float, w as Float, line as Number, solid as Boolean) as Void {
        Light.ink(dc, 0x000000);
        dc.fillPolygon(Geo.turned(o, u, x, y, w, 0.0050 * w));
        Light.ink(dc, line);
        dc.fillPolygon(Geo.turned(o, u, x, y, w, 0.0020 * w));
        Light.ink(dc, solid ? Light.mix(0x000000, line, 0.55) : 0x000000);
        dc.fillPolygon(Geo.turned(o, u, x, y, w, -0.0020 * w));
    }

    // A glowing hand in standby: the strip alone, on a thin stem from the centre
    function glowing(dc as Dc, strip as Array<Float>, u as [Float, Float], x as Float, y as Float, w as Float, light as Number) as Void {
        var foot = strip[0] * w;
        Light.ink(dc, 0x000000);
        dc.fillPolygon(Geo.turned(strip, u, x, y, w, 0.0055 * w));
        dc.fillPolygon(Geo.turned([0.0, 0.0100, strip[0], 0.0100] as Array<Float>, u, x, y, w, 0.0));
        Light.ink(dc, Light.mix(0x000000, light, 0.6));
        dc.fillPolygon(Geo.turned([0.0, 0.0038, foot / w, 0.0038] as Array<Float>, u, x, y, w, 0.0));
        Light.ink(dc, light);
        dc.fillPolygon(Geo.turned(strip, u, x, y, w, 0.0));
    }
}
