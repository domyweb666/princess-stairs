extends "res://scripts/ui/pixel_page.gd"
## 結算頁。平常版：公主坐在地上冒星星，告訴你離紀錄還差幾樓。破紀錄版：金色大字、公主跳起來、灑紙片。
## 下半部是這局拿到的成就；沒有的話放「下一個成就」的進度。
## 寶石升級的局（run.build）比的是樓層，下半部是這局拿了哪些能力、哪幾派集滿、升到幾級、賺幾顆寶石，再一張下一套衣服的目標卡；這個玩法還沒有成就，不放成就按鈕。
## 單純下樓梯的局（run.pure）也比樓層，下半部是成就卡，加上下一套衣服、下一個成就兩張目標卡。
## 連續墜落、踩怪連擊的局（run.dive）比的是分數，下半部上面是成就卡或兩格精彩數字，下面是目標卡：
## 再幾顆寶石可以換下一套衣服，踩怪連擊另外有下一個成就。放得下就兩張，放不下就輪流。
## 動畫走完大約 2 秒，點畫面任何地方可以直接跳到最後；按鈕 0.4 秒後就能按。

const Outfits := preload("res://scripts/outfits.gd")
const PowerArt := preload("res://scripts/ui/power_art.gd")
const SkillArt := preload("res://scripts/ui/skill_art.gd")
const Rules := preload("res://scripts/rules/stairs_rules.gd")

signal cue(sound: String)        # 該播哪個音效（main.gd 接去播）

const LOCK := 0.4                # 剛跳出來這段時間不收按鈕：死掉時手指還按在畫面上
const COUNT_FROM := 0.3
const COUNT_TO := 1.0            # 樓層數字從 0 跑到定位
const CARDS_FROM := 1.2
const CARD_EVERY := 0.4          # 成就一張一張跳出來
const CARD_H := 99.0
const CARD_GAP := 9.0
const SPOTLIGHT := 1.5            # 一次拿很多個時，每個成就輪流亮幾秒
const AD_TOP := 12.0              # 橫幅離安全區上緣多遠
const AD_GAP := 36.0             # 橫幅離標題多遠
const BODY := 927.0              # 標題上緣到「再玩一次」上緣最少要多高（兩張成就卡＋18 px 空隙）
const GOAL_TURN := 3.0            # 目標卡輪流時一張停幾秒

var run := {}                    # Achievements.finish() 的結果
var store: RefCounted
var cause := ""
var hero := {}
var ad_h := 0.0                  # 最上面留給橫幅廣告的高度，0 是沒有
var ground: Texture2D            # 城堡圖集，草地平台在左上角
var power_tex := []
var skill_tex := []
var gem_tex: Texture2D
var _cards_seen := 0
var _counted := false
var _tick_shown := -1


func setup_art(atlas: Texture2D) -> void:
	dress(Outfits.FIRST)
	gem_tex = load("res://assets/items/gem.png")
	ground = atlas
	power_tex = PowerArt.load_tex()
	skill_tex = SkillArt.load_tex()


## 公主換衣服
func dress(id: String) -> void:
	for n in ["bounce_0", "idle_0", "dying_1", "dying_2"]:
		hero[n] = Outfits.tex(id, n)
	queue_redraw()


func show_run(result: Dictionary, save: RefCounted, death_text: String, banner_h: float = 0.0) -> void:
	run = result
	ad_h = banner_h
	store = save
	cause = death_text
	_cards_seen = 0
	_counted = false
	_tick_shown = -1
	open()


## 長螢幕多出來的高度
func _spare() -> float:
	return maxf(0.0, size.y - safe_top - 1184.0)


## 兩顆按鈕的底。有沒有廣告都在同一個位置，手指才不會按錯
func _foot() -> float:
	return size.y - 48.0 - _spare() * 0.3


func banner_top() -> float:
	return safe_top + AD_TOP


## 標題上緣。有橫幅就往下讓
func _head() -> float:
	var y := safe_top + 48.0 + _spare() * 0.3
	if ad_h > 0.0:
		y = maxf(y, banner_top() + ad_h + AD_GAP)
	return _snap(y)


## 放了這麼高的橫幅，下面的東西還擠得下嗎（1280 高的短螢幕擠不下）
func fits_banner(h: float) -> bool:
	return banner_top() + h + AD_GAP + BODY <= _foot() - 198.0


func is_settled() -> bool:
	return t >= CARDS_FROM + CARD_EVERY * maxi(run.got.size(), 1)


## 回傳按到的按鈕；不是按鈕就把動畫跳到最後
func tap(at: Vector2) -> String:
	if t < LOCK:
		return ""
	var key := button_at(at)
	if key == "" and not is_settled():
		t = CARDS_FROM + CARD_EVERY * maxi(run.got.size(), 1)
	return key


func _process(delta: float) -> void:
	if not visible:
		return
	t += minf(delta, 1.0 / 30.0)
	if t >= COUNT_TO and not _counted:
		_counted = true
		cue.emit("record" if run.record else "land")
	elif t > COUNT_FROM and not _counted and int(t * 12.0) != _tick_shown:
		_tick_shown = int(t * 12.0)
		cue.emit("land")
	var cards := _cards_now()
	if cards > _cards_seen:
		_cards_seen = cards
		cue.emit("milestone")
	queue_redraw()


func _cards_now() -> int:
	return clampi(int((t - CARDS_FROM) / CARD_EVERY) + 1, 0, run.got.size()) if t >= CARDS_FROM else 0


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BG)
	if run.is_empty():
		return
	if run.record:
		_draw_confetti(t)
	var y := _head()
	_draw_heading(y)
	_draw_stage(y + 141.0)
	_draw_score(y + 345.0)
	var foot := _foot()
	buttons.erase("goal")
	buttons.erase("goal_badges")
	if _dive():
		var goals := _goals()
		if run.got.is_empty():
			_draw_highlights(y + 654.0, goals.is_empty())
		else:
			_draw_stomp_got(y + 654.0, goals.is_empty())
		_draw_goals(goals, y + 654.0 + 48.0 + CARD_H + CARD_GAP, foot - 198.0 - 12.0)
	elif _build():
		_draw_build(y + 654.0)
		_draw_goals(_goals(), y + 654.0 + 150.0, foot - 198.0 - 12.0)
	elif run.get("pure", false):
		var at := y + 654.0
		if not run.got.is_empty():
			_draw_stomp_got(at, false)
			at += 48.0 + CARD_H + CARD_GAP
		_draw_goals(_goals(), at, foot - 198.0 - 12.0)
	else:
		_draw_cards(y + 654.0, foot - 216.0)
	_button("retry", Rect2(MARGIN, _snap(foot - 198.0), W - MARGIN * 2, 108), "再玩一次", true)
	var half := (W - MARGIN * 2 - 18.0) / 2.0
	if _build():                   # 這個玩法還沒有成就：衣櫃一顆占滿
		buttons.erase("badges")
		_button("outfits", Rect2(MARGIN, _snap(foot - 72.0), W - MARGIN * 2, 72), "衣櫃", false)
		return
	_button("outfits", Rect2(MARGIN, _snap(foot - 72.0), half, 72), "衣櫃", false)
	_button("badges", Rect2(MARGIN + half + 18.0, _snap(foot - 72.0), half, 72), "成就 %d/%d" % [Ach.got_in(store, _mode()), Ach.of(_mode()).size()], false)


func _mode() -> String:
	return "stomp" if run.get("stomp", false) else "pure" if run.get("pure", false) else "classic"


func _dive() -> bool:
	return run.get("dive", false)


func _build() -> bool:
	return run.get("build", false)


## 這一局拿來比紀錄的數字：連續墜落看分數，原本的玩法看樓層
func _value() -> int:
	return run.score if _dive() else run.floor


func _unit() -> String:
	return "分" if _dive() else "樓"


func _draw_heading(y: float) -> void:
	if run.record:
		var first: bool = run.old_best == 0
		_text("第一筆紀錄！" if first else "新紀錄！", W / 2, y, C_GOLD if int(t * 4.0) % 2 == 0 or t > 3.0 else C_TEXT, 72)
	else:
		_text(("拿到 %d 分！" if _dive() else "到第 %d 樓了！") % _value(), W / 2, y, C_TEXT, 72)
	_text(cause, W / 2, y + 90.0, C_DIM)


func _draw_stage(y: float) -> void:
	var zoom := PX * 2
	var floor_y := y + 144.0
	_grass(ground, floor_y)
	var pic: Texture2D
	var hop := 0.0
	if run.record:
		hop = absf(sin(t * 6.0)) * 36.0
		pic = hero["bounce_0" if hop > 9.0 else "idle_0"]
	else:
		pic = hero["dying_2" if t < 0.5 else "dying_1"]
	_pic(pic, Vector2(W / 2 - 72.0, floor_y - pic.get_height() * zoom - hop), zoom)


func _draw_score(y: float) -> void:
	var r := Rect2(MARGIN, y, W - MARGIN * 2, 285)
	_box(r, C_GOLD if run.record else C_TEXT)
	var share := clampf((t - COUNT_FROM) / (COUNT_TO - COUNT_FROM), 0.0, 1.0)
	var left := r.position.x + r.size.x * 0.25
	var right := r.position.x + r.size.x * 0.75
	_text("這一局", left, y + 21.0, C_DIM)
	_text(str(int(round(_value() * share))), left, y + 63.0, C_GOLD if run.record else C_TEXT, 72)
	_text("原本紀錄" if run.record else ("最高分" if _dive() else "最高紀錄"), right, y + 21.0, C_DIM)
	_text(str(run.old_best), right, y + 63.0, C_TEXT, 72)
	var bar := Rect2(r.position.x + 30.0, y + 159.0, r.size.x - 60.0, 12.0)
	if run.record:
		_bar(bar, share, C_BAR)
	else:
		_bar(bar, share * _value() / maxf(run.old_best, 1.0), C_BAR)
	if share >= 1.0:
		_text(_gap_text(), W / 2, y + 183.0, C_GOLD if run.record else C_TEXT)
	var foot_note := "第 %d 樓　撐了 %d 秒　踩死 %d" % [run.floor, run.seconds, run.kills] if _dive() \
		else "撐了 %d 秒　踩死 %d" % [run.seconds, run.kills] if _build() \
		else "撐了 %d 秒" % run.seconds if run.get("pure", false) \
		else "撐了 %d 秒　踩死 %d　道具 %d" % [run.seconds, run.kills, run.items]
	_text(foot_note, W / 2, y + 231.0, C_DIM)


func _gap_text() -> String:
	if run.record:
		return "下次要超過 %d %s" % [_value(), _unit()] if run.old_best == 0 else "比原本多了 %d %s" % [_value() - run.old_best, _unit()]
	if _value() == run.old_best:
		return "跟紀錄一樣，就差 1 %s！" % _unit()
	return "再 %d %s就破紀錄" % [run.old_best - _value() + 1, _unit()]


## 這局的精彩數字，一格一格跳出來。all：沒有目標卡要放，就兩排兩格；不然只有上面那排
func _draw_highlights(y: float, all: bool) -> void:
	if t < COUNT_TO:
		return
	var powers: Array = run.get("powers", [])
	if powers.any(func(v): return v > 0):
		_draw_powers(powers, y)
	else:
		_text("這局的精彩", W / 2, y, C_DIM)
	var list := [["最高連續", run.chain], ["一次最深", run.fall], ["寶石", run.gems], ["撞碎", run.smashed]]
	if run.get("stomp", false):
		list = [["最長一串", run.chain], ["一次最多", run.pot], ["寶石", run.gems], ["踩碎", run.smashed]]
	_draw_numbers(list if all else list.slice(0, 2), y + 48.0)


## 踩怪連擊、單純下樓梯拿到成就：一張卡（好幾個就輪流）。numbers：沒有目標卡要放，下面補一排精彩數字
func _draw_stomp_got(y: float, numbers: bool) -> void:
	var total: int = run.got.size()
	_text("拿到成就！" if total == 1 else "拿到 %d 個成就！" % total, W / 2, y, C_GOLD)
	var shown := _cards_now()
	if shown > 0:
		var now := shown - 1
		if is_settled():
			now = int((t - CARDS_FROM - CARD_EVERY * total) / SPOTLIGHT) % total
		var a: Dictionary = Ach.find(run.got[now])
		_draw_card(a, y + 48.0, badge_tex[a.id], a.desc, C_GOLD)
	if numbers:
		_draw_numbers([["最長一串", run.chain], ["一次最多", run.pot]], y + 48.0 + CARD_H + CARD_GAP)


## 還可以往哪裡努力：["outfit", 衣服]、["badge", 成就]。連續墜落沒有成就
func _goals() -> Array:
	var out := []
	var o := Outfits.next(store.owned)
	if not o.is_empty():
		out.append(["outfit", o])
	if _mode() != "classic":
		var a := Ach.next_goal(store, _mode())
		if not a.is_empty():
			out.append(["badge", a])
	return out


func _draw_goals(goals: Array, y: float, bottom: float) -> void:
	if goals.is_empty() or t < COUNT_TO:
		return
	if y + CARD_H * goals.size() + CARD_GAP * (goals.size() - 1) > bottom:
		goals = [goals[int(maxf(0.0, t - CARDS_FROM - CARD_EVERY) / GOAL_TURN) % goals.size()]]
	for i in goals.size():
		var at := y + i * (CARD_H + CARD_GAP)
		if goals[i][0] == "outfit":
			_draw_outfit_goal(goals[i][1], at)
		else:
			var a: Dictionary = goals[i][1]
			var now: int = Ach.stats(store, _mode())[a.stat]
			buttons["goal_badges"] = _goal_card(at, badge_tex[a.id + "_off"], a.name, "%d/%d" % [now, a.goal], C_DIM, a.desc, C_DIM, float(now) / a.goal)


## 下一套衣服：條從這局之前的寶石數跑到現在。在衣櫃花掉寶石再回來就直接照現在的數字畫
func _draw_outfit_goal(o: Dictionary, y: float) -> void:
	var fresh: bool = run.get("wallet", -1) == store.gems
	var earned: int = run.get("earned", 0) if fresh else 0
	var share := clampf((t - COUNT_TO) / (CARDS_FROM + CARD_EVERY - COUNT_TO), 0.0, 1.0)
	var now: float = store.gems - earned * (1.0 - share)
	var enough: bool = store.gems >= o.price
	var r := _goal_card(y, Outfits.tex(o.id, "idle_0"), o.name, "+%d" % earned if earned > 0 else "", C_TEXT,
		"可以換了！" if enough else "再 %d 顆寶石就能換" % (o.price - store.gems), C_GOLD if enough else C_DIM, now / o.price)
	if earned > 0:
		var w := text_w("+%d" % earned)
		_pic(gem_tex, Vector2(r.end.x - 18.0 - w - 6.0 - gem_tex.get_width() * PX, y + 27.0 - gem_tex.get_height() * PX / 2.0), PX)
	buttons["goal"] = r


## 目標卡：圖、名字、右上角的數字、一行說明、底下一條進度
func _goal_card(y: float, tex: Texture2D, title: String, side: String, side_col: Color, desc: String, desc_col: Color, share: float) -> Rect2:
	var r := Rect2(MARGIN, y, W - MARGIN * 2, CARD_H)
	_box(r, C_LOW)
	_pic(tex, Vector2(MARGIN + 18.0, r.end.y - 12.0 - tex.get_height() * PX), PX)
	_text(title, MARGIN + 108.0, y + 6.0, C_TEXT, 36, -1)
	_text(side, r.end.x - 18.0, y + 6.0, side_col, 36, 1)
	_text(desc, MARGIN + 108.0, y + 45.0, desc_col, 36, -1)
	_bar(Rect2(MARGIN + 108.0, y + 87.0, r.size.x - 126.0, 6), share, C_BAR)
	return r

func _draw_numbers(list: Array, y: float) -> void:
	var cell := Vector2((W - MARGIN * 2 - CARD_GAP * 2) / 2.0, CARD_H)
	for i in list.size():
		if t < CARDS_FROM + i * 0.12:
			return
		var r := Rect2(Vector2(MARGIN + (i % 2) * (cell.x + CARD_GAP * 2), y + (i / 2) * (CARD_H + CARD_GAP)), cell)
		_box(r, C_LOW)
		var s := str(list[i][1])
		var px := 72 if text_w(s, 72) <= cell.x - 36.0 - text_w(list[i][0]) - 12.0 else 36
		_text(list[i][0], r.position.x + 18.0, r.get_center().y - font.get_height(36) / 2.0, C_DIM, 36, -1)
		_text(s, r.end.x - 18.0, r.get_center().y - font.get_height(px) / 2.0, C_TEXT, px, 1)


## 寶石升級：這局拿了哪些能力（圖示加等級，集滿的那一派外面一圈金框）、每一派拿到幾個、升到幾級、賺幾顆寶石
func _draw_build(y: float) -> void:
	if t < COUNT_TO:
		return
	var skills: Array = run.skills
	var full: Array = run.full
	var have := range(skills.size()).filter(func(i): return skills[i] > 0)
	if have.is_empty():
		_text("這局還沒拿到能力", W / 2, y, C_DIM)
	var step := 60.0 if have.size() <= 10 else 54.0        # 全部都拿到也要排得下一行
	for i in have.size():
		var id: int = have[i]
		var flow := Rules.flow_of(id)
		var cx := _snap(W / 2 + (i - (have.size() - 1) / 2.0) * step)
		if flow >= 0 and full[flow]:
			_box(Rect2(cx - 24.0, y - 9.0, 48, 48), C_GOLD)
		_pic(skill_tex[id][0], Vector2(cx - 18.0, y - 3.0), PX)
		if flow >= 0:
			SkillArt.pips(self, Vector2(cx, _snap(y + 42.0)), Rules.max_level(id), skills[id], SkillArt.FLOW_COLS[flow])
		else:
			SkillArt.combo_pips(self, Vector2(cx, _snap(y + 42.0)), id)
	for flow in full.size():
		var n := range(Rules.FLOW_SIZE).filter(func(j): return skills[flow * Rules.FLOW_SIZE + j] > 0).size()
		_text("%s 集滿" % SkillArt.FLOW_NAMES[flow] if full[flow] else "%s %d/%d" % [SkillArt.FLOW_NAMES[flow], n, Rules.FLOW_SIZE],
			W / 2 + (flow - 1) * 204.0, y + 54.0, C_GOLD if full[flow] else SkillArt.FLOW_COLS[flow] if n > 0 else C_LOW)
	# 最短的螢幕（1280 高）下面只剩一張目標卡的位置，所以等級和寶石寫成一行字，不用兩格大數字
	_text("升到 Lv %d" % run.level, W / 2 - 150.0, y + 99.0)
	var s := "賺到 %d 顆" % run.gems
	_pic(gem_tex, Vector2(W / 2 + 150.0 - text_w(s) / 2.0 - 33.0, y + 105.0), PX)
	_text(s, W / 2 + 150.0, y + 99.0)


## 踩怪連擊：這局拿到的能力，放在「這局的精彩」那行的位置
func _draw_powers(powers: Array, y: float) -> void:
	var have := range(powers.size()).filter(func(i): return powers[i] > 0)
	for i in have.size():
		var cx := _snap(W / 2 + (i - (have.size() - 1) / 2.0) * 60.0)
		_pic(power_tex[have[i]][0], Vector2(cx - 18.0, y - 6.0), PX)
		PowerArt.pips(self, Vector2(cx, _snap(y + 33.0)), powers[have[i]], powers[have[i]])


func _draw_cards(y: float, bottom: float) -> void:
	if run.got.is_empty():
		if t >= COUNT_TO:
			_draw_next(y)
		return
	var fit := maxi(1, int((bottom - y - 48.0 + CARD_GAP) / (CARD_H + CARD_GAP)))
	var total: int = run.got.size()
	_text("拿到成就！" if total == 1 else "拿到 %d 個成就！" % total, W / 2, y, C_GOLD)
	var shown := _cards_now()
	if total > fit:
		_draw_row(y + 48.0, shown)
		return
	for i in shown:
		var a: Dictionary = Ach.find(run.got[i])
		_draw_card(a, y + 48.0 + i * (CARD_H + CARD_GAP), badge_tex[a.id], a.desc, C_GOLD)


## 卡片放不下：徽章排成一排，下面輪流寫每一個的名字和條件
func _draw_row(y: float, shown: int) -> void:
	if shown == 0:
		return
	var total: int = run.got.size()
	var now := shown - 1
	if is_settled():
		now = int((t - CARDS_FROM - CARD_EVERY * total) / SPOTLIGHT) % total
	_box(Rect2(MARGIN, y, W - MARGIN * 2, CARD_H * 2 + CARD_GAP), C_GOLD)
	var step := minf(96.0, (W - MARGIN * 2 - 24.0) / total)
	for i in shown:
		var cx := W / 2 + (i - (total - 1) / 2.0) * step
		_pic(badge_tex[run.got[i]], Vector2(cx - 36.0, y + 15.0), PX)
		if i == now:
			draw_rect(Rect2(_snap(cx - 24.0), _snap(y + 96.0), 48, 6), C_GOLD)
	var a: Dictionary = Ach.find(run.got[now])
	_text(a.name, W / 2, y + 111.0, C_GOLD)
	_text(a.desc, W / 2, y + 153.0, C_DIM)


func _draw_next(y: float) -> void:
	var a: Dictionary = Ach.next_goal(store, "classic")
	if a.is_empty():
		var rest := Ach.of("classic").size() - Ach.got_in(store, "classic")
		_text("成就全部拿完了！" if rest == 0 else "還有 %d 個成就沒拿到" % rest, W / 2, y + 48.0, C_GOLD)
		return
	_text("下一個成就", W / 2, y, C_DIM)
	var now: int = Ach.stats(store)[a.stat]
	_draw_card(a, y + 48.0, badge_tex[a.id + "_off"], a.desc, C_LOW)
	_bar(Rect2(MARGIN, y + 48.0 + CARD_H + CARD_GAP, W - MARGIN * 2, 12), float(now) / a.goal, C_BAR)
	_text("%d / %d" % [now, a.goal], W / 2, y + 48.0 + CARD_H + 30.0, C_DIM)


func _draw_card(a: Dictionary, y: float, tex: Texture2D, desc: String, line: Color) -> void:
	_box(Rect2(MARGIN, y, W - MARGIN * 2, CARD_H), line)
	_pic(tex, Vector2(MARGIN + 18.0, y + 12.0), PX)
	_text(a.name, MARGIN + 108.0, y + 9.0, C_GOLD if line == C_GOLD else C_TEXT, 36, -1)
	_text(desc, MARGIN + 108.0, y + 51.0, C_DIM, 36, -1)
