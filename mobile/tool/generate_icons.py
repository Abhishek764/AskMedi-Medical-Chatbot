#!/usr/bin/env python3
"""Render every AskMedi app-icon file from docs/brand/askmedi-mark.svg.

    python mobile/tool/generate_icons.py

Writes the Android adaptive icon (vector foreground, monochrome and splash mark, background
colour), the legacy launcher PNGs, the iOS AppIcon set and launch image, the F-Droid store icon and
docs/brand/askmedi-app-icon.svg. Rerun it after changing the mark or the constants below.
Needs Python 3.9+ and Pillow, a tool dependency only: the app does not use it.
"""
import json
import math
import re
import xml.etree.ElementTree as ET
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
MARK_SVG = ROOT / "docs/brand/askmedi-mark.svg"
ICON_SVG = ROOT / "docs/brand/askmedi-app-icon.svg"
WEB_MARK = ROOT / "web/src/components/Layout.tsx"
RES = ROOT / "mobile/android/app/src/main/res"
IOS = ROOT / "mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset"
IOS_LAUNCH = ROOT / "mobile/ios/Runner/Assets.xcassets/LaunchImage.imageset"
STORE_ICON = ROOT / "mobile/fastlane/metadata/android/en-US/images/icon.png"

# The icon is composed on Android's 108 dp adaptive canvas. Launchers show the middle 72 dp and
# promise only the middle 66 dp circle, so a 44 dp mark keeps its square corner inside that circle.
CANVAS = 108
MARK_DP = 44
# The square bottom-left corner pulls the mark's mass left and down; this moves the mass back to
# the centre and a hair above it, where the eye expects it.
NUDGE_DP = (0.6, -0.9)
BACKGROUND = "#1D6B50"  # Palette.signal
GLYPH = "#FFFFFF"  # Palette.onSignal
# How much of the canvas a flat PNG shows: what a launcher mask shows, a little more on iOS,
# whose squircle sits closer to the edge.
LEGACY_VIEW = 72
IOS_VIEW = 80
LEGACY_PNGS = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
# The splash draws the whole canvas this big, as Android 12+ draws a splash icon, on both platforms.
SPLASH_PT = 240


def parse_path(d):
    """SVG path data (M L H V A Z, absolute and relative) to closed polygons."""
    tokens = re.findall(r"[MLHVAZmlhvaz]|-?(?:\d+\.?\d*|\.\d+)", d)
    polys, poly, i, cmd = [], [], 0, None
    x = y = 0.0

    def num():
        nonlocal i
        i += 1
        return float(tokens[i - 1])

    while i < len(tokens):
        if tokens[i].isalpha():
            cmd, i = tokens[i], i + 1
        rel, c = cmd.islower(), cmd.upper()
        if c == "Z":
            polys.append(poly)
            poly, cmd = [], None
            continue
        if c in "ML":
            nx, ny = num(), num()
            x, y = (x + nx, y + ny) if rel else (nx, ny)
            if c == "M":
                poly, cmd = [], "l" if rel else "L"
            poly.append((x, y))
        elif c == "H":
            x = x + num() if rel else num()
            poly.append((x, y))
        elif c == "V":
            y = y + num() if rel else num()
            poly.append((x, y))
        elif c == "A":
            rx, ry, phi, large, sweep, nx, ny = (num() for _ in range(7))
            nx, ny = (x + nx, y + ny) if rel else (nx, ny)
            poly.extend(arc(x, y, rx, ry, phi, bool(large), bool(sweep), nx, ny))
            x, y = nx, ny
    if poly:
        polys.append(poly)
    return polys


def arc(x1, y1, rx, ry, phi, large, sweep, x2, y2, step=math.pi / 64):
    """Points along an SVG elliptical arc (endpoint form, SVG spec F.6.5)."""
    cos, sin = math.cos(math.radians(phi)), math.sin(math.radians(phi))
    dx, dy = (x1 - x2) / 2, (y1 - y2) / 2
    px, py = cos * dx + sin * dy, -sin * dx + cos * dy
    scale = max(1.0, math.sqrt(px**2 / rx**2 + py**2 / ry**2))
    rx, ry = rx * scale, ry * scale
    num = max(0.0, rx**2 * ry**2 - rx**2 * py**2 - ry**2 * px**2)
    k = math.sqrt(num / (rx**2 * py**2 + ry**2 * px**2)) * (-1 if large == sweep else 1)
    cx_, cy_ = k * rx * py / ry, -k * ry * px / rx
    cx = cos * cx_ - sin * cy_ + (x1 + x2) / 2
    cy = sin * cx_ + cos * cy_ + (y1 + y2) / 2
    a1 = math.atan2((py - cy_) / ry, (px - cx_) / rx)
    a2 = math.atan2((-py - cy_) / ry, (-px - cx_) / rx)
    delta = a2 - a1
    if sweep and delta < 0:
        delta += 2 * math.pi
    elif not sweep and delta > 0:
        delta -= 2 * math.pi
    n = max(2, math.ceil(abs(delta) / step))
    pts = []
    for j in range(1, n + 1):
        t = a1 + delta * j / n
        ex, ey = rx * math.cos(t), ry * math.sin(t)
        pts.append((cos * ex - sin * ey + cx, sin * ex + cos * ey + cy))
    return pts


def read_mark():
    """The mark's path data and fill, and where it sits on the canvas: (d, fill, (tx, ty, s))."""
    path = next(ET.parse(MARK_SVG).getroot().iter("{http://www.w3.org/2000/svg}path"))
    d, fill = path.get("d"), path.get("fill")
    xs, ys = zip(*(p for poly in parse_path(d) for p in poly))
    s = MARK_DP / max(max(xs) - min(xs), max(ys) - min(ys))
    tx = CANVAS / 2 - s * (min(xs) + max(xs)) / 2 + NUDGE_DP[0]
    ty = CANVAS / 2 - s * (min(ys) + max(ys)) / 2 + NUDGE_DP[1]
    reach = max(math.hypot(tx + s * x - CANVAS / 2, ty + s * y - CANVAS / 2) for x, y in zip(xs, ys))
    assert reach <= 33, f"the mark reaches {reach:.1f} dp from the centre, past the 33 dp safe zone"
    return d, fill, (round(tx, 4), round(ty, 4), round(s, 6))


def supersample(size):
    return max(4, min(16, 4096 // size))


def glyph_mask(d, place, size, view):
    """Anti-aliased coverage of the mark at `size` px, showing the middle `view` dp of the canvas."""
    tx, ty, s = place
    ss = supersample(size)
    big = size * ss
    k = big / view
    off = (CANVAS - view) / 2
    acc = Image.new("1", (big, big), 0)
    for poly in parse_path(d):  # even-odd fill: each sub-path toggles coverage
        layer = Image.new("1", (big, big), 0)
        ImageDraw.Draw(layer).polygon([((tx + s * x - off) * k, (ty + s * y - off) * k) for x, y in poly], fill=1)
        acc = ImageChops.logical_xor(acc, layer)
    return acc.convert("L").resize((size, size), Image.BOX)


def rounded_square(size, inset, radius):
    """Coverage of a rounded square inset `inset` and with corner `radius`, both as fractions of size."""
    ss = supersample(size)
    big = size * ss
    m = Image.new("L", (big, big), 0)
    a, b = inset * big, big - inset * big - 1
    ImageDraw.Draw(m).rounded_rectangle((a, a, b, b), radius=radius * big, fill=255)
    return m.resize((size, size), Image.BOX)


def compose(mask, background, glyph, shape=None):
    """The icon as RGBA: background inside `shape` (everywhere if None), glyph where `mask` covers."""
    size = mask.size
    img = Image.new("RGBA", size, background)
    img.paste(Image.new("RGBA", size, glyph), (0, 0), mask)
    if shape is not None:
        img.putalpha(shape)
    return img


def legacy_png(d, place, size):
    return compose(glyph_mask(d, place, size, LEGACY_VIEW), BACKGROUND, GLYPH, rounded_square(size, 1 / 24, 0.2))


def vector(d, place, fill):
    tx, ty, s = place
    return f"""<?xml version="1.0" encoding="utf-8"?>
<!-- Generated by mobile/tool/generate_icons.py from docs/brand/askmedi-mark.svg. Do not edit. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="{CANVAS}dp"
    android:height="{CANVAS}dp"
    android:viewportWidth="{CANVAS}"
    android:viewportHeight="{CANVAS}">
    <group
        android:translateX="{tx}"
        android:translateY="{ty}"
        android:scaleX="{s}"
        android:scaleY="{s}">
        <path
            android:fillColor="{fill}"
            android:fillType="evenOdd"
            android:pathData="{d}" />
    </group>
</vector>
"""


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")
    print("wrote", path.relative_to(ROOT))


def save(img, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, optimize=True)
    print("wrote", path.relative_to(ROOT), f"{img.size[0]}x{img.size[1]} {img.mode}")


def main():
    d, mark_fill, place = read_mark()
    if d not in WEB_MARK.read_text(encoding="utf-8"):
        print(f"warning: {WEB_MARK.relative_to(ROOT)} draws a different mark than {MARK_SVG.relative_to(ROOT)}")

    write(RES / "drawable/ic_launcher_foreground.xml", vector(d, place, GLYPH))
    write(RES / "drawable/ic_launcher_monochrome.xml", vector(d, place, "#FFFFFFFF"))
    write(RES / "drawable/launch_mark.xml", vector(d, place, mark_fill))
    write(
        RES / "values/ic_launcher_background.xml",
        f"""<?xml version="1.0" encoding="utf-8"?>
<!-- Generated by mobile/tool/generate_icons.py. Do not edit. -->
<resources>
    <color name="ic_launcher_background">{BACKGROUND}</color>
</resources>
""",
    )
    write(
        RES / "mipmap-anydpi-v26/ic_launcher.xml",
        """<?xml version="1.0" encoding="utf-8"?>
<!-- Generated by mobile/tool/generate_icons.py. Do not edit. -->
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />
</adaptive-icon>
""",
    )
    for density, px in LEGACY_PNGS.items():
        save(legacy_png(d, place, px), RES / f"mipmap-{density}/ic_launcher.png")
    save(legacy_png(d, place, 512), STORE_ICON)

    sizes = {}
    for image in json.loads((IOS / "Contents.json").read_text(encoding="utf-8"))["images"]:
        sizes[image["filename"]] = round(float(image["size"].split("x")[0]) * int(image["scale"].rstrip("x")))
    for filename, px in sizes.items():
        save(compose(glyph_mask(d, place, px, IOS_VIEW), BACKGROUND, GLYPH).convert("RGB"), IOS / filename)
    for image in json.loads((IOS_LAUNCH / "Contents.json").read_text(encoding="utf-8"))["images"]:
        px = SPLASH_PT * int(image["scale"].rstrip("x"))
        mask = glyph_mask(d, place, px, CANVAS)
        save(compose(mask, mark_fill, mark_fill, shape=mask), IOS_LAUNCH / image["filename"])

    tx, ty, s = place
    write(
        ICON_SVG,
        f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {CANVAS} {CANVAS}"><title>AskMedi app icon</title>"""
        f"""<!-- Generated by mobile/tool/generate_icons.py from askmedi-mark.svg. Do not edit. -->"""
        f"""<rect width="{CANVAS}" height="{CANVAS}" fill="{BACKGROUND}"/>"""
        f"""<path transform="translate({tx} {ty}) scale({s})" fill="{GLYPH}" fill-rule="evenodd" d="{d}"/></svg>
""",
    )


if __name__ == "__main__":
    main()
