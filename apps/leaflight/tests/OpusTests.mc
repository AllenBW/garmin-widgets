// Installed by designs/gen_opus.py from designs/opus/mc/OpusTests.mc; change it there, never in an app.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// Which light it is, by the watch's own sunrise and sunset
(:test)
function testOpusHours(logger as Logger) as Boolean {
    // sunrise 7:21, sunset 16:52: a December day
    Test.assertEqualMessage(Hours.part(12 * 60, 441, 1012), 1, "noon is the high sun's");
    Test.assertEqualMessage(Hours.part(15 * 60 + 52, 441, 1012), 0, "an hour before sunset the sun is low");
    Test.assertEqualMessage(Hours.part(17 * 60 + 10, 441, 1012), 0, "and just after it");
    Test.assertEqualMessage(Hours.part(21 * 60 + 5, 441, 1012), 2, "the evening is the night's");
    Test.assertEqualMessage(Hours.part(3 * 60, 441, 1012), 2, "and before dawn");
    Test.assertEqualMessage(Hours.part(7 * 60, 441, 1012), 0, "dawn is the low sun's");
    Test.assertMessage(!Hours.take(1012, 441), "a sunset before its sunrise makes no day");
    Test.assertMessage(!Hours.take(-1, 441), "nor does a sunrise before midnight");
    Test.assertMessage(Hours.take(441, 1012) && Hours.rise == 441 && Hours.set == 1012, "a day is taken");
    Test.assertEqualMessage(Hours.late(175, 4), 1439, "a sunset past midnight, in June far north, is the day's end");
    Test.assertEqualMessage(Hours.late(441, 1012), 1012, "any other is itself");
    Hours.take(390, 1110);
    for (var i = 0; i < 3; i++) {
        Test.assertMessage(Hours.LIGHTS[i] > 0 && Hours.LIGHTS[i] < Face.LOOKS, "each light is a colouring");
    }
    return true;
}

// Every picture there is loads and goes into the bitmap: one that the compiler spoilt is an error the face cannot
// catch, at the one minute of the day that shows it
(:test)
function testOpusPictures(logger as Logger) as Boolean {
    var w = System.getDeviceSettings().screenWidth;
    var ref = Graphics.createBufferedBitmap({:width => w, :height => w, :colorDepth => 8, :palette => WatchUi.loadResource(Face.canon()) as Array<Number>});
    var dc = (ref.get() as Graphics.BufferedBitmap).getDc();
    var screen = TextureTest.screen();
    dc.drawBitmap(0, 0, WatchUi.loadResource(Face.ground()) as BitmapResource);
    var digits = [[0, 2], [0, 9], [0, 5], [0, 9], [1, 9]] as Array<Array<Number> >;     // each place's, as Face.boxes has them
    var n = 0;
    for (var p = 0; p < 5; p++) {
        for (var d = digits[p][0]; d <= digits[p][1]; d++) {
            for (var s = 0; s < 2; s++) {
                logger.debug("place " + p + ", digit " + d + ((s == 1) ? ", standby's" : ""));
                var picture = WatchUi.loadResource(Face.patch(p, d, s == 1)) as BitmapResource;
                Test.assertMessage(picture.getWidth() > w / 5 && picture.getHeight() > w / 5, "it is a digit's size");
                ((s == 1) ? screen : dc).drawBitmap(0, 0, picture);     // standby's are in their own colours
                n++;
            }
        }
    }
    Test.assertEqualMessage(n, 76, "every digit in every place");
    return true;
}

// A face that can be told to move, and when it last asked for the settings
(:test)
class HeardView extends TextureView {
    var moving as Boolean = false;

    function initialize() {
        TextureView.initialize();
    }

    protected function also(dc as Dc, map as Graphics.BufferedBitmap, step as Number, lighting as Boolean) as Boolean {
        return moving;
    }

    function heard(ago as Number) as Void {
        _heard = System.getTimer() - ago;
    }
}

// The watch's settings are asked for at rest, not in the middle of a motion, but where it is long since they were
(:test)
function testSettingsAskedAtRest(logger as Logger) as Boolean {
    var dc = TextureTest.screen();
    var view = new HeardView();
    view.onLayout(dc);
    view.setAwake(true);
    view.show(12, 38, false, 1);
    for (var i = 0; i < 12; i++) {
        view.onUpdate(dc);
    }
    view.moving = true;
    Lib.Device.forget();
    var asked = Lib.Device.asked;
    view.heard(1000);
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Device.asked - asked, 0, "not in a motion");
    view.heard(700000);
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Device.asked - asked, 1, "but where it is long since");
    Lib.Device.forget();
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Device.asked - asked, 1, "and then not again");
    view.moving = false;
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Device.asked - asked, 2, "at rest");
    // a wake's first second is answered with those held: that is not to have asked, and a frame after it does
    view.moving = true;
    Lib.Device._at = System.getTimer() - Lib.Device.KEEP - 1000;
    Lib.Device.woke();
    view.heard(700000);
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Device.asked - asked, 2, "not in a wake's first second");
    Lib.Device._woke = null;
    view.onUpdate(dc);
    Test.assertEqualMessage(Lib.Device.asked - asked, 3, "but after it");
    TextureTest.fresh();
    return !view.plain();
}
