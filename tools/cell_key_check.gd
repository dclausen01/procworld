extends SceneTree

## T120: gibt Builder.cell_key fuer feste Faelle aus ("CASE id x y z rot key"); tools/cell_key_check.sh vergleicht sie mit hub.cell_key aus dem Server-Repo.
## Enthalten sind Rundungskanten (halbe Werte, negative Werte), damit Pythons Bankier-Rundung auffaellt.
func _initialize() -> void:
	var ids := [&"wall", &"stonewall", &"floor", &"ceiling", &"door", &"table", &"torch", &"slantwall"]
	var coords := [Vector3(10, 0, 10), Vector3(0.25, 0.125, 0.25), Vector3(0.75, 0.375, -0.25), Vector3(-0.25, -0.125, 1.25), Vector3(1.5, 3.0, -1.5),
			Vector3(2.5, 134.75, 112.0), Vector3(-2.75, 0.625, 3.25), Vector3(33.3333, 7.7777, -12.1212)]
	var n := 0
	for id in ids:
		for k in coords.size():
			var rot := (n + k) % 4
			print("CASE %s %s %s %s %d %s" % [id, str(coords[k].x), str(coords[k].y), str(coords[k].z), rot, Builder.cell_key(id, coords[k], rot)])
		n += 1
	quit(0)
