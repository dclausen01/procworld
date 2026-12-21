class_name Sfx
extends RefCounted

## Klaenge, im Code synthetisiert (kein Asset). Alles reine Funktionen von (Art, Variante, Seed):
## gleicher Aufruf = gleiche Samples. Mono, RATE Hz, Float -1..1; to_stream() macht daraus AudioStreamWAV.

const RATE := 22050
const WIND_SECONDS := 12.0
const STEP_VARIANTS := 4
const SURFACES: Array[StringName] = [&"grass", &"sand", &"rock", &"water"]
const ROW_VARIANTS := 3
const ROW_PEAK := 0.354   ## T449: Ruderschlag hoechstens -9 dBFS (vorher 0,5 = -6 dBFS)
const WAVE_SECONDS := 6.0
const HARVESTS: Array[StringName] = [&"wood", &"stone", &"fiber"]

static func _rng(salt: String, variant: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(salt) * 31 + variant
	return r

static func _alpha(fc: float) -> float:
	return 1.0 - exp(-TAU * fc / float(RATE))

static func _normalize(s: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m := 0.0
	for v in s:
		m = maxf(m, absf(v))
	if m > 0.0:
		var k := peak / m
		for i in s.size():
			s[i] *= k
	return s

## Nahtlose Windschleife: gefiltertes Rauschen, Grenzfrequenz und Pegel folgen periodischen Boeen.
## Der Filter laeuft ueber dieselbe Rauschfolge dreimal hintereinander; der Zustand am Ende ist dann
## gleich dem am Anfang (Einschwingzeit << Schleife), also kein Sprung am Uebergang.
static func wind(seed_v: int = 1) -> PackedFloat32Array:
	var n := int(RATE * WIND_SECONDS)
	var out := PackedFloat32Array()
	out.resize(n)
	var pr := _rng("wind", seed_v)
	var ph1 := pr.randf() * TAU
	var ph2 := pr.randf() * TAU
	var y1 := 0.0
	var y2 := 0.0
	for pass_i in 3:
		var r := _rng("windnoise", seed_v)
		for i in n:
			var t := float(i) / float(n)
			var g := clampf(0.5 + 0.28 * sin(TAU * t + ph1) + 0.22 * sin(TAU * 3.0 * t + ph2), 0.0, 1.0)
			var a := _alpha(220.0 + 700.0 * g)
			var x := r.randf() * 2.0 - 1.0
			y1 += a * (x - y1)
			y2 += a * (y1 - y2)
			out[i] = y2 * (0.15 + 0.85 * g * g)
	return _normalize(out, 0.55)

## T449: Bugwelle beim Segeln - nahtlose Schleife aus tiefpassgefiltertem Rauschen mit langsamer Pegelwelle (Muster wie wind(), kein Asset).
static func bow_wave(seed_v: int = 1) -> PackedFloat32Array:
	var n := int(RATE * WAVE_SECONDS)
	var out := PackedFloat32Array()
	out.resize(n)
	var pr := _rng("wave", seed_v)
	var ph := pr.randf() * TAU
	var y1 := 0.0
	var y2 := 0.0
	var a := _alpha(700.0)
	for pass_i in 3:
		var r := _rng("wavenoise", seed_v)
		for i in n:
			var t := float(i) / float(n)
			var g := 0.8 + 0.2 * sin(TAU * 2.0 * t + ph)
			var x := r.randf() * 2.0 - 1.0
			y1 += a * (x - y1)
			y2 += a * (y1 - y2)
			out[i] = y2 * g
	return _normalize(out, 0.55)

## T483: Hundegebell - zweimal kurz "wuff" (fallender Ton mit Rauschanteil).
static func bark() -> PackedFloat32Array:
	var n := int(RATE * 0.5)
	var out := PackedFloat32Array()
	out.resize(n)
	var r := _rng("bark", 0)
	var y := 0.0
	var a := _alpha(900.0)
	for start: float in [0.0, 0.24]:
		var ph := 0.0
		for i in int(RATE * 0.16):
			var t := float(i) / RATE
			ph += TAU * (420.0 - 1400.0 * t) / RATE
			y += a * (r.randf() * 2.0 - 1.0 - y)
			out[int(start * RATE) + i] = (sin(ph) + 0.4 * sin(2.0 * ph) + 1.2 * y) * minf(t / 0.008, 1.0) * exp(-t / 0.05)
	return _normalize(out, 0.6)

## Ein Schritt. Untergrund bestimmt Klangfarbe und Laenge, Variante die Feinheiten.
static func step(surface: StringName, variant: int) -> PackedFloat32Array:
	var r := _rng("step_" + str(surface), variant)
	var dur := 0.16
	var fc := 900.0
	var tau := 0.04
	var thump := 0.5
	var thump_f := 70.0
	var peak := 0.6
	var rise := 0.003  # Anschlagzeit in s; Gras (T40): weich einsetzend, tief, wenig Hoehen
	match surface:
		&"grass":
			dur = 0.24; fc = 380.0; tau = 0.07; thump = 0.9; thump_f = 55.0; rise = 0.028
		&"sand":
			dur = 0.18; fc = 1500.0; tau = 0.05; thump = 0.25
		&"rock":
			dur = 0.10; fc = 3500.0; tau = 0.018; thump = 0.15; thump_f = 180.0; peak = 0.7
		&"water":
			dur = 0.35; fc = 2500.0; tau = 0.09; thump = 0.0
	fc *= 0.85 + 0.3 * r.randf()
	thump_f *= 0.9 + 0.2 * r.randf()
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var a := _alpha(fc)
	var y := 0.0
	var bubbles := []
	if surface == &"water":
		for b in 3:
			bubbles.append([0.02 + 0.2 * r.randf(), 600.0 + 700.0 * r.randf()])
	for i in n:
		var t := float(i) / float(RATE)
		var up := minf(t / rise, 1.0)
		var tup := 1.0  # Anstieg des Thumps (nur Gras)
		if rise > 0.01:
			up = 0.5 - 0.5 * cos(PI * up)  # Cosinus-Anstieg statt Rampe: kein Knick, kein Klick
			tup = up
		var env := up * exp(-t / tau)
		y += a * ((r.randf() * 2.0 - 1.0) - y)
		var v := y * env + thump * tup * sin(TAU * thump_f * t) * exp(-t / 0.05)
		for bb in bubbles:
			var bt: float = t - bb[0]
			if bt > 0.0:
				v += 0.35 * sin(TAU * bb[1] * (1.0 + 4.0 * bt) * bt) * exp(-bt / 0.03)
		s[i] = v
	return _normalize(s, peak)

## Erntegeraeusch je Sorte: Holz = dumpfes Klopfen, Stein = heller Klack, Faser = Rascheln.
static func harvest(kind: StringName) -> PackedFloat32Array:
	var r := _rng("harvest_" + str(kind), 0)
	var n := int(RATE * 0.5)
	var s := PackedFloat32Array()
	s.resize(n)
	match kind:
		&"wood":
			var a := _alpha(700.0)
			var y := 0.0
			for i in n:
				var t := float(i) / float(RATE)
				y += a * ((r.randf() * 2.0 - 1.0) - y)
				var f := 80.0 + 70.0 * exp(-t / 0.05)
				var v := 0.8 * sin(TAU * f * t) * exp(-t / 0.12) + 0.6 * y * exp(-t / 0.03)
				var t2 := t - 0.14
				if t2 > 0.0:
					v += 0.5 * (sin(TAU * 95.0 * t2) * exp(-t2 / 0.1) + 0.5 * y * exp(-t2 / 0.03))
				s[i] = v
			return _normalize(s, 0.8)
		&"stone":
			n = int(RATE * 0.35)
			s.resize(n)
			var a := _alpha(2000.0)
			var y := 0.0
			for i in n:
				var t := float(i) / float(RATE)
				var x := r.randf() * 2.0 - 1.0
				y += a * (x - y)
				var hp := x - y
				s[i] = hp * exp(-t / 0.015) + 0.5 * sin(TAU * 1100.0 * t) * exp(-t / 0.06) + 0.35 * sin(TAU * 1730.0 * t) * exp(-t / 0.05)
			return _normalize(s, 0.8)
		_:
			var lo := _alpha(1500.0)
			var hi := _alpha(5000.0)
			var yl := 0.0
			var yh := 0.0
			var crackles := []
			for k in 7:
				crackles.append([0.45 * r.randf() * r.randf() * 2.0 if k > 0 else 0.0, 0.4 + 0.6 * r.randf()])
			for i in n:
				var t := float(i) / float(RATE)
				var x := r.randf() * 2.0 - 1.0
				yl += lo * (x - yl)
				yh += hi * (x - yh)
				var band := yh - yl
				var env := 0.0
				for c in crackles:
					var ct: float = t - c[0]
					if ct > 0.0:
						env += c[1] * minf(ct / 0.004, 1.0) * exp(-ct / 0.035)
				s[i] = band * env
			return _normalize(s, 0.7)

## T61: Trefferklang: dumpfer Schlag (tiefer Sinus, schnell abfallend) plus kurzes Rauschen.
static func hit() -> PackedFloat32Array:
	var r := _rng("hit", 0)
	var n := int(RATE * 0.22)
	var s := PackedFloat32Array()
	s.resize(n)
	var a := _alpha(2500.0)
	var y := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		y += a * ((r.randf() * 2.0 - 1.0) - y)
		var f := 70.0 + 160.0 * exp(-t / 0.025)
		s[i] = 0.9 * sin(TAU * f * t) * exp(-t / 0.07) + 0.7 * y * exp(-t / 0.02)
	return _normalize(s, 0.9)

## T481: Floete - die C-Dur-Tonleiter C4..C5 (Hz).
const NOTES := [261.63, 293.66, 329.63, 349.23, 392.0, 440.0, 493.88, 523.25]
const NOTE_S := 0.55

static func flute(i: int) -> PackedFloat32Array:
	var f: float = NOTES[i]
	var n := int(NOTE_S * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := _rng("flute", i)
	var breath := 0.0
	var a := _alpha(2500.0)
	for k in n:
		var t := float(k) / RATE
		var env := minf(t / 0.04, 1.0) * minf((NOTE_S - t) / 0.18, 1.0)
		breath += a * (rng.randf_range(-1.0, 1.0) - breath)
		var w := TAU * f * t + 0.03 * sin(TAU * 5.0 * t)   # leichtes Vibrato
		out[k] = env * (sin(w) + 0.22 * sin(2.0 * w) + 0.07 * sin(3.0 * w) + 0.05 * breath)
	return _normalize(out, 0.7)

static func to_stream(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w

# ---------------------------------------------------------------- Messgroessen (Tests, Berichte)

static func peak(s: PackedFloat32Array) -> float:
	var m := 0.0
	for v in s:
		m = maxf(m, absf(v))
	return m

static func rms(s: PackedFloat32Array, from := 0, to := -1) -> float:
	if to < 0:
		to = s.size()
	var acc := 0.0
	for i in range(from, to):
		acc += s[i] * s[i]
	return sqrt(acc / float(maxi(to - from, 1)))

static func mean(s: PackedFloat32Array) -> float:
	var acc := 0.0
	for v in s:
		acc += v
	return acc / float(maxi(s.size(), 1))

## Nulldurchgaenge je Sekunde: grobes Mass fuer die Helligkeit des Klangs.
static func zero_cross_rate(s: PackedFloat32Array) -> float:
	var c := 0
	for i in range(1, s.size()):
		if (s[i - 1] < 0.0) != (s[i] < 0.0):
			c += 1
	return float(c) / (float(s.size()) / float(RATE))

static func is_finite_all(s: PackedFloat32Array) -> bool:
	for v in s:
		if is_nan(v) or is_inf(v):
			return false
	return true

## T90: Ruderschlag (0,3 s): weicher Wasserschlag (tiefpassgefiltertes Rauschen plus tiefer Plopp) und leises Knarren des Ruders.
static func row_stroke(variant: int) -> PackedFloat32Array:
	var r := _rng("row", variant)
	var n := int(RATE * 0.3)
	var s := PackedFloat32Array()
	s.resize(n)
	var a := _alpha(900.0 + 250.0 * float(variant))
	var y := 0.0
	var creak_f := 380.0 + 40.0 * float(variant)
	for i in n:
		var t := float(i) / float(RATE)
		y += a * ((r.randf() * 2.0 - 1.0) - y)
		var splash := 0.9 * y * minf(t / 0.012, 1.0) * exp(-t / 0.07)
		var plop := 0.2 * sin(TAU * (160.0 - 70.0 * minf(t / 0.12, 1.0)) * t) * exp(-t / 0.06)
		var creak := 0.12 * sin(TAU * creak_f * t + 6.0 * sin(TAU * 11.0 * t)) * sin(PI * clampf(t / 0.22, 0.0, 1.0))
		s[i] = splash + plop + creak
	return _normalize(s, ROW_PEAK)
