#!/usr/bin/env python3
"""Display Toggle app icon: the two overlapping monitors of SF Symbol display.2, on a dark macOS tile.

The back screen is white and the front screen is dimmed to mid-gray, so the icon reads as the
menu bar glyph with the front display switched off. Writes the SVG masters next to this file and,
with --icns, renders Resources/AppIcon.icns (needs `pip install cairosvg` and macOS's iconutil).
16 and 32 px use a small cut with solid screens and a gap around the front one.
"""
import math, os, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TILE = dict(stops=[("0", "#3A3F4D"), ("1", "#16181F")], back="#FFFFFF", front="#8E97AB")

# Symbol box inside the tile: the 256 grid scaled by 0.72 and inset by 35.84.
SYMBOL_SCALE, SYMBOL_INSET = 0.72, 35.84

# display.2 proportions measured from the SF Symbol render (707 x 441 px), mapped to the 256 grid.
# Screens: x, y, w, h, corner radius; necks: x, y, w, h; bases: x, y, w, h, radius.
BACK_OUT = (16, 56, 166, 115, 14)
BACK_IN = (27, 67, 144, 93, 4)
BACK_NECK = (77, 165, 44, 23)
BACK_BASE = (71, 184, 56, 12, 6)
FRONT_OUT = (111, 89, 129, 88, 14)
FRONT_IN = (122, 100, 107, 66, 4)
FRONT_NECK = (157, 173, 36, 15)
FRONT_BASE = (151, 184, 48, 12, 6)

# 16 and 32 px cut: solid screens, bolder stands, gap around the front screen.
CUT_BACK = (14, 48, 172, 120, 18)
CUT_FRONT = (108, 80, 134, 94, 18)
CUT_BACK_NECK = (76, 158, 48, 36)
CUT_BACK_BASE = (66, 188, 68, 18, 9)
CUT_FRONT_NECK = (154, 168, 42, 26)
CUT_FRONT_BASE = (144, 188, 62, 18, 9)
CUT_GAP = 8

def rpoly(pts, radii):
    """Closed polygon with each corner rounded by its radius."""
    d = []
    for i, p1 in enumerate(pts):
        p0, p2 = pts[i - 1], pts[(i + 1) % len(pts)]
        def toward(a, b, t):
            k = min(t, math.dist(a, b) / 2) / math.dist(a, b)
            return a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k
        a, b = toward(p1, p0, radii[i]), toward(p1, p2, radii[i])
        d.append(f"{'M' if i == 0 else 'L'}{a[0]:.2f} {a[1]:.2f} Q{p1[0]:.2f} {p1[1]:.2f} {b[0]:.2f} {b[1]:.2f}")
    return " ".join(d) + " Z"

def rect(x, y, w, h, r=0, ccw=False):
    """Rounded rectangle; ccw reverses the winding so it cuts a hole in a nonzero path."""
    pts = [(x, y), (x + w, y), (x + w, y + h), (x, y + h)]
    if ccw: pts.reverse()
    return rpoly(pts, [r] * 4)

def frame(outer, inner):
    """Rounded frame: outer boundary clockwise, inner cutout counterclockwise."""
    return rect(*outer) + " " + rect(*inner, ccw=True)

def knockout():
    """Front screen interior plus a little under its frame, erased from the back monitor."""
    x, y, w, h, r = FRONT_IN
    return (x - 2, y - 2, w + 4, h + 4, r + 2)

def cut_knockout(ccw=False):
    """Gap around the front screen in the small cut, down to the back screen's bottom edge.
    Its lower corners are square so the gap runs straight into the back screen's edge."""
    x, y, w, h, r = CUT_FRONT
    top, bottom = y - CUT_GAP, CUT_BACK[1] + CUT_BACK[3]
    pts = [(x - CUT_GAP, top), (x + w + CUT_GAP, top), (x + w + CUT_GAP, bottom), (x - CUT_GAP, bottom)]
    radii = [r + CUT_GAP, r + CUT_GAP, 0, 0]
    if ccw:
        pts, radii = pts[::-1], radii[::-1]
    return rpoly(pts, radii)

def app_icon(small=False):
    """macOS grid: 1024 canvas, 824 tile at 100 with a 22.5 % radius and a soft shadow; symbol at 72 %."""
    t = TILE
    stops = "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in t["stops"])
    # The knockout fill repeats the tile gradient in symbol coordinates, so it blends exactly.
    h0, h1 = -SYMBOL_INSET / SYMBOL_SCALE, (256 - SYMBOL_INSET) / SYMBOL_SCALE
    if small:
        layers = [
            (rect(*CUT_BACK_NECK), t["back"]), (rect(*CUT_BACK_BASE), t["back"]), (rect(*CUT_BACK), t["back"]),
            (cut_knockout(), "url(#hole)"),
            (rect(*CUT_FRONT_NECK), t["front"]), (rect(*CUT_FRONT_BASE), t["front"]), (rect(*CUT_FRONT), t["front"]),
        ]
    else:
        layers = [
            (rect(*BACK_NECK), t["back"]), (rect(*BACK_BASE), t["back"]), (frame(BACK_OUT, BACK_IN), t["back"]),
            (rect(*knockout()), "url(#hole)"),
            (rect(*FRONT_NECK), t["front"]), (rect(*FRONT_BASE), t["front"]), (frame(FRONT_OUT, FRONT_IN), t["front"]),
        ]
    inner = "".join(f'<path d="{p}" fill="{c}"/>' for p, c in layers)
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
<defs>
<linearGradient id="tile" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="256" y2="256">{stops}</linearGradient>
<linearGradient id="hole" gradientUnits="userSpaceOnUse" x1="{h0:.2f}" y1="{h0:.2f}" x2="{h1:.2f}" y2="{h1:.2f}">{stops}</linearGradient>
<filter id="shadow" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="14"/></filter>
</defs>
<rect x="100" y="112" width="824" height="824" rx="185.4" fill="#000" fill-opacity="0.28" filter="url(#shadow)"/>
<g transform="translate(100 100) scale({824 / 256})">
<rect width="256" height="256" rx="57.6" fill="url(#tile)"/>
<g transform="translate({SYMBOL_INSET} {SYMBOL_INSET}) scale({SYMBOL_SCALE})">{inner}</g>
</g>
</svg>
'''

def mark(small=False):
    """One-colour master. A clip path clears the back monitor behind the front screen: the
    canvas winds clockwise and the knockout rect counterclockwise, so the clip excludes it."""
    if small:
        back = [rect(*CUT_BACK_NECK), rect(*CUT_BACK_BASE), rect(*CUT_BACK)]
        front = [rect(*CUT_FRONT_NECK), rect(*CUT_FRONT_BASE), rect(*CUT_FRONT)]
        hole = cut_knockout(ccw=True)
    else:
        back = [rect(*BACK_NECK), rect(*BACK_BASE), frame(BACK_OUT, BACK_IN)]
        front = [rect(*FRONT_NECK), rect(*FRONT_BASE), frame(FRONT_OUT, FRONT_IN)]
        hole = rect(*knockout(), ccw=True)
    def paths(items):
        return "".join(f'<path d="{p}"/>' for p in items)
    clip = f"M0 0 H256 V256 H0 Z {hole}"
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256">
<defs><clipPath id="knockout"><path d="{clip}"/></clipPath></defs>
<g fill="#000" clip-path="url(#knockout)">{paths(back)}</g>
<g fill="#000">{paths(front)}</g>
</svg>
'''

def write(name, text):
    with open(os.path.join(HERE, name), "w") as f: f.write(text)

def icns():
    import cairosvg
    out = os.path.join(HERE, "..", "..", "Resources", "AppIcon.icns")
    with tempfile.TemporaryDirectory() as tmp:
        iconset = os.path.join(tmp, "AppIcon.iconset"); os.mkdir(iconset)
        for base in (16, 32, 128, 256, 512):
            for scale in (1, 2):
                px = base * scale
                src = "AppIcon-small.svg" if px <= 32 else "AppIcon.svg"
                name = f"icon_{base}x{base}{'@2x' if scale == 2 else ''}.png"
                cairosvg.svg2png(url=os.path.join(HERE, src), write_to=os.path.join(iconset, name),
                                 output_width=px, output_height=px)
        subprocess.run(["iconutil", "-c", "icns", iconset, "-o", out], check=True)
    print("wrote", os.path.normpath(out))

write("mark.svg", mark())
write("mark-small.svg", mark(small=True))
write("AppIcon.svg", app_icon())
write("AppIcon-small.svg", app_icon(small=True))
if "--icns" in sys.argv: icns()