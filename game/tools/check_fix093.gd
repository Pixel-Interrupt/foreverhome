extends SceneTree
## 0.93, the designer's playtest notes of 2026-12-18 (small fixes): 1. a pen on the land map is its
## hurdles, not a solid block; 2. a saved input grows unlikely round after round, so the last piece
## goes within a couple of rounds (everyone's rule); 3. a band sent somewhere shows a flag of its
## errand's colour where it's headed, gone when it ends; 4. mastering a craft is never a way of
## fighting (that is the fighter's road; an aim held so moves onto it); 5. a new character sees
## their own explored map, the one before's kept aside (and the designer's world, `--pull <dir>`,
## put right once); 6. a stone axe is a weapon (d8, two hands); 7. salting takes any number, six
## a round and the last smaller, and villagers salt a short last round of what would spoil.
## tests/test_fix093.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
## `-- --only <name> ...` runs just those.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Work := preload("res://sim/systems/work.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Leanings := preload("res://sim/systems/leanings.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Preserve := preload("res://sim/systems/preserve.gd")
const Places := preload("res://sim/systems/places.gd")
const Store := preload("res://sim/save/store.gd")
const Minimap := preload("res://view/minimap.gd")

const UTC := "2026-12-18T00:00:00Z"

var defs: Defs
var pull := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var only := []
	var i := 0
	while i < args.size():
		if args[i] == "--pull" and i + 1 < args.size():
			pull = args[i + 1]
			i += 2
			continue
		if args[i] == "--only":
			i += 1
			continue
		only.append(args[i])
		i += 1
	var failed := 0
	for name in ["pens_are_outlined", "a_saved_input_runs_out", "bands_flag_their_destination", "master_a_craft_is_not_fighting",
			"a_new_character_sees_their_own_map", "the_designers_world_is_put_right", "a_stone_axe_is_a_weapon", "salt_any_number"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = await call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _clear(w, e) -> void:
	for st in e.inventory:
		w.ledger_change(String(st.item), -int(st.qty))
	e.inventory = []


func _give(w, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	w.checks = true
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	w.time += 10 * Clock.HOUR
	return w


# --- 1. pens ---------------------------------------------------------------------------------

func pens_are_outlined() -> String:
	var w := _world()
	var pen = null
	for s in w.structures:
		if String(s.type) == "pen":
			pen = s
			break
	if pen == null:
		return "no pen on the map to look at"
	var mm = Minimap.new()
	root.add_child(mm)
	mm.build(w, defs)
	mm.visible = true
	mm.refresh_fog()
	var ww: int = w.map.width
	var mid := Vector2i(int(pen.pos[0]) + 1, int(pen.pos[1]) + 1)
	var edge := Vector2i(int(pen.pos[0]), int(pen.pos[1]))
	var mi: int = (mid.y * ww + mid.x) * 3
	var ei: int = (edge.y * ww + edge.x) * 3
	var p: PackedByteArray = mm.painted
	var base: PackedByteArray = mm._base
	var out := ""
	if p.is_empty():
		out = "nothing painted"
	elif Color8(p[ei], p[ei + 1], p[ei + 2]) != Color8(Minimap.PEN.r8, Minimap.PEN.g8, Minimap.PEN.b8):
		out = "the pen's edge isn't drawn as hurdles"
	elif p[mi] != base[mi] or p[mi + 1] != base[mi + 1] or p[mi + 2] != base[mi + 2]:
		out = "the pen's middle is filled in (a solid block)"
	elif int(mm.built_drawn.pens) < 1:
		out = "no pen counted: %s" % str(mm.built_drawn)
	mm.queue_free()
	return out


# --- 2. materials saved -----------------------------------------------------------------------

func a_saved_input_runs_out() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills["crafting"] = 100.0   # the saving's chance at its height
	var d: Dictionary = defs.get_def("processes", "sew_leather_belt")
	var trials := 300
	var most := 0
	var total := 0
	for t in trials:
		pc.ai.erase("saved_run")
		var stacks := []
		Inventory.add(stacks, "leather", 1)
		var rounds := 0
		while Inventory.count(stacks, "leather") > 0 and rounds < 100:
			Quality.spend_inputs(w, defs, pc, d, stacks)
			rounds += 1
		total += rounds
		most = maxi(most, rounds)
	var mean := float(total) / trials
	print("  (the last leather at crafting 100: %.2f rounds on average, at most %d)" % [mean, most])
	if mean > 2.0:
		return "the last piece lasts %.2f rounds on average" % mean
	if most > 6:
		return "the last piece lasted %d rounds once" % most
	# a round that saves nothing ends the run, and saving another input doesn't carry it
	pc.ai["saved_run"] = ["leather", 3]
	if Quality.streak_mult(pc, "leather") >= 0.05 or Quality.streak_mult(pc, "poles") != 1.0:
		return "the run's multiplier is wrong"
	return ""


# --- 3. band flags ----------------------------------------------------------------------------

func bands_flag_their_destination() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var ts: Array = Trip.targets(w, defs, pc, "raid")
	if ts.is_empty():
		return "no village to raid"
	var why = Commands.apply(w, defs, {"type": "trip_set", "k": "raid", "to": String(ts[0].to)})
	if String(why) != "":
		return "trip_set refused: " + String(why)
	var fl: Array = Trip.flags(w)
	# 1.6 (village_whereabouts): it stands where the player knows the village to be: on it once seen, about there till then
	var Where = load("res://sim/systems/whereabouts.gd")
	var real := Vector2i(int(ts[0].x), int(ts[0].y))
	var want: Vector2i = Where.spot(w, defs, String(ts[0].to), real)
	if fl.size() != 1 or Vector2i(int(fl[0].x), int(fl[0].y)) != want or String(fl[0].k) != "raid":
		return "no flag at the target (%s, known as %s): %s" % [real, want, str(fl)]
	if Where.seen(w, defs, String(ts[0].to)) != (want == real):
		return "seen %s, and the flag %s on it" % [Where.seen(w, defs, String(ts[0].to)), "is" if want == real else "isn't"]
	var mm = Minimap.new()
	root.add_child(mm)
	mm.build(w, defs)
	mm.visible = true
	mm.refresh_fog()
	var shown: int = mm.band_flags().size()
	mm.queue_free()
	if shown != 1:
		return "the land map holds %d band flags" % shown
	var FlagMarks = load("res://view/flag_marks.gd")
	if FlagMarks.band_colour("raid") == FlagMarks.CLOTH or FlagMarks.band_colour("raid") == FlagMarks.band_colour("explore"):
		return "a band's flag looks like another's or the player's own"
	Commands.apply(w, defs, {"type": "trip_cancel"})
	if not Trip.flags(w).is_empty():
		return "the flag outlived the band"
	return ""


# --- 4. purpose -------------------------------------------------------------------------------

func master_a_craft_is_not_fighting() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills["melee"] = 30.0
	for sk in pc.skills.keys():
		if sk != "melee":
			pc.skills[sk] = minf(float(pc.skills[sk]), 5.0)
	if Purpose.best_skill(pc) == "melee":
		return "melee is still a craft to master"
	var why := Purpose.take_up(w, defs, pc, "master_craft", "melee")
	if why == "" and String(Purpose.goal_of(pc).get("skill", "")) == "melee":
		return "the player set out to master melee"
	# a villager holding master melee from before moves onto the fighter's road
	var v = null
	for e in w.living_people():
		if e.id != w.pc:
			v = e
			break
	v.ai["aim"] = {"id": "master_craft", "skill": "melee"}
	Purpose.merge_fighting(w, defs, v)
	if String(Purpose.goal_of(v).id) != "warrior" or String(Purpose.goal_of(v).skill) != "melee":
		return "master melee wasn't merged into the fighter's road: %s" % str(Purpose.goal_of(v))
	v.skills["melee"] = 70.0
	var picked := Leanings.aim_skill(w, defs, v, 50.0)
	if picked in Purpose.NOT_CRAFTS:
		return "a villager drew %s as a craft to master" % picked
	return ""


# --- 5. a new character's eyes ----------------------------------------------------------------

func a_new_character_sees_their_own_map() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var far := Vector2i(w.map.width - 20, w.map.height - 20)
	Explore.reveal(w, defs, far, 30)
	if not Explore.seen(w, defs, far):
		return "the far corner wasn't revealed"
	var before := Explore.share(w, defs)
	var old_id: int = pc.id
	var e = Newcomer.arrive(w, defs, "brackenford")
	if e == null or w.pc != e.id:
		return "no new character"
	if Explore.seen(w, defs, far):
		return "the new character sees the far corner the one before walked to"
	var after := Explore.share(w, defs)
	if after >= before:
		return "explored share didn't fall (%.3f -> %.3f)" % [before, after]
	if e.pos != null and not Explore.seen(w, defs, Vector2i(e.pos)):
		return "the new character doesn't see where they stand"
	var home = w.entities[w.homestead]
	if not home.ai.get("seen_of", {}).has(str(old_id)):
		return "the old character's map wasn't kept aside"
	if Explore.retrofit_eyes(w, defs):
		return "a 0.93 world was put right again on load"
	return ""


func the_designers_world_is_put_right() -> String:
	if pull == "":
		print("  (no --pull dir: skipped)")
		return ""
	var tmp := "user://fix093_pull"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(tmp).path_join("maps"))
	for f in ["world.json", "atlas.json"]:
		DirAccess.copy_absolute(pull.path_join(f), ProjectSettings.globalize_path(tmp).path_join(f))
	var md := DirAccess.open(pull.path_join("maps"))
	if md != null:
		for f in md.get_files():
			DirAccess.copy_absolute(pull.path_join("maps").path_join(f), ProjectSettings.globalize_path(tmp).path_join("maps").path_join(f))
	var store := Store.new(tmp)
	var r: Dictionary = store.load_world(defs)
	var w = r.get("world")
	if w == null:
		return "the world didn't load: " + String(r.get("fatal", ""))
	var pc = w.pc_entity()
	var before := Explore.share(w, defs)
	# a far cell the one before (Yara) saw and the newcomer never stood near
	var far := Vector2i(-1, -1)
	var b := Explore.grid(w, defs)
	for y in range(0, w.map.height, 4):
		for x in range(0, w.map.width, 4):
			var q := Vector2i(x, y)
			if Explore.seen_in(b, w.map, q) and (pc.pos == null or Vector2(q).distance_to(Vector2(pc.pos)) > 120):
				far = q
				break
		if far.x >= 0:
			break
	print("  (%s sees %.1f%% of %s before; a far cell seen: %s)" % [pc.name, before * 100.0, w.cell, str(far)])
	if not Explore.retrofit_eyes(w, defs):
		return "the world wasn't put right"
	var after := Explore.share(w, defs)
	print("  (after: %.1f%%; other lands kept aside: %s)" % [after * 100.0, str(w.atlas.get("line", {}).get("seen_of", {}).keys())])
	if far.x >= 0 and Explore.seen(w, defs, far):
		return "the far cell the one before saw is still seen"
	if after >= before:
		return "nothing was taken off the map (%.3f -> %.3f)" % [before, after]
	if not w.atlas.get("line", {}).get("seen", {}).is_empty():
		return "the other lands' maps of the one before are still the line's"
	if Explore.retrofit_eyes(w, defs):
		return "put right twice"
	return ""


# --- 6. the stone axe -------------------------------------------------------------------------

func a_stone_axe_is_a_weapon() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_clear(w, pc)
	_give(w, pc, "stone_axe", 1)
	var h := Arms.hand(defs, pc, "melee")
	if String(h.get("item", "")) != "stone_axe":
		return "the stone axe isn't taken up as a weapon: %s" % str(h)
	var why = Commands.apply(w, defs, {"type": "wield", "item": "stone_axe", "q": 0})
	if String(why) != "":
		return "can't wield it: " + String(why)
	var sw: Dictionary = defs.get_def("items", "stone_axe").weapon
	var iw: Dictionary = defs.get_def("items", "axe").weapon
	if String(sw.damage) == String(iw.damage) or "cleave" in sw.get("traits", []):
		return "the stone axe hits as an iron axe does"
	return ""


# --- 7. salting -------------------------------------------------------------------------------

## 0.95 (playtest: "don't allow the creation of 1 salted meat, force the maximum stack each time"):
## salting is `full_batch` now: eight meat salt six and leave two; two alone are refused; a villager
## with three near turning doesn't salt them (was: any number, the last round short).
func salt_any_number() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_clear(w, pc)
	_give(w, pc, "raw_meat", 8)
	_give(w, pc, "salt", 3)
	var d: Dictionary = defs.get_def("processes", "salt_meat")
	if Work.batch_units(w, defs, pc, d) != 6:
		return "a round isn't six"
	var why = Commands.apply(w, defs, {"type": "work", "process": "salt_meat", "repeat": true})
	if String(why) != "":
		return "can't salt 8: " + String(why)
	Sim.run(w, defs, 3 * Clock.HOUR)
	var salted := Inventory.count(pc.inventory, "salted_meat")
	var raw := Inventory.count(pc.inventory, "raw_meat")
	print("  (8 raw meat and 3 salt: %d salted, %d raw left, %d salt left)" % [salted, raw, Inventory.count(pc.inventory, "salt")])
	if raw != 2 or Inventory.count(pc.inventory, "salt") != 2:
		return "salted %d, %d left raw: not one full round" % [salted, raw]
	# 2 alone: refused
	_clear(w, pc)
	_give(w, pc, "raw_meat", 2)
	_give(w, pc, "salt", 1)
	why = Commands.apply(w, defs, {"type": "work", "process": "salt_meat", "repeat": true})
	if String(why) == "":
		return "2 raw meat could be salted"
	# a villager with three near turning doesn't salt them
	var v = null
	for e in w.living_people():
		if e.id != w.pc and Places.home_id(w, e) != "":
			v = e
			break
	if v == null:
		return "no villager"
	_clear(w, v)
	_give(w, v, "raw_meat", 3)
	_give(w, v, "salt", 1)
	for st in v.inventory:
		if String(st.item) == "raw_meat":
			st["spoil"] = float(defs.get_def("items", "raw_meat").spoilage.fresh_for_hours) - 4.0
	var home := Places.home_area(w, v)
	var store = Places.store(w, defs, v, home)
	var j: Dictionary = Preserve.job(w, defs, v, home, store)
	print("  (a villager with 3 raw meat near turning: %s)" % str(j.get("pid", "nothing")))
	if String(j.get("pid", "")) == "salt_meat":
		return "the villager salts a short round: %s" % str(j)
	return ""
