import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Lang;
import Toybox.Test;
import Toybox.WatchUi;

// The readings can be changed in the watch face editor: it is given a mark
// for each of the three (Lib.Mark), the reading's room, where a tap picks
// that reading. Before, nothing on the face was marked while a reading was
// being changed.

// Every reading has a room for the editor's mark: on the screen, of a size
// to see, a tap in its middle picking that reading, apart from the others',
// and its outline drawn without a fault
(:test)
function testEditorMarksEveryReading(logger as Logger) as Boolean {
    var dc = ContourTest.screen();
    var w = dc.getWidth();
    var view = new ContourView();
    view.onLayout(dc);
    var rooms = [] as Array<Array<Number> >;
    for (var slot = 1; slot <= Lib.Readings.SLOTS; slot++) {
        var b = Lib.Readings.room(slot);
        Test.assertMessage(b[2] > w / 8 && b[3] >= w / 20, "reading " + slot + " has a mark of a size to see: " + b);
        Test.assertMessage(b[0] >= 0 && b[1] >= 0 && b[0] + b[2] <= w && b[1] + b[3] <= w, "on the screen: " + b);
        var hit = Lib.Readings.slotAt(b[0] + b[2] / 2, b[1] + b[3] / 2);
        Test.assertMessage(hit != null && hit == slot, "a tap in the mark picks reading " + slot + ": " + hit);
        (new Lib.Mark.Outline(b)).draw(dc);
        rooms.add(b);
    }
    for (var i = 0; i < rooms.size(); i++) {
        for (var j = i + 1; j < rooms.size(); j++) {
            var a = rooms[i];
            var b = rooms[j];
            var apart = a[0] + a[2] <= b[0] || b[0] + b[2] <= a[0] || a[1] + a[3] <= b[1] || b[1] + b[3] <= a[1];
            Test.assertMessage(apart, "the marks of readings " + (i + 1) + " and " + (j + 1) + " are apart");
        }
    }
    view.release();
    return true;
}

// What the delegate hands the editor: something for each of the three, and
// nothing for a reading the face has not
(:test)
function testEditorIsGivenTheMarks(logger as Logger) as Boolean {
    if (!(Application has :WatchFaceConfig)) {
        logger.debug("no watch face editor here");
        return true;
    }
    var config = WatchFaceConfig.getSettings(null);
    var refs = (config != null) ? config.complicationSettings : null;
    if (refs == null || refs.size() == 0) {
        logger.debug("the editor has no readings here");
        return true;
    }
    var view = new ContourView();
    view.onLayout(ContourTest.screen());
    var delegate = new ContourDelegate(view);
    var given = 0;
    for (var i = 0; i < refs.size(); i++) {
        var slot = refs[i].uniqueIdentifier;
        var mark = delegate.getComplicationDrawable(refs[i]);
        if (slot != null && slot >= 1 && slot <= Lib.Readings.SLOTS) {
            Test.assertMessage(mark != null, "the editor is given a mark for reading " + slot);
            given++;
        } else {
            Test.assertMessage(mark == null, "and none for a reading the face has not");
        }
    }
    Test.assertEqualMessage(given, Lib.Readings.SLOTS, "one for each of the three");
    logger.debug("the editor was given " + given + " marks, as "
                 + ((WatchUi has :ComplicationDrawableRef) ? "a drawable with its box" : "a drawable"));
    view.release();
    return true;
}
