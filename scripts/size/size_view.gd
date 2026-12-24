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
const SCALES := [3.0, 2.0, 3.0, 4.0, 5.0]        # 大小 -> 公主放大幾倍（整數倍，像素才不會糊）
const POP_TIME := 0.36                           # 變大變小時新舊大小交替閃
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
var _seen_seal := false


func _init(main: Node2D) -> void:
	m = main
	skill_tex = Art.load_skills()
	for n in ["cake", "skirt", "layer", "layer_off", "buddy_0", "buddy_1", "trait_spring", "trait_spike", "trait_ice", "ice"]:
		pics[n] = Art.tex(n)


func reset() -> void:
	shed = false
	_pop_t = 0.0
	_size = m.rules.size
	_old_size = _size
	_trail.clear()
	_seen_seal = false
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
	if not _seen_seal and r.size == 2 and r.levels.sealed.has(r.deepest + 1):
		_seen_seal = true
		m._hint("seal", "縫太窄！往下滑，變小鑽過去")
	if r.plunging() and r.tick % 2 == 0:
		m._burst(m._player_screen() - Vector2(0, r.body() / SUB), C_ORANGE, 2, 60.0, 0.0, PX * 2)


func frame(delta: float) -> void:
	_pop_t = maxf(0.0, _pop_t - delta)
	var show_old := _pop_t > 0.0 and int(_pop_t * 16.0) % 2 == 1
	m.sprite.scale = Vector2.ONE * SCALES[_old_size if show_old else _size]


func _say(text: String, sec: float = 1.6) -> void:
	m.lbl_pickup.text = text
	m.pickup_t = sec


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
			_pop("變大！" if r.size < Rules.SIZE_MAX else "最大！")
			if r.size == Rules.CRUSH_SIZE:
				m._hint("crush", "夠大了！站著會壓碎地板")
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
		"squeeze":
			m.audio.play("gem", 1.5)
			_pop("鑽縫 +%d" % Rules.PT_SQUEEZE, C_ICE)
		"ouch":
			m.audio.play("hit")
			m.shake = 12.0
			m._burst(_middle(), C_SKIRT, 14, 260.0, 900.0, PX * 2)
			_say("還剩 %d 層裙子" % r.size if r.size > 1 else "最小了！再被刺到就結束")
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
			if r.cracks.has(p):
				_draw_crack(p, y)
		_draw_slits(k, y)
		if lv.cake_x[k] >= 0 and not r.cake_taken.has(k):
			_tex_at(pics.cake, Vector2(m._sx(lv.cake_x[k]), y - (PX if int(m.anim_t * 3.0 + k) % 2 == 0 else 0.0)))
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


## 窄縫下面畫往下的小箭頭：現在鑽得過就亮
func _draw_slits(k: int, y: float) -> void:
	var r: Rules = m.rules
	var lv: Levels = r.levels
	for p in range(lv.plat_first[k], lv.plat_first[k] + lv.plat_count[k] - 1):
		if r.smashed.has(p) or r.smashed.has(p + 1) or lv.plat_left[p + 1] - lv.plat_right[p] != Levels.CELL_W:
			continue
		var cx: float = m._snap(m._sx(lv.plat_right[p] + Levels.CELL_W / 2))
		var bob := PX if int(m.anim_t * 4.0) % 2 == 0 else 0.0
		for i in 3:
			m.draw_rect(Rect2(cx - 7.5 + i * PX, y + 33.0 + i * PX + bob, 15.0 - i * 6.0, PX), C_ICE if r.size == 1 else C_STONE)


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
	if r.size == 1 and r.knock_level < 0:
		m._outlined("×%d" % Rules.SMALL_MULT, at - Vector2(0, r.body() / SUB + 9.0), C_ICE)
	m._draw_rings()
	for w in m.pops:
		m._outlined(w.text, w.p, w.col)


## 左上角：幾層裙子、沾到的特性、手上的能力。站在休息層上面時，畫面底寫三個能力做什麼
func draw_hud() -> void:
	var r: Rules = m.rules
	var y: float = m._snap(m.ceiling_y + TILE + 12.0)
	# 地板鋪得滿，字和圖示後面墊底色才看得清楚
	var rows: int = (r.skills.size() + 7) / 8
	m.draw_rect(Rect2(TILE, y - 9.0, 213.0 if r.skills.size() <= 4 else 351.0, 48.0 + rows * 45.0), C_BG)
	var wide: float = maxf(m.font.get_string_size("%d 分" % r.score, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x, m.font.get_string_size("第 %d 樓" % (r.deepest + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x) + 24.0
	m.draw_rect(Rect2(W - TILE - wide, y - 9.0, wide, 96.0), C_BG)
	for i in Rules.SIZE_MAX:
		m.draw_texture_rect(pics["layer" if i < r.size else "layer_off"], Rect2(TILE + 12.0 + i * 39.0, y + 9.0, 33, 15), false)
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
