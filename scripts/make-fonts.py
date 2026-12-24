#!/usr/bin/env python3
"""Cuts the app's font files from the ones Linen uses, so that the window needs no variable fonts.

    uv run --with fonttools --with brotli scripts/make-fonts.py path/to/a-design-system

Blood's text has no letter spacing and no "tabular figures" switch, so both are cut into the files:
the serif is set 2% tighter, and the Tab cuts of Inter have figures of one width. Each file also
carries its line height.
"""
import glob, pathlib, sys
from fontTools.ttLib import TTFont
from fontTools.ttLib.scaleUpem import scale_upem
from fontTools.varLib.instancer import instantiateVariableFont

out = pathlib.Path(__file__).resolve().parent.parent / "app/fonts"


def source(root, package, file):
    found = glob.glob(f"{root}/node_modules/**/{package}/files/{file}", recursive=True) or glob.glob(f"{root}/node_modules/.bun/*/node_modules/{package}/files/{file}")
    return TTFont(found[0])


def tabular(font):
    """Points the figures at their one-width versions."""
    table = font["GSUB"].table
    look = next(f.Feature.LookupListIndex for f in table.FeatureList.FeatureRecord if f.FeatureTag == "tnum")
    swap = {}
    for i in look:
        for sub in table.LookupList.Lookup[i].SubTable:
            sub = getattr(sub, "ExtSubTable", sub)
            swap.update(getattr(sub, "mapping", {}))
    for cmap in font["cmap"].tables:
        for code, glyph in list(cmap.cmap.items()):
            if glyph in swap:
                cmap.cmap[code] = swap[glyph]


def tighten(font, em):
    by = round(em * font["head"].unitsPerEm)
    for name, (width, left) in font["hmtx"].metrics.items():
        if width:
            font["hmtx"].metrics[name] = (width + by, left)


def lead(font, height, raise_by=0):
    """Sets the line height, split above and below the letters the way CSS does it.

    Heights are sixteenths of the size and the em is 2048 units, so that a height is an exact
    number: macOS leaves out a paragraph's last line when its box is even a rounding error short.
    It also rounds the parts above and below on their own, so at some sizes the split matters.
    `raise_by` moves the letters up by so many units. 36 lets Inter keep every line at 12 to 14 points.
    """
    if font["head"].unitsPerEm != 2048:
        scale_upem(font, 2048)
    em, h, o = font["head"].unitsPerEm, font["hhea"], font["OS/2"]
    extra = (height * em - (h.ascent - h.descent)) / 2
    up = round(h.ascent + extra) - raise_by
    down = round(height * em) - up
    h.ascent, h.descent, h.lineGap = up, -down, 0
    o.sTypoAscender, o.sTypoDescender, o.sTypoLineGap = up, -down, 0
    o.usWinAscent, o.usWinDescent = up, down


def save(font, name, weight):
    for record in font["name"].names:
        if record.nameID in (1, 4, 16):
            record.string = name.replace("-", " ")
        elif record.nameID == 6:
            record.string = name
        elif record.nameID in (2, 17):
            record.string = "Regular"
    font["OS/2"].usWeightClass = weight
    font.flavor = None
    font.save(out / f"{name}.ttf")
    print(name, (out / f"{name}.ttf").stat().st_size)


root = sys.argv[1]
out.mkdir(parents=True, exist_ok=True)
for name, size, height in (("HeadroomSerif-Large", 30, 1.1875), ("HeadroomSerif-Small", 19, 1.25)):
    f = source(root, "@fontsource-variable/source-serif-4", "source-serif-4-latin-opsz-normal.woff2")
    f = instantiateVariableFont(f, {"wght": 400, "opsz": size})
    tighten(f, -0.02)
    lead(f, height)
    save(f, name, 400)
for name, weight, size, tab in (("HeadroomSans-Regular", 400, 14, False), ("HeadroomSans-Medium", 500, 14, False), ("HeadroomSans-Semibold", 600, 14, False),
                                ("HeadroomSans-TabRegular", 400, 14, True), ("HeadroomSans-TabSemibold", 600, 14, True), ("HeadroomSans-Figure", 600, 14, False)):
    f = source(root, "@fontsource-variable/inter", "inter-latin-opsz-normal.woff2")
    f = instantiateVariableFont(f, {"wght": weight, "opsz": size})
    if tab:
        tabular(f)
    if name.endswith("Figure"):
        tighten(f, -0.01)
    if name.endswith("Figure"):
        lead(f, 1.125)
    else:
        lead(f, 1.5, raise_by=36)
    save(f, name, weight)
f = source(root, "@fontsource/ibm-plex-mono", "ibm-plex-mono-latin-400-normal.woff2")
lead(f, 1.5625)
save(f, "HeadroomMono-Regular", 400)
