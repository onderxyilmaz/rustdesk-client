#!/usr/bin/env python3
"""CorpayssDesk: derive every icon and logo asset from res/corpayss/corpayss-logo.png.

The source is the Corpayss wordmark: the square diamond mark on the left, white
"corpayss" lettering to the right, transparent background. Run from the repo root:

    python res/corpayss/gen_icons.py

Needs Pillow. Rewrites the files listed in OUTPUTS below; nothing else.
"""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "res" / "corpayss" / "corpayss-logo.png"

ICO_SIZES = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]
# Dark grey for the lettering on light backgrounds; the mark keeps its colours.
LIGHT_TEXT_RGB = (31, 31, 31)
# Scale of the mark inside its square canvas (leaves the usual icon breathing room).
MARK_FILL = 0.86


def split_mark_and_text(im: Image.Image):
    """Return (mark, text) crops. The mark ends at the first fully transparent column."""
    alpha = im.getchannel("A")
    w, h = im.size
    px = alpha.load()
    empty = [all(px[x, y] == 0 for y in range(h)) for x in range(w)]
    mark_end = empty.index(True)
    text_start = mark_end
    while text_start < w and empty[text_start]:
        text_start += 1
    mark = im.crop((0, 0, mark_end, h))
    mark = mark.crop(mark.getchannel("A").getbbox())
    return mark, text_start


def square_icon(mark: Image.Image, size: int) -> Image.Image:
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    target = int(size * MARK_FILL)
    scale = min(target / mark.width, target / mark.height)
    resized = mark.resize(
        (max(1, round(mark.width * scale)), max(1, round(mark.height * scale))),
        Image.LANCZOS,
    )
    canvas.alpha_composite(
        resized, ((size - resized.width) // 2, (size - resized.height) // 2)
    )
    return canvas


def save_ico(mark: Image.Image, path: Path, sizes):
    base = square_icon(mark, max(sizes))
    base.save(path, format="ICO", sizes=[(s, s) for s in sizes])


def recolor_text(im: Image.Image, text_start: int, rgb) -> Image.Image:
    """Copy of `im` with every near-white pixel right of the mark set to `rgb`."""
    out = im.copy()
    px = out.load()
    for x in range(text_start, out.width):
        for y in range(out.height):
            r, g, b, a = px[x, y]
            if a and r > 200 and g > 200 and b > 200:
                px[x, y] = (rgb[0], rgb[1], rgb[2], a)
    return out


def scaled_logo(im: Image.Image, width: int) -> Image.Image:
    im = im.crop(im.getchannel("A").getbbox())
    return im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)


def main():
    src = Image.open(SRC).convert("RGBA")
    mark, text_start = split_mark_and_text(src)

    outputs = []

    def png(rel, image):
        path = ROOT / rel
        image.save(path, format="PNG", optimize=True)
        outputs.append(rel)

    # Square app icon (Rust winres, portable packer, MSI, Flutter runner, tray).
    icon_1024 = square_icon(mark, 1024)
    png("res/icon.png", icon_1024)
    png("res/mac-icon.png", icon_1024)
    png("res/128x128@2x.png", square_icon(mark, 256))
    for s in (32, 64, 128):
        png(f"res/{s}x{s}.png", square_icon(mark, s))
    png("flutter/assets/icon.png", square_icon(mark, 256))
    for rel in (
        "res/icon.ico",
        "flutter/windows/runner/resources/app_icon.ico",
        "flutter/assets/icon.ico",
    ):
        save_ico(mark, ROOT / rel, ICO_SIZES)
        outputs.append(rel)
    save_ico(mark, ROOT / "res/tray-icon.ico", [16, 32])
    outputs.append("res/tray-icon.ico")

    # macOS app bundle icon (flutter/macos/Runner/Info.plist CFBundleIconFile).
    icns = ROOT / "flutter/macos/Runner/AppIcon.icns"
    icon_1024.save(icns, format="ICNS", sizes=[(s, s) for s in (16, 32, 64, 128, 256, 512, 1024)])
    outputs.append("flutter/macos/Runner/AppIcon.icns")

    # macOS menu-bar icon: a template image, so only the alpha channel matters
    # (src/tray.rs embeds the dark one). 2x of a 22pt status item.
    tray = Image.new("RGBA", (44, 44), (0, 0, 0, 0))
    tray.putalpha(square_icon(mark, 44).getchannel("A"))
    png("res/mac-tray-dark-x2.png", tray)
    png("res/mac-tray-light-x2.png", tray)

    # Home-screen logo: the dark-theme variant is the source (white lettering);
    # the light-theme variant gets dark lettering. logo.png is the fallback.
    dark = scaled_logo(src, 900)
    light = scaled_logo(recolor_text(src, text_start, LIGHT_TEXT_RGB), 900)
    png("flutter/assets/logo_dark.png", dark)
    png("flutter/assets/logo_light.png", light)
    png("flutter/assets/logo.png", light)

    for rel in outputs:
        print(rel)


if __name__ == "__main__":
    main()
