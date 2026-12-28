extends "res://scripts/ui/pixel_page.gd"
## 寶石升級玩法的升級選卡：遊戲畫面變暗，三張直的牌左中右排開，點一張拿那個能力。
## 這裡只管畫和回報點到第幾張，真正選卡是 main.gd 呼叫 rules.choose()。
## 防誤觸：升級那一刻大拇指多半正按著螢幕在移動，所以跳出來 LOCK 秒內不收（底下還沒寫「點一張就選」），
## 而且要「跳出來之後才按下去、在同一張牌上放開」才算；按著滑出牌就取消。
## 出場：三張牌從下面依序滑上來、翻開（DEAL_END 秒內做完，比 LOCK 短）。
## 選完：選中的往上跳一下，另外兩張掉下去；這 LEAVE 秒 visible 還是 true，但 is_open() 是 false，不收任何操作。

const Rules := preload("res://scripts/rules/stairs_rules.gd")
const SkillArt := preload("res://scripts/ui/skill_art.gd")

const LOCK := 0.4
const DEAL_STEP := 0.05          # 下一張牌晚多久出發
const SLIDE := 0.13              # 一張牌滑上來多久
const FLIP_AT := 0.1             # 出發後多久開始翻
const FLIP := 0.12
const DEAL_END := DEAL_STEP * 2 + FLIP_AT + FLIP
const LEAVE := 0.27
const HOP := 0.18                # 選中的牌跳起來落回去多久，剩下的時間收起來
const HOP_H := 48.0

const CARD_W := 222.0
const GAP := 15.0
const SIDE := 12.0               # 牌離螢幕邊多遠：SIDE * 2 + CARD_W * 3 + GAP * 2 = 720
const EDGE := 6.0                # 牌框多粗
const LINE_H := 42.0
# 牌面由上到下，從牌的上緣算
const TAG_Y := 18.0
const ICON_Y := 69.0
const ICON_BOX := 156.0
const NAME_Y := 234.0
const PIPS_Y := 294.0
const TEXT_Y := 318.0
const TEXT_LINES := 4            # 效果最多幾行
const BAND_Y := 495.0            # 派別色帶
const BAND_H := 42.0
const FULL_LINES := 2            # 集滿的效果最多幾行
const CARD_H := 609.0
const GOLD_MORE := 87.0          # 三張裡有會集滿的，牌就都加高這麼多，寫集滿效果
const HEAD_H := 96.0             # 標題框
const HEAD_GAP := 24.0
const FOOT_H := 57.0
const NAME_PX := 48

const C_CARD := Color("1a1c2c")
const C_BACK := Color("29366f")  # 圖示的底、牌背
const C_NEW := Color("a7f070")   # 新的、這次會升到的那一格
const C_REST := Color("566c86")  # 還沒有的等級

var rules: Rules
var offers: PackedInt64Array = []
var cards: Array[Dictionary] = []     # 發牌那一刻的牌面。選完 rules 馬上就變了，退場動畫還要畫原來的
var top := 0.0                   # 上面這一段是愛心、經驗條、手上的能力，不蓋暗，選的時候看得到
var tex := []
var heart_tex: Array[Texture2D] = []
var gem_tex: Texture2D
var shade: ImageTexture
var name_font: FontVariation     # 牌的名字用：字距少一點，四個字才放得進牌
var held := -1                   # 按著第幾張
var held_by := -1                # 哪一根手指按的
var picked := -1                 # 選了第幾張，正在退場
var leave_t := 0.0
var more := false                # 後面還要再選一次：退場時背景不亮回來


func setup_art() -> void:
	tex = SkillArt.load_tex()
	heart_tex = [load("res://assets/ui/heart.png"), load("res://assets/ui/heart_off.png")]
	gem_tex = load("res://assets/items/gem.png")
	name_font = FontVariation.new()
	name_font.base_font = font
	name_font.spacing_glyph = -NAME_PX / 12      # 字型一個字 12 點、字距 2 點，48 級字一點是 4 px
	# 變暗不用半透明（會混出調色盤外的顏色）：鋪一層網點，四格裡三格蓋底色
	var img := Image.create(6, 6, false, Image.FORMAT_RGBA8)
	img.fill(C_BG)
	img.fill_rect(Rect2i(0, 0, 3, 3), Color(0, 0, 0, 0))
	shade = ImageTexture.create_from_image(img)
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED


func show_offers(r: Rules, hud_bottom: float) -> void:
	rules = r
	top = hud_bottom
	held = -1
	held_by = -1
	picked = -1
	deal(r.offers_now())
	open()


## 把這三個能力的牌面記下來
func deal(ids: PackedInt64Array) -> void:
	offers = ids
	cards.clear()
	for id in ids:
		var flow := Rules.flow_of(id)
		var have: int = rules.skills[id] if flow >= 0 else 0
		var owned: Array[bool] = []
		for j in (Rules.FLOW_SIZE if flow >= 0 else 0):
			owned.append(rules.skills[flow * Rules.FLOW_SIZE + j] > 0)
		var gold := completes(id)
		var band := ""
		if gold:
			band = SkillArt.FLOW_NAMES[flow] + "集滿！"
		elif Rules.is_combo(id):
			band = "＋".join(SkillArt.combo_flows(id).map(func(f: int) -> String: return SkillArt.FLOW_NAMES[f]))
		elif flow >= 0:
			band = SkillArt.FLOW_NAMES[flow] + (" 集滿" if rules.full[flow] else " %d/%d" % [rules.flow_count(flow), Rules.FLOW_SIZE])
		cards.append({"id": id, "flow": flow, "have": have, "owned": owned, "gold": gold, "band": band, "hp": rules.hp,
			"mix": SkillArt.combo_cols(id) if Rules.is_combo(id) else [],
			"text": SkillArt.card_effect(id, have + 1), "full": SkillArt.card_full(flow) if gold else PackedStringArray()})
	queue_redraw()


## 選好第 i 張，開始退場，演完自己關掉
func leave(i: int, again: bool) -> void:
	picked = i
	leave_t = 0.0
	more = again
	held = -1
	held_by = -1
	queue_redraw()


func close() -> void:
	picked = -1
	super()


## 可以選了
func is_open() -> bool:
	return visible and t >= LOCK and picked < 0


func _process(delta: float) -> void:
	if not visible:
		return
	var step := minf(delta, 1.0 / 30.0)
	t += step
	if picked >= 0:
		leave_t += step
		if leave_t >= LEAVE:
			close()
	queue_redraw()


func _card_h() -> float:
	return CARD_H + (GOLD_MORE if cards.any(func(c: Dictionary) -> bool: return c.gold) else 0.0)


## 整組（標題加三張牌）的上緣。多出來的高度上下各分一半：上面有嘴巴和愛心，牌自然落在畫面中間偏下
func _block_top() -> float:
	var spare := size.y - top - HEAD_H - HEAD_GAP - _card_h() - FOOT_H
	return _snap(top + maxf(0.0, spare) / 2.0)


func card_rect(i: int) -> Rect2:
	return Rect2(SIDE + i * (CARD_W + GAP), _block_top() + HEAD_H + HEAD_GAP, CARD_W, _card_h())


func head_rect() -> Rect2:
	var w := _snap(text_w("升級！選一個", 72) / 2.0) * 2.0 + 48.0
	return Rect2(_snap((W - w) / 2.0), _block_top(), w, HEAD_H)


func card_at(at: Vector2) -> int:
	for i in offers.size():
		if card_rect(i).has_point(at):
			return i
	return -1


func press(finger: int, at: Vector2) -> void:
	if not is_open() or held >= 0:
		return
	held = card_at(at)
	held_by = finger if held >= 0 else -1


func drag(finger: int, at: Vector2) -> void:
	if finger == held_by and card_at(at) != held:
		held = -1
		held_by = -1


## 放開手指：選到第幾張，沒選到回傳 -1
func release(finger: int, at: Vector2) -> int:
	if finger != held_by:
		return -1
	var i := held if card_at(at) == held else -1
	held = -1
	held_by = -1
	return i


## 鍵盤 1、2、3（電腦測試用）
func key(i: int) -> int:
	return i if is_open() and i >= 0 and i < offers.size() else -1


## 選了這張，這一派就集滿
func completes(id: int) -> bool:
	var flow := Rules.flow_of(id)
	return flow >= 0 and rules.skills[id] == 0 and not rules.full[flow] and rules.flow_count(flow) == Rules.FLOW_SIZE - 1


func name_w(s: String) -> float:
	return name_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_PX).x


func _draw() -> void:
	if rules == null or cards.is_empty():
		return
	if picked < 0 or more:
		draw_texture_rect(shade, Rect2(0, top, W, size.y - top), true)
	if picked < 0:
		var head := head_rect()
		_edge(head, C_GOLD, C_CARD)
		_text("升級！選一個", W / 2, head.position.y + 9.0, C_GOLD, 72)
		if t >= LOCK:
			var foot := card_rect(0).end.y + 15.0
			draw_string_outline(font, Vector2(_snap(W / 2 - text_w("點一張就選") / 2.0), _snap(foot) + font.get_ascent(36)), "點一張就選", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, 12, C_BG)
			_text("點一張就選", W / 2, foot, C_DIM)
	for i in cards.size():
		if picked >= 0:
			_draw_leaving(i)
		else:
			_draw_dealt(i)


## 發牌：滑上來、從牌背翻成正面。位置和寬度都對齊 3 px
func _draw_dealt(i: int) -> void:
	var r := card_rect(i)
	var at := t - i * DEAL_STEP
	if at <= 0.0:
		return
	var away := 1.0 - minf(1.0, at / SLIDE)
	r.position.y = _snap(r.position.y + (size.y - r.position.y) * away * away)
	var turn := clampf((at - FLIP_AT) / FLIP, 0.0, 1.0)
	var share := absf(cos(PI * turn))
	if turn < 0.5:
		_draw_back(_narrow(r, share))
	elif turn < 1.0:
		_draw_blank(cards[i], _narrow(r, share), share)
	else:
		_draw_card(cards[i], r, held == i)


## 退場：選中的跳一下再收起來，另外兩張掉出畫面
func _draw_leaving(i: int) -> void:
	var r := card_rect(i)
	if i != picked:
		var fall := leave_t / HOP
		if fall < 1.0:
			r.position.y = _snap(r.position.y + (size.y - r.position.y) * fall * fall)
			_draw_card(cards[i], r, false)
		return
	r.position.y -= _snap(HOP_H * sin(PI * minf(1.0, leave_t / HOP)))
	if leave_t < HOP:
		_draw_card(cards[i], r, true)
	else:
		var share := 1.0 - (leave_t - HOP) / (LEAVE - HOP)
		_draw_blank(cards[i], _narrow(r, share), share)


## 翻牌時變窄的框，左右對稱
func _narrow(r: Rect2, share: float) -> Rect2:
	var cut := _snap(r.size.x * (1.0 - share) / 2.0)
	cut = minf(cut, r.size.x / 2.0 - EDGE)
	return Rect2(r.position.x + cut, r.position.y, r.size.x - cut * 2.0, r.size.y)


## 粗框方塊：框是 EDGE 粗，直角
func _edge(r: Rect2, line: Color, fill: Color) -> void:
	draw_rect(r, line)
	draw_rect(r.grow(-EDGE), fill)


## 合體卡：左右各一派的顏色
func _halves(r: Rect2, cols: Array) -> void:
	var half := _snap(r.size.x / 2.0)
	draw_rect(Rect2(r.position, Vector2(half, r.size.y)), cols[0])
	draw_rect(Rect2(r.position.x + half, r.position.y, r.size.x - half, r.size.y), cols[1])


## 牌的框。合體卡左半邊、右半邊各是一派的顏色
func _frame_of(c: Dictionary, r: Rect2, fill: Color) -> void:
	if c.mix.is_empty():
		_edge(r, _line_col(c), fill)
	else:
		_halves(r, c.mix)
		draw_rect(r.grow(-EDGE), fill)


func _draw_back(r: Rect2) -> void:
	_edge(r, C_TEXT, C_BACK)
	var share := r.size.x / CARD_W
	var w := _snap(gem_tex.get_width() * 12.0 * share / 2.0) * 2.0
	draw_texture_rect(gem_tex, Rect2(r.get_center().x - w / 2.0, _snap(r.get_center().y - 48.0), w, 96), false)


## 翻到一半的正面：只有框、圖示、色帶，字等翻平了才寫
func _draw_blank(c: Dictionary, r: Rect2, share: float) -> void:
	_frame_of(c, r, C_CARD)
	var w := _snap(ICON_BOX * share / 2.0) * 2.0
	var x := r.position.x + (r.size.x - w) / 2.0
	draw_rect(Rect2(x, r.position.y + ICON_Y, w, ICON_BOX), C_BACK)
	w = _snap(144.0 * share / 2.0) * 2.0
	draw_texture_rect(tex[c.id][0], Rect2(r.position.x + (r.size.x - w) / 2.0, r.position.y + ICON_Y + 6.0, w, 144), false)
	if c.flow >= 0:
		draw_rect(Rect2(r.position.x, _band_y(c, r), r.size.x, BAND_H), _line_col(c))
	elif not c.mix.is_empty():
		_halves(Rect2(r.position.x, _band_y(c, r), r.size.x, BAND_H), c.mix)


func _line_col(c: Dictionary) -> Color:
	return C_GOLD if c.gold else SkillArt.FLOW_COLS[c.flow] if c.flow >= 0 else C_DIM


## 集滿的牌色帶下面多兩行字，其他牌的色帶貼著底
func _band_y(c: Dictionary, r: Rect2) -> float:
	return r.position.y + BAND_Y if c.gold else r.end.y - CARD_H + BAND_Y


func _draw_card(c: Dictionary, r: Rect2, down: bool) -> void:
	var flow: int = c.flow
	var have: int = c.have
	var mid := r.get_center().x
	var y := r.position.y
	var line := _line_col(c)
	if c.gold:                       # 會集滿的牌：雙線金框，外面那圈畫在牌和牌的縫裡
		var ring := r.grow(PX * 2)
		draw_rect(ring, C_GOLD)
		draw_rect(ring.grow(-PX), C_BG)
	if down:
		_edge(r, C_TEXT, C_MAIN)
	else:
		_frame_of(c, r, C_CARD)
	# 小標籤
	var tag := "新的" if have == 0 else "升 %d 級" % (have + 1)
	if flow < 0:
		tag = "補血" if c.id == Rules.Skill.HEART else "合體" if Rules.is_combo(c.id) else "禮物"
	var tag_w := _snap(text_w(tag) / 2.0) * 2.0 + 12.0
	var tag_r := Rect2(_snap(mid - tag_w / 2.0), y + TAG_Y, tag_w, 42)
	if c.mix.is_empty():
		draw_rect(tag_r, C_DIM if flow < 0 else C_NEW if have == 0 else C_TEXT)
	else:
		_halves(tag_r, c.mix)
	_text(tag, mid + 1.5, y + TAG_Y + 1.5, C_BG)
	# 圖示、名字、等級
	draw_rect(Rect2(mid - ICON_BOX / 2.0, y + ICON_Y, ICON_BOX, ICON_BOX), C_BACK)
	_pic(tex[c.id][0], Vector2(mid - 72.0, y + ICON_Y + 6.0), 12.0)
	var title := SkillArt.title(c.id)
	draw_string(name_font, Vector2(_snap(mid - name_w(title) / 2.0), y + NAME_Y + font.get_ascent(NAME_PX)), title, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_PX, C_TEXT)
	if flow >= 0:
		for i in Rules.SKILL_MAX:
			draw_rect(Rect2(mid - 24.0 + i * 18.0, y + PIPS_Y, 12, 12), C_TEXT if i < have else C_NEW if i == have else C_REST)
	for i in c.text.size():
		_text(c.text[i], mid, y + TEXT_Y + i * LINE_H)
	# 下面：哪一派、拿到幾個
	var by := _band_y(c, r)
	if flow >= 0:
		draw_rect(Rect2(r.position.x, by, r.size.x, BAND_H), C_TEXT if down else line)
		_text(c.band, mid, by + 1.5, C_BG)
		for i in c.full.size():
			_text(c.full[i], mid, by + BAND_H + 6.0 + i * LINE_H, C_TEXT if down else C_GOLD)
	elif not c.mix.is_empty():
		if down:
			draw_rect(Rect2(r.position.x, by, r.size.x, BAND_H), C_TEXT)
		else:
			_halves(Rect2(r.position.x, by, r.size.x, BAND_H), c.mix)
		_text(c.band, mid, by + 1.5, C_BG)
	var iy := r.end.y - 57.0
	if flow < 0 and c.mix.is_empty():                     # 愛心、寶石袋沒有色帶，小圖擺在字和牌底的中間
		iy = _snap((y + TEXT_Y + c.text.size() * LINE_H + r.end.y) / 2.0 - 18.0)
	if flow >= 0:
		for j in Rules.FLOW_SIZE:
			var sid: int = flow * Rules.FLOW_SIZE + j
			var x := mid - 78.0 + j * 60.0
			if sid == c.id:
				draw_rect(Rect2(x - 6.0, iy - 6.0, 48, 48), C_TEXT if down else line)
				draw_rect(Rect2(x - 3.0, iy - 3.0, 42, 42), C_BACK)
			_pic(tex[sid][0 if c.owned[j] or sid == c.id else 1], Vector2(x, iy), PX)
	elif c.id == Rules.Skill.HEART:  # 現在幾條命，補的那一顆一閃一閃
		var x := mid - (rules.full_hp * 39.0 - 6.0) / 2.0
		for h in rules.full_hp:
			var on: bool = h < c.hp or (h == c.hp and int(t * 4.0) % 2 == 0)
			_pic(heart_tex[0 if on else 1], Vector2(x + h * 39.0, iy + 3.0), PX)
	elif Rules.is_combo(c.id):       # 用哪兩個起手合成的
		for i in 2:
			_pic(tex[Rules.COMBO_OF[c.id][i]][0], Vector2(mid - 63.0 + i * 90.0, iy), PX)
		draw_rect(Rect2(mid - 9.0, iy + 15.0, 18, 6), C_TEXT)
		draw_rect(Rect2(mid - 3.0, iy + 9.0, 6, 18), C_TEXT)
	else:
		for i in 3:
			_pic(gem_tex, Vector2(mid - 48.0 + i * 36.0, iy + 6.0), PX)
