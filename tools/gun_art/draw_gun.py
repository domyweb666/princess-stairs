#!/usr/bin/env python3
"""往下開槍原型補畫的像素圖：原版沒有的東西才在這裡畫。用法：python3 tools/gun_art/draw_gun.py
規矩照原版：只用 Sweetie 16 十六色、不透明、一點就是一點（遊戲裡放大 3 倍）、
主色加一階下緣陰影、左上角一點白色高光、世界裡的東西不描外框。怪物直接從原版史萊姆長出來。"""
import math
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/gun"
PAL = dict(k="1a1c2c", p="5d275d", r="b13e53", o="ef7d57", y="ffcd75", l="a7f070", g="38b764", t="257179", n="29366f",
           b="3b5dc9", B="41a6f6", c="73eff7", w="f4f4f4", s="94b0c2", d="566c86", D="333c57")
RGBA = {k: tuple(bytes.fromhex(v)) + (255,) for k, v in PAL.items()}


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


def put(im, top, at):
    im.alpha_composite(top, at)
    return im


def dot(im, x, y, ch):
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), RGBA[ch])


def swap(im, table):
    out = im.copy()
    look = {RGBA[a]: RGBA[b] for a, b in table.items()}
    for y in range(im.height):
        for x in range(im.width):
            c = im.getpixel((x, y))
            if c in look:
                out.putpixel((x, y), look[c])
    return out


def flip(im):
    return im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)


def save(name, im):
    im.save(OUT / f"{name}.png")


# ---------- 怪物 ----------

WING_UP = art("""
yyy....
oyyyy..
.oyyyy.
.ooyyyy
...oyyy
....ooo
""")
WING_DOWN = art("""
....yyy
..yyyyy
.yyyyyo
yyyyoo.
yyoo...
oo.....
""")


def jelly():
    """會飛的史萊姆：原版史萊姆加一對翅膀"""
    for i, (wing, y) in enumerate([(WING_UP, 1), (WING_DOWN, 6)]):
        im = new(25, 12)
        put(im, wing, (0, y))
        put(im, flip(wing), (18, y))
        put(im, load(f"mobs/slime_{i}.png"), (6, 2))
        save(f"jelly_{i}", im)


HELM = art("""
.....wwssssss....
...wwsssssssssd..
..wwsssssssssssd.
.wsssssssssssssd.
.wssssssssssssdd.
BBBBBBBBBBBBBBBBB
.bbbbbbbbbbbbbbb.
""")


def shell():
    """戴頭盔的史萊姆：頭盔跟原版道具同一套鋼灰加藍邊。圓頂沒有刺，可以踩"""
    face = art("""
..ooooooooooooo..
..ooookookooooo..
..ooookookooooo..
..oooooorrrrooo..
.rrooooooooooorr.
..rrrrrrrrrrrrr..
""")
    for i in range(2):
        im = new(17, 14)
        put(im, face, (0, 8))
        put(im, HELM, (0, 1 + i))
        save(f"shell_{i}", im)
    im = new(17, 14)
    put(im, HELM, (0, 6))
    for x in range(1, 16):
        dot(im, x, 13, "r")
    save("shell_dead", im)


def spikes(im, cx, cy, n, turn, r0, r1, wide):
    """一圈鋼刺，跟原版尖刺平台同色：左半亮、右半灰"""
    for i in range(n):
        a = turn + i * math.tau / n
        ux, uy = math.cos(a), math.sin(a)
        for y in range(im.height):
            for x in range(im.width):
                dx, dy = x - cx, y - cy
                along, side = dx * ux + dy * uy, -dx * uy + dy * ux
                if r0 <= along <= r1 and abs(side) <= wide * (r1 - along) / (r1 - r0) + 0.35:
                    dot(im, x, y, "w" if side * uy > 0 or (abs(side) < .5 and dx <= 0) else "s")


def ball():
    """刺球：整圈都是尖刺，暗紅加紫"""
    for f in range(2):
        im = new(23, 23)
        c = 11
        spikes(im, c, c, 8, f * math.pi / 8, 6, 11, 2.0)
        for y in range(23):
            for x in range(23):
                dx, dy = x - c, y - c
                if dx * dx + dy * dy <= 52:
                    dot(im, x, y, "p" if dx * dx + dy * dy > 36 and dx + dy > 1 or dx + dy > 8 else "r")
        for x, y in [(7, 7), (8, 6), (7, 8)]:
            dot(im, x, y, "o")
        for row, line in enumerate(["y......y", "yy....yy", ".yk..ky.", "........", "..kkkk..", ".k....k."]):
            for x, ch in enumerate(line):
                if ch != ".":
                    dot(im, 7 + x + (x > 3), 9 + row, ch)
        save(f"ball_{f}", im)
    im = new(23, 23)
    for x, y, ch in [(3, 20, "r"), (4, 19, "r"), (5, 20, "p"), (9, 20, "w"), (10, 19, "w"), (13, 20, "r"), (14, 20, "p"), (17, 19, "s"), (18, 20, "s")]:
        for q in range(2):
            for z in range(2):
                dot(im, x + q, y + z, ch)
    save("ball_dead", im)


GHOST_TOP = """
...w.....w.....w...
...ws....ws....ws..
..wws...wws...wws..
..wwss.wwwss.wwss..
..rrrrrrrrrrrrrrr..
.rroorrrrrrrrrrrpp.
.rorrrrrrrrrrrrrpp.
rrorrrwwwwwwwrrrrpp
rrrrrwwwwwwwwwrrrpp
rrrrrwwwwwwwwwrrrpp
rrrrrwwwwwwwwwrrrpp
rrrrrwwwwwwwwwrrrpp
rrrrrrwwwwwwwrrrrpp
rrrrrrrrrrrrrrrrrpp
rrrrrrrrrrrrrrrrppp
rrrrrrrrrrrrrrrrppp
"""


def ghost():
    """追人的獨眼刺鬼：頭上三根鋼刺。眼珠由程式畫，看著公主"""
    tails = ["""
rrrpprrrrrpprrrrppp
.rr..prrrp..rrrpp..
......rrp....rpp...
""", """
rrrrpprrrrrpprrrppp
.rrrp..rrrp..prrpp.
..rp....rp....rp...
"""]
    for i, tail in enumerate(tails):
        im = new(19, 19)
        put(im, art(GHOST_TOP), (0, 0))
        put(im, art(tail), (0, 16))
        save(f"ghost_{i}", im)
    im = new(19, 19)
    put(im, art("""
..w......w......w..
..rrrrrrrrrrrrrr...
.rrrwwwkkwwwwrrrpp.
rrrrrrrrrrrrrrrpppp
.pppppppppppppppp..
"""), (0, 14))
    save("ghost_dead", im)


# ---------- 公主的洋傘 ----------

def canopy(im, top, w, h):
    """倒過來的傘面：上寬下尖，藍白相間跟原版的傘圖示同一套"""
    cx = im.width // 2
    for i in range(h):
        half = round((w // 2) * math.sqrt(max(0.0, 1 - (i / h) ** 2)))
        for dx in range(-half, half + 1):
            u = dx / max(half, 1)
            ch = "w" if abs(u) < .22 or abs(u) > .66 else "B"
            if ch == "w" and (u > .8 or u > 0 and i > h - 3):
                ch = "s"
            dot(im, cx + dx, top + i, ch)
    for u in (-.83, -.44, 0, .44, .83):        # 傘緣的波浪
        im.putpixel((round(cx + u * (w // 2)), top), (0, 0, 0, 0))


def parasol():
    """0 收起來、1 半開、2 全開。傘尖朝下，那裡是槍口"""
    for i, (w, h, y) in enumerate([(7, 10, 7), (15, 9, 7), (25, 8, 7)]):
        im = new(25, 18)
        cx = 12
        for q in range(2, y + 1):
            dot(im, cx, q, "s")
        for x, q in [(cx + 1, 1), (cx + 2, 1), (cx + 3, 2), (cx + 3, 3)]:
            dot(im, x, q, "s")
        dot(im, cx, 2, "s")
        canopy(im, y, w, h)
        for q in range(y + h, min(y + h + 2, 18)):
            dot(im, cx, q, "s")
        save(f"parasol_{i}", im)
        save(f"parasol_{i}_off", swap(im, {"w": "d", "s": "d", "B": "D"}))


def flash():
    save("flash_0", art("""
......w......
y..o..w..o..y
.y..yyyyy..y.
..yywwwwwyy..
oyywwwwwwwyyo
..yywwwwwyy..
...yywwwyy...
..o..yyy..o..
......y......
......o......
"""))
    save("flash_1", art("""
.............
.............
....o...o....
..o..yyy..o..
....yywyy....
...oywwwyo...
....yywyy....
.....oyo.....
......o......
.............
"""))


def land():
    """公主落地蹲一下：拿原版站姿少兩列、裙子往外擴一點，不用縮放"""
    src = load("player/idle_0.png")
    rows = [y for y in range(20) if y not in (6, 13)]
    im = new(24, 20)
    for i, y in enumerate(rows):
        put(im, src.crop((0, y, 24, y + 1)), (0, i + 2))
    for y in (17, 18):
        dot(im, 6, y, "B")
        dot(im, 17, y, "B")
    save("land_0", im)


# ---------- 地形 ----------

def block(crack):
    im = new(16, 14)
    for y in range(14):
        for x in range(16):
            edge = "s" if y == 0 or x == 0 else ("D" if y == 13 or x == 15 else "d")
            dot(im, x, y, edge)
    for x in range(1, 15):
        dot(im, x, 1, "s")
    for x, y in [(0, 0), (15, 0), (0, 13), (15, 13)]:
        im.putpixel((x, y), (0, 0, 0, 0))
    for x in range(1, 15):
        dot(im, x, 12, "D")
    for x, y in crack:
        dot(im, x, y, "k")
    return im


def blocks():
    """射得破的石磚：跟牆同一種石頭，但一塊一塊分開、有大裂縫"""
    a = [(5, 0), (5, 1), (6, 2), (6, 3), (7, 4), (6, 5), (5, 6), (4, 6), (3, 7), (7, 6), (8, 7), (9, 8), (9, 9), (10, 10), (10, 11), (12, 4), (11, 5), (10, 6)]
    b = [(10, 0), (10, 1), (9, 2), (9, 3), (8, 4), (8, 5), (9, 6), (10, 7), (11, 7), (12, 8), (7, 6), (6, 7), (5, 8), (5, 9), (4, 10), (4, 11), (3, 4), (4, 5), (5, 6)]
    save("brick_0", block(a))
    save("brick_1", block(b))
    im = block([(2, 3), (3, 4), (13, 10), (12, 11), (13, 3), (2, 10)])
    gem = load("items/gem.png")
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for y in range(8):
                for x in range(8):
                    if gem.getpixel((x, y))[3]:
                        dot(im, 4 + x + dx, 3 + y + dy, "k")
    save("brick_gem", put(im, gem, (4, 3)))
    # 尖刺平台被射過一下：疊在原版尖刺平台上面的裂縫，斷一根刺
    im = new(16, 16)
    for x, y in [(5, 5), (6, 6), (5, 7), (4, 8), (5, 9), (6, 10), (7, 11), (6, 12), (7, 13), (8, 14), (8, 9), (9, 8), (10, 7), (11, 6), (9, 12), (10, 13), (3, 11), (2, 12)]:
        for q in (0, 1):
            dot(im, x + q, y, "k")
        dot(im, x + 2, y, "y")
    save("spike_crack", im)


def altar():
    """祭壇的地毯：原版牆上旗幟的配色和皇冠"""
    for i in range(2):
        im = art("""
yyyyyyyyyyyyyyyy
yyyyyyyyyyyyyyyy
oooooooooooooooo
pppppppppppppppp
pppppypypypppppp
pppppyyyyypppppp
pppppyyyyypppppp
pppppooooopppppp
pppppppppppppppp
rrrrrrrrrrrrrrrr
y.y.y.y.y.y.y.y.
o.o.o.o.o.o.o.o.
""")
        for x in range(5):
            dot(im, 2 + i * 8 + x, 0, "w")
        save(f"altar_{i}", im)


# ---------- 詞條圖示，跟原版能力圖示一樣 12x12 ----------

def icons():
    save("icon_spread", art("""
.BwwBBBBwwB.
..BwwBBwwb..
...BwwBwb...
.....ss.....
............
...y.ww.y...
..yy.yy.yy..
..o..oo..o..
............
yy...ww...yy
yo...yy...oy
.....oo.....
"""))
    save("icon_pain", art("""
y....y.....y
..rrr..rrr..
.rwwr.krrrr.
yrwrrkrrrrry
.rrrrrkrrrr.
.rrrrkrrrrr.
..rrrrkrrr..
y..rrkrrr..y
....rrrr....
.....rr.....
..y......y..
.....y......
"""))
    save("icon_airstep", art("""
..BBBBBB....
..BBBBBB....
...wssd.....
ww.wssd.....
wwwwssd.....
.wwwssssd...
..wwwssssss.
...sssssswws
..BBBBBBBBBB
............
.cc..cc..cc.
...cc..cc...
"""))
    save("icon_bounce", art("""
.........yyy
yy........yy
.yy......yyy
..yy....yy.y
...yy..yy...
....yyyy....
.....yy.....
.l..l..l..l.
llllllllllll
gggggggggggg
.dsssdsssd..
............
"""))
    im = new(12, 12)
    put(im, load("items/gem.png"), (0, 2))
    put(im, art("yy\nyw\nyw\nyy\noo\noo"), (9, 3))
    put(im, art("..y.\n.yyy\n..y."), (8, 0))
    save("icon_reload", im)
    save("icon_graze", art("""
B..........B
BB........BB
.B........B.
.BB......BB.
..B......B..
..BB....BB..
...BB..BB...
....BBBB....
.l...ww..l..
llllllllllll
gggggggggggg
.dsssdsssd..
"""))
    save("icon_shards", art("""
ss........ss
sd...ss...dd
.....dd.....
..sssskssd..
..sddkdddd..
s.sdkkkddD.s
d.sddkdkdD.d
..sdkdddkD..
..dDDDDDDD..
.....ss.....
ss...dd...ss
dd........dD
"""))
    save("icon_ammo", art("""
............
.yy..yy..yy.
ywyyywyyywyy
ywyyywyyywyy
ywyyywyyywyy
yyyyyyyyyyyy
oooooooooooo
ssdsssdsssds
ssdsssdsssds
ssdsssdsssds
ddDdddDdddDd
............
"""))


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for f in (jelly, shell, ball, ghost, parasol, flash, land, blocks, altar, icons):
        f()
    ok = set(RGBA.values())
    for f in sorted(OUT.glob("*.png")):      # 顏色跑掉就停
        for n, c in Image.open(f).convert("RGBA").getcolors(9999):
            assert c[3] == 0 or c in ok, (f.name, c)
    print(len(list(OUT.glob("*.png"))), "張")
