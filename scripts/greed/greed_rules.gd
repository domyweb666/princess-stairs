extends RefCounted
## 貪心構築灰盒：一局的全部規則，不碰畫面，畫面和模擬玩家都呼叫它。
## 每秒 60 拍，每拍 step(方向)：-1 左、0 不動、1 右。數值全在 data/greed.json。

const Levels := preload("res://scripts/greed/greed_levels.gd")
const K := Levels.Kind
const Relic := Levels.Relic
const Loot := Levels.Loot
enum Phase { PLAY, ALTAR, DEAD }
enum Cause { SPIKE, CEILING }

const W := Levels.W
const HALF := Levels.HALF
const PLAY_H := 1256.0
const BODY := 48.0
const TEETH := 24.0             # 天花板尖刺多長
const RECOIL := 5.0             # 頂到天花板後，它每拍退多少

var cfg: Dictionary
var levels: Levels
var phase := Phase.PLAY
var tick := 0
var x := 60.0
var feet := 0.0
var vx := 0.0
var vy := 0.0
var face := 1
var on: Levels.Plat = null
var cam := 0.0                  # 天花板（畫面頂端）的世界座標
var hold := 0                   # 天花板還要停幾拍
var recoil := 0
var ceil_free := 0              # 第幾拍之後才會再被天花板扣血
var hp := 3
var max_hp := 3
var shields := 0
var coins := 0
var earned := 0
var safe := 0                   # 無敵剩幾拍
var stun := 0                   # 硬直剩幾拍
var bite_t := 0                 # 站在刺上，第幾拍會再被扎
var freeze := 0                 # 停格剩幾拍
var floor_n := 0                # 到過第幾層
var relics: Array = []
var dash := false               # 極限離地之後，落地前橫向比較快
var slow := 0                   # 買過幾次「天花板變慢」
var chain := 0                  # 連續幾次極限離地
var press_t := -99              # 上一次「新按下」方向是第幾拍
var last_dir := 0
var ghost := -1                 # 正在穿過的平台（被天花板壓下去）
var pending: Array = []         # 踩過、還沒碎的碎板
var late := 0                   # 站著塌掉之後，還有幾拍可以補按方向
var late_from := Vector2.ZERO
var hits: Array = []            # 每次扣血：{"cause", "row", "tick", "plat"}
var events: Array = []          # 這一拍發生的事，給畫面用
var land_t := {}                # 第幾層 -> 第一次落地的拍數
var stats := {"spike": 0, "perfect": 0, "shield": 0, "wave": 0, "bought": 0, "coins_spike": 0, "coins_perfect": 0}
# 祭壇
var altars := 0
var altar: Levels.Plat = null
var cards: Array = []           # 三張：Relic
var picked: Array = []          # 這個祭壇拿了哪幾張（cards 的索引）


static func load_cfg() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/greed.json"))


func _init(c: Dictionary, run_seed: int) -> void:
	cfg = c
	levels = Levels.new(c, run_seed)
	hp = int(cfg.hp)
	max_hp = hp
	on = levels.rows[1].plats[0]
	feet = on.y
	floor_n = 1
	land_t[1] = 0


func has(r: int) -> bool:
	return r in relics


## 免費那張之後，再拿一張多少錢：祭壇越後面越貴，同一個祭壇第三張也比第二張貴
func price() -> int:
	return int(minf(cfg.price_first + cfg.price_step * (altars - 1), cfg.price_cap)) + int(cfg.price_third) * maxi(0, picked.size() - 1)


func speed() -> float:
	if floor_n <= Levels.ALTAR_ROW:
		return cfg.speed_script
	var n := float(floor_n - Levels.ALTAR_ROW)
	return (cfg.speed_from + cfg.speed_per_floor * n + cfg.speed_curve * n * n) * pow(cfg.slow_each, slow)


func step(dir: int) -> void:
	events.clear()
	if phase != Phase.PLAY:
		return
	if dir != 0 and dir != last_dir:
		press_t = tick
	last_dir = dir
	if freeze > 0:
		freeze -= 1
		return
	tick += 1
	levels.ensure(floor_n + 9)
	safe = maxi(0, safe - 1)
	stun = maxi(0, stun - 1)
	_move(0 if stun > 0 else dir)
	# 從空隙直直掉過去的樓層也算到過，不然下面的樓層會來不及生出來
	floor_n = maxi(floor_n, int((feet - cfg.first_y) / cfg.gap) + 1)
	_brittle(dir)
	_loot()
	if phase == Phase.PLAY:
		if on != null and on.kind == K.SPIKE and tick >= bite_t:
			_spike(on)
		_scroll()


func _move(dir: int) -> void:
	if dir != 0:
		face = dir
	var top: float = cfg.move * (cfg.perfect_speed if dash else 1.0)
	vx = move_toward(vx, dir * top, cfg.accel)
	var nx := clampf(x + vx, HALF, W - HALF)
	# 平台側面擋人
	for p in _near():
		if feet > p.y + 0.5 and feet - BODY < p.y + Levels.SLAB and nx + HALF > p.x0 and nx - HALF < p.x1 and p.id != ghost:
			if x + HALF <= p.x0 + 0.01:
				nx = p.x0 - HALF
				vx = 0.0
			elif x - HALF >= p.x1 - 0.01:
				nx = p.x1 + HALF
				vx = 0.0
	x = nx
	if on != null:
		if x + HALF > on.x0 and x - HALF < on.x1:
			return
		_leave(dir)
	vy = minf(vy + cfg.gravity, cfg.vy_max)
	var ny := feet + vy
	var hit: Levels.Plat = null
	var best := 0.0
	for p in _near():
		var lap := minf(x + HALF, p.x1) - maxf(x - HALF, p.x0)
		if lap <= 0.0 or p.id == ghost:
			continue
		if vy >= 0.0 and feet <= p.y + 0.01 and ny >= p.y and lap > best:
			hit = p
			best = lap
		elif vy < 0.0 and feet - BODY >= p.y + Levels.SLAB - 0.01 and ny - BODY < p.y + Levels.SLAB:
			ny = p.y + Levels.SLAB + BODY       # 撞到頭
			vy = 0.0
	feet = hit.y if hit != null else ny
	if hit != null:
		_land(hit)


func _near() -> Array:
	var out := []
	var n := int((feet - cfg.first_y) / cfg.gap) + 1
	for r in range(maxi(1, n - 1), mini(levels.count(), n + 2) + 1):
		for p in levels.rows[r].plats:
			if not p.broken:
				out.append(p)
	return out


## 走出邊緣。碎板快塌的那一小段時間離開 = 極限離地
func _leave(dir: int) -> void:
	var p := on
	on = null
	vy = 0.0
	if p.kind == K.BRITTLE and p.step_t >= 0 and tick - p.step_t >= int(cfg.brittle_ticks) - int(cfg.perfect_ticks):
		_perfect(dir)


func _perfect(dir: int) -> void:
	chain += 1
	stats.perfect += 1
	dash = true
	vy = -cfg.perfect_hop
	vx = dir * cfg.move * cfg.perfect_speed
	var got := int(cfg.perfect_coins)
	_gain(got)
	stats.coins_perfect += got
	events.append({"id": "perfect", "x": x, "y": feet, "coins": got, "chain": chain})


func _land(p: Levels.Plat) -> void:
	var fell := vy
	on = p
	vy = 0.0
	dash = false
	ghost = -1
	if p.kind != K.BRITTLE:
		chain = 0
	if not land_t.has(p.row):
		land_t[p.row] = tick
	if p.row > floor_n:
		floor_n = p.row
		events.append({"id": "floor"})
	events.append({"id": "land", "x": x, "y": feet, "v": fell, "kind": p.kind})
	match p.kind:
		K.BRITTLE:
			if p.step_t < 0:
				p.step_t = tick
				pending.append(p)
				events.append({"id": "crack", "plat": p})
		K.SPIKE:
			# 無敵時踩上去，這塊刺就先放過你，站超過 1 秒才會扎
			bite_t = tick + int(cfg.spike_again)
			if safe == 0:
				_spike(p)
		K.SPRING:
			_spring(p)
		K.ALTAR:
			if not p.used:
				_open_altar(p)


func _spike(p: Levels.Plat) -> void:
	stats.spike += 1
	bite_t = tick + int(cfg.spike_again)
	var rich := has(Relic.WALLET)
	hold = maxi(hold, int(cfg.spike_hold))       # 痛的那一下天花板也頓住，不然踩刺等於又扣血又扣時間
	_hurt(Cause.SPIKE, p)
	if rich:
		_gain(int(cfg.wallet_coins))
		stats.coins_spike += int(cfg.wallet_coins)
		events.append({"id": "wallet", "x": x, "y": feet, "coins": int(cfg.wallet_coins)})
		safe = int(cfg.wallet_safe)
	elif phase == Phase.PLAY:
		stun = int(cfg.spike_stun)
		vx = 0.0


func _hurt(cause: int, p: Levels.Plat) -> void:
	safe = int(cfg.hurt_safe)
	if shields > 0:
		shields -= 1
		freeze = 3
		events.append({"id": "blocked", "x": x, "y": feet})
		return
	hp -= 1
	freeze = 5
	hits.append({"cause": cause, "row": p.row if p != null else floor_n, "tick": tick, "plat": p})
	events.append({"id": "hurt", "x": x, "y": feet, "cause": cause})
	if hp <= 0:
		phase = Phase.DEAD
		events.append({"id": "dead", "cause": cause})


func _spring(p: Levels.Plat) -> void:
	on = null
	vy = -cfg.spring_vy
	if not p.used:
		p.used = true
		hold = maxi(hold, int(cfg.spring_hold))      # 第一次彈起來，天花板等你一下
	p.bounces += 1
	if p.bounces <= 3:              # 天花板太近時彈簧會把它頂開，不會害你彈上去撞刺；同一塊只幫三次，不能賴著不走
		var need: float = cfg.spring_vy * cfg.spring_vy / (2.0 * cfg.gravity) + BODY + TEETH + 24.0 + speed() * 14.0
		recoil = maxi(recoil, ceili((need - (feet - cam)) / RECOIL))
	events.append({"id": "spring", "x": x, "y": p.y, "plat": p})
	if not has(Relic.REFRACT):
		return
	stats.wave += 1
	levels.ensure(p.row + 2)
	var changed := []
	for r in range(p.row + 1, mini(p.row + 2, levels.count()) + 1):
		for q in levels.rows[r].plats:
			if q.kind != K.SPIKE:
				continue
			q.was = q.kind
			q.kind = K.STONE
			changed.append(q)
			var n := 2 if q.x1 - q.x0 > 260.0 else 1
			for i in n:
				var it := Levels.Item.new()
				it.row = r
				it.kind = Loot.COIN
				it.x = q.x0 + (q.x1 - q.x0) * (i + 0.5) / n
				it.y = q.y - 22.0
				levels.rows[r].items.append(it)
	events.append({"id": "wave", "x": x, "y": p.y, "row": p.row, "plats": changed})


## 踩過的碎板時間到就塌。塌了才開始跑，慢 0.2 秒以內也算有離開
func _brittle(dir: int) -> void:
	for p in pending.duplicate():
		if tick - p.step_t < int(cfg.brittle_ticks):
			continue
		pending.erase(p)
		p.broken = true
		events.append({"id": "break", "plat": p})
		var gone: bool = on != p
		if on == p:
			on = null
			vy = 0.0
			if dir != 0 and tick - press_t <= 7:      # 塌的那一瞬間才按方向，也算往外跳
				_perfect(dir)
			gone = dir != 0                           # 還在往外跑：算你離開了；一直站著不動不算
			if not gone:
				late = int(cfg.late_ticks)
				late_from = Vector2(p.mid(), p.y)
		if gone:
			_refill(Vector2(p.mid(), p.y))
	if late > 0:
		late -= 1
		if dir != 0:
			late = 0
			_refill(late_from)


func _refill(from: Vector2) -> void:
	if not has(Relic.WALKER):
		return
	var before := shields
	shields = mini(shields + 1, int(cfg.shield_max))
	stats.shield += shields - before
	events.append({"id": "shield", "x": x, "y": feet, "from": from, "full": shields == before})


func _loot() -> void:
	var n := int((feet - cfg.first_y) / cfg.gap) + 1
	for r in range(maxi(1, n - 1), mini(levels.count(), n + 2) + 1):
		for it in levels.rows[r].items:
			if it.taken or absf(it.x - x) > 34.0 or it.y < feet - BODY - 22.0 or it.y > feet + 18.0:
				continue
			it.taken = true
			if it.kind != Loot.CHEST:
				var worth := int(cfg.coin_value if it.kind == Loot.COIN else cfg.gem_value)
				_gain(worth)
				events.append({"id": "coin", "x": it.x, "y": it.y, "coins": worth})
			else:
				_chest(it)


## 刺板上的寶箱：一個還沒有的詞條；都有了就給一格血和 20 金幣
func _chest(it: Levels.Item) -> void:
	var left := [Relic.WALLET, Relic.WALKER, Relic.REFRACT].filter(func(r): return not has(r))
	var got: int = Relic.HEAL
	if left.is_empty():
		_apply(Relic.HEAL)
		_gain(20)
	else:
		got = left[levels.rng.randi() % left.size()]
		_apply(got)
	events.append({"id": "chest", "x": it.x, "y": it.y, "got": got})


func _gain(n: int) -> void:
	coins += n
	earned += n


func _scroll() -> void:
	if recoil > 0:
		recoil -= 1
		cam -= RECOIL
	elif hold > 0:
		hold -= 1
	else:
		var v := speed()
		if on != null and on.row == Levels.ALTAR_ROW - 5:      # 第 5 層：1.5 秒內壓到頭上，逼人做選擇
			var left: int = int(cfg.fork_press_ticks) - (tick - int(land_t[on.row]))
			var room: float = feet - cam - float(cfg.fork_press_gap)
			if room > 0.0:
				v = maxf(v, room / maxf(left, 1.0))
		cam += v
	var want: float = feet - PLAY_H * cfg.follow
	if want > cam:
		cam += (want - cam) * 0.12
	if feet - BODY < cam + TEETH:
		if tick >= ceil_free:                    # 天花板自己算冷卻：踩刺的無敵擋不了它
			ceil_free = tick + int(cfg.ceil_safe)
			_hurt(Cause.CEILING, null)
		if phase == Phase.DEAD:
			return
		ghost = on.id if on != null else -1
		on = null
		vy = 7.0
		# 越下面，頂到之後它退得越少
		recoil = int(lerpf(cfg.recoil_first, cfg.recoil_deep, clampf((floor_n - 10) / 40.0, 0.0, 1.0)))
		events.append({"id": "pushed"})


# ---------- 祭壇 ----------

func _open_altar(p: Levels.Plat) -> void:
	altars += 1
	altar = p
	phase = Phase.ALTAR
	hp = mini(hp + int(cfg.altar_heal), max_hp)      # 喘息點：掉過血的人補一格，滿血的人拿不到好處
	picked = []
	cards = []
	for r in [Relic.WALLET, Relic.WALKER, Relic.REFRACT, Relic.HEAL, Relic.SHIELD, Relic.SLOW]:
		if cards.size() == 3:
			break
		if r <= Relic.REFRACT and has(r):
			continue
		cards.append(r)
	events.append({"id": "altar"})


func can_pick(i: int) -> bool:
	if phase != Phase.ALTAR or i < 0 or i >= cards.size() or i in picked:
		return false
	return picked.is_empty() or (cfg.second_pick and coins >= price())


func pick(i: int) -> bool:
	if not can_pick(i):
		return false
	if not picked.is_empty():
		coins -= price()
		stats.bought += 1
	picked.append(i)
	_apply(cards[i])
	return true


## 拿完還能不能再買一張
func more() -> bool:
	return phase == Phase.ALTAR and not picked.is_empty() and picked.size() < cards.size() and cfg.second_pick and coins >= price()


func leave_altar() -> void:
	if phase != Phase.ALTAR or picked.is_empty():
		return
	levels.after_altar(picked.map(func(i): return cards[i]), x, hp)
	levels.ensure(floor_n + 3)
	recoil = maxi(recoil, int((float(cfg.altar_room) - (feet - cam)) / RECOIL))   # 離開祭壇時天花板先退開一段
	altar.used = true
	altar.broken = true
	on = null
	vy = 0.0
	phase = Phase.PLAY


func _apply(r: int) -> void:
	match r:
		Relic.HEAL:
			hp = mini(hp + 1, max_hp)
		Relic.SHIELD:
			shields = mini(shields + 1, int(cfg.shield_max))
		Relic.SLOW:
			slow += 1
		_:
			relics.append(r)
