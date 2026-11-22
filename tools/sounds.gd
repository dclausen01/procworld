extends SceneTree

## Schreibt alle synthetisierten Klaenge als WAV (zum Anhoeren). Aufruf ueber tools/sounds.sh.
func _initialize() -> void:
	var dir := ProjectSettings.globalize_path("res://renders/sounds")
	DirAccess.make_dir_recursive_absolute(dir)
	Sfx.to_stream(Sfx.wind(1), true).save_to_wav(dir.path_join("wind.wav"))
	for s in Sfx.SURFACES:
		for v in Sfx.STEP_VARIANTS:
			Sfx.to_stream(Sfx.step(s, v)).save_to_wav(dir.path_join("step_%s_%d.wav" % [s, v]))
	for k in Sfx.HARVESTS:
		Sfx.to_stream(Sfx.harvest(k)).save_to_wav(dir.path_join("harvest_%s.wav" % k))
	Sfx.to_stream(Sfx.hit()).save_to_wav(dir.path_join("hit.wav"))
	for v in Sfx.ROW_VARIANTS:
		Sfx.to_stream(Sfx.row_stroke(v)).save_to_wav(dir.path_join("row_%d.wav" % v))
	print("WAV nach ", dir)
	quit(0)
