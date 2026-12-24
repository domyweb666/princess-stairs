"""變大變小玩法的圖：能力圖示、特性圖示、蛋糕、裙子、裙子寶寶、冰地板。輸出到 assets/size/。
顏色只用 Sweetie 16。跑法：python tools/art/draw_size.py（要有 Pillow），之後讓 Godot 重新匯入。"""
import os
from PIL import Image

PAL = {'.': None, 'k': '1a1c2c', 'p': '5d275d', 'r': 'b13e53', 'o': 'ef7d57', 'y': 'ffcd75', 'l': 'a7f070', 'g': '38b764',
       't': '257179', 'n': '29366f', 'b': '3b5dc9', 's': '41a6f6', 'c': '73eff7', 'w': 'f4f4f4', 'h': '94b0c2', 'd': '566c86', 'e': '333c57'}
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'size')

ART = {
    # 越砸越快：往下衝的箭頭加速度線
    'rush': """
...h....h...
...h.yy.h...
.h...yy...h.
.h..oyyo..h.
.h..oyyo..h.
....oyyo....
.oooyyyyooo.
..oyyyyyyo..
...oyyyyo...
....oyyo....
.....oo.....
hh..hh..hh.h""",
    # 一路砸穿：箭頭穿過兩層地板
    'pierce': """
.....yy.....
.....yy.....
ggg..yy..ggg
ddd.oyyo.ddd
..h.oyyo.h..
.....yy.....
ggg..yy..ggg
ddd.oyyo.ddd
...oyyyyo...
....yyyy....
.....yy.....
............""",
    # 碎磚變蛋糕
    'crumbs': """
dd.......dd.
ddd..r..ddd.
.d..ww...d..
...wwwww....
..wwwwwww...
..yyyyyyy...
..oooooooh..
..yyyyyyy...
..oooooooh..
.d.......dd.
ddd.....ddd.
.dd......d..""",
    # 吃飽有護盾：盾牌上一塊蛋糕
    'full': """
.wwwwwwwwww.
.wssssssssw.
.wsssrssssw.
.wsswwwsssw.
.wswwwwwssw.
.wsyyyyyssw.
.wsoooooscw.
..wsssssscw.
..wssssssw..
...wssssw...
....wwww....
............""",
    # 變小無敵：小公主外面一圈光
    'ghost': """
...cccccc...
..c......c..
.c..y.y...c.
c...ooo....c
c...oyy....c
c...sss....c
c..sssss...c
c..sssss...c
.c..r.r...c.
..c......c..
...cccccc...
............""",
    # 擦刺得分：尖刺旁邊的星星
    'graze': """
.w......y...
.w......y...
.ww...yyyyy.
www....yyy..
www....y.y..
wwh.........
wwwh........
orrro.......
orrrro......
oooooo......
rorror......
............""",
    # 裙子炸彈
    'bomb': """
........y.o.
.......hoy..
......h..y..
...wssss....
..wssssss...
..ssssssss..
.sswwsswwss.
.ssssssssss.
sswssswssswb
bsssbsssbssb
.bbb.bbb.bb.
............""",
    # 炸出蛋糕
    'loot': """
o..y....y..o
.o........o.
...o.rr.o...
.....ww.....
y..wwwwww..y
...yyyyyy...
...oooooo...
y..yyyyyy..y
...oooooo...
.o........o.
o..y....y..o
............""",
    # 裙子寶寶
    'kid': """
............
.....y......
...yyyyy....
...ooooo....
..osssssо...
..sksssks...
..sksssks...
.ssrsssrss..
.sssskssss..
sswssswssws.
bsssbsssbsb.
..d.....d...""".replace('о', 'o'),
    # 寶寶擋刀
    'guard': """
......hhhhhh
..y...hwwwwh
yyyyy.hwsswh
ssssss.hsswh
sksks.hhsswh
sssss.hwsswh
srsrs.hwsswh
sssss.hwwwwh
wsswss.hwwh.
bssbss..hh..
.d..d.......
............""",
    # 瞬移回裙子
    'swap': """
..cccccc....
.c......c...
c........c..
......c..c.c
.......cccc.
...ss...cc..
..ssss......
..ssss......
.sswsss..c..
.sswsssccc..
bssbssb.c...
.bb.bb......""",
    # 慢動作
    'slow': """
.wwwwwwwwww.
..h......h..
..hyyyyyyh..
...hyyyyh...
....hyyh....
.....hy.....
....h.yh....
...h..y.h...
..h..yy..h..
..hyyyyyyh..
.wwwwwwwwww.
............""",
    # 彈簧不消失
    'springy': """
.yyyyyyyyyy.
.oooooooooo.
...h....h...
..wwwwwwww..
...h....h...
..wwwwwwww..
...h....h...
..wwwwwwww..
...h....h...
.dddddddddd.
............
............""",
    # 撞牆反彈
    'wall': """
dd..........
dh..........
dd.......yy.
dh......yy..
dd..y..yy...
dh.y..yy....
ddyyyyy.....
dh.y..yy....
dd..y..yy...
dh......oo..
dd.......oo.
dh..........""",
    # 不怕尖刺：靴子踩在尖刺上
    'thorns': """
...hhhh.....
...hwhh.....
...hwhh.....
...hwhhhh...
...hwwwhhhh.
..hhhhhhhhhh
..dddddddddd
............
.w..w..w..w.
.w..w..w..w.
www.wwwwwwww
rrrrrrrrrrrr""",
    # 天花板斷刺
    'snap': """
dddddddddddd
hhhhhhhhhhhh
.www....www.
.www....www.
..w......w..
..w......w..
.....w......
...y.w.y....
....www.....
..y.wwww.y..
.....y......
............""",
    # 大蛋糕：能力拿完的替代品
    'gift': """
.....y......
.....r......
....www.....
..wwwwwww...
..yyyyyyy...
..oooooooh..
.wwwwwwwww..
wwwwwwwwwww.
yyyyyyyyyyy.
ooooooooooo.
yyyyyyyyyyy.
hhhhhhhhhhhh""",
    # 地上的蛋糕：杯子蛋糕
    'cake': """
.....rr.....
....rwrr....
.....rr.....
...wwwwww...
..wwwwowww..
.wwywwwwwww.
.wwwwwwywww.
.hwwwwwwwwh.
..oyoyoyoy..
..oyoyoyoy..
...yoyoyo...
...oooooo...""",
    # 甩掉的那層裙子
    'skirt': """
....ssssss....
..ssssssssss..
.sswsssssswss.
sssswsssswssss
bsssbssssbsssb
.bbb.bbbb.bbb.""",
    # HUD：一層裙子亮、暗
    'layer': """
..sssssss..
.sssssssss.
sswsswsswss
bssbssbssbs
.bb.bb.bb..""",
    'layer_off': """
..eeeeeee..
.eeeeeeeee.
eeeeeeeeeee
eeeeeeeeeee
.ee.ee.ee..""",
    # 裙子寶寶跟著走的樣子
    'buddy_0': """
...y.y.y...
...yyyyy...
..sssssss..
..sksssks..
..sksssks..
.ssrsssrss.
sswssswssws
bsssbsssbss
..d.....d..""",
    'buddy_1': """
...y.y.y...
...yyyyy...
..sssssss..
..sssssss..
..sksssks..
.ssrsssrss.
sswssswssws
bsssbsssbss
...d...d...""",
    # 沾到的特性
    'trait_spring': """
yyyyyyyy
...hh...
.wwwwww.
...hh...
.wwwwww.
...hh...
.wwwwww.
dddddddd""",
    'trait_spike': """
...w....
...w..w.
.w.ww.w.
.w.ww.ww
wwwwwwww
wwwwwwww
orororor
rrrrrrrr""",
    'trait_ice': """
...ww...
.w.ww.w.
..wccw..
wwcccсww
wwccccww
..wccw..
.w.ww.w.
...ww...""".replace('с', 'c'),
}

# 冰地板：左端、中段、右端，各 8x11（上緣 1 px 雪、下面 2 px 冰柱）
ICE = """
.wwwwwwwwwwwwwwwwwwwwww.
wwccwwwwccccwwwccccwwwww
wccccccccccccccccccccccw
ccwwccccccccwwccccccccsc
cwcccccccccwccccccccccsc
cccccccsccccccccccsccssc
scccccsscccccccccssccsss
ssscsssssssccsssssssssss
bssssssbsssssssbssssssb.
..s..s...s...s....s.s...
..s......s........s....."""


# 窄縫關的鐵板、磚塊關的裂磚：左右接得起來的一段
STEEL = """
hhhhhhhhhhhhhhhh
wddddddddddddddw
ddhddddddddddhdd
dddddddddddddddd
deeeeeeeeeeeeeed
deddeddeddeddeed
deeeeeeeeeeeeeed
ddhddddddddddhdd
eeeeeeeeeeeeeeee
kkkkkkkkkkkkkkkk"""
BRICK = """
yyykyyyyyyyyykyy
oookoooookoookoo
ooookoookooookoo
oookkoookoooookr
rrrkrrrrrkrrrrkr
kkkkkkkkkkkkkkkk
ooooooookooookoo
oookooookoookooo
ookrooookkookooo
rrkrrrrrrkrrkrrr"""


def img(text):
    rows = [r for r in text.strip('\n').split('\n')]
    w = max(len(r) for r in rows)
    im = Image.new('RGBA', (w, len(rows)), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            c = PAL[ch]
            if c:
                im.putpixel((x, y), tuple(int(c[i:i + 2], 16) for i in (0, 2, 4)) + (255,))
    return im


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for name, text in ART.items():
        img(text).save(os.path.join(OUT, name + '.png'))
    img(ICE).save(os.path.join(OUT, 'ice.png'))
    img(STEEL).save(os.path.join(OUT, 'steel.png'))
    img(BRICK).save(os.path.join(OUT, 'brick.png'))
    print(len(ART) + 3, '張')
