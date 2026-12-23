import Toybox.Graphics;
import Toybox.Lang;

// The ring round the edge of Burp's screens: what is going on, in colour
// (the owner, 2026-11-30: "color around the border of a watch face to
// indicate some kind of activity"). A dim track all round, and on it
// either an arc clockwise from twelve (something with an end: draining or
// filling) or a sweep (something with none: a count up, "we might just
// want to see how far the feeding goes"). The buttons' arcs sit in gaps
// cut in it.
module BurpRing {

    const WIDTH = 0.024;        // of the screen
    const TRACK = 0.005;
    const SWEEP = 10;           // the sweep's 6-degree pieces, head first, each a step nearer the track's dim

    function pen(dc as Dc) as Number {
        return (dc.getWidth() * WIDTH).toNumber() + 1;
    }

    function radius(dc as Dc) as Number {
        return dc.getWidth() / 2 - pen(dc) / 2 - 1;
    }

    function track(dc as Dc, dim as Number) as Void {
        dc.setColor(dim, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth((dc.getWidth() * TRACK).toNumber() + 1);
        dc.drawCircle(dc.getWidth() / 2, dc.getHeight() / 2, radius(dc));
        dc.setPenWidth(1);
    }

    // The fraction `f` of the ring, clockwise from twelve, on its track
    function arc(dc as Dc, f as Float, ink as Number, dim as Number) as Void {
        track(dc, dim);
        var degrees = (360 * ((f > 1.0f) ? 1.0f : f)).toNumber();
        dc.setColor(ink, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pen(dc));
        if (degrees >= 359) {
            dc.drawCircle(dc.getWidth() / 2, dc.getHeight() / 2, radius(dc));
        } else if (degrees >= 1) {
            dc.drawArc(dc.getWidth() / 2, dc.getHeight() / 2, radius(dc), Graphics.ARC_CLOCKWISE, 90, 90 - degrees);
        }
        dc.setPenWidth(1);
    }

    // Running, with no end to fill towards: a head where a second hand
    // would be after `seconds`, its tail fading into the track
    function sweep(dc as Dc, seconds as Number, ink as Number, dim as Number) as Void {
        track(dc, dim);
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var r = radius(dc);
        var head = 90 - (seconds % 60) * 6;
        dc.setPenWidth(pen(dc));
        for (var i = 0; i < SWEEP; i++) {
            dc.setColor(mix(ink, dim, i.toFloat() / SWEEP), Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, cy, r, Graphics.ARC_CLOCKWISE, head + 6 * (i + 1), head + 6 * i);
        }
        dc.setPenWidth(1);
    }

    // The arc by the button at `angle` (Lib.Cues' bearings), `span` degrees
    // either side: on the ring's own band, as wide as it and at its
    // radius, in a gap cut in it, so ring and buttons are one line round
    // the edge. (Lib.Cues.draw's arc is thinner and 2 px further out: beside
    // the ring it looked misplaced, the owner, 2026-12-04.)
    function button(dc as Dc, angle as Number, span as Number, colour as Number) as Void {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pen(dc) + 4);
        dc.drawArc(cx, cy, radius(dc), Graphics.ARC_COUNTER_CLOCKWISE, 90 - angle - span - GAP, 90 - angle + span + GAP);
        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pen(dc));
        dc.drawArc(cx, cy, radius(dc), Graphics.ARC_COUNTER_CLOCKWISE, 90 - angle - span, 90 - angle + span);
        dc.setPenWidth(1);
    }

    const GAP = 3;      // degrees of black between a button's arc and the ring, each side

    // The button's word, its right edge at (x, y), on a black pill that
    // hugs its capitals with the same room on all four sides (the box
    // before it was the font's whole line high and had more room at its
    // sides than above and below: the owner, 2026-12-04, "the padding
    // seems a little weird"). Solid, because the word can lie over a
    // filled letter: an edge stamped round thin letters left gaps there.
    function word(dc as Dc, x as Number, y as Number, font as FontType, s as String, colour as Number) as Void {
        var w = dc.getTextWidthInPixels(s, font);
        var cap = (Graphics.getFontHeight(font) * CAP).toNumber();
        var pad = (dc.getWidth() * 0.011).toNumber() + 1;
        var h = cap + 2 * pad;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.fillRoundedRectangle(x - w - pad, y - h / 2, w + 2 * pad, h, h / 2);
        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, s, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    const CAP = 0.606;      // a capital's height in Roboto Condensed, of the font's whole height (0.711 em of 1.173)

    // How wide clear's band is, from the rim in
    function band(dc as Dc) as Number {
        return pen(dc) + (dc.getWidth() * 0.014).toNumber() + 2;
    }

    // A black band over the ring's place and a little inside it, for
    // whatever was drawn out to the edge (the bottle's bar)
    function clear(dc as Dc) as Void {
        var b = band(dc);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(b);
        dc.drawCircle(dc.getWidth() / 2, dc.getHeight() / 2, dc.getWidth() / 2 - b / 2);
        dc.setPenWidth(1);
    }

    // `a` taken a fraction `k` of the way to `b`, channel by channel
    function mix(a as Number, b as Number, k as Float) as Number {
        var out = 0;
        for (var shift = 16; shift >= 0; shift -= 8) {
            var x = (a >> shift) & 0xFF;
            var y = (b >> shift) & 0xFF;
            out = (out << 8) | (x + ((y - x) * k).toNumber());
        }
        return out;
    }
}
