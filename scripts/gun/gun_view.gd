extends Node2D
## 往下開槍原型的畫面、操作和打擊感。規則都在 gun_rules.gd。
## 手機：左下角左右移動，右半邊跳和開槍。電腦：方向鍵加空白鍵。

const Rules := preload("res://scripts/gun/gun_rules.gd")
const Art := preload("res://scripts/gun/gun_art.gd")
const Bot := preload("res://scripts/gun/gun_bot.gd")
const T := Rules.T
const F := Rules.F
const Cause := Rules.Cause
const FONT := preload("res://assets/fonts/Cubic_11.ttf")
const HERO := {
	"idle": [preload("res://assets/player/idle_0.png"), preload("res://assets/player/idle_1.png")],
	"run": [preload("res://assets/player/run_0.png"), preload("res://assets/player/run_1.png"), preload("res://assets/player/run_2.png"), preload("res://assets/player/run_3.png")],
	"fall": [preload("res://assets/player/fall_0.png"), preload("res://assets/player/fall_1.png")],
	"bounce": [preload("res://assets/player/bounce_0.png")],
	"dying": [preload("res://assets/player/dying_0.png"), preload("res://assets/player/dying_1.png"), preload("res://assets/player/dying_2.png")],
}
const SLIME := [preload("res://assets/mobs/slime_0.png"), preload("res://assets/mobs/slime_1.png")]
const BAT := [preload("res://assets/mobs/bat_0.png"), preload("res://assets/mobs/bat_1.png"), preload("res://assets/mobs/bat_2.png")]

const W := 720.0
const WALL := 24.0
const TICK := 1.0 / 60.0
const STRIP := 100.0            # 最上面放血量和層數的一條
const NEED := 1080.0            # 至少要看到這麼高的井，不夠就整個縮小
const FIRE_X := 0.54            # 手指在這條線右邊＝跳和開槍
const AGAIN_AFTER := 0.45
const FIRE_KEYS := [KEY_SPACE, KEY_DOWN, KEY_S, KEY_UP, KEY_W, KEY_Z, KEY_X, KEY_J, KEY_K, KEY_ENTER]

var cfg: Dictionary
var rules: Rules
var font: FontFile
var tex := {}
var H := 1280.0
var band := 0.0                 # 下面放按鈕的高度，沒有觸控就是 0
var z := 1.0
var acc := 0.0
var t := 0.0
var started := false
var runs := 0
var best := 0
var js: JavaScriptObject = null

# 操作
var steer := {}                 # 手指 -> {"dir", "far"}
var firing := {}                # 手指 -> true
var tapped := false             # 這一拍之間點過（點得比一拍還快也算）
var touch := false

# 打擊感
var freeze := 0.0
var shake := 0.0
var kick := 0.0                 # 開槍時鏡頭頓一下
var flash := 0.0
var open := 0.0                 # 洋傘撐開多少
var squash := 0.0
var muzzle := 0.0
var empty_t := 0.0
var combo_pop := 0.0
var last_tier := 0
var jolt := 0.0                 # 天花板被頂回去時抖一下
var bits: Array = []
var pops: Array = []
var rings: Array = []
var falls: Array = []           # 被打飛的屍體
var trail: Array = []
var beat := 0.0

var dead_t := 0.0
var altar_t := 0.0
var cursor := 1
var picked := -1
var picked_t := 0.0
var pay_t := 9.0
var pay_n := 0
var pay_c := 0

# 桌面版自動試玩和截圖用：--auto=一般 --style=air --seed=3 --shots=資料夾 --every=6 --from=0 --max=600 --touch=1
var auto := {}
var bot: Bot = null
var frame := 0


func _ready() -> void:
	font = FONT.duplicate()
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.hinting = TextServer.HINTING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	tex.slime = SLIME.map(func(i): return Art.recolor(i, 0.48))
	tex.bat = BAT.map(func(i): return Art.recolor(i, 0.55))
	cfg = Rules.load_cfg()
	if OS.has_feature("web"):       # 專案開了滑鼠模擬觸控，Godot 會一直說有觸控，要問瀏覽器
		js = JavaScriptBridge.get_interface("gunSound")
		touch = js != null and bool(js.touch)
	else:
		touch = OS.has_feature("mobile")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			auto[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	touch = touch or auto.has("touch")
	_new_run()


func _new_run() -> void:
	rules = Rules.new(cfg, int(auto.get("seed", randi() & 0x7fffffff)), runs == 0)
	started = runs > 0
	runs += 1
	acc = 0.0
	freeze = 0.0
	shake = 0.0
	flash = 0.0
	dead_t = 0.0
	altar_t = 0.0
	picked = -1
	pay_t = 9.0
	last_tier = 0
	for a in [bits, pops, rings, falls, trail]:
		a.clear()
	if auto.has("auto"):
		started = true
		bot = Bot.new(rules, auto.auto, auto.get("style", "air"), 7)


func _process(delta: float) -> void:
	H = get_viewport_rect().size.y
	band = clampf(H * 0.21, 200.0, 300.0) if touch else 0.0
	z = minf(1.0, (H - STRIP - band) / NEED)
	delta = TICK if auto.has("shots") else minf(delta, 0.1)
	t += delta
	_decay(delta)
	if freeze > 0.0:
		freeze -= delta
	else:
		_advance(delta)
	queue_redraw()
	if auto.has("shots"):
		_capture()


func _advance(delta: float) -> void:
	_animate(delta)
	match rules.phase:
		Rules.Phase.ALTAR:
			altar_t += delta
			if bot != null and altar_t > 1.2 and picked < 0:
				_choose(1)
			if picked >= 0:
				picked_t += delta
				if picked_t > 0.28:
					rules.choose(picked)
					picked = -1
					altar_t = 0.0
					_effects()
					_sound("break")
		Rules.Phase.DEAD:
			dead_t += delta
			if bot != null and dead_t > 2.0:
				_new_run()
		_:
			if not started:
				return
			acc += delta
			while acc >= TICK * 0.999 and rules.phase == Rules.Phase.PLAY and freeze <= 0.0:
				acc -= TICK
				if bot != null:
					var a := bot.act()
					rules.step(a[0], a[1])
				else:
					rules.step(_dir(), _fire())
				tapped = false
				_effects()


# ---------- 操作 ----------

func _dir() -> int:
	var left := Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	var right := Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	if left != right:
		return -1 if left else 1
	return 0 if steer.is_empty() else steer.values()[-1].dir


func _fire() -> bool:
	return tapped or not firing.is_empty() or FIRE_KEYS.any(func(k): return Input.is_key_pressed(k))


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_down(event.index, event.position)
		else:
			steer.erase(event.index)
			firing.erase(event.index)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(event.keycode)


func _down(i: int, p: Vector2) -> void:
	if js != null and not touch:    # 有觸控的電腦：真的用手指碰了才換成手機的按鈕
		touch = bool(js.touch)
	if rules.phase == Rules.Phase.ALTAR:
		for c in rules.cards.size():
			if _card(c).grow(8).has_point(p):
				_choose(c)
	elif rules.phase == Rules.Phase.DEAD:
		if dead_t > AGAIN_AFTER:
			_new_run()
	else:
		started = true
		_hold(i, p)


func _hold(i: int, p: Vector2) -> void:
	if p.x > W * FIRE_X:
		firing[i] = true
		tapped = true
	else:
		steer[i] = {"dir": -1 if p.x < _mid() else 1, "far": p.x}


## 左右兩顆按鈕的分界
func _mid() -> float:
	return W * FIRE_X * 0.5


## 往回滑一小段就換邊，拇指不用抬起來，也不用滑回分界那條線
func _drag(i: int, p: Vector2) -> void:
	if not steer.has(i):
		return
	var s: Dictionary = steer[i]
	if (p.x - s.far) * s.dir > 0.0:
		s.far = p.x
	elif absf(p.x - s.far) > 34.0:
		s.dir = -s.dir
		s.far = p.x


func _key(code: int) -> void:
	var side := -1 if code in [KEY_LEFT, KEY_A] else (1 if code in [KEY_RIGHT, KEY_D] else 0)
	if rules.phase == Rules.Phase.ALTAR:
		if side != 0:
			cursor = clampi(cursor + side, 0, rules.cards.size() - 1)
		elif code in [KEY_1, KEY_2, KEY_3]:
			_choose(code - KEY_1)
		elif code in FIRE_KEYS:
			_choose(cursor)
	elif rules.phase == Rules.Phase.DEAD:
		if dead_t > AGAIN_AFTER and code in FIRE_KEYS:
			_new_run()
			rules.held = true
	elif side != 0 or code in FIRE_KEYS:
		started = true
		if code in FIRE_KEYS:
			tapped = true


func _choose(i: int) -> void:
	if altar_t < 0.45 or picked >= 0 or i >= rules.cards.size():
		return
	picked = i
	picked_t = 0.0
	shake = 8.0
	_sound("pick")


# ---------- 特效 ----------

func _stop(s: float) -> void:
	freeze = maxf(freeze, s)


func _effects() -> void:
	for e in rules.events:
		var p := Vector2(e.get("x", 0.0), e.get("y", 0.0))
		match e.id:
			"shot":
				open = 1.0
				muzzle = 1.0
				kick = 7.0 + e.tier * 2.0
				shake = maxf(shake, 2.5 + e.tier)
				for i in 2:         # 花瓣當彈殼
					_bit(p + Vector2(0, -8), Vector2(randf_range(-260, 260), randf_range(-420, -160)), Art.PINK, 7, 0.5)
				_sound("shot", e.tier)
			"empty":
				empty_t = 1.0
				_sound("empty")
			"jump":
				squash = -1.0
				_dust(p, 4)
				_sound("jump")
			"airstep":
				squash = -1.0
				open = 1.0
				_ring(p, 70, Art.CYAN)
				_sound("jump")
			"land":
				if e.v > 6.0:
					squash = 1.0
					shake = maxf(shake, e.v * 0.4)
					_dust(p, 8)
				_sound("land")
			"spring":
				squash = -1.0
				_ring(p, 90, Art.GREEN)
				_sound("spring")
			"graze":
				_pop("輕點！", p + Vector2(0, -110), Art.PINK, 36)
				_ring(p, 60, Art.PINK)
				_sound("graze")
			"hit":
				_burst(p, Art.WHITE, 6, 340)
				shake = maxf(shake, 4.0)
				_sound("hit")
			"clang":
				_burst(p, Art.STEEL, 7, 420)
				_sound("clang")
			"spark":
				_burst(p, Art.SHOT[0], 4, 260)
			"crack":
				_burst(p, Art.RED, 6, 260)
				_sound("hit")
			"break":
				var c: Color = {T.STONE: Art.STONE, T.BRICK: Art.BRICK_TOP, T.COIN_BRICK: Art.GOLD, T.SPIKE: Art.RED, T.SPRING: Art.GREEN, T.ALTAR: Art.GOLD}[e.kind]
				for i in 6:
					_bit(p + Vector2(randf_range(-18, 18), randf_range(-14, 14)), Vector2(randf_range(-260, 260), randf_range(-120, 420)), c, randf_range(9, 17), 0.6)
				if e.kind != T.ALTAR and e.kind != T.SPRING:
					shake = maxf(shake, 5.0)
					_sound("break")
			"kill":
				_killed(e, p)
			"blast":
				_ring(p, Rules.BLAST_R, Art.GOLD)
				_burst(p, Art.GOLD, 22, 760)
				shake = maxf(shake, 14.0)
				_stop(0.07)
				_sound("blast")
			"nova":
				_ring(p, 200, Art.RED)
				_sound("blast")
			"coin":
				_sound("coin")
			"heal":
				_pop("+1", p + Vector2(0, -90), Art.RED, 48)
				_ring(p + Vector2(0, -24), 90, Art.RED)
				_sound("heal")
			"more_ammo":
				_pop("彈藥 +1", p + Vector2(0, 90), Art.GOLD, 36)
				_sound("heal")
			"pay":
				pay_t = 0.0
				pay_n = e.n
				pay_c = e.coins
				if e.n >= int(cfg.tiers_combo[0]):
					_ring(p, 60 + minf(e.n, 30) * 6.0, Art.GOLD)
					shake = maxf(shake, 5.0 + minf(e.n, 20) * 0.5)
					_stop(0.05)
				for i in mini(e.coins, 24):
					_bit(p + Vector2(0, -20), Vector2(randf_range(-420, 420), randf_range(-760, -200)), Art.GOLD, 10, 0.7)
				_sound("pay", e.n)
			"hurt":
				shake = 22.0
				flash = 1.0
				_burst(p + Vector2(0, -24), Art.RED, 22, 640)
				_pop("-1", p + Vector2(0, -80), Art.RED, 72)
				_stop(0.16)
				_sound("hurt")
			"altar":
				altar_t = 0.0
				cursor = 1
				steer.clear()
				firing.clear()
				_sound("altar")
			"dead":
				best = maxi(best, rules.floor_n())
				steer.clear()
				firing.clear()
				_stop(0.35)
				_sound("dead")
	if rules.tier() > last_tier:
		_sound("tier", rules.tier())
	last_tier = rules.tier()


func _killed(e: Dictionary, p: Vector2) -> void:
	var red: bool = e.kind in Rules.RED
	var c: Color = Art.RED if red else (Art.STEEL if e.kind == F.SHELL else Art.CYAN)
	combo_pop = 1.0
	jolt = 1.0
	_burst(p, c, 12, 620)
	_burst(p, Art.WHITE, 5, 420)
	falls.append({"p": p, "v": Vector2(randf_range(-240, 240), 520.0 if e.how != "blast" else -200.0), "t": 0.0, "kind": e.kind, "a": randf_range(-14, 14)})
	if e.how == "stomp":
		squash = -1.0
		_ring(p + Vector2(0, -14), 84, Art.WHITE)
		shake = maxf(shake, 9.0)
		_stop(0.065)
		_sound("stomp", e.combo)
	else:
		_ring(p, 50, c)
		shake = maxf(shake, 6.0)
		_stop(0.035)
		_sound("kill", e.combo)


func _sound(id: String, n := 0) -> void:
	if js != null:
		js.play(id, n)


func _bit(p: Vector2, v: Vector2, c: Color, r: float, life: float) -> void:
	r *= 1.35
	if bits.size() < 260:
		bits.append({"p": p, "v": v, "c": c, "r": r, "t": 0.0, "life": life * randf_range(0.7, 1.1)})


func _burst(p: Vector2, c: Color, n: int, v: float) -> void:
	for i in n:
		_bit(p, Vector2.from_angle(randf() * TAU) * v * randf_range(0.35, 1.0), c, randf_range(6, 14), 0.42)


func _dust(p: Vector2, n: int) -> void:
	for i in n:
		_bit(p, Vector2(randf_range(-280, 280), randf_range(-130, -20)), Art.STONE_TOP, randf_range(5, 10), 0.35)


func _ring(p: Vector2, r: float, c: Color) -> void:
	rings.append({"p": p, "r": r, "c": c, "t": 0.0})


func _pop(s: String, p: Vector2, c: Color, size: int) -> void:
	pops.append({"s": s, "p": p, "c": c, "size": size, "t": 0.0})


func _decay(delta: float) -> void:
	shake = maxf(0.0, shake - (shake * 9.0 + 6.0) * delta)
	kick = move_toward(kick, 0.0, 90.0 * delta)
	flash = maxf(0.0, flash - delta * 4.0)
	muzzle = maxf(0.0, muzzle - delta * 16.0)
	empty_t = maxf(0.0, empty_t - delta * 4.0)
	combo_pop = maxf(0.0, combo_pop - delta * 6.0)
	jolt = maxf(0.0, jolt - delta * 5.0)
	pay_t += delta


func _animate(delta: float) -> void:
	open = maxf(0.0, open - delta * 4.5)
	squash = move_toward(squash, 0.0, delta * 6.0)
	for b in bits:
		b.t += delta
		b.v.y += 1500.0 * delta
		b.v *= 1.0 - 1.6 * delta
		b.p += b.v * delta
	bits = bits.filter(func(b): return b.t < b.life)
	for q in pops:
		q.t += delta
	pops = pops.filter(func(q): return q.t < 0.8)
	for q in rings:
		q.t += delta
	rings = rings.filter(func(q): return q.t < 0.26)
	for q in falls:
		q.t += delta
		q.v.y += 1800.0 * delta
		q.p += q.v * delta
	falls = falls.filter(func(q): return q.t < 0.7)
	if rules.phase == Rules.Phase.PLAY and started:
		trail.push_front(Vector2(rules.x, rules.feet))
		if trail.size() > 7:
			trail.pop_back()
		var near := _near()
		beat -= delta
		if near < 170.0 and beat <= 0.0 and rules.safe <= 0:
			beat = 0.16 + maxf(near, 0.0) / 170.0 * 0.3
			_sound("danger")


## 頭頂離天花板的尖端還有多遠
func _near() -> float:
	return rules.feet - Rules.HEAD - rules.ceil_y - Rules.TEETH


# ---------- 畫 ----------

func _at(p: Vector2) -> Vector2:
	return Vector2(WALL + p.x, p.y - rules.cam)


var _left := 0.0
var _off := Vector2.ZERO


## 井的座標轉換：縮放、置中、震動
func _well() -> void:
	draw_set_transform(Vector2(_left, STRIP) + _off, 0.0, Vector2(z, z))


func _draw() -> void:
	_left = (W - W * z) / 2.0
	_off = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake + Vector2(0, -kick)
	draw_rect(Rect2(0, 0, W, H), Art.INK)
	_well()
	_draw_well()
	_draw_tiles()
	for c in rules.coins:
		if c.y > rules.cam - 40.0 and c.y < rules.cam + _tall():
			Art.coin(self, _at(Vector2(c.x, c.y)), t + c.x * 0.01, 1.0 if c.still else 0.8)
	_draw_foes()
	_draw_shots()
	for q in rings:
		var k: float = q.t / 0.26
		draw_arc(_at(q.p), q.r * (0.35 + 0.65 * (1.0 - pow(1.0 - k, 3))), 0, TAU, 28, Color(q.c, 1.0 - k * k), 14.0 * (1.0 - k) + 2.0)
	if rules.phase != Rules.Phase.DEAD:
		_draw_hero()
	for b in bits:
		var k: float = 1.0 - b.t / b.life
		draw_rect(Rect2(_at(b.p) - Vector2.ONE * b.r * k / 2.0, Vector2.ONE * b.r * k), b.c)
	_draw_ceiling()
	for q in pops:
		var up := 60.0 * (1.0 - pow(1.0 - q.t / 0.8, 3))
		_text(q.s, _at(q.p) - Vector2(0, up), q.size, q.c)
	if flash > 0.0:
		draw_rect(Rect2(0, -60, W, _tall() + 120), Color(Art.RED, flash * 0.4))
	draw_set_transform(Vector2.ZERO)
	if _left > 0.5:             # 縮小的時候兩邊補黑
		draw_rect(Rect2(0, STRIP, _left, H), Art.INK)
		draw_rect(Rect2(W - _left, STRIP, _left, H), Art.INK)
	_draw_pay()
	_draw_strip()
	if band > 0.0:
		_draw_buttons()
	if not started:
		_draw_start()
	if rules.phase == Rules.Phase.ALTAR:
		_draw_altar()
	elif rules.phase == Rules.Phase.DEAD:
		_draw_dead()


## 井裡看得到多高（世界座標）
func _tall() -> float:
	return (H - STRIP - band) / z


func _text(s: String, at: Vector2, size: int, c: Color, align := 0, outline := true) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := Vector2(roundf(at.x - (w / 2.0 if align == 0 else (w if align > 0 else 0.0))), roundf(at.y))
	if outline:
		draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(6, size / 4), Color(Art.INK, c.a))
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


func _draw_well() -> void:
	var base: Color = Art.WELL[rules.relics.size() % Art.WELL.size()]
	var tall := _tall()
	draw_rect(Rect2(0, -40, W, tall + 80), base)
	# 井壁的磚縫，移動得比前景慢一點，掉多快看得出來
	var far := rules.cam * 0.6
	var line := base.lightened(0.07)
	var r0 := int(floorf(far / 72.0)) - 1
	for i in int(tall / 72.0) + 3:
		var y := (r0 + i) * 72.0 - far
		draw_rect(Rect2(WALL, y, W - WALL * 2, 4), line)
		for k in 5:
			draw_rect(Rect2(WALL + k * 148.0 + (74.0 if (r0 + i) % 2 != 0 else 0.0), y, 4, 72), line)
	var px := float(cfg.floor_px)
	var a := maxi(1, int((rules.cam - Rules.START_Y) / px))
	for f in range(a, a + int(tall / px) + 2):
		var y := Rules.START_Y + f * px - rules.cam
		_text(str(f), Vector2(W - WALL - 14, y + 12), 36, base.lightened(0.22), 1, false)
	if best > 3 and runs > 1:
		var y := Rules.START_Y + best * px - rules.cam
		if y > -40 and y < tall + 40:
			for i in 17:
				draw_rect(Rect2(WALL + i * 40.0, y, 22, 5), Art.GOLD)
			_text("最深", Vector2(WALL + 14, y - 10), 24, Art.GOLD, -1)
	# 全速下墜的線
	var fast := clampf((rules.vy - 9.0) / 4.5, 0.0, 1.0)
	if fast > 0.0 and rules.phase == Rules.Phase.PLAY:
		for i in 9:
			var x := WALL + fmod(i * 173.0 + 40.0, W - WALL * 2)
			var y := tall - fposmod(t * 1900.0 + i * 337.0, tall + 260.0) + 60.0
			draw_rect(Rect2(x, y, 3, 170), Color(1, 1, 1, 0.10 * fast))


func _draw_tiles() -> void:
	var a := int(rules.cam / Rules.CELL) - 1
	for r in range(a, a + int(_tall() / Rules.CELL) + 3):
		if not rules.rows.has(r):
			continue
		var row: Array = rules.rows[r]
		for c in row.size():
			var k: int = row[c]
			if k != T.NONE:
				Art.tile(self, k, _at(Vector2(c * Rules.CELL, r * Rules.CELL)), t, c == 0 or row[c - 1] != k, c == 13 or row[c + 1] != k, rules.weak.has(r * 100 + c))
	for x in [0.0, W - WALL]:
		draw_rect(Rect2(x, -60, WALL, _tall() + 120), Art.STONE_DARK)
		draw_rect(Rect2(x + (WALL - 5 if x == 0.0 else 0.0), -60, 5, _tall() + 120), Art.STONE)


func _draw_foes() -> void:
	var tall := _tall()
	for f in rules.foes:
		var y: float = f.y - rules.cam
		if y < -60.0 or y > tall + 60.0:
			continue
		var look: Vector2 = Vector2(rules.x - f.x, rules.feet - f.y).normalized()
		Art.foe(self, f, _at(Vector2(f.x, f.y)), t, rules.tick - f.hit_t < 4, tex, look)
	for q in falls:
		if not q.kind in [F.JELLY, F.SLIME, F.BAT]:
			continue
		var im: Texture2D = tex.bat[1] if q.kind == F.BAT else tex.slime[0]
		var k: float = 4.0 * (1.0 - q.t / 0.7) * z
		draw_set_transform(Vector2(_left, STRIP) + _off + _at(q.p) * z, q.a * q.t, Vector2(k, k))
		draw_texture(im, -im.get_size() / 2.0, Color(5, 5, 5) if q.t < 0.05 else Color.WHITE)
	_well()


func _draw_shots() -> void:
	for s in rules.shots:
		var p := _at(Vector2(s.x, s.y))
		var v := Vector2(s.vx, s.vy).normalized()
		var c: Color = _glow(s.big)
		var w: float = 13.0 + s.big * 5.0
		draw_line(p - v * (54.0 + s.big * 12.0), p + v * 14.0, Color(c, 0.4), w + 10.0)
		draw_line(p - v * 32.0, p + v * 14.0, c, w)
		draw_line(p - v * 16.0, p + v * 12.0, Art.WHITE, w * 0.55)


## 連擊等級的顏色，最高級會一直變色
func _glow(tr: int) -> Color:
	return Art.SHOT[tr] if tr < 3 else Color.from_hsv(fmod(t * 2.0, 1.0), 0.45, 1.0)


func _draw_hero() -> void:
	var name := "idle"
	var f := int(t * 3.0)
	if rules.safe > int(cfg.safe_ticks) - 14:
		name = "dying"
		f = 0
	elif not rules.grounded:
		name = "bounce" if rules.vy < -3.0 else "fall"
		f = int(t * 14.0)
	elif absf(rules.vx) > 0.8:
		name = "run"
		f = int(t * 14.0)
	var p := _at(Vector2(rules.x, rules.feet))
	if rules.vy > 10.0 and not rules.grounded:       # 全速時拖出殘影
		for i in range(trail.size() - 1, 1, -2):
			_sprite(HERO[name], f, _at(trail[i]), Vector2(4, 4.3), Color(1, 0.5, 0.8, 0.22))
	var s := Vector2(4, 4)
	if squash > 0.0:
		s *= Vector2(1.0 + squash * 0.4, 1.0 - squash * 0.38)
	elif squash < 0.0:
		s *= Vector2(1.0 + squash * 0.22, 1.0 - squash * 0.28)
	elif not rules.grounded:
		s.y *= 1.0 + clampf(rules.vy, 0.0, 14.0) * 0.009
	var blink := rules.safe > 0 and int(t * 20.0) % 2 == 0
	var tr := rules.tier()
	var c := _glow(tr)
	if tr > 0:                  # 連擊越高，身上的光越大
		draw_circle(p + Vector2(0, -34), 50.0 + tr * 7.0 + sin(t * 18.0) * 4.0, Color(c, 0.22))
	if not rules.grounded:
		Art.parasol(self, p + Vector2(0, 4), open, rules.ammo <= 0, c)
	else:                       # 站著的時候收起來拿在手上
		Art.parasol(self, p + Vector2(rules.face * 32, -30), 0.0, false, c)
	_sprite(HERO[name], f, p, s, Color(1, 1, 1, 0.35) if blink else Color.WHITE)
	if muzzle > 0.0:
		var m := p + Vector2(0, 36)
		draw_circle(m, 26.0 * muzzle + 6.0, Color(c, 0.6))
		draw_circle(m, 14.0 * muzzle + 4.0, Art.WHITE)
		for a in [-0.7, 0.7]:
			draw_line(m, m + Vector2(sin(a), cos(a)) * 52.0 * muzzle, c, 7.0)
	_draw_ammo(p)
	if rules.combo >= 2:
		var size: int = [36, 48, 60, 72][tr] + int(combo_pop * 24.0)
		_text(str(rules.combo), p + Vector2(0, -114 - tr * 2), size, Art.WHITE if tr == 0 else c)
	if rules.graze > 0:
		draw_rect(Rect2(p + Vector2(-40, 8), Vector2(80.0 * rules.graze / float(cfg.graze_ticks), 8)), Art.PINK)


func _sprite(set_: Array, f: int, p: Vector2, s: Vector2, c: Color) -> void:
	draw_set_transform(Vector2(_left, STRIP) + _off + p * z, 0.0, Vector2(s.x * rules.face, s.y) * z)
	draw_texture(set_[f % set_.size()], Vector2(-12, -20), c)
	_well()


## 彈藥就在公主頭上，眼睛不用離開她
func _draw_ammo(p: Vector2) -> void:
	var n := rules.max_ammo
	var w := minf(12.0, 120.0 / n)
	var x := p.x - n * w / 2.0 + sin(t * 70.0) * 5.0 * empty_t
	draw_rect(Rect2(x - 4, p.y - 106, n * w + 6, 20), Art.INK)
	for i in n:
		var c: Color = Art.SHOT[1] if i < rules.ammo else Art.DIM
		if rules.ammo == 0:
			c = Art.RED if int(t * 10.0) % 2 == 0 else Art.RED_DARK
		elif rules.ammo <= 2 and i < rules.ammo:
			c = Art.RED
		draw_rect(Rect2(x + i * w, p.y - 103, w - 3, 14), c)


func _draw_ceiling() -> void:
	var y := rules.ceil_y - rules.cam - jolt * 8.0
	var fear := clampf(1.0 - _near() / 230.0, 0.0, 1.0) if started and rules.phase != Rules.Phase.ALTAR else 0.0
	y += sin(t * 50.0) * fear * 4.0
	if fear > 0.0:
		for i in 5:
			draw_rect(Rect2(WALL, y + i * 34.0, W - WALL * 2, 34), Color(Art.RED, fear * 0.32 * (1.0 - i / 5.0)))
	if y < -60.0:
		return
	draw_rect(Rect2(0, -80, W, y + 88), Art.STEEL_DARK)
	draw_rect(Rect2(0, y + 2, W, 6), Art.STEEL)
	var c: Color = Art.STEEL.lerp(Art.RED, maxf(fear, 0.25))
	for i in 21:
		var x := WALL + i * 32.0
		draw_colored_polygon([Vector2(x, y + 7), Vector2(x + 32, y + 7), Vector2(x + 16, y + 7 + Rules.TEETH)], c)


## 連擊結帳：落地時大大跳一下
func _draw_pay() -> void:
	if pay_t > 0.95 or rules.phase == Rules.Phase.DEAD:
		return
	var big := pay_n >= int(cfg.tiers_combo[0])
	var k := minf(pay_t / 0.12, 1.0)
	var fade := clampf((0.95 - pay_t) / 0.25, 0.0, 1.0)
	var y := STRIP + 180.0
	if big:
		_text("%d 連擊" % pay_n, Vector2(W / 2.0, y), int(lerpf(110, 72, k)), Color(Art.WHITE, fade))
	_text("+%d" % pay_c, Vector2(W / 2.0, y + (58.0 if big else 0.0)), 48, Color(Art.GOLD, fade))


func _draw_strip() -> void:
	draw_rect(Rect2(0, 0, W, STRIP), Art.INK)
	var last := rules.hp == 1 and rules.phase == Rules.Phase.PLAY
	for i in rules.max_hp:
		var s := 6.0 + (1.0 if last and i == 0 and int(t * 6.0) % 2 == 0 else 0.0)
		Art.heart(self, Vector2(48 + i * 50, 44), s, i < rules.hp)
	for i in rules.relics.size():
		Art.icon(self, rules.relics[i], Vector2(262 + i * 42, 44), 17.0, t)
	_text(str(rules.floor_n()), Vector2(W - 58, 62), 48, Art.WHITE, 1)
	_text("層", Vector2(W - 24, 60), 24, Art.TEXT, 1)
	# 金幣條：滿了補 1 格血，血滿就多 1 發彈藥
	var k := float(rules.purse) / rules.price
	draw_rect(Rect2(0, STRIP - 16, W, 16), Art.PANEL)
	draw_rect(Rect2(0, STRIP - 16, (W - 40) * k, 16), Art.GOLD)
	if rules.hp < rules.max_hp:
		Art.heart(self, Vector2(W - 20, STRIP - 9), 4.0, true)
	else:
		for i in 3:
			draw_rect(Rect2(W - 32 + i * 9, STRIP - 17, 6, 16), Art.SHOT[1])


func _draw_buttons() -> void:
	var y := H - band
	draw_rect(Rect2(0, y, W, band), Art.INK)
	draw_rect(Rect2(0, y, W, 4), Art.STONE_DARK)
	var d := _dir()
	var hint := not started
	for side in [-1, 1]:
		var r := Rect2(12 if side < 0 else _mid() + 6, y + 16, _mid() - 18, band - 32)
		var on: bool = d == side
		draw_rect(r, Art.STONE_DARK if on else Art.PANEL)
		var c := r.get_center() + Vector2(side * (6.0 if on else 0.0), 0)
		draw_colored_polygon([c + Vector2(side * 34, 0), c + Vector2(-side * 22, -38), c + Vector2(-side * 22, 38)], Art.WHITE if on or hint else Art.STONE)
	var b := Rect2(W * FIRE_X + 6, y + 16, W * (1.0 - FIRE_X) - 18, band - 32)
	var press := rules.held and rules.phase == Rules.Phase.PLAY
	draw_rect(b, Art.PINK_DARK if press else Art.PANEL)
	_big_parasol(b.get_center() + Vector2(0, -18 + (6 if press else 0)), press)
	var n := rules.max_ammo
	var w := (b.size.x - 40.0) / n
	for i in n:
		draw_rect(Rect2(b.position.x + 20 + i * w, b.end.y - 34, w - 5, 20), Art.SHOT[1] if i < rules.ammo else Art.DIM)
	if hint:
		var k := fmod(t * 1.2, 1.0)
		draw_rect(b.grow(-4.0 + k * 10.0), Color(Art.GOLD, 1.0 - k), false, 8.0)


func _big_parasol(m: Vector2, press: bool) -> void:
	var o := 1.0 if press else 0.55
	draw_line(m + Vector2(0, -52), m + Vector2(0, 30), Art.WHITE, 6.0)
	draw_colored_polygon([m + Vector2(-70 * o, -14), m + Vector2(70 * o, -14), m + Vector2(0, 34)], Art.PINK)
	draw_rect(Rect2(m + Vector2(-72 * o, -20), Vector2(144 * o, 8)), Art.WHITE)
	if press or not started and fmod(t, 0.8) < 0.4:
		draw_line(m + Vector2(0, 40), m + Vector2(0, 62), Art.SHOT[1], 12.0)


## 還沒開始：電腦畫出按鍵，手機就讓下面的按鈕自己亮
func _draw_start() -> void:
	_text("公主下樓梯", Vector2(W / 2.0, STRIP + 170), 72, Art.WHITE)
	if band > 0.0:
		return
	var y := STRIP + _tall() * z * 0.66
	for side in [-1, 1]:
		var c := Vector2(190 + side * 58, y)
		_cap(Rect2(c - Vector2(48, 44), Vector2(96, 88)), (fmod(t, 1.6) < 0.8) == (side < 0))
		draw_colored_polygon([c + Vector2(side * 22, 0), c + Vector2(-side * 14, -24), c + Vector2(-side * 14, 24)], Art.WHITE)
	_cap(Rect2(350, y - 44, 300, 88), fmod(t, 0.8) < 0.4)
	_text("空白鍵", Vector2(500, y + 14), 36, Art.WHITE, 0, false)


func _cap(r: Rect2, on: bool) -> void:
	draw_rect(r.grow(5), Art.GOLD if on else Art.STONE_DARK)
	draw_rect(r, Art.PANEL)


# ---------- 祭壇 ----------

func _card(i: int) -> Rect2:
	var gap := 20.0
	var w := (W - gap * 4) / 3.0
	return Rect2(gap + i * (w + gap), clampf(H * 0.36, STRIP + 60, H - band - 370), w, 340)


func _draw_altar() -> void:
	var k := clampf(altar_t / 0.2, 0.0, 1.0)
	draw_rect(Rect2(0, STRIP, W, H - STRIP), Color(Art.INK, 0.66 * k))
	for i in rules.cards.size():
		var r := _card(i)
		r.position.y += (1.0 - k) * 80.0 + sin(t * 3.0 + i) * 4.0
		var on := picked == i or (picked < 0 and band <= 0.0 and i == cursor)
		if picked == i:
			r = r.grow(14.0 * (1.0 - picked_t / 0.28))
		elif picked >= 0:
			r.position.y += picked_t * 900.0
		draw_rect(r.grow(8), Art.WHITE if on else Art.GOLD)
		draw_rect(r, Art.PANEL)
		draw_rect(Rect2(r.position + Vector2(10, 10), Vector2(r.size.x - 20, 160)), Art.INK)
		Art.icon(self, rules.cards[i], r.position + Vector2(r.size.x / 2.0, 90), 48.0, t)
		_text(Art.NAMES[rules.cards[i]], r.position + Vector2(r.size.x / 2.0, 222), 36, Art.WHITE, 0, false)
		var lines: Array = Art.LINES[rules.cards[i]]
		for n in lines.size():
			_text(lines[n], r.position + Vector2(r.size.x / 2.0, 266 + n * 36), 24, Art.TEXT, 0, false)


# ---------- 死掉 ----------

const WHY := {
	Cause.CEIL: ["被天花板追上", "打怪會把天花板頂回去"],
	Cause.BALL: ["撞上刺球", "紅色不能踩，要用射的"],
	Cause.GHOST: ["被紅眼抓到", "紅色不能踩，要用射的"],
	Cause.SPIKE: ["踩到尖刺", "紅色尖刺射兩下就碎"],
	Cause.BUMP: ["側面撞到怪", "要從上面踩，或先射掉"],
}


func _draw_dead() -> void:
	var k := minf(dead_t * 5.0, 1.0)
	draw_rect(Rect2(0, STRIP, W, H - STRIP), Color(Art.INK, 0.82 * k))
	var last: Dictionary = rules.hits[-1]
	var p := _at(Vector2(rules.x, rules.feet)) * z + Vector2(_left, STRIP)
	p = Vector2(clampf(p.x, 90, W - 90), clampf(p.y, STRIP + 120, H * 0.36))
	draw_circle(p + Vector2(0, -24), 74.0 + sin(t * 6.0) * 4.0, Color(Art.RED, 0.35))
	draw_set_transform(p, 0.0, Vector2(4.0 * rules.face, 4.0))
	draw_texture(HERO.dying[mini(int(dead_t * 5.0), 2)], Vector2(-12, -20))
	draw_set_transform(Vector2.ZERO)
	if dead_t < 0.18:           # 先看清楚是被什麼打到
		return
	var y := p.y + 110.0
	_text(WHY[last.cause][0], Vector2(W / 2.0, y), 72, Art.RED)
	_text(WHY[last.cause][1], Vector2(W / 2.0, y + 52), 36, Art.WHITE)
	# 每一格血是怎麼沒的
	var list := rules.hits.slice(-6)
	for i in list.size():
		var c := Vector2(W / 2.0 + (i - (list.size() - 1) / 2.0) * 104.0, y + 134)
		draw_rect(Rect2(c - Vector2(46, 46), Vector2(92, 92)), Art.RED_DARK if i == list.size() - 1 else Art.PANEL)
		_draw_cause(list[i], c)
	_text("%d 層" % rules.floor_n(), Vector2(W / 2.0, y + 262), 72, Art.GOLD if rules.floor_n() >= best else Art.WHITE)
	_text("最深 %d　最高連擊 %d　打倒 %d" % [best, rules.best_combo, rules.kills], Vector2(W / 2.0, y + 312), 24, Art.TEXT)
	if dead_t > AGAIN_AFTER:
		var r := Rect2(W / 2.0 - 170, y + 346, 340, 92)
		_cap(r, fmod(t, 0.7) < 0.35)
		_text("再來一次", r.get_center() + Vector2(0, 14), 36, Art.WHITE, 0, false)


func _draw_cause(h: Dictionary, c: Vector2) -> void:
	match h.cause:
		Cause.CEIL:
			draw_rect(Rect2(c + Vector2(-34, -30), Vector2(68, 14)), Art.STEEL_DARK)
			for i in 3:
				draw_colored_polygon([c + Vector2(-34 + i * 23, -16), c + Vector2(-12 + i * 23, -16), c + Vector2(-23 + i * 23, 18)], Art.STEEL)
		Cause.SPIKE:
			Art.tile(self, T.SPIKE, c + Vector2(-24, -16), t, true, true, false)
		_:
			var f := Rules.Foe.new()
			f.kind = h.kind
			Art.foe(self, f, c, t, false, tex, Vector2.ZERO)


# ---------- 截圖 ----------

func _capture() -> void:
	frame += 1
	var every := int(auto.get("every", "6"))
	if frame % every == 0 and frame >= int(auto.get("from", "0")):
		var n := frame / every
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%05d.png" % [auto.shots, n])
	if frame >= int(auto.get("max", "600")):
		get_tree().quit()
