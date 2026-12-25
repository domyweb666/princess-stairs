extends "res://scripts/ui/pixel_page.gd"
## 往下開槍原型貼在螢幕上的東西：血、寶石、樓層、標題、按鈕、祭壇的卡片、結算頁。
## 框、字、按鈕、進度條、紙片、小舞台全部用原版 pixel_page.gd 那一套；版面照原版遊戲畫面、標題頁、結算頁。

const Art := preload("res://scripts/gun/gun_art.gd")
const GunRules := preload("res://scripts/gun/gun_rules.gd")
const Phase := GunRules.Phase
const Cause := GunRules.Cause
const LOGO := preload("res://assets/ui/logo.png")
const HAND := preload("res://assets/ui/hand.png")
const EDGE := 36.0               # 牆內側再空一點，跟原版血量的位置一樣
const HUD_Y := 27.0

const WHY := {
	Cause.CEIL: ["被天花板尖刺刺到了！", "打倒怪物會把天花板頂回去"],
	Cause.BALL: ["撞上刺球了！", "有尖刺的不能踩，要用射的"],
	Cause.GHOST: ["被刺刺鬼抓到了！", "有尖刺的不能踩，要用射的"],
	Cause.SPIKE: ["踩到尖刺了！", "尖刺平台射兩下就碎"],
	Cause.BUMP: ["被怪物碰到了！", "從上面踩，或是先射掉"],
}

var view: Node2D


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	if view == null or view.rules == null:
		return
	var r: GunRules = view.rules
	if r.phase == Phase.DEAD and view.dead_t >= view.AGAIN_AFTER:
		_draw_over(r)
		return
	if view.started:
		_draw_hud(r)
		_draw_pay()
		if view.banner_t > 0.0:
			_shadow(view.banner, W / 2, view.H * 0.22, C_TEXT, 72)
	else:
		_draw_title()
	if view.band > 0.0:
		_draw_keys(r)
	if r.phase == Phase.ALTAR:
		_draw_altar(r)


## 疊在遊戲畫面上的字，描一圈底色
func _shadow(s: String, x: float, y: float, col: Color, px := 36, align := 0) -> void:
	var left := _snap(x - text_w(s, px) * (align + 1) / 2.0)
	draw_string_outline(font, Vector2(left, _snap(y) + font.get_ascent(px)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 12, C_BG)
	_text(s, x, y, col, px, align)


## 左上角：血、寶石（滿了補一條命，血滿就多 1 發彈藥），下面一排是拿到的詞條。右上角：樓層
func _draw_hud(r: GunRules) -> void:
	for i in r.max_hp:
		var on: bool = i < r.hp or (i == r.hp and view.heart_t > 0.0 and int(view.heart_t * 10.0) % 2 == 0)
		_pic(Art.HEART if on else Art.HEART_OFF, Vector2(EDGE + i * 36.0, HUD_Y), PX)
	var x := EDGE + r.max_hp * 36.0 + 18.0
	_pic(Art.GEM[0], Vector2(x, HUD_Y + 3.0), PX)
	_shadow("%d/%d" % [r.purse, r.price], x + 36.0, HUD_Y - 6.0, C_TEXT, 36, -1)
	_shadow("第 %d 樓" % r.floor_n(), W - EDGE, HUD_Y - 6.0, C_TEXT, 36, 1)
	if not r.relics.is_empty():      # 墊一塊底色，圖示才不會跟磚牆混在一起
		draw_rect(Rect2(EDGE - 6.0, HUD_Y + 36.0, r.relics.size() * 48.0, 42), C_BG)
	for i in r.relics.size():
		_pic(Art.ICONS[r.relics[i]], Vector2(EDGE + i * 48.0, HUD_Y + 39.0), PX)


## 落地結帳
func _draw_pay() -> void:
	if view.pay_t > 0.95 or view.banner_t > 0.0 or view.rules.phase != Phase.PLAY:
		return
	var y: float = view.top + 105.0
	if view.pay_n >= int(view.cfg.tiers_combo[0]):
		_shadow("%d 連擊！" % view.pay_n, W / 2, y - (9.0 if view.pay_t < 0.08 else 0.0), C_TEXT, 72)
		y += 84.0
	var s := "+%d" % view.pay_c
	var w := text_w(s) + 30.0
	_pic(Art.GEM[0], Vector2(W / 2 - w / 2.0, y + 9.0), PX)
	_shadow(s, W / 2 - w / 2.0 + 30.0, y, C_GOLD, 36, -1)


# ---------- 標題和按鈕 ----------

## 還沒開始：原版的招牌疊在遊戲背景上，不寫說明。手機用手指著開槍鍵，電腦畫出要按的鍵
func _draw_title() -> void:
	_pic(LOGO, Vector2((W - LOGO.get_width() * PX) / 2.0, _snap(view.top + 72.0)), PX)
	if view.band > 0.0:
		return
	var y := _snap(view.top + (view.H - view.top) * 0.62)
	var left: bool = fmod(view.t, 1.6) < 0.8
	_draw_arrow(Rect2(108, y, 96, 96), -1, left)
	_draw_arrow(Rect2(222, y, 96, 96), 1, not left)
	var down: bool = fmod(view.t, 0.8) < 0.4
	var r := _draw_key(Rect2(354, y, 258, 96), down)
	_text("空白鍵", r.get_center().x, r.get_center().y - font.get_height(36) / 2.0)


## 原版標題頁的方向鍵：按下去往下沉一格、變成主色。回傳鍵面現在的位置
func _draw_key(r: Rect2, down: bool) -> Rect2:
	draw_rect(Rect2(r.position.x + PX, r.end.y - PX, r.size.x - PX * 2, 12), C_LOW)
	if down:
		r.position.y += 9.0
	_box(r, C_TEXT, C_MAIN if down else C_BG)
	return r


func _draw_arrow(at: Rect2, dir: int, down: bool) -> void:
	var r := _draw_key(at, down)
	var mid := r.get_center().snapped(Vector2(PX, PX))
	for i in 6:      # 三角形，一階 6 px
		draw_rect(Rect2(mid.x + dir * (15.0 - i * 6.0) - 3.0, mid.y - 3.0 - i * 6.0, 6, 6 + i * 12), C_TEXT)


## 手機的三顆按鈕。範圍跟 gun_view.gd 分手指的線一致，畫面變寬按鈕也跟著變寬
func _draw_keys(r: GunRules) -> void:
	var wide: float = W + view.side * 2.0
	var y: float = view.H - view.band
	draw_rect(Rect2(-view.side - TILE_EDGE, y, wide + TILE_EDGE * 2, view.band + TILE_EDGE), C_BG)
	for i in ceili(wide / Art.TILE) + 1:
		Art.atlas(self, view.theme_idx, Vector2i(14, 0), Vector2(_snap(-view.side) + i * Art.TILE, y))
	var split := _snap(wide * view.FIRE_X - view.side)
	var mid := _snap(wide * view.FIRE_X * 0.5 - view.side)
	var up := y + 42.0
	var h := _snap(view.band - 42.0 - 36.0)
	var dir: int = view._dir()
	_draw_arrow(Rect2(_snap(-view.side) + 24.0, up, mid + _snap(view.side) - 33.0, h), -1, dir == -1)
	_draw_arrow(Rect2(mid + 9.0, up, split - mid - 24.0, h), 1, dir == 1)
	var idle: bool = not view.started
	var press: bool = r.held and r.phase == Phase.PLAY or idle and fmod(view.t, 1.0) < 0.35
	var b := _draw_key(Rect2(split + 9.0, up, _snap(W + view.side) - split - 33.0, h), press)
	var c := b.get_center()
	Art.sprite(self, Art.PARASOL[2 if press else 1], Vector2(c.x, c.y + 45.0), false, Color.WHITE, PX * 2)
	Art.pips(self, Vector2(c.x, b.end.y - 30.0), r.max_ammo, r.ammo, _snap(minf(21.0, (b.size.x - 48.0) / r.max_ammo - PX)), 12, C_GOLD)
	if idle:
		_pic(HAND, Vector2(c.x + 36.0, c.y + (9.0 if press else 27.0)), PX * 2)


const TILE_EDGE := 24.0


# ---------- 祭壇 ----------

func card(i: int) -> Rect2:
	var gap := 12.0
	var wide: float = W + view.side * 2.0
	var w := _snap((wide - gap * 4) / 3.0)
	return Rect2(_snap(-view.side) + gap + i * (w + gap), _snap(clampf(view.H * 0.36, view.top + 60.0, view.H - view.band - 370.0)), w, 306)


func _draw_altar(r: GunRules) -> void:
	var k := clampf(view.altar_t / 0.2, 0.0, 1.0)
	for i in r.cards.size():
		if view.picked >= 0 and view.picked != i:      # 沒選的直接消失
			continue
		var b := card(i)
		var on: bool = view.picked == i or (view.picked < 0 and view.band <= 0.0 and i == view.cursor)
		b.position.y += _snap((1.0 - k) * 81.0) + (PX * 2 if int(view.t * 3.0 + i) % 2 == 0 else 0.0)
		var hit: bool = view.picked == i and int(view.picked_t * 20.0) % 2 == 0
		draw_rect(b.grow(PX), C_BG)
		_box(b, C_GOLD if on else C_TEXT, C_MAIN if hit else C_BG)
		var cx := b.get_center().x
		var tex: Texture2D = Art.ICONS[r.cards[i]]
		_pic(tex, Vector2(cx - tex.get_width() * PX, b.position.y + 24.0), PX * 2)
		_text(Art.NAMES[r.cards[i]], cx, b.position.y + 111.0, C_GOLD)
		var lines: Array = Art.LINES[r.cards[i]]
		for n in lines.size():
			_text(lines[n], cx, b.position.y + 165.0 + n * 42.0, C_TEXT)


# ---------- 結算 ----------

## 照原版結算頁：全黑、大字、公主在草地上、白框裡比紀錄、一顆藍色按鈕。多一排「這局怎麼受傷的」
func _draw_over(r: GunRules) -> void:
	var age: float = view.dead_t - view.AGAIN_AFTER
	var n := r.floor_n()
	var record: bool = n > view.old_best
	draw_rect(Rect2(-view.side - TILE_EDGE, 0, W + view.side * 2 + TILE_EDGE * 2, view.H), C_BG)
	if record:
		_draw_confetti(age)
	var y := _snap(48.0 + maxf(0.0, view.H - 1184.0) * 0.3)
	if record:
		_text("第一筆紀錄！" if view.old_best == 0 else "新紀錄！", W / 2, y, C_GOLD if int(age * 4.0) % 2 == 0 or age > 3.0 else C_TEXT, 72)
	else:
		_text("到第 %d 樓了！" % n, W / 2, y, C_TEXT, 72)
	var last: Dictionary = r.hits[-1]
	_text(WHY[last.cause][0], W / 2, y + 90.0, C_DIM)
	_text(WHY[last.cause][1], W / 2, y + 132.0, C_TEXT)
	# 公主站的小舞台
	var floor_y := y + 330.0
	_grass(Art.ATLAS[0], floor_y)
	var hop := absf(sin(age * 6.0)) * 36.0 if record else 0.0
	var pic: Texture2D = (Art.HERO.bounce[0] if hop > 9.0 else Art.HERO.idle[0]) if record else Art.HERO.dying[2 if age < 0.5 else 1]
	_pic(pic, Vector2(W / 2 - 72.0, floor_y - pic.get_height() * PX * 2 - hop), PX * 2)
	# 比紀錄
	var b := Rect2(MARGIN, y + 390.0, W - MARGIN * 2, 285)
	_box(b, C_GOLD if record else C_TEXT)
	var share := clampf(age / 0.7, 0.0, 1.0)
	var lx := b.position.x + b.size.x * 0.25
	var rx := b.position.x + b.size.x * 0.75
	_text("這一局", lx, b.position.y + 21.0, C_DIM)
	_text(str(roundi(n * share)), lx, b.position.y + 63.0, C_GOLD if record else C_TEXT, 72)
	_text("原本紀錄" if record else "最高紀錄", rx, b.position.y + 21.0, C_DIM)
	_text(str(view.old_best), rx, b.position.y + 63.0, C_TEXT, 72)
	_bar(Rect2(b.position.x + 30.0, b.position.y + 159.0, b.size.x - 60.0, 12), share * n / maxf(view.old_best, n if record else 1.0), C_BAR)
	if share >= 1.0:
		var gap: int = view.old_best - n
		var s := "再 %d 樓就破紀錄" % (gap + 1)
		if record:
			s = "下次要超過 %d 樓" % n if view.old_best == 0 else "比原本多了 %d 樓" % -gap
		elif gap == 0:
			s = "跟紀錄一樣，就差 1 樓！"
		_text(s, W / 2, b.position.y + 183.0, C_GOLD if record else C_TEXT)
	_text("最高連擊 %d　打倒 %d" % [r.best_combo, r.kills], W / 2, b.position.y + 231.0, C_DIM)
	# 每一條命是怎麼沒的，最後一次框成紅色
	var list := r.hits.slice(-6)
	_text("這局怎麼受傷的", W / 2, b.end.y + 21.0, C_DIM)
	for i in list.size():
		var c := Vector2(_snap(W / 2 + (i - (list.size() - 1) / 2.0) * 102.0), b.end.y + 117.0)
		_box(Rect2(c - Vector2(45, 45), Vector2(90, 90)), C_RED if i == list.size() - 1 else C_LOW)
		_draw_cause(list[i], c)
	var foot: float = view.H - 48.0 - maxf(0.0, view.H - 1184.0) * 0.3
	_button("retry", Rect2(MARGIN, _snap(foot - 108.0), W - MARGIN * 2, 108), "再玩一次", true)


func _draw_cause(h: Dictionary, c: Vector2) -> void:
	match h.cause:
		Cause.CEIL:
			for i in 3:
				Art.atlas(self, view.theme_idx, Vector2i(14, 0), c + Vector2(i * 24 - 36, -24))
				Art.atlas(self, view.theme_idx, Vector2i(14, 1), c + Vector2(i * 24 - 36, 0))
		Cause.SPIKE:
			Art.tile(self, view.theme_idx, Art.T.SPIKE, c + Vector2(-24, 0), 0.0, true, true, 0)
		_:
			Art.foe(self, h.kind, c, view.t, 1, false, Vector2.ZERO)
