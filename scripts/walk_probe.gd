class_name WalkProbe
extends RefCounted

## T77: Wanderbarkeit per Flutung. Von `start` aus werden alle Landzellen (Hoehe ueber Wasser + 0,2 m) erreicht, die man in Schritten zu 8 Nachbarzellen betritt,
## solange jeder Schritt hoechstens PlayerController.MAX_SLOPE steigt (Gefaelle zwischen den Zellmitten; Abstieg ist frei). Gibt je Sektor (n gleiche Winkel,
## Sektor k beginnt bei Norden + k * 360/n Grad) {reach: weiteste erreichbare Luftlinie (m), land: weiteste Landzelle ueberhaupt (m)} zurueck.
static func sectors(f: HeightField, start: Vector2, n: int = 5) -> Array[Dictionary]:
	var res := f.config.resolution
	var cell := f.cell
	var half := res * 0.5
	var si := clampi(roundi(start.x / cell + half), 0, res - 1)
	var sj := clampi(roundi(start.y / cell + half), 0, res - 1)
	var seen := PackedByteArray()
	seen.resize(res * res)
	var stack: Array[Vector2i] = [Vector2i(si, sj)]
	seen[sj * res + si] = 1
	var out: Array[Dictionary] = []
	for k in n:
		out.append({"reach": 0.0, "land": 0.0})
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		var h0 := f.heights[c.y * res + c.x]
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var q := Vector2i(c.x + dx, c.y + dy)
				if q.x < 1 or q.y < 1 or q.x >= res - 1 or q.y >= res - 1 or seen[q.y * res + q.x] != 0:
					continue
				var h1 := f.heights[q.y * res + q.x]
				var wx := (q.x - half) * cell
				var wz := (q.y - half) * cell
				if h1 <= f.water_surface_at(wx, wz) + 0.2:
					continue
				var d := sqrt(float(dx * dx + dy * dy)) * cell
				if (h1 - h0) / d > PlayerController.MAX_SLOPE:
					continue
				seen[q.y * res + q.x] = 1
				stack.append(q)
				var v := Vector2(wx, wz) - start
				var sec := int(floor(fposmod(atan2(v.x, -v.y), TAU) / TAU * n)) % n
				out[sec]["reach"] = maxf(float(out[sec]["reach"]), v.length())
	# weiteste Landzelle je Sektor (ohne Steigungsregel): Obergrenze
	for j in range(1, res - 1):
		for i in range(1, res - 1):
			var wx2 := (i - half) * cell
			var wz2 := (j - half) * cell
			if f.heights[j * res + i] <= f.water_surface_at(wx2, wz2) + 0.2:
				continue
			var v2 := Vector2(wx2, wz2) - start
			var sec2 := int(floor(fposmod(atan2(v2.x, -v2.y), TAU) / TAU * n)) % n
			out[sec2]["land"] = maxf(float(out[sec2]["land"]), v2.length())
	return out
