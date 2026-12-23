extends Control
## 全黑整頁畫面的共用底：像素字、白框、按鈕、徽章。結算頁和成就頁繼承它。
## 字級只用 36 和 72，座標都對齊 3 px，顏色只用 Sweetie 16 且不透明（跟遊戲畫面同一套規矩）。
## 按鈕是公主裙子的藍。金色代表經驗值：進度條、破紀錄、拿到成就。綠色只留給草地平台。

const Ach := preload("res://scripts/achievements.gd")
const PX := 3.0
const W := 720.0
const MARGIN := 48.0
const C_BG := Color("03050c")
const C_TEXT := Color("f4f4f4")
const C_DIM := Color("94b0c2")
const C_LOW := Color("333c57")
const C_GOLD := Color("ffcd75")
const C_MAIN := Color("3b5dc9")       # 主要按鈕
const C_BAR := C_GOLD                 # 進度條＝經驗值
const C_RED := Color("b13e53")
const CONFETTI := [Color("ffcd75"), Color("ef7d57"), Color("41a6f6"), Color("f4f4f4"), Color("73eff7")]

var font: FontFile
var safe_top := 0.0              # 瀏海下緣
var t := 0.0                     # 這一頁開了幾秒
var badge_tex := {}
var buttons := {}                # 名字 -> Rect2，畫的時候登記，點的時候查


func setup(page_font: FontFile) -> void:
	font = page_font
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	for a in Ach.LIST:
		for tail in ["", "_off"]:
			badge_tex[a.id + tail] = load("res://assets/ui/badges/%s%s.png" % [a.id, tail])


func layout(h: float, top: float) -> void:
	size = Vector2(W, h)
	safe_top = top
	queue_redraw()


func open() -> void:
	t = 0.0
	visible = true
	buttons.clear()
	queue_redraw()


func close() -> void:
	visible = false


## 點到哪個按鈕，沒點到回傳空字串
func button_at(at: Vector2) -> String:
	for key in buttons:
		if buttons[key].has_point(at):
			return key
	return ""


func _snap(v: float) -> float:
	return round(v / PX) * PX


## y 是字的上緣。align：-1 靠 x 左邊、0 以 x 置中、1 靠 x 右邊
func _text(s: String, x: float, y: float, col: Color = C_TEXT, px: int = 36, align: int = 0) -> void:
	var w := text_w(s, px)
	var left: float = x - (w * (align + 1) / 2.0)
	draw_string(font, Vector2(_snap(left), _snap(y) + font.get_ascent(px)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)


func text_w(s: String, px: int = 36) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


## 紅白機對話框：黑底、一圈 3 px 線、四個角空一格
func _box(r: Rect2, line: Color = C_TEXT, fill: Color = C_BG) -> void:
	draw_rect(Rect2(r.position + Vector2(PX, PX), r.size - Vector2(PX, PX) * 2), fill)
	draw_rect(Rect2(r.position.x + PX, r.position.y, r.size.x - PX * 2, PX), line)
	draw_rect(Rect2(r.position.x + PX, r.end.y - PX, r.size.x - PX * 2, PX), line)
	draw_rect(Rect2(r.position.x, r.position.y + PX, PX, r.size.y - PX * 2), line)
	draw_rect(Rect2(r.end.x - PX, r.position.y + PX, PX, r.size.y - PX * 2), line)


func _button(key: String, r: Rect2, s: String, main: bool) -> void:
	buttons[key] = r
	_box(r, C_TEXT, C_MAIN if main else C_BG)
	_text(s, r.get_center().x, r.get_center().y - font.get_height(36) / 2.0)


func _bar(r: Rect2, share: float, col: Color) -> void:
	draw_rect(r, C_LOW)
	draw_rect(Rect2(r.position, Vector2(_snap(r.size.x * clampf(share, 0.0, 1.0)), r.size.y)), col)


## 紙片，since 是開始灑之後過了幾秒：位置直接由時間算，不用存狀態。框和按鈕都有底色，會蓋住後面的紙片
func _draw_confetti(since: float) -> void:
	for i in 60:
		var speed := 150.0 + (i * 37) % 130
		var x := fmod(i * 131.0, W) + sin(since * 2.0 + i) * 18.0
		var y := (since - fmod(i * 0.137, 2.0)) * speed
		if y < 0.0:
			continue
		y = fmod(y, size.y + 30.0) - 15.0
		var flip := int(since * 6.0 + i) % 2 == 0
		draw_rect(Rect2(_snap(x), _snap(y), 12 if flip else 6, 6 if flip else 12), CONFETTI[i % CONFETTI.size()])


## 公主站的小舞台：一段草地平台，放大 6 倍（跟 72 級字同顆粒）。atlas 是城堡圖集，草地平台在左上角
func _grass(atlas: Texture2D, floor_y: float) -> void:
	for i in 3:      # 左端、中間、右端；草葉那排在站立面上方
		for row in 2:
			for rep in (2 if i == 1 else 1):
				var cx: float = [0, 1 + rep, 3][i]
				draw_texture_rect_region(atlas, Rect2(W / 2 - 96.0 + cx * 48.0, floor_y - 48.0 + row * 48.0, 48, 48),
					Rect2([0, 1 + rep, 6][i] * 8, row * 8, 8, 8))


func _pic(tex: Texture2D, at: Vector2, zoom: float) -> void:
	draw_texture_rect(tex, Rect2(at.snapped(Vector2(PX, PX)), tex.get_size() * zoom), false)
