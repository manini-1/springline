#!/usr/bin/env python3
"""Compares what Blood and the Objective-C in app/mac/ say to each other, in both directions.

Neither can read the other's files, so names and numbers are written on both sides. Anything that only
one side knows is named here, and fails the check.

    python3 scripts/check-bridge.py
"""
import pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
wrong = []


def read(path):
    """A file without its comments."""
    return re.sub(r"//[^\n]*|/\*.*?\*/", "", (ROOT / "app" / path).read_text(), flags=re.S)


def same(what, mac, blood):
    if not mac or not blood:
        wrong.append(f"{what}: nothing found, so this script no longer fits the files")
    wrong.extend(f"{what} {x!r}: only app/mac/ has it" for x in sorted(mac - blood, key=str))
    wrong.extend(f"{what} {x!r}: only Blood has it" for x in sorted(blood - mac, key=str))


header, native, chrome = read("mac/springline_mac.h"), read("native.blood"), read("chrome.blood")
controls = "".join(read(p.relative_to(ROOT / "app")) for p in sorted((ROOT / "app/mac").glob("*.m")))
listed = dict(re.findall(r'line\((\w+), "([^"]+)"\)', read("mac/commands.h")))

# The functions that Blood calls, and the bits and levels that they exchange.
same("function", set(re.findall(r"\b(springline_\w+)\(", header)), set(re.findall(r'"(springline_\w+)"', native)))
same(
    "number",
    set(re.findall(r"SPRINGLINE_(\w+) = (\d+)", header)),
    set(re.findall(r"^priv const (\w+): u32 = (\d+)$", native, re.M)),
)

# What someone can do in the menus, the toolbar and the settings.
understood = chrome[chrome.index("fn State.read("):]
same("command", set(listed.values()), set(re.findall(r'^        "([^"]+)" =>', understood, re.M)))
unused = [name for name in listed if not re.search(rf"\b{name}\b", controls)]
wrong.extend(f"command {listed[name]!r}: no control does it" for name in unused)

# The test that picks from the menus by chance has to know all of them too.
tried = read("random_use_tests.blood")
tried = re.findall(r'"([^"]+)"', tried[tried.index("MENU_LINES"):tried.index("\n]", tried.index("MENU_LINES"))])
missing = [line for line in listed.values() if not any(f"{one} ".startswith(f"{line} ") for one in tried)]
wrong.extend(f"command {line!r}: MENU_LINES in app/random_use_tests.blood lacks it" for line in missing)

# What those parts show. A command such as `by model` also asks for the value of `by`.
shown = chrome[chrome.index("struct Chrome {"):chrome.index("}", chrome.index("struct Chrome {"))]
asked = set(re.findall(r'Springline(?:Value|Text|Yes|Is)\(@"(\w+)"', controls))
held = {line.split()[0] for line in listed.values() if " " in line} | {"cache"}
same("shown value", asked | held, set(re.findall(r"pub (\w+):", shown)))

# The saved settings, which the settings show. It needn't show all of them.
wire = (ROOT / "core/wire.blood").read_text()
kept = wire[wire.index("struct Settings {"):wire.index("\n}", wire.index("struct Settings {"))]
for key in sorted(set(re.findall(r'settings\[@"(\w+)"\]', controls)) - set(re.findall(r"pub (\w+):", kept))):
    wrong.append(f"setting {key!r}: only app/mac/ has it")

print("\n".join(wrong) or "Both sides agree.")
sys.exit(bool(wrong))
