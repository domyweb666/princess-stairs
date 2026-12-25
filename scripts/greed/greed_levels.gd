extends RefCounted
## 貪心構築灰盒：樓層長什麼樣。第 1 到 10 層是寫死的腳本（每一局都一樣），
## 祭壇下面兩層照拿到的詞條排，其他用亂數從幾種排法裡抽，抽到「沒有安全路」就重抽。
## 座標：x 0 到 672（兩面牆之間），y 往下變大，單位是畫面像素。

enum Kind { STONE, BRITTLE, SPIKE, SPRING, ALTAR }
enum Relic { WALLET, WALKER, REFRACT, HEAL, SHIELD, SLOW }   # 前三個是詞條，後三個是詞條拿完之後的補給
enum Loot { COIN, CHEST, GEM }

const W := 672.0
const HALF := 14.0              # 公主半寬
const SLAB := 26.0              # 平台厚度
const ALTAR_ROW := 10           # 腳本裡祭壇在第幾層
const LEDGE := 90.0             # 高台比那一層高多少
const STEER := 110.0            # 掉一層的時間裡，保守估計橫向走得了多遠


class Plat:
	var id: int
	var row: int
	var kind: int
	var was: int = -1           # 被彈性折射改掉之前是什麼
	var x0: float
	var x1: float
	var y: float
	var step_t: int = -1        # 碎板第幾拍被踩
	var broken: bool = false
	var used: bool = false      # 彈簧第一次彈過了、祭壇選過了
	var bounces: int = 0
	func mid() -> float:
		return (x0 + x1) / 2.0


class Item:
	var row: int
	var kind: int
	var x: float
	var y: float
	var taken: bool = false


var cfg: Dictionary
var rng := RandomNumberGenerator.new()
var rows: Array = [null]        # rows[n] = {"plats": [Plat], "items": [Item]}，從第 1 層開始
var next_id := 0
var next_altar: int = ALTAR_ROW
var last_shape := ""


func _init(c: Dictionary, run_seed: int) -> void:
	cfg = c
	rng.seed = run_seed
	_script()


func y_of(row: int) -> float:
	return cfg.first_y + (row - 1) * cfg.gap


func count() -> int:
	return rows.size() - 1


## 生到第 row 層；碰到還沒選的祭壇就停，祭壇下面要等選完才知道
func ensure(row: int) -> void:
	while count() < row and next_altar > count():
		if count() + 1 == next_altar:
			_push([[Kind.ALTAR, 0, 672]])
			return
		_push_random()


func altar_open() -> bool:
	return count() == next_altar


## 祭壇選完：下面先排剛拿到的詞條用得上的平台，再接亂數樓層
func after_altar(got: Array, px: float, hp: int) -> void:
	next_altar = count() + int(cfg.altar_every) + rng.randi_range(0, int(cfg.altar_jitter))
	var first := true
	for r in got:
		if r <= Relic.REFRACT:
			_combo(r, px if first else W / 2.0, hp)
			first = false


func _add(row: int, spec: Array) -> Plat:
	var p := Plat.new()
	p.id = next_id
	next_id += 1
	p.row = row
	p.kind = spec[0]
	p.x0 = spec[1]
	p.x1 = spec[2]
	p.y = y_of(row) - (spec[3] if spec.size() > 3 else 0.0)
	return p


## spec：[種類, 左, 右, 比這一層高多少（可省略）]；coins：[x, 離平台多高]；chest 一樣
func _push(specs: Array, coins: Array = [], chests: Array = [], gems: Array = []) -> void:
	var row := count() + 1
	var plats := []
	for s in specs:
		plats.append(_add(row, s))
	var items := []
	for list in [[Loot.COIN, coins], [Loot.CHEST, chests], [Loot.GEM, gems]]:
		for c in list[1]:
			var it := Item.new()
			it.row = row
			it.kind = list[0]
			it.x = c[0]
			it.y = y_of(row) - c[1]
			items.append(it)
	rows.append({"plats": plats, "items": items})


## 前 30 秒：每個人第一局都看到同樣的東西
func _script() -> void:
	const S := Kind.STONE
	_push([[S, 0, 580]])                                                    # 1 從左邊走到右邊
	_push([[S, 92, 672]])                                                   # 2
	_push([[S, 0, 580]], [[470, 40]])                                       # 3 第一顆金幣
	_push([[S, 0, 270], [S, 402, 672]])                                     # 4 中間的洞把人帶到正中央
	_push([[S, 236, 436]])                                                  # 5 站在這裡做選擇
	_push([[S, 82, 336], [Kind.SPIKE, 336, 590]], [[430, 40], [495, 40], [560, 40]])   # 6 左邊保血，右邊掉血換三枚金幣
	_push([[S, 0, 480], [Kind.SPRING, 556, 672]])                           # 7 彈簧在刺板那一側的正下方
	_push([[S, 82, 672]])                                                   # 8
	_push([[S, 0, 560], [Kind.BRITTLE, 560, 672]])                          # 9 祭壇上面先讓人安全地踩一次碎板
	_push([[Kind.ALTAR, 0, 672]])                                          # 10


## 祭壇下面兩層：正好用得上剛拿的詞條。px 是公主現在的位置（祭壇一消失就直直掉下去）
func _combo(relic: int, px: float, hp: int) -> void:
	const S := Kind.STONE
	match relic:
		Relic.WALLET:
			var c := clampf(px, 200, W - 200)
			if hp <= 1:             # 只剩一格血：腳下給石板，刺板放旁邊，要不要踩自己決定
				var side := 1.0 if c < W / 2.0 else -1.0
				var a := c + side * 130.0
				_push([[S, c - 110, c + 110], [Kind.SPIKE, minf(a, a + side * 150), maxf(a, a + side * 150)]])
			else:
				var specs := [[Kind.SPIKE, c - 105, c + 105]]
				if c - 105 - 50 >= 90:
					specs.append([S, 0, c - 155])
				if W - (c + 155) >= 90:
					specs.append([S, c + 155, W])
				_push(specs)
			_push([[Kind.SPIKE, 82, 300], [S, 372, 590]], [[150, 40], [230, 40]])
		Relic.WALKER:
			var c := clampf(px, 60, W - 60)
			var specs := []
			var x := c
			while x - 60 >= 0:
				specs.append([Kind.BRITTLE, x - 60, x + 60])
				x -= 170
			x = c + 170
			while x + 60 <= W:
				specs.append([Kind.BRITTLE, x - 60, x + 60])
				x += 170
			_push(specs)
			_push([[Kind.BRITTLE, 40, 170], [Kind.BRITTLE, 271, 401], [Kind.BRITTLE, 502, 632]])
		Relic.REFRACT:
			var c := clampf(px, 130, W - 130)
			var specs := [[Kind.SPRING, c - 120, c + 120]]
			if c - 120 - 60 >= 90:
				specs.append([S, 0, c - 180])
			if W - (c + 180) >= 90:
				specs.append([S, c + 180, W])
			_push(specs)
			_push([[S, 0, 110], [Kind.SPIKE, 160, 512], [S, 562, 672]])
			_push([[Kind.SPIKE, 70, 300], [S, 372, 602]])
			return


func _push_random() -> void:
	var prev: Dictionary = rows[count()]
	for i in 40:
		var pick := _shape(count() + 1)
		if pick.name == last_shape and i < 20:
			continue
		if _passable(prev, pick.plats):
			last_shape = pick.name
			_push(pick.plats, pick.coins, pick.chests, pick.gems)
			return
	last_shape = "wide"
	_push([[Kind.STONE, 60, W - 60]])


## 每一塊平台都至少有一邊走出去之後，掉一層的時間內碰得到不是刺的平台
func _passable(prev: Dictionary, next: Array) -> bool:
	for p: Plat in prev.plats:
		var ok := false
		for side in [-1, 1]:
			var edge: float = p.x0 if side < 0 else p.x1
			var from: float = edge + side * HALF
			if from < HALF or from > W - HALF:
				continue
			var blocked := false
			for q: Plat in prev.plats:
				if q != p and from + HALF > q.x0 and from - HALF < q.x1:
					blocked = true
			if blocked:
				continue
			var lo: float = from - (STEER if side < 0 else 20.0)
			var hi: float = from + (STEER if side > 0 else 20.0)
			for s in next:
				if s[0] != Kind.SPIKE and s.size() < 4 and minf(hi, s[2]) - maxf(lo, s[1]) > 24.0:
					ok = true
		if not ok and p.kind != Kind.SPIKE:
			return false
	return true


func _shape(row: int) -> Dictionary:
	var deep := clampf((row - 13) / 32.0, 0.0, 1.0)     # 0 = 剛離開腳本，1 = 第 45 層以後
	var bag := {"wide": lerpf(2.0, 0.2, deep), "fork": 3.0, "isles": 3.0, "brittles": lerpf(2.0, 3.0, deep),
		"spring": 2.2, "wall": lerpf(0.4, 3.0, deep), "narrow": lerpf(0.0, 3.0, deep)}
	var total := 0.0
	for k in bag:
		total += bag[k]
	var r := rng.randf() * total
	var shape := "wide"
	for k in bag:
		r -= bag[k]
		if r <= 0.0:
			shape = k
			break
	var j := func(a: float) -> float: return rng.randf_range(-a, a)
	const S := Kind.STONE
	const X := Kind.SPIKE
	const B := Kind.BRITTLE
	var soft: int = B if rng.randf() < lerpf(0.15, 0.6, deep) else S     # 越下面，安全的那塊越常是碎板
	var plats := []
	match shape:
		"wide":
			plats = [[S, 0, 540 + j.call(40)]]
		"fork":
			var m: float = 336 + j.call(50)
			plats = [[soft, 82, m], [X, m, 590]]
		"isles":
			plats = [[soft, 20, 200 + j.call(25)], [X, 262, 430], [S, 492 + j.call(20), 660]]
		"brittles":
			plats = [[B, 30 + j.call(20), 180], [B, 262, 410 + j.call(20)], [B, 492, 642]]
			if deep > 0.3 and rng.randf() < 0.5:
				plats[1][0] = X
		"spring":
			# 彈簧旁邊有一塊走不上去的高台，彈起來才踩得到
			var a: float = 290 + j.call(28)
			plats = [[Kind.SPRING, a, a + 150], [X if rng.randf() < 0.3 + 0.4 * deep else S, 40, a - 80], [S, a + 224, a + 334, LEDGE]]
		"wall":
			var w: float = lerpf(200, 130, deep)
			plats = [[X, 0, W - w - 62], [soft, W - w, W]]
		"narrow":
			var c: float = 336 + j.call(90)
			var h: float = lerpf(75, 55, deep)
			plats = [[X, 30, c - h - 48], [soft, c - h, c + h], [X, c + h + 48, 642]]
	if rng.randf() < 0.5:
		for s in plats:
			var t: float = W - s[1]
			s[1] = W - s[2]
			s[2] = t
	# 刺板上面幾乎都有東西，其他平台偶爾才有
	var coins := []
	var chests := []
	var gems := []
	for s in plats:
		var mid: float = (s[1] + s[2]) / 2.0
		if s[0] == X:
			var roll := rng.randf()
			if roll < 0.12:
				chests.append([mid, 40])
			elif roll < 0.45:
				gems.append([mid, 40])
			elif roll < 0.95:
				var n := clampi(int((s[2] - s[1]) / 75.0), 1, 3)
				for i in n:
					coins.append([mid + (i - (n - 1) / 2.0) * 62.0, 40])
		elif s[0] == Kind.SPRING:
			pass
		elif s.size() > 3:
			if rng.randf() < 0.2:
				chests.append([mid, 26 + LEDGE])
			else:
				for i in 2:
					coins.append([mid + (i - 0.5) * 50.0, 24 + LEDGE])
		elif rng.randf() < 0.05:
			coins.append([mid, 40])
	return {"name": shape, "plats": plats, "coins": coins, "chests": chests, "gems": gems}
