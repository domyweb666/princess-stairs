extends RefCounted
## 吃塔怪：所有清單和數值。規則在 dive_rules.gd，畫面在 dive_view.gd。
## 名字和說明是玩家會看到的字，改這裡就好。

enum Tile { NONE, STONE, BRICK, GEM_BRICK, SPIKE, SPRING, FRAG, BELT_L, BELT_R, PLANK, SLAB, HATCH }
enum Foe { JELLY, BAT, SLIME, SHELL, BALL, GHOST, BOMBS, GEAR, CANNON, CUCKOO, LAVA, MINI, EMBER, BALLOON, BOMB }

const T := Tile
const F := Foe
const COLS := 14
const CELL := 48.0
const WIDTH := COLS * CELL
const FLOOR_PX := 288.0         # 幾 px 算一樓

## 手感。單位：px、一拍 1/60 秒
## 2026-12-25 改快：煞車變短、踩怪不往上拋、連擊越高掉越快。為什麼和量到的數字在 docs/dive/4_節奏.md
const FEEL := {
	"rise": 0.86, "gravity": 1.06,      # 往上飛和往下掉的重力
	"run_max": 10.2, "run_acc": 2.2, "run_stop": 1.9, "turn": 4.2,
	"jump": 12.4, "stomp": 6.0, "spring": 12.6,
	"step_off": 5.0,            # 走出平台邊緣，一開始就掉這麼快
	"pound": 13.0,              # 掉到這麼快，腳下的磚直接撞破，不會被擋住
	"pound_keep": 0.72,         # 撞破磚以後剩下的速度
	"hp": 4, "hp_cap": 6, "safe": 75, "ammo": 8, "ammo_cap": 22,
	"hero_line": 468.0, "look": 9.0,    # 公主在畫面多高；掉越快鏡頭越往下看
}
const TOP := [14.0, 15.6, 17.4, 22.0]   # 沒連擊、一段、二段、流星，各自的最快下墜速度
const STOMP := [-3.6, -0.6, 4.6, 12.0]   # 踩到怪之後的速度：負的往上、正的繼續往下
const FIRE := [1.0, 0.9, 0.8, 0.6]      # 開槍間隔的倍率
const COMBO := [4, 12, 28]      # 空中連續打倒幾隻，子彈變強、掉更快；落地結帳
const COMBO_GEMS := [10, 25, 50]
const RUSH := 170               # 流星：連擊到頂的 2.8 秒，什麼都撞得破
const RUSH_AGAIN := 34          # 流星結束後要再連幾隻才有下一次
const BOOST := 34               # 驚險逃掉之後，衝刺幾拍
const BOOST_ADD := 4.0

## 打擊停頓幾秒。只有一下，不能把速度吃掉
const STOP := {"stomp": 0.028, "kill": 0.012, "hit": 0.0, "blast": 0.03, "pay": 0.03, "balloon": 0.0, "pound": 0.016, "close": 0.1, "rush": 0.09, "crash": 0.06, "hurt": 0.11, "bite": 0.15, "swallow": 0.1, "gate": 0.04}

# ---------- 怪 ----------
## hp、碰到會痛的半寬半高（比圖小）、踩得到的半寬、圖的一半寬（檢查用）、寶石
const FOES := {
	F.JELLY: {"name": "飛史萊姆", "hp": 1, "hx": 13.0, "hy": 9.0, "stomp": 48.0, "gems": 1},
	F.BAT: {"name": "蝙蝠", "hp": 1, "hx": 13.0, "hy": 9.0, "stomp": 48.0, "gems": 1},
	F.SLIME: {"name": "史萊姆", "hp": 1, "hx": 13.0, "hy": 10.0, "stomp": 48.0, "gems": 1},
	F.SHELL: {"name": "頭盔史萊姆", "hp": 1, "hx": 15.0, "hy": 11.0, "stomp": 51.0, "gems": 3},
	F.BALL: {"name": "刺球", "hp": 2, "hx": 18.0, "hy": 18.0, "stomp": 0.0, "gems": 3},
	F.GHOST: {"name": "刺刺鬼", "hp": 3, "hx": 17.0, "hy": 17.0, "stomp": 0.0, "gems": 4},
	F.BOMBS: {"name": "炸彈史萊姆", "hp": 1, "hx": 13.0, "hy": 14.0, "stomp": 50.0, "gems": 2},
	F.GEAR: {"name": "齒輪怪", "hp": 3, "hx": 21.0, "hy": 21.0, "stomp": 0.0, "gems": 4},
	F.CANNON: {"name": "大砲", "hp": 2, "hx": 14.0, "hy": 10.0, "stomp": 50.0, "gems": 3},
	F.CUCKOO: {"name": "咕咕鳥", "hp": 1, "hx": 16.0, "hy": 10.0, "stomp": 54.0, "gems": 3},
	F.LAVA: {"name": "熔岩史萊姆", "hp": 2, "hx": 18.0, "hy": 14.0, "stomp": 54.0, "gems": 3},
	F.MINI: {"name": "小熔岩", "hp": 1, "hx": 10.0, "hy": 7.0, "stomp": 44.0, "gems": 1},
	F.EMBER: {"name": "火苗", "hp": 1, "hx": 13.0, "hy": 14.0, "stomp": 0.0, "gems": 2},
	F.BALLOON: {"name": "氣球", "hp": 1, "hx": 0.0, "hy": 0.0, "stomp": 50.0, "gems": 1},
	F.BOMB: {"name": "炸彈", "hp": 1, "hx": 0.0, "hy": 0.0, "stomp": 0.0, "gems": 0},
}
const RED := [F.BALL, F.GHOST, F.GEAR, F.EMBER]      # 帶刺帶火的，不能踩
const HARMLESS := [F.BALLOON, F.BOMB]
const CANNON_TELL := 40        # 大砲進畫面到開火幾拍
const FOE_H := 18.0             # 站在平台上的怪，中心離地多高

# ---------- 傘 ----------
## cost 幾發、every 幾拍一次、keep 開槍後留下幾成下墜速度、recoil 至少煞到多慢（負的＝往上頂；首領戰只看這個）
const GUNS := {
	"gun": {"name": "機槍傘", "say": ["一發一發", "最穩"], "cost": 1, "every": 7, "keep": 0.42, "recoil": 0.7},
	"scatter": {"name": "散彈傘", "say": ["一次六發", "把你往上頂"], "cost": 2, "every": 17, "keep": 0.0, "recoil": -2.0},
	"laser": {"name": "雷射傘", "say": ["貫穿整條", "用 3 發"], "cost": 3, "every": 22, "keep": 0.0, "recoil": -4.5},
	"burst": {"name": "連發傘", "say": ["一按三連發", "用 2 發"], "cost": 2, "every": 15, "keep": 0.3, "recoil": 0.2},
	"swing": {"name": "甩傘", "say": ["往你移動的", "方向斜射"], "cost": 1, "every": 5, "keep": 0.62, "recoil": 2.2},
	"bomb": {"name": "炸彈傘", "say": ["碰到就炸一圈", "用 3 發"], "cost": 3, "every": 18, "keep": 0.0, "recoil": -3.0},
	"boom": {"name": "迴旋傘", "say": ["會飛回來", "打得到上面"], "cost": 3, "every": 17, "keep": 0.2, "recoil": 0.0},
	"flame": {"name": "火焰傘", "say": ["短短的火", "慢慢往下燒"], "cost": 1, "every": 5, "keep": 0.4, "recoil": 0.4},
}

# ---------- 寶物 ----------
enum R { SPREAD, RICO, SHARDS, CASING, DRONE, BIGMAG, FOCUS, BLAST, SPIKEBOOT, HIGHB, CHAIN, FORK, AIRSTEP, GLIDE, GRAZE, RELOAD, GEMSHOT, MAGNET, PIGGY, PAIN, CANDLE, HEART, APPLE, CHILI, DANGER, DODGE, ECHO }
## icon 圖示、say 說明（一行最多 6 個全形字）、path 哪一路、many 能不能重複拿
const RELICS := {
	R.SPREAD: {"name": "旁邊也射", "icon": "spread", "path": "射", "say": ["每次開槍", "左右多一發"]},
	R.RICO: {"name": "彈性折射", "icon": "bounce", "path": "射", "say": ["子彈打到", "平台和牆", "會彈起來"]},
	R.SHARDS: {"name": "碎磚成彈", "icon": "shards", "path": "射", "say": ["磚塊射破後", "碎片會傷人"]},
	R.CASING: {"name": "往上噴", "icon": "casing", "path": "射", "say": ["開槍時傘尖", "往上噴火花", "打得到上面"]},
	R.DRONE: {"name": "小跟班", "icon": "drone", "path": "射", "say": ["跟著你一起", "開槍", "不用子彈"]},
	R.BIGMAG: {"name": "大彈匣", "icon": "ammo", "path": "射", "say": ["子彈上限", "多 3 發"], "many": true},
	R.FOCUS: {"name": "最後一發", "icon": "focus", "path": "射", "say": ["用光子彈的", "那一槍", "會爆炸"]},
	R.BLAST: {"name": "踩爆", "icon": "blast", "path": "踩", "say": ["踩到就爆炸", "旁邊一起炸"]},
	R.SPIKEBOOT: {"name": "鋼釘鞋", "icon": "spikeboot", "path": "踩", "say": ["有刺也能踩", "每次離地", "可踩一隻"]},
	R.HIGHB: {"name": "彈簧底", "icon": "highb", "path": "踩", "say": ["踩怪彈更高", "離怪獸近時", "不會多彈"]},
	R.CHAIN: {"name": "連環閃電", "icon": "chain", "path": "踩", "say": ["踩到一隻", "電到最近的", "另外兩隻"]},
	R.FORK: {"name": "野餐籃", "icon": "fork", "path": "踩", "say": ["不落地", "連踩 5 隻", "補 1 血"]},
	R.AIRSTEP: {"name": "踏空者", "icon": "airstep", "path": "空中", "say": ["子彈用完", "再按一下", "空中又能跳"]},
	R.GLIDE: {"name": "緩降傘", "icon": "glide", "path": "空中", "say": ["子彈用完後", "按住", "慢慢飄"]},
	R.GRAZE: {"name": "蜻蜓點水", "icon": "graze", "path": "空中", "say": ["落地馬上跳", "連擊不會斷"]},
	R.RELOAD: {"name": "寶石上膛", "icon": "reload", "path": "寶石", "say": ["撿 4 顆寶石", "補 1 發子彈"]},
	R.GEMSHOT: {"name": "寶石飛彈", "icon": "gemshot", "path": "寶石", "say": ["撿 3 顆寶石", "飛出一發", "會追怪"]},
	R.MAGNET: {"name": "大磁鐵", "icon": "magnet", "path": "寶石", "say": ["遠遠的寶石", "也會飛過來", "怪多掉 1 顆"]},
	R.PIGGY: {"name": "撲滿", "icon": "piggy", "path": "寶石", "say": ["每過一關", "寶石多四成", "最多 60"]},
	R.PAIN: {"name": "受虐狂錢包", "icon": "pain", "path": "受傷", "say": ["受傷會噴", "寶石和子彈", "彈藥補滿"]},
	R.CANDLE: {"name": "刺蝟披風", "icon": "candle", "path": "受傷", "say": ["受傷後無敵", "多一倍時間", "還能撞死怪"]},
	R.HEART: {"name": "大愛心", "icon": "bigheart", "path": "受傷", "say": ["血量上限", "多 1 格", "再補 1 血"], "many": true},
	R.APPLE: {"name": "草莓蛋糕", "icon": "apple", "path": "受傷", "say": ["補 3 血"], "many": true},
	R.CHILI: {"name": "辣椒醬", "icon": "chili", "path": "怪獸", "say": ["牠吃到怪", "就會嗆到", "停下來"]},
	R.DANGER: {"name": "玩火", "icon": "danger", "path": "怪獸", "say": ["離怪獸很近", "傷害兩倍", "寶石兩倍"]},
	R.DODGE: {"name": "驚險", "icon": "dodge", "path": "怪獸", "say": ["躲過牠的招", "子彈補滿", "牠會愣住"]},
	R.ECHO: {"name": "以牙還牙", "icon": "echo", "path": "怪獸", "say": ["打倒怪時", "怪獸後退", "多一倍"]},
}

# ---------- 衣服（八種規則） ----------
const OUTFITS := {
	"blue": {"name": "藍洋裝", "say": "最好上手，什麼都剛剛好"},
	"bunny": {"name": "兔子裝", "say": "掉得比較慢，子彈少 1 發"},
	"frog": {"name": "青蛙裝", "say": "踩怪彈得高，跳得也高，血少 1 格"},
	"santa": {"name": "聖誕裝", "say": "帶 60 顆寶石出門，商店半價，寶物只有兩個可選"},
	"bee": {"name": "蜜蜂裝", "say": "踩帶刺的怪不會受傷，但一次用掉 3 發子彈"},
	"witch": {"name": "女巫裝", "say": "每一關隨機換一把傘，子彈多 3 發"},
	"ice": {"name": "冰雪裝", "say": "吃塔怪慢兩成，但是腳會滑"},
	"gold": {"name": "黃金裝", "say": "寶石兩倍，只有 2 格血"},
}

# ---------- 關卡 ----------
const AREAS := ["城堡塔樓", "鐘樓機房", "熔岩深處"]
## floors 幾樓、speed 怪獸自己爬多快（px/拍，公主停下來牠就這樣逼近）、want 平常想貼到離頭頂多遠、tier 用到第幾段難度的關卡、moves 怪獸會的招
const STAGES := [
	{"area": 0, "floors": 30, "speed": 3.0, "want": 300.0, "tier": 0, "moves": ["lunge"]},
	{"area": 0, "floors": 38, "speed": 3.5, "want": 285.0, "tier": 1, "moves": ["lunge", "lunge", "tongue"]},
	{"area": 0, "floors": 44, "speed": 4.0, "want": 275.0, "tier": 2, "moves": ["lunge", "lunge", "tongue"]},
	{"area": 1, "floors": 48, "speed": 4.5, "want": 270.0, "tier": 0, "moves": ["lunge", "lunge", "spit"]},
	{"area": 1, "floors": 52, "speed": 5.0, "want": 260.0, "tier": 1, "moves": ["lunge", "lunge", "tongue", "spit"]},
	{"area": 1, "floors": 54, "speed": 5.5, "want": 250.0, "tier": 2, "moves": ["lunge", "lunge", "tongue", "spit"]},
	{"area": 2, "floors": 58, "speed": 5.9, "want": 250.0, "tier": 0, "moves": ["lunge", "lunge", "tongue", "inhale"]},
	{"area": 2, "floors": 62, "speed": 6.3, "want": 240.0, "tier": 1, "moves": ["lunge", "lunge", "tongue", "spit", "inhale"]},
	{"area": 2, "floors": 66, "speed": 6.8, "want": 230.0, "tier": 2, "moves": ["lunge", "lunge", "tongue", "spit", "inhale"]},
]
const PER_AREA := 3

## 樓梯間的洞通到哪：mult 是關卡長度倍率，foes 是多擺幾成怪，beast 是怪獸速度倍率
const ROUTES := {
	"plain": {"name": "往下", "say": "", "icon": "i_r_short", "len": 1.0, "foes": 0.0, "beast": 1.0},
	"shop": {"name": "商店街", "say": "兩間商店", "icon": "i_r_shop", "len": 1.0, "foes": 0.0, "beast": 1.0},
	"arms": {"name": "武器庫", "say": "兩把傘", "icon": "i_umb", "len": 1.0, "foes": 0.0, "beast": 1.0},
	"vault": {"name": "金庫", "say": "寶石兩倍 牠變快", "icon": "gem", "len": 1.0, "foes": 0.0, "beast": 1.18},
	"nest": {"name": "怪窩", "say": "怪多 寶物四選一", "icon": "i_r_nest", "len": 1.0, "foes": 0.5, "beast": 1.0},
	"short": {"name": "捷徑", "say": "很短 牠在生氣", "icon": "i_r_short", "len": 0.6, "foes": 0.0, "beast": 1.05},
	"boss": {"name": "吃塔怪的窩", "say": "跟牠算帳", "icon": "i_r_boss", "len": 0.0, "foes": 0.0, "beast": 1.0},
}

## 商店賣的
const GOODS := {
	"heal": {"name": "補 1 血", "icon": "heart", "price": 24},
	"apple": {"name": "補 3 血", "icon": "i_apple", "price": 56},
	"ammo": {"name": "子彈上限 +2", "icon": "i_ammo2", "price": 30},
	"heart": {"name": "血量上限 +1", "icon": "i_bigheart", "price": 75},
	"relic": {"name": "", "icon": "", "price": 48},
	"gun": {"name": "", "icon": "", "price": 0},
	"gems": {"name": "寶石", "icon": "chest", "price": 0},
}

# ---------- 局外解鎖：寶石一路累加，過門檻就解開 ----------
const START_GUNS := ["gun", "scatter", "burst"]
const START_RELICS := [R.SPREAD, R.CHAIN, R.BLAST, R.HIGHB, R.AIRSTEP, R.RELOAD, R.HEART, R.APPLE, R.ECHO, R.CASING, R.PAIN, R.CHILI]
const UNLOCKS := [
	[80, "gun", "swing"], [180, "relic", R.BIGMAG], [300, "outfit", "bunny"], [440, "relic", R.GLIDE],
	[600, "gun", "laser"], [780, "relic", R.MAGNET], [980, "outfit", "frog"], [1200, "relic", R.GEMSHOT],
	[1440, "gun", "boom"], [1700, "relic", R.FOCUS], [1980, "relic", R.GRAZE], [2280, "outfit", "santa"],
	[2600, "relic", R.SPIKEBOOT], [2950, "gun", "flame"], [3300, "relic", R.DANGER], [3700, "relic", R.FORK],
	[4100, "outfit", "bee"], [4550, "relic", R.RICO], [5000, "gun", "bomb"], [5500, "relic", R.DODGE],
	[6000, "outfit", "witch"], [6600, "relic", R.PIGGY], [7200, "relic", R.CANDLE], [7900, "relic", R.SHARDS],
	[8700, "outfit", "ice"], [9600, "relic", R.DRONE], [11000, "outfit", "gold"],
]
const HARD_MAX := 5             # 通關後塔長高，最多幾級

enum Cause { BITE, TONGUE, RUBBLE, FOE, SPIKE, ORB, BOSS, FLAME, CLAW, SIDE, FIRE, PENDULUM, HOT }
## 死因和下次怎麼辦
const WHY := {
	Cause.BITE: ["被吃塔怪咬到了！", "牠張大嘴就是要衝了，別煞車，往下掉"],
	Cause.TONGUE: ["被舌頭舔到了！", "口水滴下來的那一直線要趕快離開"],
	Cause.RUBBLE: ["被磚頭砸到了！", "紅色驚嘆號下面會掉磚頭"],
	Cause.SPIKE: ["踩到尖刺平台了！", "往下射兩發就會碎"],
	Cause.ORB: ["被砲彈打到了！", "大砲變黃就是要開火了"],
	Cause.BOSS: ["掉進吃塔怪嘴裡了！", "牠張嘴時往裡面射，不要踩進去"],
	Cause.SIDE: ["被側面射到了！", "牆上閃紅光的那個高度等一下會射"],
	Cause.FIRE: ["被火球打到了！", "火球從牠嘴裡扇形飛出來，站在空隙"],
	Cause.PENDULUM: ["被大鐘擺撞到了！", "它來回的時間固定，過了再到中間"],
	Cause.HOT: ["牠的臉燙到你了！", "冒煙的那半邊要燒起來，換另一邊跳"],
	Cause.CLAW: ["被大爪子掃到了！", "一直躲在牆邊，牠就會伸爪子過來"],
	Cause.FLAME: ["被火柱燒到了！", "冒煙的地方等一下會噴火"],
}

const TIPS := {
	F.SHELL: "頭盔會擋子彈，要從正上方踩",
	F.BAT: "牠左右飛得快，等牠到腳下再踩",
	F.CUCKOO: "小門打開牠就要衝出來，先離開那個高度",
	F.EMBER: "平台冒火花就是牠要跳起來了",
	F.GEAR: "齒輪不能踩，要射三發",
	F.LAVA: "射破會變成兩隻小的，踩就一次解決",
	F.BOMBS: "踩牠會留下炸彈，引吃塔怪來吃",
}


static func why(cause: int, kind: int) -> Array:
	if cause != Cause.FOE:
		return WHY[cause]
	var n: String = FOES[kind].name if FOES.has(kind) else "怪"
	if TIPS.has(kind):
		return ["被%s撞到" % n, TIPS[kind]]
	return ["被%s撞到" % n, "有刺有火的不能踩，要用射的" if kind in RED else "從正上方踩，或是先射掉"]
