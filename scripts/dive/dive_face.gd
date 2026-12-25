extends RefCounted
## 吃塔怪怎麼畫：追人的臉、招式的預告、首領的臉。零件是分開的圖（tools/dive_art/beast.py），在這裡拼。
## v 是 dive_view.gd。圖的一點是 3 px，下面的數字乘 3 才是畫面。

const Art := preload("res://scripts/dive/dive_art.gd")
const Data := preload("res://scripts/dive/dive_data.gd")
const PX := 3.0
const X0 := 24.0
const EYES := [62, 162]


## 追人的臉。牙齒尖端剛好是會咬到的線
static func chase(v) -> void:
	var r = v.rules
	var b = r.beast
	if b.mode in [b.Mode.DIVE, b.Mode.AWAY]:
		return
	var py: float = v.top + b.y - r.cam
	if py < v.top - 6.0:
		return
	var mood: String = b.mood()
	var asleep: bool = b.mode == b.Mode.SLEEP
	var maw := 6.0
	var jit := 0.0
	var puff := false
	match b.mode:
		b.Mode.TELL:
			var k: float = clampf(b.t / 20.0, 0.0, 1.0)
			jit = 1.0 if b.t % 4 < 2 else -1.0
			if b.move == "lunge":
				maw = lerpf(6.0, 34.0, k)
			elif b.move == "spit":
				puff = true
			elif b.move == "tongue":
				maw = lerpf(6.0, 20.0, k)
			else:
				maw = lerpf(6.0, 26.0, k)
		b.Mode.LUNGE:
			maw = 34.0 if v.shut_t <= 0.0 else 2.0
			jit = 1.0 if b.t % 6 < 3 else 0.0
		b.Mode.BITE:
			maw = 0.0 if b.t <= b.BITE_HOLD + 4 else 10.0
			jit = 1.0 if b.t < b.BITE_HOLD and b.t % 4 < 2 else 0.0
		b.Mode.TONGUE:
			maw = 20.0
		b.Mode.INHALE:
			maw = 30.0 + sin(v.t * 30.0) * 2.0
	if b.active() and b.stun <= 0 and r.gap() < 190.0 and b.mode != b.Mode.TONGUE:      # 快咬到了：嘴張大、發抖
		maw = maxf(maw, lerpf(34.0, 12.0, clampf((r.gap() - 60.0) / 130.0, 0.0, 1.0)))
		jit = 1.0 if int(v.t * 30.0) % 2 else -1.0
	if v.shut_t > 0.0:          # 咬空，牙齒喀一聲合上
		maw = 0.0
	if b.chew > 0 and r.gap() >= 190.0 and v.shut_t <= 0.0:
		maw = 4.0 + absf(sin(b.chew * 0.5)) * 9.0
	if b.stun > 0:
		maw = 12.0
	if b.mode == b.Mode.BLOCKED and b.t % 74 < 10:
		jit = 1.0
	if asleep:
		maw = 5.0 + sin(v.t * 1.6) * 2.0
	var y := Art.snap(py) - (30.0 + 54.0 + roundf(maw)) * PX + jit * PX
	var x := X0
	# 身體往上補滿
	var up := y
	while up > v.top - 200.0:
		up -= 64.0 * PX
		Art.put(v, "beast_skin", Vector2(x, up))
	if maw > 7.0:
		var c := Art.C_INK
		Art.box(v, Rect2(x, y + 62.0 * PX, 224.0 * PX, (maw + 2.0) * PX), c)
		if r.area() == 2:       # 吞了岩漿，嘴裡發亮
			Art.box(v, Rect2(x, y + (64.0 + maw * 0.45) * PX, 224.0 * PX, maw * 0.55 * PX), Art.C_HURT)
			Art.box(v, Rect2(x, y + (64.0 + maw * 0.75) * PX, 224.0 * PX, maw * 0.25 * PX), Art.C_MOB)
		Art.put(v, "beast_back_teeth", Vector2(x, y + 62.0 * PX))
	if b.tongue > 0.0:
		tongue_down(v, X0 + b.aim, y + 70.0 * PX, py + b.tongue)
	Art.put(v, "beast_head_puff" if puff else "beast_head", Vector2(x, y))
	eyes(v, x, y, mood, asleep, b)
	if r.area() >= 1:
		Art.put(v, "beast_gears", Vector2(x + 37 * PX, y - 18 * PX))
	Art.put(v, "beast_jaw", Vector2(x, Art.snap(py) - 30.0 * PX + jit * PX))
	if v.flash_t > 0.0:
		Art.put(v, "Wbeast_head", Vector2(x, y))
	# 扒著牆的手，左右輪流
	var pace: float = 0.0 if asleep or b.stun > 0 else v.t * (5.0 + b.anger * 0.03 + (4.0 if b.mode == b.Mode.LUNGE else 0.0))
	for i in 2:
		var up_i := int(pace * 2.0 + i) % 2
		var hy: float = y + (30.0 + (10.0 if up_i == 1 else 0.0)) * PX
		Art.put(v, "beast_claw_%d" % up_i, Vector2(x if i == 0 else x + 190 * PX, hy), PX, i == 1)
	if asleep:
		for i in 3:             # 打呼
			var k := fposmod(v.t * 0.5 + i * 0.33, 1.0)
			var q := Vector2(X0 + 392.0 + k * 60.0, py + 60.0 - k * 40.0 + i * 3.0)
			v.outlined("z", q, Art.C_TEXT)
	elif b.anger > 66.0 and b.stun <= 0:      # 鼻孔冒煙
		for i in 6:
			var k := fposmod(v.t * 1.4 + i * 0.17, 1.0)
			Art.dot(v, Vector2(X0 + (101.0 if i % 2 == 0 else 123.0) * PX + (-1 if i % 2 == 0 else 1) * k * 60.0, y + 48.0 * PX - k * 24.0), 12.0 - k * 6.0, Art.C_DIM if i % 3 else Art.C_TEXT)
	tells_front(v, py)
	if b.mode == b.Mode.BLOCKED or not r.rest.is_empty() and r.rest.closed and not r.rest.boss:
		gate(v)


static func eyes(v, x: float, y: float, mood: String, asleep: bool, b) -> void:
	var r = v.rules
	var st: String = "hurt" if asleep and false else mood
	if b.mode == b.Mode.TELL and b.move != "":
		st = "wide" if b.t < 12 else mood
	for i in 2:
		var ex: float = x + (EYES[i] - 23) * PX
		var ey := y + 15.0 * PX
		if asleep:              # 閉眼：眼皮整片蓋下來
			Art.put(v, "beast_eye_shut", Vector2(ex, ey), PX, i == 1)
			continue
		Art.put(v, "beast_eye_" + st, Vector2(ex, ey), PX, i == 1)
		if st in ["hurt", "dizzy"]:
			continue
		var c := Vector2(x + EYES[i] * PX, y + 32.0 * PX)
		var look: Vector2 = v.at(Vector2(r.x, r.feet)) - c
		look = Vector2(clampf(look.x * 0.09, -30.0, 30.0), clampf(look.y * 0.03, -6.0, 15.0))
		if b.mode == b.Mode.TELL and b.move == "lunge":
			look = Vector2(0, 15)
		Art.mid(v, "beast_pupil_thin" if st == "mad" else "beast_pupil", c + look)
		if st in ["angry", "mad", "normal"]:
			Art.put(v, "beast_brow_%s" % ("calm" if st == "normal" else st), Vector2(x + (EYES[i] - 27) * PX, y + (3.0 if st == "normal" else 5.0) * PX), PX, i == 1)


static func tongue_down(v, x: float, from: float, to: float) -> void:
	var y := from
	while y < to - 40.0:
		Art.put(v, "beast_tongue", Vector2(x - 27.0, y))
		y += 24.0
	Art.stand(v, "beast_tongue_tip", Vector2(x, to))


## 畫在怪後面的預告：口水線、磚頭落點、風
static func tells_behind(v) -> void:
	var r = v.rules
	var b = r.beast
	if r.boss != null:
		return
	if b.mode == b.Mode.TELL and b.move == "tongue":
		var lock: bool = b.t >= b.TELL.tongue - b.LOCK
		var x := X0 + float(b.aim)
		if lock:                # 鎖定：整條線亮起來
			for s in [-27.0, 24.0]:
				Art.box(v, Rect2(Art.snap(x + s), v.top, PX, v.H), Art.C_MOB if b.t % 4 < 2 else Art.C_GOLD)
		for i in 9:
			var y: float = v.top + fposmod(v.t * 620.0 + i * 150.0, v.H)
			Art.mid(v, "drop", Vector2(x + (i % 3 - 1) * 12.0, y))
	elif b.pull > 0.0:
		for i in 26:
			var x := X0 + fmod(i * 97.0 + 20.0, Data.WIDTH)
			var y: float = v.H - fposmod(v.t * (900.0 + i % 4 * 160.0) + i * 211.0, v.H + 200.0)
			Art.box(v, Rect2(Art.snap(x), Art.snap(y), PX, 60 + i % 3 * 24), Art.C_DIM if i % 2 else Art.C_STONE)


static func tells_front(v, py: float) -> void:
	var b = v.rules.beast
	if b.mode == b.Mode.TELL and b.move == "spit" and b.t % 12 < 8:
		for d in b.drops:
			Art.stand(v, "warn", Vector2(X0 + d, maxf(py, v.top) + 84.0), false, PX * 2)


static func gate(v) -> void:
	var y: float = v.at_px(Vector2(0, v.gate_y())).y
	for c in 14:
		for i in 2:
			Art.put(v, "gate", Vector2(X0 + c * 48.0, y - 96 + i * 48))
		Art.put(v, "gate_tip", Vector2(X0 + c * 48.0, y))


## 牠從背景跳下去：一片黑影往下掉
static func dive(v) -> void:
	var b = v.rules.beast
	var k: float = b.t / 58.0
	if k > 1.25:
		return
	var y := Art.snap(v.top - 420.0 + (v.H + 420.0) * k * k)
	var dark := Color("29366f") if v.area_now == 0 else (Color("257179") if v.area_now == 1 else Color("5d275d"))
	Art.put(v, "beast_skin", Vector2(X0, y - 192.0), PX, false, dark)
	Art.put(v, "Wbeast_head", Vector2(X0, y), PX, false, dark)
	Art.put(v, "Wbeast_jaw", Vector2(X0, y + 180.0), PX, false, dark)


# ---------- 首領 ----------

static func boss(v) -> void:
	var r = v.rules
	var b = r.boss
	var M = b.Mode
	var y: float = Art.snap(v.top + b.y - r.cam)
	var give: int = r.tick - b.stomp_t
	if give < 8:                # 被踩：整張臉往下沉一下
		y += (8 - give) * 1.5
	var jit := 0.0
	if r.tick - b.hit_t < 3 and b.mode != M.DYING:     # 被射到就抖一下
		jit = PX if r.tick % 2 else -PX
	if b.mode == M.TELL or b.mode == M.DYING:
		jit = PX if b.t % 4 < 2 else -PX
	var x := X0 + jit
	var state := "open" if b.mode == M.OPEN else ("tell" if b.mode in [M.TELL, M.DIZZY, M.DYING] else "shut")
	var id := "boss_" + state
	if state == "open" and b.area == 2:
		id = "boss_open_hot"
	if v.flash_t > 0.0:
		id = "Wboss_" + state
	# 張嘴時舌頭從裡面伸出來
	_boss_tells(v, b, y)
	var low := y + 72.0 * PX
	while low < v.H:
		Art.put(v, "beast_skin", Vector2(x, low))
		low += 64.0 * PX
	Art.put(v, id, Vector2(x, y))
	if b.tongue > 0.0:
		var tx: float = X0 + b.aim
		var ty: float = y - b.tongue
		var q := y + 90.0
		while q > ty + 40.0:
			Art.put(v, "beast_tongue", Vector2(tx - 27.0, q))
			q -= 24.0
		Art.stand(v, "beast_tongue_tip", Vector2(tx, ty + 60.0))
	for i in 2:
		var cx: float = [28.0, 196.0][i]
		var st := "hurt"
		if b.mode == M.OPEN and b.eyes[i]:
			st = "mad" if b.angry() else "angry"
		elif b.mode == M.DIZZY:
			st = "dizzy"
		elif b.mode == M.TELL:
			st = "wide"
		elif b.mode == M.ENTER:
			st = "angry"
		elif b.mode == M.SHUT:
			st = "calm"
		var p := Vector2(x + (cx - 23.0) * PX, y + 12.0 * PX)
		Art.put(v, "beast_eye_" + st, p, PX, i == 1)
		if not st in ["hurt", "dizzy"]:
			var c := Vector2(x + cx * PX, y + 29.0 * PX)
			var look: Vector2 = v.at(Vector2(r.x, r.feet)) - c
			Art.mid(v, "beast_pupil_thin" if st == "mad" else "beast_pupil", c + Vector2(clampf(look.x * 0.06, -24.0, 24.0), clampf(look.y * 0.02, -15.0, 3.0)))
	if not b.claw.is_empty():
		var left: bool = b.claw.side == 0
		var k: int = b.claw.t
		var out := 0.0          # 爪子伸出牆多遠
		if k < b.CLAW_TELL:
			out = 44.0 + (6.0 if k % 6 < 3 else 0.0)
			for i in 3:
				var ax := X0 + (30.0 + i * 54.0 if left else Data.WIDTH - 30.0 - i * 54.0)
				if k / 6 % 2 == 0:
					Art.stand(v, "warn", Vector2(ax, y - 60.0), false, PX * 2)
		else:
			out = b.CLAW_FAR + 20.0 if k < b.CLAW_TELL + 16 else lerpf(b.CLAW_FAR + 20.0, -40.0, clampf((k - b.CLAW_TELL - 16) / 16.0, 0.0, 1.0))
		var rise: float = clampf((k - b.CLAW_TELL) / 14.0, 0.0, 1.0)
		var cy: float = y - 90.0 - rise * 300.0
		for i in (3 if k >= b.CLAW_TELL else 1):
			var s := Art.size("beast_claw_1") * PX
			var px: float = X0 + out - s.x if left else X0 + Data.WIDTH - out
			Art.put(v, "beast_claw_1", Vector2(px, cy + i * 96.0), PX, not left)
	if b.area == 1 and b.mode != b.Mode.ENTER and b.mode != b.Mode.DYING:       # 大鐘擺
		var piv := Vector2(X0 + Data.WIDTH / 2.0, y - b.PIVOT)
		var bob: Vector2 = Vector2(X0, y - b.y) + b.ball()
		for i in 38:
			var q := piv.lerp(bob, i / 38.0)
			Art.dot(v, q, 9.0, Art.C_GOLD if i % 2 else Art.C_MOB)
		Art.mid(v, "gear_%d" % (int(v.t * 4.0) % 2), piv)
		Art.mid(v, "bob", bob)
	if b.hot >= 0:              # 半邊臉冒煙、燒起來
		var hx: float = X0 + (0.0 if b.hot == 0 else Data.WIDTH / 2.0)
		var on: bool = b.hot_t >= b.HOT_TELL
		for i in 14:
			var fx := hx + 12.0 + i * 24.0
			var up := 21.0 + absf(sin(v.t * 9.0 + i * 1.7)) * (45.0 if on else 15.0)
			if on:
				Art.box(v, Rect2(Art.snap(fx - 9.0), Art.snap(y - up + 12.0), 21.0, Art.snap(up)), Art.C_HURT)
				Art.box(v, Rect2(Art.snap(fx - 6.0), Art.snap(y - up * 0.7 + 12.0), 15.0, Art.snap(up * 0.7)), Art.C_MOB)
				Art.box(v, Rect2(Art.snap(fx - 3.0), Art.snap(y - up * 0.4 + 12.0), 9.0, Art.snap(up * 0.4)), Art.C_GOLD)
			else:
				Art.dot(v, Vector2(fx, y - fposmod(v.t * 90.0 + i * 37.0, 80.0)), 12.0 if i % 2 else 9.0, Art.C_DIM if i % 3 else Art.C_STONE)
		if not on and b.hot_t / 6 % 2 == 0:
			for i in 3:
				Art.stand(v, "warn", Vector2(hx + 70.0 + i * 98.0, y - 60.0), false, PX * 2)
	for o in b.orbs:            # 牆上要射的地方
		var oy: float = y - b.y + o.h
		var ox := X0 if o.left else X0 + Data.WIDTH
		var d := 1.0 if o.left else -1.0
		var k: float = o.t / float(b.ORB_TELL)
		for i in 5:
			var w := Art.snap(9.0 + i * 6.0)
			Art.box(v, Rect2(Art.snap(ox + d * (36.0 - i * 6.0) - (0.0 if o.left else 6.0)), Art.snap(oy - w / 2.0), 6, w), Art.C_HURT if o.t / 5 % 2 else Art.C_MOB)
		Art.box(v, Rect2(X0, Art.snap(oy), Data.WIDTH * k if o.left else Data.WIDTH, PX), Art.C_MOB) if o.left else Art.box(v, Rect2(X0 + Data.WIDTH * (1.0 - k), Art.snap(oy), Data.WIDTH * k, PX), Art.C_MOB)
	for g in b.gears:
		Art.mid(v, "gear_%d" % (int(v.t * 12.0) % 2), Vector2(X0 + g[0], y - 21.0))
	# 指給人看：閉嘴踩哪裡都行、張嘴時眼睛可以踩
	if b.round_n <= 1 and b.area == 0 and int(v.t * 3.0) % 2 == 0:
		if b.mode == M.SHUT and b.t > 10:
			for cx in [84.0, 336.0, 588.0]:
				Art.stand(v, "arrow", Vector2(X0 + cx, y - 30.0), false, PX * 2)
		elif b.mode == M.OPEN:
			for i in 2:
				if b.eyes[i]:
					Art.stand(v, "arrow", Vector2(X0 + [84.0, 588.0][i], y - 30.0), false, PX * 2)


static func _boss_tells(v, b, y: float) -> void:
	var M = b.Mode
	if b.mode == M.OPEN and b.move == "tongue":
		var c: int = b.t % 74
		if c < 44:
			var x := X0 + float(b.aim)
			if c >= 26:
				for s in [-33.0, 30.0]:
					Art.box(v, Rect2(Art.snap(x + s), v.top, PX, y - v.top), Art.C_MOB if c % 4 < 2 else Art.C_GOLD)
			for i in 7:
				Art.mid(v, "drop", Vector2(x + (i % 3 - 1) * 12.0, y - fposmod(v.t * 620.0 + i * 130.0, y - v.top)))
	for p in b.pillars:
		var x := X0 + float(p[0])
		var on: int = b.age - p[1]
		if on < 0:
			for i in 8:
				Art.dot(v, Vector2(x + sin(v.t * 8.0 + i) * 24.0, y - fposmod(v.t * 260.0 + i * 70.0, 560.0)), 12.0 if i % 2 else 9.0, Art.C_DIM if i % 3 else Art.C_STONE)
			if on > -20:
				for s in [-36.0, 33.0]:
					Art.box(v, Rect2(Art.snap(x + s), v.top, PX, y - v.top), Art.C_MOB if on % 4 < -1 else Art.C_GOLD)
		else:
			var w := 36.0 if on < 26 else 18.0
			Art.box(v, Rect2(Art.snap(x - w), v.top, w * 2.0, y - v.top + 30.0), Art.C_HURT)
			Art.box(v, Rect2(Art.snap(x - w * 0.75), v.top, Art.snap(w * 0.75) * 2.0, y - v.top + 30.0), Art.C_MOB)
			Art.box(v, Rect2(Art.snap(x - w * 0.42), v.top, Art.snap(w * 0.42) * 2.0, y - v.top + 30.0), Art.C_GOLD)
			for i in 12:
				Art.dot(v, Vector2(x + sin(i * 2.3 + v.t * 20.0) * w, y - fposmod(v.t * 1400.0 + i * 90.0, y - v.top)), 12.0, Art.C_TEXT if i % 2 else Art.C_GOLD)
	if b.suck > 0.0:
		for i in 26:
			var u := fmod(i * 97.0 + 20.0, Data.WIDTH)
			var yy: float = fposmod(v.t * (900.0 + i % 4 * 160.0) + i * 211.0, y - v.top)
			var k := yy / maxf(1.0, y - v.top)
			Art.box(v, Rect2(Art.snap(X0 + lerpf(u, Data.WIDTH / 2.0, k * 0.6)), Art.snap(v.top + yy - 40.0), PX, 54), Art.C_DIM if i % 2 else Art.C_STONE)
