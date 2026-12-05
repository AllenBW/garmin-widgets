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

    // What every item of a menu draws with, made once when it opens
    class Style {
        var ink as Number;
        var quiet as Number;
        var card as Number;
        var edge as Number;
        var label as FontType;
        var sub as FontType;
        var small as FontType;

        function initialize(width as Number) {
            var c = BurpService.night() ? BurpView.NIGHT : BurpView.DAY;
            ink = c[0] as Number;
            quiet = c[5] as Number;
            edge = c[1] as Number;
            card = BurpRing.mix(c[4] as Number, 0x000000, 0.62);
            label = Lib.Fmt.vectorFont("RobotoCondensedBold", (width * LABEL_EM * BurpView.ROBOTO).toNumber(), Graphics.FONT_SMALL);
            sub = Lib.Fmt.vectorFont("RobotoCondensedRegular", (width * SUB_EM * BurpView.ROBOTO).toNumber(), Graphics.FONT_XTINY);
            small = Lib.Fmt.vectorFont("RobotoCondensedRegular", (width * SMALL_EM * BurpView.ROBOTO).toNumber(), Graphics.FONT_XTINY);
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

    var _screen as Number = 0;

    function screen() as Number {
        if (_screen == 0) {
            _screen = System.getDeviceSettings().screenWidth;
        }
        return _screen;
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
            var h = System.getDeviceSettings().screenHeight;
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

        function initialize(label as String, sub as String?, id as Object?) {
            CustomMenuItem.initialize(id, {});
            _label = label;
            _sub = sub;
        }

        // (the delegates change a setting's value in place)
        function setSubLabel(sub as String or ResourceId or Null) as Void {
            _sub = (sub instanceof String) ? sub : null;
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
            dc.setColor(s.ink, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, (h * (two ? 0.35 : 0.5)).toNumber(),
                (dc.getTextWidthInPixels(_label, s.label) <= room) ? s.label : s.sub, _label, centre);
            if (two) {
                dc.setColor(s.quiet, Graphics.COLOR_TRANSPARENT);
                dc.drawText(x, (h * 0.68).toNumber(),
                    (dc.getTextWidthInPixels(sub as String, s.sub) <= room) ? s.sub : s.small, sub as String, centre);
            }
        }
    }
}
