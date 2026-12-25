extends Node2D
## 貪心構築灰盒的畫面：平台全是色塊，主角用原本的公主。規則都在 greed_rules.gd。
## 按住畫面左半或右半移動，電腦用方向鍵或 A、D。祭壇點卡片，或用方向鍵加空白鍵。

const Rules := preload("res://scripts/greed/greed_rules.gd")
const Art := preload("res://scripts/greed/greed_art.gd")
const Bot := preload("res://scripts/greed/greed_bot.gd")
const Levels := Rules.Levels
const K := Levels.Kind
const Relic := Levels.Relic
const Loot := Levels.Loot
const FONT := preload("res://assets/fonts/Cubic_11.ttf")
const HERO := {
	"idle": [preload("res://assets/player/idle_0.png"), preload("res://assets/player/idle_1.png")],
	"run": [preload("res://assets/player/run_0.png"), preload("res://assets/player/run_1.png"), preload("res://assets/player/run_2.png"), preload("res://assets/player/run_3.png")],
	"fall": [preload("res://assets/player/fall_0.png"), preload("res://assets/player/fall_1.png")],
	"bounce": [preload("res://assets/player/bounce_0.png")],
	"dying": [preload("res://assets/player/dying_0.png"), preload("res://assets/player/dying_1.png"), preload("res://assets/player/dying_2.png")],
}
const W := 720.0
const WALL := 24.0
const TICK := 1.0 / 60.0
const REVEAL := 0.6             # 選完詞條，下面幾層先亮出來多久，祭壇才消失
const CARD := Vector2(212, 330)
const AGAIN_AFTER := 1.0        # 死掉後幾秒才能點「再來一次」

var cfg: Dictionary
var rules: Rules
var font: FontFile
var H := 1280.0
var acc := 0.0
var t := 0.0
var started := false
var runs := 0
var touches := {}               # 手指 -> 方向
var shake := 0.0
var flash := 0.0                # 扣血時畫面紅一下
var pops: Array = []            # 飄起來的字：{"s", "p"（世界）, "t", "c", "big"}
var bits: Array = []            # 碎屑：{"p", "v", "t", "c", "r"}
var waves: Array = []           # 衝擊波：{"p", "t"}
var squash := {}                # 彈簧 -> 被踩後幾秒
var dead_t := 0.0
var best := 0
var altar_t := 0.0
var cursor := 0                 # 鍵盤選到第幾張
var used_keys := false
var leaving := -1.0             # 祭壇要離開了，倒數幾秒
var no_money := false           # 錢不夠再拿一張，讓人看一眼價錢再走
var picked_t := {}
var reveal := 0.0
var old_altar: Levels.Plat = null
var js: JavaScriptObject = null
# 截圖和自動試玩（桌面版才用）：--fork=1 --relic=0 --greed=1
var bot: Bot = null
var auto := {}


func _ready() -> void:
	font = FONT.duplicate()
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.hinting = TextServer.HINTING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	cfg = Rules.load_cfg()
	if OS.has_feature("web"):
		js = JavaScriptBridge.get_interface("greedSound")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			auto[a.get_slice("=", 0).trim_prefix("--")] = int(a.get_slice("=", 1))
	_new_run()


func _new_run() -> void:
	rules = Rules.new(cfg, int(auto.get("seed", randi() & 0x7fffffff)))
	acc = 0.0
	started = runs > 0
	runs += 1
	dead_t = 0.0
	altar_t = 0.0
	leaving = -1.0
	reveal = 0.0
	old_altar = null
	pops.clear()
	bits.clear()
	waves.clear()
	squash.clear()
	if auto.has("fork"):
		started = true
		bot = Bot.new(rules, 1)
		bot.fork = auto.fork
		bot.first = auto.get("relic", 0)
		bot.greed = auto.get("greed", 1)


func _process(delta: float) -> void:
	H = get_viewport_rect().size.y
	delta = minf(delta, 0.1)
	t += delta
	shake = maxf(0.0, shake - delta * 40.0)
	flash = maxf(0.0, flash - delta * 3.0)
	_animate(delta)
	if reveal > 0.0:
		reveal -= delta
		if reveal <= 0.0:
			_crumble(old_altar, Art.GOLD)
			old_altar = null
			_sound("break")
	elif rules.phase == Rules.Phase.ALTAR:
		_altar_wait(delta)
	elif rules.phase == Rules.Phase.DEAD:
		dead_t += delta
	elif started:
		acc += delta
		while acc >= TICK and rules.phase == Rules.Phase.PLAY:
			acc -= TICK
			rules.step(bot.dir() if bot != null else _dir())
			_effects()
	queue_redraw()


# ---------- 操作 ----------

func _dir() -> int:
	var left := Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	var right := Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	if left != right:
		return -1 if left else 1
	return 0 if touches.is_empty() else touches.values()[-1]      # 兩指都按著就聽後按的


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if not event.pressed:
			touches.erase(event.index)
			return
		used_keys = false
		if rules.phase == Rules.Phase.PLAY and reveal <= 0.0:
			started = true
			touches[event.index] = -1 if event.position.x < W / 2.0 else 1
		elif rules.phase == Rules.Phase.ALTAR and altar_t > 0.4:
			for i in rules.cards.size():
				if _card_rect(i).grow(6).has_point(event.position):
					_pick(i)
					return
			if not rules.picked.is_empty() and _go_rect().grow(16).has_point(event.position):
				_leave_altar()
		elif rules.phase == Rules.Phase.DEAD and dead_t > AGAIN_AFTER:
			touches.clear()
			_new_run()
	elif event is InputEventScreenDrag:
		if touches.has(event.index):
			var d := -1 if event.position.x < W / 2.0 else 1
			if d != touches[event.index]:
				touches.erase(event.index)
				touches[event.index] = d
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(event.keycode)


func _key(code: int) -> void:
	var side := -1 if code in [KEY_LEFT, KEY_A] else (1 if code in [KEY_RIGHT, KEY_D] else 0)
	var yes := code in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]
	if rules.phase == Rules.Phase.PLAY:
		if side != 0:
			started = true
	elif rules.phase == Rules.Phase.ALTAR and altar_t > 0.4:
		used_keys = true
		if side != 0:
			cursor = _next_card(side)
		elif code in [KEY_1, KEY_2, KEY_3]:
			_pick(code - KEY_1)
		elif yes:
			_pick(cursor)
		elif code in [KEY_DOWN, KEY_S] and not rules.picked.is_empty():
			_leave_altar()
	elif rules.phase == Rules.Phase.DEAD and dead_t > AGAIN_AFTER and yes:
		_new_run()


func _next_card(side: int) -> int:
	var i := cursor
	for n in 3:
		i = posmod(i + side, rules.cards.size())
		if not i in rules.picked:
			return i
	return cursor


# ---------- 祭壇 ----------

func _altar_wait(delta: float) -> void:
	altar_t += delta
	if bot != null and altar_t > 1.6 and rules.picked.is_empty():
		_pick(maxi(0, rules.cards.find(bot.first)))
	if leaving >= 0.0:
		leaving -= delta
		if leaving < 0.0:
			_leave_altar()


func _pick(i: int) -> void:
	if not rules.pick(i):
		return
	picked_t[i] = t
	cursor = _next_card(1)
	_sound("relic")
	shake = 6.0
	if not rules.more():
		no_money = rules.picked.size() < rules.cards.size()
		leaving = 1.1 if no_money else 0.5      # 錢不夠：停一下，讓人看到差多少
	elif bot != null:
		leaving = 1.0


func _leave_altar() -> void:
	if rules.phase != Rules.Phase.ALTAR or rules.picked.is_empty():
		return
	leaving = -1.0
	no_money = false
	old_altar = rules.altar
	rules.leave_altar()
	touches.clear()
	reveal = REVEAL
	_sound("reveal")


func _card_rect(i: int) -> Rect2:
	var gap := (W - CARD.x * 3) / 4.0
	return Rect2(Vector2(gap + i * (CARD.x + gap), _cards_y()), CARD)


## 卡片放在祭壇下面，不擋公主，拇指也按得到
func _cards_y() -> float:
	return clampf(rules.feet - rules.cam + 60.0, 190.0, H - CARD.y - 230.0)


func _go_rect() -> Rect2:
	return Rect2(W / 2.0 - 110, _cards_y() + CARD.y + 100, 220, 84)


# ---------- 特效 ----------

func _effects() -> void:
	for e in rules.events:
		match e.id:
			"coin":
				_pop("+%d" % e.coins, Vector2(e.x, e.y), Art.GOLD)
				_burst(Vector2(e.x, e.y), Art.GOLD, 6, 160)
				_sound("coin")
			"wallet":
				_pop("+%d" % e.coins, Vector2(e.x, e.y - 90), Art.GOLD, true)
				_burst(Vector2(e.x, e.y - 20), Art.GOLD, 26, 420)
				_sound("jackpot")
			"perfect":
				if e.chain > 1:
					_pop("x%d" % e.chain, Vector2(e.x, e.y - 60), Art.WHITE)
				_burst(Vector2(e.x, e.y), Art.BRITTLE, 12, 300)
				_sound("jump")
			"hurt":
				_pop("-1", Vector2(e.x, e.y - 70), Art.RED, true)
				_burst(Vector2(e.x, e.y - 24), Art.RED, 16, 320)
				shake = 14.0
				flash = 1.0
				_sound("hurt")
			"blocked":
				_burst(Vector2(e.x, e.y - 24), Art.SHIELD, 20, 340)
				shake = 6.0
				_sound("block")
			"shield":
				_burst(e.from, Art.SHIELD, 14, 260)
				_burst(Vector2(e.x, e.y - 24), Art.SHIELD, 10, 160)
				_sound("shield")
			"spring":
				squash[e.plat.id] = 0.0
				_sound("spring")
			"wave":
				waves.append({"p": Vector2(e.x, e.y), "t": 0.0})
				shake = 8.0
				for p in e.plats:
					_burst(Vector2(p.mid(), p.y), Art.GOLD, 12, 260)
				_sound("wave")
			"crack":
				_sound("crack")
			"break":
				_crumble(e.plat, Art.BRITTLE)
				_sound("break")
			"chest":
				_pop(Art.NAMES[e.got], Vector2(e.x, e.y - 40), Art.GOLD, true)
				_burst(Vector2(e.x, e.y), Art.GOLD, 24, 360)
				_sound("relic")
			"land":
				if e.v > 8.0:
					_burst(Vector2(e.x, e.y), Art.STONE, 4, 90)
				_sound("land")
			"altar":
				altar_t = 0.0
				cursor = 0
				picked_t.clear()
				touches.clear()
				_sound("altar")
			"dead":
				best = maxi(best, rules.floor_n)
				touches.clear()
				_sound("dead")


func _sound(id: String) -> void:
	if js != null:
		js.play(id)


func _pop(s: String, p: Vector2, c: Color, big := false) -> void:
	pops.append({"s": s, "p": p, "t": 0.0, "c": c, "big": big})


func _burst(p: Vector2, c: Color, n: int, v: float) -> void:
	for i in n:
		var a := randf() * TAU
		bits.append({"p": p, "v": Vector2(cos(a), sin(a) - 0.6) * v * randf_range(0.3, 1.0), "t": randf_range(0.0, 0.25), "c": c, "r": randf_range(3, 7)})


func _crumble(p: Levels.Plat, c: Color) -> void:
	var n := int((p.x1 - p.x0) / 22.0)
	for i in n:
		bits.append({"p": Vector2(p.x0 + (i + 0.5) * 22.0, p.y + 13), "v": Vector2(randf_range(-60, 60), randf_range(-80, 40)), "t": -0.15, "c": c, "r": randf_range(7, 12)})


func _animate(delta: float) -> void:
	for a in pops:
		a.t += delta
	pops = pops.filter(func(a): return a.t < 0.9)
	for b in bits:
		b.t += delta
		b.v.y += 1100.0 * delta
		b.p += b.v * delta
	bits = bits.filter(func(b): return b.t < 0.6)
	for w in waves:
		w.t += delta
	waves = waves.filter(func(w): return w.t < 0.5)
	for k in squash.keys():
		squash[k] += delta


# ---------- 畫 ----------

func _at(p: Vector2) -> Vector2:
	return Vector2(WALL + p.x, p.y - rules.cam)


func _draw() -> void:
	var off := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake
	draw_set_transform(off)
	draw_rect(Rect2(-40, -40, W + 80, H + 80), Art.BG)
	_draw_depth()
	var dead := rules.phase == Rules.Phase.DEAD
	var pressed := {}           # 正在碎的那幾塊
	for p in rules.pending:
		pressed[p.id] = (rules.tick - p.step_t) / float(cfg.brittle_ticks)
	var a := maxi(1, int((rules.cam - cfg.first_y) / cfg.gap))
	var b := mini(rules.levels.count(), a + int(H / cfg.gap) + 3)
	for r in range(a, b + 1):
		var row: Dictionary = rules.levels.rows[r]
		var grow := 1.0
		if reveal > 0.0 and old_altar != null and r > old_altar.row:      # 新的樓層一層一層彈出來
			grow = clampf((REVEAL - reveal) / 0.2 - (r - old_altar.row - 1) * 0.5, 0.0, 1.0)
		for p in row.plats:
			if not p.broken:
				Art.plat(self, p.kind, _at(Vector2(p.x0, p.y)), p.x1 - p.x0, t, pressed.get(p.id, -1.0), squash.get(p.id, 9.0), grow)
		for it in row.items:
			if not it.taken and grow > 0.9:
				Art.loot(self, it.kind, _at(Vector2(it.x, it.y + sin(t * 4.0 + it.x) * 4.0)), t + it.x * 0.01)
	if old_altar != null:
		Art.plat(self, K.ALTAR, _at(Vector2(old_altar.x0, old_altar.y)) + Vector2(randf_range(-3, 3), 0), old_altar.x1 - old_altar.x0, t, -1.0, 9.0, 1.0)
	for w in waves:
		_draw_wave(w)
	for x in [0.0, W - WALL]:
		draw_rect(Rect2(x, -40, WALL, H + 80), Art.WALL)
	if not dead:
		_draw_hero()
	for q in bits:
		draw_rect(Rect2(_at(q.p) - Vector2(q.r, q.r) / 2.0, Vector2(q.r, q.r)), q.c)
	_draw_ceiling()
	for q in pops:
		var s := 72 if q.big else 36
		var at := _at(q.p) + Vector2(0, -60.0 * (1.0 - pow(1.0 - q.t / 0.9, 3)))
		_text(q.s, Vector2(clampf(at.x, 90, W - 90), maxf(at.y, 130)), s, q.c)
	if flash > 0.0:
		draw_rect(Rect2(-40, -40, W + 80, H + 80), Color(Art.RED, flash * 0.35))
	draw_set_transform(Vector2.ZERO)
	if not dead:
		_draw_hud()
	if not started:
		_draw_hands()
	if rules.phase == Rules.Phase.ALTAR:
		_draw_altar()
	if dead:
		_draw_dead()


func _text(s: String, at: Vector2, size: int, c: Color, align := 0, outline := true) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := Vector2(roundf(at.x - (w / 2.0 if align == 0 else (w if align > 0 else 0.0))), roundf(at.y))
	if outline:
		draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, size / 5, Art.BG)
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


## 背景每層一條淡線和樓層數字，看得出自己掉多快
func _draw_depth() -> void:
	var a := maxi(1, int((rules.cam - cfg.first_y) / cfg.gap))
	for r in range(a, a + int(H / cfg.gap) + 3):
		var y: float = rules.levels.y_of(r) - rules.cam
		draw_rect(Rect2(WALL, y + 12, W - WALL * 2, 2), Art.LINE)
		_text(str(r), Vector2(W / 2.0, y - 60), 72, Art.LINE, 0, false)


func _draw_ceiling() -> void:
	var near := rules.feet - Rules.BODY - rules.cam - Rules.TEETH
	var fear := clampf(1.0 - near / 220.0, 0.0, 1.0) if started else 0.0
	if rules.phase != Rules.Phase.PLAY:
		fear = 0.0
	if fear > 0.0:
		for i in 6:
			draw_rect(Rect2(WALL, i * 26.0, W - WALL * 2, 26), Color(Art.RED, fear * 0.4 * (1.0 - i / 6.0)))
	var wob := sin(t * 40.0) * fear * 3.0
	draw_rect(Rect2(-40, -60 + wob, W + 80, 68), Art.STEEL_DARK)
	var c: Color = Art.STEEL.lerp(Art.RED, fear)
	var n := 24
	var w := (W - WALL * 2) / n
	for i in n:
		var x := WALL + i * w
		draw_colored_polygon([Vector2(x, 8 + wob), Vector2(x + w, 8 + wob), Vector2(x + w / 2.0, 8 + Rules.TEETH + wob)], c)


func _draw_hero() -> void:
	var name := "idle"
	var f := int(t * 3.0)
	if rules.on == null and started and reveal <= 0.0:
		name = "bounce" if rules.vy < -1.0 else "fall"
		f = int(t * 8.0)
	elif rules.stun > 0:
		name = "dying"
		f = 0
	elif absf(rules.vx) > 0.6 and rules.phase == Rules.Phase.PLAY and reveal <= 0.0:
		name = "run"
		f = int(t * 12.0)
	var at := _at(Vector2(rules.x, rules.feet))
	var blink := rules.safe > 0 and rules.phase == Rules.Phase.PLAY and int(t * 20.0) % 2 == 0
	var c := Color(1, 1, 1, 0.35) if blink else Color.WHITE
	_hero(name, f, at, rules.face, c)
	for i in rules.shields:
		var r := 44.0 + i * 9.0 + sin(t * 5.0 + i) * 2.0
		draw_arc(at + Vector2(0, -26), r, 0, TAU, 28, Art.SHIELD, 5.0)
	if rules.dash:
		for i in 3:
			draw_rect(Rect2(at + Vector2(-rules.face * (34 + i * 16) - 6, -40 + i * 12), Vector2(14, 4)), Art.BRITTLE)


func _hero(name: String, frame: int, at: Vector2, face: int, c: Color) -> void:
	var tex: Texture2D = HERO[name][frame % HERO[name].size()]
	draw_set_transform(at.round(), 0.0, Vector2(3.0 * face, 3.0))
	draw_texture(tex, Vector2(-12, -20), c)
	draw_set_transform(Vector2.ZERO)


func _draw_wave(w: Dictionary) -> void:
	var k: float = w.t / 0.5
	var from := _at(w.p)
	var c := Color(Art.SPRING, 1.0 - k)
	for side in [-1, 1]:
		var tip: Vector2 = from + Vector2(side * 380.0, cfg.gap * 2.0) * k
		draw_line(from, tip, c, 10.0)
		draw_arc(from, from.distance_to(tip), PI * 0.12 if side > 0 else PI * 0.56, PI * 0.44 if side > 0 else PI * 0.88, 16, c, 12.0)


func _draw_hud() -> void:
	for i in rules.max_hp:
		Art.heart(self, Vector2(62 + i * 50, 76), 22.0, i < rules.hp)
	for i in int(cfg.shield_max):
		if i < rules.shields:
			Art.shield(self, Vector2(62 + (rules.max_hp + i) * 50, 76), 20.0)
	var s := str(rules.coins)
	_text(s, Vector2(W - 44, 90), 36, Art.GOLD, 1)
	Art.loot(self, Loot.COIN, Vector2(W - 70 - font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x, 76), 0.0)
	for i in rules.relics.size():
		Art.badge(self, rules.relics[i], Vector2(64 + i * 58, 134), t)


## 還沒開始：左右各一個會呼吸的箭頭
func _draw_hands() -> void:
	for side in [-1, 1]:
		var k := 0.55 + 0.45 * sin(t * 4.0 + (0.0 if side < 0 else PI))
		var c := Vector2(W / 2.0 + side * 210.0 + side * k * 14.0, H * 0.72)
		draw_circle(c, 84, Color(Art.WHITE, 0.12 + 0.14 * k))
		draw_colored_polygon([c + Vector2(side * 42, 0), c + Vector2(-side * 24, -42), c + Vector2(-side * 24, 42)], Color(Art.WHITE, 0.5 + 0.5 * k))


func _draw_altar() -> void:
	var k := clampf(altar_t / 0.25, 0.0, 1.0)
	draw_rect(Rect2(0, 0, W, H), Color(Art.BG, 0.62 * k))
	_draw_hud()
	_draw_hero()
	for i in rules.cards.size():
		var r := _card_rect(i)
		r.position.y += (1.0 - k) * 60.0
		var taken: bool = i in rules.picked
		var can := rules.can_pick(i)
		var edge: Color = Art.GOLD if can else Art.LINE
		if taken:
			edge = Art.WHITE
			r = r.grow(8.0 * maxf(0.0, 1.0 - (t - picked_t.get(i, 0.0)) * 4.0))
		var on := used_keys and i == cursor and can
		draw_rect(r.grow(12 if on else 6), Art.WHITE if on else edge)
		draw_rect(r, Art.PANEL)
		Art.demo(self, rules.cards[i], Rect2(r.position + Vector2(10, 10), Vector2(r.size.x - 20, 150)), t, _hero)
		_text(Art.NAMES[rules.cards[i]], r.position + Vector2(r.size.x / 2.0, 206), 36, Art.WHITE, 0, false)
		var lines: Array = Art.LINES[rules.cards[i]]
		for n in lines.size():
			_text(lines[n], r.position + Vector2(r.size.x / 2.0, 250 + n * 34), 24, Art.TEXT, 0, false)
		if taken:
			draw_rect(r, Color(Art.WHITE, 0.12))
			_tick(r.position + Vector2(r.size.x / 2.0, r.size.y + 46))
		else:
			if not rules.picked.is_empty() and not can:
				draw_rect(r, Color(Art.BG, 0.6))
			if cfg.second_pick and not rules.picked.is_empty():
				var at := r.position + Vector2(r.size.x / 2.0, r.size.y + 46)
				if no_money:
					at.x += sin(t * 50.0) * 5.0 * clampf(leaving - 0.6, 0.0, 1.0) * 2.0
				Art.loot(self, Loot.COIN, at + Vector2(-34, 0), 0.0)
				_text(str(rules.price()), at + Vector2(22, 14), 36, Art.GOLD if can else Art.RED)
	if rules.more() and leaving < 0.0:
		var g := _go_rect()
		draw_rect(g.grow(4), Art.TEXT)
		draw_rect(g, Art.PANEL)
		var c := g.get_center() + Vector2(0, sin(t * 6.0) * 5.0)
		draw_colored_polygon([c + Vector2(0, 26), c + Vector2(-30, -16), c + Vector2(30, -16)], Art.WHITE)


func _tick(c: Vector2) -> void:
	draw_polyline([c + Vector2(-20, 0), c + Vector2(-6, 14), c + Vector2(22, -16)], Art.WHITE, 8.0)


## 死掉：其他東西變暗，只留兇手和公主亮著，下面列出三格血各是在哪裡沒的
func _draw_dead() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(Art.BG, minf(dead_t * 4.0, 1.0) * 0.8))
	var last: Dictionary = rules.hits[-1]
	if last.cause == Rules.Cause.SPIKE:
		var p: Levels.Plat = last.plat
		Art.plat(self, K.SPIKE, _at(Vector2(p.x0, p.y)), p.x1 - p.x0, t, -1.0, 9.0, 1.0)
	else:
		_draw_ceiling()
	var at := _at(Vector2(rules.x, rules.feet))
	_hero("dying", mini(int(dead_t * 5.0), 2), at, rules.face, Color.WHITE)
	if dead_t < 0.45:
		return
	var up := at.y > H * 0.5
	var y: float = H * 0.16 if up else maxf(at.y + 90.0, H * 0.34)
	_text("踩到尖刺" if last.cause == Rules.Cause.SPIKE else "被天花板追上", Vector2(W / 2.0, y + 60), 72, Art.RED)
	_text("第 %d 層" % rules.floor_n, Vector2(W / 2.0, y + 130), 36, Art.WHITE)
	Art.loot(self, Loot.COIN, Vector2(W / 2.0 - 40, y + 168), 0.0)
	_text(str(rules.earned), Vector2(W / 2.0 - 14, y + 182), 36, Art.GOLD, -1)
	# 每一格血：愛心、兇手、第幾層
	var n := mini(rules.hits.size(), 6)
	var list := rules.hits.slice(-n)
	for i in n:
		var c := Vector2(W / 2.0 + (i - (n - 1) / 2.0) * 112.0, y + 246)
		draw_rect(Rect2(c - Vector2(50, 34), Vector2(100, 112)), Art.PANEL)
		if list[i].cause == Rules.Cause.SPIKE:
			Art.plat(self, K.SPIKE, c + Vector2(-36, 6), 72, t, -1.0, 9.0, 1.0)
		else:
			draw_rect(Rect2(c + Vector2(-36, -24), Vector2(72, 12)), Art.STEEL_DARK)
			for j in 3:
				draw_colored_polygon([c + Vector2(-36 + j * 24, -12), c + Vector2(-12 + j * 24, -12), c + Vector2(-24 + j * 24, 14)], Art.STEEL)
		_text(str(list[i].row), c + Vector2(0, 66), 24, Art.TEXT, 0, false)
	if dead_t > AGAIN_AFTER:
		var g := Rect2(W / 2.0 - 130, y + 360, 260, 84)
		draw_rect(g.grow(4), Art.WHITE)
		draw_rect(g, Art.PANEL)
		_text("再來一次", g.get_center() + Vector2(0, 14), 36, Art.WHITE, 0, false)
		if best > rules.floor_n:
			_text("最深 %d 層" % best, Vector2(W / 2.0, g.end.y + 50), 24, Art.TEXT)
