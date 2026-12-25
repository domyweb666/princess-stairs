"""背景長條、第二區的磚，再把所有用到的圖拼成一張大圖集（同一張貼圖畫得最快，匯出也不會漏檔）。
用法：python3 tools/dive_art/pack.py。先跑 beast.py 和 things.py。"""
import json
import math
import random
from pix import *

SRC = ROOT / "assets/dive/src"
OUT = ROOT / "assets/dive"


def shade(c, f):
    return tuple(min(255, round(v * k)) for v, k in zip(c[:3], f)) + (255,)


def bg(area):
    """240x512，上下可以一直接。深色磚牆加一點遠景"""
    atlas = load("tiles/%s.png" % ("lava" if area == 2 else "castle"))
    rnd = random.Random(7 + area)
    im = Image.new("RGBA", (240, 512), RGBA["K"])
    for r in range(64):
        for c in range(-1, 15):
            x = c * 16 + (r % 2) * 8
            k = rnd.choice([0, 0, 0, 1, 1, 2, 3, 4, 5]) if rnd.random() < .93 else rnd.choice([6, 7])
            b = atlas.crop((k * 16, 14 * 8, k * 16 + 16, 15 * 8))
            im.paste(b, (x, r * 8))
    if area == 1:       # 鐘樓：偏青
        px = im.load()
        for y in range(512):
            for x in range(240):
                r, g, b, _ = px[x, y]
                px[x, y] = (round(r * .55), round(g * 1.15), round(b * .82), 255)
    lift = [(1.0, 1.45, 1.75), (1.0, 1.75, 1.7), (2.0, 1.25, 1.35)][area]
    add = [(6, 12, 24), (2, 20, 24), (26, 8, 14)][area]

    def stamp(inside, k=1.0):
        px = im.load()
        for y in range(512):
            for x in range(240):
                if inside(x, y):
                    r, g, b, _ = px[x, y]
                    px[x, y] = tuple(min(90, round(v * f + a * k)) for v, f, a in zip((r, g, b), lift, add)) + (255,)
    if area == 0:       # 高窗
        for wx, wy in ((40, 60), (150, 210), (70, 370)):
            def win(x, y):
                dx, dy = x - wx, y - wy
                if not (0 <= dx < 44 and 0 <= dy < 84):
                    return False
                if dy < 22 and (dx - 21.5) ** 2 + (dy - 22) ** 2 > 22 ** 2:
                    return False
                return dx in (0, 1, 2, 41, 42, 43) or dy > 80 or dx in (21, 22) or dy in (44, 45) or (dy < 22 and (dx - 21.5) ** 2 + (dy - 22) ** 2 > 18.5 ** 2)
            stamp(win)
    elif area == 1:     # 大齒輪
        for gx, gy, gr, n in ((60, 90, 52, 14), (176, 190, 66, 18), (50, 330, 40, 12), (170, 430, 48, 14)):
            def cog(x, y):
                d = math.hypot(x - gx, y - gy)
                a = math.atan2(y - gy, x - gx)
                rim = gr + (6 if math.cos(a * n) > 0 else 0)
                return gr - 12 < d < rim or d < 9 or (d < gr and abs(math.sin(a * 2)) < 3.2 / max(d, 1))
            stamp(cog)
    else:               # 發亮的裂縫
        rnd2 = random.Random(3)
        cracks = set()
        for _ in range(9):
            x, y = rnd2.randrange(20, 220), rnd2.randrange(0, 512)
            for _ in range(rnd2.randrange(26, 60)):
                cracks |= {(x % 240, y % 512), ((x + 1) % 240, y % 512)}
                x += rnd2.choice([-1, 0, 1, 1]); y += rnd2.choice([0, 1, 1])
        stamp(lambda x, y: (x, y) in cracks, 1.6)
        # 牆洞裡流下來的岩漿，暗一點，不跟前景搶
        px = im.load()
        for wx, wy, wh in ((34, 40, 120), (168, 170, 150), (90, 330, 130)):
            for y in range(wh):
                for x in range(26):
                    edge = x in (0, 1, 24, 25) or y < 2
                    if y < 9 and (x - 12.5) ** 2 + (y - 9) ** 2 * 1.6 > 13 ** 2:
                        continue
                    q = (wx + x, (wy + y) % 512)
                    if edge:
                        px[q] = (30, 20, 38, 255)
                    elif y > wh - 26:       # 底下積一池
                        px[q] = (72, 34, 60, 255) if y == wh - 26 or (x + y) % 11 == 0 else (48, 22, 46, 255)
                    elif 8 <= x <= 17:
                        px[q] = (70, 32, 58, 255) if (x in (10, 14) and (y // 5 + x) % 3) else (44, 20, 44, 255)
                    else:
                        px[q] = (16, 6, 12, 255)
    return im


def tiles(area):
    """每一區的地形零件，從原版圖集切"""
    a = load("tiles/%s.png" % ("lava" if area == 2 else "castle"))
    if area == 1:
        top = a.crop((0, 0, 128, 64))
        keep = a.crop((0, 0, 96, 64))
        a = swap(top, {"d": "t", "D": "n"})
        a.paste(keep, (0, 0))
    def cut(name, x, y, w, h):
        return (f"t{area}_{name}", a.crop((x * 8, y * 8, (x + w) * 8, (y + h) * 8)))
    out = [cut("wall_l0", 12, 0, 1, 1), cut("wall_l1", 12, 1, 1, 1), cut("wall_r0", 13, 0, 1, 1), cut("wall_r1", 13, 1, 1, 1), cut("brick", 14, 0, 1, 1)]
    if area == 0:
        out += [cut("grass_l", 0, 0, 2, 2), cut("grass_m0", 2, 0, 2, 2), cut("grass_m1", 4, 0, 2, 2), cut("grass_r", 5, 0, 2, 2),
                cut("spike_l", 7, 0, 2, 2), cut("spike_m", 8, 0, 1, 2), cut("spike_r", 8, 0, 2, 2),
                cut("spring", 0, 2, 3, 1), cut("spring_down", 3, 2, 3, 1),
                cut("frag", 0, 4, 3, 1), cut("frag_1", 3, 4, 3, 1), cut("frag_2", 9, 4, 3, 1), cut("frag_3", 12, 4, 3, 1)]
        for i in range(8):
            out.append(cut(f"belt_{i}", [0, 3, 6, 9, 12, 0, 3, 6][i], 5 + i // 5, 3, 1))
        b = load("tiles/castle.png")
        for i in range(3):
            out.append((f"torch_{i}", b.crop(((13 + i) * 8, 64, (14 + i) * 8, 88))))
        out.append(("banner", b.crop((0, 64, 16, 88))))
        out.append(("window", b.crop((16, 64, 32, 88))))
    return out


def main():
    parts = {}
    for f in sorted(SRC.glob("*.png")):
        parts[f.stem] = Image.open(f).convert("RGBA")
    for area in range(3):
        for n, im in tiles(area):
            parts[n] = im
        parts[f"bg_{area}"] = bg(area)
    for n in ("idle_0", "idle_1", "run_0", "run_1", "run_2", "run_3", "fall_0", "fall_1", "bounce_0", "dying_0", "dying_1", "dying_2"):
        im = new(24, 24)
        put(im, load(f"player/{n}.png"), (0, 4))
        parts[f"p_blue_{n}"] = im
    frames = ["idle_0", "idle_1", "run_0", "run_1", "run_2", "run_3", "fall_0", "fall_1", "bounce_0", "dying_0", "dying_1", "dying_2"]
    for o in ("frog", "bunny", "bee", "santa", "ice", "witch", "gold"):
        sheet = load(f"player/outfits/{o}.png")
        for i, n in enumerate(frames):
            parts[f"p_{o}_{n}"] = sheet.crop((i * 24, 0, i * 24 + 24, 24))
    for o in ("blue", "frog", "bunny", "bee", "santa", "ice", "witch", "gold"):   # 落地蹲一下：少兩列
        src = parts[f"p_{o}_idle_0"]
        im = new(24, 24)
        rows = [y for y in range(24) if y not in (10, 17)]
        for i, y in enumerate(rows):
            put(im, src.crop((0, y, 24, y + 1)), (0, i + 2))
        parts[f"p_{o}_land_0"] = im
    for n in ("slime_0", "slime_1", "slime_dead", "bat_0", "bat_1", "bat_2", "bat_dead"):
        parts[n] = load(f"mobs/{n}.png")
    for n in ("jelly_0", "jelly_1", "shell_0", "shell_1", "shell_dead", "ball_0", "ball_1", "ball_dead", "ghost_0", "ghost_1", "ghost_dead",
              "brick_0", "brick_1", "brick_gem", "spike_crack", "flash_0", "flash_1"):
        parts[n] = load(f"gun/{n}.png")
    for n in ("gem", "gem_1"):
        parts[n] = load(f"items/{n}.png")
    parts["i_blast"] = load("items/power_blast.png")
    for n in ("heart", "heart_off", "hand", "logo", "music", "music_off", "sfx", "sfx_off", "dress", "cup"):
        parts[n] = load(f"ui/{n}.png")
    # 公主的剪影，外面多一格：連擊時當金邊和殘影，公主本人永遠是原色
    for n in [k for k in parts if k.startswith("p_")]:
        src = parts[n]
        im = new(src.width + 2, src.height + 2)
        for y in range(src.height):
            for x in range(src.width):
                if src.getpixel((x, y))[3]:
                    for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
                        im.putpixel((x + 1 + dx, y + 1 + dy), RGBA["w"])
        parts["o" + n] = im
    parts["dot"] = Image.new("RGBA", (4, 4), RGBA["w"])
    # 被打到那幾格要整隻變白的
    for n in list(parts):
        if n.split("_")[0] in ("slime", "bat", "jelly", "shell", "ball", "ghost", "bombs", "bomb", "gear", "cannon", "cuckoo", "lava", "mini", "ember", "beast", "boss", "balloon") and not n.startswith("beast_icon") and "skin" not in n:
            im = parts[n].copy()
            px = im.load()
            for y in range(im.height):
                for x in range(im.width):
                    if px[x, y][3]:
                        px[x, y] = RGBA["w"]
            parts["W" + n] = im
    # 三區的吃塔怪顏色不一樣：吞了大鐘變藍、吞了岩漿變橘
    for n in [k for k in parts if k.split("_")[0] in ("beast", "boss") and "tongue" not in k and "fire" not in k and "gears" not in k]:
        parts["1" + n] = swap(parts[n], {"r": "b", "p": "n", "o": "B"})
        parts["2" + n] = swap(parts[n], {"r": "o", "p": "r", "o": "y"})
        if n == "boss_open":        # 嘴裡的舌頭還是紅的
            old, blue = parts[n], parts["1" + n]
            for y in range(8, 64):
                for x in range(66, 158):
                    if old.getpixel((x, y)) == RGBA["o"]:
                        blue.putpixel((x, y), RGBA["o"])
    # 能踩的怪不用紅色系，紅的一律不能踩。每一區換一個顏色：黃、綠、灰白
    soft = ("slime", "jelly", "bat", "shell", "bombs", "cannon", "cuckoo")
    look = [{"o": "y", "r": "o", "y": "w"}, {"o": "l", "r": "g", "y": "w"}, {"o": "w", "r": "s", "y": "c"}]
    for n in [k for k in parts if k.split("_")[0] in soft]:
        src = parts[n]
        for a in (2, 1, 0):
            parts[(str(a) if a else "") + n] = swap(src, look[a])
    for n in [k for k in parts if k.split("_")[0] in ("lava", "mini")]:
        parts[n] = swap(parts[n], {"r": "o", "o": "y", "y": "w", "p": "o"})
    for n in [k for k in parts if k.split("_")[0] == "ember"]:
        parts[n] = swap(parts[n], {"y": "o", "o": "r", "r": "p"})
    # 地形：機房是鐵板，熔岩區是裂縫發光的石頭
    for n in [k for k in parts if k.startswith("t0_grass") or k.startswith("t0_frag")]:
        flat = parts[n].copy()
        if "grass" in n:
            for x in range(flat.width):
                for y in range(7):
                    flat.putpixel((x, y), (0, 0, 0, 0))
                if flat.getpixel((x, 8))[3]:
                    flat.putpixel((x, 7), RGBA["w"])
        parts["1" + n] = swap(flat, {"l": "s", "g": "d", "t": "D", "y": "w"}) if "grass" in n else parts[n]
        rock = swap(parts[n], {"l": "s", "g": "d", "t": "D", "s": "o", "d": "r", "w": "s", "y": "s"} if "grass" in n else {"l": "s", "t": "p", "y": "o", "s": "d"})
        parts["2" + n] = rock
    ok = set(RGBA.values())
    for n, im in parts.items():
        if n.startswith("bg_"):
            continue
        for _, c in im.getcolors(9999):
            assert c[3] == 0 or c in ok, (n, c)
    # 塞進一張 1024 寬的圖，每張四周空一點，免得取樣吃到隔壁
    order = sorted(parts, key=lambda n: (-parts[n].height, -parts[n].width, n))
    size = 1024
    x = y = 1
    row = 0
    where = {}
    for n in order:
        im = parts[n]
        if x + im.width + 1 > size:
            x = 1
            y += row + 2
            row = 0
        where[n] = (x, y, im.width, im.height)
        x += im.width + 2
        row = max(row, im.height)
    high = 256
    while high < y + row + 2:
        high *= 2
    sheet = new(size, high)
    for n, (x, y, w, h) in where.items():
        sheet.paste(parts[n], (x, y))
    sheet.save(OUT / "atlas.png", optimize=True)
    json.dump({n: list(v) for n, v in sorted(where.items())}, open(OUT / "atlas.json", "w"), separators=(",", ":"))
    print(len(parts), "張", sheet.size, (OUT / "atlas.png").stat().st_size // 1000, "KB")


main()
