"""吃塔怪：佔滿井寬 224 點。追人的時候臉朝下，當首領的時候臉朝上。零件分開畫，程式拼起來才會動。"""
import math
from pix import *

W = 224
OUT = ROOT / "assets/dive/src"


def save(name, im):
    im.save(OUT / f"{name}.png")


def skin(h, face=False):
    """身體：平塗暗紅，鱗片稀稀疏疏，才不會跟磚牆一樣花。face 臉的地方更素"""
    im = new(W, h)
    rect(im, 0, 0, W, h, "r")
    for row in range(h // 8):
        for i in range(-1, W // 16 + 1):
            x0 = i * 16 + (row % 2) * 8
            v = hash2(i * 3 + 11, row % 8 + 5)
            if v > (.22 if face else .55):
                continue
            for k in range(13):                 # 一片鱗的下緣：一道彎
                yy = row * 8 + 1 + round(4.4 * math.sin((k + .5) / 13 * math.pi))
                dot(im, x0 + 1 + k, yy, "p")
            if v < (.12 if face else .3):
                for k in range(3, 7):
                    dot(im, x0 + k, row * 8 + round(4.4 * math.sin((k + .5) / 13 * math.pi)) - 1, "o")
    return im


def teeth(im, y0, down=True, seed=1, small=False, x0=0, x1=W):
    """一排牙：大小交錯，左亮右暗。down 尖端朝下"""
    x = x0
    i = 0
    sizes = [(13, 17), (9, 10), (15, 20), (8, 9), (12, 15), (10, 11), (16, 19), (9, 9)] if not small else [(8, 7), (6, 5), (9, 8), (7, 5)]
    while x < x1:
        w, h = sizes[(i * 5 + seed) % len(sizes)]
        w = min(w, x1 - x)
        for j in range(h):
            half = (w / 2) * (1 - (j / h) ** 1.35)
            for k in range(w):
                d = k + .5 - w / 2
                if abs(d) <= half:
                    ch = "w" if d < half * .25 else "s"
                    if j < 2:
                        ch = "s" if d < half * .25 else "d"
                    dot(im, x + k, y0 + (j if down else -j), ch)
        x += max(w - 1, 1)
        i += 1


def lip(im, y, h, up=False):
    """牙齦和嘴唇：波浪邊"""
    for x in range(W):
        wave = round(1.5 * math.sin(x / 7.0) + 1.2 * math.sin(x / 3.1 + 1))
        for j in range(h + 2 + wave):
            yy = y - j if not up else y + j
            top = j >= h + wave
            dot(im, x, yy, "p" if top else ("o" if j >= h + wave - 2 and x % 9 < 6 else "r"))


def jaw():
    """上顎加整排牙，尖端就是會咬到的線。高 30"""
    im = new(W, 30)
    lip(im, 11, 9)
    for x in range(W):
        for y in range(9, 12):
            dot(im, x, y, "p")
    teeth(im, 10, True, 3)
    return im


def back_teeth():
    """張開嘴時後面那排小牙"""
    im = new(W, 9)
    teeth(im, 0, True, 1, True)
    return swap(im, {"w": "s", "s": "d", "d": "D"})


def head(kind):
    """臉：眉骨、鼻子、臉頰。眼睛另外疊。kind: 0 平常 1 鼓臉"""
    h = 64
    im = skin(h, True)
    # 眼窩：暗一圈
    for cx in (62, 162):
        for y in range(h):
            for x in range(cx - 30, cx + 31):
                e = ((x - cx) / 29) ** 2 + ((y - 30) / 19) ** 2
                if e < 1:
                    dot(im, x, y, "p")
    # 鼻樑和鼻孔
    for y in range(20, 56):
        half = 9 + (y - 20) * .42
        for x in range(W // 2 - 26, W // 2 + 27):
            d = x - W / 2 + .5
            if abs(d) < half:
                dot(im, x, y, "o" if d < -half + 3 and y > 24 else ("p" if d > half - 3 else "r"))
    for s in (-1, 1):
        cx = W / 2 + s * 11
        for y in range(43, 53):
            for x in range(W):
                if ((x - cx) / 6) ** 2 + ((y - 48) / 3.6) ** 2 < 1:
                    dot(im, x, y, "k")
    # 臉頰
    r = 24 if kind else 15
    for s in (0, 1):
        cx = 18 if not s else W - 19
        for y in range(h):
            for x in range(W):
                e = ((x - cx) / (r + 4)) ** 2 + ((y - 50) / r) ** 2
                if e < 1:
                    lit = (x - cx) + (y - 50) * 1.6 < -r * .9 and e > .25
                    dark = (x - cx) + (y - 50) > r * .75
                    dot(im, x, y, "o" if lit and e < .8 else ("p" if dark else "r"))
                elif e < 1.16:
                    dot(im, x, y, "p")
    return im


def eye(state):
    """46x30。瞳孔另外畫"""
    im = new(46, 30)
    cx, cy = 22.5, 15
    lid = {"shut": 21, "calm": 13, "normal": 6, "angry": 5, "mad": 4, "wide": 0, "hurt": 99, "dizzy": 3}[state]
    for y in range(30):
        for x in range(46):
            e = ((x - cx) / 21.5) ** 2 + ((y - cy) / 14) ** 2
            if e >= 1:
                continue
            slope = 0
            if state in ("angry", "mad"):
                slope = (x - 4) * .34           # 右眼的倒眉，左眼用翻的
                slope = (46 - x) * .30 - 3
            if e > .84:
                ch = "k"
            elif y < lid + slope:
                ch = "r" if y < lid + slope - 2 else "p"
                if state == "calm" and y < 6 and x < 20:
                    ch = "o"
            elif state == "shut":
                ch = "k" if y < lid + 2 else "p"
            else:
                ch = "y" if state != "mad" else "o"
                if (x - cx) + (y - cy) > 17:
                    ch = "o" if state != "mad" else "r"
                if state in ("wide", "normal", "calm") and (x - cx) < -9 and (y - cy) < -3:
                    ch = "w"
            dot(im, x, y, ch)
    if state == "hurt":                       # 用力閉起來的眼睛：> 形
        im = new(46, 30)
        for i in range(17):
            for t in range(4):
                dot(im, 10 + i, 6 + i * .55 + t, "k")
                dot(im, 10 + i, 24 - i * .55 + t - 1, "k")
    if state == "dizzy":
        for i in range(200):
            a = i / 200 * math.tau * 2.4
            r = 1.5 + i / 200 * 11
            for q in (0, 1):
                dot(im, cx + math.cos(a) * r * 1.3 + q, cy + math.sin(a) * r, "k")
    return im


def pupil():
    a = art("""
..kkkk..
.kkkkkk.
kkwwkkkk
kkwwkkkk
kkkkkkkk
kkkkkkkk
kkkkkkkk
.kkkkkk.
..kkkk..
""")
    b = art("""
.kk.
kkkk
kwkk
kkkk
kkkk
kkkk
kkkk
kkkk
.kk.
""")
    return a, b


def brow(state):
    """54x16 粗眉骨"""
    im = new(54, 18)
    tilt = {"calm": -.05, "angry": .22, "mad": .3}[state]
    for x in range(54):
        mid = 9 - (x - 27) * -tilt * -1 if False else 9 + (27 - x) * -tilt
        half = 4.5 * math.sqrt(max(0, 1 - ((x - 26.5) / 27) ** 2)) + .5
        for y in range(18):
            d = y - mid
            if abs(d) <= half:
                dot(im, x, y, "o" if d < -half + 2 else ("p" if d > half - 1.5 else "r"))
    return im


def claw(i):
    """扒著牆的手，左邊用。34x30，兩格：抓牢、抬起來"""
    im = new(34, 32)
    lift = [0, 3][i]
    for y in range(32):
        for x in range(34):
            e = ((x - 6) / 20) ** 2 + ((y - 13 + lift) / 11) ** 2
            if e < 1:
                lit = (x - 6) + (y - 13 + lift) * 1.4 < -5
                dark = (y - 13 + lift) > 6
                dot(im, x, y, "o" if lit and e < .75 else ("p" if dark or e > .85 else "r"))
    for n, (x, y) in enumerate([(3, 20), (11, 21), (19, 18)]):
        for j in range(9 - n % 2):
            half = 3.2 * (1 - j / 9)
            for k in range(-4, 5):
                if abs(k) <= half:
                    dot(im, x + k + 1, y + j - lift, "w" if k <= 0 else "s")
    return im


def tongue():
    body = new(18, 8)
    for y in range(8):
        for x in range(18):
            ch = "o" if x < 4 else ("r" if x < 14 else "p")
            if x in (8, 9):
                ch = "p" if y % 4 < 2 else "r"
            dot(body, x, y, ch)
    tip = new(26, 20)
    for y in range(20):
        for x in range(26):
            e = ((x - 12.5) / 12.5) ** 2 + ((y - 8) / 11) ** 2
            if e < 1:
                d = (x - 12.5) + (y - 8)
                ch = "w" if d < -11 and e < .7 else ("o" if d < -4 else ("p" if d > 11 else "r"))
                if x in (12, 13) and y < 13:
                    ch = "p"
                dot(tip, x, y, ch)
    return body, tip


def helmet():
    """第二區：吃下去的齒輪卡在頭上。畫在額頭，寬 150 高 34"""
    im = new(150, 36)
    def gear(cx, cy, r, n, a0):
        for y in range(36):
            for x in range(150):
                dx, dy = x - cx, y - cy
                d = math.hypot(dx, dy)
                a = math.atan2(dy, dx) + a0
                out = r + (3 if math.cos(a * n) > .15 else 0)
                if d < out:
                    ch = "d"
                    if d > r - 1:
                        ch = "s" if dx + dy < 0 else "D"
                    elif d > r - 4:
                        ch = "s" if dx + dy < -r * .6 else "d"
                    if d < r * .38:
                        ch = "k" if d > 2 else "D"
                    elif d < r * .5:
                        ch = "y"
                    dot(im, x, y, ch)
    gear(28, 24, 17, 10, 0)
    gear(122, 24, 17, 10, .3)
    gear(75, 18, 21, 12, .1)
    return im


def flames(i):
    """第三區：頭頂冒火，左右可接。224x26"""
    im = new(W, 28)
    for x in range(W):
        a = math.sin(x * .19 + i * 2.1) * 6 + math.sin(x * .43 - i * 1.7) * 4 + math.sin(x * .071 + i) * 4
        h = 13 + a
        if (x + i * 3) % 7 < 2:
            h -= 4
        for y in range(28):
            up = 27 - y
            if up < h:
                f = up / max(h, 1)
                ch = "w" if f < .16 else ("y" if f < .45 else ("o" if f < .78 else "r"))
                dot(im, x, y, ch)
    return im


# ---------- 臉朝上：首領 ----------

def boss_top(state):
    """上緣是能踩的面。224x72。shut 閉嘴、tell 嘴唇翻開、open 張開"""
    im = skin(72, True)
    m0, m1 = 56, 168
    # 上緣起伏一點點，臉頰圓
    for x in range(W):
        if x < m0:
            u = (x - m0 / 2) / (m0 / 2)
        elif x >= m1:
            u = (x - (m1 + W) / 2) / ((W - m1) / 2)
        else:
            u = None
        if u is None:
            cut = 3 if state != "open" else 0
        else:
            cut = round(5 * u * u)
        for y in range(cut):
            dot(im, x, y, ".")
        for q in range(2):
            if state != "open" or u is not None:
                dot(im, x, cut + q, "o" if q == 0 else ("o" if x % 11 < 5 else "r"))
    # 眼窩
    for cx in (28, 196):
        for y in range(72):
            for x in range(cx - 27, cx + 28):
                if ((x - cx) / 26) ** 2 + ((y - 27) / 18) ** 2 < 1:
                    dot(im, x, y, "p")
    # 嘴
    if state in ("shut", "tell"):
        gap = 0 if state == "shut" else 5
        for x in range(m0, m1):
            z = abs((x - m0) % 14 - 7)
            seam = 15 + z // 1.4
            for y in range(6, 34):
                if abs(y - seam) <= 6 + gap:
                    d = y - seam
                    if abs(d) <= gap / 2 + .6:
                        ch = "k"
                    else:
                        ch = "w" if (x - m0) % 14 < 8 else "s"
                    if y < 9 or y > 30:
                        ch = "p"
                    dot(im, x, y, ch)
    else:
        for x in range(m0, m1):
            u = (x - (m0 + m1) / 2) / ((m1 - m0) / 2)
            deep = 54 * math.sqrt(max(0, 1 - u ** 4))
            for y in range(0, 60):
                if y < deep:
                    ch = "k"
                    if y > deep - 4:
                        ch = "p"
                    elif y > 26 and abs(u) < .55 and ((u / .5) ** 2 + ((y - 46) / 13) ** 2) < 1:
                        ch = "o" if u < -.1 and y < 42 else "r"
                        if abs(u) < .03:
                            ch = "p"
                    dot(im, x, y, ch)
        put(im, teeth_ring(m1 - m0), (m0, 0))
    return im


def teeth_ring(w):
    """張嘴時嘴邊往上的牙：左右兩側大，中間後排小"""
    im = new(w, 34)
    for x, h, half in [(5, 20, 6), (17, 14, 5), (w - 6, 20, 6), (w - 18, 14, 5)]:
        for j in range(h):
            k0 = half * (1 - (j / h) ** 1.3)
            for k in range(-half, half + 1):
                if abs(k) <= k0:
                    dot(im, x + k, 20 - j if h > 15 else 24 - j, "w" if k < k0 * .3 else "s")
    return im


def icon(state):
    """離很遠時的小臉、血條旁的頭像。16x14"""
    im = art("""
..r..........r..
.rrr........rrr.
.rrrrrrrrrrrrrr.
rrorrrrrrrrrrrpr
rorrrrrrrrrrrrpp
ro.wyyrrrryyw.pp
rr.ykyrrrrykyrpp
rrrryrrrrrryrrpp
rrrrrrrrrrrrrrpp
kkkkkkkkkkkkkkkk
wswwswwwswwswwws
wswwswwwswwswwws
.w..w.ww.w..w.w.
.....w..w.......
""")
    im = swap(im, {})
    for x, y in ((2, 5), (13, 5)):
        dot(im, x, y, "r")
    if state == "mad":
        im = swap(im, {"y": "w"})
        for x, y in ((3, 4), (4, 5), (11, 5), (12, 4), (5, 5), (10, 5)):
            dot(im, x, y, "k")
    if state == "dizzy":
        for cx in (4, 11):
            for a, b in ((-1, -1), (1, 1), (0, 0), (1, -1), (-1, 1)):
                dot(im, cx + a, 6 + b, "k")
            dot(im, cx - 1 if cx == 4 else cx + 1, 6, "y")
    return im


def tiny(i):
    """結局：縮成一隻小小的，也是跟班。15x12"""
    im = art("""
..r.......r....
.rrr.....rrr...
.rrrrrrrrrrrp..
rrorrrrrrrrrrp.
rowwkrrrwwkrrp.
rrwwkrrrwwkrrp.
rrrrrrrrrrrrpp.
.rrwkwkwkwkrp..
.rrrkkkkkkrrp..
..pprrrrrppp...
..oo.....oo....
""")
    if i:
        out = new(15, 12)
        put(out, im, (0, 1))
        return out
    out = new(15, 12)
    put(out, im, (0, 0))
    return out


def make():
    save("beast_skin", skin(64))
    save("beast_head", head(0))
    save("beast_head_puff", head(1))
    save("beast_jaw", jaw())
    save("beast_back_teeth", back_teeth())
    for s in ("shut", "calm", "normal", "angry", "mad", "wide", "hurt", "dizzy"):
        save(f"beast_eye_{s}", eye(s))
    a, b = pupil()
    save("beast_pupil", a)
    save("beast_pupil_thin", b)
    for s in ("calm", "angry", "mad"):
        save(f"beast_brow_{s}", brow(s))
    save("beast_claw_0", claw(0))
    save("beast_claw_1", claw(1))
    a, b = tongue()
    save("beast_tongue", a)
    save("beast_tongue_tip", b)
    save("beast_gears", helmet())
    for i in range(3):
        save(f"beast_fire_{i}", flames(i))
    for s in ("shut", "tell", "open"):
        save(f"boss_{s}", boss_top(s))
    hot = boss_top("open")          # 第三區：嘴裡是黑洞，底下一池岩漿（整張塗橘會跟皮膚混在一起）
    for y in range(hot.height):
        for x in range(56, 168):
            c = at(hot, x, y)
            if c == "k":
                dot(hot, x, y, "y" if y > 45 + 2 * math.sin(x / 5) else ("r" if y > 42 + 2 * math.sin(x / 5) else "k"))
    save("boss_open_hot", hot)
    for s in ("calm", "mad", "dizzy"):
        save(f"beast_icon_{s}", icon(s))
    save("tiny_0", tiny(0))
    save("tiny_1", tiny(1))
    # 結局：吃飽了，瞇著眼笑，顏色跟最後那隻一樣
    im = art("""
..o.......o....
.ooo.....ooo...
.oooooooooooo..
oooyoooooooooo.
ooowooooowooor.
oowowooowowoor.
ooooooooooooro.
.ookwkkkkwkor..
.oooKooooookr..
..rroookkorrr..
..yy.....yy....
""".replace("K", "o"))
    for i in range(2):
        out = new(15, 12)
        put(out, im, (0, i))
        save(f"tiny_h{i}", out)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    make()
    # 拼起來看
    S = new(480, 470)
    from PIL import Image as I
    S.paste((10, 16, 34, 255), (0, 0, 480, 470))
    def P(n):
        return I.open(OUT / f"{n}.png")
    def chase(ox, oy, st, br, maw, puff=False, gear=False, fire=False):
        put(S, P("beast_skin"), (ox, oy - 30 - maw))
        if fire: put(S, P("beast_fire_0"), (ox, oy - 30 - maw - 26))
        y = oy + 20 - maw
        put(S, P("beast_head_puff" if puff else "beast_head"), (ox, y))
        for i, cx in enumerate((62, 162)):
            e = P(f"beast_eye_{st}")
            if i == 1: e = flip(e)
            put(S, e, (ox + cx - 23, y + 15))
            if st not in ("hurt", "dizzy"):
                put(S, P("beast_pupil_thin" if st in ("mad",) else "beast_pupil"), (ox + cx - 4, y + 27))
            if br:
                b = P(f"beast_brow_{br}")
                if i == 1: b = flip(b)
                put(S, b, (ox + cx - 27, y + 4))
        if gear: put(S, P("beast_gears"), (ox + 37, y - 18))
        for yy in range(maw):
            for x in range(224): dot(S, ox + x, y + 64 - 2 + yy, "k")
        if maw > 8: put(S, P("beast_back_teeth"), (ox, y + 62))
        put(S, P("beast_jaw"), (ox, y + 62 + maw - 8))
        put(S, P("beast_claw_0"), (ox, y + 30)); put(S, flip(P("beast_claw_1")), (ox + 190, y + 44))
    chase(8, 40, "normal", "calm", 6)
    chase(244, 60, "mad", "mad", 30, gear=True)
    chase(8, 190, "dizzy", "", 6, fire=True)
    chase(244, 210, "calm", "", 4, puff=True)
    for i, s in enumerate(("shut", "open")):
        ox = 8 + i * 236
        put(S, P(f"boss_{s}"), (ox, 330))
        for j, cx in enumerate((28, 196)):
            e = P("beast_eye_angry" if s == "open" else "beast_eye_hurt")
            if j: e = flip(e)
            put(S, e, (ox + cx - 23, 342))
            if s == "open": put(S, P("beast_pupil"), (ox + cx - 4, 352))
    x = 8
    for n in ("beast_icon_calm", "beast_icon_mad", "beast_icon_dizzy", "tiny_0", "tiny_1", "beast_tongue", "beast_tongue_tip"):
        put(S, P(n), (x, 420)); x += 34
    S.resize((1440, 1410), I.NEAREST).save("/tmp/beast.png")
