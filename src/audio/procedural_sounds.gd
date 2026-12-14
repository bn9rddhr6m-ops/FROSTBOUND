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


## Seamless 4 s loop of howling wind: low-passed noise with slow gusts.
static func wind_loop() -> AudioStreamWAV:
	var length: float = 4.0
	var samples: int = int(length * MIX_RATE)
	var fade: int = int(0.5 * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var raw := PackedFloat32Array()
	raw.resize(samples + fade)
	var low: float = 0.0
	var band: float = 0.0
	for i: int in raw.size():
		var t: float = float(i) / float(MIX_RATE)
		# Gusts move the filter, which is what makes noise sound like wind.
		var gust: float = 0.5 + 0.3 * sin(TAU * t / length) + 0.2 * sin(TAU * 3.0 * t / length + 1.3)
		var cutoff: float = 0.01 + 0.05 * gust
		low += (rng.randf_range(-1.0, 1.0) - low) * cutoff
		band += (low - band) * 0.2
		raw[i] = (low - band * 0.6) * (0.6 + 0.6 * gust) * 6.0
	# Cross-fade the tail into the head so the loop has no seam.
	for i: int in fade:
		var w: float = float(i) / float(fade)
		raw[i] = raw[i] * w + raw[samples + i] * (1.0 - w)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i: int in samples:
		data.encode_s16(i * 2, int(clampf(tanh(raw[i]), -1.0, 1.0) * 32767.0))
	var stream := _wav(data)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = samples
	return stream


## A thin, wavering whine that rises as it nears: the Світлоїди warning.
static func eater_whine() -> AudioStreamWAV:
	var length: float = 3.0
	var samples: int = int(length * MIX_RATE)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var wobble: float = sin(TAU * t / length * 2.0) * 6.0
		var v: float = 0.5 * sin(TAU * (880.0 + wobble) * t) + 0.3 * sin(TAU * (1318.0 - wobble) * t) \
				+ 0.2 * sin(TAU * 55.0 * t)
		data.encode_s16(i * 2, int(clampf(v * 0.6, -1.0, 1.0) * 32767.0))
	var stream := _wav(data)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = samples
	return stream


## Seamless 2 s idle of a big diesel: 25 Hz firing pulses with a knock on
## each one and a rattle of noise. Pitch it up with throttle.
static func diesel_loop() -> AudioStreamWAV:
	var length: float = 2.0
	var samples: int = int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rattle: float = 0.0
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var firing: float = fmod(t * 25.0, 1.0)  # 50 whole cycles per loop
		var knock: float = exp(-firing * 9.0)
		rattle += (rng.randf_range(-1.0, 1.0) - rattle) * 0.25
		var v: float = 0.55 * sin(TAU * 25.0 * t) + 0.3 * sin(TAU * 50.0 * t + 0.7) \
				+ 0.15 * sin(TAU * 75.0 * t) + knock * (0.6 * sin(TAU * 140.0 * t) + 0.5 * rattle)
		data.encode_s16(i * 2, int(clampf(tanh(v * 1.2) * 0.8, -1.0, 1.0) * 32767.0))
	var stream := _wav(data)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = samples
	return stream


## Seamless 3 s of a diesel stove: low roar with sparse crackles.
static func stove_loop() -> AudioStreamWAV:
	var length: float = 3.0
	var samples: int = int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var data := PackedByteArray()
	data.resize(samples * 2)
	var low: float = 0.0
	var crackle: float = 0.0
	for i: int in samples:
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.02
		if rng.randf() < 0.0006:
			crackle = rng.randf_range(0.4, 1.0)
		crackle *= 0.995
		var v: float = low * 2.5 + crackle * rng.randf_range(-1.0, 1.0)
		data.encode_s16(i * 2, int(clampf(v * 0.5, -1.0, 1.0) * 32767.0))
	var stream := _wav(data)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = samples
	return stream


## A heavy relay or breaker snapping over, 0.15 s.
static func relay_click() -> AudioStreamWAV:
	var length: float = 0.15
	var samples: int = int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i: int in samples:
		var t: float = float(i) / float(MIX_RATE)
		var v: float = exp(-t * 90.0) * rng.randf_range(-1.0, 1.0) + exp(-t * 40.0) * 0.5 * sin(TAU * 1900.0 * t)
		data.encode_s16(i * 2, int(clampf(v * 0.8, -1.0, 1.0) * 32767.0))
	return _wav(data)


static func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream


static func _saw(phase: float) -> float:
	return 2.0 * (phase - floorf(phase)) - 1.0
