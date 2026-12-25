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
	if a[0] == "trace":
		for i in int(a[3]):
			var r := run_one(a[1], a[2], i + int(kv.get("from", 0)), kv)
			for h in r.hits:
				print("%d %s %s樓 %s %s｜%s" % [i, h.stage, h.floor, Rules.Cause.keys()[h.cause], "" if h.kind < 0 else Data.FOES[h.kind].name, h.note])
	quit()


static func run_one(skill: String, how: String, s: int, kv: Dictionary) -> Rules:
	var o := {"first": kv.has("first"), "outfit": kv.get("outfit", "blue"), "hard": int(kv.get("hard", 0))}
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
	while r.phase != Rules.Phase.DEAD and r.phase != Rules.Phase.WIN and r.tick < 60 * 1500:
		if r.phase == Rules.Phase.CARDS:
			r.choose((s + r.relics.size()) % r.cards.size())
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
	return "%s %s %s｜樓 %d/%d/%d 秒 %d 通關 %d%%(%d秒) 死在哪關 %s 首領 %s 連擊 %d 寶石 %d 空窗 %.1f 傷/局 %.1f\n   受傷 %s\n   %s%s" % [skill, how, kv, ten[n / 10], mid(fl), ten[n * 9 / 10], mid(sec), roundi(100.0 * wins / n), mid(winsec), many, boss, mid(bc), mid(got), mid(gp), hurt / float(n), ws, stat, "" if stuck.is_empty() else "\n   ★卡住 %d：%s" % [stuck.size(), stuck.slice(0, 3)]]
