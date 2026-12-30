extends "res://scripts/ui/pixel_page.gd"
## 標題畫面：招牌直接疊在遊戲背景上，不寫說明。一隻手輪流按左右兩顆方向鍵，公主跟著往那邊走。
## 點方向鍵、點空白處都是開始遊戲；左上兩個圖示開關聲音、旁邊是衣櫃和存了幾顆寶石，最下面左邊換玩法、右邊進成就頁。
## 單純下樓梯（現在唯一的玩法）沒有換玩法的按鈕，成就按鈕占滿一排。
## 寶石升級還沒有成就，選這個玩法時右邊不放成就按鈕。

const MODE_NAME := {"build": "寶石升級", "classic": "原本", "dive": "連續墜落", "stomp": "踩怪連擊"}
const PRESS := 0.9               # 一邊按多久
const MOVE := 0.3                # 手移到另一邊多久
const WALK := 60.0               # 公主離平台中心走多遠
const KEY := 120.0
const KEY_X := [180.0, 540.0]    # 左右兩顆鍵的中心

var store: RefCounted
var note := ""                   # 平常是空的；難度表或存檔出問題、測試選樓時才有字
var stand_y := 768.0             # 公主站的平台頂面
var pics := {}


func setup_art() -> void:
	for n in ["logo", "hand", "music", "music_off", "sfx", "sfx_off", "cup", "dress"]:
		pics[n] = load("res://assets/ui/%s.png" % n)
	pics.gem = load("res://assets/items/gem.png")


func show_title(save: RefCounted, text: String) -> void:
	store = save
	note = text
	open()


func _process(delta: float) -> void:
	if visible:
		t += minf(delta, 1.0 / 30.0)
		queue_redraw()


## 現在按著哪邊：-1 左、1 右、0 手正在移動
func demo_dir() -> int:
	var half := PRESS + MOVE
	var u := fmod(t, half * 2.0)
	if fmod(u, half) >= PRESS:
		return 0
	return -1 if u < half else 1


## 公主離平台中心多遠：從右走到左，再從左走到右
func demo_x() -> float:
	var half := PRESS + MOVE
	var u := fmod(t, half * 2.0)
	var x := lerpf(WALK, -WALK, minf(fmod(u, half) / PRESS, 1.0))
	return x if u < half else -x


func _hand_x() -> float:
	var half := PRESS + MOVE
	var u := fmod(t, half * 2.0)
	var go := smoothstep(0.0, 1.0, clampf((fmod(u, half) - PRESS) / MOVE, 0.0, 1.0))
	return lerpf(KEY_X[0], KEY_X[1], go if u < half else 1.0 - go)


func _draw() -> void:
	if store == null:
		return
	var top := _snap(stand_y - 744.0 + 48.0)      # 天花板尖刺下面
	_icon("music", "music" if store.music_on else "music_off", Vector2(MARGIN, top))
	_icon("sfx", "sfx" if store.sfx_on else "sfx_off", Vector2(MARGIN + 78.0, top))
	_draw_closet(Vector2(MARGIN + 156.0, top))
	var top_score: int = store.top()
	if top_score > 0:
		_shadow_text(str(top_score), W - MARGIN, top - 12.0, C_TEXT, 72, 1)
		_shadow_text("最高紀錄" if store.mode in ["pure", "classic", "build"] else "最高分", W - MARGIN, top + 63.0, C_TEXT, 36, 1)
	var logo: Texture2D = pics.logo
	_pic(logo, Vector2((W - logo.get_width() * PX) / 2.0, top + 165.0), PX)
	var y := top + 165.0 + logo.get_height() * PX + 24.0
	for line in note.split("\n", false):
		_shadow_text(line, W / 2, y, C_GOLD)
		y += 45.0
	var foot := size.y - 48.0
	var mode := Rect2(MARGIN, _snap(foot - 84.0), 336, 84)
	if store.mode == "pure":
		buttons.erase("mode")
	else:
		_draw_mode(mode)
	var bar := Rect2(mode.end.x + 18.0, mode.position.y, W - MARGIN - mode.end.x - 18.0, 84)
	if store.mode == "pure":
		bar = Rect2(MARGIN, mode.position.y, W - MARGIN * 2, 84)
	if store.mode == "build":      # 這個玩法還沒有成就：不放按鈕，免得點進去看到的是別的玩法那一頁
		buttons.erase("badges")
	else:
		buttons["badges"] = bar
		_box(bar)
		var label := "成就 %d/%d" % [Ach.got_in(store, store.mode), Ach.of(store.mode).size()]
		var left := bar.position.x + 18.0
		if store.mode == "pure":
			left = _snap(bar.get_center().x - (51.0 + text_w(label)) / 2.0)
		_pic(pics.cup, Vector2(left, bar.position.y + 21.0), PX)
		_text(label, left + 51.0, bar.get_center().y - font.get_height(36) / 2.0, C_TEXT, 36, -1)
		if Ach.unseen_in(store, store.mode):
			draw_rect(Rect2(bar.end.x - 9.0, bar.position.y - 6.0, 15, 15), C_RED)
	# 方向鍵和手：放在平台和成就按鈕中間
	var room_top := stand_y + 48.0
	var key_y := _snap(room_top + maxf(0.0, (bar.position.y - room_top - 219.0) / 2.0))
	var dir := demo_dir()
	for i in 2:
		_draw_key(Vector2(KEY_X[i], key_y + KEY / 2.0), [-1, 1][i], dir == [-1, 1][i])
	var hand: Texture2D = pics.hand
	_pic(hand, Vector2(_hand_x() - 27.0, key_y + KEY / 2.0 + (45.0 if dir != 0 else 63.0)), PX * 2)


## 按下去：往下沉一格、變成主色
func _draw_key(mid: Vector2, dir: int, down: bool) -> void:
	var at := mid - Vector2(KEY, KEY) / 2.0
	draw_rect(Rect2(at.x + PX, at.y + KEY - PX, KEY - PX * 2, 12), C_LOW)
	if down:
		at.y += 9.0
	_box(Rect2(at, Vector2(KEY, KEY)), C_TEXT, C_MAIN if down else C_BG)
	for i in 6:      # 三角形，一階 6 px
		draw_rect(Rect2(mid.x + dir * (15.0 - i * 6.0) - 3.0, at.y + KEY / 2.0 - 3.0 - i * 6.0, 6, 6 + i * 12), C_TEXT)


func _icon(key: String, pic: String, at: Vector2) -> void:
	buttons[key] = Rect2(at - Vector2(18, 18), Vector2(78, 84))
	_pic(pics[pic], at, PX)


## 衣櫃圖示和存著的寶石。換得起下一套時亮紅點
func _draw_closet(at: Vector2) -> void:
	_icon("outfits", "dress", at)
	if store.gems > 0:
		_pic(pics.gem, at + Vector2(54.0, 3.0), PX)
		var s := str(store.gems)
		_shadow_text(s, at.x + 84.0, at.y - 6.0, C_TEXT, 36, -1)
		buttons["outfits"].size.x = 18.0 + 84.0 + text_w(s) + 12.0
	if store.can_buy_next():
		draw_rect(Rect2(_snap(at.x + 33.0), _snap(at.y - 9.0), 15, 15), C_RED)


## 直接疊在磚牆上的字，描一圈底色才看得清楚
func _shadow_text(s: String, x: float, y: float, col: Color, px: int = 36, align: int = 0) -> void:
	var left := _snap(x - text_w(s, px) * (align + 1) / 2.0)
	draw_string_outline(font, Vector2(left, _snap(y) + font.get_ascent(px)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 12, C_BG)
	_text(s, x, y, col, px, align)


func _draw_mode(mode: Rect2) -> void:
	buttons["mode"] = mode
	_box(mode)
	_text("玩法：" + MODE_NAME[store.mode], mode.get_center().x, mode.get_center().y - font.get_height(36) / 2.0)
	for dir in [-1, 1]:      # 左右小三角：點左半邊換上一種，右半邊換下一種
		var tip: float = mode.get_center().x + dir * 153.0
		for i in 4:
			draw_rect(Rect2(_snap(tip - dir * i * PX) - (PX if dir > 0 else 0.0), mode.get_center().y - 3.0 - i * PX, PX, 6 + i * 6), C_GOLD)
