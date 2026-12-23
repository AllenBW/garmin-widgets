import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// Pumping: the Sides screen for a pump. The side or sides being pumped
// filled, the time of day, "PUMPING", the timer. START, or a touch
// anywhere above the letters, is Done, which asks how much; BACK is the
// menu (Done, Discard). It is not a feed: nothing here touches "since
// fed" or the next breast. The session lives in the store
// (BurpPumps.NOW), so leaving the app leaves it running.
class BurpPumpView extends WatchUi.View {

    private var _timer as Timer.Timer? = null;
    private var _wordsUntil as Number = 0;      // the buttons' words for a moment, as on the home screen
    private var _w as Number = 454;
    private var _h as Number = 454;
    private var _clockFont as FontType = Graphics.FONT_XTINY;
    private var _labelFont as FontType = Graphics.FONT_XTINY;
    private var _heroFont as FontType = Graphics.FONT_NUMBER_HOT;
    private var _letterFont as FontType = Graphics.FONT_NUMBER_THAI_HOT;
    private var _cueFonts as Array<FontType> = [Graphics.FONT_XTINY] as Array<FontType>;   // in each of their sizes (BurpView.cueFit)
    private var _running as Array<Number>? = null;      // BurpPumps.now, as it was when the screen was shown

    // the home screen's colours, day or night (BurpView.DAY and NIGHT)
    private var INK as Number = 0xF2ECE2;
    private var MILK as Number = 0xF2D9A0;
    private var QUIET as Number = 0x8A8A8A;
    private var DIM as Number = 0x5A5A5A;
    private var CUE as Number = 0xB8B2A8;

    function initialize() {
        View.initialize();
    }

    function onLayout(dc as Dc) as Void {
        _w = dc.getWidth();
        _h = dc.getHeight();
        // the words sized for the wrist as the home screen's are (BurpView's
        // fractions and rooms); the timer and the letters fill their room
        _clockFont = Lib.Fmt.wordFont("RobotoCondensedBold", _h, BurpView.CLOCK_EM * BurpView.ROBOTO, BurpView.CLOCK_MOST, Graphics.FONT_XTINY);
        _labelFont = Lib.Fmt.wordFont("RobotoCondensedRegular", _h, BurpView.LABEL_EM * BurpView.ROBOTO, BurpView.LABEL_MOST, Graphics.FONT_XTINY);
        _heroFont = Lib.Fmt.vectorFont("BionicBold", em(BurpView.HERO_EM, BurpView.BIONIC), Graphics.FONT_NUMBER_HOT);
        _letterFont = Lib.Fmt.vectorFont("BionicBold", em(BurpView.LETTERS_EM, BurpView.BIONIC), Graphics.FONT_NUMBER_THAI_HOT);
        _cueFonts = BurpView.fonts("RobotoCondensedRegular", _h, BurpView.CUE_EM * BurpView.ROBOTO, BurpView.CUE_MOST, Graphics.FONT_XTINY);
    }

    private function em(frac as Float, height as Float) as Number {
        return (_w * frac * height).toNumber();
    }

    private function px(frac as Float) as Number {
        return (_w * frac).toNumber();
    }

    function onShow() as Void {
        var night = BurpSettings.minutes("Night", 0);
        if (night == 0) {
            var hour = System.getClockTime().hour;
            night = (hour >= 21 || hour < 7) ? 1 : 2;
        }
        var c = (night == 1) ? BurpView.NIGHT : BurpView.DAY;
        INK = c[0] as Number;
        MILK = c[1] as Number;
        QUIET = c[3] as Number;
        DIM = c[4] as Number;
        CUE = c[5] as Number;
        _wordsUntil = Time.now().value() + BurpView.WORDS_FOR;
        _running = BurpPumps.now();     // read here, not in onUpdate: a read is 5 to 11 ms on the fēnix 8
        if (_timer == null) {
            var timer = new Timer.Timer();
            timer.start(method(:tick), 1000, true);
            _timer = timer;
        }
    }

    function onHide() as Void {
        var timer = _timer;
        if (timer != null) {
            timer.stop();
            _timer = null;
        }
    }

    function tick() as Void {
        WatchUi.requestUpdate();
    }

    // Done: logged, then how much
    static function done() as Void {
        var n = BurpPumps.end(Time.now().value(), -1);
        if (n >= 0) {
            BurpStore.queue(-1 - n, Time.now().value() + BurpSender.SETTLE);
            WatchUi.switchToView(new BurpAmountView(-1 - n), new BurpAmountDelegate(-1 - n), WatchUi.SLIDE_UP);
        } else {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
    }

    function onUpdate(dc as Dc) as Void {
        var running = _running;
        var t = Time.now().value();
        var centre = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(QUIET, Graphics.COLOR_TRANSPARENT);
        dc.drawText(px(BurpView.X), px(BurpView.CLOCK_Y), _clockFont, Lib.Fmt.clockAt(t), centre);
        if (running == null) {
            return;
        }
        var sides = running[1];
        var label = "PUMPING · " + ((sides == BurpPumps.BOTH) ? "BOTH" : ((sides == BurpPumps.LEFT) ? "LEFT" : "RIGHT"));
        dc.drawText(px(BurpView.X), px(BurpView.LABEL_Y), _labelFont, label, centre);
        var timer = BurpText.timer(t - running[0]);
        dc.setColor(INK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(px(BurpView.X), px(BurpView.HERO_Y), _heroFont, timer, centre);
        var xs = [px(BurpView.LEFT_X), px(BurpView.RIGHT_X)] as Array<Number>;
        var top = px(BurpView.LETTERS_BASE) - Graphics.getFontAscent(_letterFont);
        for (var k = 0; k <= 1; k++) {
            var on = sides == BurpPumps.BOTH || sides == k;
            var ch = (k == 0) ? "L" : "R";
            if (on) {
                dc.setColor(MILK, Graphics.COLOR_TRANSPARENT);
                dc.drawText(xs[k], top, _letterFont, ch, Graphics.TEXT_JUSTIFY_CENTER);
            } else {
                var d = (_w * 0.0045).toNumber() + 1;
                dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
                dc.drawText(xs[k] - d, top, _letterFont, ch, Graphics.TEXT_JUSTIFY_CENTER);
                dc.drawText(xs[k] + d, top, _letterFont, ch, Graphics.TEXT_JUSTIFY_CENTER);
                dc.drawText(xs[k], top - d, _letterFont, ch, Graphics.TEXT_JUSTIFY_CENTER);
                dc.drawText(xs[k], top + d, _letterFont, ch, Graphics.TEXT_JUSTIFY_CENTER);
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
                dc.drawText(xs[k], top, _letterFont, ch, Graphics.TEXT_JUSTIFY_CENTER);
            }
        }
        BurpRing.sweep(dc, t - running[0], MILK, DIM);     // running, with no end: as a side counting up
        cue(dc, Lib.Cues.START, "DONE", INK, timer);
        cue(dc, Lib.Cues.BACK, "MENU", QUIET, "");
    }

    // A button's word as the home screen's (BurpView.cueFit): the top one in
    // the first of its sizes that keeps clear of the timer (`under`) beside it
    private function cue(dc as Dc, angle as Number, word as String, arc as Number, under as String) as Void {
        BurpRing.button(dc, angle, Lib.Cues.SPAN, arc);
        if (Time.now().value() >= _wordsUntil) {
            return;
        }
        var a = Math.toRadians(angle);
        var x = _w / 2 + (_w * 0.455 * Math.sin(a)).toNumber() - px(0.02);
        var right = (under.length() > 0 && _cueFonts.size() > 1) ? px(BurpView.X) + dc.getTextWidthInPixels(under, _heroFont) / 2 : 0;
        BurpRing.word(dc, x, _h / 2 - (_h * 0.455 * Math.cos(a)).toNumber(), BurpView.cueFit(dc, _cueFonts, word, x, right), word, CUE);
    }
}

class BurpPumpDelegate extends WatchUi.BehaviorDelegate {

    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onSelect() as Boolean {
        return false;
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        var key = evt.getKey();
        if (key == WatchUi.KEY_ENTER || key == WatchUi.KEY_START) {
            BurpPumpView.done();
            return true;
        }
        return false;
    }

    private var _tapAt as Number = -10000;

    // A double tap above the letters is Done, as a burp is while feeding: a
    // single brush (a hand on the pump) does nothing
    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        var c = evt.getCoordinates();
        if (c[1] < BurpList.tall() * BurpView.TOP) {
            var ms = System.getTimer();
            if (ms - _tapAt <= BurpView.DOUBLE) {
                _tapAt = -10000;
                BurpPumpView.done();
            } else {
                _tapAt = ms;
            }
        }
        return true;
    }

    // BACK and MENU: Done or Discard, never a session lost on one press
    function onBack() as Boolean {
        BurpMenus.pumpMenu();
        return true;
    }

    function onMenu() as Boolean {
        BurpMenus.pumpMenu();
        return true;
    }
}
