extends SceneTree
# Gibt {seed, gen} der Standard-Weltkonfiguration als JSON aus (fuer das Anlegen einer leeren Hub-Welt).

func _initialize() -> void:
	var c := WorldConfig.new()
	var d := {"seed": int(c.world_seed), "gen": Savegame.gen_of(c)}
	print("CREATE_JSON ", JSON.stringify(d))
	quit(0)
