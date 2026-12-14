class_name Synth
extends RefCounted
## Sound effects generated in code, so the game has no audio files to license or credit.
## Every sound is built once and cached. Replace any of them with a real recording by setting the
## matching AudioStream export on AudioManager.

const RATE := 22050

static var _cache: Dictionary = {}


## Swish of the net plus a bright two-note chime: the "you scored" sound.
static func score() -> AudioStreamWAV:
	return _cached("score", func() -> PackedFloat32Array:
		var n := int(RATE * 0.75)
		var out := _silence(n)
		_add_noise_burst(out, 0, 0.28, 0.5, 0.02)
		_add_note(out, int(RATE * 0.05), 1046.5, 0.45, 0.16)  # C6
		_add_note(out, int(RATE * 0.13), 1568.0, 0.55, 0.15)   # G6
		return out)


## Short arena horn for the end of a round.
static func horn() -> AudioStreamWAV:
	return _cached("horn", func() -> PackedFloat32Array:
		var n := int(RATE * 1.0)
		var out := _silence(n)
		for i in n:
			var t := float(i) / RATE
			var env := minf(t / 0.03, 1.0) * (1.0 - smoothstep(0.75, 1.0, t))
			var s := 0.0
			for f in [196.0, 247.0, 294.0]:  # G3 major chord, a few odd harmonics each
				s += sin(TAU * f * t) + 0.33 * sin(TAU * f * 3.0 * t) + 0.18 * sin(TAU * f * 5.0 * t)
			out[i] = s * env * 0.14
		return out)


## Soft countdown tick. `high` for the final "GO" / last-second beep.
static func beep(high := false) -> AudioStreamWAV:
	return _cached("beep_%s" % high, func() -> PackedFloat32Array:
		var n := int(RATE * 0.22)
		var out := _silence(n)
		_add_note(out, 0, 1318.5 if high else 659.25, 0.2, 0.35)
		return out)


## UI click (button press).
static func click() -> AudioStreamWAV:
	return _cached("click", func() -> PackedFloat32Array:
		var n := int(RATE * 0.06)
		var out := _silence(n)
		_add_noise_burst(out, 0, 0.012, 0.25, 0.001)
		_add_note(out, 0, 2093.0, 0.05, 0.18)
		return out)


## Very quiet tick when the laser moves onto a button.
static func hover() -> AudioStreamWAV:
	return _cached("hover", func() -> PackedFloat32Array:
		var n := int(RATE * 0.03)
		var out := _silence(n)
		_add_note(out, 0, 1760.0, 0.025, 0.08)
		return out)


## Seamless 6-second ambient hum: low tones that slowly swell. Loops forever.
## Takes a moment to build, so AudioManager calls this on a worker thread. It touches no shared
## state (no cache), so that is safe.
static func build_ambient() -> AudioStreamWAV:
	var rate := 8000  # plenty for tones under 250 Hz
	var seconds := 6.0
	var n := int(rate * seconds)
	var out := _silence(n)
	# [frequency, volume, swells per loop]. Each frequency does a whole number of cycles in 6 s,
	# so the loop has no click.
	var partials := [[55.0, 0.35, 1.0], [82.5, 0.22, 2.0], [110.0, 0.16, 3.0], [165.0, 0.09, 1.0], [220.0, 0.05, 2.0]]
	for i in n:
		var t := float(i) / rate
		var s := 0.0
		for p in partials:
			var swell: float = 0.6 + 0.4 * sin(TAU * p[2] * t / seconds)
			s += sin(TAU * p[0] * t) * p[1] * swell
		out[i] = s * 0.5
	var wav := _to_wav(out, rate)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav


# --- Building blocks --------------------------------------------------------------------------------

static func _cached(key: String, build: Callable) -> AudioStreamWAV:
	if not _cache.has(key):
		_cache[key] = _to_wav(build.call(), RATE)
	return _cache[key]


static func _silence(n: int) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(n)
	a.fill(0.0)
	return a


## A bell-like note: fast attack, exponential decay, a touch of the octave above.
static func _add_note(out: PackedFloat32Array, start: int, freq: float, seconds: float, volume: float) -> void:
	var n := mini(int(RATE * seconds * 2.5), out.size() - start)
	for i in n:
		var t := float(i) / RATE
		var env := minf(t / 0.004, 1.0) * exp(-t / seconds)
		out[start + i] += (sin(TAU * freq * t) + 0.25 * sin(TAU * freq * 2.0 * t)) * env * volume


## Filtered noise with a quick rise and fall: a swish or a click.
static func _add_noise_burst(out: PackedFloat32Array, start: int, seconds: float, volume: float, attack: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var n := mini(int(RATE * seconds), out.size() - start)
	var low := 0.0
	var lower := 0.0
	for i in n:
		var t := float(i) / RATE
		var white := rng.randf_range(-1.0, 1.0)
		low += (white - low) * 0.35      # band-pass: difference of two low-passes
		lower += (white - lower) * 0.05
		var env := minf(t / maxf(attack, 0.0005), 1.0) * pow(1.0 - float(i) / n, 2.0)
		out[start + i] += (low - lower) * env * volume


static func _to_wav(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
