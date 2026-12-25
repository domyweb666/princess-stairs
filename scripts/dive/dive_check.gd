extends SceneTree
## 模擬：godot --headless --script res://scripts/dive/dive_check.gd -- sim 手感 打法 局數 [first=1 outfit=frog gun=laser relic=3 all=1 hard=1 from=100]

const Rules := preload("res://scripts/dive/dive_rules.gd")
const Bot := preload("res://scripts/dive/dive_bot.gd")
const Data := Rules.Data


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var kv := {}
	for s in a:
		if "=" in s:
			kv[s.get_slice("=", 0)] = s.get_slice("=", 1)
	if a.is_empty():
		quit()
		return
	if a[0] == "sim":
		print(sim(a[1], a[2], int(a[3]), kv))
	if a[0] == "feel":
		feel()
	if a[0] == "boss":
		print(boss(int(a[1]), a[2], int(a[3]), int(kv.get("hp", 4))))
	if a[0] == "trace":
		for i in int(a[3]):
			var r := run_one(a[1], a[2], i + int(kv.get("from", 0)), kv)
			for h in r.hits:
				print("%d %s %s樓 %s %s｜%s" % [i, h.stage, h.floor, Rules.Cause.keys()[h.cause], "" if h.kind < 0 else Data.FOES[h.kind].name, h.note])
	quit()


static func run_one(skill: String, how: String, s: int, kv: Dictionary) -> Rules:
	var o := {"first": kv.has("first"), "outfit": kv.get("outfit", "blue"), "hard": int(kv.get("hard", 0)), "flow": not kv.has("noflow")}
	if kv.has("all"):
		o.guns = Data.GUNS.keys()
		o.relics = Data.RELICS.keys()
	if kv.has("gun"):
		o.guns = [kv.gun]
	if kv.has("norelic"):
		o.relics = [Data.R.APPLE]
	var r := Rules.new(s, o)
	if kv.has("gun"):
		r.gun = kv.gun
	if kv.has("relic"):
		r._gain(int(kv.relic))
	if kv.has("stage"):
		pass
	var bot := Bot.new(r, skill, how, s + 1000)
	var mark := 0.0
	var mark_t := 0
	var most := int(kv.get("stages", 99))
	while r.phase != Rules.Phase.DEAD and r.phase != Rules.Phase.WIN and r.tick < 60 * 1500 and r.stage < most:
		if r.phase == Rules.Phase.CARDS:
			r.choose(pick_card(r, s, kv))
			continue
		var a := bot.act()
		r.step(a[0], a[1])
		if r.boss == null and r.feet > r.stage_y + (r.stage_floors + 30) * Data.FLOOR_PX and not r.has_meta("stuck"):
			r.set_meta("stuck", "種子 %d 一直掉 %s 樓 %d beast %s t%d low%d wait %s rest %s" % [s, r.stage_name(), r.floor_n(), r.beast.Mode.keys()[r.beast.mode], r.beast.t, r.beast.low_feet, r.boss_wait, r.rest])
			break
		if r.feet > mark + 40.0 or r.boss != null:
			mark = maxf(r.feet, mark)
			mark_t = r.tick
		elif r.tick - mark_t > 60 * 60:
			r.set_meta("stuck", "%d 種子 %d 樓 %d x %d grounded %s frozen %s rest %s beast %s %s y%d feet%d stun%d 首領%s 下面%s" % [r.tick, s, r.floor_n(), r.x, r.grounded, r.frozen, r.resting, r.beast.Mode.keys()[r.beast.mode], r.beast.move, r.beast.y, r.feet, r.beast.stun, r.boss != null, range(3).map(func(k): return r.rows.get(roundi(r.feet / 48.0) + k, []))])
			break
	return r


## 選哪張卡。focus=踩：有那一路就拿；build=1：拿手上最多的那一路（跟著流派走）；都沒有就輪流拿
static func pick_card(r: Rules, s: int, kv: Dictionary) -> int:
	var pick := (s + r.relics.size()) % r.cards.size()
	var best := 0
	for i in r.cards.size():
		var c: int = r.cards[i]
		if c == Data.R.APPLE:
			continue
		var p: String = Data.RELICS[c].path
		var v := 0
		if kv.has("focus"):
			v = 1 if p == kv.focus else 0
		elif kv.has("build"):
			var n := r.path_n(p)
			v = n + 1 if n < 3 and not r.has(c) else 0
		if v > best:
			best = v
			pick = i
	return pick


## 手感和預告：起步、反向、煞車、每一招從預告到打到幾拍
static func feel() -> void:
	var air := func() -> Rules:
		var r := Rules.new(1, {"first": false, "outfit": "blue", "hard": 0})
		r.rows.clear()
		r.foes.clear()
		r.coins.clear()
		r.alcoves.clear()
		r.next_row = 1 << 30
		r.grounded = false
		r.beast.mode = r.beast.Mode.DIVE
		r.beast.low_feet = 1e12
		return r
	var r: Rules = air.call()
	r.x = 100.0
	var n := 0
	while r.vx < float(Data.FEEL.run_max) - 0.01 and n < 60:
		r.step(1, false)
		n += 1
	var m := 0
	while r.vx > -float(Data.FEEL.run_max) + 0.01 and m < 60:
		r.step(-1, false)
		m += 1
	print("起步到全速 %d 拍（%.3f 秒），反向到全速 %d 拍（%.3f 秒）" % [n, n / 60.0, m, m / 60.0])
	for g in Data.GUNS:
		var far := []
		for press in [false, true]:
			var q: Rules = air.call()
			q.gun = g
			for i in 40:
				q.step(0, false)
			var from := q.feet
			for i in 30:
				q.step(0, press)
			far.append(q.feet - from)
		print("%s 按住半秒：少掉 %d%%" % [Data.GUNS[g].name, roundi(100.0 - 100.0 * far[1] / far[0])])
	for k in Rules.Beast.TELL:
		print("怪獸 %s 預告 %d 拍 = %.2f 秒" % [k, Rules.Beast.TELL[k], Rules.Beast.TELL[k] / 60.0])
	# 兩局之間，同一區第一關出現的手排段落重複多少
	var sets := []
	for i in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var used := {}
		var seen := []
		var fresh := 0
		for k in 9:                 # 一關大約 9 段
			var before := seen.size()
			Rules.Levels.pick(rng, 0, 0, seen)
			if seen.size() > before:
				used[seen[-1]] = true
			else:
				fresh += 1
		sets.append([used, fresh])
	var same := 0.0
	for i in 39:
		var hit := 0
		for k in sets[i + 1][0]:
			if sets[i][0].has(k):
				hit += 1
		same += hit / 9.0
	print("相鄰兩局第一關的段落重複 %d%%" % roundi(100.0 * same / 39.0))


## 只打首領。打法：左 右（貼牆不開槍）、射（站中間一直射）、按（貼左牆一直射）、或四種手感
static func boss(area: int, how: String, n: int, hp: int) -> String:
	var win := 0
	var sec := []
	var hurt := []
	var why := {}
	for i in n:
		var r := Rules.new(i, {"first": false, "outfit": "blue", "hard": 0})
		r.stage = area * 3 + 2
		r.hp = hp
		r.max_hp = hp
		r.rows.clear()
		r.foes.clear()
		r.alcoves.clear()
		r.grounded = false
		r.start_boss()
		var bot := Bot.new(r, how, "air", i) if Bot.SKILL.has(how) else null
		while r.boss != null and r.phase == Rules.Phase.PLAY and r.tick < 60 * 240:
			match how:
				"左": r.step(-1, false)
				"右": r.step(1, false)
				"射": r.step(signi(int(Rules.WIDTH / 2.0 - r.x) / 20), true)
				"按": r.step(-1, true)
				_:
					var a := bot.act()
					r.step(a[0], a[1])
		if r.phase != Rules.Phase.DEAD:
			win += 1
			sec.append(r.tick / 60)
		hurt.append(r.hits.size())
		for h in r.hits:
			var k: String = Rules.Cause.keys()[h.cause]
			why[k] = why.get(k, 0) + 1
	return "首領%d %s：贏 %d/%d，%s 秒，受傷中位 %s %s" % [area + 1, how, win, n, mid(sec), mid(hurt), why]


static func mid(a: Array) -> float:
	a.sort()
	return a[a.size() / 2] if not a.is_empty() else 0.0


static func sim(skill: String, how: String, n: int, kv: Dictionary) -> String:
	var fl := []
	var sec := []
	var st := []
	var bc := []
	var got := []
	var gp := []
	var why := {}
	var stat := {}
	var wins := 0
	var stuck := []
	var boss := {}
	var hurt := 0
	var winsec := []
	for i in n:
		var r := run_one(skill, how, i + int(kv.get("from", 0)), kv)
		if r.has_meta("stuck"):
			stuck.append(r.get_meta("stuck"))
		fl.append(r.floor_n())
		sec.append(r.tick / 60)
		st.append(r.stage)
		bc.append(r.best_combo)
		got.append(r.got)
		gp.append(r.gap_max / 6 / 10.0)
		hurt += r.hits.size()
		if r.phase == Rules.Phase.WIN:
			wins += 1
			winsec.append(r.tick / 60)
		elif r.boss != null:
			boss[r.area()] = boss.get(r.area(), 0) + 1
		for h in r.hits:
			var k: String = Rules.Cause.keys()[h.cause] if h.cause != Rules.Cause.FOE else Data.FOES[h.kind].name
			why[k] = why.get(k, 0) + 1
		for k in r.stat:
			stat[k] = stat.get(k, 0) + r.stat[k]
	var many := {}
	for s in st:
		many[s] = many.get(s, 0) + 1
	for k in stat:
		stat[k] = snappedf(stat[k] / float(n), 0.1)
	var ks := why.keys()
	ks.sort_custom(func(a, b): return why[a] > why[b])
	var ws := ""
	for k in ks:
		ws += "%s %d%% " % [k, roundi(100.0 * why[k] / maxi(1, hurt))]
	var ten: Array = fl.duplicate()
	ten.sort()
	return "%s %s %s｜平均 %d 樓 %d/%d/%d 秒 %d 通關 %d%%(%d秒) 死在哪關 %s 首領 %s 連擊 %d 寶石 %d 空窗 %.1f 傷/局 %.1f\n   受傷 %s\n   %s%s" % [skill, how, kv, fl.reduce(func(p, q): return p + q) / n, ten[n / 10], mid(fl), ten[n * 9 / 10], mid(sec), roundi(100.0 * wins / n), mid(winsec), many, boss, mid(bc), mid(got), mid(gp), hurt / float(n), ws, stat, "" if stuck.is_empty() else "\n   ★卡住 %d：%s" % [stuck.size(), stuck.slice(0, 3)]]
