// Installed by designs/gen_classic.py from designs/classic/faces/secondhome/tests/ZoneTests.mc; change it there, never in an app.
import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

// The second zone's hand: once round a day, midnight up, and right across midnight
(:test)
function testZoneHand(logger as Logger) as Boolean {
    Test.assertMessage(ClassicTest.near(Under.angle(0, 0, 0), 0.0, 0.01), "midnight is up");
    Test.assertMessage(ClassicTest.near(Under.angle(12, 0, 0), 180.0, 0.01), "noon is down");
    Test.assertMessage(ClassicTest.near(Under.angle(22, 0, 360), 60.0, 0.01), "22:00 and six hours on is 4:00");
    Test.assertMessage(ClassicTest.near(Under.angle(3, 30, -720), 232.5, 0.01), "3:30 and twelve back is 15:30");
    Test.assertMessage(ClassicTest.near(Under.angle(0, 10, -1560), 332.5, 0.01), "as far apart as two zones are: 22:10");
    Application.Properties.setValue(Under.ZONE, 540);
    var tokyo = Under.shift();
    Application.Properties.setValue(Under.ZONE, 330);
    Test.assertEqualMessage(tokyo - Under.shift(), 210, "Tokyo is three and a half hours ahead of India");
    Application.Properties.setValue(Under.ZONE, 99999);
    var none = Under.shift();
    Application.Properties.setValue(Under.ZONE, 0);
    Test.assertEqualMessage(none, Under.shift(), "a zone there isn't is UTC");
    return true;
}
