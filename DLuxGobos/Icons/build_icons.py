"""Build the DLux Gobos console PNGs, 64 px proof and media ZIP.

Run with Python 3.10+ and Pillow 10.1+ from any directory. No source PNGs needed.
"""
from math import cos, radians, sin
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont, ImageOps, PngImagePlugin

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "DLuxGobos"
SIZE, S = 256, 4
CANVAS = (SIZE * S,) * 2
CENTER, R = (128, 128), 86
CREAM, STEEL, SLATE = "#fff5dc", "#929da7", "#55606b"
DARK, AMBER, OCHRE = "#1a1d21", "#ffb438", "#c8780a"
CLEAR = (0, 0, 0, 0)
# Background, light, hardware, secondary, motion
OFF = ("#000000", CREAM, STEEL, SLATE, AMBER)
ON = ("#ffffff", DARK, SLATE, "#c5cbd1", OCHRE)
ROW = (CLEAR, SLATE, SLATE, CLEAR, CREAM)
SPEEDS = ("Slow", "Med", "Fast")
RATES = ("Spin", "GoboRot", "PrismRot")
TARGETS = ("Open", "G1", "G2", "Shutter")
ROWS = ("Gobo1", "Gobo2", "Anim", "Prism", "GoboRot", "PrismRot", "Focus")
SRGB = PngImagePlugin.PngInfo()
SRGB.add(b"sRGB", b"\x00")


def polar(origin, radius, degrees):
    a = radians(degrees)
    return origin[0] + radius * cos(a), origin[1] + radius * sin(a)


def px(point):
    return tuple(round(v * S) for v in point)


def bounds(center, rx, ry=None):
    x, y = center
    ry = rx if ry is None else ry
    return (*px((x - rx, y - ry)), round((x + rx) * S) - 1, round((y + ry) * S) - 1)


def disc(d, center, radius, color):
    d.ellipse(bounds(center, radius), fill=color)


def poly(d, points, color):
    d.polygon([px(p) for p in points], fill=color)


def stroke(d, points, color, width):
    d.line([px(p) for p in points], fill=color, width=round(width * S), joint="curve")


def curve(a, b, c, end):
    for i in range(65):
        t = i / 64
        u = 1 - t
        yield tuple(u**3 * x + 3*u*u*t * y + 3*u*t*t * z + t**3 * w
                    for x, y, z, w in zip(a, b, c, end))


def wheel(d, palette, radius):
    bg, light, metal, secondary, _ = palette
    disc(d, CENTER, radius, metal)
    for i in range(6):
        p = polar(CENTER, radius * 0.65, -90 + 60 * i)
        disc(d, p, radius * 0.255, bg)
        disc(d, p, radius * 0.207, (CREAM if palette == ROW else light) if i == 0 else secondary)
    disc(d, CENTER, radius * 0.112, bg)


def gobo(d, palette, radius):
    # Unequal swept cutouts give the projected pattern a clear orientation.
    bg, light, *_ = palette
    disc(d, CENTER, radius, light)
    blade = [*curve((-0.1, -0.08), (-0.48, -0.59), (0.14, -1.01), (0.57, -0.54)),
             *curve((0.57, -0.54), (0.12, -0.66), (0.38, -0.12), (-0.1, -0.08))]
    for angle, length in ((-18, 1.05), (102, 0.82), (222, 1)):
        a = radians(angle)
        k = radius * length
        poly(d, [(128 + k*(x*cos(a) - y*sin(a)), 128 + k*(y*cos(a) + x*sin(a)))
                 for x, y in blade], bg)


def prism(d, palette, radius):
    bg, light, metal, *_ = palette
    k = radius / R
    centers = [polar((128, 128 + 4*k), 39*k, a) for a in (-90, 30, 150)]
    for p in centers:
        disc(d, p, 49*k, light)
    # Show one edge at each overlap. The other edge passes behind the next spot.
    for p, direction in zip(centers, (-90, 30, 150)):
        stroke(d, [polar(p, 52*k, direction+i) for i in range(96, 181)], bg, 6*k)
    for size, color in [(51, light), (43, CREAM if palette == ROW else metal), (22, bg)]:
        poly(d, [polar((128, 128+4*k), size*k, a) for a in (-90, 30, 150)], color)


def shutter(d, palette):
    bg, light, metal, *_ = palette
    disc(d, CENTER, R, metal)
    corners = [polar(CENTER, 70, 33 + i*90) for i in range(4)]
    for i, p in enumerate(corners):
        stroke(d, [p, polar(p, 58, 78 + i*90)], bg, 5)
    poly(d, corners, light)


def arrow(d, color, *, ticks=0):
    # The same arc serves every rate. Head and ticks stay inside the black rim.
    double = ticks == 0
    track, width = (108, 6) if double else (104, 12)
    first, last = (-128, -52) if double else (-110, -17)
    stroke(d, [polar(CENTER, track, a) for a in range(first, last+1)], color, width)
    for angle, sign in ([(first, -1), (last, 1)] if double else [(last, 1)]):
        half, sweep = (10, 12) if double else (15, 17)
        poly(d, [polar(CENTER, track-half, angle-sign),
                 polar(CENTER, track+half, angle-sign),
                 polar(CENTER, track, angle+sign*sweep)], color)
    for j in range(ticks):
        a = first - 11 - 12*j
        stroke(d, [polar(CENTER, track-10, a), polar(CENTER, track+10, a)], color, 11)


def badge(d, count, row=False, on=False):
    for a in (137, 121)[:count]:
        pos = polar(CENTER, 107 if row else 104, a)
        disc(d, pos, 15, CLEAR if row else (ON if on else OFF)[0])
        disc(d, pos, 11 if row else 10, DARK if on else CREAM)


def pause(d, palette):
    d.rounded_rectangle(bounds((198, 198), 21, 21), radius=8*S, fill=palette[0])
    for x in (189, 207):
        d.rounded_rectangle(bounds((x, 198), 5.5, 14.5), radius=2*S, fill=palette[4])


def animation(d):
    disc(d, CENTER, 103, SLATE)
    for a in range(0, 360, 15):
        start, end = polar(CENTER, 25, a), polar(CENTER, 95, a+37)
        stroke(d, curve(start, polar(CENTER, 52, a), polar(CENTER, 75, a+18), end), CLEAR, 4)
    disc(d, CENTER, 14, CREAM)
    disc(d, CENTER, 7, CLEAR)


def lens(d):
    # Collimated light enters a biconvex lens from the left.
    for y in (65, 128, 191):
        stroke(d, [(21, y), (68, y)], CREAM, 7)
        stroke(d, [(119, y), (231, 128)], CREAM, 7)
    disc(d, (231, 128), 7, CREAM)
    poly(d, [*curve((94, 24), (48, 64), (48, 192), (94, 232)),
             *curve((94, 232), (140, 192), (140, 64), (94, 24))], SLATE)
    stroke(d, curve((91, 55), (77, 81), (77, 113), (77, 128)), CREAM, 5)


def row_icon(key):
    pic = Image.new("RGBA", CANVAS)
    d = ImageDraw.Draw(pic)
    if key in ("Gobo1", "Gobo2"):
        wheel(d, ROW, 99)
        badge(d, int(key[-1]), row=True)
    elif key == "Anim":
        animation(d)
    elif key == "Focus":
        lens(d)
    else:
        rotated = key.endswith("Rot")
        symbol = gobo if key == "GoboRot" else prism
        symbol(d, ROW, 92 if rotated else 104)
        if rotated:
            arrow(d, CREAM)
    return pic.resize((SIZE, SIZE), Image.Resampling.LANCZOS)


def circle(radius):
    mask = Image.new("L", CANVAS)
    disc(ImageDraw.Draw(mask), CENTER, radius, 255)
    return mask


# Match DLux Positions down to the coverage of the outermost pixels.
ALPHA = circle(124).resize((SIZE, SIZE), Image.Resampling.BOX)
INSIDE = circle(121)
ART_LIMIT = circle(120)


def button(key, palette):
    bg, light, _, _, motion = palette
    pic = Image.new("RGB", CANVAS, bg)
    d = ImageDraw.Draw(pic)
    kind, *parts = key.split("_")
    target = parts[0] if kind == "Focus" else kind
    if target == "Open":
        disc(d, CENTER, R, light)
    elif target == "Spin":
        wheel(d, palette, R)
    elif target in ("PrismIn", "PrismRot"):
        prism(d, palette, R)
    elif target == "Shutter":
        shutter(d, palette)
    elif target in ("G1", "G2", "GoboRot"):
        gobo(d, palette, R)
    else:
        raise ValueError(key)

    if kind == "Focus" and parts[1] == "Soft":
        pic = pic.filter(ImageFilter.GaussianBlur(S * R * 0.075))
        d = ImageDraw.Draw(pic)
    if target in ("G1", "G2"):
        badge(d, int(target[-1]), on=palette == ON)
    if kind in RATES:
        if parts == ["Stop"]:
            pause(d, palette)
        else:
            arrow(d, motion, ticks=1 + SPEEDS.index(parts[1]))

    # Keep art separate from the 3 px inactive rim. Never mask a clipped badge.
    outside = ImageChops.difference(pic, Image.new("RGB", CANVAS, bg))
    outside.paste((0, 0, 0), (0, 0, *CANVAS), ART_LIMIT)
    assert outside.getbbox() is None, f"{key} exceeds the safe area"
    if palette == OFF:
        pic = Image.composite(pic, Image.new("RGB", CANVAS, SLATE), INSIDE)
    pic = pic.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    pic.putalpha(ALPHA)
    return pic


def build():
    icons = {}
    keys = ["Open", "PrismIn", "GoboRot_Stop", "PrismRot_Stop"]
    keys += [f"Focus_{target}_{edge}" for target in TARGETS for edge in ("Sharp", "Soft")]
    keys += [f"{family}_CW_{speed}" for family in RATES for speed in SPEEDS]
    for key in keys:
        for state, colors in [("Off", OFF), ("On", ON)]:
            name = f"DG_{key}_{state}.png"
            icons[name] = button(key, colors)
            if "_CW_" in name:
                icons[name.replace("_CW_", "_CCW_")] = ImageOps.mirror(icons[name])
    for row in ROWS:
        icons[f"DG_Row_{row}.png"] = row_icon(row)
    return icons


def font(size, bold=False):
    for face in (("segoeuib.ttf", "DejaVuSans-Bold.ttf", "arialbd.ttf") if bold else
                 ("segoeui.ttf", "DejaVuSans.ttf", "arial.ttf")):
        try:
            return ImageFont.truetype(face, size)
        except OSError:
            continue
    return ImageFont.load_default(size=size)


def preview(icons):
    w, h = 1300, 800
    sheet = Image.new("RGB", (w, h), DARK)
    d = ImageDraw.Draw(sheet)
    grey, white, rule = "#adb6bf", "#f1f3f5", "#3b424b"

    def label(x, y, text, sz=16, color=white, bold=False, anchor="lm"):
        d.text((x, y), text, font=font(sz, bold), fill=color, anchor=anchor)

    def tile(x, y, filename):
        small = icons[filename].resize((64, 64), Image.Resampling.LANCZOS)
        sheet.paste(small, (x-32, y-32), small)

    def pair(x, y, key):
        tile(x-35, y, f"DG_{key}_Off.png")
        tile(x+35, y, f"DG_{key}_On.png")

    label(34, 40, "DLux Gobos", 32, bold=True)
    label(w-34, 41, "64 px     /     Off on the left, On on the right", 17, grey, anchor="rm")
    for y in (80, 395, 630):
        d.line((34, y, w-34, y), fill=rule)
    label(34, 111, "Motion", 19, AMBER, True)
    for i, heading in enumerate(["Wheel spin", "Gobo rotate", "Prism rotate"]):
        label(34, 176 + 80*i, heading, 17)
    for j, col in enumerate([f"{direction}_{s}" for direction in ("CW", "CCW") for s in SPEEDS] + ["Stop"]):
        x = 228 + j*161
        label(x, 111, col.replace("_", "   "), 15, grey, True, "mm")
        for i, family in enumerate(RATES):
            if i == 0 and col == "Stop":
                label(x, 176, "—", 18, SLATE, anchor="mm")
            else:
                pair(x, 176 + i*80, f"{family}_{col}")
    for x in (630, 1113):
        d.line((x, 102, x, 368), fill=rule)

    label(34, 426, "Beam", 19, AMBER, True)
    d.line((372, 417, 372, 606), fill=rule)
    label(418, 426, "Focus", 19, AMBER, True)
    for i, title in enumerate(("Open", "Gobo 1", "Gobo 2", "Shutter")):
        label(610+190*i, 426, title, 15, grey, True, "mm")
    for j, edge in enumerate(("Sharp", "Soft")):
        y = 490+80*j
        label(34, y, ("Open", "Prism in")[j], 17)
        pair(228, y, ("Open", "PrismIn")[j])
        label(418, y, edge, 17)
        for i, target in enumerate(TARGETS):
            pair(610+190*i, y, f"Focus_{target}_{edge}")
    label(34, 702, "Row labels", 19, AMBER, True)
    for i, title in enumerate(("Gobo 1", "Gobo 2", "Animation", "Prism", "Gobo rotate", "Prism rotate", "Focus")):
        x = 228+161*i
        tile(x, 700, f"DG_Row_{ROWS[i]}.png")
        label(x, 756, title, 15, grey, anchor="mm")
    sheet.save(ROOT / "_preview_64.png", pnginfo=SRGB)


def verify(icons):
    assert len(icons) == 67
    assert {p.name for p in OUT.iterdir()} == set(icons)
    for name, src in icons.items():
        with Image.open(OUT / name) as png:
            assert png.size == (SIZE, SIZE) and png.mode == "RGBA" and png.info["srgb"] == 0, name
            assert png.tobytes() == src.tobytes(), name
            if name.startswith("DG_Row_"):
                x0, y0, x1, y1 = png.getbbox()
                assert min(x0, y0, SIZE-x1, SIZE-y1) >= 8, name
            else:
                assert png.getchannel("A").tobytes() == ALPHA.tobytes(), name
            if "_CCW_" in name:
                twin = icons[name.replace("_CCW_", "_CW_")]
                assert ImageOps.mirror(twin).tobytes() == png.tobytes(), name


def main():
    icons = build()
    OUT.mkdir(exist_ok=True)
    for name, pic in icons.items():
        pic.save(OUT / name, pnginfo=SRGB, optimize=True)
    verify(icons)
    preview(icons)
    archive = ROOT / "DLuxGobos_Icons.zip"
    with ZipFile(archive, "w", ZIP_DEFLATED) as z:
        for name in sorted(icons):
            z.write(OUT / name, "DLuxGobos/" + name)
    with ZipFile(archive) as z:
        assert z.testzip() is None and len(z.namelist()) == 67
    print("Verified 30 Off/On pairs, 18 mirrored direction pairs and 7 row labels.")


if __name__ == "__main__":
    main()

