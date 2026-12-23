class_name CutsceneSFX
extends RefCounted

## Процедурный генератор звуковых эффектов для катсцены (PCM 16-bit WAV в памяти).
## Не требует внешних файлов.

const SR: int = 22050


static func make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var n: int = samples.size()
	var data: PackedByteArray = PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var v: float = clampf(samples[i], -0.98, 0.98)
		var iv: int = int(v * 32767.0)
		data.encode_s16(i * 2, iv)
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SR
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav


static func make_terminal_click() -> AudioStreamWAV:
	var n: int = int(SR * 0.045)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(SR)
		var env: float = exp(-t * 95.0)
		buf[i] = (sin(TAU * 1950.0 * t) * 0.65 + sin(TAU * 3200.0 * t) * 0.35) * env * 0.45
	return make_wav(buf)


static func make_portal_hum(dur: float = 4.0) -> AudioStreamWAV:
	var n: int = int(SR * dur)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(SR)
		var mod: float = 0.72 + 0.28 * sin(TAU * 1.4 * t)
		var s: float = sin(TAU * 72.0 * t) * 0.48 + sin(TAU * 144.0 * t) * 0.28 + sin(TAU * 216.0 * t) * 0.14
		buf[i] = s * mod * 0.55
	return make_wav(buf, true)


static func make_flash_boom() -> AudioStreamWAV:
	var n: int = int(SR * 1.1)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 42
	for i in range(n):
		var t: float = float(i) / float(SR)
		var env: float = exp(-t * 3.8)
		var freq: float = lerpf(160.0, 38.0, clampf(t * 1.4, 0.0, 1.0))
		var noise: float = rng.randf_range(-1.0, 1.0) * exp(-t * 8.0) * 0.55
		buf[i] = (sin(TAU * freq * t) * 0.75 + noise) * env * 0.85
	return make_wav(buf)


static func make_radio_static(dur: float = 2.0) -> AudioStreamWAV:
	var n: int = int(SR * dur)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1337
	var prev: float = 0.0
	for i in range(n):
		var raw: float = rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.35)
		buf[i] = (raw - prev) * 0.38
	return make_wav(buf, true)


static func make_heartbeat() -> AudioStreamWAV:
	var n: int = int(SR * 1.05)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(SR)
		var v: float = 0.0
		if t < 0.16:
			v += sin(TAU * 58.0 * t) * exp(-t * 24.0) * 0.85
		elif t >= 0.24 and t < 0.42:
			var t2: float = t - 0.24
			v += sin(TAU * 52.0 * t2) * exp(-t2 * 26.0) * 0.62
		buf[i] = v
	return make_wav(buf, true)


static func make_alarm_beep() -> AudioStreamWAV:
	var n: int = int(SR * 0.36)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(SR)
		var env: float = 1.0 if t < 0.22 else exp(-(t - 0.22) * 28.0)
		buf[i] = (sin(TAU * 880.0 * t) * 0.65 + sin(TAU * 1320.0 * t) * 0.22) * env * 0.35
	return make_wav(buf)
