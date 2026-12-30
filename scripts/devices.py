#!/usr/bin/env python3
"""The watches every app is built for, and a tool that writes them into
each manifest.

    python3 -I scripts/devices.py          # rewrite the product lists
    python3 -I scripts/devices.py --check  # exit 1 if a manifest differs

The list is every round AMOLED Connect IQ 5.1+ watch that has vector
fonts (the layouts size their text as a fraction of the screen, which
needs them). Left out: the Venu 2 family, D2 Air X10, vívoactive 5,
Approach S50, Descent G2 and the Instinct 3 AMOLEDs (no vector fonts, so
every scaled word would fall back to a fixed system font), the Venu X1
(rectangular) and the MIP watches (64 colours, no always-on rules),
except Battery Planner, which is built for the ones in MIP, and what an
app's devices.class names MIP.
Sound Level needs a microphone (Toybox.Audio), so it gets only the
watches that have one.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# The fēnix 8 family the apps were built on
FENIX8 = ["fenix8pro47mm", "fenix843mm", "fenix847mm"]
# API 6.0, five buttons, the fēnix 8's fonts
FULL = ["fenix943mm", "fenix947mm", "fenix9pro43mm", "fenix9pro47mm", "fenix9pro51mm", "fenixe", "marq3",
        "d2mach2", "d2mach2pro"]
# API 6.0, two buttons, touch
TWO_BUTTON = ["venu445mm", "venu441mm", "vivoactive6", "approachs7243mm", "approachs7247mm"]
# API 6.0, five buttons, Roboto Condensed but no Bionic
FORERUNNER_6 = ["fr57042mm", "fr57047mm", "fr970", "fr170", "fr170m", "fr70"]
# API 5.1 and 5.2, five buttons, Roboto Condensed and Bionic Bold
FIVE_BUTTON_5 = ["fr165", "fr165m", "fr265", "fr265s", "fr965", "epix2", "epix2pro42mm", "epix2pro47mm",
                 "epix2pro51mm", "marq2", "marq2aviator", "d2mach1", "descentmk343mm", "descentmk351mm"]
# API 5.1, three buttons
THREE_BUTTON_5 = ["approachs7042mm", "approachs7047mm"]
# API 5.2, three buttons, Yantramanav and Roboto Regular only
VENU3 = ["venu3", "venu3s"]

ALL = FENIX8 + FULL + TWO_BUTTON + FORERUNNER_6 + FIVE_BUTTON_5 + THREE_BUTTON_5 + VENU3
# Toybox.Audio's supported devices among ALL (SDK 9.3 doc: Toybox.Audio)
MICROPHONE = FENIX8 + FULL + TWO_BUTTON + FORERUNNER_6

# A neon halo is a PNG-packed bitmap, the one packing that keeps its light, and three watches can't
# pack one (compiler.json: no "png" in imageFormats): Sign's halo loses its outer glow there and
# Noir has none, and a neon face with no glow isn't worth listing (Edge has a halo of font layers)
NO_PNG = ["fr165", "fr165m", "fr70"]
PNG_ONLY = [d for d in ALL if d not in NO_PNG]

# MIP, 218 to 280 px, five buttons: Battery Planner draws in their 64 colours (BatteryView), asked for
# by a Forerunner 955 wearer on 2026-11-25; no other app has been laid out for them. The Forerunner 255s
# have no vector fonts: the system's smallest stand in
MIP = ["fr955", "fr255", "fr255m", "fr255s", "fr255sm", "fenix7", "fenix7s", "fenix7x", "fenix7pro", "fenix7spro",
       "fenix7xpro", "fenix7pronowifi", "fenix7xpronowifi", "fenix8solar47mm", "fenix8solar51mm"]

# No barometer and no thermometer (the SDK's device file: no pressure, temperature or elevation history, and
# no floors climbed). A face that shows one reading and nothing else, and that reading one of these, is not
# listed there: it would show "--" for good. A face whose readings can be chosen stays, and starts there on a
# reading the watch has (a properties file of that watch's own, resources-<watch>/settings)
NO_AMBIENT = ["vivoactive6"]
AMBIENT = [d for d in ALL if d not in NO_AMBIENT]
PNG_AMBIENT = [d for d in PNG_ONLY if d not in NO_AMBIENT]

PER_APP = {"battery": ALL + MIP, "sound": MICROPHONE, "sign": PNG_ONLY, "noir": PNG_ONLY}
# An app may name its own list in apps/<app>/devices.class: one of the names below on its first line, the
# reason on the lines after. An app's own choice then lives in its own folder
CLASSES = {"ALL": ALL, "PNG_ONLY": PNG_ONLY, "MICROPHONE": MICROPHONE, "AMBIENT": AMBIENT, "PNG_AMBIENT": PNG_AMBIENT, "MIP": MIP}


def products(app):
    own = ROOT / "apps" / app / "devices.class"
    if own.exists():
        return CLASSES[own.read_text().split()[0]]
    return PER_APP.get(app, ALL)


def rewrite(path, devices, check):
    text = path.read_text()
    m = re.search(r"(\s*)<iq:products>.*?</iq:products>", text, flags=re.S)
    indent = m.group(1)
    inner = indent + "    "
    block = f'{indent}<iq:products>' + "".join(f'{inner}<iq:product id="{d}"/>' for d in devices) + f'{indent}</iq:products>'
    new = text[:m.start()] + block + text[m.end():]
    if new != text:
        if check:
            print(f"{path.relative_to(ROOT)}: product list differs from scripts/devices.py")
            return False
        path.write_text(new)
        print(f"{path.relative_to(ROOT)}: {len(devices)} devices")
    return True


def main():
    check = "--check" in sys.argv
    ok = rewrite(ROOT / "lib" / "manifest.xml", ALL + MIP, check)
    for app in sorted(p.name for p in (ROOT / "apps").iterdir() if (p / "manifest.xml").exists()):
        ok = rewrite(ROOT / "apps" / app / "manifest.xml", products(app), check) and ok
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
