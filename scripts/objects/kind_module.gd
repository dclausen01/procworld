extends RefCounted
## T434: Baumodule im Register. Jedes Modul hat EINEN Datensatz: der State ist der Dictionary, auf dem der Builder arbeitet (Builder.pieces ist nur die
## geordnete Sicht). Bau, Abbau, Verschieben und Wiederherstellen laufen ueber Builder._reg_*; der Spielstand liest die Module aus dem Register.
## Schluessel = uid (je Segment vergeben). Hub-autoritativ: Bau und Abbau entscheidet der Hub (T422).
static func spec() -> Dictionary:
	return {"kind": &"module", "defaults": {}, "owner": "hub", "persist": true, "ref": true}

## Speicherform = die bestehende Modul-Zeile des Spielstands (record_of), damit alte und neue Staende gleich lesbar sind.
static func save_state(o: Dictionary) -> Dictionary:
	return Savegame.record_of(o["state"], str(o["seg"]))

static func from_state(saved: Dictionary) -> Dictionary:
	return Savegame.pieces_of([saved])[0]
