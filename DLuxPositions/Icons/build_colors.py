"""Optional DLux Positions color set. Run beside build_icons.py with Python and Pillow.

The original generator, presets, and two-state files stay intact. The archive
contains the same 321 filenames in a single DLuxPositions media folder.
"""
from io import BytesIO
from math import radians, sin
from zipfile import ZipFile, ZIP_DEFLATED

from PIL import Image, ImageChops, ImageDraw, ImageFont, PngImagePlugin

import build_icons as base


ROOT = base.root
ARCHIVE = ROOT / "DLuxPositions_Color.zip"
SIZE = (256, 256)
STATES = (None, "Off", "On")
DIRECTIONS = {"FarL": "Left", "Left": "Left", "Ctr": "Ctr", "Right": "Right", "FarR": "Right"}
ANGLES = dict(FarL=-44, Left=-28, Ctr=0, Right=28, FarR=44)
LEVELS = ("High", "Mid", "Low")
# Pool and Off on dark backgrounds, On on white.
COLORS = {
    "Left":  ("#41bcff", "#0074c7"),
    "Ctr":   ("#41e7af", "#007d56"),
    "Right": ("#ff68b1", "#c11971"),
    "High":  ("#ffdb47", "#b47a00"),
    "Mid":   ("#ba9aff", "#7734ce"),
    "Low":   ("#ff7953", "#cf3718"),
}
SRGB = PngImagePlugin.PngInfo()
SRGB.add(b"sRGB", b"\x00")
INNER = base.circle(121)
ALPHA = base.circle(124).resize(SIZE, Image.Resampling.BOX)
WHITE = Image.new("RGBA", INNER.size, "white")
BLACK = Image.new("RGBA", INNER.size, "#55606b")
BLACK.paste("black", (0, 0, *INNER.size), INNER)


def calibration(key, colors):
    # Preserve the amber crosshair and beam. Intermediate tilts use both colors.
    if key.startswith("Pan"):
        direction = {"L": "Left", "R": "Right", "FarL": "Left", "FarR": "Right", "Ctr": "Ctr"}
        marks = (direction[key[3:]],)
    else:
        tilt = key[4:]
        marks = {"MidHigh": ("Mid", "High"), "LowMid": ("Low", "Mid")}.get(tilt, (tilt,))
    width = 96 / len(marks)
    for i, mark in enumerate(marks):
        base.box(80 + i*width, 7, width, 14, colors[mark], 2)


def direction_bar(key, color):
    # Reuse the truss positions from the original seven-head look.
    shift = -76 * sin(radians(ANGLES[key]))
    pitch = min(30, (222 - 2*abs(shift))/6)
    middle = 128 + shift
    base.box(middle-3*pitch-13, 7, 6*pitch+26, 14, color, 3)
    for i in range(-3, 4):
        base.box(middle+i*pitch-7, 23, 14, 12, color, 3)


def height_bars(level, compact, color):
    # Remove only the source badge, then set all three bars below the longest
    # crossed beams. Tuck the stack inward on the circular buttons.
    right = 198 if compact else 244
    for i in range(3):
        base.box(178 if compact else 218, 195 + i*16, 26, 11, (0, 0, 0, 0))
    for i, step in enumerate(LEVELS):
        y = 201 + 15*i
        if step == level:
            base.box(right-47, y, 47, 13, color, 3)
        else:
            base.box(right-26, y+2, 26, 9, base.dim, 2)


def render(name, state):
    # Add the markings at source resolution before the original downsample.
    art = base.artwork(name, state)
    key, *attrs = name[3:-4].split("_")
    colors = {k: pair[state == "On"] for k, pair in COLORS.items()}
    if key == "Cal":
        calibration(attrs[0], colors)
    elif key != "Home":
        if key in DIRECTIONS:
            direction_bar(key, colors[DIRECTIONS[key]])
        level = attrs[0]
        height_bars(level, bool(state), colors[level])

    if not state:
        return art.resize(SIZE, Image.Resampling.LANCZOS)
    assert ImageChops.subtract(art.getchannel("A"), INNER).getbbox() is None, name
    result = Image.alpha_composite(WHITE if state == "On" else BLACK, art)
    result = result.resize(SIZE, Image.Resampling.LANCZOS)
    result.putalpha(ALPHA)
    return result


def build():
    assert len(set(base.names)) == 107
    seen = set()
    tiles = {}
    with ZipFile(ARCHIVE, "w", ZIP_DEFLATED) as z:
        for name in base.names:
            for state in STATES:
                file = base.state_name(name, state) if state else name
                pic = render(name, state)
                assert pic.mode == "RGBA" and pic.size == SIZE
                if state:
                    assert pic.getchannel("A").tobytes() == ALPHA.tobytes()
                else:
                    x, y, right, bottom = pic.getbbox()
                    assert min(x, y, 256-right, 256-bottom) > 0, file
                data = BytesIO()
                pic.save(data, format="PNG", pnginfo=SRGB)
                z.writestr("DLuxPositions/" + file, data.getvalue())
                seen.add(data.getvalue())
                tiles[name[3:-4], state] = pic.resize((64, 64), Image.Resampling.LANCZOS)
    with ZipFile(ARCHIVE) as z:
        assert z.testzip() is None and len(z.namelist()) == len(seen) == 321
    return tiles


def font(size, bold):
    for face in (("segoeuib.ttf", "DejaVuSans-Bold.ttf", "arialbd.ttf") if bold else
                 ("segoeui.ttf", "DejaVuSans.ttf", "arial.ttf")):
        try:
            return ImageFont.truetype(face, size)
        except OSError:
            continue
    return ImageFont.load_default(size=size)


def preview(tiles):
    sheet = Image.new("RGB", (1300, 712), "#1a1d21")
    d = ImageDraw.Draw(sheet)
    white, grey = "#f1f3f5", "#adb6bf"

    def label(x, y, text, size=17, color=white, bold=False, anchor="lm"):
        d.text((x, y), text, font=font(size, bold), fill=color, anchor=anchor)

    def trio(key, x, y, original=False):
        for s, dx in zip(STATES, (-72, 0, 72)):
            if original:
                file = f"DP_{key}.png"
                path = base.states / base.state_name(file, s) if s else base.out / file
                with Image.open(path) as src:
                    pic = src.resize((64, 64), Image.Resampling.LANCZOS)
            else:
                pic = tiles[key, s]
            sheet.paste(pic, (x+dx-32, y-32), pic)

    label(34, 40, "DLux Positions", 32, bold=True)
    label(34, 79, "Truss color shows house direction. The longer bar marks the height.", 17, grey)
    label(1266, 42, "64 px     /     Preset, Off, On", 17, grey, anchor="rm")
    for y in (112, 457):
        d.line((34, y, 1266, y), fill="#3b424b")
    xs = [237 + 230*j for j in range(5)]
    for i, level in enumerate(LEVELS):
        y = 211 + i*92
        label(34, y, level, 19, COLORS[level][0], True)
    for x, direction, title in zip(xs, DIRECTIONS, ("Far left", "Left", "Center", "Right", "Far right")):
        label(x, 144, title, 18, COLORS[DIRECTIONS[direction]][0], True, "mm")
        for i, level in enumerate(LEVELS):
            trio(f"{direction}_{level}", x, 211+i*92)
    label(34, 553, "Original", 17, grey)
    label(34, 645, "Color", 17, white, True)
    examples = [("Left_High", "Left high"), ("Ctr_Mid", "Center mid"), ("Right_Low", "Right low"),
                ("FanOut_High_Wide", "Wide fan high"), ("Cal_PanR", "Pan right calibration")]
    for x, (key, title) in zip(xs, examples):
        label(x, 490, title, 16, grey, True, "mm")
        trio(key, x, 553, original=True)
        trio(key, x, 645)
    sheet.save(ROOT / "_preview_color.png", pnginfo=SRGB)


if __name__ == "__main__":
    preview(build())
    print(f"Verified 107 presets and 214 state icons in {ARCHIVE.name}")
