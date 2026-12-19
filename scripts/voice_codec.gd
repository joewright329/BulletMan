extends RefCounted
## Voice chat codec: 16 kHz mono, IMA ADPCM (4 bits a sample, about 64 kbit/s).
## Free, built in, and cheap enough for GDScript. Every packet carries its own
## starting state, so a lost packet is just a short gap, never garbled audio.
##
## Packet: [predictor: int16 LE][step index: u8][samples/2 bytes of nibbles].

const RATE := 16000
const FRAME := 320          # 20 ms at 16 kHz: the noise gate's unit
const PACKET_FRAMES := 2    # frames per packet (40 ms)

const INDEX_TABLE := [-1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8]
const STEP_TABLE := [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45,
	50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307,
	337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552,
	1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484,
	7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385,
	24623, 27086, 29794, 32767]


## Encode float samples (-1..1, even count) to one packet. state = {"index": int},
## carried between packets so the step size keeps adapting.
static func encode(samples: PackedFloat32Array, state: Dictionary) -> PackedByteArray:
	var n := samples.size()
	var out := PackedByteArray()
	out.resize(3 + n / 2)
	var pred: int = clampi(int(samples[0] * 32767.0), -32768, 32767)
	var index: int = int(state.get("index", 0))
	out.encode_s16(0, pred)
	out[2] = index
	var byte := 0
	for i in n:
		var s: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		var step: int = STEP_TABLE[index]
		var diff := s - pred
		var code := 0
		if diff < 0:
			code = 8
			diff = -diff
		var delta := step >> 3
		if diff >= step:
			code |= 4
			diff -= step
			delta += step
		if diff >= (step >> 1):
			code |= 2
			diff -= step >> 1
			delta += step >> 1
		if diff >= (step >> 2):
			code |= 1
			delta += step >> 2
		pred = clampi(pred - delta if (code & 8) != 0 else pred + delta, -32768, 32767)
		index = clampi(index + INDEX_TABLE[code], 0, 88)
		if (i & 1) != 0:
			out[3 + (i >> 1)] = byte | (code << 4)
		else:
			byte = code
	state["index"] = index
	return out


## Decode one packet to mono frames for an AudioStreamGenerator (left = right).
static func decode(data: PackedByteArray) -> PackedVector2Array:
	var out := PackedVector2Array()
	if data.size() < 4:
		return out
	var pred: int = data.decode_s16(0)
	var index: int = clampi(data[2], 0, 88)
	var n := (data.size() - 3) * 2
	out.resize(n)
	for i in n:
		var b: int = data[3 + (i >> 1)]
		var code: int = (b >> 4) if (i & 1) != 0 else (b & 15)
		var step: int = STEP_TABLE[index]
		var delta := step >> 3
		if (code & 4) != 0:
			delta += step
		if (code & 2) != 0:
			delta += step >> 1
		if (code & 1) != 0:
			delta += step >> 2
		pred = clampi(pred - delta if (code & 8) != 0 else pred + delta, -32768, 32767)
		index = clampi(index + INDEX_TABLE[code], 0, 88)
		var f := pred / 32768.0
		out[i] = Vector2(f, f)
	return out
