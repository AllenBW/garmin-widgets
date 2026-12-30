#!/usr/bin/env python3
"""simpool.py: hands out the simulators, so that nobody has to choose one,
or know who else is working.

  scripts/simpool.py do [options] <prg> <device> [monkeydo args]
        run a built .prg in the next free simulator and give it back
          --want RE    the run counts only when its output has a line matching
                       RE (PASSED, for tests). When it hasn't, and other jobs
                       ran beside it, it gets one run alone, and that one
                       counts; the output says so
          --same       the same program, byte for byte, that already had its
                       --want line on this watch isn't run again (three days;
                       CIQ_POOL_FORCE=1 runs it all the same)
          --alone      wait until nothing else runs on that machine, and let
                       nothing start there until it is done
          --urgent     go before the others waiting (or CIQ_POOL_URGENT=1)
          --here       only on this computer
          --what TEXT  what status calls it
          --fresh --clear --note-first --seconds N --until RE --shot PNG
          --log FILE   as scripts/simdo.py has them, and --film DIR with
                       --here: only this computer's simulators can be filmed
  scripts/simpool.py status        who holds what, since when; who waits, in order
  scripts/simpool.py check         exit 0 when a simulator can be had, else 3 and why
  scripts/simpool.py next <ticket> that waiting job goes next
  scripts/simpool.py mac off|on|N  this computer's simulators: never, or when
                                   the other machine is away; at most N at once
                                   (0: as simpool.ini has it)
  eval "$(scripts/simpool.py take [--alone] [--here] [--what TEXT] --pid $$)"
  scripts/simpool.py give          keep one simulator over several `do`s (each
                                   goes to it), then give it back. `give` says
                                   "alone", or "beside" when others ran too

First come, first served: a job waits in one line for whichever simulator is
free first. The machines are in simpool.ini beside scripts/ (without one:
this computer, three at once): the first that answers is used, this computer
only when no other does. GW_SIM=<machine> asks for one by name.

A job whose machine goes away in the middle goes back to its place in the
line and says so. A job that is killed, however it is killed, gives its
simulator back: a small process of its own watches for that, and so does
everyone who waits. Timing (--alone) closes one machine, never both.

The line is one file for every checkout on this computer, ~/.ciq-simpool
(CIQ_POOL_DIR), with a log of every job, jobs.tsv. Simulators started past
the pool are counted, never touched. Needs the shell sandbox off. Exit
codes are the run's own; 1, the --want line isn't there; 3, no simulator to
be had; 75, the machine of a kept simulator (take) went away: take again.
"""
import configparser
import contextlib
import fcntl
import hashlib
import json
import os
import re
import shlex
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
POOL = Path(os.environ.get("CIQ_POOL_DIR") or Path.home() / ".ciq-simpool")
ME = os.environ.get("CIQ_SIM_ID") or ROOT.name
GONE = 3                    # a machine's `do` and `check` say with this that the machine is away
AWAY = 75
UP_FOR, DOWN_FOR, REFUSED_FOR = 300, 120, 900   # seconds a look at a machine is good for; refused: a key waiting for approval, and each look asks again
BAD_FOR = 600               # and one simulator of a machine that is there, after it failed under a job
KEEP = 3 * 86400
POLL = float(os.environ.get("CIQ_POOL_POLL", "2"))
TAG = "simpool: "


def say(text):
    print(TAG + text, file=sys.stderr, flush=True)


# ---- the machines ----------------------------------------------------------

class Machine:
    def __init__(self, name, box):
        self.name = name
        self.here = box.getboolean("here", False)
        self.places = box.getint("places", 1)
        self.check = box.get("check", "")
        self.do = box.get("do", "scripts/simdo.py" if self.here else "")
        self.clean = box.get("clean", "scripts/simdo.py --stop" if self.here and "do" not in box else "")


def machines():
    ini = configparser.ConfigParser(interpolation=None)
    path = Path(os.environ.get("CIQ_POOL_INI") or ROOT / "simpool.ini")
    if path.exists():
        ini.read(path)
    else:
        ini.read_string("[here]\nhere = yes\nplaces = 3\n")
    return [Machine(n, ini[n]) for n in ini.sections()]


MACHINES = machines()
BY_NAME = {m.name: m for m in MACHINES}
HERE = next((m for m in MACHINES if m.here), None)


def command(line):
    words = shlex.split(line)
    first = ROOT / words[0]
    return [str(first) if first.exists() else words[0]] + words[1:]


def place_env(place):
    env = dict(os.environ)
    env.update(CIQ_POOL_PLACE=place, CIQ_POOL_RUN="1", CIQ_POOL_DIR=str(POOL))
    env.pop("JAVA_TOOL_OPTIONS", None)      # a build's own temporary folder, gone by now
    return env


# ---- processes -------------------------------------------------------------

def started(pids):
    """{pid: when it started}, for those alive: a number alone may be another process by now"""
    pids = [str(p) for p in set(pids) if p]
    if not pids:
        return {}
    out = subprocess.run(["ps", "-o", "pid=,lstart=", "-p", ",".join(pids)],
                         capture_output=True, text=True, env={**os.environ, "LC_ALL": "C"}).stdout
    return {int(l.split(None, 1)[0]): l.split(None, 1)[1].strip() for l in out.splitlines() if l.strip()}


def end_groups(groups):
    """stop the process groups a job started: asked first, then made to"""
    now = started([g for g, _ in groups])
    ours = [g for g, s in groups if now.get(g, s) == s]     # the leader gone: the group's number is still its own
    for sig, wait in ((signal.SIGTERM, 4), (signal.SIGKILL, 1)):
        left = []
        for g in ours:
            with contextlib.suppress(ProcessLookupError, PermissionError):
                os.killpg(g, sig)
                left.append(g)
        ours = left
        until = time.time() + wait
        while ours and time.time() < until:
            time.sleep(0.2)
            for g in list(ours):
                try:
                    os.killpg(g, 0)
                except (ProcessLookupError, PermissionError):
                    ours.remove(g)
        if not ours:
            return


def outsiders(state):
    """The simulators running here that the pool didn't start, and who times past it ({machine: checkout}).
    A checkout from before the pool starts its own; those at work are counted against this computer's
    places."""
    old = state.get("outside") or {}
    if time.time() - old.get("at", 0) < 5:
        return old["n"], old["timing"]
    ps = subprocess.run(["ps", "-axo", "pid=,%cpu=,etime=,command="], capture_output=True, text=True, errors="replace").stdout
    n, timing = 0, {}
    for line in ps.splitlines():
        pid, cpu, age, cmd = (line.split(None, 3) + [""] * 4)[:4]
        if "/Contents/MacOS/ciqprivate" in cmd and str(POOL) not in cmd and "grep" not in cmd:
            n += float(cpu) >= 3 or re.match(r"00:[0-2]", age) is not None      # one left open with nothing going on takes no room
        elif re.match(r"\S*bash (\S*/)?timing\.sh ", cmd):
            # one from a checkout that has the pool takes its turn in the line; an older one times on its own
            cwd = subprocess.run(["lsof", "-a", "-p", pid, "-d", "cwd", "-Fn"], capture_output=True, text=True).stdout
            cwd = next((l[1:] for l in cwd.splitlines() if l.startswith("n")), "")
            script = Path(cwd, cmd.split()[1])
            if cwd and script.exists() and not (script.resolve().parent.parent / "scripts/simpool.py").exists():
                # which machine it times on can't be read off it: this one, when the others are away or
                # its simulator is here
                other = next((m.name for m in MACHINES if not m.here), None)
                up = other and (state["machines"].get(other) or {}).get("up")
                here = not up or f"ciq-private-{script.resolve().parent.parent.name}/" in ps
                where = HERE.name if HERE and here else other
                timing[where] = script.resolve().parent.parent.name
    lock = Path(os.environ.get("CIQ_SIM_LOCK", "/tmp/ciq-simulator.lock"))      # the shared one, scripts/simlock.sh
    with contextlib.suppress(OSError, ValueError):
        held = dict(l.split("=", 1) for l in lock.read_text().splitlines() if "=" in l)
        ours = {t["who"] for t in state["tickets"].values() if t["state"] == "holding"}
        if int(held.get("until", 0)) > time.time() and held.get("owner") not in ours and "/Contents/MacOS/simulator" in ps:
            n += 1
    state["outside"] = {"at": time.time(), "n": n, "timing": timing}
    return n, timing


# ---- the line --------------------------------------------------------------

@contextlib.contextmanager
def the_line():
    """the state, read and written by one process at a time"""
    try:
        POOL.mkdir(parents=True, exist_ok=True)
        lock = open(POOL / "lock", "a")
    except OSError as e:
        sys.exit(f"{TAG}can't write {POOL} ({e}): simulator runs need the shell sandbox off")
    with lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        path = POOL / "line.json"
        try:
            state = json.loads(path.read_text())
        except (OSError, ValueError):
            state = {}
        for key, empty in (("next", 1), ("tickets", {}), ("machines", {}), ("mac", {}), ("bad", {})):
            state.setdefault(key, empty)
        yield state
        tmp = POOL / "line.json.new"
        tmp.write_text(json.dumps(state, indent=1))
        tmp.replace(path)


def places(state, m):
    return max(1, int(state["mac"].get("places") or m.places)) if m.here else m.places


def candidates(state, t):
    """the machines this job may go to now; None while that isn't known yet"""
    if t["on"]:
        m = BY_NAME.get(t["on"])
        if m is None:
            return []
        if m.here:
            return [m]
        look = state["machines"].get(m.name)
        return None if look is None else [m] if look["up"] else []
    others = [m for m in MACHINES if not m.here]
    looks = [state["machines"].get(m.name) for m in others]
    now = time.time()
    broken = {m.name for m in others if all(state["bad"].get(f"{m.name}:{n + 1}", 0) > now for n in range(m.places))}
    up = [m for m, l in zip(others, looks) if l and l["up"] and m.name not in broken]
    if up:
        return up
    if any(l is None for l in looks):
        return None
    if HERE and (not others or state["mac"].get("open", True)):
        return [HERE]
    return []


def in_order(state):
    waiting = [t for t in state["tickets"].values() if t["state"] == "waiting"]
    return sorted(waiting, key=lambda t: (-t["urgent"], t["seq"]))


def deal(state):
    """give the free simulators to those waiting, in order. Called with the line held, by whoever looks"""
    on = {m.name: [t for t in state["tickets"].values() if t["state"] in ("holding", "cleaning") and t["place"].split(":")[0] == m.name] for m in MACHINES}
    out_n, out_timing = outsiders(state) if HERE and HERE.do.startswith("scripts/simdo.py") else (0, {})
    draining = set()
    shut = {p for p, until in state["bad"].items() if until > time.time()}
    for t in in_order(state):
        t["why"] = ""
        for m in candidates(state, t) or []:
            held = on[m.name]
            out = out_n if m.here else 0
            if any(h["alone"] for h in held):
                t["why"] = f"{m.name} is kept for one job alone"
            elif m.name in draining:
                t["why"] = f"{m.name} is being emptied for a job that runs alone"
            elif m.name in out_timing:
                t["why"] = f"{out_timing[m.name]} is timing on {m.name}, past the pool"
            elif t["alone"]:
                if held:
                    draining.add(m.name)
                    t["why"] = f"waits for the {len(held)} running on {m.name} to end"
                elif out:       # not ours to end, and it may be there all night: the others go on meanwhile
                    t["why"] = f"waits for {out} simulator(s) on {m.name} the pool didn't start"
                else:
                    hold(state, on, t, m, next(n for n in range(1, 99) if f"{m.name}:{n}" not in shut))
            else:
                taken = {int(p.split(":")[1]) for p in {h["place"] for h in held} | shut if p.split(":")[0] == m.name}
                room = max(1, places(state, m) - out - len({p for p in shut if p.split(":")[0] == m.name}))
                if len(held) < room:
                    hold(state, on, t, m, next(n for n in range(1, 99) if n not in taken))
                else:
                    t["why"] = f"all {room} on {m.name} are busy"
            if t["state"] == "holding":
                break
    for name, held in on.items():       # who ran beside whom: a failure then gets a run alone
        m = BY_NAME[name]
        for t in held:
            if len(held) > 1 or (m.here and out_n) or name in out_timing:
                t["beside"] = max(t["beside"], len(held) - 1 + (out_n if m.here else 0), 1)


def hold(state, on, t, m, n):
    t.update(state="holding", place=f"{m.name}:{n}", held=time.time(), beside=0, why="")
    on[m.name].append(t)


def sweep_up(state):
    """the tickets of the dead: a waiting one goes, a held simulator is put right first (outside the lock).
    Returns those this process has now to clean."""
    tickets = state["tickets"]
    alive = started([p for t in tickets.values() for p in (t["pid"], t.get("cleaner"), (t["waiter"] or [0])[0])])
    mine = []
    for key, t in list(tickets.items()):
        if t["state"] == "cleaning":
            if t["cleaner"] not in alive:
                t["cleaner"] = os.getpid()
                mine.append(dict(t))
        elif alive.get(t["pid"]) != t["start"] or (t["waiter"] and alive.get(t["waiter"][0]) != t["waiter"][1]):
            if t["state"] == "waiting":
                del tickets[key]
            else:
                t.update(state="cleaning", cleaner=os.getpid(), ended="killed")
                mine.append(dict(t))
    return mine


def clean(t):
    """stop what a job left running, then free its place"""
    end_groups(t["groups"])
    m = BY_NAME.get(t["place"].split(":")[0])
    if m and m.clean:
        subprocess.run(command(m.clean), env=place_env(t["place"]), stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    shutil.rmtree(POOL / "jobs" / str(t["seq"]), ignore_errors=True)
    with the_line() as state:
        state["tickets"].pop(str(t["seq"]), None)
        log_job(t)
        deal(state)


def log_job(t):
    path = POOL / "jobs.tsv"
    new = not path.exists()
    if not new and path.stat().st_size > 2_000_000:
        path.replace(POOL / "jobs-before.tsv")
        new = True
    with open(path, "a") as f:
        if new:
            f.write("ended\twho\twhat\tplace\twaited\tran\tbeside\talone\tended_as\tload\n")
        now = time.time()
        f.write("\t".join(map(str, (time.strftime("%Y-%m-%d %H:%M:%S"), t["who"], t["what"], t["place"],
                                    round(t["held"] - t["since"]), round(now - t["held"]), t["beside"],
                                    int(t["alone"]), t.get("ended", "done"), round(os.getloadavg()[0])))) + "\n")


def tend(everywhere=False):
    """what everyone who looks does: clear up after the dead, deal, and look again at a machine whose look is old.
    Not when every job in the line stays on this computer (--here): a look at another may ask its owner to
    approve a key, for a machine nobody waits for"""
    with the_line() as state:
        mine = sweep_up(state)
        deal(state)
        look = []
        asked = everywhere or any(t["state"] == "waiting" and not (HERE and t["on"] == HERE.name) for t in state["tickets"].values())
        for m in MACHINES if asked else []:
            old = state["machines"].get(m.name)
            if m.here or not m.check:
                if not m.here:
                    state["machines"].setdefault(m.name, {"up": True, "why": "", "at": time.time()})
                continue
            good = 0 if old is None else UP_FOR if old["up"] else REFUSED_FOR if "refused" in old["why"] else DOWN_FOR
            if old and time.time() - old["at"] < good:
                continue
            busy = state.setdefault("looking", {}).get(m.name, 0)
            if time.time() - busy > 90:
                state["looking"][m.name] = time.time()
                look.append(m.name)
    for name in look:
        subprocess.Popen([sys.executable, __file__, "_look", name], start_new_session=True,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for t in mine:
        clean(t)


def look_at(name):
    """does that machine answer? Kept in the state, for everyone"""
    m = BY_NAME[name]
    ran = subprocess.run(command(m.check), env=place_env(f"{name}:1"), stdin=subprocess.DEVNULL, capture_output=True, text=True)
    mark(name, ran.returncode == 0, (ran.stderr + ran.stdout).strip())


def why_of(said):
    """the line of what a machine said that says why"""
    lines = said.splitlines() or [""]
    return next((l for l in lines if "UNAVAILABLE" in l), lines[0]).split("UNAVAILABLE: ")[-1]


def mark(name, up, why=""):
    with the_line() as state:
        old = state["machines"].get(name) or {}
        same = old.get("up") == up
        state["machines"][name] = {"up": up, "why": "" if up else why_of(why), "said": "" if up else why,
                                   "at": time.time(), "since": old.get("since", time.time()) if same else time.time()}
        state.setdefault("looking", {}).pop(name, None)
        deal(state)


# ---- a job -----------------------------------------------------------------

class Ticket:
    def __init__(self, what, alone=False, urgent=False, on="", pid=None):
        self.pid = pid or os.getpid()
        self.lost = 0
        with the_line() as state:
            self.seq = state["next"]
            state["next"] += 1
            alive = started([self.pid, os.getpid()])
            start = alive.get(self.pid)
            if not start:
                sys.exit(f"{TAG}no process {self.pid} to hold a simulator for")
            state["tickets"][str(self.seq)] = dict(
                seq=self.seq, pid=self.pid, start=start, who=ME, what=what, since=time.time(), state="waiting",
                urgent=int(urgent), alone=alone, on=on, place="", beside=0, groups=[], why="",
                waiter=[os.getpid(), alive[os.getpid()]])     # who waits: for a shell's `take`, not the shell
        # someone to give it back should this process be killed outright
        subprocess.Popen([sys.executable, __file__, "_watch", str(self.seq), str(self.pid)], start_new_session=True,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def get(self, state):
        return state["tickets"].get(str(self.seq))

    def wait(self):
        """until a simulator is ours. False when there is none to be had"""
        since, told, last = time.time(), 0, ""
        while True:
            tend()
            with the_line() as state:
                t = self.get(state)
                if t is None:
                    sys.exit(f"{TAG}ticket {self.seq} is gone from the line")
                if t["state"] == "holding":
                    self.place = t["place"]
                    t["waiter"] = None
                    waited = time.time() - since
                    self.tell_where(state, waited)
                    return True
                can = candidates(state, t)
                if can == [] and self.none_to_be_had(state, since):
                    del state["tickets"][str(self.seq)]
                    self.why_none(state)
                    return False
                line = in_order(state)
                ahead = next(i for i, w in enumerate(line) if w["seq"] == self.seq)
                now = f"{ahead + 1} of {len(line)} in line (ticket {self.seq}); {t['why'] or 'finding out which machine answers'}"
                holders = ", ".join(f"{h['who']} {h['place']}" for h in state["tickets"].values() if h["state"] != "waiting")
            if time.time() - since > 3 and (told == 0 or (now != last and time.time() - told > 60) or time.time() - told > 300):
                say(f"waiting, {now}. Running: {holders or 'nothing'}")
                told, last = time.time(), now
            time.sleep(POLL)

    def none_to_be_had(self, state, since):
        """nothing is open: only once each machine has been looked at since we came"""
        names = [self.get(state)["on"]] if self.get(state)["on"] else [m.name for m in MACHINES if not m.here]
        for name in names:
            old = state["machines"].get(name)
            if old and old["at"] < since:
                old["at"] = 0           # look again before giving up
                return False
        return True

    def why_none(self, state):
        for m in MACHINES:
            look = state["machines"].get(m.name)
            if look and not look["up"]:
                print(look.get("said") or look["why"], file=sys.stderr)
        if HERE and not state["mac"].get("open", True):
            say(f"and {HERE.name}'s own are switched off (scripts/simpool.py mac on)")

    def tell_where(self, state, waited):
        name = self.place.split(":")[0]
        m = BY_NAME[name]
        words = f"on {self.place}, of {places(state, m)}"
        if m.here and len(MACHINES) > 1:
            away = [n for n, l in state["machines"].items() if not l["up"]]
            words += f" ({', '.join(away)} away)" if away else ""
        if waited > 5:
            words += f", after {waited:.0f} s in line"
        say(words)

    def back_in_line(self, why):
        """the machine went away under the job: its old place in the line, which is ahead of who came after"""
        self.lost += 1
        name = self.place.split(":")[0]
        mark(name, False, why)
        why = why_of(why)
        look_at(name)
        with the_line() as state:
            what = name
            if state["machines"][name]["up"]:       # it is there: then it was this one simulator, or a moment
                state["bad"][self.place] = time.time() + BAD_FOR
                what = f"{self.place} (the machine still answers; that simulator is left alone for {BAD_FOR // 60} minutes)"
            t = self.get(state)
            end = dict(t, ended="machine went away")
            log_job(end)
            t.update(state="waiting", place="", groups=[], beside=0, waiter=[t["pid"], t["start"]])
        say(f"{what} went away in the middle of this job; it is back in the line, ahead of the rest, for whichever simulator comes free ({why or 'no answer'})")

    def alone_now(self):
        """back in line for a run with nothing beside it"""
        with the_line() as state:
            t = self.get(state)
            beside = t["beside"]
            log_job(dict(t, ended="failed beside others"))
            t.update(state="waiting", place="", groups=[], beside=0, alone=True, waiter=[t["pid"], t["start"]])
        return beside

    def beside(self):
        with the_line() as state:
            deal(state)
            return (self.get(state) or {}).get("beside", 0)

    def owns(self, group):
        with the_line() as state:
            t = self.get(state)
            if t:
                t["groups"].append([group, started([group]).get(group, "")])

    def give(self, ended="done"):
        with the_line() as state:
            t = self.get(state)
            if t is None:
                return
            if t["state"] == "waiting":
                del state["tickets"][str(self.seq)]
                return
            t.update(state="cleaning", cleaner=os.getpid(), ended=ended)
            t = dict(t)
        clean(t)


class Kept(Ticket):
    """the simulator an earlier `take` holds, named in the environment"""
    def __init__(self, seq):
        self.seq, self.lost = int(seq), 0
        with the_line() as state:
            t = self.get(state)
            if t is None or t["state"] != "holding":
                sys.exit(f"{TAG}ticket {seq} (CIQ_POOL_TICKET) holds no simulator any more: take again")
            self.place = t["place"]


def run_on(ticket, words, log):
    """the machine's own `do`, its output in `log`. Returns its exit code and what it said"""
    m = BY_NAME[ticket.place.split(":")[0]]
    said = log + ".said"
    with open(said, "w") as err:
        child = subprocess.Popen(command(m.do) + ["--log", log] + words, env=place_env(ticket.place),
                                 stdin=subprocess.DEVNULL, stdout=err, stderr=err, start_new_session=True)
        ticket.owns(child.pid)

        def stop(sig, _):
            end_groups([[child.pid, started([child.pid]).get(child.pid, "")]])
            if not isinstance(ticket, Kept):
                ticket.give("stopped")
            sys.exit(128 + sig)
        for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
            signal.signal(sig, stop)
        code = child.wait()
    text = Path(said).read_text(errors="replace").strip()
    os.unlink(said)
    if text and code != GONE:
        print(text, file=sys.stderr, flush=True)
    return code, text


def kept_result(prg, device, args, want):
    key = hashlib.sha256(Path(prg).read_bytes() + repr((device, args, want)).encode()).hexdigest()[:32]
    folder = POOL / "same"
    folder.mkdir(parents=True, exist_ok=True)
    for old in folder.iterdir():
        with contextlib.suppress(OSError):
            if time.time() - old.stat().st_mtime > KEEP:
                old.unlink()
    return folder / key


def do(argv):
    opts, flags, passed = {}, set(), []
    while argv and argv[0].startswith("--"):
        o = argv.pop(0)
        if o in ("--want", "--what", "--log"):
            opts[o] = argv.pop(0)
        elif o in ("--same", "--alone", "--urgent", "--here"):
            flags.add(o)
        elif o in ("--seconds", "--until", "--shot", "--film"):
            v = argv.pop(0)
            passed += [o, os.path.abspath(v) if o in ("--shot", "--film") else v]
        elif o in ("--fresh", "--clear", "--note-first"):
            passed.append(o)
        else:
            sys.exit(f"{TAG}do: {o}? (scripts/simpool.py says what there is)")
    if "--film" in passed and "--here" not in flags:
        sys.exit(f"{TAG}--film goes with --here")
    if len(argv) < 2:
        sys.exit(f"{TAG}do [options] <prg> <device> [monkeydo args]")
    prg, device, rest = argv[0], argv[1], [a for a in argv[2:] if a]
    if not os.path.isfile(prg):
        print(f"{TAG}no {prg}", file=sys.stderr)
        return 2
    want = opts.get("--want")

    def hand_over(log):
        if "--log" in opts:
            shutil.copyfile(log, opts["--log"])
        else:
            sys.stdout.write(Path(log).read_text(errors="replace"))
            sys.stdout.flush()

    same = kept_result(prg, device, rest, want) if "--same" in flags and want else None
    if same and same.exists() and not os.environ.get("CIQ_POOL_FORCE"):
        when = time.strftime("%Y-%m-%d %H:%M", time.localtime(same.stat().st_mtime))
        with open(same, "a+") as f:
            f.seek(0)
            text = f.read()
        tmp = POOL / f"same/{os.getpid()}.out"
        tmp.write_text(text + f"{TAG}not run again: the same program, byte for byte, had this result on {when}\n")
        hand_over(tmp)
        tmp.unlink()
        return 0

    kept = os.environ.get("CIQ_POOL_TICKET")
    if kept:
        ticket = Kept(kept)
    else:
        on = os.environ.get("GW_SIM", "")
        if "--here" in flags:
            on = HERE.name if HERE else ""
        what = opts.get("--what") or f"{Path(prg).stem} on {device}"
        ticket = Ticket(what, alone="--alone" in flags, on=on,
                        urgent="--urgent" in flags or bool(os.environ.get("CIQ_POOL_URGENT")))
    # a copy of its own: the checkout may build the same file again while this one waits
    job = POOL / "jobs" / f"{ticket.seq}"
    if kept:
        job = job / str(os.getpid())
    job.mkdir(parents=True, exist_ok=True)
    mine, log = job / Path(prg).name, str(job / "run.log")
    shutil.copyfile(prg, mine)
    before = ""             # the run that failed beside others, kept in the output
    for sig in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, lambda s, _: sys.exit(128 + s))      # the `finally` below gives it back
    ended = "stopped"
    try:
        while True:
            if not kept and not ticket.wait():
                return GONE
            Path(log).unlink(missing_ok=True)
            code, text = run_on(ticket, passed + [str(mine), device] + rest, log)
            if code == GONE and not BY_NAME[ticket.place.split(":")[0]].here:
                if kept:
                    mark(ticket.place.split(":")[0], False, text)
                    print(text, file=sys.stderr)
                    ended = "machine went away"
                    return AWAY
                ticket.back_in_line(text)
                if ticket.lost >= 5:
                    say("five times now: not tried again")
                    return GONE
                continue
            out = Path(log).read_text(errors="replace") if os.path.exists(log) else ""
            good = code == 0 and (not want or re.search(want, out, re.M) is not None)
            beside = ticket.beside()
            if want and not good and beside and not before and not kept:
                n = ticket.alone_now()
                before = (f"{TAG}no \"{want}\" on {ticket.place} with {n} other(s) running beside it (load {os.getloadavg()[0]:.0f}); "
                          "one run alone decides\n" + "".join(f"{TAG}| {l}\n" for l in out.splitlines()[-30:]))
                say(before.splitlines()[0][len(TAG):])
                continue
            break
        if before:
            verdict = f"{TAG}{'it has it' if good else 'it has not'}, alone, after a run without beside others"
            say(verdict[len(TAG):])
            out = before + out.rstrip("\n") + "\n" + verdict + "\n"
        Path(log).write_text(out)
        if good and same:
            shutil.copyfile(log, same)
        hand_over(log)
        ended = "done" if good or not want else "failed"
        return code if code or good else 1
    finally:
        if kept:
            shutil.rmtree(job, ignore_errors=True)
        else:
            ticket.give(ended)


# ---- the rest of the commands ----------------------------------------------

def take(argv):
    alone, on, what, pid = False, os.environ.get("GW_SIM", ""), "", 0
    while argv:
        o = argv.pop(0)
        if o == "--alone":
            alone = True
        elif o == "--here":
            on = HERE.name if HERE else ""
        elif o == "--what":
            what = argv.pop(0)
        elif o == "--pid":
            pid = int(argv.pop(0))
        else:
            sys.exit(f"{TAG}take: {o}?")
    if not pid:
        sys.exit(f"{TAG}take needs --pid $$: the simulator is given back when that process ends")
    ticket = Ticket(what or "several runs", alone=alone, on=on, urgent=bool(os.environ.get("CIQ_POOL_URGENT")), pid=pid)

    def stop(sig, _):
        ticket.give("stopped")
        sys.exit(128 + sig)
    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(sig, stop)
    if not ticket.wait():
        print("CIQ_POOL_TICKET= ; false")
        return GONE
    print(f"export CIQ_POOL_TICKET={ticket.seq} CIQ_POOL_MACHINE={ticket.place.split(':')[0]}")
    return 0


def give():
    seq = os.environ.get("CIQ_POOL_TICKET")
    if not seq:
        return 0
    with the_line() as state:
        held = state["tickets"].get(seq)
    if held:
        t = Kept(seq)
        print("beside" if t.beside() else "alone")
        t.give()
    return 0


def ago(then):
    s = int(time.time() - then)
    return f"{s} s" if s < 120 else f"{s // 60} min" if s < 7200 else f"{s // 3600} h {s % 3600 // 60} min"


def status():
    tend(everywhere=True)
    clock = lambda s: time.strftime("%H:%M:%S", time.localtime(s))
    with the_line() as state:
        deal(state)
        out_n, out_timing = outsiders(state) if HERE and HERE.do.startswith("scripts/simdo.py") else (0, {})
        tickets = sorted(state["tickets"].values(), key=lambda t: t["seq"])
        for m in MACHINES:
            n = sum(t["place"].startswith(m.name + ":") for t in tickets)
            look = state["machines"].get(m.name)
            if m.here:
                others = [state["machines"].get(o.name) for o in MACHINES if not o.here]
                how = ("open" if not others or not any(o and o["up"] for o in others) else "in reserve: the other machine answers") \
                    if state["mac"].get("open", True) else "switched off (scripts/simpool.py mac on)"
                if out_n:
                    how += f"; {out_n} simulator(s) the pool didn't start"
            else:
                how = "not looked at yet" if look is None else f"answers, since {clock(look['since'])}" if look["up"] \
                    else f"away since {clock(look['since'])}: {look['why']} (looked {ago(look['at'])} ago)"
            if m.name in out_timing:
                how += f"; {out_timing[m.name]} is timing there, past the pool, so nothing starts"
            shut = [p for p, until in state["bad"].items() if until > time.time() and p.startswith(m.name + ":")]
            if shut:
                how += f"; left alone for now, after failing under a job: {', '.join(shut)}"
            print(f"{m.name}: {n} of {places(state, m)} busy; {how}")
        for t in tickets:
            if t["state"] != "waiting":
                print(f"  {t['place']:<10} {t['who']:<22} {t['what']}{' (alone)' if t['alone'] else ''}, since {clock(t['held'])} ({ago(t['held'])}){', being cleared up' if t['state'] == 'cleaning' else ''}")
        line = in_order(state)
        print(f"waiting: {len(line) or 'nobody'}")
        for i, t in enumerate(line, 1):
            print(f"  {i}. ticket {t['seq']:<5} {t['who']:<22} {t['what']}{' (alone)' if t['alone'] else ''}{' (urgent)' if t['urgent'] else ''}, since {clock(t['since'])} ({ago(t['since'])}): {t['why'] or 'finding out which machine answers'}")
    return 0


def check():
    """is there a simulator to be had? Looks itself when nobody has lately"""
    for m in MACHINES:
        if m.here or not m.check:
            continue
        with the_line() as state:
            old = state["machines"].get(m.name)
        good = UP_FOR if old and old["up"] else DOWN_FOR
        if not old or time.time() - old["at"] > good:
            look_at(m.name)
    with the_line() as state:
        on = os.environ.get("GW_SIM", "")
        can = candidates(state, {"on": on})
        if can or (can is None):
            print(f"{TAG}simulators on {', '.join(m.name for m in can or MACHINES)}")
            return 0
        probe = Ticket.__new__(Ticket)
        probe.why_none(state)
    return GONE


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return 0 if argv else 2
    cmd, rest = argv[0], argv[1:]
    if cmd == "do":
        return do(rest)
    if cmd == "take":
        return take(rest)
    if cmd == "give":
        return give()
    if cmd == "status":
        return status()
    if cmd == "check":
        return check()
    if cmd == "next":
        with the_line() as state:
            t = state["tickets"].get(rest[0] if rest else "")
            if not t or t["state"] != "waiting":
                print(f"{TAG}no such ticket waiting (scripts/simpool.py status)", file=sys.stderr)
                return 1
            t["urgent"] = 1 + max(w["urgent"] for w in state["tickets"].values())
        return status()
    if cmd in ("mac", "here"):
        with the_line() as state:
            if rest and rest[0] in ("on", "off"):
                state["mac"]["open"] = rest[0] == "on"
            elif rest and rest[0].isdigit():
                state["mac"]["places"] = int(rest[0])      # 0: simpool.ini's own again
            elif rest:
                print(f"{TAG}mac on, off, or how many at once", file=sys.stderr)
                return 2
        return status()
    if cmd == "_look":
        look_at(rest[0])
        return 0
    if cmd == "_watch":
        seq, pid = rest[0], int(rest[1])
        while True:
            time.sleep(POLL)
            with the_line() as state:
                t = state["tickets"].get(seq)
            if t is None:
                return 0
            if started([pid]).get(pid) != t["start"]:
                tend()
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
