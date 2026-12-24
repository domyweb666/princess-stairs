extends SceneTree
## 變大變小玩法的檢查。跑法：godot --headless --path . -s res://scripts/lab/size_check.gd
## 看四件事：樓層生成都合格、同一個 seed 重跑一樣、複本往前跑跟本尊一樣、亂按加亂拿能力不會進到不合理的狀態；另外看存檔讀寫。

const Rules := preload("res://scripts/size/size_rules.gd")
const Levels := preload("res://scripts/size/size_levels.gd")
const Table := preload("res://scripts/size/size_table.gd")
const Store := preload("res://scripts/save_store.gd")

var bad := 0


func _init() -> void:
	var t := Table.load_size("res://data/stairs_size.json")
	_need(t.errors.is_empty(), "難度表：%s" % t.errors)
	_check_rows(t)
	_check_runs(t)
	_check_offers(t)
	_check_store()
	print("全部通過" if bad == 0 else "有 %d 個問題" % bad)
	quit(1 if bad > 0 else 0)


func _need(ok: bool, text: String) -> void:
	if not ok:
		bad += 1
		if bad <= 20:
			print("不對：", text)


func _check_rows(t: Table) -> void:
	var fallback := 0
	var sealed := 0
	for s in 40:
		var lv := Levels.new(s, t)
		lv.ensure(400)
		fallback += lv.fallback_count
		sealed += lv.sealed.size()
		for k in lv.generated_count():
			var end := 0
			for p in range(lv.plat_first[k], lv.plat_first[k] + lv.plat_count[k]):
				var gap: int = lv.plat_left[p] - end
				_need(gap == 0 or gap == Levels.CELL_W or gap >= 4 * Levels.CELL_W, "seed %d 第 %d 層的洞寬 %d" % [s, k, gap / 384])
				_need(lv.plat_right[p] - lv.plat_left[p] >= 3 * Levels.CELL_W, "seed %d 第 %d 層有太窄的地板" % [s, k])
				end = lv.plat_right[p]
			_need(k == 0 or not lv.is_rest(k) or lv.plat_count[k] == 3, "休息層要三塊")
			_need(not (lv.sealed.has(k) and lv.sealed.has(k - 1)), "連兩層封死")
	print("樓層：16000 層，備案 %d 次，封死 %d 層" % [fallback, sealed])


func _check_runs(t: Table) -> void:
	var rng := RandomNumberGenerator.new()
	var floors := 0
	var ends := {}
	for s in 240:
		rng.seed = s
		var a := Rules.new(Levels.new(s, t))
		var b := Rules.new(Levels.new(s, t))
		for i in s % 7:
			var id := rng.randi() % Rules.SKILLS
			a.learn(id)
			b.learn(id)
		var move := 0
		for i in 5400:
			if rng.randi() % 14 == 0:
				move = rng.randi() % 3
			var act := move | (Rules.SHED if rng.randi() % 90 == 0 else 0)
			a.step(act)
			b.step(act)
			if i % 400 == 0:
				b = b.clone()
			_need(a.size >= 1 and a.size <= Rules.SIZE_MAX, "大小 %d" % a.size)
			_need(a.x >= Rules.HALF[a.size] and a.x <= Levels.WORLD_W - Rules.HALF[a.size], "seed %d 跑出牆外 x=%d" % [s, a.x / 16])
			_need(a.on_plat < 0 or not a.smashed.has(a.on_plat), "seed %d 站在碎掉的地板上" % s)
			_need(a.kids <= Rules.KIDS_MAX and a.shield <= 1, "寶寶或護盾太多")
			if i % 60 == 0:
				_need(a.state_hash() == b.state_hash(), "seed %d 第 %d 拍兩份不一樣" % [s, i])
			if a.is_over():
				break
		floors += a.floor_count()
		ends[a.death] = ends.get(a.death, 0) + 1
	print("亂按 240 局：平均 %d 樓，結局 %s" % [floors / 240, ends])


## 手上有一半的，休息層一定給另外一半；三個不重複、不給已經有的
func _check_offers(t: Table) -> void:
	for s in 300:
		var r := Rules.new(Levels.new(s, t))
		for k in range(19, 420, 20):
			var o := Array(r.offers(k))
			var half := range(Rules.SKILLS).filter(func(i): return not r.has[i] and r.has[i ^ 1])
			_need(half.is_empty() or o.any(func(i): return half.has(i)), "沒有給另外一半")
			for i in o:
				_need(i == Rules.Skill.GIFT or not r.has[i] and o.count(i) == 1, "重複的選項 %s" % str(o))
			r.learn(o[s % 3])


func _check_store() -> void:
	var path := "user://size_check.cfg"
	var old := ConfigFile.new()            # tf-7 的存檔：沒有 size_best
	for v in [["best", 57], ["mode", "dive"], ["dive_best", 900], ["stomp_best", 40], ["stomp_rules", 2]]:
		old.set_value("game", v[0], v[1])
	old.set_value("wallet", "gems", 120)
	old.save(path)
	var a := Store.new(path)
	a.load_file([])
	_need(a.problem == "" and a.best == 57 and a.mode == "dive" and a.dive_best == 900 and a.stomp_best == 40 and a.gems == 120 and a.size_best == 0, "舊存檔讀不對")
	a.turn_mode(1)
	a.turn_mode(1)
	_need(a.mode == "size", "玩法換不到變大變小")
	a.size_best = 321
	a.save()
	var b := Store.new(path)
	b.load_file([])
	_need(b.mode == "size" and b.top() == 321 and b.best == 57 and b.dive_best == 900 and b.stomp_best == 40 and b.gems == 120, "存回去讀出來不一樣")
	DirAccess.remove_absolute(path)
	print("存檔：舊的讀得進來，新的寫得回去")
