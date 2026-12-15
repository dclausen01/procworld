class_name BedLook
extends RefCounted

## T406: Aussehen des Kornbeets (Modul "field"): unebene Erde mit kleinen Schollen. Nur Darstellung, keine Kollision, kein Zustand.
## Die Schollen sind eine MultiMesh je Beet (ein Draw-Call), Lage rein aus der uid (kein Zufall: Koop-Spieler sehen dasselbe Beet).

const COUNT := 72
const TOP := 0.12        ## Oberkante der Erdbox im Modul (recipes.gd, field)
const INNER := 0.90      ## Schollen nur innerhalb der Einfassung (halbe Kantenlaenge, m)

static var _mesh: BoxMesh
static var _mat: StandardMaterial3D

static func _h(i: int, salt: int) -> float:
	var h: int = (i * 73856093) ^ (salt * 19349663) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0

static func clods(uid: int) -> MultiMeshInstance3D:
	if _mesh == null:
		_mesh = BoxMesh.new()
		_mesh.size = Vector3.ONE
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.albedo_color = Recipes.find(&"field")["color"]   # Farbe der Erde, die Schollen variieren nur in der Helligkeit
		_mat.roughness = 1.0
		_mat.set_meta("keep", true)
		PieceMaterial.apply(_mat, PieceMaterial.SOIL)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _mesh
	mm.instance_count = COUNT
	for i in COUNT:
		var k := uid * 977 + i
		var w := 0.07 + 0.09 * _h(k, 1)
		var d := 0.07 + 0.09 * _h(k, 2)
		var hgt := 0.02 + 0.03 * _h(k, 3)
		var x := (_h(k, 4) * 2.0 - 1.0) * INNER
		var z := (_h(k, 5) * 2.0 - 1.0) * INNER
		var b := Basis(Vector3.UP, _h(k, 6) * PI).scaled(Vector3(w, hgt, d))
		mm.set_instance_transform(i, Transform3D(b, Vector3(x, TOP + hgt * 0.4, z)))   # ein Teil steckt in der Erde: Kuppe, keine schwebende Kiste
		var c := 0.70 + 0.60 * _h(k, 7)
		mm.set_instance_color(i, Color(c, c * 0.97, c * 0.97))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Clods"
	mi.multimesh = mm
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
