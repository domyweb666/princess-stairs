extends SceneTree
## 量節奏：掉多快、停多久、牠貼多近。只用規則裡公開的東西，所以舊版也能跑，拿來前後比。
## godot --headless --script res://scripts/dive/dive_pace.gd -- 手感 打法 局數 [from=0 first=1 stages=3 secs=600 json=檔名]
## 井裡的時間才算：側洞、樓梯間、首領戰、選卡都不算。打擊停頓算進真實時間。

const Rules := preload("res://scripts/dive/dive_rules.gd")
const Bot := preload("res://scripts/dive/dive_bot.gd")
const Data := Rules.Data
## 舊版寫死在 dive_view.gd 裡的停頓秒數；新版改成讀 Data.STOP
const OLD_STOP := {"stomp": 0.062, "kill": 0.034, "hit": 0.016, "blast": 0.06, "pay": 0.05, "balloon": 0.03, "hurt": 0.15, "swallow": 0.12}
const CLOSE := 130.0            # 牙齒離頭頂不到這麼遠＝驚險
const CLEAR := 210.0


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var kv := {}
	for s in a:
		if "=" in s:
			kv[s.get_slice("=", 0)] = s.get_slice("=", 1)
	var stop: Dictionary = OLD_STOP
	var consts: Dictionary = (Data as Script).get_script_constant_map()
	if consts.has("STOP"):
		stop = consts.STOP
		consts_new = true
	var by := {}
	var first := []
	var ends := []
	for i in int(a[2]):
		var run := one(a[0], a[1], i + int(kv.get("from", 0)), kv, stop)
		for s in run.stages:
			if not by.has(s):
				by[s] = []
			by[s].append(run.stages[s])
		if run.first >= 0.0:
			first.append(run.first)
		ends.append(run.sec)
	first.sort()
	ends.sort()
	var out := {"skill": a[0], "style": a[1], "n": int(a[2]), "first_danger": mid(first), "run_sec": mid(ends), "stages": {}}
	for s in by:
		var sum := {}
		for m in by[s]:
			for k in m:
				if k == "gaps":
					continue
				sum[k] = sum.get(k, 0.0) + m[k]
		var gaps := []
		for m in by[s]:
			gaps.append_array(m.gaps)
		gaps.sort()
		out.stages[str(s)] = {"runs": by[s].size(), "sum": sum, "gap_mid": mid(gaps), "gap_p10": gaps[gaps.size() / 10] if not gaps.is_empty() else 0.0}
	if kv.has("json"):
		var f := FileAccess.open(kv.json, FileAccess.WRITE)
		f.store_string(JSON.stringify(out))
		f.close()
	show(out)
	quit()


static func show(out: Dictionary) -> void:
	print("%s %s %d 局　第一次驚險 %.1f 秒　一局 %.0f 秒" % [out.skill, out.style, out.n, out.first_danger, out.run_sec])
	var ks: Array = out.stages.keys()
	ks.sort()
	for s in ks:
		var g: Dictionary = out.stages[s]
		var m: Dictionary = g.sum
		var t: float = maxf(m.sec, 0.01)
		print("關%s(%d局) 樓/分 %.0f　px拍 %.2f　往上或站 %d%%　慢(<4) %d%%　快(>=11) %d%%　殺/秒 %.2f　停頓 %d%%　牙中位 %.0f 近一成 %.0f　貼近(<130) %d%%　驚險/分 %.1f　咬/分 %.2f　傷/分 %.1f　本關 %.0f 秒　連擊中位段 %.2f" % [s, g.runs, m.dist / Data.FLOOR_PX / t * 60.0, m.dist / maxf(m.ticks, 1.0), 100.0 * m.up / m.ticks, 100.0 * m.slow / m.ticks, 100.0 * m.fast / m.ticks, m.kills / t, 100.0 * m.stop / t,
			g.gap_mid, g.gap_p10, 100.0 * m.near / m.ticks, m.close / t * 60.0, m.bites / t * 60.0, m.hurts / t * 60.0, t / g.runs, m.tier / m.ticks])


static func mid(a: Array) -> float:
	return a[a.size() / 2] if not a.is_empty() else -1.0


static var consts_new := false


static func one(skill: String, how: String, s: int, kv: Dictionary, stop: Dictionary) -> Dictionary:
	var r := Rules.new(s, {"first": kv.has("first"), "outfit": "blue", "hard": 0})
	var bot := Bot.new(r, skill, how, s + 1000)
	var stages := {}
	var last := r.feet
	var sec := 0.0
	var first := -1.0
	var inside := false         # 正在驚險裡
	var most := int(kv.get("stages", 9))
	var cap := float(kv.get("secs", 900))
	while r.phase != Rules.Phase.DEAD and r.phase != Rules.Phase.WIN and sec < cap and r.stage < most:
		if r.phase == Rules.Phase.CARDS:
			r.choose((s + r.relics.size()) % r.cards.size())
			last = r.feet
			continue
		var act := bot.act()
		r.step(act[0], act[1])
		var pause := 0.0
		for e in r.events:
			var id: String = e.id
			if id == "kill":
				id = "stomp" if e.how == "stomp" else "kill"
			if id == "pay" and e.tier == 0 or id == "kill" and consts_new and e.tier >= 2:
				continue
			pause = maxf(pause, float(stop.get(id, 0.0)))
		sec += 1.0 / 60.0 + pause
		var out: bool = r.frozen or r.resting or r.boss != null or r.boss_wait or (not r.rest.is_empty() and r.rest.closed)
		if out:
			last = r.feet
			inside = false
			continue
		if not stages.has(r.stage):
			stages[r.stage] = {"ticks": 0.0, "sec": 0.0, "dist": 0.0, "up": 0.0, "slow": 0.0, "fast": 0.0, "kills": 0.0, "stop": 0.0, "near": 0.0, "close": 0.0, "bites": 0.0, "hurts": 0.0, "tier": 0.0, "gaps": []}
		var m: Dictionary = stages[r.stage]
		m.ticks += 1
		m.sec += 1.0 / 60.0 + pause
		m.stop += pause
		m.dist += r.feet - last
		last = r.feet
		var v := 0.0 if r.grounded else r.vy
		m.up += 1 if v <= 0.0 else 0
		m.slow += 1 if v < 4.0 else 0
		m.fast += 1 if v >= 11.0 else 0
		m.tier += r.tier()
		for e in r.events:
			if e.id == "kill":
				m.kills += 1
			elif e.id == "hurt":
				m.hurts += 1
				if e.cause == Rules.Cause.BITE:
					m.bites += 1
					inside = false
		if r.beast.active():
			var g := r.gap()
			if int(m.ticks) % 6 == 0:
				m.gaps.append(g)
			if g < CLOSE:
				m.near += 1
				inside = true
				if first < 0.0:
					first = sec
			elif g > CLEAR and inside:
				inside = false
				m.close += 1
	return {"stages": stages, "first": first, "sec": sec}
