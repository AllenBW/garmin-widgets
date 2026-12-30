// Installed by designs/gen_classic.py from designs/classic/faces/gibbous/tests/PhaseTests.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Lang;
import Toybox.Test;

// The Moon: which side of it is dark, and the other way round in the south
(:test)
function testMoonsDarkSide(logger as Logger) as Boolean {
    var p = Under.dark(0.25, false);
    Test.assertMessage(ClassicTest.near(p[0], -1.0, 0.01) && ClassicTest.near(p[1], 0.0, 0.01), "first quarter: dark on the left");
    p = Under.dark(0.25, true);
    Test.assertMessage(ClassicTest.near(p[0], 0.0, 0.01) && ClassicTest.near(p[1], 1.0, 0.01), "and in the south on the right");
    p = Under.dark(0.75, false);
    Test.assertMessage(ClassicTest.near(p[0], 0.0, 0.01) && ClassicTest.near(p[1], 1.0, 0.01), "last quarter: dark on the right");
    p = Under.dark(0.0, false);
    Test.assertMessage(ClassicTest.near(p[1] - p[0], 2.0, 0.01), "new: all of it");
    p = Under.dark(0.5, false);
    Test.assertMessage(ClassicTest.near(p[1] - p[0], 0.0, 0.01), "full: none");
    p = Under.dark(0.35, false);
    Test.assertMessage(p[1] < 0.0 && p[1] > -1.0, "past first quarter: less than half is dark");
    return true;
}

// 28 December 2026, noon in Greenwich: full was on the 24th, and the last quarter is on the 30th
(:test)
function testMoonOnADay(logger as Logger) as Boolean {
    var phase = Lib.Moon.phaseAt(1798459200);
    Test.assertMessage(phase > 0.62 && phase < 0.70, "four days past full: " + phase);
    return true;
}
