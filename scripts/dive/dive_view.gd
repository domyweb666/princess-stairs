extends Node2D
## 吃塔怪的世界、操作和打擊感。規則在 dive_rules.gd，貼在螢幕上的東西（血、選單、結算）在 dive_ui.gd，怪獸的畫法在 dive_face.gd。
## 畫法照 STYLE_GUIDE.md。手機：左下角左右移動，右半邊跳和開槍。電腦：方向鍵加空白鍵。

const Rules := preload("res://scripts/dive/dive_rules.gd")
const Data := Rules.Data
const Art := preload("res://scripts/dive/dive_art.gd")
const Bot := preload("res://scripts/dive/dive_bot.gd")
const Ui := preload("res://scripts/dive/dive_ui.gd")
const Save := preload("res://scripts/dive/dive_save.gd")
const Sound := preload("res://scripts/dive/dive_sound.gd")
const Face := preload("res://scripts/dive/dive_face.gd")
const T := Rules.T
const F := Rules.F
const Phase := Rules.Phase
const FONT := preload("res://assets/fonts/Cubic_11.ttf")

const W := 720.0
const WALL := 24.0
const PX := 3.0
const TILE := 24.0
const TICK := 1.0 / 60.0
const STRIP := 72.0             # 最上面放血和樓層的磚帶
const NEED := 1180.0            # 至少要看到這麼高的井，不夠就整個畫面一起縮小
const FIRE_X := 0.54            # 手指在這條線右邊＝跳和開槍
const FIRE_KEYS := [KEY_SPACE, KEY_DOWN, KEY_S, KEY_UP, KEY_W, KEY_Z, KEY_X, KEY_J, KEY_K, KEY_ENTER]
const BG_SPEED := [0.35, 0.3, 0.28]
const BG_H := 512.0 * PX

enum Screen { TITLE, RUN, WARDROBE, BOOK, SETTINGS, OVER }

var rules: Rules
var font: FontFile
var ui: Ui
var save: Save
var sound: Sound
var screen: int = Screen.TITLE
var back_to: int = Screen.TITLE
var paused := false
var H := 1280.0
var side := 0.0
var top := STRIP
var band := 0.0
var z := 1.0
var acc := 0.0
var t := 0.0
var area_now := -1
var scroll := 0.0               # 背景往上捲多少；首領戰時自己一直捲
var js: JavaScriptObject = null
var _away_cb: JavaScriptObject = null   # 要留著，不然會被回收

# 操作
var steer := {}
var firing := {}
var tapped := false
var touch := false

# 打擊感
var freeze := 0.0
var trauma := 0.0
var kick := 0.0
var open := 0.0
var squash := 0.0
var muzzle := 0.0
var empty_t := 0.0
var combo_pop := 0.0
var heart_t := 0.0
var gem_t := 0.0
var bits: Array = []
var pops: Array = []
var rings: Array = []
var puffs: Array = []
var falls: Array = []
var banner_low := false
var trail: Array = []
const TRAIL := [Color("3b5dc9"), Color("29366f"), Color("29366f")]     # 藍色的影子：紅的留給不能踩的東西
const OUTSIDE := Color(0.45, 0.45, 0.5)  # 寬螢幕兩側的牆壓暗
var beams: Array = []
var zaps: Array = []
var flash_t := 0.0              # 怪獸或首領被打到，整張臉白一下
var flash_at := -9.0
var beat := 0.0
var step_t := 0.0
var bubble_t := 0.0
var quiet := 0.0                # 剛進側洞、剛過關時音樂轉小
# 速度感
var wind := 0.0                 # 速度線往上跑了多遠
var red_t := 0.0                # 受傷，整個畫面的邊閃紅幾秒
var haste := 0.0                # 0 慢 到 1 流星那麼快，畫面和風聲都看它
var told := 0                   # 這一局教過幾次「別煞車」
var close_at := -99             # 上次驚險是第幾拍
var shut_t := 0.0               # 牠咬空，嘴合上還有幾秒
var shout := {}                 # 頭上的大字，一次只有一句：受傷 > 驚險 > 流星 > 升檔
var glow_t := 0.0               # 驚險、變流星那一下，兩邊牆亮幾秒
var glow_c := Color.WHITE
const LINES := [Color("333c57"), Color("94b0c2"), Color("41a6f6"), Color("ffcd75")]     # 速度線的顏色，一檔一種

var dead_t := 0.0
var dead_y := 0.0
var dead_vy := 0.0
var card_t := 0.0
var cursor := 1
var picked := -1
var picked_t := 0.0
var pay_t := 9.0
var pay := {}
var banner := ["", ""]
var banner_t := 0.0
const READY := 1.05
var ready_t := 0.0
var over := {}                  # 結算要顯示的東西
var win_t := 0.0

# 桌面版自動試玩和截圖用：--auto=一般 --style=air --seed=3 --shots=資料夾 --every=6 --from=0 --max=600 --touch=1
var auto := {}
var bot: Bot = null
var frame := 0


func _ready() -> void:
	Art.setup()
	font = FONT.duplicate()
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.hinting = TextServer.HINTING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			auto[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	if OS.has_feature("web"):       # 專案開了滑鼠模擬觸控，Godot 會一直說有觸控，要問瀏覽器
		js = JavaScriptBridge.get_interface("diveHost")
		touch = js != null and bool(js.touch)
		if js != null:
			_away_cb = JavaScriptBridge.create_callback(func(_a): _away())
			js.away = _away_cb
	else:
		touch = OS.has_feature("mobile")
	touch = touch or auto.has("touch")
	save = Save.new(js)
	save.read_only = auto.has("shots")
	save.load_file()
	sound = Sound.new()
	add_child(sound)
	sound.setup(save)
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	ui = Ui.new()
	ui.view = self
	ui.font = font
	layer.add_child(ui)
	get_tree().auto_accept_quit = true
	_layout()
	new_run(false)


## 開新的一局。go 直接開始，不經過標題
func new_run(go := true) -> void:
	var o := {"first": save.best < 8, "outfit": save.worn, "hard": save.hard if save.wins > 0 else 0, "guns": save.guns(), "relics": save.relics()}
	if auto.has("all"):
		o.guns = Data.GUNS.keys()
		o.relics = Data.RELICS.keys()
	if auto.has("outfit"):
		o.outfit = auto.outfit
	if auto.has("first"):
		o.first = auto.first == "1"
	rules = Rules.new(int(auto.get("seed", randi() & 0x7fffffff)), o)
	if auto.has("gun"):
		rules.gun = auto.gun
	if auto.has("stage"):
		_jump_to(int(auto.stage), auto.get("boss", "") == "1")
	elif js != null and bool(js.debug) and int(js.start) > 0:      # 網頁測試用：?debug&start=9 從第 9 關開始
		_jump_to(int(js.start) - 1, false)
	Art.skin = ["", "1", "2"][rules.area()]
	screen = Screen.RUN if go else Screen.TITLE
	paused = false
	acc = 0.0
	freeze = 0.0
	trauma = 0.0
	dead_t = 0.0
	win_t = 0.0
	card_t = 0.0
	picked = -1
	pay_t = 9.0
	banner_t = 0.0
	ready_t = 0.0
	heart_t = 0.0
	quiet = 0.0
	scroll = 0.0
	area_now = rules.area()
	Art.skin = ["", "1", "2"][area_now]
	haste = 0.0
	told = 0
	glow_t = 0.0
	shut_t = 0.0
	red_t = 0.0
	shout = {}
	close_at = -99
	steer.clear()
	firing.clear()
	for a in [bits, pops, rings, puffs, falls, trail, beams, zaps]:
		a.clear()
	if auto.has("cards"):           # 檢查四張卡
		rules.cards = [Data.R.RICO, Data.R.CANDLE, Data.R.FORK, Data.R.CASING].slice(0, int(auto.cards))
		rules.phase = Phase.CARDS
	if auto.has("auto"):
		screen = Screen.RUN
		bot = Bot.new(rules, auto.auto, auto.get("style", "air"), 7)
	sound.music("title" if screen == Screen.TITLE else "area%d" % rules.area())


## 檢查畫面用：直接跳到某一關或某區的首領
func _jump_to(n: int, to_boss: bool) -> void:
	rules.stage = n
	rules.opts.first = false
	rules._plan_stage()
	rules.stage_y = rules.feet
	rules.rows.clear()
	rules.foes.clear()
	rules.coins.clear()
	rules.alcoves.clear()
	rules.next_row = int(Rules.START_Y / Rules.CELL)
	rules._add(Rules.Levels.START, false)
	rules._grow()
	if to_boss:
		rules.grounded = false
		rules.boss_wait = true
		rules.start_boss()
		if auto.has("weak"):
			rules.boss.hp = 4.0


func _layout() -> void:
	var win := Vector2(get_window().size)
	var h := W * win.y / maxf(win.x, 1.0)
	var inset := 0.0
	if OS.has_feature("mobile"):
		inset = DisplayServer.get_display_safe_area().position.y * W / maxf(win.x, 1.0)
	var low := clampf(h - STRIP - inset - NEED, 204.0, 300.0) if touch else 0.0
	z = minf(1.0, (h - STRIP - inset - low) / NEED)
	var want := Vector2i(roundi(W / z), 1280)
	if get_window().content_scale_size != want:
		get_window().content_scale_size = want
	var size := get_viewport_rect().size
	H = size.y
	side = Art.snap((size.x - W) / 2.0)
	top = Art.snap((STRIP + inset) / z)
	band = Art.snap(low / z)
	ui.layout(H, top - STRIP)
	ui.position.x = side


func _process(delta: float) -> void:
	_layout()
	if sideways() and playing() and rules.phase == Phase.PLAY:
		set_paused(true)
	delta = TICK if auto.has("shots") else minf(delta, 0.1)
	t += delta
	ui.t += delta
	sound.tick(delta)
	if not paused:
		_decay(delta)
		if freeze > 0.0:
			freeze -= delta
		elif ready_t > 0.0:         # 從暫停回來，數三下再動
			var was := ceili(ready_t / READY * 3.0)
			ready_t -= delta
			if ceili(ready_t / READY * 3.0) != was:
				sound.play("tick")
		else:
			_advance(delta)
	var s := trauma * trauma * 26.0 * float(save.shake)
	position = Vector2(side + Art.snap(randf_range(-s, s)), Art.snap(randf_range(-s, s) - kick * float(save.shake)))
	queue_redraw()
	ui.queue_redraw()
	if auto.has("shots"):
		_capture()
	if js != null and bool(js.debug):
		_tell_host()


## 手機橫著拿：停下來請玩家轉正
func sideways() -> bool:
	var win := get_window().size
	return touch and win.x > win.y


func playing() -> bool:
	return screen == Screen.RUN and not paused


func _advance(delta: float) -> void:
	if screen == Screen.TITLE:
		_animate(delta)
		return
	if screen != Screen.RUN:
		return
	_animate(delta)
	match rules.phase:
		Phase.CARDS:
			card_t += delta
			if bot != null and card_t > 1.0 and picked < 0:
				choose(frame % rules.cards.size())
			if picked >= 0:
				picked_t += delta
				if picked_t > 0.16:
					rules.choose(picked)
					picked = -1
					card_t = 0.0
					_effects()
		Phase.DEAD:
			dead_t += delta
			dead_vy = minf(dead_vy + 1900.0 * delta, 950.0)
			dead_y += dead_vy * delta
			if dead_t > 0.7:
				_finish()
		Phase.WIN:
			win_t += delta
			if win_t > 7.0:
				_finish()
		_:
			acc += delta
			while acc >= TICK * 0.999 and rules.phase == Phase.PLAY and freeze <= 0.0:
				acc -= TICK
				if bot != null:
					var a := bot.act()
					rules.step(a[0], a[1])
				else:
					rules.step(_dir(), _fire())
				tapped = false
				_effects()
	if rules.boss != null:
		scroll += 1150.0 * delta          # 首領戰也是一路往下掉，牆要飛得跟平常一樣快


## 玩到一半按重來或回標題：撿到的寶石和紀錄照算
func give_up() -> void:
	if screen == Screen.RUN and rules.phase != Phase.DEAD and rules.tick > 120 and bot == null:
		save.bank(rules, false)


## 一局結束，算解鎖、存檔、換到結算頁
func _finish() -> void:
	if screen == Screen.OVER:
		return
	var win := rules.phase == Phase.WIN
	over = save.bank(rules, win)
	over.win = win
	screen = Screen.OVER
	ui.open_page()
	sound.music("")
	if not over["new"].is_empty():
		sound.play("unlock")
	if bot != null and auto.has("loop"):
		new_run()


# ---------- 操作 ----------

func _dir() -> int:
	var left := Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	var right := Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	if left != right:
		return -1 if left else 1
	return 0 if steer.is_empty() else steer.values()[-1].dir


func _fire() -> bool:
	return tapped or not firing.is_empty() or FIRE_KEYS.any(func(k): return Input.is_key_pressed(k))


## 手指的座標換成 720 寬的螢幕，跟畫面縮多小無關。左撇子模式左右對調
func _screen_x(p: Vector2) -> float:
	var sx := p.x * z
	return W - sx if save.lefty else sx


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_down(event.index, event.position)
		else:
			steer.erase(event.index)
			firing.erase(event.index)
			ui.release()
	elif event is InputEventScreenDrag:
		_drag(event.index, _screen_x(event.position))
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(event.keycode)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_away()


## 切到別的畫面：放開所有按鍵、暫停、先存檔
func _away() -> void:
	steer.clear()
	firing.clear()
	if screen == Screen.RUN and rules != null and rules.phase in [Phase.PLAY, Phase.CARDS] and bot == null:
		save.keep(rules)
		if rules.phase == Phase.PLAY:
			set_paused(true)


func set_paused(on: bool) -> void:
	if screen != Screen.RUN or rules.phase in [Phase.DEAD, Phase.WIN]:
		return
	if not on and paused:
		ready_t = READY
	paused = on
	steer.clear()
	firing.clear()
	sound.hush(on)
	ui.open_page()


func _down(i: int, p: Vector2) -> void:
	if js != null and not touch:
		touch = bool(js.touch)
	var q := p - Vector2(side, 0)
	if ui.press(q):
		return
	if paused or screen in [Screen.WARDROBE, Screen.BOOK, Screen.SETTINGS, Screen.OVER]:
		return
	if rules.phase == Phase.CARDS:
		for c in rules.cards.size():
			if ui.card(c).grow(6).has_point(q):
				choose(c)
		return
	if rules.phase == Phase.WIN:
		win_t = maxf(win_t, 7.0) if win_t > 2.5 else win_t
		return
	if screen == Screen.TITLE:
		begin()
	_hold(i, _screen_x(p))


## 從標題開始玩
func begin() -> void:
	screen = Screen.RUN
	sound.music("area0")
	t = 0.0


func _hold(i: int, px: float) -> void:
	if px > W * FIRE_X:
		firing[i] = true
		tapped = true
	else:
		steer[i] = {"dir": (-1 if px < W * FIRE_X * 0.5 else 1) * (-1 if save.lefty else 1), "far": px}


## 往回滑一小段就換邊，拇指不用抬起來，也不用滑回分界那條線
func _drag(i: int, px: float) -> void:
	if not steer.has(i):
		return
	var s: Dictionary = steer[i]
	var d: int = s.dir * (-1 if save.lefty else 1)
	if (px - s.far) * d > 0.0:
		s.far = px
	elif absf(px - s.far) > 34.0:
		s.dir = -s.dir
		s.far = px


func _key(code: int) -> void:
	var way := -1 if code in [KEY_LEFT, KEY_A] else (1 if code in [KEY_RIGHT, KEY_D] else 0)
	if code in [KEY_ESCAPE, KEY_P]:
		if screen == Screen.RUN:
			set_paused(not paused)
		elif screen in [Screen.WARDROBE, Screen.BOOK, Screen.SETTINGS]:
			ui.act("back")
		return
	if ui.key(code, way):
		return
	if paused:
		return
	if rules.phase == Phase.CARDS and screen == Screen.RUN:
		if way != 0:
			cursor = clampi(cursor + way, 0, rules.cards.size() - 1)
			sound.play("tick")
		elif code in [KEY_1, KEY_2, KEY_3, KEY_4]:
			choose(code - KEY_1)
		elif code in FIRE_KEYS:
			choose(cursor)
	elif rules.phase == Phase.WIN:
		if win_t > 2.5:
			win_t = 7.0
	elif screen == Screen.TITLE:
		if way != 0 or code in FIRE_KEYS:
			begin()
			tapped = code in FIRE_KEYS
	elif code in FIRE_KEYS:
		tapped = true


func choose(i: int) -> void:
	if card_t < 0.3 or picked >= 0 or i < 0 or i >= rules.cards.size():
		return
	picked = i
	picked_t = 0.0
	shake(0.3)
	sound.play("pick")


# ---------- 特效 ----------

func _stop(s: float) -> void:
	freeze = maxf(freeze, s)


## 會打斷下墜的停頓全部集中在 Data.STOP，一項一項都很短
func _halt(id: String) -> void:
	_stop(float(Data.STOP[id]))


## 整張臉白一下。連射的時候一秒最多兩下，不要一直閃
func _flash(long: float, strong := false) -> void:
	if t - flash_at < 0.5 and not strong:
		return
	flash_t = long
	flash_at = t


func shake(v: float) -> void:
	trauma = minf(1.0, maxf(trauma, v))


func _effects() -> void:
	for e in rules.events:
		var p := Vector2(e.get("x", 0.0), e.get("y", 0.0))
		match e.id:
			"shot":
				open = 1.0
				muzzle = 1.0
				var strong: bool = e.gun in ["scatter", "laser", "bomb"]
				kick = (12.0 if strong else 6.0) + e.tier * 2.0
				shake((0.42 if strong else 0.2) + e.tier * 0.03)
				if e.gun != "flame":
					for i in 2:
						_bit(p + Vector2(0, -8), Vector2(randf_range(-260, 260), randf_range(-420, -160)), Art.C_GOLD, 2, 0.4)
				sound.play("shot_" + e.gun, e.tier)
				if e.last:
					sound.play("last")
			"beam":
				beams.append({"x": e.x, "y": e.y, "low": e.low, "w": e.w, "t": 0.0})
			"empty":
				empty_t = 1.0
				sound.play("empty")
			"jump":
				squash = -1.0
				_dust(p, 4)
				sound.play("jump")
			"airstep":
				squash = -1.0
				open = 1.0
				_burst(p, Art.C_GEM, 8, 320)
				sound.play("airstep")
			"land":
				if e.v > 6.0:
					squash = 1.0
					shake(0.12 + e.v * 0.014)
					_dust(p, 8)
				sound.play("land")
			"spring":
				squash = -1.0
				_burst(p, Art.C_GOLD, 10, 420)
				sound.play("spring")
			"pound":
				squash = 1.0
				shake(0.4)
				kick = -9.0
				_halt("pound")
				_dust(p, 6)
				sound.play("pound")
			"close":            # 牙齒咬空：全畫面亮一下，衝出去
				_light(0.34, Art.C_TEXT)
				shut_t = 0.3
				close_at = rules.tick
				rings.append({"p": p + Vector2(0, -30), "r": 210.0, "t": 0.0})
				_burst(p + Vector2(0, -50), Art.C_GEM, 22, 820, 3)
				call_out("驚險！", Art.C_GEM, 3, 0.45)
				shake(0.75)
				_halt("close")
				sound.play("close")
				_combo(e, p + Vector2(0, -40))
			"rush":
				_light(0.6, Art.C_GOLD)
				rings.append({"p": p, "r": 330.0, "t": 0.0})
				rings.append({"p": p, "r": 190.0, "t": -0.06})
				_burst(p, Art.C_GOLD, 34, 1000, 3)
				call_out("流星！", Art.C_GOLD, 2, 0.6)
				shake(1.0)
				_halt("rush")
				sound.play("rush")
			"rush_over":
				sound.play("rush_over")
			"crash":
				_light(0.25, Art.C_MOB)
				_burst(p, Art.C_GOLD, 26, 900, 3)
				_dust(p, 14)
				squash = 1.0
				shake(1.0)
				_halt("crash")
				sound.play("blast")
			"graze":
				pop("輕點！", p + Vector2(0, -110), Art.C_GEM)
				_burst(p, Art.C_GEM, 8, 320)
				sound.play("graze")
			"hit":
				_burst(p, Art.C_TEXT, 6, 340)
				shake(0.24)
				sound.play("hit")
			"clang":
				_burst(p, Art.C_DIM, 6, 420)
				sound.play("clang")
			"spark":
				_burst(p, Art.C_GOLD, 4, 260, 1)
			"crack":
				_burst(p, Art.C_MOB, 6, 260)
				sound.play("hit")
			"loosen":
				_dust(p, 6)
				sound.play("loosen")
			"break":
				_debris(e.kind, p)
			"kill":
				_killed(e, p)
			"poof":
				_burst(p, Art.C_DIM, 8, 380)
			"streak":
				_combo(e, p + Vector2(0, -30))
			"blast":
				rings.append({"p": p, "r": e.r, "t": 0.0})
				_burst(p, Art.C_GOLD, 20, 760, 3)
				_burst(p, Art.C_MOB, 10, 520, 3)
				shake(0.62)
				_halt("blast")
				sound.play("blast")
			"zap":
				zaps.append({"a": p, "b": Vector2(e.tx, e.ty), "t": 0.0})
				sound.play("zap")
			"nova":
				rings.append({"p": p, "r": 200.0, "t": 0.0})
				sound.play("blast")
			"coin":
				gem_t = 1.0
				sound.play("coin")
			"catch":
				_burst(p + Vector2(0, -50), Art.C_GOLD, 4, 240)
				sound.play("graze")
			"heal":
				if not rules.events.any(func(q): return q.id == "pay"):
					pop("+%d 血" % e.n, p + Vector2(0, -110), Art.C_GOLD)
				_burst(p + Vector2(0, -24), Art.C_HURT, 14, 420)
				heart_t = 0.0
				sound.play("heal")
			"full":
				pop("血滿了，換寶石", p + Vector2(0, -110), Art.C_GEM)
				sound.play("coin")
			"more_ammo":
				pop("子彈上限 +%d" % e.n, p + Vector2(0, 90), Art.C_GOLD)
				sound.play("heal")
			"pay":
				if e.tier > 0 or rules.beast.y <= rules.cam + 30.0:
					pay_t = 0.0         # 牙齒在畫面上就寫在牠臉上，不擋她和下面
					pay = e
				if e.tier > 0:
					rings.append({"p": p, "r": 90.0 + e.tier * 50.0, "t": 0.0})
					shake(0.25 + e.tier * 0.1)
					_halt("pay")
				for i in mini(e.gems, 24):
					_bit(p + Vector2(0, -20), Vector2(randf_range(-420, 420), randf_range(-760, -200)), Art.C_GEM, 2, 0.7)
				sound.play("pay", e.tier)
			"hurt":
				shake(0.95)
				heart_t = 1.2
				_burst(p + Vector2(0, -24), Art.C_HURT, 24, 640)
				pops.clear()
				if rules.hp > 0:
					call_out("最後一格血！" if rules.hp == 1 else ("被咬了！" if e.cause == Rules.Cause.BITE else "-1 血"), Art.C_TEXT, 5 if e.cause == Rules.Cause.BITE else 4, 0.5)
				red_t = 0.34 if e.cause == Rules.Cause.BITE else 0.16
				if e.cause == Rules.Cause.BITE:
					_bite_bits()
					sound.play("bite")
				_halt("bite" if e.cause == Rules.Cause.BITE else "hurt")
				sound.play("hurt")
			"dead":
				dead_y = 0.0
				dead_vy = -400.0
				steer.clear()
				firing.clear()
				_stop(0.32)
				sound.play("dead")
				sound.music("")
			"cards":
				card_t = 0.0
				cursor = mini(1, rules.cards.size() - 1)
				steer.clear()
				firing.clear()
				sound.play("cards")
			"chosen":
				_burst(p + Vector2(0, -30), Art.C_GOLD, 16, 480)
			"gate":
				shake(0.6)
				_halt("gate")
				for i in 10:
					_bit(Vector2(randf() * Rules.WIDTH, e.y + 40.0), Vector2(randf_range(-160, 160), randf_range(-80, 240)), Art.C_DIM, 2, 0.6)
				_say("第 %s 關 過了" % rules.stage_name(), "")
				sound.play("gate")
				sound.hush(true, 0.5)
			"bang":
				if rules.beast.t > 40:
					shake(0.3)
				for i in 5:
					_bit(Vector2(randf() * Rules.WIDTH, e.y + 40.0), Vector2(randf_range(-60, 60), 60.0), Art.C_DIM, 1, 0.5)
				sound.play("bang")
			"hatch":
				sound.play("loosen")
			"stage":
				if e.new_area:
					_say(Data.AREAS[e.area], "第 %s 關" % e.name)
				else:
					_say("第 %s 關" % e.name, Data.ROUTES[rules.route].name)
				if area_now != e.area:
					area_now = e.area
					Art.skin = ["", "1", "2"][area_now]
				sound.music("area%d" % e.area)
				sound.hush(false)
				sound.play("stage")
			"wake":
				_say("牠醒了！", "") if rules.opts.first else null
				shake(0.7)
				_bite_bits()
				sound.play("roar")
			"back":
				shake(0.6)
				_bite_bits()
				sound.play("roar")
			"tell":
				if e.move == "lunge" and save.runs < 3 and told < 2:
					told += 1
					_say("牠要衝了！", "")
					banner_low = true
					banner_t = 0.75
				sound.play("tell_" + e.move)
			"lunge":
				shake(0.7)
				_bite_bits()
				sound.play("lunge")
			"lick":
				shake(0.4)
				sound.play("lick")
			"spit":
				shake(0.4)
				sound.play("spit")
			"inhale":
				sound.play("inhale")
			"eat":
				_burst(p + Vector2(0, 10), Art.C_MOB, 7, 300)
				sound.play("eat")
			"chili":
				_burst(p + Vector2(0, 10), Art.C_HURT, 16, 520)
				pop("嗆到了！", p + Vector2(0, 90), Art.C_GOLD)
				sound.play("swallow")
			"swallow":
				pop("吞下炸彈！", Vector2(Rules.WIDTH / 2.0, p.y + 110.0), Art.C_GOLD)
				_burst(p, Art.C_GOLD, 30, 800, 3)
				_flash(0.12)
				shake(0.9)
				_halt("swallow")
				sound.play("swallow")
			"dodge":
				if rules.boss == null and rules.tick - close_at > 40 and not rules.beast.grazing:
					pop("閃過！", p + Vector2(0, 96), Art.C_GEM)
				sound.play("dodge")
			"poke":
				_burst(p, Art.C_TEXT, 5, 300)
				_flash(0.05)
				sound.play("hit")
			"rubble":
				_burst(p, Art.C_DIM, 8, 360)
				sound.play("break")
			"cannon":
				_burst(p, Art.C_GOLD, 5, 260)
				sound.play("cannon")
			"cuckoo":
				sound.play("cuckoo")
			"ember", "smoke":
				_dust(p, 6)
				sound.play("ember")
			"pillar":
				shake(0.5)
				sound.play("pillar")
			"lit":
				pop("點燃！", p + Vector2(0, -80), Art.C_GOLD)
				sound.play("lit")
			"balloon":
				squash = -1.0
				_burst(p, Art.C_ITEM, 10, 420)
				sound.play("balloon")
			"bubble":
				bubble_t = 0.25
				sound.play("bubble" if e.on else "unbubble")
				sound.hush(e.on, 0.35)
			"take":
				_burst(p + Vector2(0, -50), Art.C_GOLD, 14, 420)
				shake(0.2)
				var it: Dictionary = e.item
				if it.kind == "gun":
					_say(Data.GUNS[it.gun].name, "，".join(Data.GUNS[it.gun].say), true)
				elif it.kind == "relic":
					_say(Data.RELICS[it.relic].name, "".join(Data.RELICS[it.relic].say), true)
				sound.play("take")
			"deny":
				pop("寶石不夠", p + Vector2(0, -170), Art.C_MOB)
				sound.play("deny")
			"flow":
				var fl: Array = Data.FLOWS[e.path][e.lv - 1]
				_say(fl[0], "%s %d 件：%s" % [e.path, Data.FLOW_AT[e.lv - 1], fl[1]])
				sound.play("tier", e.lv)
			"shield":
				pop("護身符擋住了", p + Vector2(0, -130), Art.C_GOLD)
				sound.play("clang")
			"piggy":
				pop("撲滿 +%d" % e.n, p + Vector2(0, -130), Art.C_GEM)
			"boss_soon":
				_say("牠跳下去了！", "")
				sound.music("")
				sound.hush(false)
				sound.play("dive")
			"boss":
				_say(Rules.Boss.NAMES[rules.boss.area], "")
				shake(0.8)
				sound.music("boss")
			"roar":
				shake(0.8)
				sound.play("roar")
			"boss_tell":
				sound.play("tell_lunge")
			"boss_open":
				shake(0.35)
				sound.play("mouth")
			"boss_hit":
				_flash(0.04)
				_burst(p, Art.C_HURT, 5, 420)
				shake(0.22)
				_stop(0.014)
				sound.play("hit")
			"boss_fling":
				squash = -1.0
				_burst(p, Art.C_GEM, 8, 420)
				shake(0.3)
				sound.play("spring")
			"claw_tell":
				sound.play("tell_tongue")
			"claw":
				shake(0.7)
				_stop(0.03)
				sound.play("lunge")
			"orb_tell":
				sound.play("loosen")
			"boss_stomp":
				squash = -1.0
				_dust(p, 8)
				shake(0.3)
				_stop(0.035)
				sound.play("stomp", rules.combo)
			"eye":
				_flash(0.09, true)
				_burst(p, Art.C_GOLD, 20, 700, 3)
				pop("戳到眼睛！", Vector2(Rules.WIDTH / 2.0, rules.boss.y + 180.0), Art.C_GOLD)      # 寫在牠下巴，不蓋住公主和連擊數
				shake(0.6)
				_stop(0.09)
				sound.play("eye")
			"boss_dizzy":
				pops = pops.filter(func(q): return q.s != "戳到眼睛！")
				pop("牠暈了！隨便打", Vector2(Rules.WIDTH / 2.0, rules.boss.y + 180.0), Art.C_GOLD)
				sound.play("swallow")
			"boss_boom":        # 最後一下：整個畫面炸開
				for i in 4:
					rings.append({"p": p + Vector2((i - 1.5) * 150.0, -40.0), "r": 420.0, "t": -0.05 * i})
				for i in 60:
					_bit(p + Vector2(randf_range(-300, 300), 0), Vector2(randf_range(-700, 700), randf_range(-1700, -300)), [Art.C_GOLD, Art.C_MOB, Art.C_TEXT][i % 3], 3, 0.9)
				_light(0.6, Art.C_GOLD)
				_flash(0.25, true)
				shake(1.0)
				_stop(0.16)
				sound.play("blast")
				sound.play("rush")
			"boss_dead":
				_flash(0.3)
				shake(1.0)
				_stop(0.4)
				sound.play("boss_dead")
				sound.music("")
			"win":
				win_t = 0.0
				sound.music("win")


## 大字。同時只有一句，重要的蓋掉不重要的
func call_out(s: String, c: Color, rank: int, long := 0.5) -> void:
	if not shout.is_empty() and shout.t < shout.long and shout.rank > rank:
		return
	shout = {"s": s, "c": c, "rank": rank, "t": 0.0, "long": long}


## 兩邊的牆亮一下
func _light(long: float, c: Color) -> void:
	glow_t = long
	glow_c = c


func _combo(e: Dictionary, p: Vector2) -> void:
	combo_pop = 1.0
	if e.up and e.tier < 3:
		call_out("加速！" if e.tier == 1 else "再加速！", Art.C_TEXT if e.tier == 1 else Art.C_ITEM, 1, 0.4)
		if e.tier == 2:
			rings.append({"p": Vector2(rules.x, rules.feet - 24.0), "r": 260.0, "t": 0.0})
			_light(0.2, Art.C_ITEM)
			shake(0.6)
		rings.append({"p": p, "r": 120.0 + e.tier * 30.0, "t": 0.0})
		sound.play("tier", e.tier)


func _killed(e: Dictionary, p: Vector2) -> void:
	var red: bool = e.kind in Data.RED
	var c: Color = Art.C_HURT if red else (Art.C_GOLD if e.kind in [F.LAVA, F.MINI] else [Art.C_GOLD, Art.C_GRASS, Art.C_DIM][area_now])
	_burst(p, c, 18, 680, 3)
	puffs.append({"p": p, "r": 42.0 if e.how == "stomp" or red else 33.0, "t": 0.0})
	_burst(p, Art.C_TEXT, 5, 420)
	falls.append({"p": p, "v": Vector2(randf_range(-240, 240), 520.0 if e.how in ["stomp", "shot"] else -200.0), "t": 0.0, "kind": e.kind})
	if e.how == "stomp":
		squash = -1.0
		rings.append({"p": p + Vector2(0, -14), "r": 84.0, "t": 0.0})
		shake(0.42)
		_halt("stomp")
		sound.play("stomp", e.combo)
	elif e.how == "smash":
		shake(0.5)
		sound.play("stomp", e.combo)
	else:
		shake(0.32)
		if e.tier < 2:          # 連起來以後不停，一路打下去
			_halt("kill")
		sound.play("kill", e.combo)
	_combo(e, p)


func _debris(kind: int, p: Vector2) -> void:
	var c: Array = {T.STONE: [[Art.C_GRASS, Art.C_DIM], [Art.C_DIM, Art.C_STONE], [Art.C_STONE, Art.C_MOB]][area_now], T.BRICK: [Art.C_DIM, Art.C_STONE], T.GEM_BRICK: [Art.C_DIM, Art.C_STONE], T.SPIKE: [Art.C_MOB, Art.C_HURT],
		T.SPRING: [Art.C_GOLD, Art.C_TEXT], T.FRAG: [Art.C_DIM, Art.C_GOLD], T.HATCH: [Art.C_GOLD, Art.C_MOB]}.get(kind, [Art.C_GRASS, Art.C_OFF])
	for i in 6:
		_bit(p + Vector2(randf_range(-18, 18), randf_range(-14, 14)), Vector2(randf_range(-260, 260), randf_range(-120, 420)), c[i % 2], 2 + i % 2, 0.6)
	if kind != T.SPRING:
		shake(0.26)
		sound.play("break")


## 怪獸動的時候牆上掉碎屑
func _bite_bits() -> void:
	for i in 16:
		var left := i % 2 == 0
		_bit(Vector2(randf_range(0, 60) if left else Rules.WIDTH - randf_range(0, 60), rules.beast.y + randf_range(-40, 40)), Vector2(randf_range(0, 240) * (1 if left else -1), randf_range(-100, 300)), Art.C_STONE if i % 3 else Art.C_DIM, 2 + i % 2, 0.7)


## brief：撿到東西時用，縮在上緣一條，不擋畫面
func _say(big: String, small: String, brief := false) -> void:
	banner = [big, small, brief]
	banner_low = rules.boss == null and rules.beast.y > rules.cam + 60.0
	banner_t = 0.95 if brief else 1.1


## 碎屑：n 是幾個像素格大。不透明，時間到直接消失
func _bit(p: Vector2, v: Vector2, c: Color, n: int, life: float) -> void:
	if bits.size() < 240:
		bits.append({"p": p, "v": v, "c": c, "r": n * PX, "t": 0.0, "life": life * randf_range(0.7, 1.1)})


func _burst(p: Vector2, c: Color, n: int, v: float, size := 2) -> void:
	for i in ceili(n * 0.55):       # 少一點、快點消失：掉得快，碎屑會蓋住下面的東西
		_bit(p, Vector2.from_angle(randf() * TAU) * v * randf_range(0.35, 1.0), c, size - i % 2 if size > 1 else 1, 0.28)


func _dust(p: Vector2, n: int) -> void:
	for i in n:
		_bit(p, Vector2(randf_range(-280, 280), randf_range(-130, -20)), Art.C_DIM, 1 + i % 2, 0.35)


func pop(s: String, p: Vector2, c: Color, px := 36) -> void:
	for q in pops:              # 不要兩排字疊在一起
		if q.t < 0.35 and absf(q.p.y + rules.cam - p.y) < 40.0 and absf(q.p.x - p.x) < 200.0:
			p.y -= 42.0
	pops.append({"s": s, "p": p - Vector2(0, rules.cam), "c": c, "t": 0.0, "px": px})      # 記畫面上的位置，不然掉太快來不及看


func _decay(delta: float) -> void:
	trauma = maxf(0.0, trauma - 2.6 * delta)
	kick = move_toward(kick, 0.0, 90.0 * delta)
	muzzle = maxf(0.0, muzzle - delta * 16.0)
	empty_t = maxf(0.0, empty_t - delta * 4.0)
	combo_pop = maxf(0.0, combo_pop - delta * 6.0)
	heart_t = maxf(0.0, heart_t - delta)
	gem_t = maxf(0.0, gem_t - delta * 8.0)
	flash_t = maxf(0.0, flash_t - delta)
	banner_t = maxf(0.0, banner_t - delta)
	bubble_t = maxf(0.0, bubble_t - delta)
	shut_t = maxf(0.0, shut_t - delta)
	glow_t = maxf(0.0, glow_t - delta)
	red_t = maxf(0.0, red_t - delta)
	if not shout.is_empty():
		shout.t += delta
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
	pops = pops.filter(func(q): return q.t < (0.6 if q.px == 72 else 0.8))
	for q in puffs:
		q.t += delta
	puffs = puffs.filter(func(q): return q.t < 0.13)
	for q in rings:
		q.t += delta
	rings = rings.filter(func(q): return q.t < 0.26)
	for q in beams + zaps:
		q.t += delta
	beams = beams.filter(func(q): return q.t < 0.14)
	zaps = zaps.filter(func(q): return q.t < 0.14)
	for q in falls:
		q.t += delta
		q.v.y += 1800.0 * delta
		q.p += q.v * delta
	falls = falls.filter(func(q): return q.t < 0.36)
	if screen != Screen.RUN or rules.phase != Phase.PLAY:
		return
	trail.push_front(Vector2(rules.x, rules.feet))
	if trail.size() > 12:
		trail.pop_back()
	var v := 17.0 if rules.boss != null else maxf(rules.moved, 0.0)
	if rules.frozen or rules.resting:
		v = 0.0
	haste = lerpf(haste, clampf((v - 5.0) / 15.0, 0.0, 1.0), minf(1.0, delta * 9.0))
	wind += (300.0 + v * 95.0) * delta
	sound.pace(rules.tier() if not rules.frozen and not rules.resting else 0, haste)
	var b := rules.beast
	if b.active() and not rules.frozen:
		var g := rules.gap()
		beat -= delta
		if g < 190.0 and beat <= 0.0 and rules.safe <= 0:
			beat = 0.16 + maxf(g, 0.0) / 190.0 * 0.3
			sound.play("danger")
		step_t -= delta             # 爬牆的腳步聲和碎屑
		if step_t <= 0.0 and b.stun <= 0:
			step_t = 0.3 - b.anger * 0.0012
			for i in 2:
				_bit(Vector2(randf_range(4, 40) if i == 0 else Rules.WIDTH - randf_range(4, 40), b.y - 20.0), Vector2(randf_range(-40, 40), 120.0), Art.C_STONE, 2, 0.7)
			if b.y > rules.cam - 60.0:
				sound.play("step")
	sound.danger(clampf(1.25 - rules.gap() / 340.0, 0.0, 1.0) if b.active() and not rules.frozen else 0.0)


# ---------- 畫 ----------

func at(p: Vector2) -> Vector2:
	return Vector2(WALL + p.x, top + p.y - rules.cam)


func at_px(p: Vector2) -> Vector2:
	return at(p).snapped(Vector2(PX, PX))


## 井裡最低看到哪裡（世界座標）
func low() -> float:
	return rules.cam + H - band - top


func _draw() -> void:
	if screen in [Screen.WARDROBE, Screen.BOOK, Screen.SETTINGS, Screen.OVER]:
		return
	_draw_back()
	_draw_rooms()
	_draw_tiles()
	_draw_rest()
	for c: Rules.Coin in rules.coins if screen != Screen.TITLE else []:
		if c.y > rules.cam - 40.0 and c.y < low() + 40.0:
			Art.gem(self, at(Vector2(c.x, c.y)), t, int(c.x / 7.0))
	Face.tells_behind(self)
	if rules.boss != null:
		Face.boss(self)
	if screen != Screen.TITLE:
		_draw_foes()
	_draw_shots()
	for q in puffs:
		Art.puff(self, at(q.p), q.r, q.t / 0.13)
	for q in rings:
		if q.t >= 0.0:
			Art.ring(self, at(q.p), q.r, q.t / 0.26)
	if rules.phase == Phase.WIN:
		pass
	elif rules.phase != Phase.DEAD:
		_draw_hero()
	elif dead_t < 1.2:
		_draw_player("dying_0", at(Vector2(rules.x, rules.feet + dead_y)), rules.face < 0)
	if rules.boss == null:
		Face.chase(self)
		if rules.beast.mode == rules.beast.Mode.BITE and rules.phase == Phase.PLAY:      # 被咬的時候她要看得見
			_draw_hero()
	for b in bits:
		Art.dot(self, at(b.p), b.r, b.c)
	if screen == Screen.RUN:
		_draw_reds()
	if rules.phase == Phase.WIN:
		_draw_ending()
		return
	_draw_walls()
	if screen == Screen.RUN:
		_draw_rush_edges()
	if red_t > 0.0 and int(red_t * 20.0) % 2 == 0:
		var fat := 27.0
		for box in [Rect2(0, top, W, fat), Rect2(0, H - band - fat, W, fat), Rect2(0, top, fat, H - band - top), Rect2(W - fat, top, fat, H - band - top)]:
			Art.box(self, box, Art.C_HURT)
	if not shout.is_empty() and shout.t < shout.long and screen == Screen.RUN and rules.phase == Phase.PLAY:
		var hop := Art.snap(18.0 * maxf(0.0, 1.0 - shout.t / 0.08))
		var under: bool = shout.rank == 5        # 被咬的字放腳下，不跟牠的臉疊在一起
		outlined(shout.s, at(Vector2(rules.x, rules.feet)) + Vector2(0, 150.0 + hop if under else -186.0 - hop), shout.c, 72)
	for q in pops:
		outlined(q.s, Vector2(WALL + q.p.x, top + q.p.y - 90.0 * q.t), q.c, q.px)


## 直接疊在畫面上的字，描一圈底色
func outlined(s: String, p: Vector2, c: Color, px := 36) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var q := Vector2(Art.snap(clampf(p.x, TILE + 6.0 + w / 2.0, W - TILE - 6.0 - w / 2.0) - w / 2.0), Art.snap(maxf(p.y, top + 40.0)))
	draw_string_outline(font, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 12, Art.C_BG)
	draw_string(font, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)


func _draw_back() -> void:
	var y0 := -fposmod(rules.cam * BG_SPEED[area_now] + scroll, BG_H)
	var y := y0
	while y < H - band:
		Art.put(self, "bg_%d" % area_now, Vector2(0, y))
		y += BG_H
	if rules.beast.mode == rules.beast.Mode.DIVE:
		Face.dive(self)
	_draw_far()
	if area_now == 2:           # 往上飄的火星
		for i in 14:
			var up := fposmod(H - t * (60.0 + i % 4 * 26.0) - rules.cam * 0.7 - i * 171.0, H)
			Art.dot(self, Vector2(WALL + fmod(i * 131.0 + 20.0, W - WALL * 2) + sin(t * 1.4 + i) * 12.0, up), 6.0 if i % 3 else 9.0, Art.C_HURT if i % 2 else Art.C_PURPLE)
	_draw_lines()
	if save.best > 3 and save.runs > 0 and rules.boss == null:
		var b := at_px(Vector2(0, Rules.START_Y + save.best * Data.FLOOR_PX)).y
		if b > top and b < H + 40.0:
			for i in 28:
				Art.box(self, Rect2(WALL + i * TILE, b, 12, PX * 2), Art.C_GOLD)
			outlined("最高紀錄", Vector2(0, b - 12.0), Art.C_GOLD)


## 後牆上的窗和旗，捲得比磚牆快、比平台慢：有東西一直從旁邊飛過去，才看得出掉多快
func _draw_far() -> void:
	var dark: Color = [Color("333c57"), Color("257179"), Color("5d275d")][area_now]
	var y0 := rules.cam * 0.72 + scroll * 1.6
	var gap := 270.0
	var first := int(floorf(y0 / gap)) - 1
	for i in range(first, first + int(H / gap) + 3):
		var x := WALL + 60.0 + fposmod(i * 263.0, W - WALL * 2 - 170.0)
		var y := i * gap - y0
		Art.put(self, "window" if i % 3 else "banner", Vector2(x, y), PX, false, dark)


## 速度線：越快越多、越長、越亮
func _draw_lines() -> void:
	if haste <= 0.12 or rules.phase != Phase.PLAY or rules.frozen or rules.resting:
		return
	var tr := rules.tier()
	var n := int(8 + 20 * haste)
	var long := Art.snap(60.0 + 210.0 * haste)
	for i in n:
		var x := Art.snap(WALL + 6.0 + fmod(i * 173.0 + 40.0, W - WALL * 2 - 12.0))
		var y := Art.snap(H - fposmod(wind * (0.85 + i % 5 * 0.09) + i * 337.0, H + long * 2.0) + long)
		Art.box(self, Rect2(x, y, PX if i % 4 else PX * 2, long), LINES[tr] if i % 3 else LINES[maxi(0, tr - 1)])


## 最前面、靠牆的兩排：快的時候拉長，驚險和流星那一下整排亮
func _draw_rush_edges() -> void:
	if rules.phase != Phase.PLAY or rules.frozen or rules.resting:
		return
	if glow_t > 0.0 and int(glow_t * 24.0) % 2 == 0:
		for sx in [WALL, W - WALL - 12.0]:
			Art.box(self, Rect2(sx, top, 12.0, H - band - top), glow_c)
	if haste > 0.55:
		var tr := rules.tier()
		for i in 10:
			var x := WALL + 3.0 + (i / 2) * 9.0 if i % 2 == 0 else W - WALL - 6.0 - (i / 2) * 9.0
			var long := 120.0 + i % 3 * 60.0
			var y := Art.snap(H - fposmod(wind * 1.5 + i * 251.0, H + long * 2.0) + long)
			Art.box(self, Rect2(Art.snap(x), y, PX, long), LINES[maxi(1, tr)])
	var b := rules.beast            # 牠要衝了：兩邊閃紅
	if rules.boss == null and b.move == "lunge" and b.mode == b.Mode.TELL and b.t / 5 % 2 == 0:
		for sx in [WALL, W - WALL - 9.0]:
			Art.box(self, Rect2(sx, top, 9.0, (H - band - top) * clampf(b.t / 24.0, 0.2, 1.0)), Art.C_HURT)


func _draw_tiles() -> void:
	var a := int(floorf(rules.cam / Rules.CELL)) - 1
	var b := int(low() / Rules.CELL) + 1
	for r in range(a, b + 1):
		if not rules.rows.has(r) or screen == Screen.TITLE and r > int(Rules.START_Y / Rules.CELL):
			continue
		var row: Array = rules.rows[r]
		for c in row.size():
			var k: int = row[c]
			if k == T.NONE:
				continue
			var key: int = r * 100 + c
			var extra := 1 if rules.weak.has(key) or rules.falling.has(key) else 0
			Art.tile(self, area_now, k, at_px(Vector2(c * Rules.CELL, r * Rules.CELL)), t, c == 0 or row[c - 1] != k, c == 13 or row[c + 1] != k, r * 5 + c, extra)


## 側洞：後面的牆、雨棚、老闆、東西、泡泡
func _draw_rooms() -> void:
	for a in rules.alcoves:
		if a.floor < rules.cam - 60.0 or a.y0 > low() + 60.0:
			continue
		var x0: float = 0.0 if a.side < 0 else Rules.WIDTH - 5 * Rules.CELL
		var roof: float = a.floor - 5 * Rules.CELL
		var p := at_px(Vector2(x0, roof))
		var kind: String = {"gun": "weapon", "shop": "shop", "gems": "gems"}[a.kind]
		Art.box(self, Rect2(p, Vector2(240, 5 * Rules.CELL)), Art.C_BG)
		for i in 10:
			Art.put(self, "awn_%s_%d" % [kind, i % 2], p + Vector2(i * 24, 0))
		var sign_c := p + Vector2(120, 66)
		Art.mid(self, {"gun": "i_umb", "shop": "i_r_shop", "gems": "gem"}[a.kind], sign_c, false, PX)
		for s in [18.0, 198.0]:
			Art.put(self, "torch_%d" % (int(t / 0.16) % 3), p + Vector2(s, 66))
		if a.kind == "shop":
			Art.stand(self, "keeper_%d" % (int(t * 3.0) % 2), at(Vector2(x0 + (24.0 if a.side < 0 else 216.0), a.floor)), a.side > 0)
		for it in a["items"]:
			if it.sold:
				continue
			var foot := at(Vector2(it.x, a.floor))
			Art.stand(self, "stand", foot, false, PX)
			var bob := PX if int(t * 3.0 + it.x) % 2 == 0 else 0.0
			Art.stand(self, item_icon(it), foot - Vector2(0, 30.0 + bob))
		# 泡泡：一圈會走的虛線
		var r := Rect2(at(Vector2(a.x0, a.y0)), Vector2(a.x1 - a.x0, a.y1 - a.y0))
		var c: Color = Art.C_GEM if rules.frozen else Art.C_ITEM
		var n := int(r.size.y / 24.0)
		var edge: float = r.end.x if a.side < 0 else r.position.x
		for i in n:
			var k := float(i) / (n - 1) * 2.0 - 1.0
			var off := 21.0 * (1.0 - k * k) * (1.0 if a.side < 0 else -1.0)
			if (i + int(t * 6.0)) % 3 != 0:
				Art.dot(self, Vector2(edge + off, r.position.y + i * 24.0), 9.0, c)


func item_icon(it: Dictionary) -> String:
	match it.kind:
		"gun": return "w_" + it.gun
		"relic": return "i_" + Data.RELICS[it.relic].icon
	return Data.GOODS[it.kind].icon


func item_name(it: Dictionary) -> String:
	match it.kind:
		"gun": return Data.GUNS[it.gun].name
		"relic": return Data.RELICS[it.relic].name
	return Data.GOODS[it.kind].name


## 樓梯間：牆上的旗、鐵門、木牌
func _draw_rest() -> void:
	if rules.rest.is_empty():
		return
	var r := rules.rest
	var foot := at_px(Vector2(0, r.floor))
	if foot.y > H + 700.0:
		return
	Art.put(self, "banner", Vector2(WALL + 312.0, foot.y - 192))
	for x in [252.0, 396.0]:
		Art.put(self, "torch_%d" % (int(t / 0.16) % 3), Vector2(WALL + x, foot.y - 132))
	for i in 2:
		var to: Dictionary = Data.ROUTES[r.routes[i]]
		var cx := WALL + (2.5 if i == 0 else 11.5) * Rules.CELL
		Art.stand(self, "sign", Vector2(cx + (66 if i == 0 else -66), foot.y))
		Art.mid(self, to.icon, Vector2(cx + (66 if i == 0 else -66), foot.y - 60))
		if r.carded and rules.phase == Phase.PLAY:
			var tx := WALL + (165.0 if i == 0 else 507.0)
			var near: bool = absf(rules.x - (cx - WALL)) < 100.0
			var card := Rect2(Art.snap(tx - 156.0), Art.snap(foot.y + 78.0), 312.0, 111.0)
			Art.box(self, card.grow(PX), Art.C_GOLD if near else Art.C_STONE)
			Art.box(self, card, Art.C_BG)
			outlined(to.name, Vector2(tx, card.position.y + 45.0), Art.C_GOLD if near else Art.C_TEXT)
			outlined(to.say, Vector2(tx, card.position.y + 93.0), Art.C_TEXT if near else Art.C_DIM)
			if int(t * 3.0) % 2 == 0:
				Art.stand(self, "arrow", Vector2(cx, foot.y - 12))


func gate_y() -> float:
	return rules.rest.gate if not rules.rest.is_empty() else 0.0


func _draw_foes() -> void:
	for f: Rules.Foe in rules.foes:
		if f.y < rules.cam - 80.0 or f.y > low() + 60.0:
			continue
		var p := at(Vector2(f.x, f.y))
		var tt := (0.0 if rules.frozen else t) + f.ox * 0.01
		var w := "W" if rules.tick - f.hit_t < 4 else ""
		match f.kind:
			F.CANNON:
				var hot := f.mode > 6 and f.mode % 6 < 3
				Art.stand(self, w + ("cannon_1" if hot else "cannon_0"), p + Vector2(0, 18), f.dir < 0)
			F.CUCKOO:
				if f.mode == 0:
					_clock_door(p, false)
				elif f.mode == 1:
					_clock_door(p, true)
					Art.stand(self, w + "cuckoo_0", p + Vector2(f.dir * minf(f.t * 0.7, 18.0), 21), f.dir < 0)
				else:
					Art.stand(self, w + "cuckoo_%d" % (int(tt * 12.0) % 2), p + Vector2(0, 21), f.dir < 0)
			F.EMBER:
				if f.mode < 2:      # 出發前地上冒火星
					for i in 3:
						Art.dot(self, p + Vector2(sin(tt * 9.0 + i * 2.0) * 18.0, -fposmod(tt * 90.0 + i * 20.0, 60.0)), 6.0, [Art.C_GOLD, Art.C_MOB, Art.C_HURT][i])
					if f.mode == 1 and f.t % 8 < 4:
						Art.mid(self, "arrow", p + Vector2(0, -30), false, -PX if false else PX)
				else:
					Art.mid(self, w + "ember_%d" % (int(tt * 10.0) % 2), p)
			F.GHOST:
				Art.stand(self, w + "ghost_%d" % (int(tt * 6.0) % 2), p + Vector2(0, 27))
				if w == "":
					var look := Vector2(rules.x - f.x, rules.feet - f.y).normalized()
					Art.dot(self, p + Vector2(0, 6) + look * 7.0, 12.0, Art.C_INK)
			F.BALL:
				Art.mid(self, w + "ball_%d" % (int(tt * 7.0) % 2), p)
			F.GEAR:
				Art.mid(self, w + "gear_%d" % (int(tt * 9.0) % 2), p)
			F.BAT:
				Art.stand(self, w + "bat_%d" % [0, 1, 2, 1][int(tt * 10.0) % 4], p + Vector2(0, 18), f.dir < 0)
			F.JELLY:
				Art.stand(self, w + "jelly_%d" % (int(tt * 7.0) % 2), p + Vector2(0, 18), f.dir < 0)
			F.SLIME:
				Art.stand(self, w + "slime_%d" % (int(tt * 5.0) % 2), p + Vector2(0, 18), f.dir < 0)
			F.SHELL:
				Art.stand(self, w + "shell_%d" % (int(tt * 5.0) % 2), p + Vector2(0, 18), f.dir < 0)
			F.BOMBS:
				Art.stand(self, w + "bombs_%d" % (int(tt * 5.0) % 2), p + Vector2(0, 18), f.dir < 0)
			F.BOMB:
				Art.mid(self, "bomb_%d" % (int(tt * 8.0) % 2), p)
				if int(tt * 20.0) % 3 == 0:
					Art.dot(self, p + Vector2(24 + randf_range(-6, 6), -30), 6.0, Art.C_GOLD)
			F.LAVA:
				Art.stand(self, w + "lava_%d" % (int(tt * 4.0) % 2), p + Vector2(0, 18), f.dir < 0)
			F.MINI:
				Art.stand(self, w + "mini_%d" % (0 if f.vy < 0.0 else 1), p + Vector2(0, 10), f.vx < 0)
			F.BALLOON:
				Art.stand(self, w + "balloon_%d" % (int(f.ox) % 2), p + Vector2(0, 33))
	for q in falls:
		var id: String = {F.JELLY: "slime_dead", F.SLIME: "slime_dead", F.BOMBS: "slime_dead", F.BAT: "bat_dead", F.SHELL: "shell_dead", F.BALL: "ball_dead", F.GHOST: "ghost_dead",
			F.GEAR: "ball_dead", F.CANNON: "cannon_dead", F.CUCKOO: "cuckoo_dead", F.LAVA: "lava_dead", F.MINI: "slime_dead", F.EMBER: "ember_dead"}.get(q.kind, "slime_dead")
		Art.stand(self, id, at(q.p) + Vector2(0, 18))


## 不能踩的最後再畫一次，外面一圈亮邊：爆炸和碎屑蓋不住，一眼看得出哪個會傷人
func _draw_reds() -> void:
	for f: Rules.Foe in rules.foes:
		if not f.kind in Data.RED or f.y < rules.cam - 40.0 or f.y > low() + 60.0 or f.kind == F.EMBER and f.mode < 2:
			continue
		var p := at(Vector2(f.x, f.y))
		var tt := (0.0 if rules.frozen else t) + f.ox * 0.01
		var id: String = {F.GHOST: "ghost_%d" % (int(tt * 6.0) % 2), F.BALL: "ball_%d" % (int(tt * 7.0) % 2), F.GEAR: "gear_%d" % (int(tt * 9.0) % 2), F.EMBER: "ember_%d" % (int(tt * 10.0) % 2)}[f.kind]
		var white := rules.tick - f.hit_t < 4
		for d in [Vector2(PX, 0), Vector2(-PX, 0), Vector2(0, PX), Vector2(0, -PX)]:
			Art.mid(self, "W" + id, p + d, false, PX, Color("f4f4f4"))
		Art.mid(self, ("W" if white else "") + id, p)
		if f.kind == F.GHOST and not white:
			var look := Vector2(rules.x - f.x, rules.feet - f.y).normalized()
			Art.dot(self, p + Vector2(0, 6) + look * 7.0, 12.0, Art.C_INK)


## 咕咕鳥的小門
func _clock_door(p: Vector2, opened: bool) -> void:
	Art.box(self, Rect2((p + Vector2(-24, -33)).snapped(Vector2(PX, PX)), Vector2(48, 60)), Art.C_MOB)
	Art.box(self, Rect2((p + Vector2(-18, -27)).snapped(Vector2(PX, PX)), Vector2(36, 48)), Art.C_INK if opened else Art.C_HURT)
	if not opened:
		Art.box(self, Rect2((p + Vector2(-3, -27)).snapped(Vector2(PX, PX)), Vector2(3, 48)), Art.C_INK)
		Art.dot(self, p + Vector2(8, 0), 6.0, Art.C_GOLD)


func _draw_shots() -> void:
	for q in beams:
		var a := at(Vector2(q.x, q.y))
		var b := minf(at(Vector2(0, q.low)).y, H - band)
		var w: float = Art.snap(q.w * (1.5 if q.t < 0.05 else (1.0 if q.t < 0.1 else 0.4)))
		Art.box(self, Rect2(Art.snap(a.x - w), Art.snap(a.y), w * 2.0, b - a.y), Art.C_ITEM)
		Art.box(self, Rect2(Art.snap(a.x - w * 0.7), Art.snap(a.y), Art.snap(w * 0.7) * 2.0, b - a.y), Art.C_GEM)
		Art.box(self, Rect2(Art.snap(a.x - w * 0.35), Art.snap(a.y), Art.snap(w * 0.35) * 2.0, b - a.y), Art.C_TEXT)
	for q in zaps:
		var d: Vector2 = q.b - q.a
		var n := int(d.length() / 14.0)
		for i in n:
			var k := float(i) / maxf(n, 1.0)
			Art.dot(self, at(q.a + d * k + Vector2(randf_range(-10, 10), randf_range(-10, 10))), 9.0 if i % 2 else 6.0, Art.C_GOLD if i % 3 else Art.C_TEXT)
	for s: Rules.Shot in rules.shots:
		var p := at(Vector2(s.x, s.y))
		match s.kind:
			"boom":
				var turn_i := s.t / 3 % 4
				Art.mid(self, "boom", p, turn_i in [1, 2], PX)
				Art.dot(self, p, 9.0, Art.C_TEXT)
			"bomb":
				Art.mid(self, "fireball_%d" % (s.t / 4 % 2), p)
			"flame":
				Art.dot(self, p, [27.0, 24.0, 21.0, 15.0, 9.0][clampi(4 - s.life / 3, 0, 4)] if s.life < 12 else 21.0, [Art.C_TEXT, Art.C_GOLD, Art.C_MOB, Art.C_HURT][clampi(s.t / 3, 0, 3)])
			"casing":
				Art.dot(self, p, 9.0, Art.C_GOLD if s.t % 4 < 2 else Art.C_MOB)
			"seek":
				Art.mid(self, "gem_1" if s.t % 4 < 2 else "gem", p)
				Art.dot(self, p - Vector2(s.vx, s.vy) * 1.6, 6.0, Art.C_ITEM)
			_:
				Art.shot(self, p, Vector2(s.vx, s.vy).normalized(), s.big)
	for b: Rules.Bolt in rules.bolts:
		var p := at(Vector2(b.x, b.y))
		match b.kind:
			"orb": Art.mid(self, "orb_%d" % (b.t / 4 % 2), p, false, PX * 1.0)
			"rubble": Art.mid(self, "rubble_%d" % (b.t / 6 % 2), p)
			"fire": Art.mid(self, "fireball_%d" % (b.t / 4 % 2), p, b.vy < 0)


func _hero_pose() -> String:
	if rules.safe > int(Data.FEEL.safe) - 14 and not rules.hits.is_empty():
		return "dying_%d" % (int(t * 5.0) % 3)
	if not rules.grounded:
		return "bounce_0" if rules.vy < -3.0 else "fall_%d" % (int(t * 6.0) % 2)
	if absf(rules.vx) > 0.8:
		return "run_%d" % (int(t * 10.0) % 4)
	return "land_0" if squash > 0.35 else "idle_%d" % (int(t * 3.0) % 2)


func _draw_player(pose: String, foot: Vector2, flip: bool, tint := Color.WHITE, zoom := PX, outfit := "") -> void:
	Art.stand(self, "p_%s_%s" % [rules.opts.outfit if outfit == "" else outfit, pose], foot, flip, zoom, tint)


## 剪影比本人大一圈
func _draw_shade(pose: String, foot: Vector2, flip: bool, c: Color) -> void:
	Art.stand(self, "op_%s_%s" % [rules.opts.outfit, pose], foot + Vector2(0, PX), flip, PX, c)


func _draw_hero() -> void:
	var pose := _hero_pose()
	var p := at(Vector2(rules.x, rules.feet))
	var flip := rules.face < 0
	var tr := rules.tier()
	if not rules.frozen and not rules.grounded and haste > 0.35:     # 掉得快就有殘影，連擊越高越長
		for i: int in [9, 6, 3].slice(2 - mini(tr, 2)):
			if i < trail.size() and trail[i].distance_to(trail[0]) > 36.0:
				_draw_shade(pose, at(trail[i]), flip, TRAIL[i / 3 - 1] if tr < 3 else [Art.C_GOLD, Art.C_MOB, Art.C_HURT][i / 3 - 1])
	if rules.smash():
		_draw_meteor(p)
	elif tr == 2 and not rules.grounded and haste > 0.3 and not rules.frozen:   # 第二檔：身後拖兩條藍火
		for i in 12:
			var up := fposmod(int(t * 30.0) * 24.0 + i * 37.0, 190.0)
			var s := -1.0 if i % 2 == 0 else 1.0
			Art.box(self, Rect2(Art.snap(p.x + s * (30.0 - up * 0.1) - 4.5), Art.snap(p.y - 12.0 - up), 12.0 if up < 70.0 else 6.0, 30.0), Art.C_TEXT if up < 30.0 else (Art.C_GEM if up < 100.0 else Art.C_ITEM))
	if rules.has(Data.R.DRONE):
		Art.mid(self, "tiny_%d" % (int(t * 5.0) % 2), at(Vector2(rules.x - rules.face * 54.0, rules.feet - 54.0 + sin(t * 5.0) * 6.0)), flip)
	var dry: bool = rules.ammo < Data.GUNS[rules.gun].cost
	var um := "um_off_" if dry and not rules.grounded and not rules.gliding else "um_%s_" % rules.gun
	if rules.grounded:          # 站著的時候收起來拿在手上
		Art.stand(self, um + "0", p + Vector2(rules.face * 27, 0))
	else:
		Art.stand(self, um + ("2" if open > 0.45 or rules.gliding else ("1" if open > 0.05 else "0")), p + Vector2(0, 33), flip)
	if rules.safe > 0 and not pose.begins_with("dying") and (rules.tick / 4) % 2 != 0:
		_draw_shade(pose, p, flip, Art.C_TEXT)      # 無敵的時候閃白，不要整個不見
	else:
		var hot := rules.hot()
		if tr > 0 or hot:       # 變強了：外面一圈亮邊，公主本人不變色
			_draw_shade(pose, p, flip, Art.C_GOLD if tr < 3 else Art.C_TEXT)
		_draw_player(pose, p, flip)
	if muzzle > 0.0 and rules.gun != "laser":
		Art.stand(self, "flash_%d" % (0 if muzzle > 0.5 else 1), p + Vector2(0, 54))
	if screen == Screen.TITLE:
		return
	# 彈藥就在公主頭上，眼睛不用離開她
	var x := sin(t * 70.0) * 5.0 * empty_t
	var few := rules.ammo <= 2
	var off := dry and int(t * 10.0) % 2 == 0
	var n := rules.max_ammo
	Art.pips(self, p + Vector2(x, -84), n, n if off else rules.ammo, 9.0 if n <= 10 else 6.0, 12, Art.C_HURT if off else (Art.C_MOB if few else Art.C_GOLD), 14)
	if rules.combo >= 2 and rules.near_item.is_empty():
		var y := -96.0 - (15.0 if n > 14 else 0.0) - Art.snap(combo_pop * 9.0)
		outlined(str(rules.combo), p + Vector2(0, y), Art.C_GOLD if tr in [1, 2] else Art.C_TEXT, 36 if tr < 2 else 72)
		if tr < 3 or rules.boss == null:       # 離下一檔還差幾隻；流星的時候是還剩多久
			var goal := rules.next_tier()
			var share: float = clampf(float(rules.combo - goal[0]) / maxf(1.0, goal[1] - goal[0]), 0.0, 1.0)
			if tr == 3:
				share = float(rules.rush) / Data.RUSH
			var bar := (p + Vector2(-30, y + 6.0)).snapped(Vector2(PX, PX))
			Art.box(self, Rect2(bar - Vector2(3, 3), Vector2(66, 12)), Art.C_BG)
			Art.box(self, Rect2(bar, Vector2(60, 6)), Art.C_OFF)
			Art.box(self, Rect2(bar, Vector2(Art.snap(60.0 * share), 6)), Art.C_GEM if tr < 2 else (Art.C_GOLD if tr == 3 or share < 0.8 or int(t * 10.0) % 2 else Art.C_TEXT))
			if tr == 2:             # 金條滿了就是流星
				Art.mid(self, "fireball_%d" % (int(t * 8.0) % 2), bar + Vector2(75, 3), false, PX)
	if rules.graze > 0:
		Art.box(self, Rect2((p + Vector2(-36, 9)).snapped(Vector2(PX, PX)), Vector2(72, 6)), Art.C_OFF)
		Art.box(self, Rect2((p + Vector2(-36, 9)).snapped(Vector2(PX, PX)), Vector2(Art.snap(72.0 * rules.graze / 28.0), 6)), Art.C_GEM)
	if not rules.near_item.is_empty():
		_item_label(rules.near_item, p)


## 流星：前面一層尖尖的光、兩邊往上拉的火。快結束的時候一閃一閃
func _draw_meteor(p: Vector2) -> void:
	if rules.rush < 45 and rules.rush / 5 % 2 == 0:
		return
	var k := int(t * 30.0)
	for lay in 3:               # 尖端朝下的三層 V：外面白、中間金、裡面橘
		for i in 10 - lay:
			var w := i * 9.0
			var y := p.y + 96.0 - lay * 15.0 - i * i * 1.5 - i * 4.0 + (3.0 if k % 2 else 0.0)
			var c: Color = [Art.C_TEXT, Art.C_GOLD, Art.C_MOB][lay]
			for s in [-1.0, 1.0]:
				Art.box(self, Rect2(Art.snap(p.x + s * w - (0.0 if s > 0 else 9.0)), Art.snap(y), 9.0, 18.0 + i * 3.0), c)
	for i in 14:                # 火往上拉
		var s := -1.0 if i % 2 == 0 else 1.0
		var up := fposmod(k * 27.0 + i * 41.0, 270.0)
		var x := p.x + s * (75.0 + (i % 3) * 9.0 - up * 0.16)
		var c: Color = Art.C_GOLD if up < 80.0 else (Art.C_MOB if up < 170.0 else Art.C_HURT)
		Art.box(self, Rect2(Art.snap(x - 6.0), Art.snap(p.y + 6.0 - up), 12.0 if up < 120.0 else 6.0, 39.0), c)


func _item_label(it: Dictionary, p: Vector2) -> void:
	var y := p.y - 180.0
	var q := Vector2(at(Vector2(it.x, 0)).x, y)
	outlined(item_name(it), q, Art.C_GOLD)
	if it.kind == "gun":
		outlined("附 1 血" if it.bonus == "heal" else "附子彈上限 +2", q + Vector2(0, -42), Art.C_TEXT)
	var can: bool = rules.gems >= it.price
	var word := "免費" if it.price == 0 else "%d 寶石" % it.price
	outlined(word, q + Vector2(0, 42), Art.C_GEM if can else Art.C_MOB)


## 兩側的牆、最上面的磚帶；畫面比較寬的時候外面補滿磚
func _draw_walls() -> void:
	var a := "t%d_" % area_now
	var cy := rules.cam + (scroll * 1.0 if rules.boss != null else 0.0)
	var r0 := int(floorf(cy / TILE)) - 1
	var out := ceili(side / TILE) + 2 if side > 0.0 else 0
	for r in range(r0, r0 + int((H - band) / TILE) + 6):
		var y := Art.snap(top + r * TILE - cy)
		var v := posmod(r, 2)
		Art.put(self, a + "wall_l%d" % v, Vector2(0, y))
		Art.put(self, a + "wall_r%d" % v, Vector2(W - TILE, y))
		for i in out:
			Art.put(self, a + "brick", Vector2(-TILE * (i + 1), y), PX, false, OUTSIDE)
			Art.put(self, a + "brick", Vector2(W + TILE * i, y), PX, false, OUTSIDE)
	if area_now == 2:           # 岩漿沿著兩邊的牆流下來
		for s in 2:
			var x: float = 9.0 if s == 0 else W - 15.0
			for i in 9:
				var gap := i * 210.0 + s * 90.0
				var y := fposmod(gap - cy * 1.0 + t * 130.0, 1890.0) - 200.0 + top
				Art.box(self, Rect2(x, Art.snap(y), PX * 2, 126), Art.C_MOB)
				Art.box(self, Rect2(x, Art.snap(y + 90.0), PX * 2, 36), Art.C_GOLD)
	for c in range(-out - 1, 31 + out):
		for r in ceili((top + 60.0) / TILE):
			Art.put(self, a + "brick", Vector2(c * TILE, top - TILE * (r + 1)), PX, false, OUTSIDE if c < 0 or c >= 30 else Color.WHITE)


## 結局：牠把吃掉的東西吐出來，縮成小小一隻
func _draw_ending() -> void:
	var foot := Vector2(W / 2.0, Art.snap(H - 270.0))
	var g := Vector2(0, foot.y)
	# 出了塔底，外面是晚上的草地
	var x0 := -side - 24.0
	var wide := W + side * 2.0 + 48.0
	Art.box(self, Rect2(x0, 0, wide, H), Color("29366f"))
	for i in 46:
		var star := Vector2(x0 + fposmod(sin(i * 12.9898 + 4.0) * 43758.5453, 1.0) * wide, fposmod(sin(i * 78.233 + 1.0) * 24634.6345, 1.0) * (foot.y - 200.0))
		Art.dot(self, star, 6.0 if i % 5 else 9.0, Art.C_TEXT if int(t * 1.5 + i) % 6 else Art.C_ITEM)
	Art.puff(self, Vector2(W - 150.0, 170.0), 54.0, 0.0)
	for i in 5:                 # 遠遠的山
		for j in 24:
			var half := j * 12.0
			Art.box(self, Rect2(Art.snap(-130.0 + i * 250.0 - half), Art.snap(foot.y - 170.0 + i % 2 * 40.0 + j * 9.0), half * 2.0, 9), Color("1a1c2c"))
	# 剛剛待的那座塔，在後面
	for y in 22:
		for c in 6:
			Art.put(self, "t0_brick", Vector2(90.0 + c * 24.0, foot.y - 24.0 - y * 24.0))
	for c in 4:
		Art.put(self, "t0_brick", Vector2(90.0 + c * 40.0, foot.y - 24.0 - 22 * 24.0))
	for y in 4:
		Art.box(self, Rect2(150.0, foot.y - 480.0 + y * 114.0, 24, 36), Art.C_GOLD if y % 2 == int(t) % 2 else Art.C_BG)
	Art.box(self, Rect2(x0, foot.y + 6.0, wide, H - foot.y), Art.C_BG)
	for y in ceili((H - foot.y) / 24.0):
		for c in ceili(wide / 24.0) + 1:
			if (c * 7 + y * 5) % 9 < 2:
				Art.box(self, Rect2(Art.snap(x0 + c * 24.0), Art.snap(foot.y + 40.0 + y * 24.0), 12, 6), Art.C_INK if y % 2 else Art.C_OFF)
	Art.skin = ""
	for c in ceili(wide / 48.0) + 1:
		Art.tile(self, 0, T.STONE, Vector2(Art.snap(x0 + c * 48.0), Art.snap(g.y)), t, false, false, c)
	var drop := maxf(0.0, 1.0 - win_t / 0.7)
	_draw_player("bounce_0" if win_t < 0.7 or int(win_t * 2.4) % 3 == 0 and win_t > 3.0 else "idle_%d" % (int(t * 3.0) % 2), foot + Vector2(-60, -700.0 * drop * drop), false, Color.WHITE, PX * 2)
	if win_t > 0.9:
		var k := clampf((win_t - 0.9) / 0.5, 0.0, 1.0)
		var hop := absf(sin(win_t * 7.0)) * 24.0 if win_t > 2.6 else 0.0
		Art.stand(self, "tiny_h%d" % (int(t * 4.0) % 2), foot + Vector2(84, -500.0 * (1.0 - k) * (1.0 - k) - hop), true, PX * 2)
	for i in 22:                # 吐出來的寶石一直掉
		var y := fposmod(win_t * (240.0 + i % 5 * 40.0) - i * 90.0, foot.y - top)
		if win_t * 300.0 > i * 60.0:
			Art.gem(self, Vector2(WALL + fmod(i * 131.0, Rules.WIDTH), top + y), t, i)
	if win_t > 1.7:
		outlined("牠只是肚子餓", Vector2(W / 2.0, foot.y - 700.0), Art.C_TEXT, 72)
	if win_t > 3.0:
		outlined("公主回到地面了", Vector2(W / 2.0, foot.y - 640.0), Art.C_GOLD)


# ---------- 給瀏覽器測試用 ----------

## 網址外殼打開 debug 才會送：現在的狀態，讓自動測試知道畫面上發生什麼
func _tell_host() -> void:
	if int(js.hp) > 0 and rules.hp > 0:      # ?debug&hp=1：血一直補滿，讓自動測試走得到最後
		rules.hp = rules.max_hp
	js.state = JSON.stringify({"screen": screen, "phase": rules.phase, "paused": paused, "tick": rules.tick, "hp": rules.hp, "floor": rules.floor_n(), "stage": rules.stage_name(), "x": rules.x, "feet": rules.feet, "vy": rules.vy,
		"ammo": rules.ammo, "combo": rules.combo, "gems": rules.gems, "boss": rules.boss != null, "frozen": rules.frozen, "resting": rules.resting, "gun": rules.gun, "fps": Engine.get_frames_per_second(), "mem": Performance.get_monitor(Performance.MEMORY_STATIC),
		"objs": Performance.get_monitor(Performance.OBJECT_COUNT), "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "buttons": ui.where(), "runs": save.runs, "goal": _bot_goal()})


func _bot_goal() -> Array:
	if str(js.pilot) == "" or rules.phase != Phase.PLAY:
		return [0, false]
	if not has_meta("pilot") or get_meta("pilot").r != rules:
		set_meta("pilot", Bot.new(rules, "高手" if str(js.pilot) == "pro" else "一般", "air", 3))
	return get_meta("pilot").act()


func _capture() -> void:
	frame += 1
	var every := int(auto.get("every", "6"))
	if frame == int(auto.get("pause", "-1")):     # 檢查暫停畫面
		set_paused(true)
	var seen := true
	match auto.get("only", ""):     # 只拍某一種動作
		"bite": seen = rules.beast.mode == rules.beast.Mode.BITE
		"claw": seen = rules.boss != null and not rules.boss.claw.is_empty()
		"win": seen = rules.phase == Phase.WIN
		"cards": seen = rules.phase == Phase.CARDS and card_t > 0.3
		"say": seen = banner_t > 0.0 and banner[1] != ""
		"dying": seen = rules.boss != null and rules.boss.mode == rules.boss.Mode.DYING
	if frame % every == 0 and seen and frame >= int(auto.get("from", "0")):
		var n := frame / every
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%05d.png" % [auto.shots, n])
	if frame >= int(auto.get("max", "600")):
		get_tree().quit()
