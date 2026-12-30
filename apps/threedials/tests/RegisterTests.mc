// Installed by designs/gen_classic.py from designs/classic/faces/threedials/tests/RegisterTests.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Lang;
import Toybox.Test;

// The small dials' hands: at the foot of the scale with nothing to show, up at half, at its end past it
(:test)
function testRegisterHands(logger as Logger) as Boolean {
    Test.assertMessage(ClassicTest.near(Under.part(null, 200.0), 0.0, 0.001), "no pulse: on its stop");
    Test.assertMessage(ClassicTest.near(Under.angle(Under.part(100, 200.0)), 360.0, 0.01), "100 beats of 200: straight up");
    Test.assertMessage(ClassicTest.near(Under.angle(Under.part(160, 200.0)), 432.0, 0.01), "160: where the red begins");
    Test.assertMessage(ClassicTest.near(Under.angle(Under.part(20, 100.0)), 288.0, 0.01), "a fifth of the battery: where its red ends");
    Test.assertMessage(ClassicTest.near(Under.angle(Under.part(23000, 10000.0)), 480.0, 0.01), "past the goal: at the goal");
    Test.assertMessage(ClassicTest.near(Under.part(-1, 100.0), 0.0, 0.001), "and never under its foot");
    return true;
}

// Whatever the watch knows or doesn't, three hands on their scales, for steps and for distance
(:test)
function testRegistersOnTheirScales(logger as Logger) as Boolean {
    for (var way = 0; way < 2; way++) {
        Application.Properties.setValue(Under.STEPS_AS, way);
        Test.assertEqualMessage(Under.walked(), way == 1, "the setting is read");
        var at = Under.parts();
        Test.assertEqualMessage(at.size(), 3, "three hands");
        for (var i = 0; i < 3; i++) {
            Test.assertMessage(at[i] >= 0.0 && at[i] <= 1.0, "hand " + i + " is on its scale: " + at[i]);
        }
    }
    Application.Properties.setValue(Under.STEPS_AS, 0);
    return true;
}
