# Kustdesk's own app icon: a PC screen with a pointer above a trackpad with LEFT/RIGHT buttons.
#   python kustdesk/make_icons.py flutter/android/app/src/main/res [--preview <dir>]
# Writes every launcher, adaptive, themed (monochrome) and notification icon size Android uses.
import argparse
import os

from PIL import Image, ImageDraw

TILE = (19, 78, 74)        # #134E4A, also ic_launcher_background
SCREEN = (45, 212, 191)
SCREEN_IN = (20, 120, 110)
PAD = (226, 232, 240)
BTN = (148, 163, 184)
WHITE = (255, 255, 255, 255)
CLEAR = (0, 0, 0, 0)

# Shapes in a 1024-unit design space; the content box is x 212-812, y 160-864.
BOX = (212, 160, 812, 864)
POINTER = [(0, 0), (0, 150), (38, 114), (66, 176), (92, 164), (64, 104), (114, 104)]
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
SS = 4  # supersampling factor


def draw_content(d, scale, ox, oy, mono=False):
    """Draw the screen, pointer, trackpad and buttons; mono cuts the details out instead of colouring them."""
    def box(x0, y0, x1, y1):
        return [ox + x0 * scale, oy + y0 * scale, ox + x1 * scale, oy + y1 * scale]

    fg = WHITE if mono else None
    d.rounded_rectangle(box(212, 160, 812, 508), radius=40 * scale, fill=fg or SCREEN)
    d.rounded_rectangle(box(240, 188, 784, 480), radius=24 * scale, fill=CLEAR if mono else SCREEN_IN)
    d.polygon([(ox + (466 + x) * scale, oy + (252 + y) * scale) for x, y in POINTER], fill=WHITE)
    d.rounded_rectangle(box(212, 544, 812, 728), radius=36 * scale, fill=fg or PAD)
    d.ellipse(box(478, 602, 546, 670), fill=CLEAR if mono else TILE)
    d.rounded_rectangle(box(212, 764, 488, 864), radius=28 * scale, fill=fg or BTN)
    d.rounded_rectangle(box(536, 764, 812, 864), radius=28 * scale, fill=fg or BTN)


def render(px, background, content_px, mono=False):
    """Content scaled so its box's diagonal is content_px, centred on a px-sized canvas."""
    n = px * SS
    im = Image.new("RGBA", (n, n), CLEAR)
    d = ImageDraw.Draw(im)
    if background == "square":
        d.rounded_rectangle([0, 0, n - 1, n - 1], radius=n * 224 / 1024, fill=TILE)
    elif background == "circle":
        d.ellipse([0, 0, n - 1, n - 1], fill=TILE)
    w, h = BOX[2] - BOX[0], BOX[3] - BOX[1]
    scale = content_px * SS / (w * w + h * h) ** 0.5
    ox = (n - w * scale) / 2 - BOX[0] * scale
    oy = (n - h * scale) / 2 - BOX[1] * scale
    draw_content(d, scale, ox, oy, mono)
    return im.resize((px, px), Image.LANCZOS)


def write_android(res):
    for name, k in DENSITIES.items():
        folder = os.path.join(res, f"mipmap-{name}")
        legacy, adaptive, status = round(48 * k), round(108 * k), round(24 * k)
        # Legacy icons fill the tile like the design; adaptive ones keep to the 66 dp safe circle.
        render(legacy, "square", legacy * 925 / 1024).save(os.path.join(folder, "ic_launcher.png"))
        render(legacy, "circle", legacy * 0.84).save(os.path.join(folder, "ic_launcher_round.png"))
        render(adaptive, None, adaptive * 62 / 108).save(os.path.join(folder, "ic_launcher_foreground.png"))
        render(adaptive, None, adaptive * 62 / 108, mono=True).save(
            os.path.join(folder, "ic_launcher_monochrome.png"))
        render(status, None, status * 22 / 24, mono=True).save(os.path.join(folder, "ic_stat_logo.png"))


def write_preview(out):
    os.makedirs(out, exist_ok=True)
    for px in (512, 1024):
        render(px, "square", px * 925 / 1024).save(os.path.join(out, f"kustdesk-icon-{px}.png"))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("res", help="Android res folder, e.g. flutter/android/app/src/main/res")
    ap.add_argument("--preview", help="also write 512 and 1024 px PNGs (store and listing icons) here")
    a = ap.parse_args()
    write_android(a.res)
    if a.preview:
        write_preview(a.preview)
    print("icons written")
