import Toybox.Lang;

// What she is feeding from; constants rather than an enum so the glance and
// the background service see them too
(:glance, :background) const SIDE_LEFT = 0;
(:glance, :background) const SIDE_RIGHT = 1;
(:glance, :background) const SIDE_BOTTLE = 2;

(:glance, :background) const PHASE_IDLE = 0;
(:glance, :background) const PHASE_FEED = 1;
(:glance, :background) const PHASE_BREAK = 2;    // a burp or a pause: the feeding has stopped and the feed is still open

// What the watch has to say: the view buzzes about it, and the background
// service says it when the app is closed
(:glance, :background) const CUE_NONE = 0;
(:glance, :background) const CUE_BURP_DUE = 1;     // time to try a burp: the gassy interval, or the middle of a bottle
(:glance, :background) const CUE_SIDE_LONG = 2;    // a long while on one breast
(:glance, :background) const CUE_FEED_LONG = 3;    // a long feed ("Still feeding?"), and again every AGAIN while someone answers
(:glance, :background) const CUE_BURP_TRIED = 4;   // tried long enough: no burp is fine
(:glance, :background) const CUE_BREAK_OVER = 5;   // a break this long has ended the feed
(:glance, :background) const CUE_UNANSWERED = 6;   // nobody answered "Still feeding?": the feed stopped when it was asked
(:glance, :background) const CUE_MILK_OLD = 7;     // the bottle's time from its first sip is up (formula 1 h, breast milk 2 h)
(:glance, :background) const CUE_SIDE_TIME = 8;    // the time set for this side is up (the parents' own setting)

// The timings, in seconds; 0 turns one off. The defaults follow the
// published guidance (apps/burp/TIMINGS.md has each source and its words):
//  - a burp when she changes breast and at the end, not by the clock (AAP,
//    KidsHealth, Stanford), and every 5 minutes only for a baby who is gassy
//    or spits up (KidsHealth): so burpEvery is off;
//  - "a couple of minutes should be enough" (NHS), "a minute or two max"
//    (Cleveland Clinic), and a feed carries on without one (every source);
//  - "up to 20 minutes" on the first breast (AAP symptom checker), and feeds
//    "consistently longer than about 50 minutes" are worth raising (AAP).
//    These are notes: no source ends a breastfeed by the clock;
//  - a bottle is burped "once midway and once at the end" (AAP symptom
//    checker), takes 15 to 20 minutes when paced (La Leche League, WIC) and
//    "shouldn't take more than 20" (AAP). The watch cannot see the ounces
//    gone, so the middle is 8 minutes: that number is ours, not a source's.
class BurpPlan {
    var burpTry as Number = 2 * 60;      // how long to try for a burp
    var burpEvery as Number = 0;         // a burp cue this often, counted from the last burp (also on a bottle: "every ounce" for reflux)
    var sideNote as Number = 20 * 60;    // this long on one breast
    // A time the parents set for each side (left, right): its timer counts
    // down to it and the watch says so at zero, then counts on past it; 0
    // counts up. Theirs, not the guidance's, which sets none: off by default.
    var sideTime as Array<Number> = [0, 0] as Array<Number>;
    var feedNote as Number = 50 * 60;    // this long feeding at the breast in one feed
    var bottleMid as Number = 8 * 60;    // a bottle's burp, if none has been tried by then
    var bottleNote as Number = 20 * 60;  // this long on a bottle
    // A break this long ends the feed where the feeding stopped, and so
    // does a "Still feeding?" nobody answers for this long (she fell asleep
    // on the breast, the door went); a feed begun sooner than this after
    // the last one carries it on, while that one did not have both breasts
    // (a nappy, a burp that turned into a cuddle)
    var gap as Number = 15 * 60;

    static const AGAIN = 15 * 60;        // the long-feed note comes round again this often

    function initialize() {
    }
}

// One feed, from the first latch or sip to the last: stretches of feeding
// on the left, the right or a bottle, with burps and pauses between them.
// Pure arithmetic on the times it is given (seconds), so the tests can run
// a whole feed in no time; nothing here reads a clock or the store.
class BurpSession {

    // A finished feed, as the log keeps it (BurpLog): WIDTH numbers
    enum {
        START,     // the first latch or sip
        END,       // when the feeding last stopped
        FIRST,     // the side it began on; GONE for a deleted feed
        LEFT,      // seconds on each
        RIGHT,
        BOTTLE,
        BURPS,     // burps tried
        AMOUNT,    // millilitres from the bottle, UNKNOWN when not given
        MILK,      // what the bottle held: MILK_NONE, MILK_BREAST or MILK_FORMULA
        SIP,       // the bottle's first sip (the milk's clock starts there), 0 with no bottle
        KEPT,      // 1 when some was left in the bottle
        WIDTH
    }
    static const GONE = -1;
    static const UNKNOWN = -1;
    enum { MILK_NONE, MILK_BREAST, MILK_FORMULA }

    var plan as BurpPlan;
    var phase as Number = PHASE_IDLE;
    var side as Number = SIDE_LEFT;      // feeding from this now, or before this break
    var first as Number = SIDE_LEFT;
    var start as Number = 0;
    var since as Number = 0;             // when this stretch of feeding, or this break, began
    var fed as Array<Number> = [0, 0, 0] as Array<Number>;   // seconds finished on each, the running stretch not counted
    var burps as Number = 0;
    var burping as Boolean = false;      // this break is a burp, with its countdown, rather than a pause
    var sip as Number = 0;
    var milkGood as Number = 0;          // how long this bottle is good from its first sip (seconds; 0: not known)
    var amount as Number = -1;           // a carried-on feed's bottle, kept: millilitres, what it held, whether some was left
    var milk as Number = 0;
    var kept as Number = 0;

    private var _floor as Number = 0;        // this stretch cannot have begun before this
    private var _unburped as Number = 0;     // seconds of finished feeding since the last burp
    private var _noted as Number = 0;        // the sides whose long note has been given, a bit each
    private var _long as Number = 0;         // long-feed notes given
    private var _due as Number = 0;          // burp cues given since the last burp
    private var _tried as Boolean = false;   // this burp's "long enough" has been given
    private var _was as [Number, Number] = [0, 0];   // _unburped and _due before this burp, if it turns out not to be one
    private var _asked as Number = 0;        // when "Still feeding?" was asked and not yet answered, 0 for none
    private var _milkSaid as Boolean = false;   // the bottle's time being up has been said

    static const BRUSH = 10;    // a burp shorter than this is not one: a brush of the screen, or a switch

    function initialize(plan as BurpPlan) {
        self.plan = plan;
    }

    // Feed from `to`: the feed's start when idle, a change of side while
    // feeding (no burp: it is optional), the end of a break otherwise
    function feed(to as Number, now as Number) as Void {
        if (phase == PHASE_IDLE) {
            fed = [0, 0, 0] as Array<Number>;
            burps = 0;
            sip = 0;
            milkGood = 0;
            _milkSaid = false;
            amount = UNKNOWN;
            milk = MILK_NONE;
            kept = 0;
            first = to;
            start = now;
            _floor = 0;
            _unburped = 0;
            _noted = 0;
            _long = 0;
            _due = 0;
        } else if (phase == PHASE_FEED) {
            if (to == side) {
                return;
            }
            bank(now);
            _floor = now;
        } else {
            if (burping && now - since < BRUSH) {
                burps -= 1;
                _unburped = _was[0];
                _due = _was[1];
            }
            _floor = since;
        }
        phase = PHASE_FEED;
        side = to;
        since = now;
        _asked = 0;
        if (to == SIDE_BOTTLE && sip == 0) {
            sip = now;
        }
    }

    // Stop feeding to burp her
    function burp(now as Number) as Void {
        if (rest(now)) {
            burping = true;
            burps += 1;
            _was = [_unburped, _due];
            _unburped = 0;
            _due = 0;
            _tried = false;
        }
    }

    // Stop feeding for anything else; the feed stays open
    function pause(now as Number) as Void {
        if (rest(now)) {
            burping = false;
        }
    }

    private function rest(now as Number) as Boolean {
        if (phase != PHASE_FEED) {
            return false;
        }
        bank(now);
        phase = PHASE_BREAK;
        since = now;
        _asked = 0;
        return true;
    }

    // Somebody touched the watch, pressed a button or opened the app while
    // she fed: "Still feeding?" is answered
    function still() as Void {
        _asked = 0;
    }

    // "Still feeding?" has been asked, not answered, and can still be: past
    // its 15 minutes the feed has ended where it was asked, and nothing
    // may bring it back
    function asking(now as Number) as Boolean {
        return phase == PHASE_FEED && _asked > 0 && (plan.gap <= 0 || now < _asked + plan.gap);
    }

    // She was not feeding as long as the watch was told: this stretch
    // began `seconds` later, and never after now
    function later(seconds as Number, now as Number) as Void {
        if (phase != PHASE_FEED) {
            return;
        }
        var opening = (since == start);
        var to = since + seconds;
        if (to > now) {
            to = now;
        }
        if (side == SIDE_BOTTLE && sip == since) {
            sip = to;
        }
        since = to;
        if (opening) {
            start = to;
        }
    }

    // The feed is over: its entry for the log, or null when there was none.
    // A feed ended in a break ended when the feeding stopped.
    function finish(now as Number) as Array<Number>? {
        if (phase == PHASE_IDLE) {
            return null;
        }
        var end = since;
        if (phase == PHASE_FEED) {
            bank(now);
            end = (now > since) ? now : since;
        } else if (burping && now - since < BRUSH) {
            burps -= 1;     // a burp of a few seconds is not one, here as at a switch
        }
        phase = PHASE_IDLE;
        return [start, end, first, fed[SIDE_LEFT], fed[SIDE_RIGHT], fed[SIDE_BOTTLE], burps,
                amount, milk, sip, kept] as Array<Number>;
    }

    // Carry on the feed `entry` on `to` (begun within plan.gap of its end):
    // the time between is a break, and what she had is still counted
    function reopen(entry as Array<Number>, to as Number, now as Number) as Void {
        phase = PHASE_BREAK;
        burping = false;
        first = entry[FIRST];
        start = entry[START];
        since = entry[END];
        fed = [entry[LEFT], entry[RIGHT], entry[BOTTLE]] as Array<Number>;
        burps = entry[BURPS];
        sip = entry[SIP];
        _unburped = 0;
        _asked = 0;
        _due = 0;
        // the notes already given are not given twice
        _noted = 0;
        for (var s = SIDE_LEFT; s <= SIDE_RIGHT; s++) {
            if (plan.sideNote > 0 && fed[s] >= plan.sideNote) {
                _noted |= 1 << s;
            }
            if (plan.sideTime[s] > 0 && fed[s] >= plan.sideTime[s]) {
                _noted |= 1 << (s + 2);
            }
        }
        var limit = (to == SIDE_BOTTLE) ? plan.bottleNote : plan.feedNote;
        var had = (to == SIDE_BOTTLE) ? fed[SIDE_BOTTLE] : fed[SIDE_LEFT] + fed[SIDE_RIGHT];
        _long = (limit > 0 && had >= limit) ? (had - limit) / BurpPlan.AGAIN + 1 : 0;
        feed(to, now);
        // after feed(), which starts these afresh from an idle session: a top-up keeps the bottle given before it
        amount = entry[AMOUNT];
        milk = entry[MILK];
        kept = entry[KEPT];
        milkGood = BurpStats.goodFor(milk);
        _milkSaid = sip > 0 && milkGood > 0 && sip + milkGood <= now;
    }

    // She was already feeding when the watch was told: this stretch began
    // `seconds` sooner, and no sooner than the break before it, or than
    // `floor` (the last feed's end) for the feed's first stretch
    function earlier(seconds as Number, floor as Number) as Void {
        if (phase != PHASE_FEED) {
            return;
        }
        var opening = (since == start);
        var limit = opening ? floor : _floor;
        var to = since - seconds;
        if (to < limit) {
            to = limit;
        }
        if (side == SIDE_BOTTLE && sip == since) {
            sip = to;
        }
        since = to;
        if (opening) {
            start = to;
        }
    }

    private function bank(now as Number) as Void {
        var t = now - since;
        if (t > 0) {
            fed[side] += t;
            _unburped += t;
        }
    }

    // Seconds into this stretch of feeding, or this break
    function stretch(now as Number) as Number {
        return (phase != PHASE_IDLE && now > since) ? now - since : 0;
    }

    // Seconds on `which` in this feed, the running stretch counted
    function on(which as Number, now as Number) as Number {
        return fed[which] + ((phase == PHASE_FEED && side == which) ? stretch(now) : 0);
    }

    // Seconds of feeding in this feed
    function feeding(now as Number) as Number {
        return on(SIDE_LEFT, now) + on(SIDE_RIGHT, now) + on(SIDE_BOTTLE, now);
    }

    // Seconds of this burp still to try, 0 once it has been long enough
    function burpLeft(now as Number) as Number {
        var left = plan.burpTry - stretch(now);
        return (phase == PHASE_BREAK && burping && left > 0) ? left : 0;
    }

    // The other breast: where a breastfeed goes after its burp
    function other() as Number {
        return (side == SIDE_LEFT) ? SIDE_RIGHT : SIDE_LEFT;
    }

    // True when she has had both breasts in this feed (so the next step is its end)
    function both() as Boolean {
        return fed[SIDE_LEFT] > 0 && fed[SIDE_RIGHT] > 0;
    }

    // Everything still to be said in this phase: [time, cue] each
    private function pending() as Array<[Number, Number]> {
        var out = [] as Array<[Number, Number]>;
        if (phase == PHASE_FEED) {
            if (plan.burpEvery > 0) {
                out.add([since + plan.burpEvery * (_due + 1) - _unburped, CUE_BURP_DUE]);
            }
            if (_asked > 0) {
                // asked and not answered: no more nagging, and the feed ends if nobody does
                if (plan.gap > 0) {
                    out.add([_asked + plan.gap, CUE_UNANSWERED]);
                }
            } else if (side == SIDE_BOTTLE) {
                if (plan.bottleMid > 0 && burps == 0 && _due == 0 && plan.burpEvery == 0) {
                    out.add([since + plan.bottleMid - fed[SIDE_BOTTLE], CUE_BURP_DUE]);
                }
                if (plan.bottleNote > 0) {
                    out.add([since + plan.bottleNote + _long * BurpPlan.AGAIN - fed[SIDE_BOTTLE], CUE_FEED_LONG]);
                }
            } else {
                if (side <= SIDE_RIGHT && plan.sideTime[side] > 0) {
                    // a time set for this side takes the place of the note
                    if ((_noted & (1 << (side + 2))) == 0) {
                        out.add([since + plan.sideTime[side] - fed[side], CUE_SIDE_TIME]);
                    }
                } else if (plan.sideNote > 0 && (_noted & (1 << side)) == 0) {
                    out.add([since + plan.sideNote - fed[side], CUE_SIDE_LONG]);
                }
                if (plan.feedNote > 0) {
                    out.add([since + plan.feedNote + _long * BurpPlan.AGAIN - fed[SIDE_LEFT] - fed[SIDE_RIGHT], CUE_FEED_LONG]);
                }
            }
        }
        if (phase != PHASE_IDLE && sip > 0 && milkGood > 0 && !_milkSaid) {
            out.add([sip + milkGood, CUE_MILK_OLD]);
        }
        if (phase == PHASE_BREAK) {
            if (burping && !_tried && plan.burpTry > 0) {
                out.add([since + plan.burpTry, CUE_BURP_TRIED]);
            }
            if (plan.gap > 0) {
                out.add([since + plan.gap, CUE_BREAK_OVER]);
            }
        }
        return out;
    }

    // True when the only cues still to come are burp cues by the clock
    function onlyBurps() as Boolean {
        var all = pending();
        for (var i = 0; i < all.size(); i++) {
            if (all[i][1] != CUE_BURP_DUE) {
                return false;
            }
        }
        return all.size() > 0;
    }

    // The next thing to be said and when: [time, cue], or null. The
    // background service is woken for it when the app is closed.
    function next() as [Number, Number]? {
        var all = pending();
        var best = null;
        for (var i = 0; i < all.size(); i++) {
            if (best == null || all[i][0] < best[0]) {
                best = all[i];
            }
        }
        return best;
    }

    // The cue that has fallen due by `now`: [time, cue], given once, or
    // null. Call until null. CUE_BREAK_OVER is given until the caller
    // finishes the feed, which is what it asks for. CUE_UNANSWERED turns
    // the feed into a break from the moment it was asked, so the next
    // poll is CUE_BREAK_OVER: the feed ended when nobody answered.
    function poll(now as Number) as [Number, Number]? {
        var cue = next();
        if (cue == null || cue[0] > now) {
            return null;
        }
        switch (cue[1]) {
            case CUE_BURP_DUE:
                _due += 1;
                break;
            case CUE_SIDE_LONG:
                _noted |= 1 << side;
                break;
            case CUE_SIDE_TIME:
                _noted |= 1 << (side + 2);
                break;
            case CUE_FEED_LONG:
                _long += 1;
                _asked = cue[0];
                break;
            case CUE_UNANSWERED: {
                var at = cue[0] - plan.gap;
                rest((at > since) ? at : since);
                burping = false;
                break;
            }
            case CUE_BURP_TRIED:
                _tried = true;
                break;
            case CUE_MILK_OLD:
                _milkSaid = true;
                break;
        }
        return cue;
    }

    // The minutes a cue at `at` speaks of: the side's time set, the bottle's
    // clock, minutes on this side, or minutes of feeding at the breast (or
    // on the bottle)
    function minutesFor(cue as Number, at as Number) as Number {
        if (cue == CUE_MILK_OLD) {
            return milkGood / 60;
        }
        if (cue == CUE_SIDE_TIME) {
            return (side <= SIDE_RIGHT) ? plan.sideTime[side] / 60 : 0;
        }
        if (cue == CUE_SIDE_LONG || (cue == CUE_FEED_LONG && side == SIDE_BOTTLE)) {
            return on(side, at) / 60;
        }
        if (cue == CUE_FEED_LONG) {
            return (on(SIDE_LEFT, at) + on(SIDE_RIGHT, at)) / 60;
        }
        return 0;
    }

    // When the feed ends by itself if nobody touches the watch, and how:
    // [time, CUE_BREAK_OVER or CUE_UNANSWERED], or null. Looked for past
    // any number of burp cues (with "Burp cue" every 5 minutes the six
    // the service is left never reached it: the review, 2026-11-30).
    function ending() as [Number, Number]? {
        var copy = new BurpSession(plan);
        if (!copy.load(save())) {
            return null;
        }
        for (var i = 0; i < 200; i++) {
            if (copy.onlyBurps()) {
                return null;    // nothing but burp cues to come (the long-feed note off): it never ends by itself
            }
            var cue = copy.poll(0x7FFFFFFF);
            if (cue == null) {
                return null;
            }
            if (cue[1] == CUE_BREAK_OVER || cue[1] == CUE_UNANSWERED) {
                return cue;
            }
        }
        return null;
    }

    // What there will be to say if nobody touches the watch, soonest first,
    // up to `max` of them, for the background service: [time, cue, side,
    // minutes (on the side, or of feeding, for the long notes), ...]
    function upcoming(max as Number) as Array<Number> {
        var out = [] as Array<Number>;
        var copy = new BurpSession(plan);
        if (!copy.load(save())) {
            return out;
        }
        for (var i = 0; i < max; i++) {
            var cue = copy.poll(0x7FFFFFFF);
            if (cue == null) {
                break;
            }
            out.addAll([cue[0], cue[1], copy.side, copy.minutesFor(cue[1], cue[0])] as Array<Number>);
            if (cue[1] == CUE_BREAK_OVER || cue[1] == CUE_UNANSWERED) {
                break;
            }
        }
        return out;
    }

    // The feed as the log would keep it if it ended at `now`, without ending it
    function sofar(now as Number) as Array<Number> {
        return [start, (phase == PHASE_FEED) ? now : since, first, on(SIDE_LEFT, now), on(SIDE_RIGHT, now),
                on(SIDE_BOTTLE, now), burps, amount, milk, sip, kept] as Array<Number>;
    }

    // The feed in progress as the store keeps it, so it outlives the app
    function save() as Array<Number> {
        return [phase, side, first, start, since, fed[SIDE_LEFT], fed[SIDE_RIGHT], fed[SIDE_BOTTLE], burps,
                burping ? 1 : 0, sip, _floor, _unburped, _noted, _long, _due, _tried ? 1 : 0, _was[0], _was[1],
                _asked, amount, milk, kept, milkGood, _milkSaid ? 1 : 0] as Array<Number>;
    }

    // False when `state` is not one of save's
    // An older build's saved feed (17 to 23 numbers) still loads: the
    // fields it has, the rest as a new feed's. A sideloaded update must
    // never drop a feed in progress (the review, 2026-11-30).
    function load(state as Array<Number>) as Boolean {
        if (state.size() < 17) {
            return false;
        }
        var n = state.size();
        state = state.slice(0, null);
        var defaults = [0, 0, 0, 0, 0, UNKNOWN, MILK_NONE, 0, 0, 0] as Array<Number>;
        for (var i = n; i < 25; i++) {
            state.add(defaults[i - 15]);
        }
        phase = state[0];
        side = state[1];
        first = state[2];
        start = state[3];
        since = state[4];
        fed = [state[5], state[6], state[7]] as Array<Number>;
        burps = state[8];
        burping = state[9] != 0;
        sip = state[10];
        _floor = state[11];
        _unburped = state[12];
        _noted = state[13];
        _long = state[14];
        _due = state[15];
        _tried = state[16] != 0;
        _was = [state[17], state[18]] as [Number, Number];
        _asked = state[19];
        amount = state[20];
        milk = state[21];
        kept = state[22];
        milkGood = state[23];
        _milkSaid = state[24] != 0;
        return true;
    }
}
