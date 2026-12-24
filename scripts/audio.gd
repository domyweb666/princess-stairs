extends Node
## 聲音：背景音樂一首一首切，音效一種一個播放器。檔案由 tools/audio/import_audio.py 產生。
## 一局常常只有十幾秒，所以音樂不會每局從頭播：死掉時轉小聲，再玩一次就接著播。

const DIR := "res://assets/audio/"
## 每首原檔大小聲不一樣，用這裡調到差不多（dB）
const MUSIC_DB := {"title": -11.0, "castle": -4.0, "lava": -6.0}
const DUCK_DB := -10.0                  # 死掉後音樂小聲多少
const CLOCK_PITCH := 0.8                # 吃到時鐘：音樂跟著變慢
## 名字 -> [檔案們（輪流播）, 音量 dB]。落地每半秒一次，要最小聲
const SFX := {
	"land": [["land_1", "land_2", "land_3"], -12.0],
	"stomp": [["stomp"], -1.0],
	"helmet": [["helmet"], 1.0],
	"clock": [["clock"], -2.0],
	"boots": [["boots"], 1.0],
	"helmet_break": [["helmet_break"], 0.0],
	"hit": [["hit"], -2.0],
	"fall": [["fall"], -4.0],
	"milestone": [["milestone"], -5.0],
	"record": [["record"], -3.0],
	"start": [["start"], -1.0],
	"belt": [["belt"], -8.0],             # 踩上輸送帶（代替落地聲）
	"spring": [["spring"], -3.0],
	"break": [["break"], -1.0],
	"gem": [["gem"], -9.0],               # 自己合成的，tools/audio/make_gem.py
	# 以下只有踩怪連擊用。有音階的是合成的（tools/audio/make_stomp.py），改音量後跑它的 --candidates 看疊起來多大聲
	"kick": [["stomp"], -4.0],            # 踩怪的悶響，上面疊一個 note
	"note": [["note_1", "note_2", "note_3", "note_4", "note_5", "note_6", "note_7", "note_8", "note_9", "note_10"], -8.5],   # 一串的第幾隻，用 note() 播
	"glow": [["glow"], -4.0],
	"crack": [["crack"], 1.5],           # 踩碎尖刺
	"blast": [["blast"], -3.5],
	"bank_1": [["bank_1"], -8.0],         # 領 1 到 2 隻
	"bank_2": [["bank_2"], -5.0],         # 3 到 5 隻
	"bank_3": [["bank_3"], -5.0],         # 6 隻以上
	"lost": [["lost"], -12.0],
	"power": [["power"], -1.0],
	"power_max": [["power_max"], 1.5],
	"save": [["save"], 2.0],             # 自動彈開天花板
	"rest": [["rest"], -8.0],             # 天花板停住
}

var music_on := true
var sfx_on := true
var _bgm := {}                          # 名字 -> AudioStreamPlayer
var _now := ""
var _ducked := false
var _held := false                      # 全螢幕廣告在放：全部安靜
var _sfx := {}                          # 名字 -> [播放器們]
var _turn := {}


func _ready() -> void:
	for key in MUSIC_DB:
		if not ResourceLoader.exists(DIR + "bgm_%s.ogg" % key):   # 公開的 repo 沒有音檔：照樣能玩，只是沒聲音
			continue
		var s: AudioStreamOggVorbis = load(DIR + "bgm_%s.ogg" % key)
		s.loop = true
		_bgm[key] = _player(s, MUSIC_DB[key])
	for key in SFX:
		_sfx[key] = []
		_turn[key] = 0
		for file in SFX[key][0]:
			if not ResourceLoader.exists(DIR + "sfx_%s.wav" % file):
				continue
			var p := _player(load(DIR + "sfx_%s.wav" % file), SFX[key][1])
			p.max_polyphony = 3
			_sfx[key].append(p)


func _player(stream: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db
	add_child(p)
	return p


func _exit_tree() -> void:
	for p in get_children():
		p.stop()


## 換歌。同一首就不動；換走的那首暫停，下次從原地接著播
func music(key: String) -> void:
	if key != _now:
		if _bgm.has(_now):
			_bgm[_now].stream_paused = true
		_now = key
	_apply_music()


func duck(on: bool) -> void:
	_ducked = on
	_apply_music()


## 全螢幕廣告用：音樂停在原地、音效收掉，放開後接著播
func hold(on: bool) -> void:
	_held = on
	if on:
		for key in _sfx:
			for p in _sfx[key]:
				p.stop()
	_apply_music()


func slow(on: bool) -> void:
	if _bgm.has(_now):
		_bgm[_now].pitch_scale = CLOCK_PITCH if on else 1.0


func set_music(on: bool) -> void:
	music_on = on
	_apply_music()


## pitch：連續吃寶石一顆比一顆高
func play(key: String, pitch: float = 1.0) -> void:
	if not sfx_on or _held:
		return
	var list: Array = _sfx[key]
	if list.is_empty():
		return
	list[_turn[key]].pitch_scale = pitch
	list[_turn[key]].play()
	_turn[key] = (_turn[key] + 1) % list.size()


## 踩怪連擊：這一串的第 n 隻，音階一格一格往上，超過 10 隻停在最高
func note(n: int) -> void:
	if not sfx_on or _held:
		return
	var list: Array = _sfx.note
	if list.is_empty():
		return
	list[clampi(n, 1, list.size()) - 1].play()


func _apply_music() -> void:
	if not _bgm.has(_now):
		return
	var p: AudioStreamPlayer = _bgm[_now]
	p.volume_db = MUSIC_DB[_now] + (DUCK_DB if _ducked else 0.0)
	if not music_on or _held:
		p.stream_paused = true
		return
	p.stream_paused = false
	if not p.playing:
		p.play()
