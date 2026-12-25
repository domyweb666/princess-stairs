extends SceneTree
## 檢查：godot --headless --script res://scripts/gun/gun_check.gd -- unit
##       … -- sim=初玩,air 60      跑 60 局，印中位數

const Rules := preload("res://scripts/gun/gun_rules.gd")
const Bot := preload("res://scripts/gun/gun_bot.gd")
const T := Rules.T
const F := Rules.F
const R := Rules.Relic

var cfg: Dictionary
var bad := 0


func _init() -> void:
	cfg = Rules.load_cfg()
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args[0] == "unit":
		_unit()
	else:
		var who: PackedStringArray = args[0].trim_prefix("sim=").split(",")
		_sim(who[0], who[1], int(args[1]) if args.size() > 1 else 60)
	quit(1 if bad > 0 else 0)


func _ok(what: String, yes: bool) -> void:
	if not yes:
		bad += 1
	print("  %s %s" % ["過" if yes else "★ 沒過", what])


## 空場地：公主在 y=1000 的半空中，下面什麼都沒有
func _lab() -> Rules:
	var r := Rules.new(cfg, 1)
	r.next_row = 99999       # 不要再長新的關卡
	r.foes.clear()
	r.coins.clear()
	for k in r.rows:
		r.rows[k] = []
		for c in 14:
			r.rows[k].append(T.NONE)
	r.grounded = false
	r.x = 336.0
	r.feet = 1000.0
	r.cam = 610.0
	r.ceil_y = 400.0
	return r


func _foe(r: Rules, kind: int, dy: float) -> Rules.Foe:
	r._spawn(kind, Vector2(r.x, r.feet + dy))
	var f: Rules.Foe = r.foes[-1]
	f.t = 0
	return f


func _seen(r: Rules, n: int, dir: int, fire: bool, id: String) -> Dictionary:
	for i in n:
		r.step(dir, fire)
		for e in r.events:
			if e.id == id:
				return e
	return {}


func _unit() -> void:
	print("地圖")
	for m in [Rules.Levels.INTRO, Rules.Levels.START, Rules.Levels.ALTAR] + Rules.Levels.CHUNKS.map(func(c): return c[2]):
		for line in m:
			if line.length() != 14:
				_ok("每排 14 格：" + line, false)
	_ok("地圖每排都是 14 格", bad == 0)
	print("開槍")
	var r := _lab()
	for i in 40:
		r.step(0, false)
	var free := r.feet
	r = _lab()
	for i in 40:
		r.step(0, true)
	_ok("開槍掉得比較慢（%d 對 %d）" % [r.feet - 1000, free - 1000], r.feet < free - 200)
	r = _lab()
	for i in 120:
		r.step(0, true)
	_ok("8 發打完就沒了", r.ammo == 0 and r.stat.shots == 8)
	r = _lab()
	r.ammo = 0
	r.rows[24][6] = T.STONE
	r.rows[24][7] = T.STONE
	_ok("落地補滿", not _seen(r, 60, 0, false, "land").is_empty() and r.ammo == 8)
	r = _lab()
	r.rows[26][6] = T.BRICK
	r.rows[26][7] = T.BRICK
	_ok("磚塊射得破", not _seen(r, 40, 0, true, "break").is_empty())
	print("怪")
	r = _lab()
	r.ammo = 0
	_foe(r, F.JELLY, 200)
	var e := _seen(r, 60, 0, false, "kill")
	_ok("掉到果凍上＝踩死、彈起、補滿", e.get("how") == "stomp" and r.vy < 0 and r.ammo == 8 and r.hp == 4)
	r = _lab()
	_foe(r, F.BALL, 200)
	_ok("掉到刺球上＝扣血", not _seen(r, 60, 0, false, "hurt").is_empty() and r.hp == 3)
	r = _lab()
	_foe(r, F.BALL, 300)
	_ok("刺球射得掉", _seen(r, 60, 0, true, "kill").get("how") == "shot" and r.hp == 4)
	r = _lab()
	_foe(r, F.SHELL, 300)
	_ok("鐵殼彈開子彈", not _seen(r, 40, 0, true, "clang").is_empty() and r.foes.size() == 1)
	r = _lab()
	_foe(r, F.SHELL, 200)
	_ok("鐵殼踩得死", _seen(r, 60, 0, false, "kill").get("how") == "stomp")
	print("連擊")
	r = _lab()
	r.combo = 12
	r.rows[24][6] = T.SPRING
	r.rows[24][7] = T.SPRING
	_seen(r, 60, 0, false, "spring")
	_ok("彈簧不斷連擊、補滿彈藥", r.combo == 12 and r.ammo == 8 and r.vy < 0)
	r = _lab()
	r.combo = 12
	r.rows[24][6] = T.STONE
	r.rows[24][7] = T.STONE
	e = _seen(r, 60, 0, false, "pay")
	_ok("落地結帳 12 連擊＝39 枚", e.get("coins") == 39 and r.combo == 0)
	r = _lab()
	r.combo = 7
	r._hurt(Rules.Cause.BALL)
	_ok("受傷不斷連擊", r.combo == 7)
	r = _lab()
	r.relics = [R.GRAZE]
	r.combo = 7
	r.rows[24][6] = T.STONE
	r.rows[24][7] = T.STONE
	_seen(r, 60, 0, false, "graze")
	r.step(0, true)
	for i in 5:
		r.step(0, true)
	_ok("輕點不斷：馬上跳走，連擊還在", r.combo == 7 and not r.grounded)
	print("天花板")
	r = Rules.new(cfg, 3)
	e = _seen(r, 900, 0, false, "hurt")
	_ok("站著不動會被天花板刺到（%.1f 秒）" % (r.tick / 60.0), e.get("cause") == Rules.Cause.CEIL and r.tick < 420)
	print("詞條")
	r = _lab()
	r.relics = [R.BLAST]
	_foe(r, F.JELLY, 200)
	_foe(r, F.BALL, 230).x += 90
	_seen(r, 60, 0, false, "blast")
	_ok("踩爆會炸到旁邊的刺球", r.foes.is_empty() and r.combo == 2)
	r = _lab()
	r.relics = [R.SPREAD]
	r.step(0, true)
	_ok("散彈一次三發只用一顆", r.shots.size() == 3 and r.ammo == 7)
	r = _lab()
	r.relics = [R.PAIN]
	r.ammo = 0
	r._hurt(Rules.Cause.BALL)
	_ok("痛痛反擊：補滿加 14 發", r.ammo == 8 and r.shots.size() == 14)
	r = _lab()
	r.relics = [R.AIRSTEP]
	r.ammo = 0
	r.air_steps = 1
	r.step(0, true)
	_ok("空彈再按＝踏空一次", r.vy < -8 and r.ammo == 3 and r.air_steps == 0)
	r = _lab()
	r.relics = [R.BOUNCE]
	r.rows[26][6] = T.STONE
	r.rows[26][7] = T.STONE
	_seen(r, 40, 0, true, "spark")
	_ok("子彈打到石板會彈起來", r.shots.any(func(s): return s.vy < 0))
	r = _lab()
	r.relics = [R.RELOAD]
	r.ammo = 2
	r._spill(r.x, r.feet, 8)
	for i in 40:
		r.step(0, false)
	_ok("撿 8 枚金幣補 2 發", r.ammo == 4)
	r = _lab()
	r.relics = [R.SHARDS]
	r.rows[26][6] = T.BRICK
	r.rows[26][7] = T.BRICK
	_seen(r, 40, 0, true, "break")
	_ok("磚塊碎片會飛出去", r.shots.size() >= 5)
	print("三選一")
	r = _lab()
	for c in 14:
		r.rows[24][c] = T.ALTAR
	_seen(r, 60, 0, false, "altar")
	_ok("踩到祭壇停下來，三張不重複", r.phase == Rules.Phase.ALTAR and r.cards.size() == 3 and r.cards[0] != r.cards[1] and r.cards[1] != r.cards[2])
	r.choose(1)
	_ok("選完繼續掉", r.phase == Rules.Phase.PLAY and r.relics.size() == 1 and not r.grounded)
	r = _lab()
	r.relics = [0, 1, 2, 3, 4, 5, 6, 7]
	r.hp = 1
	r._open_altar(24)
	_ok("詞條都拿完了，祭壇還是有東西選", r.cards == [R.HEAL, R.AMMO])
	print("同樣的操作，結果一樣")
	var a := _run("一般", "air", 5)
	var b := _run("一般", "air", 5)
	_ok("重播一致", a.feet == b.feet and a.got == b.got)
	print("沒過：%d" % bad)


func _run(skill: String, how: String, s: int, first := false) -> Rules:
	var r := Rules.new(cfg, s, first)
	var bot := Bot.new(r, skill, how, s + 1000)
	while r.phase != Rules.Phase.DEAD and r.tick < 60 * 300:
		if r.phase == Rules.Phase.ALTAR:
			r.choose(s % 3)
			continue
		var a := bot.act()
		r.step(a[0], a[1])
	return r


func _sim(skill: String, how: String, n: int) -> void:
	var fl: Array = []
	var sec: Array = []
	var bc: Array = []
	var co: Array = []
	var gu: Array = []
	var why := {}
	var st := {}
	for i in n:
		var r := _run(skill, how, i, skill == "初玩")
		fl.append(r.floor_n())
		sec.append(r.tick / 60.0)
		bc.append(r.best_combo)
		co.append(r.got)
		gu.append(r.kills)
		for h in r.hits:
			var k: String = Rules.Cause.keys()[h.cause]
			why[k] = why.get(k, 0) + 1
		for k in r.stat:
			st[k] = st.get(k, 0) + r.stat[k]
	for a in [fl, sec, bc, co, gu]:
		a.sort()
	var m := n / 2
	for k in st:
		st[k] = roundi(st[k] / float(n))
	print("%s %-5s 層 %d/%d/%d  秒 %d/%d/%d  最高連擊 %d (九成 %d)  金幣 %d  擊殺 %d  受傷 %s  平均 %s" % [skill, how, fl[n / 10], fl[m], fl[n * 9 / 10], sec[n / 10], sec[m], sec[n * 9 / 10], bc[m], bc[n * 9 / 10], co[m], gu[m], why, st])
