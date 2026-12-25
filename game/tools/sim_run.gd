extends SceneTree
## Headless simulation: founds a world (or loads one), runs it forward and saves it.
##   godot --headless --path game --script res://tools/sim_run.gd -- \
##       --dir /abs/world-dir [--seed 7] [--walk X,Y] [--animal wolf,X,Y] [--learn spell,spell] [--cast spell]
##       [--hours 48] [--advance SECONDS] [--export /abs/file.json]
## M0 only advances the clock; the systems join from M1 on, and this is where
## 100-day invariant runs will be driven from. --animal puts an animal of that kind at X,Y
## before time runs (for fixtures with a fight in them); --learn gives the player character
## those spells and --cast casts one on themselves (fixtures with magic in them, slice 4).
## --grade item,q[,item,q...] puts one of each item at that grade in the player's pack and
## one in the home store (format 13; 0.79: --care, which stamped animals cared for, is gone).
## --folk elf,dwarf settles a newcomer of each of those peoples at the homestead (format 14).
## --made-map founds the world on a map made from its seed (systems/mapgen.gd, format 15).

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Store := preload("res://sim/save/store.gd")
const Export := preload("res://sim/save/export.gd")
const Commands := preload("res://sim/core/commands.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Args := preload("res://tools/args.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Places := preload("res://sim/systems/places.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const Clock := preload("res://sim/core/clock.gd")


func _initialize() -> void:
	var args := Args.parse()
	var version: String = ProjectSettings.get_setting("application/config/version")
	var defs := Defs.new()
	if not defs.load_dir(args.get("data", "res://data")):
		print("\n".join(defs.errors))
		quit(1)
		return
	if not args.has("dir"):
		print("--dir is required")
		quit(2)
		return
	var store := Store.new(args.dir)
	var r := store.load_world(defs)
	if r.fatal != "":
		print(r.fatal)
		quit(1)
		return
	var world: World = r.world
	if world == null:
		world = World.new()
		world.found(defs, int(args.get("seed", "1")), args.get("utc", "2026-01-01T00:00:00Z"), true, {"map": "made"} if args.has("made-map") else {})
	if args.has("animal"):
		var parts: PackedStringArray = args.animal.split(",")
		if parts.size() != 3 or not defs.has("animals", parts[0]):
			print("--animal wants kind,x,y with a kind from data/animals")
			quit(1)
			return
		Animals.spawn_at(world, defs, parts[0], Vector2i(int(parts[1]), int(parts[2])))
	if args.has("learn"):
		for sp in String(args.learn).split(","):
			if not defs.has("spells", sp):
				print("--learn wants spell ids from data/spells, not \"%s\"" % sp)
				quit(1)
				return
			Magic.learn(world, defs, world.pc_entity(), sp)
	if args.has("grade"):
		var parts: PackedStringArray = String(args.grade).split(",")
		var pc = world.pc_entity()
		var home_store = Places.store(world, defs, pc, Places.home_area(world, pc))
		for i in range(0, parts.size() - 1, 2):
			if not Quality.gradable(defs, parts[i]) or int(parts[i + 1]) < 1 or int(parts[i + 1]) > 2:
				print("--grade wants item,q pairs: an item that carries a grade, and 1 or 2")
				quit(1)
				return
			Inventory.add(pc.inventory, parts[i], 1, 0.0, int(parts[i + 1]))
			world.ledger_change(parts[i], 1)
			if home_store != null:
				Inventory.add(home_store.storage, parts[i], 1, 0.0, int(parts[i + 1]))
				world.ledger_change(parts[i], 1)
	if args.has("folk"):   # format 14: one newcomer of each people named settles at the homestead
		for pid in String(args.folk).split(","):
			if not defs.has("peoples", pid):
				print("--folk wants people ids from data/peoples, not \"%s\"" % pid)
				quit(1)
				return
			var cfg: Dictionary = defs.config.newcomers
			Chronicle._new_adult(world, defs, Peoples.name_for(world, defs, pid, cfg.names), world.time - 30 * Clock.year_seconds(defs.config.calendar), "homestead", pid)
	if args.has("cast"):
		var cerr := Commands.apply(world, defs, {"type": "cast", "spell": String(args.cast)})
		if cerr != "":
			print(cerr)
			quit(1)
			return
	if args.has("walk"):
		var xy: PackedStringArray = args.walk.split(",")
		var werr := Commands.apply(world, defs, {"type": "walk_to", "x": int(xy[0]), "y": int(xy[1])})
		if werr != "":
			print(werr)
			quit(1)
			return
	if args.has("advance"):
		var aerr := Commands.apply(world, defs, {"type": "advance", "seconds": int(args.advance)})
		if aerr != "":
			print(aerr)
			quit(1)
			return
	var hours := int(args.get("hours", "0"))
	while hours > 0:
		var step := mini(hours, 24)
		var err := Commands.apply(world, defs, {"type": "wait", "hours": step})
		if err != "":
			print(err)
			quit(1)
			return
		hours -= step
	if store.save(world, defs, version) != OK:
		print("save failed")
		quit(1)
		return
	if args.has("export"):
		var f := FileAccess.open(args.export, FileAccess.WRITE)
		f.store_string(Export.text(world, defs, version))
		f.close()
	print("OK day %d save #%d" % [world.time / 86400 + 1, world.save_seq])
	quit(0)
