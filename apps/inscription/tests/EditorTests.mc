import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// The readings can be changed in the watch face editor: it is given a mark
// for each (Lib.Mark), the reading's room on the face, where a tap picks
// that reading. Before, nothing on the face was marked while a reading was
// being changed.

(:test)
module EditorTest {
    // The face drawn awake until every reading is on it
    function drawn() as [InscriptionView, Dc] {
        var settings = System.getDeviceSettings();
        var dc = (Graphics.createBufferedBitmap({:width => settings.screenWidth, :height => settings.screenHeight}).get() as Graphics.BufferedBitmap).getDc();
        var view = new InscriptionView();
        view.onLayout(dc);
        for (var f = 0; f < 12; f++) {
            view.onUpdate(dc);
        }
        return [view, dc];
    }
}

// Every reading has a room for the editor's mark: of a size to see, its
// middle on the screen, a tap there picking that reading, and its outline
// drawn without a fault; and none for a reading the face has not
(:test)
function testEditorMarksEveryReading(logger as Logger) as Boolean {
    var made = EditorTest.drawn();
    var view = made[0];
    var dc = made[1];
    var w = dc.getWidth();
    for (var slot = 1; slot <= 5; slot++) {
        var b = view.slotRoom(slot);
        Test.assertMessage(b != null, "reading " + slot + " has a room");
        if (b != null) {
            Test.assertMessage(b[2] >= w / 12 && b[3] >= w / 20, "of a size to see: " + b);
            var x = b[0] + b[2] / 2;
            var y = b[1] + b[3] / 2;
            Test.assertMessage(x > 0 && x < w && y > 0 && y < w, "on the screen: " + b);
            var hit = view.slotAt(x, y);
            Test.assertMessage(hit != null && hit == slot, "a tap in the mark picks reading " + slot + ": " + hit);
            (new Lib.Mark.Outline(b)).draw(dc);
        }
    }
    Test.assertMessage(view.slotRoom(0) == null && view.slotRoom(5 + 1) == null, "no room for a reading the face has not");
    return true;
}

// What the delegate hands the editor: something for each reading, and
// nothing for one the face has not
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
    var view = EditorTest.drawn()[0];
    var delegate = new InscriptionDelegate(view);
    var given = 0;
    for (var i = 0; i < refs.size(); i++) {
        var slot = refs[i].uniqueIdentifier;
        var mark = delegate.getComplicationDrawable(refs[i]);
        if (slot != null && slot >= 1 && slot <= 5) {
            Test.assertMessage(mark != null, "the editor is given a mark for reading " + slot);
            given++;
        } else {
            Test.assertMessage(mark == null, "and none for a reading the face has not");
        }
    }
    Test.assertEqualMessage(given, 5, "one for each reading");
    logger.debug("the editor was given " + given + " marks, as "
                 + ((WatchUi has :ComplicationDrawableRef) ? "a drawable with its box" : "a drawable"));
    return true;
}
