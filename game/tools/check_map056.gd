extends SceneTree
## 0.56: the bigger map. The hand-made map grown to 768 x 640 round its old 384 x 320 block (byte
## for byte, everything that stood and lived on it where it was), with eight more villages; maps
## made from a seed for new worlds (sim/systems/mapgen.gd), kept in the save (format 15); the
## land's squares keyed for any width; the feral herds as many as the land holds. tests/test_map056.py.
##   godot --headless --path game --script res://tools/check_map056.gd -- --fixtures /abs/fixtures/saves [--playtest /abs/world.json] [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Migrate := preload("res://sim/save/migrate.gd")
const Mapgen := preload("res://sim/systems/mapgen.gd")
const Land := preload("res://sim/systems/land.gd")
const Feral := preload("res://sim/systems/feral.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Places := preload("res://sim/systems/places.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const MakeMap := preload("res://tools/make_map056.gd")
const Args := preload("res://tools/args.gd")

## The map as it stood in 0.55 (384 x 320, a newline after each row): every world saved before
## 0.56 stands on it, now at the top left of grown_region; slice_region is still it. Never update this.
const BLOCK_055_SHA := "de9d03dd61e66a391ac1129ef6a166e5edba17cf4da2c9bd984419e7bf0221a6"
const OLD_PLACES := ["homestead", "brackenford", "hermitage", "eastmere"]

var defs: Defs
var fixtures := ""
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	fixtures = args.get("fixtures", "")
	playtest = args.get("playtest", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := String(args.get("only", ""))
	for name in ["the_old_block_is_byte_identical", "the_map_grew_with_eight_villages", "the_tool_draws_the_committed_map",
			"the_new_villages_are_peopled_and_kept", "a_made_map_is_its_seeds_own", "a_made_map_is_a_whole_land",
			"a_made_world_founds_saves_and_goes_on", "a_made_map_save_refuses_damage", "land_squares_are_keyed_for_any_width",
			"older_land_keys_migrate", "feral_herds_scale_with_the_land", "older_worlds_gain_the_villages_once",
			"playtest_world_keeps_everything"]:
		if only != "" and name != only:
			continue
		var t := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg) + "  (%.1f s)" % ((Time.get_ticks_msec() - t) / 1000.0))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _src() -> Dictionary:
	return defs.maps["grown_region"]


## A fresh world on the grown map (the tools found on the 384 x 320 unless asked).
func _grown_world(sd: int, with_people := true) -> World:
	var w := World.new()
	w.found(defs, sd, "2026-11-26T00:00:00Z", with_people, {"map": "grown_region"})
	return w


func the_old_block_is_byte_identical() -> String:
	var rows: PackedStringArray = _src().rows
	var text := ""
	var small := ""
	for y in 320:
		text += rows[y].substr(0, 384) + "\n"
		small += defs.maps["slice_region"].rows[y] + "\n"
	if text.sha256_text() != BLOCK_055_SHA:
		return "the 384 x 320 that worlds stand on changed in the grown map (sha %s)" % text.sha256_text()
	if small.sha256_text() != BLOCK_055_SHA or defs.maps["slice_region"].rows.size() != 320:
		return "slice_region should still be the 384 x 320 (sha %s)" % small.sha256_text()
	# and what stood there in map.json, in its order, as slice_region has it
	var old: Dictionary = defs.maps["slice_region"].meta
	for k in ["structures", "places", "people", "bonds", "opinions", "stores", "livestock"]:
		var a: Array = old.get(k, [])
		var b: Array = _src().meta.get(k, []).slice(0, a.size())
		if JSON.stringify(a) != JSON.stringify(b):
			return "the grown map's %s should begin with the old map's, as they were" % k
	if old.spawn != _src().meta.spawn or JSON.stringify(old.get("passers_by", {})) != JSON.stringify(_src().meta.get("passers_by", {})):
		return "the spawn and the passers-by should be the old map's"
	return ""


func _new_places() -> Array:
	return _src().meta.places.filter(func(p): return not String(p.id) in OLD_PLACES)


func the_map_grew_with_eight_villages() -> String:
	var meta: Dictionary = _src().meta
	if int(meta.size[0]) != 768 or int(meta.size[1]) != 640:
		return "the map is %s, not 768 x 640 (four times the land)" % [meta.size]
	if meta.places.size() != 12:
		return "the map should have twelve places (has %d)" % meta.places.size()
	for i in 4:
		if String(meta.places[i].id) != OLD_PLACES[i]:
			return "the old places should come first, as they were"
	for p in _new_places():
		var a: Array = p.area
		if int(a[0]) < 384 and int(a[1]) < 320:
			return "%s is inside the old block" % p.id
	for s in meta.structures:
		var x := int(s.pos[0])
		var y := int(s.pos[1])
		var fp: Array = defs.get_def("structures", String(s.type)).footprint
		if x < 384 and y < 320 and (x + int(fp[0]) > 384 or y + int(fp[1]) > 320):
			return "a %s at %s straddles the old block's edge" % [s.type, s.pos]
	var gates := {}
	for g in meta.gates:
		gates[String(g.id)] = Vector2i(int(g.pos[0]), int(g.pos[1]))
	if gates.size() != 2 or gates.get("east", Vector2i.ZERO).x != 767 or gates.get("south", Vector2i.ZERO).y != 639:
		return "the gates should be on the new east and south edges (%s)" % [gates]
	var rows: PackedStringArray = _src().rows
	if rows[123][384] != "#" or rows[320][44] != "#":
		return "the old east road and south track should go on into the new land (%s, %s)" % [rows[123][384], rows[320][44]]
	var grown: Dictionary = meta.get("grown", {})
	if grown.is_empty() or Vector2i(int(grown.from[0]), int(grown.from[1])) != Vector2i(384, 320):
		return "the map should say what it grew from"
	return ""


func the_tool_draws_the_committed_map() -> String:
	var made: Dictionary = MakeMap.grow(defs, {})
	if made.has("error"):
		return made.error
	var rows: PackedStringArray = _src().rows
	if made.rows.size() != rows.size():
		return "the tool draws %d rows" % made.rows.size()
	for y in rows.size():
		if made.rows[y] != rows[y]:
			return "row %d differs from data/ (the generator changed: bump Mapgen.VERSION and keep the old rules for the grown map)" % y
	var a := JSON.stringify(Mapgen._whole(made.meta))
	var b := JSON.stringify(Mapgen._whole(_src().meta))
	return "" if a == b else "the layout differs from data/"


func the_new_villages_are_peopled_and_kept() -> String:
	var w := _grown_world(21)
	var kinds := {}
	var folk := {}
	for p in _new_places():
		var pid := String(p.id)
		var who := Places.members(w, pid)
		var area := Places.area(w, pid)
		if who.size() < 2 or who.size() > 4:
			return "%s should have two to four people (has %d)" % [pid, who.size()]
		for e in who:
			folk[String(e.people)] = true
			if e.bed == null or w.dwelling_at(e.bed) == null:
				return "%s of %s has no bed in a hut" % [e.name, pid]
		var have := {}
		for s in w.structures:
			if area.has_point(Vector2i(s.pos[0], s.pos[1])):
				have[String(s.type)] = int(have.get(String(s.type), 0)) + 1
		if int(have.get("hut", 0)) < 2 or int(have.get("campfire", 0)) != 1:
			return "%s should have huts and a fire (%s)" % [pid, have]
		var food := 0
		for st in Places.stores(w, defs, area):
			for it in ["dried_berries", "dried_mushrooms", "roots"]:
				food += Inventory.count(st.storage, it)
		if food < 20 * who.size():
			return "%s's stores hold %d food for %d" % [pid, food, who.size()]
		var sig := PackedStringArray()
		for k in ["forge", "loom", "archery_butts", "training_yard", "market_stall", "shrine", "field", "pen", "well"]:
			if have.has(k):
				sig.append(k)
		kinds[",".join(sig)] = true
		var keeps: bool = not _src().meta.livestock.filter(func(l): return String(l.place) == pid).is_empty()
		if have.has("pen") and Livestock.owned(w, pid).is_empty() and keeps:
			return "%s has a pen and the map's animals, but none came" % pid
	if kinds.size() < 5:
		return "the new villages should be of different kinds (%d sets of buildings: %s)" % [kinds.size(), kinds.keys()]
	if folk.size() < 2:
		return "the new villages should not all be one people (%s)" % [folk.keys()]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "a fresh world on the grown map: %s" % p


func a_made_map_is_its_seeds_own() -> String:
	Mapgen._made = {}
	var a: Dictionary = Mapgen.make(defs, 5)
	Mapgen._made = {}
	var b: Dictionary = Mapgen.make(defs, 5)
	Mapgen._made = {}
	var c: Dictionary = Mapgen.make(defs, 6)
	if a.rows != b.rows or JSON.stringify(a.meta) != JSON.stringify(b.meta):
		return "seed 5 made two different maps"
	if a.rows == c.rows:
		return "seeds 5 and 6 made the same land"
	if String(a.meta.id) != "made1_5":
		return "the made map's id should name its seed (%s)" % a.meta.id
	print("  made in %s" % [a.timing])
	return ""


## Everything a map must be (what data/maps' validation checks, and that it can all be walked to).
func _whole_land(src: Dictionary) -> String:
	var meta: Dictionary = src.meta
	var rows: PackedStringArray = src.rows
	var w := World.new()
	w.attach(defs, String(meta.id), src)
	var m = w.map
	if m.width != int(meta.size[0]) or rows.size() != int(meta.size[1]):
		return "its size"
	var ids := {}
	for p in meta.places:
		ids[String(p.id)] = true
	if not ids.has("homestead") or not ids.has("hermitage") or meta.places.size() != 12:
		return "it should have the first village (\"homestead\"), the hermitage and ten villages (%s)" % [ids.keys()]
	if not m.place_at(m.spawn).get("id", "") == "homestead" or not m.walkable(m.spawn):
		return "the spawn should be in the first village, on open ground"
	var grid: AStarGrid2D = Pathing.grid(m)
	var reach := func(p: Vector2i) -> bool: return p == m.spawn or not Pathing.find(m, m.spawn, p).is_empty()
	for s in meta.structures:
		var fp: Array = defs.get_def("structures", String(s.type)).footprint
		for dy in int(fp[1]):
			for dx in int(fp[0]):
				var q := Vector2i(int(s.pos[0]) + dx, int(s.pos[1]) + dy)
				var walled := String(s.type) in ["palisade", "palisade_ns"] and m.terrain_at(q) == "reeds"   # (0.94: a guards' ring walls its water edge as reeds, Mapgen._ring; met first on seed 4242 when 0.97 made the first place a village)
				if not m.walkable(q) or (m.has_tag(q, "water") and not walled):
					return "a %s at %s stands on %s" % [s.type, s.pos, m.terrain_at(q)]
		var by := Vector2i(int(s.pos[0]) - 1, int(s.pos[1]) + 1)
		if not m.walkable(by):
			by = Vector2i(int(s.pos[0]) + int(fp[0]), int(s.pos[1]))
		if m.walkable(by) and not reach.call(by):
			return "the %s at %s can't be walked to" % [s.type, s.pos]
	for p in meta.people:
		var at := Vector2i(int(p.pos[0]), int(p.pos[1]))
		if not m.walkable(at) or not reach.call(at):
			return "%s can't be walked to" % p.id
		var hut = null
		for s in meta.structures:
			var fp: Array = defs.get_def("structures", String(s.type)).footprint
			if Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1])).has_point(Vector2i(int(p.bed[0]), int(p.bed[1]))):
				hut = s
		if hut == null or int(defs.get_def("structures", String(hut.type)).get("capacity", 0)) <= 0:
			return "%s's bed isn't in a dwelling" % p.id
	for g in meta.gates:
		var gp := Vector2i(int(g.pos[0]), int(g.pos[1]))
		if not (gp.x == m.width - 1 or gp.y == m.height - 1) or m.terrain_at(gp) != "path" or not reach.call(gp):
			return "the %s gate should be a road at the edge, walked to" % g.id
	var ores := 0
	for y in m.height:
		for x in m.width:
			if m.terrain_at(Vector2i(x, y)) == "ore_outcrop" and not grid.is_point_solid(Vector2i(x, y)):
				ores += 1
	if ores < 60:
		return "only %d ore tiles" % ores
	var hermit = meta.people.filter(func(p): return meta.bonds.any(func(b): return String(b.type) == "home" and String(b.a) == String(p.id) and String(b.b) == "hermitage"))
	if hermit.size() != 1 or hermit[0].get("spells", []).size() < 6:
		return "the hermitage should have its hermit, who knows the spells"
	var employers: Array = meta.people.filter(func(p): return p.has("offers_work"))
	if not employers.is_empty():   # 0.97: no village offers work just for the first village (anyone settled gives work: Requests.work_offer)
		return "%s offers work of their own" % employers[0].name
	if not ids.has(String(meta.get("passers_by", {}).get("place", ""))):
		return "passers-by should come through a village"
	var ruins: Array = meta.structures.filter(func(s): return defs.get_def("structures", String(s.type)).has("finds"))
	if ruins.size() < 8:
		return "only %d ruins" % ruins.size()
	return ""


func a_made_map_is_a_whole_land() -> String:
	for sd in [5, 11, 4242]:
		Mapgen._made = {}
		var msg := _whole_land(Mapgen.make(defs, sd))
		if msg != "":
			return "seed %d: %s" % [sd, msg]
	return ""


func _text(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _where_differ(a: String, b: String) -> String:
	for i in mini(a.length(), b.length()):
		if a[i] != b[i]:
			return " (at %d: ...%s... against ...%s...)" % [i, a.substr(maxi(0, i - 80), 160), b.substr(maxi(0, i - 80), 160)]
	return " (lengths %d, %d)" % [a.length(), b.length()]


func a_made_world_founds_saves_and_goes_on() -> String:
	Mapgen._made = {}
	var w := World.new()
	w.found(defs, 33, "2026-11-26T00:00:00Z", true, {"map": "made"})
	# 0.97: begun as the new-world flow begins one (main: Atlas.begin_world), so the villages' kinds
	# are kept in the save (`made_kinds` is not saved; without the atlas a reload reads a woods
	# village's ways from its folk, and its lanes come out earth, not forest: seed 33's Hollywell)
	load("res://sim/systems/atlas.gd").begin_world(w, defs, "0,1")
	w.checks = true
	if w.map_made.is_empty() or w.map.width != 768 or w.map_id != "made1_33":
		return "the world should be on its own map (%s)" % w.map_id
	if w.map.place_at(w.pc_entity().pos).get("id", "") != "homestead":
		return "the player should begin at the homestead"
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return "founded: %s" % p
	Sim.run(w, defs, Clock.HOUR)
	var dir := ProjectSettings.globalize_path("user://check_map056_tmp")
	var st := Store.new(dir)
	st.wipe()
	st.save(w, defs, "t")
	Mapgen._made = {}   # (the load must not lean on the map made in this process)
	var r := st.load_world(defs)
	st.wipe()
	if r.world == null:
		return "the made world didn't load: %s" % r.fatal
	var w2: World = r.world
	if w2.map_id != w.map_id or w2.map.cells != w.map.cells or JSON.stringify(w2.map_meta()) != JSON.stringify(Mapgen._whole(w.map_meta())):
		return "the map came back different"
	w2.save_seq = w.save_seq
	if _text(w2) != _text(w):
		return "a reload doesn't save the same world" + _where_differ(_text(w), _text(w2))
	w2.checks = true
	Sim.run(w2, defs, 2 * Clock.HOUR)
	Sim.run(w, defs, 2 * Clock.HOUR)
	if _text(w2) != _text(w):
		return "a reloaded made world doesn't go on as the world never saved" + _where_differ(_text(w), _text(w2))
	p = Invariants.check(w2, defs)
	return "" if p.is_empty() else "after two hours: %s" % p


func a_made_map_save_refuses_damage() -> String:
	Mapgen._made = {}
	var w := World.new()
	w.found(defs, 34, "2026-11-26T00:00:00Z", true, {"map": "made"})
	var d := Codec.to_dict(w, defs, "t")
	var bad: Dictionary = JSON.parse_string(Codec.to_json(d))
	bad.map.made.terrain = "z1:12:AAAA"
	var r := Codec.from_dict(bad, defs)
	if r.world != null or not String(r.error).contains("map"):
		return "a damaged map should be refused, not loaded (%s)" % r.error
	var ok: Dictionary = JSON.parse_string(Codec.to_json(d))
	r = Codec.from_dict(ok, defs)
	return "" if r.world != null else "the undamaged one should load: %s" % r.error


func land_squares_are_keyed_for_any_width() -> String:
	var w := _grown_world(3, false)
	var c := Land.cell_size(defs)
	var seen := {}
	for p in [Vector2i(0, 0), Vector2i(383, 0), Vector2i(384, 0), Vector2i(767, 0), Vector2i(0, 16), Vector2i(700, 600), Vector2i(50, 130)]:
		var k := Land.cell_of(w, defs, p)
		if seen.has(k) and seen[k] != Vector2i(p.x / c, p.y / c):
			return "%s and %s share square %d" % [seen[k], p, k]
		seen[k] = Vector2i(p.x / c, p.y / c)
		var mid := Land.cell_centre(w, defs, k)
		if mid != Vector2i(p.x / c * c + c / 2, p.y / c * c + c / 2):
			return "square %d's middle is %s, for %s" % [k, mid, p]
	# a square's ground is counted where it is
	var k := Land.cell_of(w, defs, Vector2i(600, 500))
	var n := 0
	for y in range(496, 512):
		for x in range(592, 608):
			if w.map.spot_mask_in("forest", Rect2i(592, 496, 16, 16))[y * w.map.width + x] != 0:
				n += 1
	return "" if Land._count(w, defs, "forest", k, {}) == n else "the square at (600, 500) counts %d forest ground, the map %d" % [Land._count(w, defs, "forest", k, {}), n]


func older_land_keys_migrate() -> String:
	# A v14 world's book: square 171 on the 384-wide map (24 a row) is row 7, column 3.
	var d := {"format_version": 14, "homestead": 5.0, "entities": [{"id": 5.0, "ai": {"land": {"catch_fish": {"171": [3085, 1722], "0": [5, 7]}}}}]}
	var err := Migrate.run(d)
	if err != "":
		return err
	var book: Dictionary = d.entities[0].ai.land.catch_fish
	var want := str(7 * Land.STRIDE + 3)
	if not book.has(want) or not book.has("0") or book.size() != 2 or book[want] != [3085, 1722]:
		return "the keys should be row x %d + column (%s)" % [Land.STRIDE, book.keys()]
	var w := World.new()
	w.found(defs, 3, "2026-11-26T00:00:00Z", false)
	var k := Land.cell_of(w, defs, Vector2i(3 * 16 + 5, 7 * 16 + 9))
	return "" if str(k) == want else "the tile at (53, 121) is square %d now, the migrated key %s" % [k, want]


func feral_herds_scale_with_the_land() -> String:
	var w := _grown_world(9)
	var small := World.new()
	small.found(defs, 9, "2026-11-26T00:00:00Z", false)
	for kind in Feral.kinds(defs):
		if Feral.herds_for(small, Feral.block(defs, kind)) != int(Feral.block(defs, kind).herds):
			return "%s: the 384 x 320 should hold the data's herds" % kind
	var all := Feral.herds(w)
	for kind in Feral.kinds(defs):
		var fb := Feral.block(defs, kind)
		var want := Feral.herds_for(w, fb)
		if want != int(fb.herds) * 4:
			return "%s: the grown map should hold four times the herds (%d, not %d)" % [kind, want, int(fb.herds) * 4]
		var have: int = all.get(kind, {}).size()
		if have < want - 2:
			return "%s: %d herds placed of %d" % [kind, have, want]
	return ""


## A world saved before 0.56 (the v14 fixture, on the 384 x 320 map) gains the eight villages on
## load, once: their places, people, buildings, stores and animals; saved and loaded again,
## nothing is placed twice.
func older_worlds_gain_the_villages_once() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v14_peoples.json"), defs)
	if r.world == null:
		return r.error
	if r.world.map_id != "grown_region":
		return "a world saved before 0.56 should move to the grown map (is on %s)" % r.world.map_id
	return _gained_once(r.world, "the v14 fixture")


func _gained_once(w: World, what: String) -> String:
	var news := _new_places()
	for p in news:
		var pid := String(p.id)
		if not w.place_ids.has(pid):
			return "%s should have gained %s" % [what, pid]
		var want: int = _src().meta.bonds.filter(func(b): return String(b.type) == "home" and String(b.b) == pid).size()
		if Places.members(w, pid).size() != want:
			return "%s: %s should have its %d people (has %d)" % [what, pid, want, Places.members(w, pid).size()]
		var pens: Array = _src().meta.structures.filter(func(s): return String(s.type) == "pen" and Rect2i(p.area[0], p.area[1], p.area[2], p.area[3]).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))))
		var stock: Array = _src().meta.livestock.filter(func(l): return String(l.place) == pid)
		var animals := 0
		for l in stock:
			animals += int(l.qty)
		if not pens.is_empty() and Livestock.owned(w, pid).size() != animals:
			return "%s: %s should keep its %d animals (has %d)" % [what, pid, animals, Livestock.owned(w, pid).size()]
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return "%s after gaining them: %s" % [what, p]
	var counts := [w.entities.size(), w.structures.size(), w.bonds.size(), JSON.stringify(w.ledger)]
	var dir := ProjectSettings.globalize_path("user://check_map056_old")
	var st := Store.new(dir)
	st.wipe()
	st.save(w, defs, "t")
	var r2 := st.load_world(defs)
	st.wipe()
	if r2.world == null:
		return r2.fatal
	var again := [r2.world.entities.size(), r2.world.structures.size(), r2.world.bonds.size(), JSON.stringify(r2.world.ledger)]
	if again != counts:
		return "%s: a second load placed something again (%s -> %s)" % [what, counts, again]
	w.checks = true
	Sim.run(w, defs, Clock.HOUR)
	p = Invariants.check(w, defs)
	return "" if p.is_empty() else "%s an hour on: %s" % [what, p]


## The player's world (day 130, 0.55.0): every entity, structure, plan, bond and opinion it had, where
## it was; its old places unchanged; and the eight villages gained once.
func playtest_world_keeps_everything() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no world given: --playtest)")
		return ""
	var raw = JSON.parse_string(FileAccess.get_file_as_string(playtest))
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	for e in raw.entities:
		var got = w.entities.get(int(e.id))
		if got == null:
			return "entity %d (%s) is gone" % [int(e.id), e.name]
		if e.get("pos") != null and got.pos != Vector2i(int(e.pos[0]), int(e.pos[1])):
			return "%s moved from %s to %s" % [e.name, e.pos, got.pos]
		if String(e.name) != got.name or String(e.kind) != got.kind:
			return "entity %d changed" % int(e.id)
	var have := {}
	for s in w.structures:
		have[int(s.id)] = s
	for s in raw.structures:
		var got = have.get(int(s.id))
		if got == null or int(got.pos[0]) != int(s.pos[0]) or int(got.pos[1]) != int(s.pos[1]) or String(got.type) != String(s.type):
			return "structure %d (%s at %s) is gone or moved" % [int(s.id), s.type, s.pos]
	for k in raw.place_ids:
		if int(w.place_ids.get(k, -1)) != int(raw.place_ids[k]):
			return "place %s's entity changed" % k
	if w.bonds.size() < raw.bonds.size() or w.opinions.size() < raw.opinions.size():
		return "bonds or opinions were lost"
	var bond_ids := {}
	for x in w.bonds:
		bond_ids[int(x.id)] = [int(x.a), int(x.b)]
	for b in raw.bonds:
		if bond_ids.get(int(b.id), []) != [int(b.a), int(b.b)]:
			return "bond %d is gone" % int(b.id)
	var pc_was: Vector2i = Vector2i.ZERO
	var alive_were := 0
	for e in raw.entities:
		if int(e.id) == int(raw.pc):
			pc_was = Vector2i(int(e.pos[0]), int(e.pos[1]))
		if String(e.kind) == "person" and e.alive:
			alive_were += 1
	if w.map_id != "grown_region" or w.map.width != 768 or w.pc_entity().pos != pc_was:
		return "the player should wake where they stood, on the bigger map"
	print("  %d entities kept, %d alive now (%d were), %d places" % [raw.entities.size(), w.living_people().size(), alive_were, w.place_ids.size()])
	return _gained_once(w, "The player's world")
