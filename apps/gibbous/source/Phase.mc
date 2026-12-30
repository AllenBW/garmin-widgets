// Installed by designs/gen_classic.py from designs/classic/faces/gibbous/Phase.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Gibbous's own moving parts, under the hands: the day in its two windows,
// and the Moon as it is tonight. The dial's picture has the Moon full, the
// real one's map cut in gilt; what of it is dark now is painted over that.
// South of the equator the Moon stands the other way up and is lit from the
// other side: a small picture of it so (South0, South1) goes over the first.
module Under {

    const HALF = "Hemisphere";                 // the setting: 0 north of the equator, 1 south
    const SKY = 0.216;                         // the night sky's middle, below the centre,
    const ROUND = 0.100;                       // its radius,
    const MOON = 0.070;                        // and the Moon's
    const DAY = -0.196;                        // the windows' middles
    const TALL = 0.044;                        // half their height
    const WINDOWS = [[-0.0735, 0.1050], [0.1120, 0.0610]] as Array<Array<Float> >;     // the weekday's and the day's: middle, half width
    const NIGHT = 0x070E22;                    // the sky,
    const GILT = 0xD6D0BE;                     // and the Moon
    const NAMES = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"] as Array<String>;
    const ROWS = 12;                           // how finely the Moon's edge is cut
    const RETRY = 60000;                       // ms before the graphics pool is asked again

    var _font as FontType? = null;
    var _at as Number = -1;                    // the quarter of an hour, and the hour, these are for
    var _weekday as Number = 0;
    var _day as Number = 1;
    var _phase as Float = 0.0;
    var _south as BitmapType? = null;
    var _which as Number = -1;                 // the dial it is for,
    var _triedAt as Number = 0;                // and when it was last asked for
    var _zone as Number = 0;

    function load() as Void {
        _font = WatchUi.loadResource(Rez.Fonts.Day) as FontType;
        _at = -1;
    }

    // The view draws itself again with each minute, and the day only turns with one
    function key() as Number {
        return 0;
    }

    (:live)
    function moment() as Number {
        return Time.now().value();
    }

    // The sample pages: Monday 28 December 2026, four days past full, or the night a page has (SampleNights.mc)
    (:sample)
    function moment() as Number {
        var page = Sample.PAGE as Array<Number>;
        return (page.size() > 7) ? page[7] : 1798459200;
    }

    (:live)
    function today() as [Number, Number] {
        var info = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        return [(info.day_of_week as Number) - 1, info.day as Number];
    }

    (:sample)
    function today() as [Number, Number] {
        var info = Gregorian.utcInfo(new Time.Moment(moment()), Time.FORMAT_SHORT);
        return [(info.day_of_week as Number) - 1, info.day as Number];
    }

    // The day and the phase, found again four times an hour, for midnight is
    // on the quarter everywhere, and when the watch's own hour or its zone changes
    function look(hour as Number) as Void {
        var now = moment();
        var at = now / 900 * 24 + hour;
        var zone = System.getClockTime().timeZoneOffset;
        if (at == _at && zone == _zone) {
            return;
        }
        _at = at;
        _zone = zone;
        var day = today();
        _weekday = day[0];
        _day = day[1];
        _phase = Lib.Moon.phaseAt(now);
    }

    function south() as Boolean {
        return Looks.number(HALF, 2) == 1;
    }

    // Where the Moon is dark, in parts of its half width at any height, from
    // its left to its right: 0 new, 0.25 lit on the right, 0.5 full, 0.75 on
    // the left; the other way round in the south
    function dark(phase as Float, southern as Boolean) as [Float, Float] {
        var k = Math.cos(phase * 6.2831853).toFloat();
        var waxing = phase < 0.5;
        if (southern) {
            return waxing ? [-k, 1.0] : [-1.0, k];
        }
        return waxing ? [-1.0, k] : [-k, 1.0];
    }

    // The rest of it, where the Moon is lit
    function lit(part as [Float, Float]) as [Float, Float] {
        return (part[0] <= -1.0) ? [part[1], 1.0] : [-1.0, part[0]];
    }

    // The part of a disc at (x, y) between two such edges. `more`: pixels
    // further out where the edge is the disc's own, or all but
    function slice(x as Float, y as Float, r as Float, part as [Float, Float], more as Float) as Array<Graphics.Point2D> {
        var n = 2 * (ROWS + 1);
        var out = new [n] as Array<Graphics.Point2D>;
        var a = part[0] * r - ((part[0] < -0.97) ? more : 0.0);
        var b = part[1] * r + ((part[1] > 0.97) ? more : 0.0);
        for (var i = 0; i <= ROWS; i++) {
            var t = Math.PI * i / ROWS;
            var s = Math.sin(t).toFloat();
            var v = y - (r + more) * Math.cos(t).toFloat();
            out[i] = [x + b * s, v];
            out[n - 1 - i] = [x + a * s, v];
        }
        return out;
    }

    function draw(dc as Dc, c as Float, w as Float, hour as Number, minute as Number, paper as Paper, pictured as Boolean) as Void {
        look(hour);
        var southern = south();
        if (pictured && southern) {
            other(dc, c, w, paper.finish);
        }
        var part = dark(_phase, southern);
        if (!pictured) {
            // no picture of it under this: its lit part alone, on the sky
            part = lit(part);
            if (part[1] - part[0] > 0.02) {
                Light.ink(dc, (paper.finish < 0) ? Looks.figures(paper) : GILT);
                dc.fillPolygon(slice(c, c + SKY * w, MOON * w, part, 0.0));
            }
        } else if (part[1] - part[0] > 0.02) {
            if (Light.fills(dc)) {
                dc.setFill((232 << 24) | NIGHT);       // its seas just seen in the dark, as they are
            } else {
                Light.ink(dc, NIGHT);
            }
            dc.fillPolygon(slice(c, c + SKY * w, MOON * w, part, 1.2));
        }
        words(dc, c, c, w, Looks.figures(paper));
    }

    function words(dc as Dc, x as Float, y as Float, w as Float, color as Number) as Void {
        var font = Lib.Pool.font(_font);
        if (font == null) {
            return;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + WINDOWS[0][0] * w, y + DAY * w, font, NAMES[_weekday], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(x + WINDOWS[1][0] * w, y + DAY * w, font, _day.toString(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // The Moon as the south sees it, over the picture's own
    function other(dc as Dc, c as Float, w as Float, finish as Number) as Void {
        var now = System.getTimer();
        if (_which != finish || (_south == null && (now < _triedAt || now - _triedAt > RETRY))) {
            _which = finish;
            _triedAt = now;
            _south = null;
            try {
                var got = WatchUi.loadResource((finish == 0) ? Rez.Drawables.South0 : Rez.Drawables.South1) as Object?;
                _south = ((got instanceof Graphics.ResourceReference) ? got.get() : got) as BitmapType?;
            } catch (e) {
                _south = null;
            }
        }
        var it = _south;
        if (it != null) {
            var half = it.getWidth() / 2;
            dc.drawBitmap(c.toNumber() - half, (c + SKY * w).toNumber() - half, it);
        }
    }

    // Standby: the day, and the edge of the Moon's lit part: filled, the
    // minute's step left its middle lit all night
    function standby(dc as Dc, x as Float, y as Float, w as Float, hour as Number, minute as Number, paper as Paper) as Void {
        look(hour);
        words(dc, x, y, w, Light.mix(0x000000, paper.line, 0.62));
        var part = lit(dark(_phase, south()));
        if (part[1] - part[0] > 0.02) {
            var color = Light.mix(0x000000, GILT, 0.62);
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            if (dc has :setStroke) {
                dc.setStroke(Light.full(color));
            }
            dc.setPenWidth(2);
            var edge = slice(x, y + SKY * w, MOON * w, part, 0.0);
            for (var i = 0; i < edge.size(); i++) {
                var next = edge[(i + 1) % edge.size()];
                dc.drawLine(edge[i][0], edge[i][1], next[0], next[1]);
            }
            dc.setPenWidth(1);
        }
    }
}
