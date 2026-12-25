"""像素畫小工具：只用 Sweetie 16，一點就是一點。"""
import math
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = dict(k="1a1c2c", p="5d275d", r="b13e53", o="ef7d57", y="ffcd75", l="a7f070", g="38b764", t="257179", n="29366f",
           b="3b5dc9", B="41a6f6", c="73eff7", w="f4f4f4", s="94b0c2", d="566c86", D="333c57", K="03050c")
RGBA = {k: tuple(bytes.fromhex(v)) + (255,) for k, v in PAL.items()}
BACK = {v: k for k, v in RGBA.items()}


def new(w, h):
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def art(text):
    rows = text.strip("\n").split("\n")
    im = new(max(map(len, rows)), len(rows))
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in RGBA:
                im.putpixel((x, y), RGBA[ch])
    return im


def load(name):
    return Image.open(ROOT / "assets" / name).convert("RGBA")


def dot(im, x, y, ch):
    x, y = int(x), int(y)
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), RGBA[ch] if ch != "." else (0, 0, 0, 0))


def at(im, x, y):
    if 0 <= x < im.width and 0 <= y < im.height:
        c = im.getpixel((int(x), int(y)))
        return BACK.get(c, ".") if c[3] else "."
    return "."


def rect(im, x, y, w, h, ch):
    for j in range(h):
        for i in range(w):
            dot(im, x + i, y + j, ch)


def fill(im, inside, color):
    """inside(x, y) 為真的點，用 color(x, y) 上色"""
    for y in range(im.height):
        for x in range(im.width):
            if inside(x, y):
                c = color(x, y) if callable(color) else color
                if c:
                    dot(im, x, y, c)


def put(im, top, pos):
    im.alpha_composite(top, (int(pos[0]), int(pos[1])))
    return im


def flip(im):
    return im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)


def turn(im):
    return im.transpose(Image.Transpose.FLIP_TOP_BOTTOM)


def swap(im, table):
    out = im.copy()
    look = {RGBA[a]: (RGBA[b] if b != "." else (0, 0, 0, 0)) for a, b in table.items()}
    px = out.load()
    for y in range(im.height):
        for x in range(im.width):
            if px[x, y] in look:
                px[x, y] = look[px[x, y]]
    return out


def outline(im, ch):
    """外面描一圈"""
    out = new(im.width + 2, im.height + 2)
    put(out, im, (1, 1))
    src = out.copy()
    for y in range(out.height):
        for x in range(out.width):
            if at(src, x, y) == "." and any(at(src, x + a, y + b) != "." for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                dot(out, x, y, ch)
    return out


def hash2(x, y):
    v = (x * 374761393 + y * 668265263) & 0xffffffff
    v = ((v ^ (v >> 13)) * 1274126177) & 0xffffffff
    return ((v ^ (v >> 16)) & 0xffff) / 65535
