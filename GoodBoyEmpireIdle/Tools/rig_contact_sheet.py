#!/usr/bin/env python3
"""
Draws every body archetype's rig from characters.json: body box, legs, head
box and the attachment points wardrobe items hang from. Same math as
BodyRig in CharacterCatalog.swift. Used to check proportions and as a guide
for artists drawing layered sprites (Docs/CHARACTER_SYSTEM.md).

    python3 Tools/rig_contact_sheet.py            # writes Docs/images/rig_contact_sheet.png
"""
import json, os
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
CHARS = os.path.join(HERE, "..", "GoodBoyEmpireIdle", "Config", "characters.json")
OUT = os.path.join(HERE, "..", "Docs", "images", "rig_contact_sheet.png")
GROUND = 0.93

def rig(a):
    leg, bh, bw = a["legLength"], a["bodyHeight"], a["bodyLength"]
    bx = 0.47 - bw / 2
    by = GROUND - leg - bh * 0.85
    hs = 0.34 * a["headScale"]
    hx = bx + bw - hs * 0.08
    hy = by - a["neck"] - hs * 0.18
    anchors = {
        "head": (hx, hy - hs * 0.26), "eyes": (hx, hy + hs * 0.02),
        "neck": (bx + bw - bw * 0.12, max(by + bh * 0.08, hy + hs * 0.36)), "torso": (bx + bw / 2, by + bh / 2),
        "back": (bx + bw / 2, by), "frontLegs": (bx + bw - a["legWidth"] * 1.3, by + bh - bh * 0.15),
        "rearLegs": (bx + a["legWidth"] * 1.3, by + bh - bh * 0.15), "paws": (bx + bw / 2, GROUND),
        "tail": (bx + bw * 0.03, by + bh * 0.22), "mouth": (hx, hy + hs * 0.28),
    }
    return (bx, by, bw, bh), (hx - hs / 2, hy - hs / 2, hs, hs), anchors

def main():
    cat = json.load(open(CHARS))
    cell, cols = 260, 4
    archs = cat["archetypes"]
    rows = (len(archs) + cols - 1) // cols
    img = Image.new("RGB", (cell * cols, cell * rows), "#FBF4E6")
    d = ImageDraw.Draw(img)
    for i, a in enumerate(archs):
        ox, oy = (i % cols) * cell, (i // cols) * cell
        S = cell - 20
        P = lambda x, y: (ox + 10 + x * S, oy + 10 + y * S)
        d.rectangle([P(0, 0), P(1, 1)], outline="#E0D5C0")
        d.line([P(0, GROUND), P(1, GROUND)], fill="#B9A98C", width=2)
        (bx, by, bw, bh), (hx, hy, hs, _), anc = rig(a)
        lw = a["legWidth"]
        top = by + bh - bh * 0.3
        for x, col in [(anc["frontLegs"][0] - lw * 1.1, "#B98A55"), (anc["rearLegs"][0] + lw * 1.1, "#B98A55"),
                       (anc["frontLegs"][0], "#D9A24A"), (anc["rearLegs"][0], "#D9A24A")]:
            d.rounded_rectangle([P(x - lw / 2, top), P(x + lw / 2, GROUND)], radius=int(lw * S * 0.45), fill=col)
        d.rounded_rectangle([P(bx, by), P(bx + bw, by + bh)], radius=int(bh * S * 0.45), fill="#D9A24A")
        d.ellipse([P(hx + hs * 0.15, hy + hs * 0.18), P(hx + hs * 0.85, hy + hs * 0.82)], fill="#D9A24A")
        d.rectangle([P(hx, hy), P(hx + hs, hy + hs)], outline="#7A6A55")
        for name, (x, y) in anc.items():
            cx, cy = P(x, y)
            d.ellipse([cx - 4, cy - 4, cx + 4, cy + 4], fill="#D64545")
        d.text((ox + 14, oy + 12), a["name"], fill="#3B2F25")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT)
    print("wrote", os.path.relpath(OUT))

if __name__ == "__main__":
    main()
