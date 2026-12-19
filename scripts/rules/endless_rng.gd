extends RefCounted
## 每局亂數（從無限難度研究的 seeded_rng.gd 複製）。PCG32（XSH-RR 64/32）亂數產生器。
## 自己實作而不用內建的 RandomNumberGenerator，是為了讓同一個 seed
## 在 Godot 與 Python 都得到同一串數字，也不受 Godot 改版影響。
## GDScript 的整數是 64 位元有號，乘法溢位會繞回，右移是算術右移，所以下面要遮罩。

const MULTIPLIER: int = 6364136223846793005
const MASK_32_BITS: int = 0xFFFFFFFF
const MASK_46_BITS: int = 0x3FFFFFFFFFFF
const MASK_5_BITS: int = 31
const U32_RANGE: float = 4294967296.0
# SplitMix64 的三個常數，寫成有號整數（原值超過 64 位元有號的上限）。
const MIX_GAMMA: int = -7046029254386353131
const MIX_MULTIPLIER_A: int = -4658895280553007687
const MIX_MULTIPLIER_B: int = -7723592293110705685
const MASK_34_BITS: int = 0x3FFFFFFFF
const MASK_37_BITS: int = 0x1FFFFFFFFF
const MASK_33_BITS: int = 0x1FFFFFFFF

var _state: int = 0
var _increment: int = 1


# seed 和串流編號都先打散再用。實測過：不打散的話，seed 1、2、3 這種連號
# 加上小的串流編號，不同組合的第一個輸出會撞在一起。
func _init(seed_value: int, stream_id: int) -> void:
	_increment = (mix64(stream_id) << 1) | 1
	_state = 0
	next_u32()
	_state += mix64(seed_value)
	next_u32()


static func mix64(value: int) -> int:
	var mixed: int = value + MIX_GAMMA
	mixed = (mixed ^ ((mixed >> 30) & MASK_34_BITS)) * MIX_MULTIPLIER_A
	mixed = (mixed ^ ((mixed >> 27) & MASK_37_BITS)) * MIX_MULTIPLIER_B
	return mixed ^ ((mixed >> 31) & MASK_33_BITS)


func next_u32() -> int:
	var old_state: int = _state
	_state = old_state * MULTIPLIER + _increment
	var shifted: int = (old_state >> 18) & MASK_46_BITS
	var xorshifted: int = ((shifted ^ old_state) >> 27) & MASK_32_BITS
	var rotation: int = (old_state >> 59) & MASK_5_BITS
	var rotated: int = (xorshifted >> rotation) | (xorshifted << ((32 - rotation) & MASK_5_BITS))
	return rotated & MASK_32_BITS


# u32 除以 2 的 32 次方在 64 位元浮點數裡是精確的，整數一樣，這個值就一樣。
func next_float() -> float:
	return float(next_u32()) / U32_RANGE
