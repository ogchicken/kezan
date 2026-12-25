"""Draws the textures of Kezan's four designs.

Writes each drawing as an SVG in Media/source/Design, renders them with
headless Chrome and saves them as uncompressed TGAs in Media/Design, at two
pixels for each unit of the game's UI. UI/Art.lua says how each is cut.

    python Media/source/draw_design.py [path to chrome]

Needs Python 3 with Pillow and NumPy, and Chrome or Edge.
"""
import math
import random
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
SOURCES = HERE / "Design"
TEXTURES = HERE.parent / "Design"
CHROME = sys.argv[1] if len(sys.argv) > 1 else r"C:\Program Files\Google\Chrome\Application\chrome.exe"

BRASS = (
    '<linearGradient id="brass" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#e9be5c"/>'
    '<stop offset=".3" stop-color="#9a6420"/><stop offset=".55" stop-color="#6d4212"/>'
    '<stop offset=".8" stop-color="#b98032"/><stop offset="1" stop-color="#7a4a14"/></linearGradient>'
)
arts = {}


def art(name, width, height, body, opaque=False):
    arts[name] = (width, height, opaque)
    SOURCES.mkdir(exist_ok=True)
    (SOURCES / f"{name}.svg").write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" '
        f'viewBox="0 0 {width} {height}">\n{body}\n</svg>\n', encoding="utf-8", newline="\n")


def rounded(inset, size, radius, more):
    side = size - 2 * inset
    return f'<rect x="{inset}" y="{inset}" width="{side}" height="{side}" rx="{radius}" {more}/>'


def shadow(inset, size, radius, spread):
    """A soft shadow as rings, each a little fainter: no filter, so it scales."""
    rings = []
    for step in range(spread):
        alpha = 0.055 * (step + 1) / spread
        rings.append(rounded(inset - spread + step, size, radius + spread - step, f'fill="#000" fill-opacity="{alpha:.3f}"'))
    return "".join(rings)


def fill_gradient(name, top, bottom, corner, size):
    """Flat over the corners, so that only the stretched middle runs from one colour to the other."""
    low, high = corner / size, 1 - corner / size
    return (f'<linearGradient id="{name}" x1="0" y1="0" x2="0" y2="{size}" gradientUnits="userSpaceOnUse">'
            f'<stop offset="{low}" stop-color="{top}"/><stop offset="{high}" stop-color="{bottom}"/></linearGradient>')


def glow(inset, size, radius, width, alpha):
    """The dark inner edge, as rings."""
    return "".join(rounded(inset + step, size, max(radius - step, 1),
                           f'fill="none" stroke="#000" stroke-width="1.6" stroke-opacity="{alpha * (1 - step / width) ** 2:.3f}"')
                   for step in range(width))


def frame(name, size, corner, margin, radius, top, bottom, kind):
    edge = 4 if kind in ("strongbox", "book") else 2
    if kind == "workshop":
        edge = 16 if size - 2 * corner <= 40 and corner >= 48 else 12
    inner = margin + edge
    body = [f"<defs>{BRASS}{fill_gradient('fill', top, bottom, corner, size)}"
            '<radialGradient id="rivet" cx=".36" cy=".3" r=".8"><stop offset="0" stop-color="#fff0b0"/>'
            '<stop offset=".55" stop-color="#a87626"/><stop offset="1" stop-color="#3a2203"/></radialGradient></defs>']
    body.append(shadow(margin, size, radius, margin))
    if kind == "vault":
        body.append(rounded(margin, size, radius, 'fill="#000"'))
        body.append(rounded(margin + 1, size, radius - 1, 'fill="#a87327"'))
        body.append(rounded(margin + 3, size, radius - 3, 'fill="#000"'))
        body.append(rounded(margin + 4, size, radius - 4, 'fill="url(#fill)"'))
        body.append(glow(margin + 4, size, radius - 4, 16, 0.12))
    elif kind == "workshop":
        body.append(rounded(margin, size, radius, 'fill="#241402"'))
        body.append(rounded(margin + 1, size, radius - 1, 'fill="#b07b2c"'))
        # The bevel: light above and to the left, dark below and to the right.
        body.append(rounded(margin + 2, size, radius - 2, 'fill="none" stroke="#fff0b8" stroke-opacity=".55" stroke-width="2"'))
        body.append(f'<path d="M{margin + 3} {size - margin - radius}a{radius - 3} {radius - 3} 0 0 0 {radius - 3} {radius - 3}'
                    f'H{size - margin - radius}a{radius - 3} {radius - 3} 0 0 0 {radius - 3} -{radius - 3}V{margin + radius}" '
                    'fill="none" stroke="#4a2c08" stroke-width="3" stroke-opacity=".8"/>')
        body.append(rounded(inner - 2, size, 11, 'fill="#1a0e03"'))
        body.append(rounded(inner, size, 9, 'fill="url(#fill)"'))
        body.append(glow(inner, size, 9, 18, 0.22))
        reach = margin + edge / 2 + (4 if edge > 12 else 2.5)
        for x in (reach, size - reach):
            for y in (reach, size - reach):
                body.append(f'<circle cx="{x}" cy="{y + 1}" r="{edge * .36:.1f}" fill="#2a1602" fill-opacity=".8"/>'
                            f'<circle cx="{x}" cy="{y}" r="{edge * .33:.1f}" fill="url(#rivet)"/>')
    else:
        body.append(rounded(margin, size, radius, 'fill="#1a0e03"'))
        body.append(rounded(margin + 1, size, radius - 1, 'fill="#b07a24"'))
        body.append(rounded(margin + 2, size, radius - 2, 'fill="none" stroke="#f1cf7c" stroke-opacity=".5" stroke-width="1"'))
        body.append(rounded(inner + 1, size, radius - 5, 'fill="#140a02"'))
        body.append(rounded(inner + 3, size, radius - 7, 'fill="#7d5a24"'))
        body.append(rounded(inner + 5, size, radius - 9, 'fill="url(#fill)"'))
        body.append(glow(inner + 5, size, radius - 9, 20, 0.24))
        if kind == "book" and size > 64:
            # Brass caps on the cover's corners, where there is room for them.
            reach = min(corner - margin - 6, 40)
            for x, y, turn in ((margin, margin, 0), (size - margin, margin, 90),
                               (size - margin, size - margin, 180), (margin, size - margin, 270)):
                body.append(
                    f'<g transform="translate({x} {y}) rotate({turn})"><path d="M1 {reach}V{radius}A{radius - 1} {radius - 1} 0 0 1 '
                    f'{radius} 1H{reach}C{reach * .62:.1f} {reach * .2:.1f} {reach * .2:.1f} {reach * .62:.1f} 1 {reach}z" '
                    'fill="#b9852f" stroke="#2a1602" stroke-width="1.5"/>'
                    f'<path d="M3 {reach - 7}V{radius}A{radius - 3} {radius - 3} 0 0 1 {radius} 3H{reach - 7}" fill="none" '
                    'stroke="#f7dc8c" stroke-opacity=".75" stroke-width="1.6"/>'
                    f'<circle cx="{radius * .62 + 3:.1f}" cy="{radius * .62 + 3:.1f}" r="3.2" fill="url(#rivet)" stroke="#2a1602"/></g>')
    art(name, size, size, "".join(body))


LEATHER = ("#3a2511", "#1c1107")
VAULT = ("#20160d", "#120b06")
PLATE = ("#2e2015", "#17100a")
frame("WindowStrongbox", 128, 48, 12, 24, *LEATHER, "strongbox")
frame("WindowVault", 128, 48, 12, 20, *VAULT, "vault")
frame("WindowBook", 128, 56, 12, 22, *LEATHER, "book")
frame("WindowWorkshop", 128, 48, 12, 26, *PLATE, "workshop")
frame("PanelStrongbox", 64, 26, 6, 18, *LEATHER, "strongbox")
frame("PanelVault", 64, 26, 6, 16, *VAULT, "vault")
frame("PanelBook", 64, 26, 6, 16, *LEATHER, "book")
frame("PanelWorkshop", 64, 26, 6, 18, *PLATE, "workshop")


def button(name, top, middle, bottom, edge, shine, alpha=1):
    art(name, 64, 64, (
        f'<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{top}"/>'
        f'<stop offset=".55" stop-color="{middle}"/><stop offset="1" stop-color="{bottom}"/></linearGradient></defs>'
        f'<rect x="1" y="1" width="62" height="62" rx="14" fill="{edge}"/>'
        f'<rect x="3" y="3" width="58" height="58" rx="12" fill="url(#g)" fill-opacity="{alpha}"/>'
        f'<path d="M5 15A10 10 0 0 1 15 5H49A10 10 0 0 1 59 15" fill="none" stroke="{shine}" stroke-width="2"/>'))


button("ButtonBrown", "#6c4822", "#523615", "#3a240d", "#b07a24", "#a37a3a")
button("ButtonGold", "#ffe293", "#e0a834", "#b47c14", "#f7dc8c", "#fff6cf")
button("ButtonDark", "#2c2015", "#251a11", "#1d140c", "#6b4a1c", "#3d2d1c")

WHITE = 'fill="#fff"'
art("Round", 32, 32, f'<rect width="32" height="32" rx="14" {WHITE}/>')
art("RoundEdge", 32, 32, '<rect x="1" y="1" width="30" height="30" rx="13" fill="none" stroke="#fff" stroke-width="2"/>')
art("Pill", 64, 64, f'<rect width="64" height="64" rx="24" {WHITE}/>')
art("PillEdge", 64, 64, '<rect x="1" y="1" width="62" height="62" rx="23" fill="none" stroke="#fff" stroke-width="2"/>')
art("TabTop", 32, 32, f'<path d="M0 32V14A14 14 0 0 1 14 0H18A14 14 0 0 1 32 14V32z" {WHITE}/>')
art("TabLeft", 32, 32, f'<path d="M32 0H14A14 14 0 0 0 0 14V18A14 14 0 0 0 14 32H32z" {WHITE}/>')
art("Disc", 64, 64, f'<circle cx="32" cy="32" r="31" {WHITE}/>')
art("Mark", 32, 32, (
    '<defs><radialGradient id="g" cx=".36" cy=".3" r=".75"><stop offset="0" stop-color="#fff"/>'
    '<stop offset=".6" stop-color="#d8d8d8"/><stop offset="1" stop-color="#8c8c8c"/></radialGradient></defs>'
    '<circle cx="16" cy="16" r="11" fill="url(#g)"/>'))
art("Line", 32, 32, "".join(
    f'<rect y="{y}" width="32" height="1" fill="#fff" fill-opacity="{min(1, max(0, (12 - abs(y - 15.5)) / 5)):.2f}"/>'
    for y in range(32)))
art("Meter", 32, 32, (
    '<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe596"/>'
    '<stop offset=".3" stop-color="#f3c453"/><stop offset=".65" stop-color="#cf9322"/>'
    '<stop offset="1" stop-color="#9a6912"/></linearGradient></defs><rect width="32" height="32" rx="14" fill="url(#g)"/>'))
art("NavCoin", 128, 128, (
    '<defs><radialGradient id="g" cx=".38" cy=".3" r=".8"><stop offset="0" stop-color="#ffe9a0"/>'
    '<stop offset=".55" stop-color="#d9a12a"/><stop offset="1" stop-color="#8a5607"/></radialGradient></defs>'
    '<circle cx="64" cy="64" r="61" fill="#d9a12a"/><circle cx="64" cy="64" r="58" fill="#120b06"/>'
    '<circle cx="64" cy="64" r="54" fill="url(#g)"/>'
    '<circle cx="64" cy="64" r="51" fill="none" stroke="#fff3c4" stroke-opacity=".5" stroke-width="2"/>'))

GLYPHS = [
    # The sections, in the sidebar's order.
    '<circle cx="12" cy="13" r="7.5"/><path d="M12 9v4l3 2M10 2.5h4"/>',
    '<path d="M9 8c-5 4-6 13 3 13s8-9 3-13zM8.500 8h7M9 8 7.500 3.500 12 5l4.500-1.500L15 8"/>',
    '<path d="M4 4v5h5M4.500 9a8.500 8.500 0 1 1-1 4M12 8v5l3.500 2"/>',
    '<path d="m3 6 6-2 6 2 6-2v14l-6 2-6-2-6 2zM9 4v14M15 6v14"/>',
    '<path d="M4 21V11a8 8 0 0 1 16 0v10zM9 21V7M12 21V4M15 21V7M4 14h16"/>',
    '<path d="M7 16C0 2 24 2 17 16l-1.500.500V20h-7v-3.500zM11 20v-2M13 20v-2"/><circle cx="9.300" cy="12" r="1.300"/>'
    '<circle cx="14.700" cy="12" r="1.300"/>',
    '<path d="M3.500 10C7 3 17 3 20.500 10 15 6.500 9 6.500 3.500 10zM12 7.500V21"/>',
    '<path d="M7 4h10l4 5-9 11.500L3 9zM3 9h18M9 9l3 11.500L15 9l-3-5z"/>',
    '<path d="M12 3l8 2.500c0 8-3 12.500-8 15.500-5-3-8-7.500-8-15.500zM12 3v18M4.500 11h15"/>',
    '<path d="m13 3.500 6.500 6.500M8 8.500 14.500 15M14 4.500 9 9.500M18.500 9l-5 5M11 12l-7.500 7.500M13 21h8"/>',
    '<path d="M5 3.500h14v17H7a2 2 0 0 1-2-2zM5 18.500a2 2 0 0 1 2-2h12M9 7.500h6M9 11.500h6"/>',
    '<ellipse cx="12" cy="6" rx="7" ry="2.800"/><path d="M5 6v4c0 3.700 14 3.700 14 0V6M5 10v4c0 3.700 14 3.700 14 0v-4'
    'M5 14v4c0 3.700 14 3.700 14 0v-4"/>',
    '<path d="M6 21.500V3.500h12l-3 4 3 4H6"/>',
    '<path d="M7 4h10v5a5 5 0 0 1-10 0zM7 5.500H3.500C3.500 9 5 10.500 7.500 10.500M17 5.500h3.500c0 3.500-1.500 5-4 5M12 14v4M8 20.500h8"/>',
    '<path d="M12 3.500V20M7.500 20.500h9M4.500 7h15M4.500 7 2 14h5zM19.500 7 17 14h5z"/>',
    # The rest: settings, close, search, open menu, back, raid night.
    '<circle cx="12" cy="12" r="3"/><path d="' + "".join(
        f"M{12 + 6.2 * math.cos(a):.2f} {12 + 6.2 * math.sin(a):.2f}L{12 + 9 * math.cos(a):.2f} {12 + 9 * math.sin(a):.2f}"
        for a in (index * math.pi / 4 for index in range(8))) + '"/><circle cx="12" cy="12" r="6.200"/>',
    '<path d="M6 6l12 12M18 6 6 18"/>',
    '<circle cx="10.500" cy="10.500" r="6"/><path d="m15 15 5.500 5.500"/>',
    '<path d="m6 9.500 6 6 6-6"/>',
    '<path d="M14.500 5.500 8 12l6.500 6.500"/>',
    '<path d="m5 12.500 4.500 4.500L19 7"/>',
]
CELL = 64
art("Glyphs", 512, 256, "".join(
    f'<g transform="translate({index % 8 * CELL + 8} {index // 8 * CELL + 8}) scale(2)" fill="none" stroke="#fff" '
    f'stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">{glyph}</g>'
    for index, glyph in enumerate(GLYPHS)))


def parchment():
    random.seed(11)
    marks = []
    # Drawn far wider than high, as a page in the window is, so what lies
    # across it is short here.
    for _ in range(520):
        x, y, long = random.uniform(0, 256), random.uniform(0, 256), random.uniform(2, 9)
        tone = random.choice(("#8a5f2a", "#fff6da"))
        marks.append(f'<path d="M{x:.1f} {y:.1f}q{long / 2:.1f} {random.uniform(-1.5, 1.5):.1f} {long:.1f} {random.uniform(-1, 1):.1f}" '
                     f'stroke="{tone}" stroke-opacity="{random.uniform(.03, .09):.3f}" stroke-width="{random.uniform(.5, 1.3):.2f}" fill="none"/>')
    # Soft stains, which fade out to nothing.
    for _ in range(18):
        marks.append(f'<circle cx="{random.uniform(0, 256):.1f}" cy="{random.uniform(0, 256):.1f}" r="{random.uniform(24, 70):.1f}" '
                     f'fill="url(#{random.choice(("dark", "pale"))})"/>')
    art("Parchment", 256, 256, (
        '<defs><radialGradient id="g" cx=".36" cy=".26" r=".95"><stop offset="0" stop-color="#f3e2ba"/>'
        '<stop offset=".6" stop-color="#e6cf99"/><stop offset="1" stop-color="#d3b57a"/></radialGradient>'
        '<radialGradient id="dark"><stop offset="0" stop-color="#a87a3c" stop-opacity=".10"/><stop offset="1" stop-color="#a87a3c" stop-opacity="0"/></radialGradient>'
        '<radialGradient id="pale"><stop offset="0" stop-color="#fff3d0" stop-opacity=".16"/><stop offset="1" stop-color="#fff3d0" stop-opacity="0"/></radialGradient></defs>'
        '<rect width="256" height="256" fill="url(#g)"/>' + "".join(marks)), opaque=True)


parchment()
# The page's worn, darker edge, over the parchment.
art("PageEdge", 64, 64, "".join(
    f'<rect x="{step + .5}" y="{step + .5}" width="{63 - 2 * step}" height="{63 - 2 * step}" rx="{max(8 - step, 0)}" fill="none" '
    f'stroke="#5f3c12" stroke-opacity="{.62 if step == 0 else .34 * (1 - step / 22) ** 2:.3f}" stroke-width="1.3"/>'
    for step in range(22)))


def gauge():
    """The dial: 190 by 116 units, its hub at (95, 96)."""
    cx, cy = 190, 192

    def at(degrees, radius):
        turn = math.radians(degrees - 90)
        return f"{cx + radius * math.cos(turn):.1f} {cy + radius * math.sin(turn):.1f}"

    def arc(start, stop, radius, colour):
        return (f'<path d="M{at(start, radius)}A{radius} {radius} 0 0 1 {at(stop, radius)}" stroke="{colour}" '
                'stroke-width="15" fill="none"/>')

    ticks = "".join(f'<path d="M{at(d, 142 if d % 45 else 134)}L{at(d, 156)}" stroke="#4a2904" stroke-width="{3 if d % 45 else 5}"/>'
                    for d in range(-90, 91, 15))
    art("Gauge", 512, 256, (
        f'<defs>{BRASS}<radialGradient id="face" cx=".5" cy=".8" r=".9"><stop offset="0" stop-color="#fff3d0"/>'
        '<stop offset="1" stop-color="#d8b978"/></radialGradient></defs>'
        '<path d="M4 212V192A186 186 0 0 1 376 192V212A16 16 0 0 1 360 228H20A16 16 0 0 1 4 212z" fill="url(#brass)" '
        'stroke="#2a1602" stroke-width="2"/>'
        '<path d="M8 210V192A182 182 0 0 1 372 192" fill="none" stroke="#fff0b8" stroke-opacity=".6" stroke-width="2"/>'
        '<path d="M22 204V192A168 168 0 0 1 358 192V204A8 8 0 0 1 350 212H30A8 8 0 0 1 22 204z" fill="url(#face)" '
        'stroke="#2a1602" stroke-width="3"/>'
        + arc(-90, -31, 120, "#b8452a") + arc(-28, -2, 120, "#d9a12a") + arc(2, 90, 120, "#5d9a2a") + ticks
        + f'<path d="M{cx} 60l-9-24q9 5 18 0z" fill="#2c1902"/>'))
    art("Hub", 32, 32, (
        '<defs><radialGradient id="g" cx=".36" cy=".3" r=".8"><stop offset="0" stop-color="#fff0b0"/>'
        '<stop offset=".5" stop-color="#c98d16"/><stop offset="1" stop-color="#5a3604"/></radialGradient></defs>'
        '<circle cx="16" cy="16" r="15" fill="#2a1602"/><circle cx="16" cy="16" r="13" fill="url(#g)"/>'))


gauge()


def bleed(pixels):
    """Gives see-through pixels their neighbours' colour, so that scaling draws no dark rim."""
    colour, alpha = pixels[..., :3].astype(float), pixels[..., 3] > 0
    known = alpha.copy()
    for _ in range(12):
        if known.all():
            break
        total, count = np.zeros_like(colour), np.zeros(known.shape)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            shifted, mask = np.roll(colour, (dy, dx), (0, 1)), np.roll(known, (dy, dx), (0, 1))
            total += shifted * mask[..., None]
            count += mask
        fresh = ~known & (count > 0)
        colour[fresh] = total[fresh] / count[fresh][:, None]
        known |= fresh
    pixels[..., :3] = np.clip(colour, 0, 255).astype(np.uint8)
    return pixels


def render():
    TEXTURES.mkdir(exist_ok=True)
    for old in list(TEXTURES.glob("*.tga")):
        if old.stem not in arts:
            old.unlink()
    places, y = {}, 0
    for name, (width, height, _) in arts.items():
        places[name] = y
        y += height + 8
    with tempfile.TemporaryDirectory() as folder:
        page, shot = Path(folder) / "page.html", Path(folder) / "page.png"
        page.write_text("<!doctype html><style>body{margin:0}img{position:absolute;left:0}</style>" + "".join(
            f'<img src="{(SOURCES / (name + ".svg")).as_uri()}" style="top:{top}px">' for name, top in places.items()),
            encoding="utf-8")
        subprocess.run([CHROME, "--headless", "--disable-gpu", "--hide-scrollbars", "--default-background-color=00000000",
                        f"--user-data-dir={folder}/profile", f"--window-size=560,{y}", f"--screenshot={shot}", page.as_uri()],
                       check=True, capture_output=True)
        sheet = Image.open(shot).convert("RGBA")
        sheet.load()
    for name, (width, height, opaque) in arts.items():
        top = places[name]
        image = sheet.crop((0, top, width, top + height))
        if opaque:
            image = image.convert("RGB")
        else:
            image = Image.fromarray(bleed(np.array(image)), "RGBA")
        image.save(TEXTURES / f"{name}.tga")
        print(name, image.size, image.mode)


if __name__ == "__main__":
    render()
