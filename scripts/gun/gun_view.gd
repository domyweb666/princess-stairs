extends Node2D
## 往下開槍原型的世界、操作和打擊感。規則都在 gun_rules.gd，貼在螢幕上的東西（血、標題、按鈕、祭壇、結算）在 gun_ui.gd。
## 畫法照原版（STYLE_GUIDE.md）：一點 3 px、座標對齊、不透明、不旋轉不拉伸圖片。
## 手機：左下角左右移動，右半邊跳和開槍。電腦：方向鍵加空白鍵。

const Rules := preload("res://scripts/gun/gun_rules.gd")
const Art := preload("res://scripts/gun/gun_art.gd")
const Bot := preload("res://scripts/gun/gun_bot.gd")
const Ui := preload("res://scripts/gun/gun_ui.gd")
const T := Rules.T
const F := Rules.F
const Cause := Rules.Cause
const FONT := preload("res://assets/fonts/Cubic_11.ttf")

const W := 720.0
const WALL := 24.0
const PX := 3.0
const TILE := Art.TILE
const TICK := 1.0 / 60.0
const STRIP := 100.0            # 井的上緣離螢幕頂多遠，上面疊血量和樓層
const NEED := 1080.0            # 至少要看到這麼高的井，不夠就整個畫面一起縮小
const FIRE_X := 0.54            # 手指在這條線右邊＝跳和開槍
const AGAIN_AFTER := 0.45
const FIRE_KEYS := [KEY_SPACE, KEY_DOWN, KEY_S, KEY_UP, KEY_W, KEY_Z, KEY_X, KEY_J, KEY_K, KEY_ENTER]
## 主題跟原版一樣：第 31 樓換熔岩
const THEMES := [
	{"from": 0, "name": "城堡塔樓", "speed": 0.35, "bg": preload("res://scenes/bg/castle.tscn")},
	{"from": 31, "name": "熔岩深處", "speed": 0.3, "bg": preload("res://scenes/bg/lava.tscn")},
]
const BG_H := 64 * TILE
const REST_Y := 72.0
const TEETH_LOW := 21.0         # 尖刺圖只有 24 高，往下移到剛好在判定會被刺到的地方碰到皇冠

var cfg: Dictionary
var rules: Rules
var font: FontFile
var ui: Ui
var bg_root: Node2D
var theme_idx := -1
var H := 1280.0                 # 畫面高，單位跟 W 一樣
var side := 0.0                 # 畫面比 720 寬的時候，井的左右各多出多少
var top := STRIP
var band := 0.0                 # 下面放按鈕的高度，沒有觸控就是 0
var z := 1.0
var acc := 0.0
var t := 0.0
var started := false
var runs := 0
var best := 0
var old_best := 0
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
var open := 0.0                 # 洋傘撐開多少
var squash := 0.0
var muzzle := 0.0
var empty_t := 0.0
var combo_pop := 0.0
var heart_t := 0.0              # 剛掉的那顆心還要閃多久
var last_tier := 0
var jolt := 0.0                 # 天花板被頂回去時抖一下
var bits: Array = []
var pops: Array = []
var rings: Array = []
var falls: Array = []           # 被打飛的屍體
var trail: Array = []
var beat := 0.0

var dead_t := 0.0
var dead_y := 0.0
var dead_vy := 0.0
var altar_t := 0.0
var cursor := 1
var picked := -1
var picked_t := 0.0
var pay_t := 9.0
var pay_n := 0
var pay_c := 0
var banner := ""
var banner_t := 0.0

# 桌面版自動試玩和截圖用：--auto=一般 --style=air --seed=3 --shots=資料夾 --every=6 --from=0 --max=600 --touch=1
# --theme=1 一開始就是熔岩，只換畫面
var auto := {}
var bot: Bot = null
var frame := 0


func _ready() -> void:
	font = FONT.duplicate()
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.hinting = TextServer.HINTING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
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
	bg_root = Node2D.new()
	bg_root.scale = Vector2(PX, PX)
	bg_root.z_index = -2
	add_child(bg_root)
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	ui = Ui.new()
	ui.view = self
	ui.font = font
	layer.add_child(ui)
	_layout()
	_new_run()


func _new_run() -> void:
	old_best = best
	rules = Rules.new(cfg, int(auto.get("seed", randi() & 0x7fffffff)), runs == 0)
	started = runs > 0
	runs += 1
	acc = 0.0
	freeze = 0.0
	shake = 0.0
	dead_t = 0.0
	altar_t = 0.0
	picked = -1
	pay_t = 9.0
	banner_t = 0.0
	heart_t = 0.0
	last_tier = 0
	for a in [bits, pops, rings, falls, trail]:
		a.clear()
	if auto.has("auto"):
		started = true
		bot = Bot.new(rules, auto.auto, auto.get("style", "air"), 7)
	_set_theme(false)


## 畫面太矮就把整個畫面（字和按鈕也一起）縮小，每個像素才會一樣大
func _layout() -> void:
	var win := Vector2(get_window().size)
	var h := W * win.y / maxf(win.x, 1.0)
	var low := clampf(h * 0.21, 200.0, 300.0) if touch else 0.0
	z = minf(1.0, (h - STRIP - low) / NEED)
	var want := Vector2i(roundi(W / z), 1280)
	if get_window().content_scale_size != want:
		get_window().content_scale_size = want
	var size := get_viewport_rect().size
	H = size.y
	side = Art.snap((size.x - W) / 2.0)
	top = Art.snap(STRIP / z)
	band = Art.snap(low / z)
	ui.layout(H, 0.0)
	ui.position.x = side


func _set_theme(tell: bool) -> void:
	var want := 0
	for i in THEMES.size():
		if rules.floor_n() >= int(THEMES[i].from) or i <= int(auto.get("theme", "0")):
			want = i
	if tell:                    # 跳回上一樓不會換回去
		want = maxi(want, theme_idx)
	if want == theme_idx:
		return
	theme_idx = want
	for n in bg_root.get_children():
		n.queue_free()
	for j in 3:
		var inst: Node2D = THEMES[want].bg.instantiate()
		inst.position.y = j * 64 * 8
		bg_root.add_child(inst)
	if tell:
		banner = "進入%s！" % THEMES[want].name
		banner_t = 2.0


func _process(delta: float) -> void:
	_layout()
	delta = TICK if auto.has("shots") else minf(delta, 0.1)
	t += delta
	_decay(delta)
	if freeze > 0.0:
		freeze -= delta
	else:
		_advance(delta)
	if rules.phase != Rules.Phase.DEAD:
		_set_theme(true)
	bg_root.position = Vector2(0, Art.snap(-fposmod(rules.cam * float(THEMES[theme_idx].speed), BG_H)))
	position = Vector2(side + Art.snap(randf_range(-shake, shake)), Art.snap(randf_range(-shake, shake) - kick))
	queue_redraw()
	ui.queue_redraw()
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
			dead_vy = minf(dead_vy + 1900.0 * delta, 950.0)
			dead_y += dead_vy * delta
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


## 手指的座標換成 720 寬的螢幕，跟畫面縮多小無關
func _screen(p: Vector2) -> Vector2:
	return p * z


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_down(event.index, event.position)
		else:
			steer.erase(event.index)
			firing.erase(event.index)
	elif event is InputEventScreenDrag:
		_drag(event.index, _screen(event.position))
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(event.keycode)


func _down(i: int, p: Vector2) -> void:
	if js != null and not touch:    # 有觸控的電腦：真的用手指碰了才換成手機的按鈕
		touch = bool(js.touch)
	if rules.phase == Rules.Phase.ALTAR:
		for c in rules.cards.size():
			if ui.card(c).grow(8).has_point(p - Vector2(side, 0)):
				_choose(c)
	elif rules.phase == Rules.Phase.DEAD:
		if dead_t > AGAIN_AFTER:
			_new_run()
	else:
		started = true
		_hold(i, _screen(p))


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
				for i in 2:         # 彈殼
					_bit(p + Vector2(0, -8), Vector2(randf_range(-260, 260), randf_range(-420, -160)), Art.C_GOLD, 2, 0.4)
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
				_burst(p, Art.C_GEM, 8, 320)
				_sound("jump")
			"land":
				if e.v > 6.0:
					squash = 1.0
					shake = maxf(shake, e.v * 0.4)
					_dust(p, 8)
				_sound("land")
			"spring":
				squash = -1.0
				_burst(p, Art.C_GOLD, 10, 420)
				_sound("spring")
			"graze":
				_pop("輕點！", p + Vector2(0, -110), Art.C_GEM)
				_burst(p, Art.C_GEM, 8, 320)
				_sound("graze")
			"hit":
				_burst(p, Art.C_TEXT, 6, 340)
				shake = maxf(shake, 4.0)
				_sound("hit")
			"clang":
				_burst(p, Art.C_DIM, 7, 420)
				_sound("clang")
			"spark":
				_burst(p, Art.C_GOLD, 4, 260, 1)
			"crack":
				_burst(p, Art.C_MOB, 6, 260)
				_sound("hit")
			"break":
				var c: Array = {T.STONE: [Art.C_GRASS, Art.C_DIM], T.BRICK: [Art.C_DIM, Art.C_STONE], T.COIN_BRICK: [Art.C_DIM, Art.C_STONE], T.SPIKE: [Art.C_MOB, Art.C_HURT], T.SPRING: [Art.C_GOLD, Art.C_TEXT], T.ALTAR: [Art.C_GOLD, Art.C_CARPET]}[e.kind]
				for i in 6:
					_bit(p + Vector2(randf_range(-18, 18), randf_range(-14, 14)), Vector2(randf_range(-260, 260), randf_range(-120, 420)), c[i % 2], 2 + i % 2, 0.6)
				if e.kind != T.ALTAR and e.kind != T.SPRING:
					shake = maxf(shake, 5.0)
					_sound("break")
			"kill":
				_killed(e, p)
			"blast":
				_ring(p, Rules.BLAST_R)
				_burst(p, Art.C_GOLD, 22, 760, 3)
				shake = maxf(shake, 14.0)
				_stop(0.07)
				_sound("blast")
			"nova":
				_ring(p, 200)
				_sound("blast")
			"coin":
				_sound("coin")
			"heal":
				_pop("補一條命！", p + Vector2(0, -110), Art.C_GOLD)
				_burst(p + Vector2(0, -24), Art.C_ITEM, 14, 420)
				_sound("heal")
			"more_ammo":
				_pop("彈藥 +1", p + Vector2(0, 90), Art.C_GOLD)
				_sound("heal")
			"pay":
				pay_t = 0.0
				pay_n = e.n
				pay_c = e.coins
				if e.n >= int(cfg.tiers_combo[0]):
					_ring(p, 60 + minf(e.n, 30) * 6.0)
					shake = maxf(shake, 5.0 + minf(e.n, 20) * 0.5)
					_stop(0.05)
				for i in mini(e.coins, 24):
					_bit(p + Vector2(0, -20), Vector2(randf_range(-420, 420), randf_range(-760, -200)), Art.C_GEM, 2, 0.7)
				_sound("pay", e.n)
			"hurt":
				shake = 22.0
				heart_t = 1.2
				_burst(p + Vector2(0, -24), Art.C_HURT, 22, 640)
				if rules.hp > 0:
					_pop("還有 %d 條命" % rules.hp if rules.hp > 1 else "最後一條命！", p + Vector2(0, -110), Art.C_TEXT)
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
				dead_y = 0.0
				dead_vy = -400.0
				steer.clear()
				firing.clear()
				_stop(0.35)
				_sound("dead")
	if rules.tier() > last_tier:
		_sound("tier", rules.tier())
	last_tier = rules.tier()


func _killed(e: Dictionary, p: Vector2) -> void:
	var red: bool = e.kind in Rules.RED
	var c: Color = Art.C_HURT if red else (Art.C_DIM if e.kind == F.SHELL else Art.C_MOB)
	combo_pop = 1.0
	jolt = 1.0
	_burst(p, c, 12, 620)
	_burst(p, Art.C_TEXT, 5, 420)
	falls.append({"p": p, "v": Vector2(randf_range(-240, 240), 520.0 if e.how != "blast" else -200.0), "t": 0.0, "kind": e.kind})
	if e.how == "stomp":
		squash = -1.0
		_ring(p + Vector2(0, -14), 84)
		shake = maxf(shake, 9.0)
		_stop(0.065)
		_sound("stomp", e.combo)
	else:
		shake = maxf(shake, 6.0)
		_stop(0.035)
		_sound("kill", e.combo)


func _sound(id: String, n := 0) -> void:
	if js != null:
		js.play(id, n)


## 碎屑：n 是幾個像素格大。不透明，時間到直接消失
func _bit(p: Vector2, v: Vector2, c: Color, n: int, life: float) -> void:
	if bits.size() < 260:
		bits.append({"p": p, "v": v, "c": c, "r": n * PX, "t": 0.0, "life": life * randf_range(0.7, 1.1)})


func _burst(p: Vector2, c: Color, n: int, v: float, size := 2) -> void:
	for i in n:
		_bit(p, Vector2.from_angle(randf() * TAU) * v * randf_range(0.35, 1.0), c, size - i % 2 if size > 1 else 1, 0.42)


func _dust(p: Vector2, n: int) -> void:
	for i in n:
		_bit(p, Vector2(randf_range(-280, 280), randf_range(-130, -20)), Art.C_DIM, 1 + i % 2, 0.35)


func _ring(p: Vector2, r: float) -> void:
	rings.append({"p": p, "r": r, "t": 0.0})


func _pop(s: String, p: Vector2, c: Color) -> void:
	pops.append({"s": s, "p": p, "c": c, "t": 0.0})


func _decay(delta: float) -> void:
	shake = maxf(0.0, shake - (shake * 9.0 + 6.0) * delta)
	kick = move_toward(kick, 0.0, 90.0 * delta)
	muzzle = maxf(0.0, muzzle - delta * 16.0)
	empty_t = maxf(0.0, empty_t - delta * 4.0)
	combo_pop = maxf(0.0, combo_pop - delta * 6.0)
	jolt = maxf(0.0, jolt - delta * 5.0)
	heart_t = maxf(0.0, heart_t - delta)
	banner_t = maxf(0.0, banner_t - delta)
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
	return Vector2(WALL + p.x, top + p.y - rules.cam)


func _at_px(p: Vector2) -> Vector2:
	return _at(p).snapped(Vector2(PX, PX))


## 井裡最低看到哪裡（世界座標）
func _low() -> float:
	return rules.cam + H - band - top


func _draw() -> void:
	_draw_far()
	_draw_tiles()
	var bare := not started and band <= 0.0      # 電腦的標題中間要畫按鍵，跟原版一樣只留公主腳下那塊
	for i in 0 if bare else rules.coins.size():
		var c: Rules.Coin = rules.coins[i]
		if c.y > rules.cam - top - 40.0 and c.y < _low() + 40.0:
			Art.gem(self, _at(Vector2(c.x, c.y)), t, int(c.x / 7.0))
	if not bare:
		_draw_foes()
	for s in rules.shots:
		Art.shot(self, _at(Vector2(s.x, s.y)), Vector2(s.vx, s.vy).normalized(), s.big, t)
	for q in rings:
		Art.ring(self, _at(q.p), q.r, q.t / 0.26)
	if rules.phase != Rules.Phase.DEAD:
		_draw_hero()
	elif dead_t < AGAIN_AFTER:      # 原版的死法：嚇一跳往上彈再掉下去
		Art.sprite(self, Art.HERO.dying[0], _at(Vector2(rules.x, rules.feet + dead_y)), rules.face < 0)
	for b in bits:
		draw_rect(Rect2((_at(b.p) - Vector2.ONE * b.r / 2.0).snapped(Vector2(PX, PX)), Vector2.ONE * b.r), b.c)
	_draw_ceiling()
	for q in pops:
		_outlined(q.s, _at(q.p) - Vector2(0, 90.0 * q.t), q.c)


## 直接疊在畫面上的字，描一圈底色，跟原版一樣
func _outlined(s: String, at: Vector2, c: Color, px := 36) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var p := Vector2(Art.snap(clampf(at.x, TILE + w / 2.0, W - TILE - w / 2.0) - w / 2.0), Art.snap(at.y))
	draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 12, Art.C_BG)
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)


## 平台後面的東西：全速下墜的線、最深紀錄線
func _draw_far() -> void:
	var fast := clampf((rules.vy - 9.0) / 4.5, 0.0, 1.0)
	if fast > 0.0 and rules.phase == Rules.Phase.PLAY:
		for i in int(9 * fast):
			var x := Art.snap(WALL + fmod(i * 173.0 + 40.0, W - WALL * 2))
			var y := Art.snap(H - fposmod(t * 1900.0 + i * 337.0, H + 260.0))
			draw_rect(Rect2(x, y, PX, 150), Art.C_OFF)
	if old_best > 3 and runs > 1:
		var y := _at_px(Vector2(0, Rules.START_Y + old_best * float(cfg.floor_px))).y
		if y > -40.0 and y < H + 40.0:
			for i in 28:
				draw_rect(Rect2(WALL + i * TILE, y, 12, PX * 2), Art.C_GOLD)
			_outlined("最高紀錄", Vector2(0, y - 12.0), Art.C_GOLD)


func _draw_tiles() -> void:
	var a := int(floorf((rules.cam - top) / Rules.CELL)) - 1
	var b := int(_low() / Rules.CELL) + 1
	for r in range(a, b + 1):
		if not rules.rows.has(r):
			continue
		var row: Array = rules.rows[r]
		if row[0] == T.ALTAR:
			_draw_shrine(r)
		for c in row.size():
			var k: int = row[c]
			if k != T.NONE:
				Art.tile(self, theme_idx, k, _at_px(Vector2(c * Rules.CELL, r * Rules.CELL)), t, c == 0 or row[c - 1] != k, c == 13 or row[c + 1] != k, r * 5 + c, rules.weak.has(r * 100 + c))
	# 兩側的牆；畫面比較寬的時候外面補滿磚
	var r0 := int(floorf((rules.cam - top) / TILE)) - 2
	var out := ceili(side / TILE) + 2 if side > 0.0 else 0
	for r in range(r0, r0 + int((H - band) / TILE) + 6):
		var y := _at_px(Vector2(0, r * TILE)).y
		var v := posmod(r, 2)
		Art.atlas(self, theme_idx, Vector2i(12, v), Vector2(0, y))
		Art.atlas(self, theme_idx, Vector2i(13, v), Vector2(W - TILE, y))
		for i in out:
			Art.atlas(self, theme_idx, Vector2i(14, 0), Vector2(-TILE * (i + 1), y))
			Art.atlas(self, theme_idx, Vector2i(14, 0), Vector2(W + TILE * i, y))


## 祭壇後面的牆：原版圖集裡的旗幟和火把
func _draw_shrine(r: int) -> void:
	var foot := _at_px(Vector2(0, r * Rules.CELL)).y
	for c in [3, 8, 20, 25]:
		for i in 6:
			Art.atlas(self, theme_idx, Vector2i(i % 2, 8 + i / 2), Vector2((c + i % 2) * TILE, foot + TILE * (i / 2 - 7)))
	for c in [6, 23]:
		for j in 3:
			Art.atlas(self, theme_idx, Vector2i(13 + int(t / 0.16) % 3, 8 + j), Vector2(c * TILE, foot + TILE * (j - 5)))


func _draw_foes() -> void:
	for f: Rules.Foe in rules.foes:
		if f.y < rules.cam - top - 60.0 or f.y > _low() + 60.0:
			continue
		var look := Vector2(rules.x - f.x, rules.feet - f.y).normalized()
		Art.foe(self, f.kind, _at(Vector2(f.x, f.y)), t + f.ox * 0.01, f.dir, rules.tick - f.hit_t < 4, look)
	for q in falls:
		Art.sprite(self, Art.white(Art.DEAD[q.kind]) if q.t < 0.05 else Art.DEAD[q.kind], _at(q.p) + Vector2(0, 18))


func _hero_name() -> String:
	if rules.safe > int(cfg.safe_ticks) - 14:
		return "dying"
	if not rules.grounded:
		return "bounce" if rules.vy < -3.0 else "fall"
	if absf(rules.vx) > 0.8:
		return "run"
	return "land" if squash > 0.35 else "idle"


func _draw_hero() -> void:
	var name := _hero_name()
	var f := 0 if name == "dying" else int(t * float(Art.HERO_FPS[name]))
	var tex: Texture2D = Art.HERO[name][f % Art.HERO[name].size()]
	var p := _at(Vector2(rules.x, rules.feet))
	var flip := rules.face < 0
	var tr := rules.tier()
	if tr > 0:                  # 連擊越高殘影越長，跟原版發光一樣
		for i in range(mini(trail.size() - 1, 2 + tr * 2), 1, -2):
			Art.sprite(self, tex, _at(trail[i]), flip, [Art.C_GOLD, Art.C_GOLD, Art.C_MOB, Art.C_HURT][mini(i / 2 - 1, 3)])
	var gun: Array = Art.PARASOL_OFF if rules.ammo <= 0 and not rules.grounded else Art.PARASOL
	if rules.grounded:          # 站著的時候收起來拿在手上
		Art.sprite(self, gun[0], p + Vector2(rules.face * 27, 0))
	else:
		Art.sprite(self, gun[2 if open > 0.45 else (1 if open > 0.05 else 0)], p + Vector2(0, 33), flip)
	# 受傷後一閃一閃
	if rules.safe <= 0 or name == "dying" or (rules.tick / 4) % 2 == 0:
		Art.sprite(self, tex, p, flip, Art.C_GOLD if tr > 0 and rules.tick / 3 % 2 == 0 else Color.WHITE)
	if muzzle > 0.0:
		Art.sprite(self, Art.FLASH[0 if muzzle > 0.5 else 1], p + Vector2(0, 54))
	if not started:
		return
	# 彈藥就在公主頭上，眼睛不用離開她
	var x := sin(t * 70.0) * 5.0 * empty_t
	var low := rules.ammo <= 2
	var off := rules.ammo == 0 and int(t * 10.0) % 2 == 0
	Art.pips(self, p + Vector2(x, -84), rules.max_ammo, rules.max_ammo if off else rules.ammo, 9.0 if rules.max_ammo <= 10 else 6.0, 12, Art.C_HURT if off else (Art.C_MOB if low else Art.C_GOLD))
	if rules.combo >= 2:
		_outlined(str(rules.combo), p + Vector2(0, -96.0 - Art.snap(combo_pop * 9.0)), Art.C_TEXT if tr == 0 else Art.C_GOLD, 36 if tr < 2 else 72)
	if rules.graze > 0:
		draw_rect(Rect2((p + Vector2(-36, 9)).snapped(Vector2(PX, PX)), Vector2(72, 6)), Art.C_OFF)
		draw_rect(Rect2((p + Vector2(-36, 9)).snapped(Vector2(PX, PX)), Vector2(Art.snap(72.0 * rules.graze / float(cfg.graze_ticks)), 6)), Art.C_GEM)


## 天花板：原版的磚帶和尖刺，上面補滿磚。快被刺到時尖刺會抖、會閃
func _draw_ceiling() -> void:
	var y := rules.ceil_y - jolt * 8.0
	var fear := clampf(1.0 - _near() / 230.0, 0.0, 1.0) if started and rules.phase == Rules.Phase.PLAY else 0.0
	var cy := Art.snap(top + y - rules.cam + TEETH_LOW + sin(t * 50.0) * fear * 5.0)
	cy = maxf(cy, REST_Y if rules.relics.is_empty() else REST_Y + 36.0)       # 退到最上面就停在那裡，跟原版一樣畫面頂永遠有一條天花板，血和樓層疊在磚上才看得清楚
	var c0 := -ceili(side / TILE) - 2
	var hot := fear > 0.35 and int(t * 10.0) % 2 == 0
	for c in range(c0, 30 - c0):
		for r in range(1, ceili((cy + 60.0) / TILE) + 1):
			Art.atlas(self, theme_idx, Vector2i(14, 0), Vector2(c * TILE, cy - TILE * r))
		draw_texture_rect_region(Art.ATLAS[theme_idx], Rect2(c * TILE, cy, TILE, TILE), Rect2(14 * 8, 8, 8, 8), Art.C_GOLD if hot else Color.WHITE)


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
