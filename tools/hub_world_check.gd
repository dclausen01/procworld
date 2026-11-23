extends SceneTree

## T119: Verbinden in Stufe 1 gegen eine Welt, die der Hub haelt: ehrliche Meldung ("Mitspielen"), keine Minutenzahl, kein "besetzt von Hub".
## Aufruf ueber tools/hub_world_check.sh (startet Server und Hub auf denselben Wegwerf-Daten): -- --url <http-url>
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var url: String = a[a.find("--url") + 1]
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	var t := 0
	while w.player == null and t < 3000:
		await process_frame
		t += 1
	var r: Dictionary = await w._join_connect(url, "testwelt", "test", "Stufe1", func(): return false)
	print("INFO Meldung: ", r["msg"])
	check("Verbinden in Stufe 1 gegen Hub-Welt scheitert", not r["ok"], "")
	check("Meldung nennt Mitspielen", "Mitspielen" in str(r["msg"]), r["msg"])
	var has_digit := false
	for ch in str(r["msg"]):
		if ch >= "0" and ch <= "9":
			has_digit = true
	check("Meldung ohne Minutenzahl", not has_digit, r["msg"])
	check("Meldung sagt nicht 'besetzt von Hub'", not ("besetzt" in str(r["msg"]) and "Hub spielt" in str(r["msg"])), r["msg"])
	check("kein Link entstanden", w.link == null, "")
	quit(1 if fails > 0 else 0)
