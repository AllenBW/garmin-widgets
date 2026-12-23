#!/usr/bin/env python3
"""Generate a face's settings resources from one description, so the
watch face editor (resources/configs/watchface.xml) and the phone app's
settings list (resources/settings/*.xml) always offer the same choices,
the ones Lib.Config.read expects:

- Style: the face's styles (here, its typefaces)
- Accent: any colour in the editor; the eight below on the phone
- DataColor: Bone, Silver, Sand, Ice, Blush
- Reading1..ReadingN: any complication in the editor; on the phone, the Garmin
  readings Lib.Slots has an icon and a word for
- Bedside: the dim red bedside clock in standby during sleep hours
- Look (first on the phone): your settings, high visibility in orange,
  blue or green, low light or a new persona each day (Lib.Look); holding
  the time on the watch steps through the same six, and the editor has no
  place for it

    python3 designs/gen_face_settings.py vessel|inscription|overlap
    python3 designs/gen_face_settings.py blocks|wall|lockup|shuttle|ticker|orb   (NUMBERS below)
    python3 designs/gen_face_settings.py clack           (CLACK below)

Each also writes source/Choices.mc, the face's own settings menu on the
watch, for every watch (Lib.WatchMenu, from getSettingsView): the phone
app's list, the same choices, writing the same properties.

The readings' properties were Slot1..SlotN until their defaults changed
(November 2026); new names, so a watch that kept the old values takes
the new defaults. Regenerate rather than edit the output. resources/strings/strings.xml is
written whole too; the face's own strings go in FACES below.
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.dont_write_bytecode = True                       # scripts/ keeps no __pycache__
sys.path.insert(0, str(ROOT / "scripts"))
import devices  # noqa: E402  (scripts/devices.py: NO_AMBIENT, the watches with no barometer)

ACCENTS = [("Amber", "0xFFB020"), ("Lime", "0x8CE03C"), ("Sky", "0x38A8FF"), ("Flame", "0xFF5A36"),
           ("Mint", "0x2EE6B0"), ("Violet", "0xA77BFF"), ("Rose", "0xFF5C9E"), ("Gold", "0xE8D44A")]
DATA = [("Bone", "0xF2ECE2"), ("Silver", "0xB4BAC2"), ("Sand", "0xE6CFA0"), ("Ice", "0xCFE6FF"), ("Blush", "0xF8D2D8")]
# Lib.Look's modes in its ORDER, with their numbers (new looks take new numbers)
LOOKS = [("Yours", "Your settings below", 0), ("Bright", "High visibility, orange", 1),
         ("BrightBlue", "High visibility, blue", 4), ("BrightGreen", "High visibility, green", 5),
         ("Low", "Low light", 2), ("Daily", "A new look each day", 3)]

# Complications.Type numbers (the SDK's api.mir) and their names, in the
# phone list's order. Sunrise stands for both sun events: Lib.Slots.SUN
# shows whichever comes next.
READINGS = [(18, "Heart rate"), (2, "Steps"), (1, "Watch battery"), (23, "Body Battery"), (22, "Stress"),
            (38, "Temperature"), (8, "Weather"), (3, "Calories"), (4, "Floors climbed"), (5, "Intensity minutes"),
            (15, "Altitude"), (35, "Pulse Ox"), (36, "Respiration"), (13, "Sunrise and sunset"),
            (17, "Notifications"), (21, "Recovery time"), (24, "VO2 max, running"), (25, "VO2 max, cycling"),
            (42, "Sleep score"), (16, "Pressure"), (12, "Next calendar event")]
TYPES = {n: t for t, n in READINGS}

# Whether a reading set to Steps shows the steps or the distance walked
# today (Lib.Slots.distance; a Rings reviewer's ask, 2026-12-04, and the
# owner: every face that shows steps gets the choice). One setting for the
# face, not an entry in each reading's list: the editor offers only the
# watch's complications, and there is no day's distance among them, so
# Steps chosen in either place shows the distance when this says so.
STEPS_AS = [("StepsAsSteps", "Steps"), ("StepsAsDistance", "Distance walked")]
STEPS_AS_IDS = [sid for sid, _ in STEPS_AS]
STEPS_AS_TITLE = "Steps shown as"
STEPS_AS_PROPERTY = ("    <!-- A reading set to Steps shows: 0 the steps, 1 the distance walked today (Lib.Slots.distance) -->\n"
                     '    <property id="StepsAs" type="number">0</property>\n')
STEPS_AS_STRINGS = (f'    <string id="StepsAsTitle">{STEPS_AS_TITLE}</string>\n'
                    + "".join(f'    <string id="{sid}">{n}</string>\n' for sid, n in STEPS_AS))
STEPS_AS_ENTRY = ("StepsAsTitle", "StepsAs", STEPS_AS_IDS, [0, 1])


def add_steps_as(res, choices):
    """The Neon Pros' "Steps shown as", put after their readings and before
    the Lighting their generators' lighting() added, in the phone list, the
    properties and the watch's menu (Choices.mc); run after lighting() and
    before reset(), so Reset to defaults puts it back too"""
    pairs = [(res / "settings/properties.xml", "    <!-- how a start lights", STEPS_AS_PROPERTY),
             (res / "settings/settings.xml", '    <setting propertyKey="@Properties.Lighting"',
              '    <setting propertyKey="@Properties.StepsAs" title="@Strings.StepsAsTitle">\n'
              '        <settingConfig type="list">\n'
              + "".join(f'            <listEntry value="{i}">@Strings.{sid}</listEntry>\n' for i, sid in enumerate(STEPS_AS_IDS))
              + '        </settingConfig>\n    </setting>\n'),
             (res / "strings/strings.xml", "</strings>", STEPS_AS_STRINGS),
             (choices, "            [load(Rez.Strings.LightingTitle)",
              '            [load(Rez.Strings.StepsAsTitle), "StepsAs", strings(['
              + ", ".join("Rez.Strings." + sid for sid in STEPS_AS_IDS) + '] as Array<ResourceId>), [0, 1] as Array<Number>],\n')]
    for path, at, text in pairs:
        t = path.read_text()
        assert t.count(at) == 1, (path, at)
        path.write_text(t.replace(at, text + at))

FACES = {
    "vessel": dict(
        name="Vessel",
        what="the digits fill like glasses to two readings (VesselView)",
        styles=["Bionic", "Condensed", "Rajdhani"],
        style_what="the time's typeface (Lib.Ink.BIONIC_BOLD, CONDENSED_BOLD, BIONIC_MEDIUM)",
        accent_what="the minutes and their glass",
        data_what="the hours, their glass and the date",
        slots=[("The hours' glass", "Weather"), ("The minutes' glass", "Heart rate"),
               ("Reading at the foot", "Sunrise and sunset")],
    ),
    "inscription": dict(
        name="Inscription",
        what="the readings set round the rim like a coin's legend (InscriptionView)",
        styles=["Pridi", "Bionic", "Condensed", "Rajdhani"],
        style_what="the typeface (Lib.Ink.PRIDI, BIONIC_BOLD, CONDENSED_BOLD, BIONIC_MEDIUM; Pridi sets the legend too)",
        accent_what="the minutes and the date",
        data_what="the hours and the legend",
        slots=[("Left of the rim", "Weather"), ("Right of the rim", "Pressure"),
               ("Bottom left", "Heart rate"), ("Bottom middle", "Steps"), ("Bottom right", "Sunrise and sunset")],
        # on a watch with no barometer, in the pressure's place: at three o'clock on a 390 px screen the
        # watch battery has room for "81%" and no word, where this keeps its word ("62 BODY")
        instead="Body Battery",
    ),
    "overlap": dict(
        name="Overlap",
        what="the hours enormous and quiet behind the minutes (OverlapView)",
        styles=["Bionic", "Condensed", "Rajdhani"],
        style_what="the time's typeface (Lib.Ink.BIONIC_BOLD, CONDENSED_BOLD, BIONIC_MEDIUM)",
        accent_what="the minutes and the date",
        data_what="the hours (drawn dim) and the readings",
        slots=[("First reading", "Sunrise and sunset"), ("Second reading", "Weather")],
    ),
}

HEAD = '<{0} xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="https://developer.garmin.com/downloads/connect-iq/resources.xsd">\n'
NOTE = "    <!-- Generated by designs/gen_face_settings.py; regenerate, don't edit. -->\n"


def key(s):
    return "".join(w.capitalize() for w in s.replace(",", "").replace("'", "").split())


# A watch with no barometer shows "--" for the pressure and for the floors climbed. A reading that starts
# as either starts there as INSTEAD, from a properties file of that watch's own
# (resources-<watch>/settings/properties.xml: a package holds each watch's settings, and a property there
# takes the place of the one of the same id). The lists are the same on every watch: the wearer can still
# choose Pressure there.
# A face names its own in FACES (`instead`) where another reads better in the reading's place.
NEEDS_BAROMETER = ["Floors climbed", "Pressure"]
INSTEAD = "Watch battery"


def watch_properties(changed, by):
    """A NO_AMBIENT watch's own properties file: `changed` is [(property id, number, why)], `by` the
    generator's name"""
    p = HEAD.format("properties") + f"    <!-- Generated by designs/{by}; regenerate, don't edit. -->\n"
    p += "    <!-- This watch has no barometer: these start as a reading it has (resources/settings has the rest) -->\n"
    for prop, number, why in changed:
        p += f'    <!-- {why} -->\n    <property id="{prop}" type="number">{number}</property>\n'
    return p + "</properties>\n"


def watch_paths(app_dir):
    """Where each NO_AMBIENT watch's own properties file goes in an app"""
    return [app_dir / f"resources-{watch}" / "settings" / "properties.xml" for watch in devices.NO_AMBIENT]


def per_watch(app_dir, changed, by):
    """Write them for an app. With nothing changed, a file left from before goes."""
    for path in watch_paths(app_dir):
        if changed:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(watch_properties(changed, by))
        elif path.exists():
            path.unlink()


def main(face):
    f = FACES[face]
    res = ROOT / "apps" / face / "resources"
    slots = f["slots"]

    cfg = HEAD.format("resources") + NOTE
    cfg += f"""    <!-- The fēnix 8's own watch face editor (Watch Face > {f['name']} > Customize), which
         previews each change live: {f['what']}. The style is {f['style_what']};
         the accent colour (any) lights {f['accent_what']}; the data colour {f['data_what']}.
         The phone app's settings list has the same choices (resources/settings); Lib.Config.read
         takes whichever was changed last. -->
    <watchface-config>
        <styles>
"""
    for i, s in enumerate(f["styles"]):
        cfg += f'            <style id="{i}" label="@Strings.Style{key(s)}"{" default=\"true\"" if i == 0 else ""}/>\n'
    cfg += "        </styles>\n        <accentColors allowAny=\"true\"/>\n        <dataColors>\n"
    for i, (n, c) in enumerate(DATA):
        cfg += f'            <color label="@Strings.Data{n}"{" default=\"true\"" if i == 0 else ""}>{c}</color>\n'
    cfg += "        </dataColors>\n        <data>\n"
    for i, (title, _) in enumerate(slots):
        cfg += f'            <!-- {title.lower()} -->\n            <complication id="{i + 1}" allowAny="true"/>\n'
    cfg += "        </data>\n    </watchface-config>\n</resources>\n"
    (res / "configs").mkdir(parents=True, exist_ok=True)
    (res / "configs/watchface.xml").write_text(cfg)

    p = HEAD.format("properties") + NOTE
    p += f"    <!-- Lib.Look: {', '.join(f'{i} {n}' for _, n, i in sorted(LOOKS, key=lambda look: look[2]))} -->\n"
    p += '    <property id="Look" type="number">0</property>\n'
    p += f"    <!-- The style: {', '.join(f'{i} {s}' for i, s in enumerate(f['styles']))} -->\n"
    p += '    <property id="Style" type="number">0</property>\n'
    p += f"    <!-- Lib.Config.ACCENTS: {', '.join(f'{i} {n}' for i, (n, _) in enumerate(ACCENTS))} -->\n"
    p += '    <property id="Accent" type="number">0</property>\n'
    p += f"    <!-- Lib.Config.DATA: {', '.join(f'{i} {n}' for i, (n, _) in enumerate(DATA))} -->\n"
    p += '    <property id="DataColor" type="number">0</property>\n'
    p += "    <!-- The readings as Complications.Type numbers -->\n"
    for i, (title, default) in enumerate(slots):
        p += f'    <!-- {title} -->\n    <property id="Reading{i + 1}" type="number">{TYPES[default]}</property>\n'
    p += STEPS_AS_PROPERTY
    p += "    <!-- Standby turns into a dim red bedside clock during the watch's sleep hours -->\n"
    p += '    <property id="Bedside" type="boolean">true</property>\n</properties>\n'
    (res / "settings").mkdir(parents=True, exist_ok=True)
    (res / "settings/properties.xml").write_text(p)
    instead = f.get("instead", INSTEAD)
    assert instead not in [d for _, d in slots], f"{face} already starts with {instead}: choose another for it"
    per_watch(res.parent, [(f"Reading{i + 1}", TYPES[instead], f"{title}: {instead}, not {default}")
                           for i, (title, default) in enumerate(slots) if default in NEEDS_BAROMETER],
              "gen_face_settings.py")

    def lst(prop, title, entries):
        s = f'    <setting propertyKey="@Properties.{prop}" title="@Strings.{title}">\n        <settingConfig type="list">\n'
        s += "".join(f'            <listEntry value="{v}">@Strings.{sid}</listEntry>\n' for v, sid in entries)
        return s + "        </settingConfig>\n    </setting>\n"

    s = HEAD.format("settings") + NOTE
    s += '    <setting propertyKey="@Properties.Look" title="@Strings.LookTitle" prompt="@Strings.LookPrompt">\n'
    s += '        <settingConfig type="list">\n'
    s += "".join(f'            <listEntry value="{i}">@Strings.Look{k}</listEntry>\n' for k, _, i in LOOKS)
    s += "        </settingConfig>\n    </setting>\n"
    s += lst("Style", "StyleTitle", [(i, "Style" + key(n)) for i, n in enumerate(f["styles"])])
    s += lst("Accent", "AccentTitle", [(i, "Accent" + n) for i, (n, _) in enumerate(ACCENTS)])
    s += lst("DataColor", "DataTitle", [(i, "Data" + n) for i, (n, _) in enumerate(DATA)])
    for i, (title, _) in enumerate(slots):
        s += lst(f"Reading{i + 1}", f"Slot{i + 1}Title", [(t, "Reading" + key(n)) for t, n in READINGS])
    s += lst("StepsAs", "StepsAsTitle", list(enumerate(STEPS_AS_IDS)))
    s += '    <setting propertyKey="@Properties.Bedside" title="@Strings.BedsideTitle">\n'
    s += '        <settingConfig type="boolean"/>\n    </setting>\n</settings>\n'
    (res / "settings/settings.xml").write_text(s)

    st = HEAD.format("strings") + NOTE
    st += f'    <string id="AppName">{f["name"]}</string>\n'
    st += '    <string id="LookTitle">Look</string>\n'
    st += '    <string id="LookPrompt">Or press and hold the time on the watch to step through the looks.</string>\n'
    st += "".join(f'    <string id="Look{k}">{n}</string>\n' for k, n, _ in LOOKS)
    st += '    <string id="StyleTitle">Typeface</string>\n'
    st += "".join(f'    <string id="Style{key(n)}">{n}</string>\n' for n in f["styles"])
    st += '    <string id="AccentTitle">Accent color</string>\n'
    st += "".join(f'    <string id="Accent{n}">{n}</string>\n' for n, _ in ACCENTS)
    st += '    <string id="DataTitle">Data color</string>\n'
    st += "".join(f'    <string id="Data{n}">{n}</string>\n' for n, _ in DATA)
    st += "".join(f'    <string id="Slot{i + 1}Title">{t}</string>\n' for i, (t, _) in enumerate(slots))
    st += "".join(f'    <string id="Reading{key(n)}">{n}</string>\n' for _, n in READINGS)
    st += STEPS_AS_STRINGS
    st += '    <string id="BedsideTitle">Bedside clock in standby during sleep hours</string>\n'
    st += SWITCH_STRINGS + "</strings>\n"
    (res / "strings").mkdir(parents=True, exist_ok=True)
    (res / "strings/strings.xml").write_text(st)

    entries = [LOOK_ENTRY,
               ("StyleTitle", "Style", ["Style" + key(n) for n in f["styles"]], list(range(len(f["styles"])))),
               ("AccentTitle", "Accent", ["Accent" + n for n, _ in ACCENTS], list(range(len(ACCENTS)))),
               ("DataTitle", "DataColor", ["Data" + n for n, _ in DATA], list(range(len(DATA))))]
    entries += [(f"Slot{i + 1}Title", f"Reading{i + 1}", ["Reading" + key(n) for _, n in READINGS], [t for t, _ in READINGS])
                for i in range(len(slots))]
    entries.append(STEPS_AS_ENTRY)
    entries.append(("BedsideTitle", "Bedside", SWITCH, [True, False]))
    write_choices(face, f["name"], entries)
    print(f"{face}: {len(f['styles'])} styles, {len(slots)} slots")


# ------------------------------------------------------------ the watch menu

LOOK_ENTRY = ("LookTitle", None, ["Look" + k for k, _, _ in LOOKS], [i for _, _, i in LOOKS])
SWITCH = ["SwitchOn", "SwitchOff"]
SWITCH_STRINGS = '    <string id="SwitchOn">On</string>\n    <string id="SwitchOff">Off</string>\n'


def mc(v):
    return ("true" if v else "false") if isinstance(v, bool) else str(v)


def write_choices(face, name, entries, consts=""):
    """source/Choices.mc: the phone app's list as the watch's own settings
    menu (Lib.WatchMenu), the look first: each entry (its title's string
    id, its property or None for the look, its choices' string ids, their
    values). A list of choices that several settings share (the readings)
    is loaded once."""
    shared, lists = {}, []
    for _, _, labels, values in entries:
        k = (tuple(labels), tuple(values))
        if k not in shared:
            shared[k] = len(shared)
            lists.append((labels, values))
    ids = lambda names: ", ".join(f"Rez.Strings.{n}" for n in names)
    typ = lambda values: "Boolean" if isinstance(values[0], bool) else "Number"
    out = f"""// Generated by designs/gen_face_settings.py; regenerate, don't edit.
import Toybox.Lang;
import Toybox.WatchUi;

// {name}'s settings on the watch (Lib.WatchMenu, from getSettingsView):
// the phone app's list, the same choices, writing the same properties
module Choices {{
{consts}
    function entries() as Array<Lib.WatchMenu.Entry> {{
"""
    for n, (labels, values) in enumerate(lists):
        out += f"        var labels{n} = strings([{ids(labels)}] as Array<ResourceId>);\n"
        out += f"        var values{n} = [{', '.join(mc(v) for v in values)}] as Array<{typ(values)}>;\n"
    rows = []
    for title, prop, labels, values in entries:
        n = shared[(tuple(labels), tuple(values))]
        q = f'"{prop}"' if prop else "null"
        rows.append(f"            [load(Rez.Strings.{title}), {q}, labels{n}, values{n}]")
    out += "        return [\n" + ",\n".join(rows) + "\n        ] as Array<Lib.WatchMenu.Entry>;\n    }\n"
    out += """
    function load(id as ResourceId) as String {
        return WatchUi.loadResource(id) as String;
    }

    function strings(ids as Array<ResourceId>) as Array<String> {
        var out = [] as Array<String>;
        for (var i = 0; i < ids.size(); i++) {
            out.add(load(ids[i]));
        }
        return out;
    }
}
"""
    (ROOT / "apps" / face / "source/Choices.mc").write_text(out)


def setting(prop, title, entries, prompt=None):
    s = f'    <setting propertyKey="@Properties.{prop}" title="@Strings.{title}"'
    s += (f' prompt="@Strings.{prompt}">\n' if prompt else ">\n") + '        <settingConfig type="list">\n'
    s += "".join(f'            <listEntry value="{v}">@Strings.{sid}</listEntry>\n' for v, sid in entries)
    return s + "        </settingConfig>\n    </setting>\n"


def switch(prop, title):
    return (f'    <setting propertyKey="@Properties.{prop}" title="@Strings.{title}">\n'
            '        <settingConfig type="boolean"/>\n    </setting>\n')


def look_setting():
    return setting("Look", "LookTitle", [(i, "Look" + k) for k, _, i in LOOKS], prompt="LookPrompt")


def look_strings(prompt, yours):
    st = '    <string id="LookTitle">Look</string>\n'
    st += f'    <string id="LookPrompt">{prompt}</string>\n'
    st += "".join(f'    <string id="Look{k}">{yours if k == "Yours" else n}</string>\n' for k, n, _ in LOOKS)
    return st


def look_property():
    p = f"    <!-- Lib.Look: {', '.join(f'{i} {n}' for _, n, i in sorted(LOOKS, key=lambda look: look[2]))} -->\n"
    return p + '    <property id="Look" type="number">0</property>\n'


def color(tag, label, colors):
    s = f"        <{tag}>\n"
    s += "".join(f'            <color label="@Strings.{label}{n}"{DEFAULT if i == 0 else ""}>{c}</color>\n'
                 for i, (n, c) in enumerate(colors))
    return s + f"        </{tag}>\n"


DEFAULT = ' default="true"'


# ------------------------------------------------------- the numbers faces

# The faces made of numbers (Lib.Numbers): colour tells the families apart
# (the time and date, the sun, the weather, your body), so the colours are
# chosen as sets that keep the four apart, never one at a time, and both
# lists offer only those (no "any colour" in the editor):
#   the style          a set of the families' colours (Lib.Numbers.PALETTES,
#                      [sun, weather, body]); Classic is the face's own
#   the data colour    the time and the date (Lib.Config.DATA; Bone is the
#                      face's own white)
#   the accent colour  not offered: no family is an accent
# Lib.Config.read takes whichever was changed last; the other looks keep
# their own colours, the daily look its personas (Lib.Numbers.NAMES, and
# MUTED_NAMES in a muted week). Lockup, Ticker, Shuttle and Orb, in Lockup's
# numerals, take the same lists and keep their motion switch (`motion`: its
# property, its title, what it does).
PALETTES = ["Classic", "Gold", "Ember", "Orchard", "Dusk", "Sage", "Smoke", "Slate"]
NUMBERS = {
    "blocks": dict(name="Blocks", what="the whole screen in numbers, coloured by family (BlocksView)"),
    "wall": dict(name="Wall", what="a wall of digits, the time made of the brightest (WallView)"),
    "lockup": dict(name="Lockup", what="rows of numbers reaching the bezel all the way round (LockupView)",
                   motion=("RollingDigits", "Rolling digits", "a number that changes while you look rolls to the new one")),
    "shuttle": dict(name="Shuttle", what="rows of numbers whose changed digits slide in their slots (ShuttleView)",
                    motion=("SlidingDigits", "Sliding digits", "what changed since you last looked slides into place")),
    "ticker": dict(name="Ticker", what="the time as a tape of minutes between two tapes of readings (TickerView)",
                   motion=("Motion", "Moving tapes", "the tapes move to what changed; off, they change in place")),
    "orb": dict(name="Orb", what="rows of numbers printed round a globe (OrbView)",
                motion=("Motion", "Turning digits", "what changed turns into place: a digit in its slot, or the whole band")),
}


def numbers(face):
    f = NUMBERS[face]
    res = ROOT / "apps" / face / "resources"
    cfg = HEAD.format("resources") + NOTE
    cfg += f"""    <!-- The fēnix 8's own watch face editor (Watch Face > {f['name']} > Customize), which
         previews each change live: {f['what']}. The style is the set of
         the families' colours (the sun, the weather, your body: Lib.Numbers.PALETTES), the data
         colour the time and the date's; no accent colour, since no family is one, and no "any
         colour", so the families stay apart. The phone app's settings list has the same choices
         (resources/settings); Lib.Config.read takes whichever was changed last. -->
    <watchface-config>
        <styles>
"""
    cfg += "".join(f'            <style id="{i}" label="@Strings.Palette{n}"{DEFAULT if i == 0 else ""}/>\n'
                   for i, n in enumerate(PALETTES))
    cfg += "        </styles>\n" + color("dataColors", "Data", DATA) + "    </watchface-config>\n</resources>\n"
    (res / "configs").mkdir(parents=True, exist_ok=True)
    (res / "configs/watchface.xml").write_text(cfg)

    p = HEAD.format("properties") + NOTE + look_property()
    p += f"    <!-- The families' colours, Lib.Numbers.PALETTES: {', '.join(f'{i} {n}' for i, n in enumerate(PALETTES))} -->\n"
    p += '    <property id="Style" type="number">0</property>\n'
    p += f"    <!-- The time and the date, Lib.Config.DATA: {', '.join(f'{i} {n}' for i, (n, _) in enumerate(DATA))} -->\n"
    p += '    <property id="DataColor" type="number">0</property>\n'
    p += "    <!-- Lib.Numbers.MUTED: every other week, from Monday, the daily look is a muted one -->\n"
    p += '    <property id="MutedWeeks" type="boolean">true</property>\n'
    motion = f.get("motion")
    if motion:
        p += f'    <!-- {motion[2]} -->\n    <property id="{motion[0]}" type="boolean">true</property>\n'
    p += "</properties>\n"
    (res / "settings").mkdir(parents=True, exist_ok=True)
    (res / "settings/properties.xml").write_text(p)

    s = HEAD.format("settings") + NOTE + look_setting()
    s += setting("Style", "PaletteTitle", [(i, "Palette" + n) for i, n in enumerate(PALETTES)])
    s += setting("DataColor", "DataTitle", [(i, "Data" + n) for i, (n, _) in enumerate(DATA)])
    s += switch("MutedWeeks", "MutedTitle") + (switch(motion[0], "MotionTitle") if motion else "") + "</settings>\n"
    (res / "settings/settings.xml").write_text(s)

    st = HEAD.format("strings") + NOTE
    st += f'    <string id="AppName">{f["name"]}</string>\n'
    st += look_strings("Or press and hold the time on the watch to step through the looks.", "Your colors below")
    st += '    <string id="PaletteTitle">Colors</string>\n'
    st += "".join(f'    <string id="Palette{n}">{n}</string>\n' for n in PALETTES)
    st += '    <string id="DataTitle">Time and date</string>\n'
    st += "".join(f'    <string id="Data{n}">{n}</string>\n' for n, _ in DATA)
    st += '    <string id="MutedTitle">Muted weeks for the daily look</string>\n'
    st += f'    <string id="MotionTitle">{motion[1]}</string>\n' if motion else ""
    st += SWITCH_STRINGS + "</strings>\n"
    (res / "strings").mkdir(parents=True, exist_ok=True)
    (res / "strings/strings.xml").write_text(st)

    write_choices(face, f["name"], [
        LOOK_ENTRY,
        ("PaletteTitle", "Style", ["Palette" + n for n in PALETTES], list(range(len(PALETTES)))),
        ("DataTitle", "DataColor", ["Data" + n for n, _ in DATA], list(range(len(DATA)))),
        ("MutedTitle", "MutedWeeks", SWITCH, [True, False])]
        + ([("MotionTitle", motion[0], SWITCH, [True, False])] if motion else []))
    print(f"{face}: {len(PALETTES)} sets of colours, {len(DATA)} for the time")


# ------------------------------------------------------------------ Clack

# Clack, the split-flap clock (ClackView): a split-flap leaf comes in a
# few plastics with its numbers in a few inks, so those are its colours,
# and both lists offer only them (no "any colour" in the editor):
#   the style          the view: the layout and the digits' face (Layout.STYLES)
#   the accent colour  the leaves' plastic (LEAVES, the editor's swatch at
#                      twice the plastic's own shade, which ClackView halves)
#   the data colour    the digits' ink (DIGITS)
# The daily look is one of PERSONAS a day, a plastic and an ink from those
# lists. ClackSettings takes whichever was changed last.
CLACK_STYLES = [("Original", "Original, Roboto"), ("League", "Zoomed in, League Gothic"),
                ("Antonio", "Zoomed in, Antonio"), ("Bebas", "Zoomed in, Bebas Neue"),
                ("RobotoZoom", "Zoomed in, Roboto")]
CLACK_STYLE = 1                                   # zoomed in, League Gothic
LEAVES = [("Black", "0x585858"), ("Navy", "0x384C80"), ("Oxblood", "0x742C30"), ("Forest", "0x346044"),
          ("Teak", "0x704C28"), ("Slate", "0x506474")]
DIGITS = [("White", "0xE8E8E8"), ("Cream", "0xF0DEB4"), ("Amber", "0xFFB020"), ("Lemon", "0xE8D44A"),
          ("Ice", "0xCFE6FF")]
PERSONAS = [("SOLARI", "Black", "White"), ("TERMINAL", "Black", "Amber"), ("DEPARTURES", "Navy", "White"),
            ("PLATFORM", "Forest", "Cream"), ("PARLOUR", "Oxblood", "Cream"), ("HARBOUR", "Slate", "Ice"),
            ("STATION", "Teak", "Lemon")]


def clack():
    res = ROOT / "apps/clack/resources"
    leaves = [n for n, _ in LEAVES]
    digits = [n for n, _ in DIGITS]
    cfg = HEAD.format("resources") + NOTE
    cfg += """    <!-- The fēnix 8's own watch face editor (Watch Face > Clack > Customize), which previews each
         change live. The style is the view, the layout and the digits' face (Layout.STYLES); the
         accent colour the leaves' plastic and the data colour the digits' ink, each offering only
         the plastics and inks of the phone app's list (resources/settings), since a split-flap
         leaf comes in only a few. The plastics are shown at twice their shade, so the swatch
         reads; the face halves it. ClackSettings takes whichever was changed last. -->
    <watchface-config>
        <styles>
"""
    cfg += "".join(f'            <style id="{i}" label="@Strings.Style{k}"{DEFAULT if i == CLACK_STYLE else ""}/>\n'
                   for i, (k, _) in enumerate(CLACK_STYLES))
    cfg += "        </styles>\n" + color("accentColors", "Leaves", LEAVES) + color("dataColors", "Digits", DIGITS)
    cfg += "    </watchface-config>\n</resources>\n"
    (res / "configs/watchface.xml").write_text(cfg)

    p = HEAD.format("properties") + NOTE + look_property()
    p += f"    <!-- The view (Layout.STYLES): {', '.join(f'{i} {n}' for i, (_, n) in enumerate(CLACK_STYLES))} -->\n"
    p += f'    <property id="Style" type="number">{CLACK_STYLE}</property>\n'
    p += f"    <!-- The leaves' plastic (Choices.LEAVES): {', '.join(f'{i} {n}' for i, n in enumerate(leaves))} -->\n"
    p += '    <property id="Accent" type="number">0</property>\n'
    p += f"    <!-- The digits' ink (Choices.DIGITS): {', '.join(f'{i} {n}' for i, n in enumerate(digits))} -->\n"
    p += '    <property id="DataColor" type="number">0</property>\n'
    p += "    <!-- The date slip: under the minute leaves (original) or printed on the minute tens leaf (zoomed) -->\n"
    p += '    <property id="Date" type="boolean">true</property>\n</properties>\n'
    (res / "settings/properties.xml").write_text(p)

    s = HEAD.format("settings") + NOTE + look_setting()
    s += setting("Style", "StyleTitle", [(i, "Style" + k) for i, (k, _) in enumerate(CLACK_STYLES)])
    s += setting("Accent", "LeavesTitle", [(i, "Leaves" + n) for i, n in enumerate(leaves)])
    s += setting("DataColor", "DigitsTitle", [(i, "Digits" + n) for i, n in enumerate(digits)])
    s += switch("Date", "DateTitle") + "</settings>\n"
    (res / "settings/settings.xml").write_text(s)

    st = HEAD.format("strings") + NOTE
    st += '    <string id="AppName">Clack</string>\n'
    st += look_strings("Or press and hold the face on the watch to step through the looks.", "Your leaves below")
    st += '    <string id="StyleTitle">View</string>\n'
    st += "".join(f'    <string id="Style{k}">{n}</string>\n' for k, n in CLACK_STYLES)
    st += '    <string id="LeavesTitle">Leaves</string>\n'
    st += "".join(f'    <string id="Leaves{n}">{n}</string>\n' for n in leaves)
    st += '    <string id="DigitsTitle">Digits</string>\n'
    st += "".join(f'    <string id="Digits{n}">{n}</string>\n' for n in digits)
    st += '    <string id="DateTitle">Show the date</string>\n'
    st += SWITCH_STRINGS + "</strings>\n"
    (res / "strings/strings.xml").write_text(st)

    consts = f"""
    // The leaves' plastics as the editor shows them (twice the plastic's
    // shade), the digits' inks, and the daily look's personas: [plastic, ink]
    const LEAVES = [{", ".join(c for _, c in LEAVES)}] as Array<Number>;
    const DIGITS = [{", ".join(c for _, c in DIGITS)}] as Array<Number>;
    const PERSONAS = [{", ".join(f"[{leaves.index(l)}, {digits.index(d)}]" for _, l, d in PERSONAS)}] as Array<[Number, Number]>;
    const NAMES = [{", ".join(f'"{n}"' for n, _, _ in PERSONAS)}] as Array<String>;
"""
    write_choices("clack", "Clack", [
        LOOK_ENTRY,
        ("StyleTitle", "Style", ["Style" + k for k, _ in CLACK_STYLES], list(range(len(CLACK_STYLES)))),
        ("LeavesTitle", "Accent", ["Leaves" + n for n in leaves], list(range(len(leaves)))),
        ("DigitsTitle", "DataColor", ["Digits" + n for n in digits], list(range(len(digits)))),
        ("DateTitle", "Date", SWITCH, [True, False])], consts)
    print(f"clack: {len(CLACK_STYLES)} views, {len(LEAVES)} plastics, {len(DIGITS)} inks, {len(PERSONAS)} personas")


if __name__ == "__main__":
    if sys.argv[1] in NUMBERS:
        numbers(sys.argv[1])
    elif sys.argv[1] == "clack":
        clack()
    else:
        main(sys.argv[1])
