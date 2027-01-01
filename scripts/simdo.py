#!/usr/bin/env python3
"""simdo.py: one run of a .prg in this computer's own simulator, for
scripts/simpool.py, which says which (CIQ_POOL_PLACE=<machine>:<n>) and
hands them out. Not meant to be run by hand: simpool.py do is.

  simdo.py [options] <prg> <device> [monkeydo args, e.g. -t [test]]
    --fresh       a new simulator first (a crashed app leaves it refusing
                  every later load); there is one anyway when the watch
                  changes or none runs
    --clear       the app's stored settings and data deleted first
    --note-first  say "simdo: first load" when this isn't a repeat of the
                  load before it (for a tool that times)
    --seconds N   stop after N s (600)
    --until RE    stop at the first output line that matches
    --shot PNG    once the app has drawn and the picture holds still, save
                  the simulator's window there and stop
    --film DIR    the window photographed over and over, for an app that prints
                  "film <its own number> <ms>" as it begins, until that many ms
                  have gone: <ms>.png, by the middle of the time it took (on a
                  busy computer one takes seconds), counted from that line
    --log FILE    monkeydo's output
  simdo.py --stop    quit this place's simulator and forget its storage

Exit: 0 it ran, 4 the simulator refused the load, 5 no window to capture.
The simulator is scripts/simprivate.sh's, in the pool's folder: its own
home, storage and port, and an app that never comes to the front. An alert
it puts on the screen ("There is no data connection") is answered at once,
and said.
"""
import os
import re
import signal
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
POOL = Path(os.environ.get("CIQ_POOL_DIR") or Path.home() / ".ciq-simpool")
PLACE = os.environ.get("CIQ_POOL_PLACE", "here:1")
DIR = POOL / PLACE.replace(":", "-")
N = int(PLACE.split(":")[1])
ENV = {**os.environ, "CIQ_SIM_ID": f"pool-{PLACE.replace(':', '-')}", "CIQ_PRIVATE_DIR": str(DIR)}
SIM = str(ROOT / "scripts/simprivate.sh")
STORE = DIR / "tmp/com.garmin.connectiq/GARMIN/APPS"
LAST = DIR / "last-load"
REFUSED = re.compile(r"Unable to connect|Connection refused|isn't running")


def say(text):
    print("simdo: " + text, file=sys.stderr, flush=True)


def sim(*args, **kw):
    return subprocess.run([SIM, *args], env=ENV, stdin=subprocess.DEVNULL, capture_output=True, text=True, **kw)


def pid():
    """its process, "" when it isn't running (read here: a shell to ask costs a second on a busy computer)"""
    try:
        p = (DIR / "pid").read_text().split()[0]
        os.kill(int(p), 0)
        return p
    except (OSError, ValueError, IndexError):
        return ""


def helper(name):
    """a Swift helper, compiled once and again when its source is newer"""
    src, out = ROOT / f"scripts/{name}.swift", POOL / f"bin/{name}"
    if not out.exists() or out.stat().st_mtime < src.stat().st_mtime:
        out.parent.mkdir(parents=True, exist_ok=True)
        new = out.with_suffix(f".{os.getpid()}")
        if subprocess.run(["swiftc", str(src), "-o", str(new)], capture_output=True).returncode != 0:
            return None
        new.replace(out)
    return str(out)


def windows():
    """this simulator's window ids, the newest first; None where they can't be read"""
    tool = helper("windows") if sys.platform == "darwin" else None
    if not tool:
        return None
    ids = subprocess.run([tool, pid() or "0"], capture_output=True, text=True).stdout.split()
    return sorted(map(int, ids), reverse=True)


def stop():
    sim("stop")
    # one that would not quit when asked, by this place's own folder in its path
    subprocess.run(["pkill", "-9", "-f", f"{DIR}/bin/CIQPrivate.app/"], capture_output=True)
    for lock in (DIR / "home").glob("Sim-*"):
        lock.unlink()


def start(device):
    stop()
    began = time.time()
    for attempt in range(4):
        # ports of this place's own, since two simulators started together took the same free one, and
        # another each time: the port of one just stopped is refused for half a minute, and the new
        # one then sits on some other (one start in ten lost over a minute to it, 2026-12-24)
        count = DIR / "starts"
        n = int(count.read_text()) + 1 if count.exists() else 0
        DIR.mkdir(parents=True, exist_ok=True)
        count.write_text(str(n))
        ENV["CIQ_PRIVATE_PORT_FROM"] = str(1300 + 20 * N + n % 16)
        ran = sim("start")
        if ran.returncode == 0:
            for _ in range(60):             # its window is up before it takes a load
                w = windows()
                if w is None:
                    time.sleep(8)
                if w is None or w:
                    break
                time.sleep(1)
            time.sleep(float(os.environ.get("CIQ_SETTLE", "4")))
            say(f"a new simulator for {device} in {time.time() - began:.0f} s" + (f", at the {attempt + 1}. try" if attempt else ""))
            return True
        time.sleep(3)
    say("the simulator would not start: " + (ran.stderr or ran.stdout).strip()[-300:])
    return False


def answer_alerts():
    tool = helper("simalerts") if sys.platform == "darwin" else None
    if tool:
        said = subprocess.run([tool], capture_output=True, text=True).stdout
        if re.search(r"answered: [1-9]", said):
            say("the app put a \"no data connection\" alert on the screen; answered")


def main(argv):
    if argv[:1] == ["--stop"]:
        stop()
        subprocess.run(["rm", "-rf", str(DIR / "tmp"), str(LAST)])
        return 0
    opts, flags = {"--seconds": "600"}, set()
    while argv and argv[0].startswith("--"):
        o = argv.pop(0)
        if o in ("--fresh", "--clear", "--note-first"):
            flags.add(o)
        elif o in ("--seconds", "--until", "--shot", "--film", "--log"):
            opts[o] = argv.pop(0)
        else:
            say(f"unknown option {o}")
            return 2
    prg, device, rest = os.path.abspath(argv[0]), argv[1], argv[2:]
    log = opts.get("--log") or prg[:-4] + ".run.log"
    DIR.mkdir(parents=True, exist_ok=True)
    was = LAST.read_text().split("\n") if LAST.exists() else ["", ""]
    name = os.path.basename(prg)
    child = None

    def end(*_):
        if child and child.poll() is None:
            os.killpg(child.pid, signal.SIGTERM)
            try:
                child.wait(3)
            except subprocess.TimeoutExpired:
                os.killpg(child.pid, signal.SIGKILL)
    signal.signal(signal.SIGTERM, lambda s, _: (end(), sys.exit(143)))

    for attempt in range(3):
        fresh = "--fresh" in flags or attempt > 0 or was[0] != device or not pid()
        if fresh and not start(device):
            return 4
        if "--note-first" in flags and (fresh or was != [device, name]):
            say("first load (the simulator restarted or ran something else since this app's last)")
        LAST.write_text(f"{device}\n{name}")
        if "--clear" in flags:
            # one record to an app, under the name of the first .prg of it that this simulator ever
            # loaded: so the app's name up to its first hyphen, with any ending
            app = name.rsplit(".", 1)[0].upper().split("-")[0]
            # DATA/MEDIA/OBJSTORE/<app>/config is what was chosen for it in the watch's face editor
            # (WatchFaceConfig): a run that chose there left its choices to every later run of the face
            for f in [*STORE.glob("SETTINGS/*"), *STORE.glob("DATA/*"), *STORE.glob("OBJSTORE/*"),
                      *STORE.glob("DATA/MEDIA/OBJSTORE/*")]:
                if f.name.split(".")[0].split("-")[0] == app:
                    subprocess.run(["rm", "-rf", str(f)])
        with open(log, "w") as out:
            # to a file, not a pipe: the SDK's shell helper keeps a pipe open after the run
            child = subprocess.Popen([SIM, "do", prg, device, *rest], env=ENV, stdin=subprocess.DEVNULL,
                                     stdout=out, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            code = follow(child, log, opts, device)
        finally:
            end()
        answer_alerts()
        if code != "again":
            return code
        say(f"the simulator quit or refused the load (try {attempt + 1} of 3)")
    return 4


def film(child, text, folder, until):
    """--film: 0, 5 with no window, or "again" when the simulator refused the load or quit"""
    for old in Path(folder).glob("*.png"):
        old.unlink()                    # a try before this one's
    line = None
    while not line:
        if REFUSED.search(text()) or not pid():
            return "again"
        if child.poll() is not None or time.time() > until:
            return 0                    # it never began: its output says why
        time.sleep(0.05)
        line = re.search(r"^film \d+ (\d+)\s*$", text(), re.M)
    zero = time.time()
    window, now = next(iter(windows() or []), None), Path(folder) / "now.png"
    if window is None:
        say("no simulator window to photograph")
        return 5
    began = zero
    while began < min(until, zero + int(line[1]) / 1000):
        if child.poll() is not None:
            break
        if not pid():
            return "again"
        began = time.time()
        subprocess.run(["screencapture", "-x", "-o", "-l", str(window), str(now)], capture_output=True)
        if now.exists():
            now.replace(Path(folder) / f"{((began + time.time()) / 2 - zero) * 1000:06.0f}.png")
        time.sleep(0.1)
    return 0


def follow(child, log, opts, device):
    """until the run is over: 0, 5, or "again" when the simulator died or refused with nothing said"""
    began = time.time()
    text = lambda: open(log, errors="replace").read()
    limit = float(opts["--seconds"])
    looked = began
    if "--film" in opts:
        return film(child, text, opts["--film"], began + limit)
    if "--shot" in opts:
        while time.time() - began < 6 or (time.time() - began < 40 and not windows()):
            if REFUSED.search(text()) or not pid():
                return "again"
            time.sleep(1)
        # A run that says when it is done (--until) is not judged by its picture holding still: one
        # that draws the same frame again and again holds still while it is still drawing, and was
        # stopped before its last frames (a face of 155 ms frames, forty of them, one run in two)
        while "--until" in opts and time.time() - began < limit and not re.search(opts["--until"], text(), re.M):
            if REFUSED.search(text()) or not pid():
                return "again"
            time.sleep(0.5)
        shot, before, still = opts["--shot"], None, False
        for _ in range(12):
            for w in windows() or []:
                subprocess.run(["screencapture", "-x", "-o", "-l", str(w), shot], capture_output=True)
                if os.path.exists(shot):
                    break
            now = open(shot, "rb").read() if os.path.exists(shot) else None
            if now and now == before:
                still = True
                break
            before = now
            time.sleep(2)
        if REFUSED.search(text()):
            return "again"
        if not os.path.exists(shot):
            say("no simulator window to capture")
            return 5
        if not still:
            say("the picture was still changing; saved the last frame")
        return 0
    while child.poll() is None and time.time() - began < limit:
        if "--until" in opts and re.search(opts["--until"], text(), re.M):
            break
        if time.time() - looked > 5:
            looked = time.time()
            answer_alerts()
            if not pid():
                return "again"          # it quit under the run: nothing it said so far is a result
        time.sleep(0.5)
    return "again" if REFUSED.search(text()) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
