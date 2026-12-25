"""怪、傘、圖示、側洞和樓梯間的東西。原版有的從原版長出來。"""
import math
from pix import *

OUT = ROOT / "assets/dive/src"


def save(name, im):
    im.save(OUT / f"{name}.png")


# ---------- 怪 ----------

def bomb_slime():
    """史萊姆頂著一顆炸彈。圓頂能踩，踩了點燃引信"""
    b = art("""
.........yw
........ds.
....kkkds..
..kkDDkkk..
.kwDDDDkkk.
.kwDDDDDkk.
kkDDDDDDDkk
kkDDDDDDkkk
.kkDDDDkkk.
""")
    for i in range(2):
        s = load(f"mobs/slime_{i}.png")
        im = new(15, 17)
        put(im, s, (1, 17 - s.height))
        put(im, b, (2, 0 + i))
        save(f"bombs_{i}", im)
    # 點燃之後只剩炸彈在空中飄
    for i in range(2):
        im = new(15, 15)
        put(im, art("""
....kkkkk....
..kkDDDkkkk..
.kwwDDDDkkkk.
.kwDDDDDDkkk.
kkwDDDDDDDkkk
kkDDDDDDDDkkk
kkDDDDDDDkkkk
.kkDDDDDDkkk.
.kkkDDDDkkkk.
..kkkkkkkkk..
....kkkkk....
"""), (0, 4))
        put(im, art("y.w\n.yo\nyo." if i else "w.y\n.wy\n.yo"), (10, 0))
        dot(im, 9, 3, "s"); dot(im, 8, 4, "s")
        save(f"bomb_{i}", im if not i else swap(im, {"D": "r", "k": "p"}))


def gear():
    """滾動齒輪：鋼齒，只能射"""
    for f in range(2):
        im = new(25, 25)
        c = 12
        for y in range(25):
            for x in range(25):
                dx, dy = x - c, y - c
                d = math.hypot(dx, dy)
                a = math.atan2(dy, dx) + f * math.pi / 8
                if d < (12 if math.cos(a * 8) > .1 else 9):
                    ch = "d"
                    if d > 8:
                        ch = "w" if dx + dy < 0 else "s"
                    elif d > 6.5:
                        ch = "s" if dx + dy < 0 else "D"
                    elif d < 4.8:
                        ch = "r" if d > 1.5 else "y"
                        if dx + dy < -4: ch = "o"
                    dot(im, x, y, ch)
        for x in (10, 14):       # 眼睛
            dot(im, x, 11, "w"); dot(im, x, 12, "k")
        save(f"gear_{f}", im)


def cannon():
    """牆上的砲：圓頂能踩。臉朝右，右牆的用翻的"""
    for i in range(2):
        im = art("""
....ooooo......
..oowwoooor....
.oowoooooorr...
.ooooooooorrsss
rooookookorrkks
rooookookorrkkd
roooooooorrrkkd
rroorrrroorrsdd
.rrrrrrrrrr....
ddddddddddd....
sddddddddDD....
""")
        if i:
            im = swap(im, {"o": "y", "r": "o"})
        save(f"cannon_{i}", im)
    save("cannon_dead", art("""
...............
....y..........
.rr...ss..o....
rroorrkks.rr...
rrrrrrkkdrrr...
dddddddddddd...
sddddddddddD...
"""))


def cuckoo():
    """咕咕鳥：從時鐘裡衝出來橫越整個井。踩牠彈很高"""
    for i, wing in enumerate(["""
..yy.....
.yyyy....
yyyyyo...
.yyyyoo..
""", """
.........
.yyyyyo..
yyyyoo...
.yoo.....
"""]):
        im = new(21, 16)
        put(im, art("""
.......ooooo....
......ooowwoo...
.....ooooowkoyy.
..oooooooooooyyy
.oooooooooooo...
ooroooooooorr...
rrrooooooorr....
..rrrrrrrrr.....
"""), (4, 5))
        put(im, art("..k..\nkkkkk\n.yyy.") if False else art(".o.o.\n..o.."), (11, 3))
        put(im, art(wing), (6, 5 if not i else 9))
        save(f"cuckoo_{i}", im)
    im = new(21, 16)
    put(im, art("""
y....o.....y.
.oooooooooo..
oorroowkwoooy
.rrrrrrrrrr..
"""), (4, 12))
    save("cuckoo_dead", im)


def lava():
    """熔岩史萊姆：射死會裂成兩隻小的，踩死一次解決"""
    for i in range(2):
        s = load(f"mobs/slime_{i}.png")
        big = new(19, 15)
        for y in range(15):
            for x in range(19):
                e = ((x - 9) / 9.4) ** 2 + ((y - 14) / (13 - i * 2)) ** 2
                if e < 1:
                    ch = "o" if e < .86 else "r"
                    if e < .5 and y > 7:
                        ch = "y"
                    if y > 12:
                        ch = "r"
                    if (x - 9) + (y - 9) < -9 and e < .8:
                        ch = "w"
                    dot(big, x, y, ch)
        for x in (6, 12):
            for q in range(3):
                dot(big, x, 7 + i + q, "k")
        for x in range(8, 11):
            dot(big, x, 11, "r")
        dot(big, 3, 5 + i, "p"); dot(big, 4, 6 + i, "p"); dot(big, 14, 5 + i, "p"); dot(big, 15, 7 + i, "p")
        save(f"lava_{i}", big)
        im = new(11, 8)
        for y in range(8):
            for x in range(11):
                e = ((x - 5) / 5.4) ** 2 + ((y - 7) / (7 - i)) ** 2
                if e < 1:
                    dot(im, x, y, "r" if y > 6 or e > .85 else ("y" if y > 4 else "o"))
        for x in (3, 7):
            dot(im, x, 3 + i, "k"); dot(im, x, 4, "k")
        dot(im, 3, 2 + i, "w")
        save(f"mini_{i}", im)
    save("lava_dead", art("""
...................
.....o.......o.....
..rooyyoorooyyoor..
rroooyyyyyyyyooorrr
.rrrrrrrrrrrrrrrr..
"""))


def ember():
    """從下面竄上來的火苗，帶尖，只能射"""
    for i in range(2):
        im = art(["""
......y......
.....yy......
..y..yyy...y.
..yy.yoyy.yy.
...yyoooyyy..
..yooooooyy..
..yoooooooy..
.yooowoowooy.
.yoookookooy.
.yoooooooooy.
.oorrooorroo.
..oorrrrroo..
...ooooooo...
""", """
.....y.......
......yy.....
.y..yyyy.....
.yy.yooyy..y.
..yyyoooyyyy.
..yooooooyy..
.yoooooooooy.
.yooowoowooy.
.yoookookooy.
..yooooooooy.
.oorrooorroo.
..oorrrrroo..
...ooooooo...
"""][i])
        save(f"ember_{i}", im)
    save("ember_dead", art("""
.............
...y.....o...
.o....r......
....r...y..o.
..d..D.d..D..
"""))


def balloon():
    """氣球：沒有臉，不是怪。踩了彈一下補彈"""
    for i, (a, b, c) in enumerate([("B", "b", "n"), ("c", "B", "b")]):
        im = new(15, 21)
        for y in range(16):
            for x in range(15):
                e = ((x - 7) / 7.3) ** 2 + ((y - 7) / 7.8) ** 2
                if e < 1:
                    d = (x - 7) + (y - 7)
                    ch = "w" if d < -6 and e < .62 else (b if d > 4 else a)
                    if e > .86 and d > 3: ch = c
                    dot(im, x, y, ch)
        dot(im, 6, 15, b); dot(im, 7, 15, b); dot(im, 8, 15, b)
        for q in range(16, 21):
            dot(im, 7 + (1 if q % 4 < 2 else 0), q, "s")
        save(f"balloon_{i}", im)
    save("balloon_dead", art("""
B....b...B.
.b.B...b...
...........
B..b...B..b
"""))


def shopkeeper():
    """側洞的老闆：戴帽子的綠史萊姆，不是敵人"""
    for i in range(2):
        s = swap(load(f"mobs/slime_{i}.png"), {"o": "l", "r": "g"})
        im = new(17, 20)
        put(im, s, (2, 20 - s.height))
        hat = art("""
....pppppp....
....pppppp....
....yyyyyy....
....pppppp....
.pppppppppppp.
""")
        put(im, hat, (1, 20 - s.height - 4))
        save(f"keeper_{i}", im)


# ---------- 傘 ----------

UMB = {  # 傘面兩色加陰影：B 換、w 換、s 換
    "gun": ("B", "w", "s"), "scatter": ("o", "y", "o"), "laser": ("c", "w", "B"), "burst": ("g", "l", "g"),
    "swing": ("p", "y", "o"), "bomb": ("D", "r", "p"), "boom": ("y", "B", "b"), "flame": ("r", "o", "r"),
}


def parasols():
    for k, (a, b, c) in UMB.items():
        for i in range(3):
            im = load(f"gun/parasol_{i}.png")
            if k == "gun":
                save(f"um_{k}_{i}", im); continue
            top = [7, 7, 7][i]
            out = im.copy()
            for y in range(top, im.height):
                for x in range(im.width):
                    ch = at(im, x, y)
                    dot(out, x, y, {"B": a, "w": b, "s": c}.get(ch, ch) if ch != "." else ".")
            save(f"um_{k}_{i}", out)
    for i in range(3):
        save(f"um_off_{i}", load(f"gun/parasol_{i}_off.png"))


def weapon_icons():
    base = {
        "gun": """
.....ww.....
....wBBw....
...wBBBBw...
..wwwwwwww..
.....ss.....
.....ss.....
............
.....yy.....
.....yy.....
.....oo.....
.....yy.....
.....oo.....
""", "scatter": """
...oyyyyo...
..oyyyyyyo..
.....ss.....
............
y....yy....y
yy...yy...yy
.oy..yy..yo.
..o..oo..o..
y....yy....y
yy...yy...yy
.oy..yy..yo.
..o..oo..o..
""", "laser": """
...cwwwwc...
..cwwwwwwc..
.....ss.....
....cwwc....
....cwwc....
....cwwc....
....cwwc....
....cwwc....
....cwwc....
..c.cwwc.c..
...ccwwcc...
..cccwwccc..
""", "burst": """
...gllllg...
..gllllllg..
.....ss.....
.....yy.....
.....yy.....
.....oo.....
.....yy.....
.....yy.....
.....oo.....
.....yy.....
.....yy.....
.....oo.....
""", "swing": """
...pyyyyp...
..pyyyyyyp..
.....ss.....
...y....y...
..yy....yy..
..y......y..
.yy......yy.
.y........y.
yy........yy
o....yy....o
....yyyy....
...oo..oo...
""", "bomb": """
...DrrrrD...
..DrrrrrrD..
.....ss...yw
.........sy.
....kkkkk...
...kwDDkkk..
..kwDDDDkkk.
..kDDDDDkkk.
..kDDDDkkkk.
...kkkkkkk..
.y..kkkkk..y
yoy......yoy
""", "boom": """
............
....yyyyyy..
...yyBBBByy.
..yyB....By.
..yB......y.
..yB........
..yB........
..yyB....w..
...yyBBBww..
....yyyywwww
........ww..
.........w..
""", "flame": """
...rooooor..
..rooooooor.
.....ss.....
.....yy.....
....ywwy....
....ywwy....
...oywwyo...
...oyyyyo...
..rooyyoor..
..rooyyoor..
.rroooooorr.
..r.oroo.r..
""",
    }
    for k, v in base.items():
        save(f"w_{k}", art(v))


# ---------- 圖示 12x12 ----------

ICONS = {
"umb": """
.....ww.....
...BBwwBB...
..BBBwwBBB..
.BBBwwwwBBB.
BBBBwwwwBBBB
B.BB.ww.BB.B
.....ss.....
.....ss.....
.....ss.....
.....ss..s..
.....sssss..
......sss...
""",
"casing": """
.....w......
....wyw.....
..y..y..y...
.yo..o..oy..
..o..o..o...
...r.r.r....
....rrr.....
.ssssssssss.
sswwssssssdd
.ddddddddddD
....DDDD....
.....DD.....
""",
"focus": """
.....w......
...w.w.w....
....www.....
..wwwywww...
....www..rr.
...w.w.wrroo
.....w..royy
.......rroyy
......rro.yy
.....rro....
....rr......
....r.......
""",
"spikeboot": """
...BBBBB....
...wssdd....
...wssdd....
...wssdd....
...wsssdd...
...wssssddd.
...sssssssdd
..BBBBBBBBBB
..w..w..w..w
..w..w..w..w
..s..s..s..s
............
""",
"highb": """
.....yy.....
....yyyy....
...yyyyyy...
.....yy.....
.....yy.....
............
yyyyyyyyyyyy
.s..s..s..s.
..ss.ss.ss..
.s..s..s..s.
dddddddddddd
............
""",
"chain": """
y..........y
.yy......yy.
..yy....yy..
....yyyy....
....ywwy....
y..yywwyy..y
.yyywwwwyyy.
....ywwy....
....yyyy....
..yy....yy..
.yy......yy.
y..........y
""",
"fork": """
...yyyyyy...
..yo....oy..
..y......y..
.oyoyoyoyoy.
.yoyoyoyoyo.
.wwrrwwrrww.
.wwrrwwrrww.
.rrwwrrwwrr.
.yoyoyoyoyo.
.oyoyoyoyoy.
.yoyoyoyoyo.
..oooooooo..
""",
"glide": """
....BBBB....
..BBwwwwBB..
.BBwwwwwwBB.
BBwwwwwwwwBB
B.B.B..B.B.B
.s..s..s..s.
..s.s..s.s..
...ss..ss...
....s..s....
....oyyo....
....BBBB....
....BBBB....
""",
"gemshot": """
.....yy.....
....yyyy....
...yyyyyy...
.....yy.....
.....oo.....
............
...cccccc...
..cwwccBBB..
..cwccccBB..
...cccBBB...
....ccBB....
.....cB.....
""",
"magnet": """
.rrr....rrr.
.rwr....rrr.
.rwr....rrr.
.rwr....rrr.
.rwr....rrr.
.rwrr..rrrr.
.rrwrrrrrrr.
..rrrrrrrr..
...rrrrrr...
.sss....sss.
.www....www.
............
""",
"piggy": """
............
.oo......oo.
.oooooooooo.
oowooooooooo
oowkooookooo
oooorrrroooo
ooorkrrkrooo
oooorrrroooo
.ooooooooooo
..oo....oo..
..oo....oo..
............
""",
"candle": """
...w..w..w..
.w.sw.sw.sw.
..sdsdsdsds.
.wdddddddddw
..dDdDdDdDd.
.oodDdDdDddw
oooodddddd..
okoooddddsw.
oooooodddd..
koooooooo...
..oo..oo....
............
""",
"apple": """
.....r......
....rrr.....
.....l......
..wwwwwwww..
.wwwwwwwwww.
.wrwwrwwrww.
.yyyyyyyyyy.
.yoyyoyyoyy.
.rrrrrrrrrr.
.yyyyyyyyyy.
.oyyoyyoyyo.
..oooooooo..
""",
"bigheart": """
..rrr..rrr..
.rrrrrrrrrr.
rrwwrrrrrrrr
rwwrrryyrrrp
rwrrrryyrrrp
rrrryyyyyyrp
rrrryyyyyyrp
.rrrrryyrrp.
..rrrryyrp..
...rrrrpp...
....rrpp....
.....rp.....
""",
"chili": """
.........gg.
........gg..
......gggg..
.....rrgg...
....rrrr....
...rwrrr....
...rwrrp....
..rwrrrp....
..rrrrp.....
.rrrrpp.....
rrrrpp......
rrpp........
""",
"danger": """
rrrrrrrrrrrr
.w.ww.w.ww.w
.w..w....w..
............
......y.....
.....yy.....
...y.yoy....
...yyooyy...
..yyowooyy..
..yowwwoy...
..yoowwoy...
...oooooo...
""",
"dodge": """
..rr........
..rr....B...
..rr...BB...
..rr..BBBBB.
..rr...BBBBB
..rr..BB..BB
..rr.BB...BB
.rrrr.....BB
rrwrrr...BB.
rrrrrr..BB..
.rrrr..BB...
............
""",
"echo": """
.....yy.....
...yyyyyy...
..yy.yy.yy..
.....yy.....
.....yy.....
..r..yy..r..
.rrr.yy.rrr.
.rrrrrrrrrr.
rrwkrrrrwkrr
rrrrrrrrrrrr
wswswwswwsws
.w..w..w..w.
""",
"drone": "",
# 商店和獎勵
"ammo2": """
..y..y..y...
.yyyyyyyyy..
.yoyyoyyoy..
.yoyyoyyoy..
.yoyyoyyoy..
.sssssssss..
.........y..
.........y..
.......yyyyy
.........y..
.........y..
............
""",
"dice": """
.wwwwwwwwww.
wwwwwwwwwwww
wwkkwwwwkkww
wwkkwwwwkkww
wwwwwwwwwwww
wwwwwkkwwwww
wwwwwkkwwwww
wwwwwwwwwwww
wwkkwwwwkkww
wwkkwwwwkkss
wwwwwwwwwwss
.ssssssssss.
""",
"lock": """
...ssssss...
..ss....ss..
..ss....ss..
..ss....ss..
.yyyyyyyyyy.
.yyyyyyyyyo.
.yyykkkkyyo.
.yyyykkyyyo.
.yyyykkyyyo.
.yyyyyyyyyo.
.yoooooooooo
............
""",
"r_shop": """
.....yy.....
...yyyyyy...
..yyooyyyy..
..yyo..yyo..
..yyyyyyo...
....yyyyyy..
..yy..yyyy..
..yyyyyyyo..
...yyyyoo...
.....yy.....
.....oo.....
............
""",
"r_nest": """
............
..o......o..
.ooo....ooo.
.ooooooooooo
ooowoooowooo
ooookoookooo
oooooooooooo
ooorrrrrrooo
ooorwwrwwrro
.rrrrrrrrrr.
..rrrrrrrr..
............
""",
"r_short": """
....yyyy....
....yyyy....
....yyyy....
....yyyy....
.yyyyyyyyyy.
..yyyyyyyy..
...yyyyyy...
....yyyy....
.....yy.....
............
ssssssssssss
dddddddddddd
""",
"r_boss": "",
"r_rest": """
....ssss....
...s....s...
..ssssssss..
..yyyyyyyy..
..yykkkkyy..
..yykyykyy..
..yykkkkyy..
..yyyyyyyy..
..oooooooo..
..o......o..
............
............
""",
"pause": """
wwww....wwww
wwww....wwww
wwww....wwww
wwww....wwww
wwww....wwww
wwww....wwww
wwww....wwww
wwww....wwww
wwww....wwww
wwww....wwww
""",
"book": """
.oooo..oooo.
oywwwooywwwo
oywwwwywwwwo
oywddwywddwo
oywwwwywwwwo
oywddwywddwo
oywwwwywwwwo
oywddwywddwo
oywwwwywwwwo
ooooooyooooo
.rrrrrorrrr.
............
""",
"gearicon": """
....ssss....
.ss.ssss.ss.
.ssssssssss.
..ssssssss..
sssss..sssss
ssss....ssss
ssss....ssss
sssss..sssss
..ssssssss..
.ssssssssss.
.ss.ssss.ss.
....ssss....
""",
"shake": """
............
.w.wwwwww.w.
w..wkkkkw..w
w..wkkkkw..w
...wkkkkw...
w..wkkkkw..w
w..wkkkkw..w
.w.wkkkkw.w.
...wwwwww...
...ww..ww...
...wwwwww...
............
""",
"hands": """
............
..y......y..
.yyy....yyy.
.yyy....yyy.
.yyyy..yyyy.
.yyyyyyyyyy.
.yyyy..yyyy.
.yyyy..yyyy.
..yyo..oyy..
..yo....oy..
............
............
""",
"skull": """
...wwwwww...
..wwwwwwww..
.wwwwwwwwww.
.wwwwwwwwww.
.wkkkwwkkkw.
.wkrkwwkrkw.
.wkkkwwkkkw.
.wwwwkkwwww.
..wwwwwwww..
..wkwkkwkw..
..wwwwwwww..
............
""",
}


def bob():
    """大鐘擺下面那顆：紅色帶刺，不能碰"""
    im = new(26, 26)
    for y in range(26):
        for x in range(26):
            d = math.hypot(x - 12.5, y - 12.5)
            if d < 9.6:
                dot(im, x, y, "r" if d < 8.4 else "p")
            if d < 5:
                dot(im, x, y, "o" if d > 3.4 else "y")
    for a in range(8):
        for q in range(9, 13):
            x, y = 12.5 + math.cos(a * math.pi / 4) * q, 12.5 + math.sin(a * math.pi / 4) * q
            dot(im, round(x), round(y), "w" if q > 10 else "s")
            if q < 11:
                dot(im, round(x + .6), round(y + .6), "s")
    save("bob", im)


def icons():
    for k, v in ICONS.items():
        if v:
            save(f"i_{k}", art(v))
    for k in ("spread", "pain", "airstep", "bounce", "reload", "graze", "shards", "ammo"):
        save(f"i_{k}", load(f"gun/icon_{k}.png"))
    im = new(12, 12)           # 跟班：小吃塔怪
    put(im, Image.open(OUT / "tiny_0.png").crop((1, 0, 13, 12)), (0, 0))
    save("i_drone", im)
    im = new(12, 12)
    b = Image.open(OUT / "beast_icon_mad.png").crop((2, 0, 14, 13))
    put(im, b.crop((0, 1, 12, 13)), (0, 0))
    save("i_r_boss", im)


# ---------- 側洞、樓梯間 ----------

def room():
    # 遮雨棚：紅白條
    for name, (a, b) in {"shop": ("r", "w"), "weapon": ("b", "w"), "gems": ("p", "y")}.items():
        im = new(8, 10)
        for y in range(10):
            for x in range(8):
                if y == 9 and x in (0, 7) or y == 8 and x in (0, 7) and False:
                    continue
                ch = a
                if y >= 8:
                    ch = {"r": "p", "b": "n", "p": "k"}[a]
                if y == 0:
                    ch = {"r": "o", "b": "B", "p": "r"}[a]
                dot(im, x, y, ch)
        save(f"awn_{name}_0", im)
        im2 = swap(im, {a: b, {"r": "p", "b": "n", "p": "k"}[a]: "s" if b == "w" else "o", {"r": "o", "b": "B", "p": "r"}[a]: b})
        save(f"awn_{name}_1", im2)
    # 木地板
    im = new(16, 16)
    rect(im, 0, 0, 16, 3, "y")
    rect(im, 0, 3, 16, 3, "o")
    rect(im, 0, 6, 16, 1, "r")
    for x in (4, 11):
        rect(im, x, 0, 1, 6, "r")
    for x in range(1, 15, 5):
        rect(im, x, 7, 2, 2, "p")
    save("plank", im)
    # 木箱展示台
    save("stand", art("""
oooooooooooo
yyyyyyyyyyyy
orrrrrrrrrro
orppppppppro
orprrrrrrpro
orppppppppro
orrrrrrrrrro
oooooooooooo
"""))
    # 鐵門（擋怪獸）
    im = new(16, 16)
    for x in (2, 10):
        rect(im, x, 0, 3, 16, "d")
        rect(im, x, 0, 1, 16, "s")
        rect(im, x + 2, 0, 1, 16, "D")
    rect(im, 0, 5, 16, 3, "d")
    rect(im, 0, 5, 16, 1, "s")
    rect(im, 0, 7, 16, 1, "D")
    save("gate", im)
    im = new(16, 6)
    for x in (2, 10):
        for j in range(6):
            half = 2.4 * (1 - j / 6)
            for k in range(-2, 3):
                if abs(k) <= half:
                    dot(im, x + 1 + k, j, "w" if k <= 0 else "s")
    save("gate_tip", im)
    # 樓梯間的地：城堡大石板
    im = new(16, 16)
    rect(im, 0, 0, 16, 16, "d")
    rect(im, 0, 0, 16, 2, "s")
    rect(im, 0, 0, 16, 1, "w")
    rect(im, 0, 7, 16, 1, "D")
    rect(im, 0, 15, 16, 1, "k")
    for x, y in ((7, 2), (15, 8)):
        rect(im, x, y, 1, 7 if y == 8 else 5, "D")
    save("slab", im)
    # 活板門
    im = new(16, 16)
    rect(im, 0, 0, 16, 6, "o")
    rect(im, 0, 0, 16, 2, "y")
    rect(im, 0, 5, 16, 1, "r")
    for x in (0, 5, 10, 15):
        rect(im, x, 0, 1, 6, "r")
    save("hatch", im)
    # 木牌
    im = new(24, 30)
    rect(im, 11, 18, 3, 12, "o")
    rect(im, 13, 18, 1, 12, "r")
    rect(im, 1, 1, 22, 18, "o")
    rect(im, 1, 1, 22, 1, "y")
    rect(im, 1, 18, 22, 1, "r")
    rect(im, 3, 3, 18, 14, "k")
    save("sign", im)
    save("chest", load("items/power_gift.png"))


def bits():
    # 磚（怪獸吐的）
    save("rubble_0", art("""
.ssssss...
sddddddD..
sdddkdddD.
sddkkddddD
sdddkdddDD
.dddddDDD.
..DDDDDD..
"""))
    save("rubble_1", art("""
..ssss....
.sdddddD..
sddddkddD.
sdkddkkdDD
sddkddddDD
sdddddDDD.
.DDDDDDD..
"""))
    save("orb_0", art("""
.ooo.
owwyo
owyyr
oyyrr
.orr.
"""))
    save("orb_1", art("""
.yyy.
ywwwo
ywwyo
ywyoo
.ooo.
"""))
    save("fireball_0", art("""
...oooo...
..oyyyyo..
.oywwwyyo.
oywwwwyyor
oywwwyyoor
oyyyyyoorr
.oyyooorr.
..rorrrr..
...rrrr...
"""))
    save("fireball_1", art("""
..o.oo.o..
...yyyyo..
ooywwwyyo.
.ywwwwwyoo
oywwwwyyor
.oywwyyoor
ooyyyooor.
..ooorrr..
.r..rr..r.
"""))
    # 雷射的頭尾
    save("boom", art("""
..yyyyy....
.yyBBByy...
yyB...Byy..
yB.....By..
yB.........
yB.........
yyB........
.yyB...ww..
..yyyyww...
"""))
    save("drop", art("""
.c.
.c.
ccc
cwc
ccc
.c.
"""))
    save("warn", art("""
.wwwww.
.wrrrw.
.wrrrw.
.wrrrw.
.wrrrw.
.wrrrw.
.wwrww.
..www..
.wwrww.
.wrrrw.
.wwrww.
"""))
    save("arrow", art("""
yyyyyyyyyyy
.yyyyyyyyy.
..yyyyyyy..
...yyyyy...
....ooo....
.....o.....
"""))


def crowd():
    pass


if __name__ == "__main__":
    for f in (bomb_slime, gear, cannon, cuckoo, lava, ember, balloon, shopkeeper, parasols, weapon_icons, bob, icons, room, bits):
        f()
    names = sorted(OUT.glob("*.png"))
    S = Image.new("RGBA", (1300, 1200), (30, 34, 60, 255))
    x = y = 8
    h = 0
    for f in names:
        if f.name.startswith(("beast_", "boss_")): continue
        im = Image.open(f).convert("RGBA")
        im = im.resize((im.width * 4, im.height * 4), 0)
        if x + im.width > 1290:
            x = 8; y += h + 10; h = 0
        S.alpha_composite(im, (x, y)); x += im.width + 12; h = max(h, im.height)
    S.save("/tmp/things.png")
