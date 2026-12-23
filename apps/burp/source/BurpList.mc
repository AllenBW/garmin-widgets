import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Burp's menus, drawn by Burp. The watch's own Menu2 sets a label hard
// against its card's left edge on the Venu 4 and lets an app change
// nothing about it (neither alignment moves it): the owner, 2026-12-04,
// "those buttons are ill-padded". These are CustomMenus (a Menu2 still:
// the same delegates, the watch's own scrolling, touch and buttons) whose
// items are a card with its words in the middle of it, the same room
// either side whatever the screen's curve cuts off, in the home screen's
// colours, day or night.
module BurpList {

    const ITEM = 0.27;          // an item's height, of the screen
    const TITLE = 0.24;
    const CARD = 0.86;          // the card's width; its words keep PAD clear of its ends
    const PAD = 0.06;
    const GAP = 0.012;          // black above and below a card
    const LABEL_EM = 0.068;
    const SUB_EM = 0.050;
    const SMALL_EM = 0.042;     // a line too long for the card at SUB_EM
    // Words sized for the wrist (Lib.Fmt.wordFont): grown on a smaller
    // screen and for larger text to no more than these, of the screen, so
    // the two lines keep apart in the card (the smaller line's own room)
    const LABEL_MOST = 0.11;
    const SUB_MOST = 0.08;

    // What every item of a menu draws with, made once when it opens: the
    // fonts a label may take, largest first, and the fonts the second line
    // may take, largest first; each line takes the first that fits its card
    // and the last where none does. A label had its own size, or the second
    // line's when it was too long for the card: now each of those in its
    // sizes (BurpView.sizes: grown, at its least, as it was before). The
    // second line had its own size, or SMALL_EM's: now every one of their
    // sizes, largest first, down to SMALL_EM's as it was before, so a long
    // line ('12 feeds · 330 ml given · 240 ml pumped') is never smaller than
    // it was nor runs past the card where it did not. On the fēnix 8 at its
    // default text size each is the two fonts it always was.
    class Style {
        var ink as Number;
        var quiet as Number;
        var card as Number;
        var edge as Number;
        var sub as FontType;        // the second line's own, grown: the title's
        var labels as Array<FontType>;
        var subs as Array<FontType>;

        function initialize(width as Number) {
            var c = BurpService.night() ? BurpView.NIGHT : BurpView.DAY;
            ink = c[0] as Number;
            quiet = c[5] as Number;
            edge = c[1] as Number;
            card = BurpRing.mix(c[4] as Number, 0x000000, 0.62);
            labels = BurpView.fonts("RobotoCondensedBold", width, LABEL_EM * BurpView.ROBOTO, LABEL_MOST, Graphics.FONT_SMALL);
            var ownFonts = BurpView.fonts("RobotoCondensedRegular", width, SUB_EM * BurpView.ROBOTO, SUB_MOST, Graphics.FONT_XTINY);
            labels.addAll(ownFonts);
            // the second line's sizes and SMALL_EM's, largest first, each once
            var own = BurpView.sizes(width, SUB_EM * BurpView.ROBOTO, SUB_MOST);
            var small = BurpView.sizes(width, SMALL_EM * BurpView.ROBOTO, SUB_MOST);
            var smallFonts = BurpView.fonts("RobotoCondensedRegular", width, SMALL_EM * BurpView.ROBOTO, SUB_MOST, Graphics.FONT_XTINY);
            subs = [] as Array<FontType>;
            var i = 0;
            var j = 0;
            while (i < own.size() || j < small.size()) {
                if (j >= small.size() || (i < own.size() && own[i] >= small[j])) {
                    if (j < small.size() && small[j] == own[i]) {
                        j++;    // the same size twice: once
                    }
                    subs.add(ownFonts[i]);
                    i++;
                } else {
                    subs.add(smallFonts[j]);
                    j++;
                }
            }
            sub = subs[0];
        }
    }

    var _style as Style? = null;
    var _night as Boolean = false;

    function style(width as Number) as Style {
        var s = _style;
        var night = BurpService.night();
        if (s == null || night != _night) {
            s = new Style(width);
            _style = s;
            _night = night;
        }
        return s;
    }

    // The screen's width and height, asked of the watch once (they never
    // change, and the asking is 27 ms on the fēnix 8): every menu, item and
    // tap takes them from here
    var _screen as Number = 0;
    var _tall as Number = 0;

    function screen() as Number {
        if (_screen == 0) {
            measure();
        }
        return _screen;
    }

    function tall() as Number {
        if (_tall == 0) {
            measure();
        }
        return _tall;
    }

    function measure() as Void {
        var s = Lib.Device.settings();
        _screen = s.screenWidth;
        _tall = s.screenHeight;
    }

    function menu(title as String) as Menu {
        return new Menu(title);
    }

    function item(label as String, sub as String?, id as Object?) as Item {
        return new Item(label, sub, id);
    }

    class Menu extends WatchUi.CustomMenu {

        private var _title as String;

        function initialize(title as String) {
            var h = BurpList.tall();
            CustomMenu.initialize((h * ITEM).toNumber(), Graphics.COLOR_BLACK,
                {:titleItemHeight => (h * TITLE).toNumber(), :theme => null});
            _title = title;
        }

        // low in its band: the screen is narrow at the top
        function drawTitle(dc as Dc) as Void {
            var s = BurpList.style(dc.getWidth());
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            dc.setColor(s.quiet, Graphics.COLOR_TRANSPARENT);
            dc.drawText(dc.getWidth() / 2, (dc.getHeight() * 0.64).toNumber(), s.sub, _title.toUpper(),
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    class Item extends WatchUi.CustomMenuItem {

        private var _label as String;
        private var _sub as String?;
        // each line's font as fitted to the card, kept until the line or
        // the style changes (a measure is 0.24 ms on the fēnix 8)
        private var _fitStyle as Style? = null;
        private var _labelFont as FontType? = null;
        private var _subFont as FontType? = null;

        function initialize(label as String, sub as String?, id as Object?) {
            CustomMenuItem.initialize(id, {});
            _label = label;
            _sub = sub;
        }

        // (the delegates change a setting's value in place)
        function setSubLabel(sub as String or ResourceId or Null) as Void {
            _sub = (sub instanceof String) ? sub : null;
            _subFont = null;
            WatchUi.requestUpdate();
        }

        function getLabel() as String {
            return _label;
        }

        function draw(dc as Dc) as Void {
            // the screen's width, not the item's: a watch with buttons
            // keeps a strip on the left for its scroll bar and gives the
            // item the rest, so the item's middle is not the screen's
            var w = BurpList.screen();
            var h = dc.getHeight();
            var s = BurpList.style(w);
            var centre = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            var x = w / 2 - (w - dc.getWidth());    // the screen's middle, in the item
            var gap = (w * GAP).toNumber() + 1;
            var half = (w * CARD / 2).toNumber();
            if (half > x - 2 * gap) {
                half = x - 2 * gap;                 // clear of the scroll bar, and as far the other way
            }
            var cw = 2 * half;
            var radius = (w * 0.07).toNumber();
            dc.setColor(s.card, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(x - half, gap, cw, h - 2 * gap, radius);
            if (isFocused()) {
                // a watch worked by its buttons: which one START will choose
                dc.setColor(s.edge, Graphics.COLOR_TRANSPARENT);
                dc.setPenWidth((w * 0.006).toNumber() + 1);
                dc.drawRoundedRectangle(x - half, gap, cw, h - 2 * gap, radius);
                dc.setPenWidth(1);
            }
            var room = cw - 2 * (w * PAD).toNumber();
            var sub = _sub;
            var two = sub != null && sub.length() > 0;
            if (_fitStyle != s) {
                _fitStyle = s;
                _labelFont = null;
                _subFont = null;
            }
            var font = _labelFont;
            if (font == null) {
                font = Lib.Fmt.fitFont(dc, _label, s.labels, room);
                _labelFont = font;
            }
            dc.setColor(s.ink, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, (h * (two ? 0.35 : 0.5)).toNumber(), font, _label, centre);
            if (two) {
                font = _subFont;
                if (font == null) {
                    font = Lib.Fmt.fitFont(dc, sub as String, s.subs, room);
                    _subFont = font;
                }
                dc.setColor(s.quiet, Graphics.COLOR_TRANSPARENT);
                dc.drawText(x, (h * 0.68).toNumber(), font, sub as String, centre);
            }
        }
    }
}
