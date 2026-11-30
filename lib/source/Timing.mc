import Toybox.Lang;
import Toybox.System;

module Lib {

    // How quickly a face lights, for the watch's log
    // (GARMIN/Apps/LOGS/<NAME>.TXT, which scripts/watch.sh push creates; a
    // watch without the file writes nothing). From a start (the view made)
    // or a wake (onExitSleep), it prints the first lit frame and any slow
    // frame after it, then the moment the face has settled:
    //   "<Face>: start +12 ms: a frame of 430 ms, the part 0"
    //   "<Face>: start: settled in 1470 ms, 2 frames, the slowest 915 ms"
    // and, once a wake has settled, what the sleep before it cost:
    //   "<Face>: standby: 31 frames, 4 ms each, the slowest 9 ms, 6 while lit"
    // (a watch may ask for a frame many times a minute in always-on, and
    // for several once the screen is lit but before onExitSleep: those are
    // the ones "while lit", drawn as standby on a lit screen).
    // The same lines come out of the simulator, to compare a change.
    // A wake's lines are kept and written a second after it has settled
    // (Lines): the frame they tell of must not wait for them.
    //
    // All of it is for development: a release build (the store's package,
    // scripts/package.sh builds with -r) gets the (:release) stubs below,
    // which keep no time, build no line and print nothing. A face's own
    // lines go through say(), or a (:debug) function of its own where the
    // line is built often (the owner, 2026-11-29: "strips all logging but
    // keep it in there for dev work").
    (:timing)
    module Timing {

        const SLOW = 100;        // ms: a frame worth a line of its own

        // A line for the log, in a development build only
        (:debug)
        function say(text as String) as Void {
            System.println(text);
        }

        (:release)
        function say(text as String) as Void {
        }

        // Lines for the log, kept and written later. Once the log has been
        // idle about a second (a sleep, a pause) the fēnix 8 takes 160 to
        // 350 ms over the next line, where it takes 7 over one that follows
        // another; and a frame is not seen until onUpdate returns. So a
        // wake's lines wait here, and are written in a frame a second after
        // the face has settled, when nothing on it is changing.
        (:debug)
        class Lines {
            const HOLD = 1000;       // ms after settled()
            const MOST = 16;         // lines kept: a wake cut short by the next sleep keeps its own for later
            private var _kept as Array<String> = [] as Array<String>;
            private var _lost as Number = 0;
            private var _at as Number = -1;      // when to write; -1 while a wake is still being timed
            private var _open as Boolean = false;    // a wake is being timed

            function keep(line as String) as Void {
                if (_kept.size() < MOST) {
                    _kept.add(line);
                } else {
                    _lost++;
                }
            }

            // How many lines wait
            function waiting() as Number {
                return _kept.size();
            }

            // A wake began: nothing is written until it has settled
            function wake() as Void {
                _open = true;
                _at = -1;
            }

            function settled(now as Number) as Void {
                _open = false;
                _at = now + HOLD;
            }

            // A line that tells of no one frame (what a strike cost): with
            // a wake's own once it is over, or a second from now
            function later(line as String, now as Number) as Void {
                keep(line);
                if (!_open && _at < 0) {
                    _at = now + HOLD;
                }
            }

            // In every lit frame once settled: the lines, when their time has
            // come. A slow write says so, for the next reading of the log.
            function write(name as String, now as Number) as Void {
                if (_at < 0 || now < _at || _kept.size() == 0) {
                    return;
                }
                for (var i = 0; i < _kept.size(); i++) {
                    System.println(_kept[i]);
                }
                var took = System.getTimer() - now;
                if (took >= SLOW || _lost > 0) {
                    System.println(name + ": the log: " + _kept.size() + " lines written in " + took + " ms, " + _lost + " lost");
                }
                _kept = [] as Array<String>;
                _lost = 0;
                _at = -1;
            }
        }

        (:debug)
        class Log {
            var part as Number = 0;              // this frame's ms in the face's own costly part (a border, the loads)
            private var _name as String;
            private var _since as Number;        // when the face started or woke; -1 once settled
            private var _why as String = "start";
            private var _frames as Number = 0;
            private var _slowest as Number = 0;
            private var _asleep as Number = 0;       // standby frames since the last line, and their ms
            private var _asleepMs as Number = 0;
            private var _asleepSlowest as Number = 0;
            private var _asleepLit as Number = 0;    // of them, those the watch asked for with the screen lit
            private var _lines as Lines = new Lines();   // a wake's lines, written once it is over

            function initialize(name as String) {
                _name = name;
                _since = System.getTimer();
            }

            // onExitSleep
            function wake() as Void {
                _since = System.getTimer();
                _why = "wake";
                _frames = 0;
                _slowest = 0;
                _lines.wake();
            }

            // A line: a start's at once (the log was written to as the face
            // loaded, and a start left early would lose them), a wake's kept
            private function say(line as String) as Void {
                if (_why.equals("wake")) {
                    _lines.keep(line);
                } else {
                    System.println(line);
                }
            }

            // A line of the face's own that can wait (what a strike cost):
            // written when no frame has to wait for it
            function note(line as String) as Void {
                _lines.later(line, System.getTimer());
            }

            // How many of a wake's lines wait to be written
            function kept() as Number {
                return _lines.waiting();
            }

            // Whether a start or a wake is still being timed
            function timing() as Boolean {
                return _since >= 0;
            }

            // At the end of each standby (low power) onUpdate, with
            // System.getTimer() from its top. Nothing is printed while the
            // watch sleeps; the line comes when the next wake has settled.
            function standby(started as Number) as Void {
                var took = System.getTimer() - started;
                _asleep++;
                _asleepMs += took;
                _asleepSlowest = (took > _asleepSlowest) ? took : _asleepSlowest;
                if ((System has :getDisplayMode) && System.getDisplayMode() == System.DISPLAY_MODE_HIGH_POWER) {
                    _asleepLit++;
                }
            }

            // How many standby frames are waiting for their line
            function asleep() as Number {
                return _asleep;
            }

            // At the end of each lit onUpdate, with System.getTimer() from its
            // top: `settled` when nothing more is due (no motion, nothing
            // left to draw over later frames)
            function frame(started as Number, settled as Boolean) as Void {
                var now = System.getTimer();
                if (_since < 0) {
                    _lines.write(_name, now);
                    return;
                }
                var took = now - started;
                if (_frames == 0 || took >= SLOW) {
                    say(_name + ": " + _why + " +" + (started - _since) + " ms: a frame of " + took + " ms, the part " + part);
                }
                _frames++;
                _slowest = (took > _slowest) ? took : _slowest;
                part = 0;
                if (settled) {
                    say(_name + ": " + _why + ": settled in " + (now - _since) + " ms, " + _frames + " frames, the slowest " + _slowest + " ms");
                    _since = -1;
                    _lines.settled(now);
                    if (_asleep > 0) {
                        say(_name + ": standby: " + _asleep + " frames, " + (_asleepMs / _asleep) + " ms each, the slowest "
                            + _asleepSlowest + " ms, " + _asleepLit + " while lit");
                        _asleep = 0;
                        _asleepMs = 0;
                        _asleepSlowest = 0;
                        _asleepLit = 0;
                    }
                }
            }
        }

        // A release build's: the same calls, and nothing done
        (:release)
        class Lines {
            function keep(line as String) as Void {
            }

            function waiting() as Number {
                return 0;
            }

            function wake() as Void {
            }

            function settled(now as Number) as Void {
            }

            function later(line as String, now as Number) as Void {
            }

            function write(name as String, now as Number) as Void {
            }
        }

        (:release)
        class Log {
            var part as Number = 0;

            function initialize(name as String) {
            }

            function wake() as Void {
            }

            function note(line as String) as Void {
            }

            function kept() as Number {
                return 0;
            }

            function timing() as Boolean {
                return false;
            }

            function standby(started as Number) as Void {
            }

            function asleep() as Number {
                return 0;
            }

            function frame(started as Number, settled as Boolean) as Void {
                part = 0;
            }
        }
    }
}
