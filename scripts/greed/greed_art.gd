extends RefCounted
## 貪心構築灰盒的色塊圖：平台、金幣、圖示、祭壇卡片上的小動畫。全部用程式畫，沒有圖檔。

const Levels := preload("res://scripts/greed/greed_levels.gd")
const K := Levels.Kind
const Relic := Levels.Relic

const BG := Color("0b0f1e")
const LINE := Color("1b2340")
const PANEL := Color("1d2647")
const WALL := Color("2a3358")
const WHITE := Color("f4f4f4")
const TEXT := Color("b9c4de")
const STONE := Color("c4c9d4")
const STONE_DARK := Color("7d8598")
const BRITTLE := Color("d9a066")
const BRITTLE_DARK := Color("6e4527")
const RED := Color("ff4d5e")
const RED_DARK := Color("8f2036")
const STEEL := Color("dfe6f2")
const STEEL_DARK := Color("4a5478")
const SPRING := Color("4be37a")
const SPRING_DARK := Color("1d7a45")
const GOLD := Color("ffcd4a")
const GOLD_DARK := Color("a8701c")
const GEM := Color("5ce1ff")
const SHIELD := Color("6fc3ff")

const NAMES := ["受虐狂錢包", "踏空者", "彈性折射", "補血", "護盾", "慢下來"]
const LINES := [
	["踩刺照樣扣血", "但噴 15 金幣"],
	["碎板塌掉前跑開", "得 1 層護盾"],
	["彈一下，下面兩層", "的刺都變金幣"],
	["愛心 +1"],
	["擋 1 次傷害"],
	["天花板變慢"],
]


## at：左上角（平台頂面）。crack：碎板倒數 0 到 1，-1 = 沒被踩。sq：彈簧被踩後幾秒
static func plat(c: CanvasItem, kind: int, at: Vector2, w: float, t: float, crack: float, sq: float, grow: float) -> void:
	if grow < 1.0:
		at.x += w * (1.0 - grow) / 2.0
		w *= grow
		if w < 8.0:
			return
	var h := Levels.SLAB
	match kind:
		K.STONE:
			c.draw_rect(Rect2(at, Vector2(w, h)), STONE_DARK)
			c.draw_rect(Rect2(at, Vector2(w, 16)), STONE)
		K.BRITTLE:
			# 沒踩也會輕輕抖；踩了抖更兇、裂縫變寬
			var s := 1.2 if crack < 0.0 else 3.0 + crack * 5.0
			at += Vector2(sin(t * (18.0 if crack < 0.0 else 70.0) + at.x) * s, 0)
			c.draw_rect(Rect2(at, Vector2(w, h)), BRITTLE_DARK)
			c.draw_rect(Rect2(at, Vector2(w, 17)), BRITTLE.lerp(WHITE, maxf(crack, 0.0) * 0.7))
			var n := maxi(2, int(w / 42.0))
			for i in n:
				var x := at.x + (i + 0.5) * w / n
				c.draw_polyline([Vector2(x - 6, at.y), Vector2(x + 5, at.y + 9), Vector2(x - 4, at.y + 16), Vector2(x + 3, at.y + h)], BG, 3.0 + maxf(crack, 0.0) * 7.0)
		K.SPIKE:
			c.draw_rect(Rect2(at, Vector2(w, h)), RED_DARK)
			c.draw_rect(Rect2(at, Vector2(w, 10)), RED)
			var n := maxi(1, int(w / 22.0))
			var s := w / n
			for i in n:
				c.draw_colored_polygon([at + Vector2(i * s + 1, 1), at + Vector2((i + 1) * s - 1, 1), at + Vector2((i + 0.5) * s, -20)], STEEL)
		K.SPRING:
			var dip := 0.0
			if sq < 0.35:
				dip = 12.0 * cos(sq * 28.0) * (1.0 - sq / 0.35)
			c.draw_rect(Rect2(at + Vector2(0, 20), Vector2(w, h - 14)), SPRING_DARK)
			var n := maxi(2, int(w / 34.0))
			for i in n:
				var x := at.x + (i + 0.5) * w / n
				c.draw_polyline([Vector2(x - 9, at.y + 21), Vector2(x + 9, at.y + 16 + dip * 0.4), Vector2(x - 9, at.y + 11 + dip * 0.7), Vector2(x + 9, at.y + 7 + dip)], WHITE, 3.0)
			c.draw_rect(Rect2(at + Vector2(0, dip), Vector2(w, 9)), SPRING)
		K.ALTAR:
			var g := 0.5 + 0.5 * sin(t * 5.0)
			c.draw_rect(Rect2(at + Vector2(0, -8), Vector2(w, h + 16)), Color(GOLD, 0.18 + 0.2 * g))
			c.draw_rect(Rect2(at, Vector2(w, h)), GOLD_DARK)
			c.draw_rect(Rect2(at, Vector2(w, 16)), GOLD.lerp(WHITE, g * 0.4))


static func loot(c: CanvasItem, kind: int, p: Vector2, t: float) -> void:
	match kind:
		Levels.Loot.COIN:
			var k := absf(cos(t * 3.0)) * 0.75 + 0.25
			c.draw_circle(p, 24, Color(GOLD, 0.16))
			_oval(c, p, 15 * k + 2, 17, GOLD_DARK)
			_oval(c, p, 12 * k, 14, GOLD)
			_oval(c, p, 4 * k, 8, WHITE)
		Levels.Loot.GEM:
			c.draw_circle(p, 34, Color(GEM, 0.2))
			c.draw_colored_polygon([p + Vector2(0, 22), p + Vector2(-22, -4), p + Vector2(-11, -18), p + Vector2(11, -18), p + Vector2(22, -4)], GEM)
			c.draw_colored_polygon([p + Vector2(0, 22), p + Vector2(-9, -4), p + Vector2(9, -4)], WHITE)
		Levels.Loot.CHEST:
			c.draw_circle(p, 42, Color(GOLD, 0.15 + 0.12 * sin(t * 6.0)))
			c.draw_rect(Rect2(p + Vector2(-26, -18), Vector2(52, 38)), GOLD_DARK)
			c.draw_rect(Rect2(p + Vector2(-26, -18), Vector2(52, 14)), GOLD)
			c.draw_rect(Rect2(p + Vector2(-6, -8), Vector2(12, 14)), WHITE)


static func _oval(c: CanvasItem, p: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 14:
		var a := TAU * i / 14.0
		pts.append(p + Vector2(cos(a) * rx, sin(a) * ry))
	c.draw_colored_polygon(pts, col)


static func heart(c: CanvasItem, p: Vector2, r: float, full: bool) -> void:
	for e in ([4.0, 0.0] if full else [4.0]):
		var col: Color = (BG if e > 0.0 else RED) if full else LINE
		var s: float = r + e
		c.draw_circle(p + Vector2(-r * 0.45, -r * 0.25), s * 0.52, col)
		c.draw_circle(p + Vector2(r * 0.45, -r * 0.25), s * 0.52, col)
		c.draw_colored_polygon([p + Vector2(-s * 0.95, 0), p + Vector2(s * 0.95, 0), p + Vector2(0, s)], col)


static func shield(c: CanvasItem, p: Vector2, r: float) -> void:
	c.draw_colored_polygon([p + Vector2(-r, -r), p + Vector2(r, -r), p + Vector2(r, r * 0.2), p + Vector2(0, r * 1.15), p + Vector2(-r, r * 0.2)], SHIELD)
	c.draw_rect(Rect2(p + Vector2(-3, -r * 0.7), Vector2(6, r * 1.3)), WHITE)


## 左上角身上帶的詞條
static func badge(c: CanvasItem, relic: int, p: Vector2, t: float) -> void:
	c.draw_rect(Rect2(p - Vector2(24, 24), Vector2(48, 48)), PANEL)
	match relic:
		Relic.WALLET:
			plat(c, K.SPIKE, p + Vector2(-18, 8), 36, t, -1.0, 9.0, 1.0)
			_oval(c, p + Vector2(0, -12), 7, 8, GOLD)
		Relic.WALKER:
			c.draw_rect(Rect2(p + Vector2(-18, 10), Vector2(36, 8)), BRITTLE)
			shield(c, p + Vector2(0, -7), 11)
		Relic.REFRACT:
			c.draw_rect(Rect2(p + Vector2(-18, -14), Vector2(36, 7)), SPRING)
			for s in [-1, 1]:
				c.draw_line(p + Vector2(0, -6), p + Vector2(s * 16, 16), SPRING, 4.0)


## 卡片上的小動畫，不用讀字也看得懂。每 2 秒循環一次
static func demo(c: CanvasItem, relic: int, r: Rect2, t: float, hero: Callable) -> void:
	c.draw_rect(r, BG)
	var k := fmod(t, 2.0) / 2.0
	var mid := r.position + Vector2(r.size.x / 2.0, 0)
	match relic:
		Relic.WALLET:
			var y := r.position.y + 118.0
			plat(c, K.SPIKE, Vector2(mid.x - 60, y), 120, t, -1.0, 9.0, 1.0)
			var fall := minf(k / 0.35, 1.0)
			hero.call("fall" if fall < 1.0 else "bounce", 0, Vector2(mid.x, lerpf(y - 50, y, fall * fall)), 1, WHITE)
			if k > 0.35:
				var g := (k - 0.35) / 0.65
				for i in 5:
					_oval(c, Vector2(mid.x + (i - 2) * 40.0 * minf(g * 2.0, 1.0), y - 50 - sin(minf(g * 1.6, 1.0) * PI * 0.7) * 50.0 + absf(i - 2) * 10.0), 9, 10, GOLD)
		Relic.WALKER:
			var y := r.position.y + 118.0
			var x := lerpf(mid.x - 46, mid.x + 66, clampf(k / 0.5, 0.0, 1.0))
			if k < 0.5:
				plat(c, K.BRITTLE, Vector2(mid.x - 78, y), 96, t, k * 2.0, 9.0, 1.0)
			else:
				for i in 4:
					c.draw_rect(Rect2(mid.x - 74 + i * 24, y + (k - 0.5) * 70.0 + (i % 2) * 8, 14, 10), BRITTLE)
			c.draw_rect(Rect2(mid.x + 40, y, 52, 16), STONE)
			hero.call("run" if k < 0.5 else "idle", int(t * 12.0) if k < 0.5 else 0, Vector2(x, y), 1, WHITE)
			if k > 0.55:
				c.draw_arc(Vector2(x, y - 26), 38, 0, TAU, 24, SHIELD, 5.0)
		Relic.REFRACT:
			var y := r.position.y + 66.0
			plat(c, K.SPRING, Vector2(mid.x - 32, y), 64, t, -1.0, k * 2.0, 1.0)
			for i in 2:
				var ry := y + 42.0 + i * 34.0
				var done := k > 0.25 + i * 0.12
				for s in [-1, 1]:
					var at := Vector2(mid.x + s * 50 - 32, ry)
					if done:
						c.draw_rect(Rect2(at, Vector2(64, 10)), STONE)
						_oval(c, at + Vector2(32, -9), 7, 8, GOLD)
					else:
						c.draw_rect(Rect2(at, Vector2(64, 10)), RED)
						for j in 4:
							c.draw_colored_polygon([at + Vector2(j * 16, 1), at + Vector2(j * 16 + 16, 1), at + Vector2(j * 16 + 8, -13)], STEEL)
			if k < 0.4:
				for s in [-1, 1]:
					c.draw_line(Vector2(mid.x, y + 10), Vector2(mid.x + s * 86 * k / 0.4, y + 10 + 76 * k / 0.4), Color(SPRING, 1.0 - k * 2.0), 6.0)
			hero.call("bounce", 0, Vector2(mid.x, y - absf(sin(k * TAU)) * 8.0), 1, WHITE)
		Relic.HEAL:
			heart(c, r.get_center() + Vector2(0, sin(t * 5.0) * 4.0), 46, true)
		Relic.SHIELD:
			shield(c, r.get_center() + Vector2(0, sin(t * 5.0) * 4.0), 38)
		Relic.SLOW:
			var y := r.position.y + 30.0 + absf(sin(t * 1.5)) * 20.0
			c.draw_rect(Rect2(mid.x - 80, y, 160, 12), STEEL_DARK)
			for j in 8:
				c.draw_colored_polygon([Vector2(mid.x - 80 + j * 20, y + 12), Vector2(mid.x - 60 + j * 20, y + 12), Vector2(mid.x - 70 + j * 20, y + 34)], STEEL)
			for s in [-1, 1]:
				c.draw_colored_polygon([Vector2(mid.x + s * 34, r.end.y - 48), Vector2(mid.x + s * 34 - 16, r.end.y - 22), Vector2(mid.x + s * 34 + 16, r.end.y - 22)], SPRING)
