extends RefCounted
## Skipping ahead (design 4.11): the years pass with no player, in the day step, and then
## a new character arrives. Everyone, the old player character included, lives in the
## settlement tier meanwhile. Run whole (headless) or in pieces (the screen).

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Succession := preload("res://sim/systems/succession.gd")
const Places := preload("res://sim/systems/places.gd")
const Animals := preload("res://sim/systems/animals.gd")


## Sets the world up for a skip: the old character steps back; everyone is in the day step.
static func begin(world, defs) -> void:
	Lazy.l("res://sim/systems/night.gd").finish(world, defs)   # 0.55: the rest of tonight's work first (the day step takes the days from here)
	Lazy.l("res://sim/systems/orders.gd").settle_all(world, defs)   # 0.79: bands' camps struck, their orders gone
	Lazy.l("res://sim/systems/trip.gd").settle_all(world, defs)   # 0.67: bands out are settled by the numbers, at once
	var old = world.pc_entity()
	Lazy.l("res://sim/systems/tier3.gd").lift_all(world, defs)   # 0.49: far villages' time lived to now, then the day step has everyone
	Lazy.l("res://sim/systems/rafts.gd").land_all(world, defs)   # 0.62: everyone afloat set ashore, the rafts left on the water
	Lazy.l("res://sim/systems/restless.gd").settle_all(world)   # 1.6: a sour night under way is over
	Animals.clear(world)  # whatever was about is long gone by the time the years have passed
	Succession._close_lineage(world)
	var kept: Array = Lazy.l("res://sim/systems/nature.gd").held(old)   # 0.54.2: who they came to be stays with them
	var knew: Dictionary = Lazy.l("res://sim/systems/knowledge.gd").held(old)   # 0.68: what they know how to make and build stays theirs
	old.ai = {}
	Lazy.l("res://sim/systems/knowledge.gd").restore(old, knew)
	Lazy.l("res://sim/systems/nature.gd").step_back(old, kept)
	if old.alive and old.bed == null:
		var bed := Places.free_bed(world, defs, Places.home_area(world, old), old)
		if bed.x >= 0:
			old.bed = bed
	world.skipping = true  # before anyone moves: the invariants allow the player character in the day step
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "person" and e.alive and e.tier == 1:
			if Places.home_id(world, e) == "":
				continue  # a passer-by stays where they are until the skip's done (then forgotten)
			Tiers.demote(world, defs, e)
	world.record("skip_began", [old.id], {}, false)


## Runs the skip for `days` days (a piece of it, or all of it).
static func run(world, defs, days: int, on_day := Callable()) -> void:
	Chronicle.run_days(world, defs, days, on_day)


## The skip is over: a new character arrives into the world the years made.
static func finish(world, defs, years: int, place := ""):
	world.skipping = false
	world.record("skipped", [], {"years": years}, true)
	var e := Newcomer.arrive(world, defs, place)   # 0.70: at the village chosen (none: the line's, as a stranger)
	return e


## Whole skip at once (headless runs).
static func skip_years(world, defs, years: int) -> void:
	begin(world, defs)
	run(world, defs, years * Clock.year_days(defs.config.calendar))
	finish(world, defs, years)
