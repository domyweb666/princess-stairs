extends SceneTree
## 貪心構築灰盒的檢查。用法：godot --headless --script res://scripts/greed/greed_check.gd
## 逐條驗平台和詞條的規則、前 30 秒的時間點，再讓三種貪心程度的模擬玩家各跑幾百局比較。

const Rules := preload("res://scripts/greed/greed_rules.gd")
const Bot := preload("res://scripts/greed/greed_bot.gd")
const Levels := Rules.Levels
const K := Levels.Kind
const Relic := Levels.Relic
const NAMES := ["受虐狂錢包", "踏空者", "彈性折射"]
const THINK := 4.0              # 祭壇是暫停的，看卡片的時間另外加幾秒
var cfg: Dictionary
var bad := 0


func _initialize() -> void:
	cfg = Rules.load_cfg()
	# 可以分開跑：-- unit、-- times、-- compare=01（新手、看血再貪），不寫就全部
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or "unit" in args:
		_unit()
	if args.is_empty() or "times" in args:
		_script_times()
	for skill in 4:
		for greed in 3:
			if args.is_empty() or "compare=%d%d" % [skill, greed] in args:
				_compare(skill, greed)
	print("\n%s" % ("全部通過" if bad == 0 else "有 %d 條沒過" % bad))
	quit(1 if bad else 0)


func _ok(what: String, cond: bool, extra: Variant = "") -> void:
	if not cond:
		bad += 1
	print("  %s %s %s" % ["OK" if cond else "XX", what, extra])


## 造一個只有指定平台的小場地，公主站在第 1 層正上方
func _lab(specs: Array, relics: Array = []) -> Rules:
	var r := Rules.new(cfg, 1)
	r.levels.rows = [null]
	r.levels.next_altar = 9999
	for s in specs:
		r.levels._push(s)
	for i in 12:
		r.levels._push([[K.STONE, 0, 672]])
	r.relics = relics.duplicate()
	r.on = null
	r.x = 336.0
	r.feet = r.levels.y_of(1) - 20.0
	r.floor_n = 20
	return r


func _run(r: Rules, n: int, dir := 0) -> Array:
	var got := []
	for i in n:
		r.step(dir)
		got.append_array(r.events.duplicate())
	return got


func _find(ev: Array, id: String) -> Array:
	return ev.filter(func(e): return e.id == id)


func _unit() -> void:
	print("平台規則")
	var stone := [[K.STONE, 0, 672]]
	var r := _lab([stone])
	_run(r, 60)
	_ok("普通石板站得住、不扣血", r.on != null and r.hp == 3)

	r = _lab([[[K.BRITTLE, 236, 436]], stone])
	var ev := _run(r, 5)
	while r.on == null:
		r.step(0)
	var t0 := r.tick
	var p := r.on
	while not p.broken and r.tick < t0 + 60:
		r.step(0)
	_ok("碎板踩上 0.4 秒塌", r.tick - t0 == 24, "%.2f 秒" % ((r.tick - t0) / 60.0))
	_ok("站著等塌：沒有極限離地", r.stats.perfect == 0)
	r = _lab([[[K.BRITTLE, 236, 436]], stone])
	while r.on == null:
		r.step(0)
	t0 = r.tick
	_run(r, 21)
	_run(r, 6, 1)
	_ok("塌的瞬間往外跳：極限離地（往上小跳、橫向變快）", r.stats.perfect == 1 and r.dash)

	r = _lab([[[K.SPIKE, 0, 672]], stone])
	while r.on == null:
		r.step(0)
	_ok("刺板扣 1 血", r.hp == 2)
	_run(r, 6)
	var x0 := r.x
	_run(r, 10, 1)
	_ok("踩刺有硬直", r.x == x0 and r.stun > 0)
	_run(r, 30, 1)
	_ok("硬直完可以走", r.x > x0)
	r = _lab([[[K.SPIKE, 0, 672]], stone])
	r.cam = -9999.0
	r.cfg = cfg.duplicate()
	ev = _run(r, 200)
	_ok("一直站在刺上會再扣血", _find(ev, "hurt").size() >= 2, "200 拍扣 %d" % _find(ev, "hurt").size())

	r = _lab([stone, [[K.SPRING, 236, 436]], stone])
	r.feet = r.levels.y_of(2) - 20.0
	var top := INF
	for i in 80:
		r.step(0)
		top = minf(top, r.feet)
	_ok("彈簧往上會被上一層的底擋住（不會穿上去）", top >= r.levels.y_of(1) + 26.0 + 48.0 - 0.1)
	r = _lab([[[K.STONE, 0, 100]], [[K.SPRING, 236, 436]], stone])
	r.feet = r.levels.y_of(2) - 20.0
	top = INF
	var cam_moves := 0
	for i in 40:
		var c := r.cam
		r.step(0)
		top = minf(top, r.feet)
		cam_moves += 1 if r.cam > c else 0
	_ok("彈簧踩得上旁邊的高台，但不會彈回上一層", top < r.levels.y_of(2) - Levels.LEDGE - 20.0 and top > r.levels.y_of(1), "彈高 %d px" % (r.levels.y_of(2) - top))
	_ok("第一次彈起來天花板停一下", cam_moves <= 10, "40 拍裡動了 %d 拍" % cam_moves)

	r = _lab([[[K.STONE, 0, 100]], [[K.SPRING, 236, 436]], stone])
	r.feet = r.levels.y_of(2) - 20.0
	r.cam = r.feet - 150.0
	_run(r, 120)
	_ok("天花板很近時，彈簧把它頂開，不會撞刺", r.hp == 3, "hp %d" % r.hp)
	r = _lab([stone, stone])
	_run(r, 10)
	r.cam = r.feet - 48.0 - 20.0
	ev = _run(r, 60)
	_ok("天花板扣 1 血，並把人壓到下一層", r.hp == 2 and r.floor_n == 20 and r.feet == r.levels.y_of(2), "hp %d" % r.hp)
	_ok("被壓之後天花板退開", r.feet - r.cam > 250.0, "離 %d px" % (r.feet - r.cam))

	r = Rules.new(cfg, 7)
	r.levels.next_altar = 9999
	r.levels.ensure(12)
	for n in range(1, 13):
		for p2 in r.levels.rows[n].plats:
			p2.broken = true
	r.on = null
	_run(r, 60 * 6)
	_ok("一路從空隙掉下去，樓層還是一直生得出來", r.levels.count() > r.floor_n and r.floor_n > 12, "第 %d 層" % r.floor_n)

	print("詞條")
	r = _lab([[[K.SPIKE, 0, 672]], stone], [Relic.WALLET])
	while r.on == null:
		r.step(0)
	_ok("受虐狂錢包：扣 1 血、+15 金幣、沒硬直、1 秒無敵", r.hp == 2 and r.coins == 15 and r.stun == 0 and r.safe == 60)
	_run(r, 60)
	_ok("無敵 1 秒內不再扣", r.hp == 2)
	r = _lab([[[K.BRITTLE, 280, 392]], stone, stone], [Relic.WALKER])
	while r.on == null:
		r.step(0)
	_run(r, 40, 1)
	_ok("踏空者：離開後碎裂得 1 層護盾", r.shields == 1)
	r = _lab([[[K.BRITTLE, 236, 436]], stone], [Relic.WALKER])
	while r.on == null:
		r.step(0)
	_run(r, 60, 0)
	_run(r, 5, 1)
	_ok("踏空者：站著等塌沒有護盾", r.shields == 0)
	r = _lab([[[K.BRITTLE, 280, 392]], stone], [Relic.WALKER])
	r.shields = 2
	while r.on == null:
		r.step(0)
	_run(r, 40, 1)
	_ok("護盾上限 2 層", r.shields == 2)
	r = _lab([[[K.SPIKE, 0, 672]], stone])
	r.shields = 1
	while r.on == null:
		r.step(0)
	_ok("護盾擋 1 次傷害", r.hp == 3 and r.shields == 0)
	var three := [[K.SPIKE, 0, 300], [K.SPIKE, 372, 672]]
	r = _lab([[[K.SPRING, 236, 436]], three, three, three], [Relic.REFRACT])
	ev = _run(r, 12)
	var kinds := [2, 3, 4].map(func(n): return r.levels.rows[n].plats.map(func(q): return q.kind))
	_ok("彈性折射：下 2 層刺板變石板，第 3 層不變", kinds == [[0, 0], [0, 0], [2, 2]], kinds)
	_ok("彈性折射：刺變成金幣", r.levels.rows[2].items.size() == 4 and r.levels.rows[4].items.is_empty(), "一層 %d 枚" % r.levels.rows[2].items.size())
	r = _lab([[[K.SPRING, 236, 436]], three, three])
	_run(r, 12)
	_ok("沒拿詞條時彈簧不會改刺板", r.levels.rows[2].plats[0].kind == K.SPIKE)

	print("祭壇")
	r = Rules.new(cfg, 3)
	var bot := Bot.new(r, 3)
	bot.fork = 1
	bot.greed = 1
	bot.skill = 2
	while r.phase == Rules.Phase.PLAY:
		r.step(bot.dir())
	var c0 := r.cam
	_run(r, 120)
	_ok("踩上祭壇天花板停住，出三張詞條", r.phase == Rules.Phase.ALTAR and r.cards == [0, 1, 2] and r.cam == c0)
	_ok("走刺板的人買得起第二個", r.coins >= r.price(), "金幣 %d／價錢 %d" % [r.coins, r.price()])
	r.pick(0)
	_ok("可以再買一個", r.more())
	r.pick(1)
	_ok("買完扣錢、拿到第二個詞條", r.has(Relic.WALKER) and r.coins == 0 and not r.more())
	var a := r.altar
	r.leave_altar()
	_ok("選完祭壇消失", a.broken and r.phase == Rules.Phase.PLAY)


## 前 30 秒：三種手感 × 走左走右 × 三個詞條
func _script_times() -> void:
	print("\n前 30 秒（秒；第 11 層以後已加上看卡片的 %d 秒）" % THINK)
	print("  手感 走法    第4層  第5層  第6層  選擇時間 第10層 第11層 第12層  到祭壇血/金幣 買得起第二個 觸發詞條 掉血死")
	for skill in 4:
		for fork in [-1, 1]:
			var n := 60
			var sum := {}
			var hp := 0
			var coins := 0
			var afford := 0
			var fired := [0, 0, 0]
			var seen := [0, 0, 0]
			var dead := 0
			var choice := 0.0
			var lo10 := INF
			var hi10 := 0.0
			var lo6 := INF
			var hi6 := 0.0
			for i in n:
				var r := Rules.new(cfg, i + 1)
				var bot := Bot.new(r, i * 7 + 1)
				bot.skill = skill
				bot.greed = 0 if fork < 0 else 1
				bot.fork = fork
				bot.first = i % 3
				var early := {}
				var left5 := -1
				while r.phase != Rules.Phase.DEAD and r.floor_n < 14 and r.tick < 60 * 60:
					if r.phase == Rules.Phase.ALTAR:
						hp += r.hp
						coins += r.coins
						afford += 1 if r.coins >= r.price() else 0
						seen[i % 3] += 1
						early = r.stats.duplicate()
						r.pick(i % 3)           # 只拿一張，看它有沒有馬上用上
						r.leave_altar()
					r.step(bot.dir())
					if left5 < 0 and r.floor_n == 5 and r.on == null:
						left5 = r.tick
				if r.phase == Rules.Phase.DEAD:
					dead += 1
				if not early.is_empty():
					var hit: bool = [r.stats.coins_spike > 0, r.stats.shield > early.shield, r.stats.wave > 0][i % 3]
					fired[i % 3] += 1 if hit else 0
				for f in [4, 5, 6, 10, 11, 12]:
					if r.land_t.has(f):
						var e: Array = sum.get(f, [0.0, 0])
						sum[f] = [e[0] + r.land_t[f] / 60.0 + (THINK if f > 10 else 0.0), e[1] + 1]
				choice += (left5 - r.land_t.get(5, left5)) / 60.0
				lo10 = minf(lo10, r.land_t.get(10, 9999) / 60.0)
				hi10 = maxf(hi10, r.land_t.get(10, 0) / 60.0)
				lo6 = minf(lo6, r.land_t.get(6, 9999) / 60.0)
				hi6 = maxf(hi6, r.land_t.get(6, 0) / 60.0)
			var t := func(f): return "%5.1f" % (sum[f][0] / sum[f][1]) if sum.has(f) else "   - "
			print("  %s %s  %s  %s  %s(%.1f-%.1f)  %.2f  %s(%.1f-%.1f)  %s  %s   %.1f/%.0f   %d%%   %s   %d" % [["新手", "一般", "高手", "初玩"][skill],
				"左安全" if fork < 0 else "右踩刺", t.call(4), t.call(5), t.call(6), lo6, hi6, choice / n, t.call(10), lo10, hi10, t.call(11), t.call(12),
				hp / float(n), coins / float(n), afford * 100 / n,
				range(3).map(func(k): return "%d/%d" % [fired[k], seen[k]]), dead])
	var r := Rules.new(cfg, 1)
	while r.phase == Rules.Phase.PLAY and r.tick < 6000:
		r.step(0)
	print("  完全不動：%.1f 秒死在第 %d 層，死因 %s" % [r.tick / 60.0, r.floor_n, "天花板" if r.hits[-1].cause == 1 else "刺"])
	r = Rules.new(cfg, 1)
	while r.floor_n < 5:
		r.step(1 if r.floor_n % 2 == 1 else -1)
	var t5 := r.tick
	while r.hits.is_empty():
		r.step(0)
	print("  站在第 5 層不選：%.1f 秒後被天花板頂到" % ((r.tick - t5) / 60.0))


func _compare(skill: int, greed: int) -> void:
	const N := 100
	var floors := []
	var secs := 0.0
	var coins := 0
	var bought := 0
	var spikes := 0
	var by := [0, 0]
	var perfect := 0
	var early := [0, 0, 0]
	for i in N:
		var r := Rules.new(cfg, i * 13 + 5)
		var bot := Bot.new(r, i)
		bot.skill = skill
		bot.greed = greed
		while r.phase != Rules.Phase.DEAD and r.floor_n < 200:
			if r.phase == Rules.Phase.ALTAR:
				bot.shop()
			r.step(bot.dir())
		floors.append(r.floor_n)
		secs += r.tick / 60.0
		coins += r.earned
		bought += r.stats.bought
		spikes += r.stats.spike
		perfect += r.stats.coins_perfect
		if r.phase == Rules.Phase.DEAD:
			by[r.hits[-1].cause] += 1
			if r.floor_n < 20 and not r.relics.is_empty():
				early[r.relics[0]] += 1
	floors.sort()
	var over := func(k): return floors.filter(func(f): return f >= k).size() * 100 / N
	var hist := []
	for k in range(0, 100, 10):
		hist.append(floors.filter(func(f): return f >= k and f < k + 10).size())
	print("   每 10 層死幾個 ", hist, "｜20 層前死的人第一張拿：", early, " 極限離地賺 ", perfect / N)
	print("%s %s｜中位 %d 層，前 10%% %d，最好 %d｜平均 %d 秒、金幣 %d、買 %.1f 張、踩刺 %.1f 次｜死因 刺 %d 天花板 %d｜到第 10 層 %d%%，第 30 層 %d%%" % [
		["新手", "一般", "高手", "初玩"][skill], ["從不踩刺", "看血再貪", "見幣就撲"][greed], floors[N / 2], floors[N * 9 / 10], floors[-1],
		secs / N, coins / N, bought / float(N), spikes / float(N), by[0], by[1], over.call(10), over.call(30)])
