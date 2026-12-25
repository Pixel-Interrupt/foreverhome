extends SceneTree
## 0.56 (the bigger map): what the bigger land costs once, headless. Making a map from a seed
## (each part), founding a world on it and on the grown hand-made map (the feral herds placed by
## walks from the spawn), the land's site candidates for a founding (Exodus.site_candidates, once a
## map), the route grid, a made world's save and load. Tools only.
##   godot --headless --path game --script res://tools/bench_map056.gd -- [--seed 5]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Mapgen := preload("res://sim/systems/mapgen.gd")
const Exodus := preload("res://sim/systems/exodus.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Codec := preload("res://sim/save/codec.gd")
const Args := preload("res://tools/args.gd")


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var sd := int(args.get("seed", "5"))
	var t := Time.get_ticks_usec()
	Mapgen._made = {}
	var src: Dictionary = Mapgen.make(defs, sd)
	print("MAKE %.0f ms: %s" % [_ms(t), src.timing])
	t = Time.get_ticks_usec()
	var w := World.new()
	w.found(defs, sd, "2026-11-26T00:00:00Z", true, {"map": "made"})
	print("FOUND made (map already made) %.0f ms: %d alive, %d animals" % [_ms(t), w.living_people().size(), _animals(w)])
	t = Time.get_ticks_usec()
	var w2 := World.new()
	w2.found(defs, sd, "2026-11-26T00:00:00Z")
	print("FOUND grown hand-made %.0f ms: %d alive, %d animals" % [_ms(t), w2.living_people().size(), _animals(w2)])
	Pathing._grids.clear()
	t = Time.get_ticks_usec()
	Pathing.grid(w2.map)
	print("ROUTES %.0f ms" % _ms(t))
	t = Time.get_ticks_usec()
	var sites: Array = Exodus.site_candidates(w2, defs)
	print("SITES %.0f ms: %d candidates" % [_ms(t), sites.size()])
	t = Time.get_ticks_usec()
	var d := Codec.to_dict(w, defs, "b")
	var text := Codec.to_json(d)
	print("SAVE made world %.0f ms, %d bytes (the map %d)" % [_ms(t), text.length(), JSON.stringify(d.map).length()])
	t = Time.get_ticks_usec()
	Mapgen._made = {}
	var r := Codec.from_dict(JSON.parse_string(text), defs)
	print("LOAD made world %.0f ms (%s)" % [_ms(t), "ok" if r.world != null else r.error])
	quit(0)


func _animals(w) -> int:
	var n := 0
	for id in w.entity_ids():
		if w.entities[id].kind == "animal":
			n += 1
	return n


func _ms(t: int) -> float:
	return (Time.get_ticks_usec() - t) / 1000.0
