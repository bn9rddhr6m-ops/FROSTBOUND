class_name ProceduralSounds
extends RefCounted
## Sounds synthesised in code, so placeholders need no third-party audio files
## (nothing to license). Replace with recorded, licensed sounds later and log
## them in THIRD_PARTY_LICENSES.md.

const MIX_RATE: int = 22050


## A low two-tone diesel air horn, about 1.4 s.
static func horn() -> AudioStreamWAV:
	var length: float = 1.4
	var samples: int = int(length * MIX_RATE)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		# Attack and release envelope so it doesn't click.
		var envelope: float = minf(t / 0.06, 1.0) * minf((length - t) / 0.25, 1.0)
		var v: float = 0.0
		for f: float in [196.0, 247.0]:  # G3 + B3, slightly detuned pairs
			v += _saw(t * f) + 0.6 * _saw(t * f * 1.004)
		v = tanh(v * 0.45) * 0.8 * envelope  # soft clip = brassy
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream


static func _saw(phase: float) -> float:
	return 2.0 * (phase - floorf(phase)) - 1.0
