extends RefCounted
## 畫圖的小工具。所有圖在一張大圖集 assets/dive/atlas.png（tools/dive_art/pack.py 拼的），名字查 atlas.json。
## 規矩照 STYLE_GUIDE.md：一點 3 px、只用 Sweetie 16、不透明、座標對齊 3 px、不旋轉不拉伸。

const SHEET := preload("res://assets/dive/atlas.png")
const PX := 3.0
const TILE := 24.0

const C_BG := Color("03050c")
const C_INK := Color("1a1c2c")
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
const C_GREEN := Color("38b764")
const C_PURPLE := Color("5d275d")
const C_MAIN := Color("3b5dc9")
const RING := [Color("f4f4f4"), Color("ffcd75"), Color("ef7d57")]
## 子彈由頭到尾的顏色，連擊越高換一組
const SHOT := [
	[Color("f4f4f4"), Color("ffcd75"), Color("ef7d57")],
	[Color("f4f4f4"), Color("ffcd75"), Color("b13e53")],
	[Color("f4f4f4"), Color("73eff7"), Color("41a6f6")],
	[Color("ffcd75"), Color("a7f070"), Color("73eff7")],
]

static var map := {}
static var skin := ""          # 吃塔怪現在哪一區的顏色


static func setup() -> void:
	if map.is_empty():
		var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/dive/atlas.json"))
		for k in j:
			map[k] = Rect2(j[k][0], j[k][1], j[k][2], j[k][3])


static func _rect(id: String) -> Rect2:
	if skin != "" and map.has(skin + id):
		return map[skin + id]
	return map[id]


static func snap(v: float) -> float:
	return roundf(v / PX) * PX


static func size(id: String) -> Vector2:
	return _rect(id).size


## 左上角對齊 at
static func put(ci: CanvasItem, id: String, at: Vector2, zoom := PX, flip := false, tint := Color.WHITE) -> void:
	var r := _rect(id)
	var p := Vector2(snap(at.x), snap(at.y))
	var s := r.size * zoom
	if flip:
		ci.draw_texture_rect_region(SHEET, Rect2(p, Vector2(-s.x, s.y)), r, tint)
	else:
		ci.draw_texture_rect_region(SHEET, Rect2(p, s), r, tint)


## 底邊中點對齊 foot
static func stand(ci: CanvasItem, id: String, foot: Vector2, flip := false, zoom := PX, tint := Color.WHITE) -> void:
	var s: Vector2 = _rect(id).size * zoom
	put(ci, id, foot - Vector2(s.x / 2.0, s.y), zoom, flip, tint)


## 正中間對齊
static func mid(ci: CanvasItem, id: String, c: Vector2, flip := false, zoom := PX, tint := Color.WHITE) -> void:
	put(ci, id, c - _rect(id).size * zoom / 2.0, zoom, flip, tint)


## 只畫圖的一部分（圖上的格子座標）
static func part(ci: CanvasItem, id: String, cut: Rect2, at: Vector2, zoom := PX) -> void:
	var r := _rect(id)
	ci.draw_texture_rect_region(SHEET, Rect2(Vector2(snap(at.x), snap(at.y)), cut.size * zoom), Rect2(r.position + cut.position, cut.size))


static func dot(ci: CanvasItem, at: Vector2, w: float, c: Color) -> void:
	ci.draw_texture_rect_region(SHEET, Rect2((at - Vector2.ONE * w / 2.0).snapped(Vector2(PX, PX)), Vector2(w, w)), Rect2(map["dot"].position + Vector2.ONE, Vector2(2, 2)), c)


static func box(ci: CanvasItem, r: Rect2, c: Color) -> void:
	ci.draw_texture_rect_region(SHEET, r, Rect2(map["dot"].position + Vector2.ONE, Vector2(2, 2)), c)


static func ring(ci: CanvasItem, c: Vector2, r: float, k: float) -> void:
	var now := r * (0.35 + 0.65 * k)
	for i in 20:
		dot(ci, c + Vector2.from_angle(TAU * i / 20.0) * now, 12.0 - 6.0 * roundf(k), RING[mini(2, int(k * 3.0))])


## 打倒的那一下：白色一大團，馬上縮成金色，再散掉
static func puff(ci: CanvasItem, c: Vector2, r: float, k: float) -> void:
	if k > 0.7:
		return
	var now := snap(r * (1.0 if k < 0.3 else 0.72))
	var hole := 0.0 if k < 0.3 else snap(now * (k - 0.3) * 2.2)
	var y := -now
	while y < now:
		var half := snap(sqrt(maxf(0.0, now * now - (y + PX * 0.5) * (y + PX * 0.5))))
		var gap := 0.0 if absf(y) >= hole else snap(sqrt(hole * hole - y * y))
		var col := C_TEXT if k < 0.22 else C_GOLD
		if gap <= 0.0:
			box(ci, Rect2(snap(c.x) - half, snap(c.y + y), half * 2.0, PX), col)
		else:
			box(ci, Rect2(snap(c.x) - half, snap(c.y + y), half - gap, PX), col)
			box(ci, Rect2(snap(c.x) + gap, snap(c.y + y), half - gap, PX), col)
		y += PX


static func gem(ci: CanvasItem, c: Vector2, t: float, n: int) -> void:
	mid(ci, "gem" if int(t * 6.0 + n) % 5 != 0 else "gem_1", c)


## 一格地形。l、r 是不是這一段的左端、右端
static func tile(ci: CanvasItem, area: int, k: int, at: Vector2, t: float, l: bool, r: bool, n: int, extra := 0) -> void:
	const T := preload("res://scripts/dive/dive_data.gd").Tile
	match k:
		T.STONE:            # 草的圖：左右兩端有收邊，草葉在站立面上面 8 點
			var id := "t0_grass_l" if l else ("t0_grass_r" if r else ("t0_grass_m%d" % (n % 2)))
			put(ci, id, at - Vector2(0, 24))
		T.BRICK:
			put(ci, "brick_%d" % (n % 2), at + Vector2(0, 0))
		T.GEM_BRICK:
			put(ci, "brick_gem", at)
		T.SPIKE:
			if l:
				put(ci, "t0_spike_l", at - Vector2(0, 24))
			elif r:
				put(ci, "t0_spike_r", at - Vector2(0, 24))
			else:
				put(ci, "t0_spike_m", at - Vector2(0, 24))
				put(ci, "t0_spike_m", at + Vector2(24, -24))
			if extra == 1:
				put(ci, "spike_crack", at - Vector2(0, 24))
		T.SPRING:
			part(ci, "t0_spring", Rect2(0 if l else (8 if not r else 8), 0, 16, 8), at)
		T.FRAG:
			var id: String = "t0_frag" if extra == 0 else ["t0_frag_1", "t0_frag_2", "t0_frag_3"][int(t * 16.0) % 3]
			part(ci, id, Rect2(0 if l else (8 if r else 4), 0, 16, 8), at)
		T.BELT_L, T.BELT_R:
			var f := int(t * 14.0) % 8
			var cut := Rect2(0 if l else (8 if r else 4), 0, 16, 8)
			if not l and not r:         # 中間只取花紋，不取輪子
				cut = Rect2(8 - 0, 0, 8, 8)
			_belt(ci, "t0_belt_%d" % f, cut, at, k == T.BELT_L, l, r)
		T.PLANK:
			put(ci, "plank", at)
		T.SLAB:
			put(ci, "slab", at)
		T.HATCH:
			put(ci, "hatch", at)


## 輸送帶的圖是 輪子＋花紋＋輪子（各 8 點）。往左的整張鏡射
static func _belt(ci: CanvasItem, id: String, _cut: Rect2, at: Vector2, left: bool, l: bool, r: bool) -> void:
	var b: Rect2 = map[id]
	var cols := [0 if l else 1, 2 if r else 1]
	for i in 2:
		var c: int = cols[i]
		if left:
			c = 2 - c
		var src := Rect2(b.position + Vector2(c * 8, 0), Vector2(8, 8))
		var p := Vector2(snap(at.x + i * 24.0), snap(at.y))
		if left:
			ci.draw_texture_rect_region(SHEET, Rect2(p, Vector2(-24, 24)), src)
		else:
			ci.draw_texture_rect_region(SHEET, Rect2(p, Vector2(24, 24)), src)


## 子彈：一串方塊，頭亮尾暗
static func shot(ci: CanvasItem, p: Vector2, dir: Vector2, big: int, long := 5) -> void:
	var c: Array = SHOT[mini(big, 3)]
	var w := 12.0 + big * 3.0
	for i in long:
		dot(ci, p - dir * (i * 9.0), w if i < 3 else w - 3.0, c[0] if i < 2 else (c[1] if i < 4 else c[2]))


## 彈匣：一格一格
static func pips(ci: CanvasItem, c: Vector2, n: int, on: int, w: float, h: float, col: Color, max_row := 12) -> void:
	var per := mini(n, max_row)
	var lines := ceili(n / float(per))
	for i in n:
		var row := i / per
		var in_row := mini(per, n - row * per)
		var x0 := c.x - in_row * (w + PX) / 2.0
		var p := Vector2(snap(x0 + (i % per) * (w + PX)), snap(c.y - (lines - 1 - row) * (h + PX)))
		box(ci, Rect2(p - Vector2(PX, PX), Vector2(w + PX * 2, h + PX * 2)), C_BG)
	for i in n:
		var row := i / per
		var in_row := mini(per, n - row * per)
		var x0 := c.x - in_row * (w + PX) / 2.0
		var p := Vector2(snap(x0 + (i % per) * (w + PX)), snap(c.y - (lines - 1 - row) * (h + PX)))
		box(ci, Rect2(p, Vector2(w, h)), col if i < on else C_OFF)
