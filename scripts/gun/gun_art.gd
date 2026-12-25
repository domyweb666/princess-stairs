extends RefCounted
## 往下開槍原型的圖：原版有的直接用原版（assets/tiles、player、mobs、items、ui），沒有的用 assets/gun/（tools/gun_art/draw_gun.py 產生）。
## 規矩照原版，寫在 STYLE_GUIDE.md：一點 3 px、只用 Sweetie 16、不透明、座標對齊 3 px。
## 一眼要看懂的只有一條：身上有鋼刺的不能踩，要用射的；圓頂的都能踩。

const Rules := preload("res://scripts/gun/gun_rules.gd")
const T := Rules.T
const F := Rules.F
const R := Rules.Relic
const PX := 3.0
const TILE := 24.0

const C_BG := Color("03050c")
const C_TEXT := Color("f4f4f4")
const C_DIM := Color("94b0c2")
const C_OFF := Color("333c57")
const C_GOLD := Color("ffcd75")
const C_MOB := Color("ef7d57")
const C_HURT := Color("b13e53")
const C_STONE := Color("566c86")
const C_ITEM := Color("41a6f6")
const C_GEM := Color("73eff7")
const C_GRASS := Color("a7f070")
const C_CARPET := Color("5d275d")
const RING := [Color("f4f4f4"), Color("ffcd75"), Color("ef7d57")]
## 子彈由頭到尾的顏色，連擊越高換一組
const SHOT := [
	[Color("f4f4f4"), Color("ffcd75"), Color("ef7d57")],
	[Color("f4f4f4"), Color("ffcd75"), Color("b13e53")],
	[Color("f4f4f4"), Color("73eff7"), Color("41a6f6")],
	[Color("ffcd75"), Color("a7f070"), Color("73eff7")],
]

const HERO := {
	"idle": [preload("res://assets/player/idle_0.png"), preload("res://assets/player/idle_1.png")],
	"run": [preload("res://assets/player/run_0.png"), preload("res://assets/player/run_1.png"), preload("res://assets/player/run_2.png"), preload("res://assets/player/run_3.png")],
	"fall": [preload("res://assets/player/fall_0.png"), preload("res://assets/player/fall_1.png")],
	"bounce": [preload("res://assets/player/bounce_0.png")],
	"land": [preload("res://assets/gun/land_0.png")],
	"dying": [preload("res://assets/player/dying_0.png"), preload("res://assets/player/dying_1.png"), preload("res://assets/player/dying_2.png")],
}
const HERO_FPS := {"idle": 3.0, "run": 10.0, "fall": 6.0, "bounce": 1.0, "land": 1.0, "dying": 5.0}
const FOES := {
	F.JELLY: [preload("res://assets/gun/jelly_0.png"), preload("res://assets/gun/jelly_1.png")],
	F.SLIME: [preload("res://assets/mobs/slime_0.png"), preload("res://assets/mobs/slime_1.png")],
	F.BAT: [preload("res://assets/mobs/bat_0.png"), preload("res://assets/mobs/bat_1.png"), preload("res://assets/mobs/bat_2.png"), preload("res://assets/mobs/bat_1.png")],
	F.SHELL: [preload("res://assets/gun/shell_0.png"), preload("res://assets/gun/shell_1.png")],
	F.BALL: [preload("res://assets/gun/ball_0.png"), preload("res://assets/gun/ball_1.png")],
	F.GHOST: [preload("res://assets/gun/ghost_0.png"), preload("res://assets/gun/ghost_1.png")],
}
const FOE_FPS := {F.JELLY: 7.0, F.SLIME: 5.0, F.BAT: 10.0, F.SHELL: 5.0, F.BALL: 7.0, F.GHOST: 6.0}
const DEAD := {
	F.JELLY: preload("res://assets/mobs/slime_dead.png"), F.SLIME: preload("res://assets/mobs/slime_dead.png"),
	F.BAT: preload("res://assets/mobs/bat_dead.png"), F.SHELL: preload("res://assets/gun/shell_dead.png"),
	F.BALL: preload("res://assets/gun/ball_dead.png"), F.GHOST: preload("res://assets/gun/ghost_dead.png"),
}
## 圖的底邊在怪物中心下面多遠
const FOE_FOOT := {F.JELLY: 18.0, F.SLIME: 18.0, F.BAT: 18.0, F.SHELL: 18.0, F.BALL: 36.0, F.GHOST: 27.0}
const ATLAS := [preload("res://assets/tiles/castle.png"), preload("res://assets/tiles/lava.png")]
const GEM := [preload("res://assets/items/gem.png"), preload("res://assets/items/gem_1.png")]
const HEART := preload("res://assets/ui/heart.png")
const HEART_OFF := preload("res://assets/ui/heart_off.png")
const BRICK := [preload("res://assets/gun/brick_0.png"), preload("res://assets/gun/brick_1.png")]
const BRICK_GEM := preload("res://assets/gun/brick_gem.png")
const CRACK := preload("res://assets/gun/spike_crack.png")
const ALTAR := [preload("res://assets/gun/altar_0.png"), preload("res://assets/gun/altar_1.png")]
const PARASOL := [preload("res://assets/gun/parasol_0.png"), preload("res://assets/gun/parasol_1.png"), preload("res://assets/gun/parasol_2.png")]
const PARASOL_OFF := [preload("res://assets/gun/parasol_0_off.png"), preload("res://assets/gun/parasol_1_off.png"), preload("res://assets/gun/parasol_2_off.png")]
const FLASH := [preload("res://assets/gun/flash_0.png"), preload("res://assets/gun/flash_1.png")]
const ICONS := {
	R.SPREAD: preload("res://assets/gun/icon_spread.png"), R.BLAST: preload("res://assets/items/power_blast.png"),
	R.PAIN: preload("res://assets/gun/icon_pain.png"), R.AIRSTEP: preload("res://assets/gun/icon_airstep.png"),
	R.BOUNCE: preload("res://assets/gun/icon_bounce.png"), R.RELOAD: preload("res://assets/gun/icon_reload.png"),
	R.GRAZE: preload("res://assets/gun/icon_graze.png"), R.SHARDS: preload("res://assets/gun/icon_shards.png"),
	R.HEAL: preload("res://assets/ui/heart.png"), R.AMMO: preload("res://assets/gun/icon_ammo.png"),
}

const NAMES := {
	R.SPREAD: "散彈傘", R.BLAST: "踩爆", R.PAIN: "受虐狂錢包", R.AIRSTEP: "踏空者", R.BOUNCE: "彈性折射",
	R.RELOAD: "寶石上膛", R.GRAZE: "蜻蜓點水", R.SHARDS: "碎磚成彈", R.HEAL: "補血", R.AMMO: "大彈匣",
}
## 一行最多 5 個字，字級只有 36
const LINES := {
	R.SPREAD: ["一次射三發", "只用一顆"],
	R.BLAST: ["踩到就爆炸", "旁邊一起炸"],
	R.PAIN: ["受傷補滿", "彈藥，四周", "噴出子彈"],
	R.AIRSTEP: ["子彈用完", "再按一下", "空中又能跳"],
	R.BOUNCE: ["子彈打到", "平台會彈", "起來再打"],
	R.RELOAD: ["撿 4 顆寶石", "補 1 發子彈"],
	R.GRAZE: ["落地馬上跳", "連擊不會斷"],
	R.SHARDS: ["磚塊射破後", "碎片會傷人"],
	R.HEAL: ["補回 2 條命"],
	R.AMMO: ["彈藥多 2 發"],
}

static var _white := {}


## 被打到那幾拍整隻變白（原版的白 f4f4f4，不是純白）
static func white(tex: Texture2D) -> Texture2D:
	if not _white.has(tex):
		var im := tex.get_image()
		if im.is_compressed():
			im.decompress()
		im.convert(Image.FORMAT_RGBA8)
		for y in im.get_height():
			for x in im.get_width():
				if im.get_pixel(x, y).a > 0.1:
					im.set_pixel(x, y, C_TEXT)
		_white[tex] = ImageTexture.create_from_image(im)
	return _white[tex]


static func snap(v: float) -> float:
	return roundf(v / PX) * PX


## 底邊中心對齊 foot 畫一張圖，放大 zoom 倍、對齊像素格
static func sprite(c: CanvasItem, tex: Texture2D, foot: Vector2, flip := false, tint := Color.WHITE, zoom := PX) -> void:
	var sz := tex.get_size() * zoom
	var p := Vector2(snap(foot.x - sz.x / 2.0), snap(foot.y - sz.y))
	c.draw_texture_rect(tex, Rect2(p, Vector2(-sz.x if flip else sz.x, sz.y)), false, tint)


## 圖集裡的一格磚
static func atlas(c: CanvasItem, theme: int, at: Vector2i, p: Vector2) -> void:
	c.draw_texture_rect_region(ATLAS[theme], Rect2(p, Vector2(TILE, TILE)), Rect2(at.x * 8, at.y * 8, 8, 8))


## 關卡一格 48 px = 圖集 2 格寬。p 是站得到的那條線的左端；n 是第幾格，中段用來輪花樣
static func tile(c: CanvasItem, theme: int, k: int, p: Vector2, t: float, left: bool, right: bool, n: int, cracked := false) -> void:
	match k:
		T.STONE:                    # 原版的草地平台：草葉那列在站立面上方
			for i in 2:
				var end := left and i == 0 or right and i == 1
				var col := (0 if i == 0 else 6) if end else 1 + posmod(n * 4 + i * 2, 5)
				for j in 2:
					atlas(c, theme, Vector2i(col, j), p + Vector2(i, j - 1) * TILE)
		T.SPIKE:
			for i in 2:
				var end := left and i == 0 or right and i == 1
				for j in 2:
					atlas(c, theme, Vector2i(7 + ((0 if i == 0 else 2) if end else 1), j), p + Vector2(i, j - 1) * TILE)
			if cracked:
				c.draw_texture_rect(CRACK, Rect2(p - Vector2(0, TILE), Vector2(48, 48)), false)
		T.SPRING:
			for i in 2:
				atlas(c, theme, Vector2i(i * 2, 2), p + Vector2(i * TILE, 0))
		T.BRICK, T.COIN_BRICK:
			var tex: Texture2D = BRICK_GEM if k == T.COIN_BRICK else BRICK[posmod(n, 2)]
			c.draw_texture_rect(tex, Rect2(p, tex.get_size() * PX), false)
		T.ALTAR:
			var tex: Texture2D = ALTAR[int(t * 4.0) % 2]
			c.draw_texture_rect(tex, Rect2(p, tex.get_size() * PX), false)


static func gem(c: CanvasItem, p: Vector2, t: float, id: int) -> void:
	sprite(c, GEM[1 if int(t * 6.0 + id) % 8 == 0 else 0], p + Vector2(0, 12))


## p 是怪物中心。look：獨眼往哪邊看
static func foe(c: CanvasItem, kind: int, p: Vector2, t: float, dir: int, lit: bool, look: Vector2) -> void:
	var set_: Array = FOES[kind]
	var tex: Texture2D = set_[int(t * FOE_FPS[kind]) % set_.size()]
	var foot := p + Vector2(0, FOE_FOOT[kind])
	sprite(c, white(tex) if lit else tex, foot, dir < 0 and kind != F.GHOST and kind != F.BALL)
	if kind == F.GHOST:
		var at := Vector2(snap(foot.x - 28.5), snap(foot.y - 57.0)) + Vector2(27, 27) + (look * Vector2(2.4, 1.4)).round() * PX
		c.draw_rect(Rect2(at - Vector2(3, 3), Vector2(9, 9)), Color("1a1c2c"))


## 子彈：一串方塊，頭最大，不旋轉圖片，斜著飛也不會出現歪的像素
static func shot(c: CanvasItem, p: Vector2, v: Vector2, tier: int, t: float) -> void:
	var cols: Array = SHOT[tier]
	var turn := int(t * 14.0) if tier == 3 else 0
	var big := PX * (4 + mini(tier, 2))
	for i in range(5, -1, -1):
		var s := maxf(PX, big - PX * (i / 2 if i < 4 else i - 1))
		var q := (p - v * i * 9.0 - Vector2(s, s) / 2.0).snapped(Vector2(PX, PX))
		c.draw_rect(Rect2(q, Vector2(s, s)), cols[(mini(i / 2, 2) + turn) % 3])


## 往外擴的方塊圈，跟原版踩怪爆炸同一套。share 0 到 1
static func ring(c: CanvasItem, at: Vector2, r: float, share: float) -> void:
	var size := PX * (4 - int(share * 3.0))
	for i in 20:
		var p := (at + Vector2.from_angle(TAU * i / 20.0) * r * (0.3 + 0.7 * share)).snapped(Vector2(PX, PX))
		c.draw_rect(Rect2(p - Vector2(size, size) / 2.0, Vector2(size, size)).abs(), RING[mini(int(share * 3.0), 2)])


## 一排彈藥格：亮的是還有的。mid 是整排上緣中心
static func pips(c: CanvasItem, mid: Vector2, total: int, lit: int, w: float, h: float, on: Color) -> void:
	var step := w + PX
	var x := snap(mid.x - (total * step - PX) / 2.0)
	var y := snap(mid.y)
	c.draw_rect(Rect2(x - PX, y - PX, total * step + PX, h + PX * 2), C_BG)
	for i in total:
		c.draw_rect(Rect2(x + i * step, y, w, h), on if i < lit else C_OFF)
