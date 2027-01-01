extends RefCounted
## 0.49 (the phone's save hitch: an autosave froze the frame 38 to 53 ms whenever time stopped,
## the snapshot taken on the main thread in one go): the autosave's snapshot, the very dict
## `Codec.to_dict(w, defs, version, true)` makes, taken a slice at a time across the frames
## while time stands still (Store.save_async with `sliced`, Store.poll). The world is the one
## instant the save was asked for: it is rounded (World.quantize, in its parts) and copied while
## nothing changes it, and the screen finishes the snapshot whole before anything may
## (main.gd `_hold_world`: a command, a step, time running). As a guard, each slice compares the
## world's marks (`_marks`: the clock, ids, the event log, the ledger, the roster, the player)
## with those it began with; if they differ something changed it under the snapshot, and the
## rest is not taken in slices: the snapshot is made afresh, whole, there and then (a later
## instant, but one instant). A torn save can't come of it either way.

const Codec := preload("res://sim/save/codec.gd")
const Migrate := preload("res://sim/save/migrate.gd")
const Entity := preload("res://sim/state/entity.gd")
const Lazy := preload("res://sim/core/lazy.gd")

var w
var defs
var version := ""
var stage := 0
var i := 0
var ids: Array = []
var keys: Array = []
var ents: Array = []
var structures: Array = []
var bonds: Array = []
var opinions = null
var far = null
var depleted = null
var paths = null
var out = null
var marks: Array = []
var taken_whole := false   # the guard found the world changed and made it afresh


func _init(p_w, p_defs, p_version: String) -> void:
	w = p_w
	defs = p_defs
	version = p_version
	ids = w.entity_ids().duplicate()
	marks = _marks()


## Takes the snapshot on for `budget_usec` (-1: to the end). True when it is done (`out`).
func step(budget_usec := -1) -> bool:
	if out != null:
		return true
	var t0 := Time.get_ticks_usec()
	if _marks() != marks:
		taken_whole = true
		out = Codec.to_dict(w, defs, version, true)
		return true
	while out == null:
		match stage:
			0:   # World.quantize, entity by entity
				if i < ids.size():
					var e = w.entities.get(ids[i])
					if e != null:
						w.quantize_entity(e)
					i += 1
				else:
					w.quantize_things()
					Lazy.l("res://sim/systems/priorities.gd").forget(w)   # 0.99: as Codec.to_dict (Priorities.forget)
					stage = 1
					i = -1
			1:   # ...and the opinions
				if i < 0:
					keys = w.opinions.keys()
					i = 0
				else:
					var n := mini(i + 200, keys.size())
					while i < n:
						var k = keys[i]
						w.opinions[k] = w.q(w.opinions[k])
						i += 1
					if i >= keys.size():
						stage = 2
						i = 0
			2:   # the entities' saved form
				if i < ids.size():
					ents.append(w.entities[ids[i]].to_dict())
					i += 1
				else:
					stage = 3
					i = 0
			3:   # the structures'
				if i < w.structures.size():
					structures.append(Codec._in_order(w.structures[i]))
					i += 1
				else:
					stage = 4
					i = 0
			4:   # the bonds', one by one (the save's worker sorts them: Store._work)
				if i < w.bonds.size():
					bonds.append(w.bonds[i].duplicate(true))
					i += 1
				else:
					stage = 5
			5:   # the opinions' table: one copy
				opinions = w.opinions.duplicate()
				stage = 6
			6:   # the wider world's
				far = w.far.duplicate(true)
				stage = 7
			7:   # what's picked clean
				depleted = Codec._depleted_list(w)
				stage = 8
			8:   # 0.53: the paths and footfall (systems/paths.gd)
				paths = Lazy.l("res://sim/systems/paths.gd").save_form(w)
				stage = 9
			_:
				out = _rest()
		if budget_usec >= 0 and out == null and Time.get_ticks_usec() - t0 >= budget_usec:
			return false
	return true


## The rest at once, in to_dict's order, with the parts taken in slices. The bonds are left for
## the save's worker to sort (Store._work, as it lists the opinions): that sort was most of a
## slice on its own.
func _rest() -> Dictionary:
	var d := {
		"format": Codec.FORMAT,
		"format_version": Migrate.LATEST,
		"game_version": version,
		"keep088": 1,   # (as Codec.to_dict: a save from a build with the 0.88 keeping times)
		"snare091": 1,   # (as Codec.to_dict: a save from a build with snares)
		"grass093": 1,   # (as Codec.to_dict: a save from a build that grassed the empty villages)
		"temple094": 1,   # (as Codec.to_dict: a save from a build with 3x3 temples)
		"cairn095": 1,   # (as Codec.to_dict: a save from a build whose hidden caches stand as cairns)
		"oak095": 1,   # (as Codec.to_dict: every map has someone who knows Oaksinging)
		"skills160": 1,   # (as Codec.to_dict: everyone has the gathering skills)
		"mark096": 1,   # (as Codec.to_dict: every burial ground carries its marker)
		"sapling110": 1,   # (as Codec.to_dict: forest floor under the young trees sung onto forest)
		"dyed160": 1,   # (as Codec.to_dict: clothes are dyed, cloth isn't)
		"hide160": 1,   # (as Codec.to_dict: a cow gives three hides)
		"save_seq": w.save_seq,
		"saved_at_utc": Codec.utc_now(),
		"data_fingerprint": defs.fingerprint,
		"founded_utc": w.founded_utc,
		"seed": str(w.world_seed),
		"rng_state": str(w.rng.state),
		"clock": {"game_seconds": w.time},
		"next_id": w.next_id,
		"pc": w.pc,
		"homestead": w.homestead,
		"map": Codec.map_form(w),
		"structures": structures,
		"weather": w.weather.duplicate(),
		"plans": w.plans.duplicate(true),
		"place_ids": w.place_ids.duplicate(),
		"people_placed": w.people_placed,
		"ledger": w.ledger.duplicate(),
		"passer": w.passer.duplicate(),
		"lineage": w.lineage.duplicate(true),
		"pending": w.pending.duplicate(true),
		"far": far,
		"depleted": depleted,
		"entities": ents,
		"opinions": opinions,
		"bonds": bonds,
		"events": w.events.duplicate(false),
		"homestead_history": w.homestead_history.duplicate(false),
		"obituaries": Codec._obituaries(w, true),
	}
	if paths != null and not paths.is_empty():
		d["paths"] = paths
	Codec.place_form(w, d)
	return d


## What would show that something changed the world: cheap to read, and nothing rounding
## changes (so they are taken as the snapshot begins).
func _marks() -> Array:
	var pc = w.entities.get(w.pc)
	return [w.time, w.next_id, w.save_seq, w.events.size(), w.homestead_history.size(), w.structures.size(), w.plans.size(),
			w.bonds.size(), w.bonds_rev, w.entities.size(), w.opinions.size(), Entity.roster_rev, Entity.keep_rev, Entity.hostile_rev,
			w.ledger.hash(), w.rng.state, pc.pos if pc != null else null, pc.action.hash() if pc != null and pc.action != null else 0,
			pc.ai.hash() if pc != null else 0, w.weather.get("day", -1), w.weather.get("sky", ""), w.paths_rev, w.footfall.size(), w.trodden.size()]
