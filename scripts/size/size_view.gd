extends RefCounted
## 變大變小玩法的畫面：main.gd 在這個玩法時多呼叫這裡，其他玩法完全不會用到。
## 只讀規則狀態、收往下滑的手勢、畫這個玩法多出來的東西；座標換算、粒子、字都用 main.gd 現成的。

const Rules := preload("res://scripts/size/size_rules.gd")
const Art := preload("res://scripts/size/size_art.gd")
const Levels := preload("res://scripts/size/size_levels.gd")
const SUB := 16.0
const PX := 3.0
const TILE := 24.0
const W := 720.0
const SCALES := [3.0, 2.0, 3.0, 5.0]        # 大小 -> 公主放大幾倍（整數倍，像素才不會糊）
const POP_TIME := 0.36                           # 變大變小時新舊大小交替閃
const DANGER := 230.0                            # 頭離天花板多近開始警告
const SWIPE := 54.0                              # 往下滑多遠算甩掉一層
const SWIPE_TIME := 0.25
const SWIPE_WAIT := 0.2
const C_TEXT := Color("f4f4f4")
const C_GOLD := Color("ffcd75")
const C_DARK := Color("1a1c2c")
const C_BG := Color("03050c")
const C_DIM := Color("94b0c2")
const C_LOW := Color("333c57")
const C_ICE := Color("73eff7")
const C_SKIRT := Color("41a6f6")
const C_STONE := Color("566c86")
const C_GRASS := Color("a7f070")
const C_RED := Color("b13e53")
const C_ORANGE := Color("ef7d57")

var m: Node2D                    # main.gd
var skill_tex: Array = []
var pics := {}
var shed := false                # 玩家往下滑了，下一拍交給規則
var _anchor := {}                # 觸控 index -> [起點, 時間]
var _last_swipe := -1.0
var _pop_t := 0.0
var _old_size := 2
var _size := 2
var _trail: Array = []           # 公主走過的位置（世界座標），裙子寶寶跟著走
var _hurt_t := 0.0               # 剛受傷：畫面邊緣紅一下
var _lost_t := 0.0               # 剛沒了的那顆心閃多久


func _init(main: Node2D) -> void:
	m = main
	skill_tex = Art.load_skills()
	for n in ["cake", "skirt", "layer", "layer_off", "buddy_0", "buddy_1", "trait_spring", "trait_spike", "trait_ice", "ice", "steel", "brick"]:
		pics[n] = Art.tex(n)
	pics.hand = load("res://assets/ui/hand.png")
	pics.heart = load("res://assets/ui/heart.png")
	pics.heart_off = load("res://assets/ui/heart_off.png")


func reset() -> void:
	shed = false
	_pop_t = 0.0
	_size = m.rules.size
	_old_size = _size
	_trail.clear()
	_hurt_t = 0.0
	_lost_t = 0.0
	m.sprite.scale = Vector2.ONE * SCALES[_size]


# ---------- 手勢 ----------

static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func touch(index: int, at: Vector2) -> void:
	_anchor[index] = [at, _now()]


func release(index: int) -> void:
	_anchor.erase(index)


## 手指不用放開：按住左右移動的時候直接往下滑就算
func drag(index: int, at: Vector2) -> void:
	var now := _now()
	if not _anchor.has(index):
		_anchor[index] = [at, now]
		return
	var a: Array = _anchor[index]
	var d: Vector2 = at - a[0]
	if d.y >= SWIPE and d.y > absf(d.x) * 1.2:
		if now - _last_swipe >= SWIPE_WAIT:
			shed = true
			_last_swipe = now
		_anchor[index] = [at, now]
	elif d.y < 0.0 or now - a[1] > SWIPE_TIME:
		_anchor[index] = [at, now]


## 這一拍的動作：左右加上有沒有往下滑
func action(move: int) -> int:
	var out := move | (Rules.SHED if shed else 0)
	shed = false
	return out


# ---------- 每拍、每幀 ----------

func after_step() -> void:
	var r: Rules = m.rules
	if _trail.is_empty() or _trail[-1] != Vector2i(r.x, r.feet):
		_trail.append(Vector2i(r.x, r.feet))
		if _trail.size() > 80:
			_trail.pop_front()
	if r.size != _size:
		_old_size = _size
		_size = r.size
		_pop_t = POP_TIME
	if r.plunging() and r.tick % 2 == 0:
		m._burst(m._player_screen() - Vector2(0, r.body() / SUB), C_ORANGE, 2, 60.0, 0.0, PX * 2)


func frame(delta: float) -> void:
	_pop_t = maxf(0.0, _pop_t - delta)
	_hurt_t = maxf(0.0, _hurt_t - delta)
	_lost_t = maxf(0.0, _lost_t - delta)
	var show_old := _pop_t > 0.0 and int(_pop_t * 16.0) % 2 == 1
	m.sprite.scale = Vector2.ONE * SCALES[_old_size if show_old else _size]


func _say(text: String, sec: float = 1.6) -> void:
	m.lbl_pickup.text = text
	m.lbl_pickup.position.y = m._snap(m.H * 0.5 + 60.0 if in_danger() else m.ceiling_y + TILE * 6)
	m.pickup_t = sec


## 頭快碰到天花板了。這時候字改寫在畫面中間，不然會蓋住公主
func in_danger() -> bool:
	var r: Rules = m.rules
	return (r.feet - r.body() - r.ceil_y) / SUB < DANGER and r.knock_level < 0


func _pop(text: String, col: Color = C_GOLD) -> void:
	for w in m.pops:                 # 剛跳出來的字往上讓一行，不要疊在一起
		if w.t < 0.35:
			w.p.y -= 42.0
	m.pops.append({"text": text, "p": m._player_screen() - Vector2(0, m.rules.body() / SUB + 24.0), "t": 0.0, "col": col})


func _middle() -> Vector2:
	return m._player_screen() - Vector2(0, m.rules.body() / SUB / 2.0)


func handle(e: Array) -> void:
	var r: Rules = m.rules
	var lv: Levels = r.levels
	match e[0]:
		"shed":
			m.audio.play("spring", 1.3)
			m._burst(m._player_screen(), C_SKIRT, 8, 200.0, 0.0, PX * 2)
		"cant_shed":
			m.audio.play("land", 0.7)
			_pop("沒得甩了", C_DIM)
		"cake":
			m.audio.play("gem", 0.8 + 0.15 * r.size)
			m._burst(Vector2(m._sx(e[2]), m._sy(e[3])), C_GOLD, 10, 200.0, 0.0, PX * 2)
		"grow":
			m.audio.play("power", 1.3 - 0.12 * r.size)
			_pop("+1 顆心" if r.size < Rules.SIZE_MAX else "最大隻！")
		"full":
			_pop("+%d" % e[1])
		"shield":
			m.audio.play("helmet")
		"crack":
			m.audio.play("land", 0.6)
		"crush":
			m.audio.play("break", clampf(1.1 - 0.1 * r.size + 0.05 * e[2], 0.6, 1.4))
			m.shake = maxf(m.shake, 4.0 + r.size + minf(e[2], 6.0))
			_debris(e[1])
			if e[2] >= 3:
				m.pops = m.pops.filter(func(w): return not w.text.begins_with("連砸"))
				_pop("連砸 %d" % e[2])
		"gate":
			m.audio.play("milestone")
			_pop("%s過關 +%d" % ["鑽縫" if e[2] == Levels.Gate.SLIT else "壓碎", Rules.PT_GATE], C_ICE if e[2] == Levels.Gate.SLIT else C_GOLD)
			if e[2] == Levels.Gate.WALL:
				m.shake = maxf(m.shake, 14.0)
		"ouch":
			m.audio.play("hit")
			m.shake = 18.0
			_hurt_t = 0.35
			_lost_t = 1.0
			m._burst(_middle(), C_RED, 16, 320.0, 900.0, PX * 3)
			_pop("-1", C_RED)
			_say("變小了！還剩 %d 顆心" % r.size if r.size > 1 else "最小了！再受傷就結束")
		"guard":
			m.audio.play("helmet_break" if e[1] == 0 else "save")
			m.rings.append({"x": r.x, "y": r.feet - r.body() / 2, "r": 110.0, "t": 0.0})
			_say("護盾擋下來了！" if e[1] == 0 else "裙子幫你擋下來了！", 1.1)
		"snap":
			m.audio.play("crack")
			m.shake = 12.0
			for i in 5:
				m._burst(Vector2(m._sx(r.x) + (i - 2) * 24.0, m.ceiling_y + 20.0), C_TEXT, 3, 300.0, 1100.0, PX * 2)
			_say("天花板的刺斷了！", 1.1)
		"trait":
			if Art.TRAITS.has(e[1]):
				m._hint("trait%d" % e[1], Art.TRAITS[e[1]].text)
		"graze":
			m.audio.play("gem", 1.8)
			_pop("擦過 +%d" % e[2], C_ICE)
		"wall":
			m.audio.play("stomp", 1.4)
			m._burst(_middle() + Vector2(-r.HALF[r.size] / SUB * signf(r.wall_vx), 0), C_GOLD, 8, 220.0, 0.0, PX * 2)
			_pop("+%d" % Rules.PT_BOUNCE)
		"blast_at":
			m.audio.play("blast")
			m.shake = maxf(m.shake, 12.0)
			m.rings.append({"x": e[2], "y": e[3], "r": Rules.BLAST_R / SUB * 1.2, "t": 0.0})
			m._burst(Vector2(m._sx(e[2]), m._sy(e[3])), C_ORANGE, 18, 420.0, 0.0, PX * 3)
		"piece_end":
			m._burst(Vector2(m._sx(e[2]), m._sy(e[3])), C_SKIRT, 5, 120.0, 0.0, PX)
		"kid":
			m.audio.play("clock", 1.4)
		"swap":
			m.audio.play("start", 1.5)
			m._burst(Vector2(m._sx(e[2]), m._sy(e[3]) - 24.0), C_ICE, 14, 260.0, 0.0, PX * 2)
			m._burst(_middle(), C_ICE, 14, 260.0, 0.0, PX * 2)
		"skill":
			m.audio.play("power")
			var k: int = m._level_of(e[1])
			for q in range(lv.plat_first[k], lv.plat_first[k] + lv.plat_count[k]):
				if q != e[1]:
					_debris(q)
			m._burst(_middle(), C_GOLD, 16, 280.0, 0.0, PX * 2)
			_say("%s！\n%s" % [Art.SKILLS[e[2]].name, Art.SKILLS[e[2]].text], 2.4)
		"pair":
			m.audio.play("power_max")
			m._show_banner(Art.PAIRS[e[2]] + "！")
			_say("湊成一對！\n" + Art.PAIR_TEXT[e[2]], 2.8)


func _debris(p: int) -> void:
	var lv: Levels = m.rules.levels
	var y: float = m._plat_y(p) + 9.0
	var ice: bool = lv.plat_kind[p] == Rules.ICE
	for x in range(lv.plat_left[p] + 192, lv.plat_right[p], 384):
		m._burst(Vector2(m._sx(x), y), C_ICE if ice else C_GRASS if x / 384 % 2 == 0 else C_STONE, 3, 260.0, 1100.0, PX * 2)


# ---------- 畫 ----------

func _tex_at(tex: Texture2D, at: Vector2, zoom: float = PX) -> void:
	var sz := tex.get_size() * zoom
	m.draw_texture_rect(tex, Rect2(Vector2(m._snap(at.x - sz.x / 2), m._snap(at.y - sz.y)), sz), false)


## 地板上的東西：冰、裂痕、蛋糕、甩掉的裙子、休息層的能力
func draw_world() -> void:
	var r: Rules = m.rules
	var lv: Levels = r.levels
	var k0: int = maxi((r.camera_y - Levels.FIRST_Y) / Levels.GAP_Y, 0)
	var k1: int = mini(int((r.camera_y + (m.H - m.ceiling_y) * SUB - Levels.FIRST_Y) / Levels.GAP_Y) + 2, lv.generated_count())
	for k in range(k0, k1):
		var y: float = m._snap(m._sy(lv.level_y(k)))
		for p in range(lv.plat_first[k], lv.plat_first[k] + lv.plat_count[k]):
			if r.smashed.has(p):
				continue
			if lv.plat_kind[p] == Rules.ICE:
				_draw_ice(m._snap(m._sx(lv.plat_left[p])), y, roundi((lv.plat_right[p] - lv.plat_left[p]) / 384.0))
			elif lv.plat_kind[p] in [Levels.STEEL, Levels.BRICK]:
				var tex: Texture2D = pics.steel if lv.plat_kind[p] == Levels.STEEL else pics.brick
				for c in roundi((lv.plat_right[p] - lv.plat_left[p]) / 384.0):
					var cell: int = lv.plat_left[p] / 384 + c
					m.draw_texture_rect_region(tex, Rect2(m._snap(m._sx(cell * 384)), y - PX, TILE, 30), Rect2(cell % 2 * 8, 0, 8, 10))
			if r.cracks.has(p):
				_draw_crack(p, y)
		if lv.gate[k] != Levels.Gate.NONE:
			_draw_gate(k, y)
		for i in lv.cakes_x[k].size():
			if not r.cake_taken.has(k * Levels.CAKES_MAX + i):
				_tex_at(pics.cake, Vector2(m._sx(lv.cakes_x[k][i]), y - (PX if int(m.anim_t * 3.0 + k + i) % 2 == 0 else 0.0)))
		if lv.is_rest(k) and not r.picked.has(k):
			_draw_offers(k, y)
	for c in r.loose:
		if c[3] > 60 or c[3] / 5 % 2 == 0:
			_tex_at(pics.cake, Vector2(m._sx(c[0]), m._sy(c[1]) + 12.0))
	for s in r.pieces:
		var blink: bool = r.has[Rules.Skill.BOMB] and s[4] >= 0 and s[4] < 40 and s[4] / 4 % 2 == 0
		if s[4] >= 0 and s[4] < 14 and not blink and s[4] / 3 % 2 == 0:
			continue
		var at := Vector2(m._sx(s[0]), m._sy(s[1]))
		if blink:
			m.draw_circle(at - Vector2(0, 9), 24.0, C_ORANGE)
		_tex_at(pics.skirt, at)


func _draw_ice(x: float, y: float, cells: int) -> void:
	for i in cells:
		var part := 0 if i == 0 else 2 if i == cells - 1 else 1
		m.draw_texture_rect_region(pics.ice, Rect2(x + i * TILE, y - PX, TILE, 33), Rect2(part * 8, 0, 8, 11))


## 關卡的牌子：縫上面一道光寫「小」，磚塊下面寫「大」。現在過得去就亮，過不去就暗
func _draw_gate(k: int, y: float) -> void:
	var r: Rules = m.rules
	var lv: Levels = r.levels
	var first: int = lv.plat_first[k]
	var n: int = lv.plat_count[k]
	for p in range(first, first + n - 1):
		if lv.plat_right[p] == lv.plat_left[p + 1]:
			continue
		var x: float = m._snap(m._sx(lv.plat_right[p]))
		var on: bool = r.size == 1
		var step := int(m.anim_t * 8.0) % 4
		for i in 4:                      # 往下跑的箭頭
			var lit: bool = (i + 4 - step) % 4 < 2
			var ay := y - 66.0 + i * 18.0
			for j in 4:
				m.draw_rect(Rect2(x + j * PX, ay + j * PX, TILE - j * 6.0, PX), C_ICE if lit or on else C_LOW)
		m.draw_rect(Rect2(x, y - PX, TILE, 30), C_ICE if on and int(m.anim_t * 6.0) % 2 == 0 else C_BG)
		_sign("小", x + TILE / 2.0, y + 36.0, C_ICE, on)
	var bricks := range(first, first + n).filter(func(p): return lv.plat_kind[p] == Levels.BRICK and not r.smashed.has(p))
	if bricks.is_empty():
		return
	var left: float = m._sx(lv.plat_left[bricks[0]])
	var right: float = m._sx(lv.plat_right[bricks[-1]])
	var signs := 3 if right - left > 400.0 else 1
	for i in signs:
		_sign("大", left + (right - left) * (i + 0.5) / signs, y + 36.0, C_GOLD, r.size >= Rules.BRICK_SIZE)


func _sign(text: String, x: float, y: float, col: Color, on: bool) -> void:
	var box := Rect2(m._snap(clampf(x - 39.0, TILE, W - TILE - 78.0)), m._snap(y), 78, 75)
	m.draw_rect(box, col)
	m.draw_rect(box.grow(-PX), col if on else C_BG)
	m.draw_string(m.font, Vector2(box.position.x + 3.0, box.position.y + 63.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 72, C_BG if on else col)


## 裂痕從中間往兩邊長，快碎時整塊閃
func _draw_crack(p: int, y: float) -> void:
	var r: Rules = m.rules
	var lv: Levels = r.levels
	var left: int = r.cracks[p] - r.tick
	var share := 1.0 - clampf(left / 34.0, 0.0, 1.0)
	var mid: float = m._sx(lv.plat_center(p))
	var half: float = (lv.plat_right[p] - lv.plat_left[p]) / SUB / 2.0
	var n := int(half / 9.0 * (0.3 + 0.7 * share))
	for i in range(-n, n + 1):
		var step := (i * i * 7 + p * 3) % 5
		m.draw_rect(Rect2(m._snap(mid + i * 9.0), y + step * PX, 6, PX * 2), C_DARK)
		if i % 2 == 0:
			m.draw_rect(Rect2(m._snap(mid + i * 9.0), y + (step + 2) * PX, PX, PX * 2), C_DARK)
	if left < 8 and left % 4 < 2:
		m.draw_rect(Rect2(m._snap(mid - half), y - PX, half * 2.0, PX), C_ORANGE)


func _draw_offers(k: int, y: float) -> void:
	var r: Rules = m.rules
	var lv: Levels = r.levels
	var ids := r.offers(k)
	for i in 3:
		var cx: float = m._snap(m._sx(lv.plat_center(lv.plat_first[k] + i)))
		var bob := PX * 2 if int(m.anim_t * 3.0 + i) % 2 == 0 else 0.0
		m.draw_texture_rect(skill_tex[ids[i]], Rect2(cx - 36.0, y - 96.0 + bob, 72, 72), false)
		m._outlined(Art.SKILLS[ids[i]].name, Vector2(cx, y + 63.0), C_GOLD if _makes_pair(ids[i]) else C_TEXT)


func _makes_pair(id: int) -> bool:
	return id < Rules.SKILLS and m.rules.has[id ^ 1]


## 公主前後：裙子寶寶、護盾、護著她的裙子、大小的加成
func draw_hero() -> void:
	var r: Rules = m.rules
	var at: Vector2 = m._player_screen()
	for i in r.kids:
		var n := _trail.size() - 1 - (i + 1) * 11
		if n >= 0:
			var p: Vector2i = _trail[n]
			_tex_at(pics["buddy_%d" % (int(m.anim_t * 6.0 + i) % 2)], Vector2(m._sx(p.x), m._sy(p.y)))
	var mid := _middle()
	if r.ward_left > 0 and (r.ward_left > 60 or r.ward_left / 5 % 2 == 0):
		var a: float = m.anim_t * 5.0
		_tex_at(pics.skirt, mid + Vector2(cos(a) * (r.HALF[r.size] / SUB + 24.0), sin(a) * 12.0 + 9.0))
	if r.shield > 0:
		for i in 16:
			var p: Vector2 = (mid + Vector2.from_angle(TAU * i / 16.0 + m.anim_t) * (r.body() / SUB * 0.75)).snapped(Vector2(PX, PX))
			m.draw_rect(Rect2(p, Vector2(PX * 2, PX * 2)), C_ICE)
	var k := r.next_gate(2)
	var need := r.gate_need(k) if k >= 0 else 0
	if in_danger():
		pass
	elif need != 0 and r.knock_level < 0:       # 頭上直接說現在該做什麼
		var bob := 6.0 if int(m.anim_t * 5.0) % 2 == 0 else 0.0
		m._outlined("要變小！" if need < 0 else "要變大！", at - Vector2(0, r.body() / SUB + 15.0 + bob), C_ICE if need < 0 else C_GOLD)
	elif r.size == 1 and r.knock_level < 0:
		m._outlined("×%d" % Rules.SMALL_MULT, at - Vector2(0, r.body() / SUB + 9.0), C_ICE)
	m._draw_rings()
	for w in m.pops:
		m._outlined(w.text, w.p, w.col)


## 這個玩法的天花板刺比較長；快被追上時整排閃紅
func _draw_ceiling() -> void:
	var r: Rules = m.rules
	var spike: Array = m.lay.ceiling_spike
	for c in 15:
		m.draw_texture_rect_region(m.atlas_tex[m.theme_idx], Rect2(c * 48.0, m._snap(m.ceiling_y), 48, 48), Rect2(spike[0] * 8, spike[1] * 8, 8, 8))
	if not in_danger():
		return
	if int(m.anim_t * 10.0) % 2 == 0:
		m.draw_rect(Rect2(0, m.ceiling_y - 9.0, W, 12), C_RED)
	var k := r.next_gate(2)
	var need := r.gate_need(k) if k >= 0 else 0
	var what := "快往下！" if need == 0 else "快往下滑，變小！" if need < 0 else "快吃蛋糕，變大！"
	_band("天花板追上來了，" + what, m.H * 0.5, C_ORANGE if need == 0 else C_ICE if need < 0 else C_GOLD)


func _band(text: String, y: float, col: Color) -> void:
	var w: float = m.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
	m.draw_rect(Rect2(m._snap(W / 2 - w / 2 - 18.0), m._snap(y) - 42.0, m._snap(w) + 36.0, 60), C_BG)
	m._outlined(text, Vector2(W / 2, m._snap(y)), col)


## 還沒學會的人：一句話寫現在要做什麼，要往下滑的時候旁邊有手示範
func _draw_lesson() -> void:
	var r: Rules = m.rules
	var k := r.next_gate(2)
	if k < 0:
		return
	var need := r.gate_need(k)
	var text := ""
	match r.levels.gate[k]:
		Levels.Gate.SLIT:
			text = "快速往下滑，變小鑽過縫" if need < 0 else "夠小了！走到有箭頭的縫"
		Levels.Gate.WALL:
			text = "吃蛋糕，變大才壓得碎磚塊" if need > 0 else "夠大了！站著壓碎磚塊"
		Levels.Gate.BOTH:
			text = "走到有箭頭的縫" if r.size == 1 else "站到磚塊上壓碎它"
	if not in_danger() and m.pickup_t <= 0.0:      # 同一個位置只留一句話
		_band(text, m.ceiling_y + 150.0, C_ICE if need < 0 else C_GOLD if need > 0 else C_TEXT)
	if need < 0:
		var u := fmod(m.anim_t, 0.9) / 0.9
		var hy: float = m.H - 330.0 + 150.0 * minf(u * 1.8, 1.0)
		for i in 5:
			m.draw_rect(Rect2(W / 2 - 3.0, m.H - 330.0 + i * 30.0, 6, 15), C_ICE)
		m.draw_texture_rect(pics.hand, Rect2(Vector2(W / 2 - 27.0, m._snap(hy)), pics.hand.get_size() * PX * 2.0), false)


## 死因：[發生什麼事, 為什麼, 下次怎麼做]。死掉當下寫在畫面中間，結算頁再寫一次
func _death_lines() -> Array:
	var r: Rules = m.rules
	match r.death:
		Rules.Death.CEILING:
			if r.stuck_level == r.on_level and r.stuck():
				if r.levels.gate[r.on_level] == Levels.Gate.WALL:
					return ["被天花板追上！", "太小隻，壓不碎磚塊", "下次先吃蛋糕變大"]
				if r.stuck_size > 1:
					return ["被天花板追上！", "太大隻，鑽不過縫", "下次快速往下滑，變小再鑽"]
				return ["被天花板追上！", "來不及走到縫", "下次早一點往箭頭走"]
			return ["被天花板追上！", "走太慢了", "下次早一點往下跳"]
		Rules.Death.BOTTOM:
			return ["摔出畫面了！", "掉太快", "下次等畫面跟上再跳"]
		Rules.Death.SPIKE:
			return ["踩到尖刺！", "最小隻，再受傷就結束", "下次先吃蛋糕補心"]
	return ["碰到怪物！", "最小隻，再受傷就結束", "下次先吃蛋糕補心"]


func death_text() -> String:
	var t := _death_lines()
	return t[0].trim_suffix("！") + "：" + t[1]


func draw_death() -> void:
	var t := _death_lines()
	var y: float = m._snap(m.H * 0.42)
	m.draw_rect(Rect2(0, y - 150.0, W, 372), C_BG)
	m.draw_rect(Rect2(0, y - 150.0, W, 6), C_RED)
	m.draw_rect(Rect2(0, y + 216.0, W, 6), C_RED)
	var hw: Vector2 = pics.heart_off.get_size() * PX * 1.5
	for i in Rules.SIZE_MAX:
		m.draw_texture_rect(pics.heart_off, Rect2(Vector2(m._snap(W / 2 + (i - Rules.SIZE_MAX / 2.0) * 60.0 + (60.0 - hw.x) / 2.0), y - 120.0), hw), false)
	var w: float = m.font.get_string_size(t[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 72).x
	m.draw_string(m.font, Vector2(m._snap(W / 2 - w / 2), y + 24.0), t[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 72, C_ORANGE)
	m._outlined(t[1], Vector2(W / 2, y + 102.0), C_TEXT)
	m._outlined(t[2], Vector2(W / 2, y + 168.0), C_GOLD)


## 左上角：幾顆心（就是大小）、沾到的特性、手上的能力。站在休息層上面時，畫面底寫三個能力做什麼
func draw_hud() -> void:
	var r: Rules = m.rules
	_draw_ceiling()
	if _hurt_t > 0.0:
		for box in [Rect2(0, m.ceiling_y, 24, m.H), Rect2(W - 24.0, m.ceiling_y, 24, m.H), Rect2(0, m.H - 24.0, W, 24)]:
			m.draw_rect(box, C_RED)
	if r.levels.learn and r.deepest < Levels.LEARN_END:
		_draw_lesson()
	var y: float = m._snap(m.ceiling_y + TILE + 12.0)
	# 地板鋪得滿，字和圖示後面墊底色才看得清楚
	var rows: int = (r.skills.size() + 7) / 8
	m.draw_rect(Rect2(TILE, y - 9.0, 213.0 if r.skills.size() <= 4 else 351.0, 48.0 + rows * 45.0), C_BG)
	var wide: float = maxf(m.font.get_string_size("%d 分" % r.score, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x, m.font.get_string_size("第 %d 樓" % (r.deepest + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x) + 24.0
	m.draw_rect(Rect2(W - TILE - wide, y - 9.0, wide, 96.0), C_BG)
	for i in Rules.SIZE_MAX:
		var on: bool = i < r.size or i == r.size and _lost_t > 0.0 and int(_lost_t * 12.0) % 2 == 0
		if r.size == 1 and i == 0 and int(m.anim_t * 8.0) % 4 == 0:      # 最後一顆一直閃
			on = false
		m.draw_texture_rect(pics.heart if on else pics.heart_off, Rect2(Vector2(TILE + 12.0 + i * 39.0, y), pics.heart.get_size() * PX), false)
	var x := TILE + 12.0 + Rules.SIZE_MAX * 39.0 + 9.0
	if Art.TRAITS.has(r.trait_now) and (r.trait_left == 0 or r.trait_left > 90 or r.trait_left / 8 % 2 == 0):
		m.draw_texture_rect(pics[Art.TRAITS[r.trait_now].id], Rect2(x, y, 24, 24), false)
		if r.trait_left > 0:
			m.draw_rect(Rect2(x - 6.0, y + 30.0, 36, 6), C_LOW)
			m.draw_rect(Rect2(x - 6.0, y + 30.0, m._snap(36.0 * r.trait_left / Rules.TRAIT_TICKS), 6), C_GOLD)
	for i in r.skills.size():
		var at := Vector2(TILE + 12.0 + (i % 8) * 42.0, y + 45.0 + (i / 8) * 45.0)
		m.draw_texture_rect(skill_tex[r.skills[i]], Rect2(at, Vector2(36, 36)), false)
		if r.has[r.skills[i] ^ 1]:
			m.draw_rect(Rect2(at + Vector2(0, 39), Vector2(36, PX)), C_GOLD)
	var next: int = r.deepest + 1
	if r.on_plat >= 0 and r.levels.is_rest(next) and not r.picked.has(next):
		_draw_panel(next)


func _draw_panel(k: int) -> void:
	var r: Rules = m.rules
	var ids := r.offers(k)
	var top: float = m._snap(m.H - 252.0)
	m.draw_rect(Rect2(24, top - 18.0, W - 48.0, 222), C_BG)
	m.draw_rect(Rect2(24, top - 18.0, W - 48.0, PX), C_TEXT)
	m.draw_rect(Rect2(24, top + 201.0, W - 48.0, PX), C_TEXT)
	var under := 0 if r.x < 9 * Levels.CELL_W else 1 if r.x < 19 * Levels.CELL_W else 2
	for i in 3:
		var y := top + i * 66.0
		if i == under:
			m.draw_rect(Rect2(30, y - 6.0, W - 60.0, 60), C_LOW)
		m.draw_texture_rect(skill_tex[ids[i]], Rect2(39, y + 6.0, 36, 36), false)
		var pair := _makes_pair(ids[i])
		m.draw_string(m.font, Vector2(90, y + 36.0), Art.SKILLS[ids[i]].text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, C_GOLD if pair else C_TEXT)
		if pair:
			m.draw_string(m.font, Vector2(612, y + 36.0), "一對", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, C_ORANGE)
