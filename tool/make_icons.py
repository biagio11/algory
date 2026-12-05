"""Draws Algory's icons from the same 16x16 pixel grid as the app logo
(lib/ui/widgets/logo.dart), in the default "Ocean" palette. Needs Pillow."""
import colorsys

from PIL import Image, ImageDraw

GRID = [
    '................',
    '....oooooooo....',
    '....owwwwwwo....',
    '....oooooooo....',
    '.......aa.......',
    '......oddo......',
    '.....oldddo.....',
    '....oldddddo....',
    '.aaoddddddddoaa.',
    '.a..oddddddo..a.',
    '.a...oddddo...a.',
    '.a....oddo....a.',
    '.a.....oo.....a.',
    'oooo........oooo',
    'owwo........owwo',
    'oooo........oooo',
]

SHIFT = (212 - 139) / 360  # base green -> Ocean, like Look.tone()


def tone(hexc):
    r, g, b = (int(hexc[i:i + 2], 16) / 255 for i in (0, 2, 4))
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    r, g, b = colorsys.hls_to_rgb((h + SHIFT) % 1, l, s)
    return (round(r * 255), round(g * 255), round(b * 255), 255)


PAL = {
    'o': tone('1C7A3A'),
    'd': tone('2EAA4A'),
    'l': tone('8CFF96'),
    'a': tone('8CFF96'),
    'w': tone('D3F8DA'),
}
BG = tone('0B2414')


def icon(size, maskable=False, path=None):
    s = 8
    W = size * s
    im = Image.new('RGBA', (W, W), BG if maskable else (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if not maskable:
        d.rounded_rectangle([0, 0, W - 1, W - 1], radius=W * 0.22, fill=BG)
    cells = 16 + (10 if maskable else 5)  # padding around the grid
    px = W / cells
    off = (W - 16 * px) / 2
    for y, row in enumerate(GRID):
        for x, ch in enumerate(row):
            c = PAL.get(ch)
            if c:
                d.rectangle([off + x * px, off + y * px, off + (x + 1) * px - 1, off + (y + 1) * px - 1], fill=c)
    im = im.resize((size, size), Image.LANCZOS)
    im.save(path)


icon(192, path='web/icons/Icon-192.png')
icon(512, path='web/icons/Icon-512.png')
icon(192, True, 'web/icons/Icon-maskable-192.png')
icon(512, True, 'web/icons/Icon-maskable-512.png')
icon(180, True, 'web/icons/apple-touch-icon.png')
icon(64, path='web/favicon.png')
