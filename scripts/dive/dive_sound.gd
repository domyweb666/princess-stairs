extends Node
## 聲音。檔案由 tools/dive_audio/make.py 算出來。
## 音樂一區一首；怪獸靠近時疊上同速度的鼓（danger），靠多近就多大聲。進側洞和樓梯間會變小聲。

const DIR := "res://assets/dive/audio/"
const SONGS := ["title", "area0", "area1", "area2", "boss", "win"]
const SFX := ["shot_gun", "shot_burst", "shot_swing", "shot_scatter", "shot_laser", "shot_bomb", "shot_boom", "shot_flame", "last", "empty", "jump", "airstep", "land", "spring", "graze", "hit", "clang", "break", "loosen", "kill", "stomp", "zap", "blast", "balloon", "lit", "coin", "heal", "pay_0", "pay_1", "pay_2", "pay_3", "tier_1", "tier_2", "tier_3", "hurt", "dead", "danger", "step", "roar", "tell_lunge", "tell_tongue", "tell_spit", "tell_inhale", "lunge", "bite", "lick", "spit", "inhale", "eat", "swallow", "dodge", "cannon", "cuckoo", "ember", "pillar", "cards", "pick", "gate", "bang", "stage", "bubble", "unbubble", "take", "deny", "dive", "mouth", "eye", "boss_dead", "unlock", "tap", "tick"]
const SCALE := [0, 2, 4, 7, 9]                  # 五聲音階：連擊越高音越高，怎麼疊都好聽
const GAP := {"coin": 0.045, "shot_flame": 0.07, "break": 0.05, "hit": 0.04, "clang": 0.05}

var save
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


func music(id: String) -> void:
	if id == _now:
		return
	for a in [_music, _danger]:
		if a.has(_now):
			a[_now].stop()
	_now = id
	_heat_to = 0.0
	for a in [_music, _danger]:
		if a.has(id):
			a[id].play()


func hush(on: bool, how := 1.0) -> void:
	_duck_to = how if on else 0.0


func danger(v: float) -> void:
	_heat_to = v


func tick(delta: float) -> void:
	_clock += delta
	var a := move_toward(_duck, _duck_to, delta * 5.0)
	var b := move_toward(_heat, _heat_to, delta * 1.6)
	if a != _duck or b != _heat:
		_duck = a
		_heat = b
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
		var k := mini(n, 20)
		pitch = pow(2.0, (SCALE[k % 5] + 12 * (k / 5)) / 24.0)      # 半音程爬，連到二十隻高兩個八度的一半
	elif id.begins_with("shot"):
		pitch = 1.0 + n * 0.07 + randf_range(-0.03, 0.03)
	elif id in ["break", "hit", "land", "step", "coin", "eat"]:
		pitch = randf_range(0.93, 1.07)
	p.pitch_scale = pitch
	p.play()
