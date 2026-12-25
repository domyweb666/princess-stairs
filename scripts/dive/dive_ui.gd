extends Control
## 貼在螢幕上的東西：血條、標題、衣服、圖鑑、設定、暫停、三選一、結算。
## 樣子照原版：黑底、3 px 白線框、四角空一格、字級只用 36 和 72、主要按鈕是裙子的藍。

const Art := preload("res://scripts/dive/dive_art.gd")
const Data := preload("res://scripts/dive/dive_data.gd")
const Rules := preload("res://scripts/dive/dive_rules.gd")
const Save := preload("res://scripts/dive/dive_save.gd")
const Phase := Rules.Phase
const PX := 3.0
const W := 720.0
const MARGIN := 48.0
const C_BG := Art.C_BG
const C_TEXT := Art.C_TEXT
const C_DIM := Art.C_DIM
const C_LOW := Art.C_OFF
const C_GOLD := Art.C_GOLD
const C_MAIN := Art.C_MAIN
const CONFETTI := [Color("ffcd75"), Color("ef7d57"), Color("41a6f6"), Color("f4f4f4"), Color("73eff7")]

var view: Node2D
var font: FontFile
var H := 1280.0
var safe_top := 0.0
var t := 0.0
var page_t := 0.0               # 這一頁什麼時候打開的
var buttons := {}               # 名字 -> Rect2，畫的時候登記
var held := ""
var focus := ""                 # 鍵盤選到哪顆
var look := 0                   # 衣服頁看到第幾套
var pick := ["gun", "gun"]      # 圖鑑看哪一個


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func layout(h: float, inset: float) -> void:
	H = h
	safe_top = inset
	size = Vector2(W, h)


func open_page() -> void:
	page_t = t
	held = ""
	focus = ""


func age() -> float:
	return t - page_t


# ---------- 按 ----------

func press(q: Vector2) -> bool:
	for k in buttons:
		if buttons[k].grow(6.0).has_point(q):
			held = k
			act(k)
			return true
	return false


func release() -> void:
	held = ""


## 鍵盤：選單用左右上下換、空白鍵按下去。有用到回傳 true
func key(code: int, way: int) -> bool:
	var S = view.Screen
	if view.screen == S.OVER:
		if age() > 0.35:
			if code in view.FIRE_KEYS:
				act("retry")
			elif code == KEY_ESCAPE:
				act("title")
		return true
	if view.screen == S.TITLE or view.screen == S.RUN and not view.paused:
		return false
	if view.screen == S.WARDROBE and way != 0:
		act("next" if way > 0 else "prev")
		return true
	var list := buttons.keys()
	if list.is_empty():
		return true
	var i := list.find(focus)
	if way > 0 or code in [KEY_DOWN, KEY_S]:
		focus = list[posmod(i + 1, list.size())]
		view.sound.play("tick")
	elif way < 0 or code in [KEY_UP, KEY_W]:
		focus = list[posmod(i - 1, list.size())] if i >= 0 else list[-1]
		view.sound.play("tick")
	elif code in [KEY_SPACE, KEY_ENTER, KEY_Z, KEY_X] and i >= 0:
		act(focus)
	return true


func where() -> Dictionary:
	var out := {}
	for k in buttons:
		var r: Rect2 = buttons[k]
		out[k] = [r.get_center().x + view.side, r.get_center().y]
	if view.screen == view.Screen.RUN and view.rules.phase == Phase.CARDS:
		for i in view.rules.cards.size():
			out["card%d" % i] = [card(i).get_center().x + view.side, card(i).get_center().y]
	out["size"] = [W + view.side * 2.0, H]
	out["band"] = view.band
	return out


func act(k: String) -> void:
	var S = view.Screen
	var s = view.save
	if k != "pause":
		view.sound.play("tick" if k in ["next", "prev"] or k.begins_with("b:") else "tap")
	match k:
		"pause": view.set_paused(true)
		"resume": view.set_paused(false)
		"retry":
			if view.screen == S.OVER and age() < 0.3:
				return
			view.give_up()
			view.sound.hush(false)
			view.new_run(true)
		"title":
			view.give_up()
			view.sound.hush(false)
			view.new_run(false)
		"wardrobe":
			look = s.outfits().find(s.worn) if false else Data.OUTFITS.keys().find(s.worn)
			_go(S.WARDROBE)
		"book": _go(S.BOOK)
		"settings": _go(S.SETTINGS)
		"back":
			view.screen = view.back_to
			open_page()
			if view.screen == S.TITLE:
				view.new_run(false)
		"next": look = posmod(look + 1, Data.OUTFITS.size())
		"prev": look = posmod(look - 1, Data.OUTFITS.size())
		"wear":
			var id: String = Data.OUTFITS.keys()[look]
			if id in s.outfits():
				s.worn = id
				s.store()
				act("back")
		"music":
			s.music = posmod(s.music + 1, 4)
			view.sound.volumes()
			s.store()
		"sfx":
			s.sfx = posmod(s.sfx + 1, 4)
			view.sound.volumes()
			s.store()
		"shake":
			s.shake = {1.0: 0.0, 0.0: 0.5, 0.5: 1.0}.get(s.shake, 1.0)
			view.shake(0.8)
			s.store()
		"lefty":
			s.lefty = not s.lefty
			s.store()
		"hard":
			s.hard = posmod(s.hard + 1, s.hard_open + 1)
			s.store()
			view.new_run(false)
		_:
			if k.begins_with("b:"):
				pick = k.trim_prefix("b:").split(",")


func _go(to: int) -> void:
	view.back_to = view.screen
	view.screen = to
	open_page()


# ---------- 畫的零件 ----------

func _snap(v: float) -> float:
	return roundf(v / PX) * PX


func text_w(s: String, px := 36) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


## y 是字的上緣。align：-1 靠 x 左邊、0 置中、1 靠 x 右邊。edge 描底色邊
func _text(s: String, x: float, y: float, col := C_TEXT, px := 36, align := 0, edge := false) -> void:
	var p := Vector2(_snap(x - text_w(s, px) * (align + 1) / 2.0), _snap(y) + font.get_ascent(px))
	if edge:
		draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 12, C_BG)
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)


## 自動換行，回傳用了幾行
func _para(s: String, x: float, y: float, wide: float, col := C_TEXT) -> int:
	var line := ""
	var n := 0
	for ch in s:
		if text_w(line + ch) > wide:
			_text(line, x, y + n * 45.0, col)
			n += 1
			line = ""
		line += ch
	if line != "":
		_text(line, x, y + n * 45.0, col)
		n += 1
	return n


func _box(r: Rect2, line := C_TEXT, fill := C_BG) -> void:
	draw_rect(Rect2(r.position + Vector2(PX, PX), r.size - Vector2(PX, PX) * 2), fill)
	draw_rect(Rect2(r.position.x + PX, r.position.y, r.size.x - PX * 2, PX), line)
	draw_rect(Rect2(r.position.x + PX, r.end.y - PX, r.size.x - PX * 2, PX), line)
	draw_rect(Rect2(r.position.x, r.position.y + PX, PX, r.size.y - PX * 2), line)
	draw_rect(Rect2(r.end.x - PX, r.position.y + PX, PX, r.size.y - PX * 2), line)


func _button(k: String, r: Rect2, s: String, main := false, icon := "") -> void:
	buttons[k] = r
	draw_rect(Rect2(r.position.x + PX, r.end.y - PX, r.size.x - PX * 2, 9), C_LOW)
	if held == k:
		r.position.y += 6.0
	_box(r, C_GOLD if focus == k else C_TEXT, C_MAIN if main or held == k else C_BG)
	var c := r.get_center()
	var w := text_w(s) + (48.0 if icon != "" else 0.0)
	var x := c.x - w / 2.0
	if icon != "":
		Art.mid(self, icon, Vector2(x + 18.0, c.y))
		x += 48.0
	_text(s, x, c.y - font.get_height(36) / 2.0, C_TEXT, 36, -1)


func _bar(r: Rect2, share: float, col: Color) -> void:
	draw_rect(r, C_LOW)
	draw_rect(Rect2(r.position, Vector2(_snap(r.size.x * clampf(share, 0.0, 1.0)), r.size.y)), col)


func _black() -> void:
	draw_rect(Rect2(-view.side - 24.0, -24.0, W + view.side * 2 + 48.0, H + 48.0), C_BG)


func _grass(x: float, y: float, n: int) -> void:
	for i in n:
		var id := "t0_grass_l" if i == 0 else ("t0_grass_r" if i == n - 1 else "t0_grass_m%d" % (i % 2))
		Art.put(self, id, Vector2(x - n * 48.0 + i * 96.0, y - 48.0), PX * 2)


func _confetti(since: float) -> void:
	for i in 60:
		var speed := 150.0 + (i * 37) % 130
		var x := fmod(i * 131.0, W) + sin(since * 2.0 + i) * 18.0
		var y := (since - fmod(i * 0.137, 2.0)) * speed
		if y < 0.0:
			continue
		y = fmod(y, H + 30.0) - 15.0
		var turned := int(since * 6.0 + i) % 2 == 0
		draw_rect(Rect2(_snap(x), _snap(y), 12 if turned else 6, 6 if turned else 12), CONFETTI[i % CONFETTI.size()])


# ---------- 哪一頁 ----------

func _draw() -> void:
	if view == null or view.rules == null:
		return
	buttons.clear()
	var S = view.Screen
	match view.screen:
		S.WARDROBE: _wardrobe()
		S.BOOK: _book()
		S.SETTINGS: _settings()
		S.OVER: _over()
		S.TITLE:
			_title()
			if view.band > 0.0:
				_keys()
		_ when view.rules.phase == Phase.WIN:
			if view.win_t > 3.0 and int(t * 2.0) % 2 == 0:
				_text("點一下繼續", W / 2, H - 120.0, C_DIM)
		_:
			_hud()
			if view.band > 0.0:
				_keys()
			if view.rules.phase == Phase.CARDS:
				_cards()
			if view.paused:
				_pause()
			elif view.ready_t > 0.0:
				_text(str(ceili(view.ready_t / view.READY * 3.0)), W / 2, view.top + 260.0, C_GOLD, 72, 0, true)
	if view.sideways():
		_black()
		buttons.clear()
		_text("把手機轉直的來玩", W / 2, H / 2 - 24.0, C_TEXT, 36)


# ---------- 遊戲中 ----------

func _hud() -> void:
	var r: Rules = view.rules
	var y: float = view.top - 60.0
	var gap := 36.0 if r.max_hp <= 5 else 30.0
	for i in r.max_hp:
		var on: bool = i < r.hp or (i == r.hp and view.heart_t > 0.0 and int(view.heart_t * 10.0) % 2 == 0)
		Art.put(self, "heart" if on else "heart_off", Vector2(30.0 + i * gap, y + 3.0))
	var x := 30.0 + r.max_hp * gap + 12.0
	Art.put(self, "gem", Vector2(x, y + 6.0))
	_text(str(r.gems), x + 33.0, y - 3.0, C_GOLD if view.gem_t > 0.4 else C_TEXT, 36, -1, true)
	if r.boss == null:
		_text("%s  %d 樓" % [r.stage_name(), r.floor_n()], W - 90.0, y - 3.0, C_TEXT, 36, 1, true)
		_bar(Rect2(24.0, view.top - 9.0, W - 48.0, 6.0), r.progress(), C_GOLD)
	else:
		_text(r.stage_name(), W - 90.0, y - 3.0, C_TEXT, 36, 1, true)
		_boss_bar(r)
	if not view.paused and r.phase == Phase.PLAY:
		var b := Rect2(W - 81.0, y - 6.0, 54.0, 45.0)
		buttons["pause"] = b.grow(12.0)
		_box(b, C_TEXT, C_MAIN if held == "pause" else C_BG)
		Art.part(self, "i_pause", Rect2(0, 0, 12, 10), b.get_center() - Vector2(18, 15))
	# 怪獸在畫面外：上緣露一張小臉，離多遠看箭頭快慢
	var bs := r.beast
	if bs.active() and r.boss == null and bs.y < r.cam - 12.0 and not r.frozen and view.banner_t <= 0.0 and view.pay_t >= 0.8:
		var id: String = "beast_icon_dizzy" if bs.stun > 0 else ("beast_icon_mad" if bs.anger > 33.0 else "beast_icon_calm")
		var c := Vector2(W / 2.0, view.top + 24.0 + (PX if int(t * 4.0) % 2 == 0 else 0.0))
		Art.mid(self, id, c)
	if view.pay_t < 0.8 and r.phase == Phase.PLAY and not view.pay.is_empty() and view.banner_t <= 0.0:
		_payout()
	if view.banner_t > 0.0 and r.phase == Phase.PLAY:
		var big := 72
		var by: float = view.top + 150.0 if r.boss == null else view.top + 220.0
		if view.banner_low:     # 牙齒在畫面上：寫在牠臉上，不擋她，也不擋下面要來的東西
			by = _on_face() - 30.0
		if view.banner[2]:
			var bar := Rect2(24.0, view.top + 51.0, W - 48.0, 102.0)
			draw_rect(bar, C_BG)
			draw_rect(Rect2(bar.position.x, bar.end.y, bar.size.x, PX), C_GOLD)
			_text(view.banner[0], W / 2, bar.position.y + 6.0, C_GOLD)
			_text(view.banner[1], W / 2, bar.position.y + 51.0)
			return
		if view.banner_low or view.banner[1] == "":     # 牠的牙和鐵柵也是白的：墊一塊黑底才讀得到
			var half := _snap(text_w(view.banner[0], big) / 2.0 + 27.0)
			var pad := Rect2(_snap(W / 2.0) - half, _snap(by) - 3.0, half * 2.0, 93.0)
			draw_rect(pad.grow(PX), C_TEXT)
			draw_rect(pad, C_BG)
		_text(view.banner[0], W / 2, by, C_TEXT, big, 0, true)
		if view.banner[1] != "":
			_text(view.banner[1], W / 2, by + (87.0 if big == 72 else 45.0), C_GOLD, 36, 0, true)


func _boss_bar(r: Rules) -> void:
	var b := r.boss
	var bar := Rect2(114.0, view.top + 24.0, W - 180.0, 18.0)
	Art.mid(self, "beast_icon_dizzy" if b.mode == b.Mode.DIZZY else "beast_icon_mad", Vector2(72.0, view.top + 33.0))
	draw_rect(bar.grow(6.0), C_BG)
	_bar(bar, b.hp / b.max_hp, Art.C_HURT if not b.angry() else Art.C_MOB)
	draw_rect(Rect2(bar.get_center().x - PX, bar.position.y, PX, bar.size.y), C_BG)


## 牠臉上（牙齒上面）的那一行。牠還沒露臉就貼著最上面
func _on_face() -> float:
	return clampf(view.top + view.rules.beast.y - view.rules.cam - 126.0, view.top + 9.0, view.top + 330.0)


func _payout() -> void:
	var p: Dictionary = view.pay
	if not view.rules.resting and view.rules.boss == null:       # 還在掉：一行小字就好
		var one := "%d 連擊  +%d" % [p.n, p.gems]
		if p.tier >= 2:
			one += "  +1 血"
		if p.tier >= 3:
			one += "  彈匣 +1"
		_text(one, W / 2, _on_face(), C_GOLD, 36, 0, true)
		return
	var y: float = view.top + 170.0
	if p.tier > 0:
		_text("%d 連擊！" % p.n, W / 2, y - (9.0 if view.pay_t < 0.08 else 0.0), C_TEXT, 72, 0, true)
		y += 87.0
	var s := "+%d" % p.gems
	if p.tier >= 2:
		s += "  +1 血"
	if p.tier >= 3:
		s += "  子彈上限 +1"
	var w := text_w(s) + 33.0
	Art.put(self, "gem", Vector2(W / 2 - w / 2.0, y + 9.0))
	_text(s, W / 2 - w / 2.0 + 33.0, y, C_GOLD, 36, -1, true)


## 原版標題頁的方向鍵：按下去往下沉一格、變成主色。回傳鍵面現在的位置
func _key(r: Rect2, down: bool) -> Rect2:
	draw_rect(Rect2(r.position.x + PX, r.end.y - PX, r.size.x - PX * 2, 12), C_LOW)
	if down:
		r.position.y += 9.0
	_box(r, C_TEXT, C_MAIN if down else C_BG)
	return r


func _arrow_key(r: Rect2, dir: int, down: bool) -> void:
	var c := _key(r, down).get_center().snapped(Vector2(PX, PX))
	for i in 6:
		draw_rect(Rect2(c.x + dir * (15.0 - i * 6.0) - 3.0, c.y - 3.0 - i * 6.0, 6, 6 + i * 12), C_TEXT)


## 手機的三顆按鈕。範圍跟 dive_view.gd 分手指的線一致；左撇子模式整排左右對調
func _keys() -> void:
	var r: Rules = view.rules
	var wide: float = W + view.side * 2.0
	var x0 := _snap(-view.side)
	var y: float = H - view.band
	draw_rect(Rect2(x0 - 24.0, y, wide + 48.0, view.band + 24.0), C_BG)
	for i in ceili(wide / 24.0) + 1:
		Art.put(self, "t%d_brick" % view.area_now, Vector2(x0 + i * 24.0, y))
	var split := _snap(wide * view.FIRE_X)
	var mid := _snap(split * 0.5)
	var h := _snap(view.band - 78.0)
	var up := y + 42.0
	var place := func(a: float, b: float) -> Rect2:
		return Rect2(x0 + a, up, b - a, h) if not view.save.lefty else Rect2(x0 + wide - b, up, b - a, h)
	var dir: int = view._dir()
	var flip: bool = view.save.lefty
	_arrow_key(place.call(18.0, mid - 6.0), 1 if flip else -1, dir == (1 if flip else -1))
	_arrow_key(place.call(mid + 6.0, split - 12.0), -1 if flip else 1, dir == (-1 if flip else 1))
	var idle: bool = view.screen == view.Screen.TITLE
	var down: bool = r.held and r.phase == Phase.PLAY and not idle or idle and fmod(view.t, 1.0) < 0.35
	var b := _key(place.call(split + 12.0, wide - 18.0), down)
	var c := b.get_center()
	if not r.near_item.is_empty() and not idle:
		var it := r.near_item
		_text("拿" if it.price == 0 else "買", c.x, c.y - 48.0, C_GOLD if r.gems >= it.price else C_DIM, 72)
		return
	Art.stand(self, "um_%s_%d" % [r.gun, 2 if down else 1], Vector2(c.x, c.y + 45.0), false, PX * 2)
	Art.pips(self, Vector2(c.x, b.end.y - 27.0), r.max_ammo, r.ammo, _snap(minf(18.0, (b.size.x - 48.0) / mini(r.max_ammo, 22) - PX)), 9, C_GOLD, 22)
	if idle:
		Art.put(self, "hand", Vector2(c.x + 36.0, c.y + (9.0 if down else 27.0)), PX * 2)


# ---------- 三選一 ----------

func card(i: int) -> Rect2:
	var n: int = view.rules.cards.size()
	var foot: float = H - view.band - 30.0      # 靠下面，拇指按得到
	if n == 4:
		var w2 := 330.0
		return Rect2(24.0 + (i % 2) * (w2 + 12.0), _snap(foot - 675.0) + (i / 2) * 342.0, w2, 333)
	var w := 228.0
	var top := _snap(foot - 420.0)
	var x0 := W / 2.0 - (n * w + (n - 1) * 9.0) / 2.0
	return Rect2(_snap(x0 + i * (w + 9.0)), top, w, 420)


func _cards() -> void:
	var r: Rules = view.rules
	var k := clampf(view.card_t / 0.18, 0.0, 1.0)
	var head := Rect2(W / 2 - 210.0, card(0).position.y - 93.0, 420.0, 66.0)
	draw_rect(head, C_BG)
	_text("打倒牠了！挑一個寶物" if r.cards_from == "boss" else "挑一個寶物帶走", W / 2, head.position.y + 9.0, C_GOLD, 36, 0, true)
	# 哪幾張拿了會湊齊流派：寫在上面，選之前就看得到會啟動什麼
	var soon: Array = []
	for i in r.cards.size():
		var c: int = r.cards[i]
		if view.picked >= 0 and view.picked != i or c == Data.R.APPLE or r.has(c) or not r.opts.flow:
			continue
		var p: String = Data.RELICS[c].path
		var at: int = Data.FLOW_AT.find(r.path_n(p) + 1)
		var line := "%s %d 件：%s" % [p, r.path_n(p) + 1, Data.FLOWS[p][at][1]] if at >= 0 else ""
		if line != "" and not line in soon:
			soon.append(line)
	for i in soon.size():
		var ly := head.position.y - 54.0 * (soon.size() - i)
		draw_rect(Rect2(MARGIN - 12.0, ly, W - MARGIN * 2 + 24.0, 51.0), C_BG)
		_text(soon[i], W / 2, ly + 3.0, C_TEXT, 36, 0, true)
	for i in r.cards.size():
		if view.picked >= 0 and view.picked != i:
			continue
		var b := card(i)
		var one: Dictionary = Data.RELICS[r.cards[i]]
		var on: bool = view.picked == i or view.picked < 0 and view.band <= 0.0 and i == view.cursor
		b.position.y += _snap((1.0 - k) * 81.0) + (PX * 2 if int(t * 3.0 + i) % 2 == 0 else 0.0)
		var hit: bool = view.picked == i and int(view.picked_t * 20.0) % 2 == 0
		draw_rect(b.grow(PX), C_BG)
		_box(b, C_GOLD if on else C_TEXT, C_MAIN if hit else C_BG)
		var cx := b.get_center().x
		var tall := 54.0 if b.size.x < 300.0 else 0.0
		Art.stand(self, "i_" + one.icon, Vector2(cx, b.position.y + 102.0 + tall * 0.8), false, PX * (3 if tall > 0.0 else 2))
		_text(one.name, cx, b.position.y + 114.0 + tall, C_GOLD)
		var lines: Array = one.say
		for n in lines.size():
			_text(lines[n], cx, b.position.y + 168.0 + tall + n * 42.0)
		# 這張是哪一路、拿了以後湊到幾件。剛好啟動流派的用金色
		var id: int = r.cards[i]
		var had: int = r.path_n(one.path)
		var now: int = had if id == Data.R.APPLE or r.has(id) else had + 1
		if id == Data.R.APPLE or not r.opts.flow:
			_text(one.path, cx, b.end.y - 48.0, Art.C_STONE)
		else:
			var lit: bool = now > had and now in Data.FLOW_AT
			_text("%s %d/%d" % [one.path, mini(now, Data.FLOW_AT[1]), Data.FLOW_AT[1]], cx, b.end.y - 48.0, C_GOLD if lit else Art.C_STONE)


# ---------- 標題 ----------

func _title() -> void:
	var s = view.save
	var y: float = view.top + 520.0
	Art.put(self, "logo", Vector2((W - Art.size("logo").x * PX) / 2.0, y))
	_text("吃塔怪", W / 2, y + 228.0, C_GOLD, 72, 0, true)
	y += 330.0
	var foot: float = H - view.band
	if view.band <= 0.0:
		var on: bool = fmod(view.t, 1.6) < 0.8
		_arrow_key(Rect2(108, y, 90, 84), -1, on)
		_arrow_key(Rect2(210, y, 90, 84), 1, not on)
		var k := _key(Rect2(330, y, 282, 84), fmod(view.t, 0.8) < 0.4)
		_text("空白鍵", k.get_center().x, k.get_center().y - font.get_height(36) / 2.0)
	var by := foot - 108.0
	if s.hard_open > 0:
		_button("hard", Rect2(MARGIN, by - 96.0, W - MARGIN * 2, 78), "塔長高 %d 級（點一下換）" % s.hard if s.hard > 0 else "普通高度（點一下換）")
	elif s.best > 0 and foot - y > 300.0:
		_text("最深到第 %d 樓" % s.best, W / 2, by - 60.0, C_DIM, 36, 0, true)
	_button("wardrobe", Rect2(MARGIN, by, 201, 81), "衣服", false, "dress")
	_button("book", Rect2(MARGIN + 211.5, by, 201, 81), "圖鑑", false, "i_book")
	_button("settings", Rect2(MARGIN + 423, by, 201, 81), "設定", false, "i_gearicon")


# ---------- 衣服 ----------

func _wardrobe() -> void:
	_black()
	var ids: Array = Data.OUTFITS.keys()
	var id: String = ids[look]
	var own: bool = id in view.save.outfits()
	var y := safe_top + 60.0 + maxf(0.0, H - 1280.0) * 0.25
	_text("衣服", W / 2, y, C_TEXT, 72)
	_text("每一套玩起來都不一樣", W / 2, y + 96.0, C_DIM)
	var foot := y + 480.0
	_grass(W / 2, foot, 4)
	if own:
		var pose: String = ["idle_0", "idle_1", "run_0", "run_1", "run_2", "run_3", "fall_0", "bounce_0"][int(t * 4.0) % 8]
		Art.stand(self, "p_%s_%s" % [id, pose], Vector2(W / 2, foot), false, PX * 4)
	else:
		Art.stand(self, "p_%s_idle_0" % id, Vector2(W / 2, foot), false, PX * 4, C_LOW)
		Art.mid(self, "i_lock", Vector2(W / 2, foot - 96.0), false, PX * 2)
	_arrow_btn("prev", Rect2(MARGIN, foot - 150.0, 96, 96), -1)
	_arrow_btn("next", Rect2(W - MARGIN - 96, foot - 150.0, 96, 96), 1)
	for i in ids.size():
		var c := C_GOLD if i == look else (C_DIM if ids[i] in view.save.outfits() else C_LOW)
		draw_rect(Rect2(W / 2 + (i - (ids.size() - 1) / 2.0) * 30.0 - 6.0, foot + 72.0, 12, 12), c)
	_text(Data.OUTFITS[id].name, W / 2, foot + 108.0, C_GOLD, 72)
	_para(Data.OUTFITS[id].say, W / 2, foot + 204.0, W - MARGIN * 2 - 24.0)
	var by := H - 150.0 - 96.0 - maxf(0.0, H - 1280.0) * 0.25
	if own:
		_button("wear", Rect2(MARGIN, by, W - MARGIN * 2, 96), "穿著這套" if id == view.save.worn else "穿這套", true)
	else:
		_text("再撿 %d 顆寶石就會解開" % (Save.need("outfit", id) - view.save.total), W / 2, by + 24.0, C_DIM)
	_button("back", Rect2(MARGIN, by + 114.0, W - MARGIN * 2, 84), "回去")


func _arrow_btn(k: String, r: Rect2, dir: int) -> void:
	buttons[k] = r
	_arrow_key(r, dir, held == k)


# ---------- 圖鑑 ----------

func _book() -> void:
	_black()
	var y := safe_top + 36.0 + maxf(0.0, H - 1280.0) * 0.25
	var have_g: Array = view.save.guns()
	var have_r: Array = view.save.relics()
	_text("圖鑑  %d / %d" % [have_g.size() + have_r.size(), Data.GUNS.size() + Data.RELICS.size()], W / 2, y, C_TEXT)
	var box := Rect2(MARGIN - 12.0, y + 54.0, W - MARGIN * 2 + 24.0, 180)
	_box(box)
	var is_gun: bool = pick[0] == "gun"
	var id: Variant = pick[1] if is_gun else int(pick[1])
	var own: bool = id in (have_g if is_gun else have_r)
	var one: Dictionary = Data.GUNS[id] if is_gun else Data.RELICS[id]
	Art.mid(self, ("w_" + str(id) if is_gun else "i_" + one.icon) if own else "i_lock", Vector2(box.position.x + 72.0, box.get_center().y), false, PX * 2)
	if own:
		_text(one.name + ("" if is_gun else "（%s）" % one.path), box.position.x + 144.0, box.position.y + 18.0, C_GOLD, 36, -1)
		var lines: Array = one.say
		for i in mini(3, lines.size()):
			_text(lines[i], box.position.x + 144.0, box.position.y + 63.0 + i * 39.0, C_TEXT, 36, -1)
	else:
		_text("還沒解開", box.position.x + 144.0, box.position.y + 36.0, C_DIM, 36, -1)
		_text("再撿 %d 顆寶石" % (Save.need(pick[0], id) - view.save.total), box.position.x + 144.0, box.position.y + 90.0, C_TEXT, 36, -1)
	var top := box.end.y + 21.0
	var cells: Array = []
	for g in Data.GUNS:
		cells.append(["gun", g, "w_" + g, g in have_g])
	for r in Data.RELICS:
		cells.append(["relic", r, "i_" + Data.RELICS[r].icon, r in have_r])
	var cols := 6
	var step := 105.0
	for i in cells.size():
		var c: Array = cells[i]
		var b := Rect2(_snap(W / 2 + (i % cols - cols / 2.0) * step + 4.5), _snap(top + (i / cols) * 99.0), 96, 90)
		var k := "b:%s,%s" % [c[0], c[1]]
		buttons[k] = b
		var on: bool = str(pick[0]) == c[0] and str(pick[1]) == str(c[1])
		_box(b, C_GOLD if on or focus == k else (C_DIM if c[3] else C_LOW), C_MAIN if on and c[3] else C_BG)
		if c[3]:
			Art.mid(self, c[2], b.get_center(), false, PX * 2 - 0.0 if Art.size(c[2]).x <= 12 else PX)
		else:
			Art.mid(self, "i_lock", b.get_center())
	_button("back", Rect2(MARGIN, _snap(top + ceilf(cells.size() / float(cols)) * 99.0 + 21.0), W - MARGIN * 2, 84), "回去", true)


# ---------- 設定、暫停 ----------

func _dial(k: String, y: float, name: String, icon: String, n: int, most: int, word := "") -> void:
	var r := Rect2(MARGIN, y, W - MARGIN * 2, 96)
	buttons[k] = r
	_box(r, C_GOLD if focus == k else C_TEXT, C_MAIN if held == k else C_BG)
	Art.mid(self, icon, Vector2(r.position.x + 48.0, r.get_center().y))
	_text(name, r.position.x + 90.0, r.get_center().y - 24.0, C_TEXT, 36, -1)
	if word != "":
		_text(word, r.end.x - 30.0, r.get_center().y - 24.0, C_GOLD, 36, 1)
		return
	for i in most:
		draw_rect(Rect2(r.end.x - 36.0 - (most - i) * 45.0, r.get_center().y - 15.0, 36, 30), C_GOLD if i < n else C_LOW)


func _dials(y: float) -> float:
	var s = view.save
	_dial("music", y, "音樂", "music" if s.music > 0 else "music_off", s.music, 3)
	_dial("sfx", y + 111.0, "音效", "sfx" if s.sfx > 0 else "sfx_off", s.sfx, 3)
	_dial("shake", y + 222.0, "畫面震動", "i_shake", 0, 0, "關" if s.shake <= 0.0 else ("小" if s.shake < 0.9 else "大"))
	_dial("lefty", y + 333.0, "開槍的手", "i_hands", 0, 0, "左手" if s.lefty else "右手")
	return y + 333.0 + 96.0


func _settings() -> void:
	_black()
	var y := safe_top + 90.0 + maxf(0.0, H - 1280.0) * 0.3
	_text("設定", W / 2, y, C_TEXT, 72)
	y = _dials(y + 144.0)
	_text("點一下就會換", W / 2, y + 24.0, C_DIM)
	_text("電腦：方向鍵移動，空白鍵跳和開槍", W / 2, y + 96.0, C_DIM)
	_text("P 或 Esc 暫停", W / 2, y + 141.0, C_DIM)
	_button("back", Rect2(MARGIN, y + 216.0, W - MARGIN * 2, 96), "回去", true)


func _pause() -> void:
	var r: Rules = view.rules
	_black()
	var y := safe_top + 48.0 + maxf(0.0, H - 1280.0) * 0.22
	_text("暫停", W / 2, y, C_TEXT, 72)
	_text("第 %s 關  %d 樓  %s" % [r.stage_name(), r.floor_n(), Data.GUNS[r.gun].name], W / 2, y + 93.0, C_DIM)
	var on: Array = []
	for p in Data.PATHS:
		if r.flows[p] > 0:
			on.append(Data.FLOWS[p][r.flows[p] - 1][0])
	if not on.is_empty():       # 已經啟動的流派
		_text(" ".join(on), W / 2, y + 141.0, C_GOLD)
		y += 45.0
	var box := Rect2(MARGIN, y + 153.0, W - MARGIN * 2, 276)
	_box(box, C_LOW)
	if r.relics.is_empty():
		_text("過關就能挑寶物", W / 2, box.get_center().y - 24.0, C_DIM)
	var shown := {}
	for one in r.relics:
		shown[one] = shown.get(one, 0) + 1
	var i := 0
	for one in shown:
		if i >= 10:
			break
		var p := box.position + Vector2(24.0 + (i % 2) * 300.0, 18.0 + (i / 2) * 51.0)
		Art.put(self, "i_" + Data.RELICS[one].icon, p + Vector2(0, 3))
		_text(Data.RELICS[one].name + ("" if shown[one] == 1 else " x%d" % shown[one]), p.x + 48.0, p.y - 3.0, C_TEXT, 36, -1)
		i += 1
	y = box.end.y + 21.0
	_button("resume", Rect2(MARGIN, y, W - MARGIN * 2, 102), "繼續", true)
	_button("retry", Rect2(MARGIN, y + 120.0, 303, 84), "重來")
	_button("title", Rect2(MARGIN + 321, y + 120.0, 303, 84), "回標題")
	y += 228.0
	_dial("music", y, "音樂", "music" if view.save.music > 0 else "music_off", view.save.music, 3)
	_dial("sfx", y + 108.0, "音效", "sfx" if view.save.sfx > 0 else "sfx_off", view.save.sfx, 3)
	_dial("shake", y + 216.0, "畫面震動", "i_shake", 0, 0, "關" if view.save.shake <= 0.0 else ("小" if view.save.shake < 0.9 else "大"))


# ---------- 結算 ----------

func _over() -> void:
	_black()
	var o: Dictionary = view.over
	var r: Rules = view.rules
	var a := age()
	var n: int = o.floor
	var party: bool = o.win or o.record and o.old_best > 0
	if party:
		_confetti(a)
	var y := _snap(safe_top + 36.0 + maxf(0.0, H - 1280.0) * 0.28)
	if o.win:
		_text("通關！", W / 2, y, C_GOLD if int(a * 4.0) % 2 == 0 or a > 3.0 else C_TEXT, 72)
		_text("花了 %d 分 %d 秒" % [r.tick / 3600, r.tick / 60 % 60], W / 2, y + 87.0, C_DIM)
		_text("塔又長高了，牠也更餓了" if o.has("taller") else "牠吃飽了，暫時", W / 2, y + 129.0)
	else:
		var last: Dictionary = r.hits[-1] if not r.hits.is_empty() else {"cause": 0, "kind": -1}
		var why := Data.why(last.cause, last.kind)
		_text(why[0], W / 2, y, Art.C_MOB, 72)
		_text(why[1], W / 2, y + 96.0)
		if party:
			_text("新紀錄！", W / 2, y + 147.0, C_GOLD if int(a * 4.0) % 2 == 0 or a > 3.0 else C_TEXT)
	# 公主站的小舞台
	var foot := y + 330.0
	_grass(W / 2, foot, 3)
	var hop := absf(sin(a * 6.0)) * 36.0 if party else 0.0
	var pose := ("bounce_0" if hop > 9.0 else "idle_0") if party else ("dying_2" if a < 0.5 else "dying_1")
	Art.stand(self, "p_%s_%s" % [r.opts.outfit, pose], Vector2(W / 2 - (54.0 if o.win else 0.0), foot - hop), false, PX * 2)
	if o.win:
		Art.stand(self, "tiny_h%d" % (int(t * 4.0) % 2), Vector2(W / 2 + 63.0, foot - absf(sin(a * 6.0 + 1.0)) * 27.0), true, PX * 2)
	# 比紀錄
	var b := Rect2(MARGIN, foot + 39.0, W - MARGIN * 2, 198)
	_box(b, C_GOLD if party else C_TEXT)
	var share := clampf(a / 0.6, 0.0, 1.0)
	var lx := b.position.x + b.size.x * 0.25
	var rx := b.position.x + b.size.x * 0.75
	_text("這一局 第 %s 關" % r.stage_name(), lx, b.position.y + 15.0, C_DIM)
	_text("%d 樓" % roundi(n * share), lx, b.position.y + 57.0, C_GOLD if o.record else C_TEXT, 72)
	_text("原本紀錄" if o.record else "最高紀錄", rx, b.position.y + 15.0, C_DIM)
	_text("%d 樓" % o.old_best if o.old_best > 0 else "還沒有", rx, b.position.y + 57.0, C_TEXT, 72)
	_text("最高連擊 %d   打倒 %d 隻" % [r.best_combo, r.kills], W / 2, b.position.y + 144.0, C_DIM)
	# 解鎖進度
	var u := Rect2(MARGIN, b.end.y + 15.0, W - MARGIN * 2, 210)
	_box(u, C_LOW)
	var s = view.save
	var fill := clampf((a - 0.3) / 1.0, 0.0, 1.0)
	Art.put(self, "gem", Vector2(u.position.x + 24.0, u.position.y + 27.0))
	_text("+%d" % roundi(o.got * fill), u.position.x + 60.0, u.position.y + 18.0, C_TEXT, 36, -1)
	var fresh: Array = o["new"]
	if not fresh.is_empty() and fill >= 1.0:
		_text("解開新東西！", u.end.x - 24.0, u.position.y + 18.0, C_GOLD, 36, 1)
		var many := mini(3, fresh.size())
		for i in many:
			var cx := u.position.x + u.size.x * (i + 0.5) / many
			var one: Array = fresh[fresh.size() - many + i]
			var icon := ""
			var nm := ""
			match one[1]:
				"gun":
					icon = "w_" + one[2]
					nm = Data.GUNS[one[2]].name
				"relic":
					icon = "i_" + Data.RELICS[one[2]].icon
					nm = Data.RELICS[one[2]].name
				"outfit":
					icon = "p_%s_idle_0" % one[2]
					nm = Data.OUTFITS[one[2]].name
			Art.stand(self, icon, Vector2(cx, u.position.y + 144.0 - (6.0 if int(a * 4.0 + i) % 2 == 0 else 0.0)), false, PX * 2 if one[1] != "outfit" else PX)
			_text(nm, cx, u.position.y + 153.0)
	else:
		var goal: Array = s.next_goal()
		if goal.is_empty():
			_text("全部解開了", u.end.x - 24.0, u.position.y + 18.0, C_GOLD, 36, 1)
			_bar(Rect2(u.position.x + 24.0, u.position.y + 90.0, u.size.x - 48.0, 18), 1.0, C_GOLD)
		else:
			var now := lerpf(o.was, s.total, fill)
			_text("下一個解鎖", u.end.x - 24.0, u.position.y + 18.0, C_DIM, 36, 1)
			_bar(Rect2(u.position.x + 24.0, u.position.y + 84.0, u.size.x - 48.0, 18), (now - goal[0]) / float(goal[1] - goal[0]), C_GOLD)
			_text("再 %d 顆寶石" % maxi(0, goal[1] - int(now)), W / 2, u.position.y + 123.0, C_TEXT)
	var by := u.end.y + 21.0
	_button("retry", Rect2(MARGIN, by, W - MARGIN * 2, 108), "再玩一次", true)
	_button("title", Rect2(MARGIN, by + 126.0, W - MARGIN * 2, 78), "回標題")
