extends Control
## 假廣告：灰底寫著「測試廣告」，用來在電腦上試位置和時機。只有 debug build 會用到。
## 故意不用遊戲的配色，一眼就知道這塊之後是別人的東西。

signal closed

const W := 720.0
const CLOSE_AFTER := 5.0         # 全螢幕幾秒後才能關
const BANNER_H := 114.0          # 手機橫幅大約 50 到 60 dp，換成遊戲座標是 100 到 120
const CLOSE := Rect2(612, 24, 84, 84)
const C_AD := Color("d8d8d8")
const C_INK := Color("222222")

var font: FontFile
var safe_top := 0.0
var full_t := -1.0               # 全螢幕放了幾秒，-1 是沒在放
var banner_top := -1.0           # 橫幅上緣，-1 是沒在放
var full_loaded := true          # 測試可以改成 false，模擬沒網路
var banner_loaded := true


func setup(page_font: FontFile) -> void:
	font = page_font
	mouse_filter = MOUSE_FILTER_IGNORE


func layout(h: float, top: float) -> void:
	size = Vector2(W, h)
	safe_top = top
	queue_redraw()


func full_ready() -> bool:
	return full_loaded


func show_full() -> void:
	full_t = 0.0
	queue_redraw()


func banner_ready() -> bool:
	return banner_loaded


func banner_height() -> float:
	return BANNER_H


func show_banner(top: float) -> void:
	banner_top = top
	queue_redraw()


func hide_banner() -> void:
	banner_top = -1.0
	queue_redraw()


func close_rect() -> Rect2:
	return Rect2(CLOSE.position + Vector2(0, safe_top), CLOSE.size)


func tap(at: Vector2) -> void:
	if full_t >= CLOSE_AFTER and close_rect().has_point(at):
		full_t = -1.0
		queue_redraw()
		closed.emit()


func _process(delta: float) -> void:
	if full_t >= 0.0:
		full_t += delta
		queue_redraw()


func _draw() -> void:
	if full_t >= 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), C_AD)
		_text("測試廣告", size.y / 2 - 60.0, 72)
		_text("全螢幕", size.y / 2 + 40.0, 36)
		var r := close_rect()
		draw_rect(r, C_INK)
		var left := ceili(CLOSE_AFTER - full_t)
		_text("X" if left <= 0 else str(left), r.get_center().y - font.get_height(36) / 2.0, 36, r.get_center().x, C_AD)
	elif banner_top >= 0.0:
		draw_rect(Rect2(0, banner_top, W, BANNER_H), C_AD)
		_text("測試廣告（橫幅）", banner_top + (BANNER_H - font.get_height(36)) / 2.0, 36)


func _text(s: String, y: float, px: int, x: float = W / 2, col: Color = C_INK) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, Vector2(round(x - w / 2.0), round(y) + font.get_ascent(px)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
