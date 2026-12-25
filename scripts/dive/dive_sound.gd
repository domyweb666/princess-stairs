extends Node
## 聲音。檔案由 tools/dive_audio/make.py 算出來。
## 音樂一區一首；怪獸靠近時疊上同速度的鼓（danger），靠多近就多大聲。進側洞和樓梯間會變小聲。
## 連擊升檔：整首變快（PACE），再疊一層急促的鈸和琶音（rush）；掉得越快風聲（wind）越大。斷掉就全部收回來。

const DIR := "res://assets/dive/audio/"
const SONGS := ["title", "area0", "area1", "area2", "boss", "win"]
const SFX := ["shot_gun", "shot_burst", "shot_swing", "shot_scatter", "shot_laser", "shot_bomb", "shot_boom", "shot_flame", "last", "empty", "jump", "airstep", "land", "spring", "graze", "hit", "clang", "break", "loosen", "kill", "stomp", "zap", "blast", "balloon", "lit", "coin", "heal", "pay_0", "pay_1", "pay_2", "pay_3", "tier_1", "tier_2", "tier_3", "hurt", "dead", "danger", "step", "roar", "tell_lunge", "tell_tongue", "tell_spit", "tell_inhale", "lunge", "bite", "lick", "spit", "inhale", "eat", "swallow", "dodge", "cannon", "cuckoo", "ember", "pillar", "cards", "pick", "gate", "bang", "stage", "bubble", "unbubble", "take", "deny", "dive", "mouth", "eye", "boss_dead", "unlock", "tap", "tick", "pound", "close", "rush", "rush_over"]
const SCALE := [0, 2, 4, 7, 9]                  # 五聲音階：連擊越高音越高，怎麼疊都好聽
const GAP := {"coin": 0.045, "shot_flame": 0.07, "break": 0.05, "hit": 0.04, "clang": 0.05}

const PACE := [1.0, 1.05, 1.1, 1.18]            # 一檔一個速度。三層音樂一起變，拍子才不會散
const RUSH_VOL := [0.0, 0.45, 0.75, 1.0]

var save
var _rush := {}
var _wind: AudioStreamPlayer
var _pace := 1.0
var _pace_to := 1.0
var _push := 0.0
var _push_to := 0.0
var _blow := 0.0
var _blow_to := 0.0
var _music := {}
var _danger := {}
var _sfx := {}
var _now := ""
var _last := {}
var _clock := 0.0
var _duck := 0.0                # 0 正常、1 很小聲
var _duck_to := 0.0
var _heat := 0.0
var _heat_to := 0.0


func setup(s) -> void:
	save = s
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id in SONGS:
		_music[id] = _player(id, true)
	for i in 3:
		_danger["area%d" % i] = _player("danger%d" % i, true)
		_rush["area%d" % i] = _player("rush%d" % i, true)
	_rush["boss"] = _player("rush3", true)
	_wind = _player("wind", true)
	for id in SFX:
		_sfx[id] = _player("s_" + id, false)
		_sfx[id].max_polyphony = 3
	volumes()


func _player(file: String, loop: bool) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var st: AudioStreamOggVorbis = load(DIR + file + ".ogg")
	st.loop = loop
	p.stream = st
	add_child(p)
	return p


func volumes() -> void:
	for id in _sfx:
		_sfx[id].volume_db = linear_to_db([0.0, 0.3, 0.6, 1.0][save.sfx]) if save.sfx > 0 else -80.0
	_mix()


func _mix() -> void:
	var v: float = [0.0, 0.35, 0.65, 1.0][save.music] * lerpf(1.0, 0.28, _duck)
	for id in _music:
		_music[id].volume_db = linear_to_db(maxf(v, 0.0001))
	for id in _danger:
		_danger[id].volume_db = linear_to_db(maxf(v * _heat, 0.0001))
	for id in _rush:
		_rush[id].volume_db = linear_to_db(maxf(v * _push, 0.0001))
	for a in [_music, _danger, _rush]:
		if a.has(_now):
			a[_now].pitch_scale = _pace
	var w: float = [0.0, 0.3, 0.6, 1.0][save.sfx] * _blow
	_wind.volume_db = linear_to_db(maxf(w, 0.0001))
	_wind.pitch_scale = 0.75 + _blow * 0.6


func music(id: String) -> void:
	if id == _now:
		return
	for a in [_music, _danger, _rush]:
		if a.has(_now):
			a[_now].stop()
	_now = id
	_heat_to = 0.0
	_push_to = 0.0
	_pace_to = 1.0
	_blow_to = 0.0
	_pace = 1.0
	for a in [_music, _danger, _rush]:
		if a.has(id):
			a[id].pitch_scale = 1.0
			a[id].play()
	if id.begins_with("area") or id == "boss":
		if not _wind.playing:
			_wind.play()
	else:
		_wind.stop()


func hush(on: bool, how := 1.0) -> void:
	_duck_to = how if on else 0.0


func danger(v: float) -> void:
	_heat_to = v


## 現在第幾檔、掉多快（0 到 1）
func pace(tier: int, speed: float) -> void:
	_pace_to = PACE[tier]
	_push_to = RUSH_VOL[tier]
	_blow_to = speed * speed * 0.9


func tick(delta: float) -> void:
	_clock += delta
	var now := [_duck, _heat, _pace, _push, _blow]
	_duck = move_toward(_duck, _duck_to, delta * 5.0)
	_heat = move_toward(_heat, _heat_to, delta * 2.4)
	_pace = move_toward(_pace, _pace_to, delta * 0.3)
	_push = move_toward(_push, _push_to, delta * 2.5)
	_blow = move_toward(_blow, roundf(_blow_to * 20.0) / 20.0, delta * 3.0)
	if now != [_duck, _heat, _pace, _push, _blow]:
		_mix()


func play(id: String, n := 0) -> void:
	if save.sfx == 0:
		return
	if id in ["pay", "tier"]:
		id = "%s_%d" % [id, n]
	if not _sfx.has(id):
		push_warning("沒有這個音效：" + id)
		return
	if _clock - float(_last.get(id, -9.0)) < float(GAP.get(id, 0.03)):
		return
	_last[id] = _clock
	var p: AudioStreamPlayer = _sfx[id]
	var pitch := 1.0
	if id in ["stomp", "kill"]:
		var k := mini(n / 2, 14)
		pitch = pow(2.0, (SCALE[k % 5] + 12 * (k / 5)) / 24.0)      # 每兩隻爬一格，連到二十八隻到頂，不會尖到刺耳
	elif id.begins_with("shot"):
		pitch = 1.0 + n * 0.07 + randf_range(-0.03, 0.03)
	elif id in ["break", "hit", "land", "step", "coin", "eat"]:
		pitch = randf_range(0.93, 1.07)
	p.pitch_scale = pitch
	p.play()
