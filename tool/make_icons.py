"""Draws Algory's icons (a block, a diamond and a block joined by lines). Needs Pillow."""
from PIL import Image, ImageDraw

BG = (59, 91, 219)
FG = (255, 255, 255)

def icon(size, maskable=False, path=None):
    s = 4  # supersampling
    W = size * s
    im = Image.new("RGBA", (W, W), BG + (255,) if maskable else (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if not maskable:
        d.rounded_rectangle([0, 0, W - 1, W - 1], radius=W * 0.22, fill=BG)
    k = W / 26 * (0.72 if maskable else 1.0)
    o = (W - 26 * k) / 2
    P = lambda x, y: (o + x * k, o + y * k)
    lw = max(1, int(1.8 * k))
    d.rounded_rectangle([*P(7, 3.5), *P(19, 9)], radius=2.7 * k, fill=FG)
    d.line([P(13, 9), P(13, 11.5)], fill=FG, width=lw)
    d.polygon([P(13, 11), P(19, 14.8), P(13, 18.6), P(7, 14.8)], fill=FG)
    d.line([P(13, 18.4), P(13, 20.5)], fill=FG, width=lw)
    d.rectangle([*P(8.5, 20.3), *P(17.5, 23.3)], fill=FG)
    im = im.resize((size, size), Image.LANCZOS)
    im.save(path)

icon(192, path="web/icons/Icon-192.png")
icon(512, path="web/icons/Icon-512.png")
icon(192, True, "web/icons/Icon-maskable-192.png")
icon(512, True, "web/icons/Icon-maskable-512.png")
icon(180, True, "web/icons/apple-touch-icon.png")
icon(64, path="web/favicon.png")
