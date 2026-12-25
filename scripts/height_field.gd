class_name HeightField
extends Node3D

## Baut aus Noise eine Höhenkarte und daraus ein Mesh.
## Godot hat kein eingebautes Terrain-System — die Landschaft ist ein
## ArrayMesh mit Vertex-Farben (Biome), keine Splatmap-Textur.

signal generated

## T174 Etappe 2: nur Hoehen rechnen (kein Mesh, keine Kacheln, kein Material) - fuer die Silhouette eines Nachbarsegments im Hintergrund-Thread.
var data_only := false

var config: WorldConfig
var heights := PackedFloat32Array()
var cell := 0.0
var peak := Vector3.ZERO
## Höhe der Wasseroberfläche in Metern über dem tiefsten Punkt.
var water_level := 0.0
## Binnenseen aus der Senkenfüllung (Hydrologie Stufe 1).
var lake_map: LakeMap
## T380: Fluesse (nur neue Welten, nach den Seen angelegt); null = keine.
var rivers: Rivers

var _base: FastNoiseLite
var _warp: FastNoiseLite
var _ridge: FastNoiseLite
var _ridge_soft: FastNoiseLite   ## T103: gleiches Gratrauschen mit nur 2 Oktaven (keine feinen Schneiden), fuer gerundete Kuppen
var _crag: FastNoiseLite
var _moist: FastNoiseLite

## T93: ab dieser Kantenlaenge (m) wird das Hoehenfeld nicht mehr als ein Array fuer die ganze Karte gebaut, sondern kachelweise bei Bedarf
## aus demselben Rauschen berechnet (Normierung aus einer groben Stichprobe, Binnenseen nur in Ausschnitten: make_lakes). Test-Schalter: kleiner setzen.
static var lazy_min_size := 3000.0
const LAZY_TILE := 64          ## Zellen je Hoehen-Kachel (gleich TerrainChunks.CHUNK_CELLS)
const LAZY_COARSE := 400       ## Stichprobenraster fuer Normierung und Meeresspiegel
const LAZY_MAX_TILES := 2500   ## Zwischenspeicher (je (65)^2 Floats = 17 KB)
var lazy := false
var _norm_lo := 0.0
var _norm_span := 1.0
var _tiles_h := {}             ## Vector2i -> PackedFloat32Array((LAZY_TILE+1)^2)
var _tiles_mutex := Mutex.new()
var _coarse_raw := PackedFloat32Array()   ## T138: das grobe Stichprobenraster (LAZY_COARSE^2) bleibt fuer die Gipfelsuche erhalten
var lazy_norm_override := Vector3.ZERO   ## (lo, span, sea_raw) fuer Tests: erzwingt die exakte Normierung des Gesamtfeldes

## T335/T305: Krater der Vulkaninsel auf dem hoechsten Punkt: ebener Boden, gleichmaessige Wand (31 Grad, zu Fuss begehbar), Aussenkegel.
const CRATER_FLOOR_R := 30.0
const CRATER_R := 80.0          ## Rand (Durchmesser 160 m)
const CRATER_DEPTH := 30.0
const CRATER_RIM := 0.95        ## Randhoehe als Anteil von max_height_m (228 m)
const CRATER_SLOPE := 0.55      ## Aussenkegel (m je m)
const CRATER_MARGIN := 500.0    ## Mindestabstand der Mitte vom Kartenrand
var crater := Vector2(INF, INF)  ## Kratermitte (x, z); INF = kein Krater
var _crater_on := false
var _form := {}    ## T547/T548: IslandShapes (leer = keine eigene Form)

func has_crater() -> bool:
	return _crater_on

## T335: in der Arena (Krater samt Rand, 40 m darueber hinaus)?
func in_crater_area(x: float, z: float) -> bool:
	return _crater_on and Vector2(x - crater.x, z - crater.y).length() < CRATER_R + 40.0

## Kratermitte: hoechste Probe eines Rasters (Kante n, Schritt `step`, Ursprung `origin`) im Kartenmittelfeld.
func _place_crater(h: PackedFloat32Array, n: int, step: float, origin: float) -> void:
	_crater_on = false
	crater = Vector2(INF, INF)
	if config.island_type != &"vulkan" or config.rivers <= 0:   # Gelaendeeingriffe nur in neuen Welten (Weiche wie T380/T417)
		return
	var lim := config.size_m * 0.5 - minf(CRATER_MARGIN, config.size_m * 0.25)
	var best := -INF
	for j in n:
		var z := origin + j * step
		if absf(z) > lim:
			continue
		for i in n:
			var x := origin + i * step
			if absf(x) <= lim and h[j * n + i] > best:
				best = h[j * n + i]
				crater = Vector2(x, z)
	_crater_on = best > -INF

## Hoehe h (m) an (x, z) mit Krater: ausserhalb des Rands ein Kegel mit fester Neigung, der im Gelaende auslaeuft; dicht am Rand
## ragt nichts Hoeheres darueber.
func crater_shape(h: float, x: float, z: float) -> float:
	var r := Vector2(x - crater.x, z - crater.y).length()
	var rim := config.max_height_m * CRATER_RIM
	if r <= CRATER_R:
		return rim - CRATER_DEPTH * (1.0 - clampf((r - CRATER_FLOOR_R) / (CRATER_R - CRATER_FLOOR_R), 0.0, 1.0))
	var out := (r - CRATER_R) * CRATER_SLOPE
	return minf(maxf(h, rim - out), rim + out)

## T547: Hoehe nach der Form des Inseltyps (nur Land; ohne Eintrag unveraendert).
func type_shape(h: float) -> float:
	return h if _form.is_empty() else IslandShapes.shape(h, water_level, config.max_height_m, _form)

func generate(cfg: WorldConfig) -> void:
	_crater_on = false
	config = cfg
	_form = IslandShapes.of(cfg)
	cell = cfg.size_m / float(cfg.resolution - 1)
	_make_noise()
	lazy = cfg.size_m >= lazy_min_size
	if lazy:
		_generate_lazy()
		generated.emit()
		return
	_sample_heights()
	_normalize_heights()
	if not _form.is_empty():
		for k in heights.size():
			heights[k] = type_shape(heights[k])
	lake_map = LakeMap.new()
	lake_map.with_springs = config.rivers > 0   # T417 C: nur neue Welten
	var n := config.resolution
	_place_crater(heights, n, cell, -n * 0.5 * cell)
	var lake_heights := heights
	if _crater_on:   # T335: Kegel und Krater; die Seen rechnen mit gefuellter Senke (sonst liefe der Krater voll)
		for j in n:
			for i in n:
				var x := (i - n * 0.5) * cell
				var z := (j - n * 0.5) * cell
				heights[j * n + i] = edge_shape(crater_shape(heights[j * n + i], x, z), mini(mini(i, j), mini(n - 1 - i, n - 1 - j)))
		lake_heights = heights.duplicate()
		for j in n:
			for i in n:
				if Vector2((i - n * 0.5) * cell - crater.x, (j - n * 0.5) * cell - crater.y).length() <= CRATER_R + 4.0:
					lake_heights[j * n + i] = config.max_height_m * CRATER_RIM
	lake_map.compute(lake_heights, config.resolution, cell, water_level)
	if not data_only:
		_build_mesh()
	generated.emit()


## T93: Normierung aus einem groben Raster (LAZY_COARSE^2 Proben). Spitze/Meeresspiegel sind damit Schaetzungen der Gesamtwerte
## (Perzentil des Meeresanteils statistisch gleich). Binnenseen entstehen erst mit make_lakes() (T371), nach den Ruinen.
func _generate_lazy() -> void:
	var raw := PackedFloat32Array()
	var sea_raw := 0.0
	if lazy_norm_override != Vector3.ZERO:
		_norm_lo = lazy_norm_override.x
		_norm_span = lazy_norm_override.y
		sea_raw = lazy_norm_override.z
	else:
		raw.resize(LAZY_COARSE * LAZY_COARSE)
		var step := config.size_m / float(LAZY_COARSE - 1)
		for j in LAZY_COARSE:
			for i in LAZY_COARSE:
				raw[j * LAZY_COARSE + i] = h_at(-config.size_m * 0.5 + i * step, -config.size_m * 0.5 + j * step)
		_coarse_raw = raw
		var sorted := raw.duplicate()
		sorted.sort()
		_norm_lo = sorted[0]
		_norm_span = maxf(sorted[sorted.size() - 1] - _norm_lo, 1.0)
		sea_raw = sorted[int(sorted.size() * config.sea_fraction)]
	water_level = (sea_raw - _norm_lo) / _norm_span * config.max_height_m
	if not _coarse_raw.is_empty():
		_place_crater(_coarse_raw, LAZY_COARSE, config.size_m / float(LAZY_COARSE - 1), -config.size_m * 0.5)
	lake_map = LakeMap.new()   # leer bis make_lakes()
	lake_map.n = 0
	_tiles_h.clear()
	if data_only:
		return
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = load("res://shaders/terrain.gdshader")
	terrain_material.set_shader_parameter("water_level", water_level)
	if chunked:
		chunks = TerrainChunks.new()
		add_child(chunks)
		chunks.build_lazy(self, terrain_material)

## T371: Binnenseen grosser Welten. Erst NACH Ruinen.generate aufrufen: die Erzeugung von Ruinen sieht so dasselbe Gelaende wie vorher.
## `avoid`: Punkte (x, z), an die kein See reichen darf. Kleine Welten haben ihre Seen schon aus generate().
func make_lakes(avoid: Array, pond_block := {}) -> void:   # pond_block: Ruins.pond_block (T547)
	if _crater_on:
		avoid = avoid + [crater]   # T335: kein See und kein Fluss im Krater
	if lazy:
		lake_map = WindowLakes.make(self, avoid)
	if config.rivers > 0:
		rivers = Rivers.build(self, avoid, pond_block)   # T380
		if rivers != null and chunks != null:
			chunks.rebuild_cells(rivers.cells)

## T371: steht an (x, z) Wasser eines Binnensees einer grossen Welt? (Tiere und Kreaturen gehen dort nicht hinein; above_water_at kennt dort nur das Meer,
## damit ihre Erzeugung gleich bleibt.)
func in_big_lake(x: float, z: float) -> bool:
	return lazy and lake_id_at(x, z) >= 0 and water_surface_at(x, z) > _lazy_height_at(x, z) + 0.3

## Hoehe des Gitterpunkts (i, j) (Weltgitter, ausserhalb geklemmt), wie _sample_heights + _normalize_heights.
func _lazy_sample(i: int, j: int) -> float:
	var n := config.resolution
	var h := (h_at((i - n * 0.5) * cell, (j - n * 0.5) * cell) - _norm_lo) / _norm_span * config.max_height_m
	if _crater_on:
		h = crater_shape(h, (i - n * 0.5) * cell, (j - n * 0.5) * cell)
	return type_shape(edge_shape(h, mini(mini(i, j), mini(n - 1 - i, n - 1 - j))))   # T547: nach dem Rand, sonst verschiebt sich dort die Kuestenlinie

## T98: Randkuestenstreifen. Hoehe h (m) einer Gitterzelle mit `ring` Zellen Abstand zum Gitterrand wird von einer Deckelfunktion begrenzt:
## am Rand EDGE_DEPTH m unter dem Wasser, die ersten EDGE_STRIP m mit hoechstens EDGE_SLOPE Anstieg (keine Stufe ueber 1,5 m je Zelle),
## danach quadratisch steiler, sodass nur Randberge angeschnitten werden (ab etwa 300 m Abstand wirkt der Deckel nicht mehr).
## Weich verschnitten (smooth-min), das Innere bleibt unveraendert. Die Randschuerze (T84) setzt bei EDGE_DEPTH nahtlos fort.
const EDGE_FLOOR := 3.0   ## Randhoehe unter dem Wasserspiegel (m)
const EDGE_STRIP := 64.0
const EDGE_SLOPE := 0.4
const EDGE_CURVE := 0.012
const EDGE_SMOOTH := 5.0
const EDGE_STEP := 1.4   ## hoechste Stufe zwischen zwei Nachbarzellen im Randstreifen (m)
func edge_shape(h: float, ring: int) -> float:
	var d := float(ring) * cell
	if d > 420.0:
		return h
	var cap := water_level - EDGE_FLOOR + EDGE_SLOPE * d + EDGE_CURVE * pow(maxf(d - EDGE_STRIP, 0.0), 2.0)
	var diff := absf(h - cap)
	if diff >= EDGE_SMOOTH:
		return minf(h, cap)
	var t := (EDGE_SMOOTH - diff) / EDGE_SMOOTH
	return minf(h, cap) - t * t * EDGE_SMOOTH * 0.25

## T138: Gipfel der Welt, hoechster zuerst: {pos: Vector3, h: float}. Je Massiv EIN Eintrag (Nicht-Maximum-Unterdrueckung im Abstand `sep` m), nur ab `min_h` m Hoehe.
## `limit`: hoechstens so viele Gipfel liefern. Kleine Welten lesen das Hoehenfeld, grosse (lazy) das grobe Stichprobenraster der Normierung; die Position wird danach auf dem echten Feld bergauf verfeinert.
func summits(min_h: float, sep: float, limit := 1000) -> Array[Dictionary]:
	var cand: Array = []   # [-h, x, z]; nur lokale Maxima (8 Nachbarn) ab min_h, sonst waeren es Hunderttausende Zellen
	var n := LAZY_COARSE if lazy else config.resolution
	var gh := PackedFloat32Array()
	gh.resize(n * n)
	for k in n * n:
		gh[k] = type_shape((_coarse_raw[k] - _norm_lo) / _norm_span * config.max_height_m) if lazy else heights[k]
	if lazy and _crater_on:   # T335: die grobe Probe kennt den Krater nicht
		for k in n * n:
			gh[k] = crater_shape(gh[k], -config.size_m * 0.5 + (k % n) * config.size_m / float(n - 1), -config.size_m * 0.5 + (k / n) * config.size_m / float(n - 1))
	var step := (config.size_m / float(n - 1)) if lazy else cell
	var origin := -config.size_m * 0.5 if lazy else -n * 0.5 * cell
	for j in range(1, n - 1):
		for i in range(1, n - 1):
			var h := gh[j * n + i]
			if h < min_h:
				continue
			if h >= gh[j * n + i - 1] and h >= gh[j * n + i + 1] and h >= gh[(j - 1) * n + i] and h >= gh[(j + 1) * n + i] \
					and h >= gh[(j - 1) * n + i - 1] and h >= gh[(j - 1) * n + i + 1] and h >= gh[(j + 1) * n + i - 1] and h >= gh[(j + 1) * n + i + 1]:
				cand.append([-h, origin + i * step, origin + j * step])
	cand.sort()   # nativer Arrayvergleich: hoechster zuerst
	var out: Array[Dictionary] = []
	for c in cand:
		if out.size() >= limit * 2:
			break   # nur die hoechsten Massive (die Verfeinerung erzeugt Hoehenkacheln und ist der teure Teil); doppelt so viele wie gewuenscht,
			        # weil die Reihenfolge nach der groben Probe von der verfeinerten Hoehe um wenige Meter abweichen kann
		var ok := true
		for o in out:
			if Vector2(c[1] - o["pos"].x, c[2] - o["pos"].z).length() < sep:
				ok = false
				break
		if not ok:
			continue
		var x: float = c[1]
		var z: float = c[2]
		var best := plan_height_at(x, z)
		var st := maxf(cell, 4.0)
		for it in 120:   # bergauf verfeinern (Raster der groben Probe kann den Scheitel um bis zu einer Maschenweite verfehlen)
			var moved := false
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)]:
				var h2 := plan_height_at(x + d.x * st, z + d.y * st)
				if h2 > best + 1e-4:
					best = h2
					x += d.x * st
					z += d.y * st
					moved = true
			if not moved:
				break
		out.append({"pos": Vector3(x, best, z), "h": best})
	out.sort_custom(func(p, q): return p["h"] > q["h"])   # endgueltig nach der verfeinerten Hoehe
	return out.slice(0, limit)

func lazy_tile(key: Vector2i) -> PackedFloat32Array:
	_tiles_mutex.lock()
	var hit: Variant = _tiles_h.get(key)
	_tiles_mutex.unlock()
	if hit != null:
		return hit
	var arr := PackedFloat32Array()
	arr.resize((LAZY_TILE + 1) * (LAZY_TILE + 1))
	var i0 := key.x * LAZY_TILE
	var j0 := key.y * LAZY_TILE
	for b in LAZY_TILE + 1:
		for a in LAZY_TILE + 1:
			arr[b * (LAZY_TILE + 1) + a] = _lazy_sample(i0 + a, j0 + b)
	_tiles_mutex.lock()
	if _tiles_h.size() >= LAZY_MAX_TILES:
		for k in _tiles_h.keys().slice(0, LAZY_MAX_TILES / 4):
			_tiles_h.erase(k)
	_tiles_h[key] = arr
	_tiles_mutex.unlock()
	return arr

## Hoehe am Gitterpunkt (i, j) aus den Kacheln (fuer Normalen/Mesh), Indizes auf 0..n-1 geklemmt.
func grid_height(i: int, j: int) -> float:
	var n := config.resolution
	i = clampi(i, 0, n - 1)
	j = clampi(j, 0, n - 1)
	var ti := mini(i / LAZY_TILE, (n - 2) / LAZY_TILE)
	var tj := mini(j / LAZY_TILE, (n - 2) / LAZY_TILE)
	var t := lazy_tile(Vector2i(ti, tj))
	return t[(j - tj * LAZY_TILE) * (LAZY_TILE + 1) + (i - ti * LAZY_TILE)]

const LAZY_PROMOTE := 24       ## Einzelabfragen in einer nicht geladenen Kachel, ab denen die ganze Kachel berechnet wird
var _tile_misses := {}

func _lazy_height_at(x: float, z: float, drawn := false) -> float:
	var n := config.resolution
	var fx := x / cell + n * 0.5
	var fz := z / cell + n * 0.5
	var i := clampi(int(floor(fx)), 0, n - 2)
	var j := clampi(int(floor(fz)), 0, n - 2)
	var tx := clampf(fx - float(i), 0.0, 1.0)
	var tz := clampf(fz - float(j), 0.0, 1.0)
	var ti := i / LAZY_TILE
	var tj := j / LAZY_TILE
	var key := Vector2i(ti, tj)
	_tiles_mutex.lock()
	var cached := _tiles_h.has(key)
	var promote := false
	if not cached:
		var m: int = int(_tile_misses.get(key, 0)) + 1
		_tile_misses[key] = m
		promote = m >= LAZY_PROMOTE
	_tiles_mutex.unlock()
	if not cached and not promote:
		# Streuabfragen (z. B. Ruinensuche): vier Gitterpunkte direkt rechnen statt einer ganzen Kachel (4 us statt 4 ms)
		if drawn:
			var q := _lazy_sample(i + 1, j)
			var r := _lazy_sample(i, j + 1)
			var p := _lazy_sample(i, j) if tx + tz <= 1.0 else _lazy_sample(i + 1, j + 1)
			return p + (q - p) * tx + (r - p) * tz if tx + tz <= 1.0 else p + (r - p) * (1.0 - tx) + (q - p) * (1.0 - tz)
		return lerp(lerp(_lazy_sample(i, j), _lazy_sample(i + 1, j), tx), lerp(_lazy_sample(i, j + 1), _lazy_sample(i + 1, j + 1), tx), tz)
	var t := lazy_tile(key)
	var w := LAZY_TILE + 1
	var o := (j - tj * LAZY_TILE) * w + (i - ti * LAZY_TILE)
	if drawn:
		return t[o] + (t[o + 1] - t[o]) * tx + (t[o + w] - t[o]) * tz if tx + tz <= 1.0 \
			else t[o + w + 1] + (t[o + w] - t[o + w + 1]) * (1.0 - tx) + (t[o + 1] - t[o + w + 1]) * (1.0 - tz)
	return lerp(lerp(t[o], t[o + 1], tx), lerp(t[o + w], t[o + w + 1], tx), tz)

func _lazy_find_spawn() -> Vector2:
	var best := Vector2.ZERO
	var best_d := 1e18
	var step := 8.0 * cell
	var r := 6
	while r < int(config.size_m * 0.5 / step):
		for k in range(-r, r + 1):
			for edge in [Vector2(k, -r), Vector2(k, r), Vector2(-r, k), Vector2(r, k)]:
				var p: Vector2 = edge * step
				var h := _lazy_height_at(p.x, p.y)
				if h >= water_level + 4.0 and h <= water_level + 60.0 and p.length_squared() < best_d:
					best_d = p.length_squared()
					best = p
		if best_d < 1e17:
			break
		r += 1
	return best

## T77: Schwellen der Schroffheits-Zonen (Rauschen 0..1); die Gratstaerke ausserhalb liefert WorldConfig.ridge_soft
const CRAG_LO := 0.66
const CRAG_HI := 0.76
const PEAK_CRAG_KEEP := 0.5   ## T103: in vollen Schroffzonen bleibt die Haelfte der Rundung aus
const PEAK_DOME_AMP := 0.36   ## T103: Gratanteil gerundeter Kuppen ausserhalb schroffer Zonen (T77: 0,30)

func _make_noise() -> void:
	var s := config.world_seed
	_base = _noise(s, 0.0016, FastNoiseLite.FRACTAL_FBM, 4)
	_warp = _noise(s + 7, 0.0011, FastNoiseLite.FRACTAL_FBM, 2)
	_ridge = _noise(s + 91, 0.0026, FastNoiseLite.FRACTAL_RIDGED, 4)
	_ridge_soft = _noise(s + 91, 0.0026, FastNoiseLite.FRACTAL_RIDGED, 2)
	_crag = _noise(s + 313, 0.0030, FastNoiseLite.FRACTAL_FBM, 2)
	_moist = _noise(s + 4242, config.moisture_frequency, FastNoiseLite.FRACTAL_FBM, 3)

func _noise(seed_value: int, freq: float, fractal: int, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.frequency = freq
	n.fractal_type = fractal
	n.fractal_octaves = octaves
	n.fractal_gain = 0.5
	return n

## Rohhöhe in Metern: Kontinent + geridgte Berge, davor Domain Warping.
func h_at(x: float, z: float) -> float:
	var ox := _warp.get_noise_2d(x, z) * 45.0
	var oz := _warp.get_noise_2d(x + 731.0, z - 407.0) * 45.0
	var wx := x + ox
	var wz := z + oz
	var cont := _base.get_noise_2d(wx, wz)
	# T103: ausserhalb schroffer Zonen wird der Betrag |n| des Gratrauschens am Nulldurchgang gerundet (sqrt(n^2 + e^2) - e): Kuppen statt Gratschneiden
	var rn := _ridge.get_noise_2d(wx, wz)
	var crag := smoothstep(lerpf(0.62, CRAG_LO, config.peak_round), lerpf(0.72, CRAG_HI, config.peak_round), _crag.get_noise_2d(wx, wz) * 0.5 + 0.5)
	var rn_soft := _ridge_soft.get_noise_2d(wx, wz)
	var round_w := config.peak_round * (1.0 - PEAK_CRAG_KEEP * crag)   # in schroffen Zonen nur teilweise gerundet
	var an := absf(lerpf(rn, rn_soft, round_w))
	var rg := 1.0 - an
	# T103: Profil quer zum Grat: spitz (rg^2, steilste Stelle oben) gegen Kuppe (1-(1-rg)^2, flach oben, steil am Fuss)
	rg = lerpf(rg * rg, 1.0 - (1.0 - rg) * (1.0 - rg), round_w)
	# T77: Berge sind ueberwiegend sanfter (Grat-Anteil SOFT_RIDGE); nur in `crag`-Zonen bleibt der volle, schroffe Grat
	rg = rg * lerpf(lerpf(config.ridge_soft, maxf(config.ridge_soft, PEAK_DOME_AMP), config.peak_round), 1.0, crag)   # T103: gerundete Kuppen duerfen hoeher werden als die Gratreste von T77
	var mask := smoothstep(-0.15, 0.50, cont)
	return cont * 70.0 + 30.0 + rg * 200.0 * mask

func _sample_heights() -> void:
	var n := config.resolution
	heights.resize(n * n)
	for j in n:
		for i in n:
			heights[j * n + i] = h_at((i - n * 0.5) * cell, (j - n * 0.5) * cell)

## FBM ist nicht gleichmässig verteilt. Ohne Perzentil-Normalisierung liegt
## die halbe Welt unter Wasser und das Bild zeigt eine Insel.
## Auf den echten Wertebereich normieren (nicht auf ein Perzentil), damit die
## Spitze exakt max_height_m erreicht; der Wasserstand ist das sea_fraction-
## Perzentil und wird mitverschoben.
func _normalize_heights() -> void:
	var sorted := heights.duplicate()
	sorted.sort()
	var lo: float = sorted[0]
	var hi: float = sorted[sorted.size() - 1]
	if hi - lo < 1.0:
		return
	var sea_raw: float = sorted[int(sorted.size() * config.sea_fraction)]
	var span := hi - lo
	for k in heights.size():
		heights[k] = (heights[k] - lo) / span * config.max_height_m
	water_level = (sea_raw - lo) / span * config.max_height_m
	_shape_edges(sea_raw, lo, span)

## T98: Randstreifen formen. Der Wasserstand bleibt der der ungeformten Karte (das Innere, Kueste und Seen aendern sich nicht);
## der Meeresanteil steigt nur um die abgeschnittenen Randflaechen.
func _shape_edges(_sea_raw: float, _lo: float, _span: float) -> void:
	_shape_once(heights.duplicate())

## Ein Formdurchgang aus der ungeformten Karte `orig` mit dem aktuellen Wasserstand: Deckel, dann Stufen im Randstreifen auf EDGE_STEP je Zelle begrenzen (nur absenken).
func _shape_once(orig: PackedFloat32Array) -> void:
	var n := config.resolution
	for j in n:
		for i in n:
			heights[j * n + i] = edge_shape(orig[j * n + i], mini(mini(i, j), mini(n - 1 - i, n - 1 - j)))
	var band := int(ceil(EDGE_STRIP / cell)) + 4
	for pass_i in 2:
		for j in n:
			for i in n:
				if mini(mini(i, j), mini(n - 1 - i, n - 1 - j)) > band:
					continue
				var k := j * n + i
				if i > 0:
					heights[k] = minf(heights[k], heights[k - 1] + EDGE_STEP)
				if j > 0:
					heights[k] = minf(heights[k], heights[k - n] + EDGE_STEP)
		for j in range(n - 1, -1, -1):
			for i in range(n - 1, -1, -1):
				if mini(mini(i, j), mini(n - 1 - i, n - 1 - j)) > band:
					continue
				var k2 := j * n + i
				if i < n - 1:
					heights[k2] = minf(heights[k2], heights[k2 + 1] + EDGE_STEP)
				if j < n - 1:
					heights[k2] = minf(heights[k2], heights[k2 + n] + EDGE_STEP)

func moisture_at(x: float, z: float) -> float:
	return clampf(_moist.get_noise_2d(x, z) * 0.5 + 0.5, 0.0, 1.0)

## Bilineare Höhe an einer Weltposition — Basis für Lauf-Controller u.ä.
## T363: Hoehen eines (n+2)^2-Rasters um `c` (Zelle `step` m, Reihe fuer Reihe, ein Rand ringsum): die Begehbarkeitsraster fuer den Hub
## fragten jede Hoehe bis zu fuenfmal ab, in grossen Welten (live gerechnet) kostete das die Haelfte der Zeit.
func height_patch(c: Vector2, n: int, step: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize((n + 2) * (n + 2))
	for j in n + 2:
		for i in n + 2:
			out[j * (n + 2) + i] = plan_height_at(c.x + (float(i - 1) + 0.5 - n / 2.0) * step, c.y + (float(j - 1) + 0.5 - n / 2.0) * step)
	return out

## T560: der Boden, den man sieht und begeht - genau die gezeichneten Dreiecke (TerrainChunks Stufe 0: p,q,r / q,s,r je Zelle, an Fluessen und Tuempeln
## Rivers.SUB-fach feiner). In verdrehten Zellen liegt er bis ueber 10 cm neben plan_height_at.
func height_at(x: float, z: float) -> float:
	if rivers != null and not rivers.cells.is_empty():
		var n := config.resolution
		var i := clampi(floori(x / cell + n * 0.5), 0, n - 2)
		var j := clampi(floori(z / cell + n * 0.5), 0, n - 2)
		if rivers.cells.has(j * n + i):
			var d := cell / Rivers.SUB
			var x0 := (i - n * 0.5) * cell
			var z0 := (j - n * 0.5) * cell
			var a := clampi(floori((x - x0) / d), 0, Rivers.SUB - 1)
			var b := clampi(floori((z - z0) / d), 0, Rivers.SUB - 1)
			var u := clampf((x - x0) / d - a, 0.0, 1.0)
			var v := clampf((z - z0) / d - b, 0.0, 1.0)
			x0 += a * d
			z0 += b * d
			var h10 := plan_height_at(x0 + d, z0)
			var h01 := plan_height_at(x0, z0 + d)
			if u + v <= 1.0:
				var h00 := plan_height_at(x0, z0)
				return h00 + (h10 - h00) * u + (h01 - h00) * v
			var h11 := plan_height_at(x0 + d, z0 + d)
			return h11 + (h01 - h11) * (1.0 - u) + (h10 - h11) * (1.0 - v)
	return base_height_at(x, z, true)

## T560: Rechenhoehe (bilinear) fuer den Weltaufbau: Baeume, Ruinen, Hoehlen, Tiere, Fundorte bestehender Welten stehen danach fest. Im laufenden Spiel height_at nehmen.
func plan_height_at(x: float, z: float) -> float:
	if rivers != null:
		return rivers.carve(x, z, base_height_at(x, z))
	return base_height_at(x, z)

## T380: Hoehe ohne die Flussrinne.
## `drawn`: auf den gezeichneten Dreiecken statt bilinear (T560).
func base_height_at(x: float, z: float, drawn := false) -> float:
	if lazy:
		return _lazy_height_at(x, z, drawn)
	var n := config.resolution
	var fx := x / cell + n * 0.5
	var fz := z / cell + n * 0.5
	var i := clampi(int(floor(fx)), 0, n - 2)
	var j := clampi(int(floor(fz)), 0, n - 2)
	var tx := clampf(fx - float(i), 0.0, 1.0)
	var tz := clampf(fz - float(j), 0.0, 1.0)
	var h00 := heights[j * n + i]
	var h10 := heights[j * n + i + 1]
	var h01 := heights[(j + 1) * n + i]
	var h11 := heights[(j + 1) * n + i + 1]
	if drawn:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz if tx + tz <= 1.0 else h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)
	return lerp(lerp(h00, h10, tx), lerp(h01, h11, tx), tz)

## T77: Steigungskennzahlen ueber alle Landzellen (Hoehe > Wasserstand), Gefaelle aus zentralen Differenzen:
## {land_cells, over45 (Anteil mit Gefaelle > 1,0), over60 (> tan 60 Grad), max_h}
## T103: Hochlagen (> min_h): Anteil der Flaeche mit Gefaelle > 55 Grad und mittlere Kruemmung (|Laplace| in 1/m) an den Gipfeln (lokale Maxima im 7x7-Fenster).
func highland_stats(min_h: float = 140.0) -> Dictionary:
	var n := config.resolution
	var high := 0
	var steep := 0
	var peaks := 0
	var curv := 0.0
	var tan55 := tan(deg_to_rad(55.0))
	for j in range(3, n - 3):
		for i in range(3, n - 3):
			var h := heights[j * n + i]
			if h <= min_h:
				continue
			high += 1
			var gx := (heights[j * n + i + 1] - heights[j * n + i - 1]) / (2.0 * cell)
			var gz := (heights[(j + 1) * n + i] - heights[(j - 1) * n + i]) / (2.0 * cell)
			if sqrt(gx * gx + gz * gz) > tan55:
				steep += 1
			var is_peak := true
			for dj in range(-3, 4):
				for di in range(-3, 4):
					if heights[(j + dj) * n + i + di] > h:
						is_peak = false
						break
				if not is_peak:
					break
			if is_peak:
				peaks += 1
				curv += absf(heights[j * n + i - 1] + heights[j * n + i + 1] + heights[(j - 1) * n + i] + heights[(j + 1) * n + i] - 4.0 * h) / (cell * cell)
	return {"high_cells": high, "over55": float(steep) / maxf(float(high), 1.0), "peaks": peaks, "curvature": curv / maxf(float(peaks), 1.0)}

func slope_stats() -> Dictionary:
	var n := config.resolution
	var land := 0
	var s45 := 0
	var s60 := 0
	var mx := 0.0
	for j in range(1, n - 1):
		for i in range(1, n - 1):
			var h := heights[j * n + i]
			mx = maxf(mx, h)
			if h <= water_level:
				continue
			land += 1
			var gx := (heights[j * n + i + 1] - heights[j * n + i - 1]) / (2.0 * cell)
			var gz := (heights[(j + 1) * n + i] - heights[(j - 1) * n + i]) / (2.0 * cell)
			var g := sqrt(gx * gx + gz * gz)
			if g > 1.0:
				s45 += 1
			if g > 1.7320508:
				s60 += 1
	return {"land_cells": land, "over45": float(s45) / maxf(float(land), 1.0), "over60": float(s60) / maxf(float(land), 1.0), "max_h": mx}

## Spawn-Punkt (x, z): Land nahe der Kartenmitte, 4-60 m ueber dem Meer. Gemeinsame Quelle fuer Spieler und POI-Platzierung.
func find_spawn() -> Vector2:
	if lazy:
		return _lazy_find_spawn()
	var best := Vector2.ZERO
	var best_d := 1e18
	var n := config.resolution
	for j in range(4, n - 4, 2):
		for i in range(4, n - 4, 2):
			var h := heights[j * n + i]
			if h < water_level + 4.0 or h > water_level + 60.0:
				continue
			var p := Vector2((i - n * 0.5) * cell, (j - n * 0.5) * cell)
			if p.length_squared() < best_d:
				best_d = p.length_squared()
				best = p
	return best

## Höhe der Wasseroberfläche an einer Position: Seespiegel, sonst Meeresspiegel.
## T175: Binnenseen zugefroren (setzt die Welt nach der Jahreszeit). Das Meer friert nie.
var lakes_frozen := false

## Hoehe der Eisflaeche an (x, z) oder -INF (kein zugefrorener See dort).
func ice_at(x: float, z: float) -> float:
	if not lakes_frozen:
		return -INF
	var id := lake_id_at(x, z)
	var lake := float(lake_map.lakes[id]["level"]) if id >= 0 else -INF
	return maxf(lake, rivers.water_at(x, z)) if rivers != null else lake   # T380: Fluesse frieren mit

## T191: Id des Sees an (x, z), -1 = kein See (Meer oder Land).
func lake_id_at(x: float, z: float) -> int:
	if lake_map == null or lake_map.lakes.is_empty():
		return -1
	var n := config.resolution
	var i := clampi(roundi(x / cell + n * 0.5), 0, n - 1)
	var j := clampi(roundi(z / cell + n * 0.5), 0, n - 1)
	return lake_map.id_at(i, j)

func water_surface_at(x: float, z: float) -> float:
	if rivers != null:
		return maxf(standing_water_at(x, z), rivers.water_at(x, z))
	return standing_water_at(x, z)

## T380: Spiegel des stehenden Wassers (See, sonst Meer), ohne Fluesse.
func standing_water_at(x: float, z: float) -> float:
	if lake_map.lakes.is_empty():
		return water_level   # kurzer Weg: die Ruinensuche grosser Welten fragt sehr oft, bevor es Seen gibt (T371)
	var id := lake_id_at(x, z)
	if id >= 0:
		return lake_map.lakes[id]["level"]
	return water_level

## T25: Hoehe ueber dem Bezugswasser je Vertex (== UV2.x im Mesh) und bilineare Abfrage.
var shore_above := PackedFloat32Array()

func above_water_at(x: float, z: float) -> float:
	if lazy:
		return _lazy_height_at(x, z) - water_level
	var n := config.resolution
	var fx := x / cell + n * 0.5
	var fz := z / cell + n * 0.5
	var i := clampi(int(floor(fx)), 0, n - 2)
	var j := clampi(int(floor(fz)), 0, n - 2)
	var tx := clampf(fx - float(i), 0.0, 1.0)
	var tz := clampf(fz - float(j), 0.0, 1.0)
	return lerpf(lerpf(shore_above[j * n + i], shore_above[j * n + i + 1], tx), lerpf(shore_above[(j + 1) * n + i], shore_above[(j + 1) * n + i + 1], tx), tz)

## T25: Gelaende-Shader-Material (Uniforms: water_level, detail_on, ...).
var terrain_material: ShaderMaterial
## T87: Gelaende als Kacheln mit LOD (true) oder wie vor T87 ein Einzelmesh (false, Vergleichsmessung).
static var chunked := true
var chunks: TerrainChunks

func _build_mesh() -> void:
	var n := config.resolution
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	# T25: Bezugswasserhoehe je Vertex (Meer oder naher See, <= 3 Zellen Abstand) -> Sand-Shader.
	var ref := PackedFloat32Array()
	ref.resize(n * n)
	ref.fill(water_level)
	for lake in lake_map.lakes:
		for c: int in lake["cells"]:
			var ci := c % n
			var cj := c / n
			for dj in range(maxi(cj - 3, 0), mini(cj + 4, n)):
				for di in range(maxi(ci - 3, 0), mini(ci + 4, n)):
					ref[dj * n + di] = lake["level"]
	verts.resize(n * n)
	norms.resize(n * n)
	cols.resize(n * n)
	uvs.resize(n * n)
	uv2s.resize(n * n)

	for j in n:
		for i in n:
			var idx := j * n + i
			var x := (i - n * 0.5) * cell
			var z := (j - n * 0.5) * cell
			var h := heights[idx]
			verts[idx] = Vector3(x, h, z)
			if h > peak.y:
				peak = verts[idx]

			var hl := heights[j * n + maxi(i - 1, 0)]
			var hr := heights[j * n + mini(i + 1, n - 1)]
			var hd := heights[maxi(j - 1, 0) * n + i]
			var hu := heights[mini(j + 1, n - 1) * n + i]
			var nr := Vector3(hl - hr, 2.0 * cell, hd - hu).normalized()
			norms[idx] = nr
			uvs[idx] = Vector2(float(i) / float(n - 1), float(j) / float(n - 1)) * 40.0
			uv2s[idx] = Vector2(h - ref[idx], 0.0)
			cols[idx] = _biome_color(h, 1.0 - nr.y, moisture_at(x, z))

	var idxs := PackedInt32Array()
	if not chunked:
		idxs.resize((n - 1) * (n - 1) * 6)
		var k := 0
		for j in n - 1:
			for i in n - 1:
				var a := j * n + i
				var b := a + 1
				var c := a + n
				var d := c + 1
				# Godot: Vorderseite = Uhrzeigersinn (von oben, +y). Sonst wird die
				# Oberseite weggeschnitten und man sieht das Gelände von innen.
				idxs[k] = a
				idxs[k + 1] = b
				idxs[k + 2] = c
				idxs[k + 3] = b
				idxs[k + 4] = d
				idxs[k + 5] = c
				k += 6

	if edge_apron:
		_add_edge_apron(verts, norms, cols, uvs, uv2s, idxs)

	shore_above.resize(n * n)
	for q in n * n:
		shore_above[q] = uv2s[q].x
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idxs

	var mesh := ArrayMesh.new()
	if chunked:
		if edge_apron:
			mesh = _compact_mesh(arrays)
	else:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	terrain_material = ShaderMaterial.new()
	terrain_material.shader = load("res://shaders/terrain.gdshader")
	terrain_material.set_shader_parameter("water_level", water_level)

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = terrain_material
	if chunked:
		# T87: Kacheln mit LOD; die Randschuerze (Gitterrand voller Aufloesung) ist ein eigenes Mesh im selben Material
		mi.name = "EdgeApron"
		add_child(mi)
		chunks = TerrainChunks.new()
		add_child(chunks)
		chunks.build(self, terrain_material, verts, norms, cols, uvs, uv2s)
	else:
		mi.name = "TerrainMesh"
		add_child(mi)

## T87: Mesh nur aus den vom Index benutzten Vertices (der Randstreifen braucht nicht das ganze Gitter im Puffer).
func _compact_mesh(arrays: Array) -> ArrayMesh:
	var old_idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var remap := {}
	var order: Array[int] = []
	for v in old_idx:
		if not remap.has(v):
			remap[v] = order.size()
			order.append(v)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var nv := PackedVector3Array()
	var nn := PackedVector3Array()
	var nc := PackedColorArray()
	var nu := PackedVector2Array()
	var nu2 := PackedVector2Array()
	for v in order:
		nv.append(arrays[Mesh.ARRAY_VERTEX][v])
		nn.append(arrays[Mesh.ARRAY_NORMAL][v])
		nc.append(arrays[Mesh.ARRAY_COLOR][v])
		nu.append(arrays[Mesh.ARRAY_TEX_UV][v])
		nu2.append(arrays[Mesh.ARRAY_TEX_UV2][v])
	var ni := PackedInt32Array()
	for v in old_idx:
		ni.append(remap[v])
	out[Mesh.ARRAY_VERTEX] = nv
	out[Mesh.ARRAY_NORMAL] = nn
	out[Mesh.ARRAY_COLOR] = nc
	out[Mesh.ARRAY_TEX_UV] = nu
	out[Mesh.ARRAY_TEX_UV2] = nu2
	out[Mesh.ARRAY_INDEX] = ni
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return m

## T84: Randschuerze. Das Gelaendequadrat endet sonst abrupt (je nach Randhoehe mit einer Schnittkante ueber dem Wasser). Ein Ring ausserhalb des Gitters laeuft vom Rand
## nach aussen unter Wasser aus (bis EDGE_DEPTH m unter den Wasserstand, EDGE_LEN m breit), im selben Mesh
## und Material (kein zusaetzlicher Draw-Call). Die Hoehenkarte bleibt unveraendert (Kueste, Seen, Meeresanteil, Vegetation wie vorher).
const EDGE_DEPTH := 14.0
const EDGE_LEN := 160.0   ## konstante Auslaufbreite (gleichmaessiger Streifen; auch ein 220-m-Berg am Rand faellt so mit ~55 Grad ins Meer)
static var edge_apron := true   ## false: Vergleichsrender ohne Randschuerze (vor T84)

func _add_edge_apron(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, uv2s: PackedVector2Array, idxs: PackedInt32Array) -> void:
	var n := config.resolution
	var ring: Array[Vector2i] = []
	for i in n:
		ring.append(Vector2i(i, 0))
	for j in range(1, n):
		ring.append(Vector2i(n - 1, j))
	for i in range(n - 2, -1, -1):
		ring.append(Vector2i(i, n - 1))
	for j in range(n - 2, 0, -1):
		ring.append(Vector2i(0, j))
	var m := ring.size()
	var outer_base := verts.size()   # die Aussenvertices werden hier angehaengt
	var inner_idx: Array[int] = []
	for q in m:
		var c: Vector2i = ring[q]
		var idx := c.y * n + c.x
		var h := heights[idx]
		var dir := Vector2(-1.0 if c.x == 0 else (1.0 if c.x == n - 1 else 0.0), -1.0 if c.y == 0 else (1.0 if c.y == n - 1 else 0.0)).normalized()
		var target := minf(h, water_level - EDGE_DEPTH)
		var length := EDGE_LEN
		var p0 := verts[idx]
		inner_idx.append(idx)
		verts.append(Vector3(p0.x + dir.x * length, target, p0.z + dir.y * length))
		norms.append(Vector3.UP)
		cols.append(_biome_color(target, 0.2, 0.5))
		uvs.append(uvs[idx])
		uv2s.append(Vector2(target - water_level, 0.0))
	for q in m:
		var q2 := (q + 1) % m
		var a := inner_idx[q]
		var b := inner_idx[q2]
		var c2 := outer_base + q
		var d := outer_base + q2
		idxs.append_array([a, c2, b, b, c2, d])

## Fels an der Steilheit festmachen, nicht an der Höhe — sonst wird das
## ganze Gebirge grau.
func _biome_color(h: float, slope: float, m: float) -> Color:
	var moor := config != null and config.island_type == &"moor"   # T547: eigene Grundfarben - die Toenung (season_tint) trifft nur gruene Flaechen, trockener Boden bliebe sandgelb
	var c := (Color(0.36, 0.30, 0.17) if moor else Color(0.50, 0.48, 0.26)).lerp(Color(0.21, 0.34, 0.15) if moor else Color(0.20, 0.38, 0.16), m)
	if m < 0.36:
		c = c.lerp(Color(0.37, 0.28, 0.18) if moor else Color(0.74, 0.63, 0.40), clampf((0.36 - m) * 4.0, 0.0, 1.0))
	if h > 110.0 and m > 0.45:
		c = c.lerp(Color(0.42, 0.46, 0.36), smoothstep(110.0, 165.0, h))
	if slope > 0.34:
		c = c.lerp(Color(0.40, 0.37, 0.34), clampf((slope - 0.34) * 1.8, 0.0, 1.0))
	if h > 165.0:
		var cap := Color(0.93, 0.95, 0.98)
		if config != null and not IslandClimate.params(config.island_type)["cap"]:
			cap = IslandClimate.params(config.island_type)["rock"]   # T301: Tropen/Vulkan ohne Gipfelschnee
		c = c.lerp(cap, smoothstep(165.0, 195.0, h))
	if moor:   # T547: Torf in feuchten Senken, Heide auf trockenerem Boden
		c = c.lerp(Color(0.17, 0.13, 0.09), 0.62 * smoothstep(0.56, 0.68, m))
		c = c.lerp(Color(0.33, 0.24, 0.21), 0.55 * (smoothstep(0.38, 0.43, m) - smoothstep(0.45, 0.50, m)))
	# Sand am Wasser macht seit T25 der Gelaende-Shader (shaders/terrain.gdshader).
	return c
