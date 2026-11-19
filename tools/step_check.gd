extends SceneTree

## T40: misst die Schritt-WAVs (Energieanteil > 4 kHz, Anschlagzeit, spektraler Schwerpunkt, Hash je Untergrund).
## Aufruf: godot --headless --path . --script res://tools/step_check.gd

const HF := 4000.0

## Naive DFT ueber 0..Nyquist in 50-Hz-Schritten: (Energie > HF / Gesamt, Schwerpunkt in Hz)
static func spectrum(s: PackedFloat32Array) -> Array:
	var tot := 0.0
	var hi := 0.0
	var wsum := 0.0
	var f := 50.0
	while f < Sfx.RATE / 2.0:
		var re := 0.0
		var im := 0.0
		var w := TAU * f / float(Sfx.RATE)
		for i in s.size():
			re += s[i] * cos(w * i)
			im -= s[i] * sin(w * i)
		var e := re * re + im * im
		tot += e
		wsum += e * f
		if f >= HF:
			hi += e
		f += 50.0
	return [hi / tot, wsum / tot]

static func attack_ms(s: PackedFloat32Array) -> float:
	var m := 0.0
	var idx := 0
	for i in s.size():
		if absf(s[i]) > m:
			m = absf(s[i])
			idx = i
	return 1000.0 * idx / float(Sfx.RATE)

func _initialize() -> void:
	for surf in Sfx.SURFACES:
		var hi := 0.0
		var cen := 0.0
		var att := 0.0
		var hsh := 0
		for v in Sfx.STEP_VARIANTS:
			var s := Sfx.step(surf, v)
			var sp := spectrum(s)
			hi += sp[0]
			cen += sp[1]
			att += attack_ms(s)
			hsh = hsh * 31 + hash(s)
		var n := float(Sfx.STEP_VARIANTS)
		print("STEP %s hf=%.5f centroid=%.0f attack_ms=%.1f hash=%d" % [surf, hi / n, cen / n, att / n, hsh])
	quit(0)
