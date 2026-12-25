extends RefCounted
## 往下開槍原型的圖：全部用色塊和簡單形狀畫，怪物借原本的史萊姆和蝙蝠換色。
## 顏色規則只有一條：紅色＝不能碰、不能踩，只能射。藍綠色＝可以踩。金色＝好東西。

const Rules := preload("res://scripts/gun/gun_rules.gd")
const T := Rules.T
const F := Rules.F
const R := Rules.Relic

const INK := Color("0a0d1c")
const WHITE := Color("ffffff")
const RED := Color("ff3b4e")
const RED_DARK := Color("8a1230")
const CYAN := Color("4ee6d8")
const CYAN_DARK := Color("167a94")
const GOLD := Color("ffcd3c")
const GOLD_DARK := Color("b0701c")
const PINK := Color("ff7ac0")
const PINK_DARK := Color("c03a86")
const STONE := Color("8d95b8")
const STONE_TOP := Color("d5dbf2")
const STONE_DARK := Color("5a6188")
const BRICK := Color("a8683f")
const BRICK_TOP := Color("d3925c")
const BRICK_DARK := Color("6b3c28")
const GREEN := Color("6be35a")
const GREEN_DARK := Color("2a8040")
const STEEL := Color("c4cee6")
const STEEL_DARK := Color("4a5478")
const PANEL := Color("1b2242")
const TEXT := Color("c4cdea")
const DIM := Color("39426b")
const SHOT := [Color("fff2a8"), Color("ffd23f"), Color("ff8ad8"), Color("ffffff")]
# 每拿一個詞條換一種井壁顏色
const WELL := [Color("10142b"), Color("1d1233"), Color("0c2230"), Color("2a1420"), Color("14240f")]
const FOOT := 18.0

const NAMES := {
	R.SPREAD: "散彈傘", R.BLAST: "踩爆", R.PAIN: "受虐狂錢包", R.AIRSTEP: "踏空者", R.BOUNCE: "彈性折射",
	R.RELOAD: "金幣上膛", R.GRAZE: "蜻蜓點水", R.SHARDS: "碎磚成彈", R.HEAL: "補血", R.AMMO: "大彈匣",
}
const LINES := {
	R.SPREAD: ["一次射三發", "只用一顆彈藥"],
	R.BLAST: ["踩到怪就爆炸", "旁邊一起炸掉"],
	R.PAIN: ["受傷會補滿彈藥", "往四周噴子彈"],
	R.AIRSTEP: ["子彈用完再按", "空中再跳一次"],
	R.BOUNCE: ["子彈打到石板", "會彈起來再打"],
	R.RELOAD: ["撿 4 枚金幣", "就補 1 發子彈"],
	R.GRAZE: ["落地馬上跳走", "連擊不會斷"],
	R.SHARDS: ["磚塊射破之後", "碎片也會傷人"],
	R.HEAL: ["補回 2 格血"],
	R.AMMO: ["彈藥多 2 發"],
}


## 紅色系的圖換成藍綠色
static func recolor(tex: Texture2D, hue: float) -> ImageTexture:
	var im := tex.get_image()
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	for y in im.get_height():
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			if c.a > 0.1 and c.s > 0.25:
				im.set_pixel(x, y, Color.from_hsv(hue, c.s * 0.75, minf(1.0, c.v * 1.05), c.a))
	return ImageTexture.create_from_image(im)


static func tile(c: CanvasItem, k: int, p: Vector2, t: float, left: bool, right: bool, cracked: bool) -> void:
	const S := 48.0
	match k:
		T.STONE:
			c.draw_rect(Rect2(p, Vector2(S, 40)), STONE_DARK)
			c.draw_rect(Rect2(p, Vector2(S, 30)), STONE)
			c.draw_rect(Rect2(p, Vector2(S, 9)), STONE_TOP)
			if left:
				c.draw_rect(Rect2(p, Vector2(4, 40)), STONE_TOP)
			if right:
				c.draw_rect(Rect2(p + Vector2(S - 4, 9), Vector2(4, 31)), STONE_DARK)
		T.BRICK, T.COIN_BRICK:
			c.draw_rect(Rect2(p + Vector2(1, 0), Vector2(S - 2, 44)), BRICK_DARK)
			c.draw_rect(Rect2(p + Vector2(3, 0), Vector2(S - 6, 38)), BRICK)
			c.draw_rect(Rect2(p + Vector2(3, 0), Vector2(S - 6, 7)), BRICK_TOP)
			c.draw_polyline([p + Vector2(16, 7), p + Vector2(24, 18), p + Vector2(18, 26), p + Vector2(27, 38)], BRICK_DARK, 3.0)
			if k == T.COIN_BRICK:
				coin(c, p + Vector2(24, 22), t + p.x * 0.01, 0.75)
		T.SPIKE:
			c.draw_rect(Rect2(p + Vector2(1, 8), Vector2(S - 2, 32)), RED_DARK)
			c.draw_rect(Rect2(p + Vector2(1, 8), Vector2(S - 2, 8)), RED)
			for i in 3:
				c.draw_colored_polygon([p + Vector2(i * 16 + 1, 10), p + Vector2(i * 16 + 15, 10), p + Vector2(i * 16 + 8, -14)], WHITE if cracked else RED)
			if cracked:
				c.draw_polyline([p + Vector2(10, 12), p + Vector2(22, 22), p + Vector2(16, 30), p + Vector2(32, 40)], INK, 4.0)
		T.SPRING:
			c.draw_rect(Rect2(p + Vector2(2, 28), Vector2(S - 4, 14)), GREEN_DARK)
			c.draw_polyline([p + Vector2(8, 28), p + Vector2(40, 23), p + Vector2(8, 17), p + Vector2(40, 11)], WHITE, 4.0)
			c.draw_rect(Rect2(p, Vector2(S, 11)), GREEN)
		T.ALTAR:
			var g := 0.5 + 0.5 * sin(t * 5.0 + p.x * 0.02)
			c.draw_rect(Rect2(p, Vector2(S, 42)), GOLD_DARK)
			c.draw_rect(Rect2(p, Vector2(S, 14)), GOLD.lerp(WHITE, g * 0.6))


static func coin(c: CanvasItem, p: Vector2, t: float, s := 1.0) -> void:
	var k := absf(cos(t * 5.0)) * 0.8 + 0.2
	c.draw_rect(Rect2(p - Vector2(9 * k + 2, 11) * s, Vector2(18 * k + 4, 22) * s), GOLD_DARK)
	c.draw_rect(Rect2(p - Vector2(8 * k, 9) * s, Vector2(16 * k, 18) * s), GOLD)
	c.draw_rect(Rect2(p - Vector2(3 * k, 5) * s, Vector2(6 * k, 10) * s), WHITE)


static func foe(c: CanvasItem, f: Rules.Foe, p: Vector2, t: float, white: bool, tex: Dictionary, look: Vector2) -> void:
	match f.kind:
		F.JELLY, F.SLIME:
			if f.kind == F.JELLY:                   # 有翅膀的浮在空中
				var up := sin(t * 14.0 + f.ox) * 9.0
				for s in [-1, 1]:
					c.draw_colored_polygon([p + Vector2(s * 20, 2), p + Vector2(s * 44, -12 - up), p + Vector2(s * 40, 4 - up * 0.4)], WHITE)
			_sprite(c, tex.slime[int(t * 5.0 + f.ox) % 2], p + Vector2(0, FOOT), 4.0, 1, white)
		F.BAT:
			_sprite(c, tex.bat[int(t * 10.0) % 3], p + Vector2(0, FOOT), 4.0, f.dir, white)
		F.SHELL:
			# 子彈從上面來，所以殼在上面；頭頂平平的可以踩
			c.draw_rect(Rect2(p + Vector2(-20, -2), Vector2(40, 20)), CYAN_DARK)
			for s in [-1, 1]:
				c.draw_rect(Rect2(p + Vector2(s * 10 - 4, 4), Vector2(8, 9)), WHITE)
				c.draw_rect(Rect2(p + Vector2(s * 10 - 2, 7), Vector2(5, 6)), INK)
			c.draw_colored_polygon([p + Vector2(-32, 2), p + Vector2(-26, -18), p + Vector2(26, -18), p + Vector2(32, 2)], WHITE if white else STEEL)
			c.draw_rect(Rect2(p + Vector2(-32, -4), Vector2(64, 6)), STEEL_DARK)
			c.draw_rect(Rect2(p + Vector2(-26, -20), Vector2(52, 6)), CYAN)
		F.BALL:
			var a := t * 1.6 + f.ox
			for i in 8:
				var v := Vector2.from_angle(a + i * TAU / 8.0)
				var n := v.orthogonal() * 8.0
				c.draw_colored_polygon([p + v * 16 + n, p + v * 16 - n, p + v * 34], WHITE if white else RED)
			c.draw_circle(p, 21, WHITE if white else RED)
			c.draw_circle(p, 15, WHITE if white else RED_DARK)
			for s in [-1, 1]:
				c.draw_colored_polygon([p + Vector2(s * 2, -1), p + Vector2(s * 11, -7), p + Vector2(s * 9, 4)], GOLD)
		F.GHOST:
			for i in 5:
				var x := -24.0 + i * 12.0
				c.draw_colored_polygon([p + Vector2(x - 7, 8), p + Vector2(x + 7, 8), p + Vector2(x + sin(t * 9.0 + i) * 5.0, 34)], WHITE if white else RED_DARK)
			c.draw_circle(p, 26, WHITE if white else RED)
			c.draw_circle(p, 15, WHITE)
			c.draw_circle(p + look * 7.0, 8, INK)


static func _sprite(c: CanvasItem, im: Texture2D, foot: Vector2, s: float, face: int, white: bool) -> void:
	var size := im.get_size() * s
	var r := Rect2(foot - Vector2(size.x / 2.0, size.y), size)
	if face < 0:
		r.size.x = -size.x
	c.draw_texture_rect(im, r, false, Color(6, 6, 6) if white else WHITE)


## 公主的武器：倒過來拿的洋傘。開槍時傘面撐開，所以掉得比較慢
static func parasol(c: CanvasItem, p: Vector2, open: float, empty: bool, tint: Color) -> void:
	var a := STEEL_DARK if empty else PINK
	var b := DIM if empty else PINK_DARK
	var w := 15.0 + 35.0 * open
	var top := p.y + 6.0 - open * 6.0
	var tip := p.y + 30.0
	c.draw_line(Vector2(p.x, p.y - 20), Vector2(p.x, tip), WHITE, 4.0)
	c.draw_colored_polygon([Vector2(p.x - w, top), Vector2(p.x + w, top), Vector2(p.x, tip)], b)
	c.draw_colored_polygon([Vector2(p.x - w * 0.45, top), Vector2(p.x + w * 0.45, top), Vector2(p.x, tip)], a)
	c.draw_rect(Rect2(p.x - w - 2, top - 5, w * 2 + 4, 6), STEEL_DARK if empty else WHITE)
	c.draw_rect(Rect2(p.x - 3, tip - 4, 6, 8), tint)


static func heart(c: CanvasItem, p: Vector2, s: float, full: bool) -> void:
	var rows := [".##.##.", "#######", "#######", ".#####.", "..###..", "...#..."]
	for y in 6:
		for x in 7:
			if rows[y][x] == "#":
				var col := DIM
				if full:
					col = WHITE if (x == 1 and y == 1) else RED
				c.draw_rect(Rect2(p + Vector2(x - 3.5, y - 3.0) * s, Vector2(s, s)), col)


## 詞條圖示，s 是半徑
static func icon(c: CanvasItem, r: int, p: Vector2, s: float, t: float) -> void:
	match r:
		R.SPREAD:
			for a in [-0.45, 0.0, 0.45]:
				var v := Vector2(sin(a), cos(a))
				var k := fmod(t * 1.5, 1.0)
				c.draw_line(p + v * s * k * 0.4, p + v * s * (0.3 + k * 0.6), SHOT[1], s * 0.16)
			c.draw_colored_polygon([p + Vector2(-s * 0.5, -s * 0.85), p + Vector2(s * 0.5, -s * 0.85), p + Vector2(0, -s * 0.35)], PINK)
		R.BLAST:
			var k := fmod(t * 1.4, 1.0)
			for i in 8:
				var v := Vector2.from_angle(i * TAU / 8.0)
				c.draw_line(p + v * s * (0.35 + k * 0.3), p + v * s * (0.6 + k * 0.4), GOLD, s * 0.13)
			c.draw_circle(p, s * 0.32, CYAN)
		R.PAIN:
			heart(c, p, s * 0.12, true)
			for i in 6:
				var v := Vector2.from_angle(i * TAU / 6.0 + 0.5)
				var k := 0.6 + 0.35 * fmod(t * 1.5, 1.0)
				c.draw_rect(Rect2(p + v * s * k - Vector2(s, s) * 0.07, Vector2(s, s) * 0.14), GOLD)
		R.AIRSTEP:
			for i in 2:
				var y := s * (0.5 - i * 0.5) + sin(t * 6.0) * s * 0.06
				c.draw_colored_polygon([p + Vector2(-s * 0.55, y), p + Vector2(s * 0.55, y), p + Vector2(0, y - s * 0.55)], WHITE if i == 1 else CYAN)
		R.BOUNCE:
			c.draw_rect(Rect2(p + Vector2(-s * 0.8, s * 0.5), Vector2(s * 1.6, s * 0.25)), STONE_TOP)
			c.draw_line(p + Vector2(-s * 0.7, -s * 0.7), p + Vector2(0, s * 0.45), SHOT[1], s * 0.14)
			c.draw_line(p + Vector2(0, s * 0.45), p + Vector2(s * 0.7, -s * 0.7), SHOT[1], s * 0.14)
			c.draw_circle(p + Vector2(s * 0.7, -s * 0.7), s * 0.18, WHITE)
		R.RELOAD:
			coin(c, p + Vector2(-s * 0.45, 0), t, s / 26.0)
			for i in 3:
				c.draw_rect(Rect2(p + Vector2(s * 0.15 + i * s * 0.3, -s * 0.4), Vector2(s * 0.18, s * 0.8)), SHOT[1] if fmod(t * 2.0, 4.0) > i else DIM)
		R.GRAZE:
			c.draw_rect(Rect2(p + Vector2(-s * 0.8, s * 0.5), Vector2(s * 1.6, s * 0.25)), STONE_TOP)
			var last := p + Vector2(-s * 0.8, -s * 0.6)
			for i in range(1, 13):
				var u := i / 12.0
				var q := p + Vector2(lerpf(-s * 0.8, s * 0.8, u), s * 0.45 - absf(cos(u * PI)) * s * 1.05)
				c.draw_line(last, q, PINK, s * 0.12)
				last = q
		R.SHARDS:
			c.draw_rect(Rect2(p - Vector2(s, s) * 0.3, Vector2(s, s) * 0.6), BRICK)
			for i in 6:
				var v := Vector2.from_angle(i * TAU / 6.0 + 0.3)
				var k := 0.55 + 0.4 * fmod(t * 1.5, 1.0)
				c.draw_rect(Rect2(p + v * s * k - Vector2(s, s) * 0.1, Vector2(s, s) * 0.2), BRICK_TOP)
		R.HEAL:
			heart(c, p + Vector2(0, sin(t * 5.0) * s * 0.06), s * 0.22, true)
		R.AMMO:
			for i in 5:
				c.draw_rect(Rect2(p + Vector2(-s * 0.75 + i * s * 0.32, -s * 0.5), Vector2(s * 0.2, s)), SHOT[1] if i < 3 or fmod(t, 0.6) < 0.3 else WHITE)
