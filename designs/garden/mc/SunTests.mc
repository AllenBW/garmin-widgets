// Installed by designs/gen_garden.py from designs/garden/mc/SunTests.mc; change it there, never in an app.
import Toybox.Lang;
import Toybox.Test;

// The Landscape's day without the watch: what it is given, and what it keeps
(:test)
class SunPlot extends @BED@ {
    function initialize() {
        @BED@.initialize();
    }

    // The watch is not asked: the test says what the day is
    protected function sunTimes() as Void {
    }

    function isDown(minute as Number) as Boolean {
        return down(minute);
    }
}

// The Sun rises and sets with the watch's own sunrise and sunset; until
// the watch has both it keeps the clock's, six and six
(:test)
function testGardenSunTimes(logger as Logger) as Boolean {
    var bed = new SunPlot();
    Test.assertMessage(bed.isDown(359) && !bed.isDown(360), "before the watch says: up at six");
    Test.assertMessage(!bed.isDown(1079) && bed.isDown(1080), "and down at six");
    Test.assertMessage(!bed.sunFrom([null, 60720] as [Number?, Number?]), "a sunset alone is no day");
    Test.assertMessage(!bed.sunFrom([26460, null] as [Number?, Number?]), "nor a sunrise alone");
    Test.assertMessage(!bed.sunFrom([26460, 26460] as [Number?, Number?]), "nor both at once");
    Test.assertMessage(bed.isDown(359) && !bed.isDown(360) && !bed.isDown(1079) && bed.isDown(1080), "the clock's day is kept until then");
    Test.assertMessage(bed.sunFrom([26460, 60720] as [Number?, Number?]), "the watch's day is taken: 7:21 to 16:52");
    Test.assertMessage(bed.isDown(440) && !bed.isDown(441), "up at 7:21");
    Test.assertMessage(!bed.isDown(1011) && bed.isDown(1012), "down at 16:52");
    Test.assertMessage(bed.sunFrom([11400, 1500] as [Number?, Number?]), "a sunset after midnight, far north in June: 3:10 to 0:25");
    Test.assertMessage(bed.isDown(189) && !bed.isDown(190), "up at 3:10");
    Test.assertMessage(!bed.isDown(1439) && !bed.isDown(0) && !bed.isDown(24) && bed.isDown(25), "still up past midnight, down at 0:25");
    return true;
}
