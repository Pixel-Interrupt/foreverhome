extends RefCounted
## The whole simulated world: the one thing that is saved and exported.
## Every random draw comes from `rng`, which is saved with it, so a world plus a list of
## commands always plays out the same way.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Entity := preload("res://sim/state/entity.gd")
const Map := preload("res://sim/state/map.gd")
const Pathing := preload("res://sim/systems/pathing.gd")   # 0.55: the route grid patched as bridges come and go
const Livestock := preload("res://sim/systems/livestock.gd")   # slice 5: the map's kept animals, placed with the cast
const Peoples := preload("res://sim/systems/peoples.gd")       # the peoples (format 14): the first character and the map's cast are the default people

var world_seed := 0
var rng := RandomNumberGenerator.new()
var time := 0                 # game seconds since the world began (sim/core/clock.gd)
var next_id := 1              # ids are never reused, across every kind of thing
var save_seq := 0             # rises by one on every save; the newest save always wins
var founded_utc := ""
var pc := 0                   # the player character's entity id
var homestead := 0            # the homestead place's entity id
var map_id := ""
var map: Map                  # not saved: rebuilt from the data by attach()
var map_src := {}             # 0.56: {meta, rows}: the data's map (defs.maps[map_id]), or the one made for this world
var cell := ""                # 0.79 (systems/atlas.gd): where this map lies on the cylinder, "c,r"; "" a world of one map (the tools' and checks')
var atlas := {}               # 0.79: the cylinder (the live map's; saved on its own, atlas.json); {} a world of one map
var frozen_at := -1           # 0.79: when this map was frozen (only a frozen map's file has it); -1 live
var made_kinds := {}          # 0.79: each place's village kind as mapgen made it (not saved: the atlas keeps it, Atlas.build)
var map_made := {}            # 0.56: a map made from the seed, by systems/mapgen.gd: its save form, kept whole; {} on the data's map
var structures: Array = []    # {id, type, pos: [x, y]} + "fuel" (hours) for fires, "storage" (stacks) for stores
var plans: Array = []         # building plans: {id, type, pos, delivered: {item: qty}, labour: seconds}
var depleted := {}            # process -> {Vector2i tile -> game time it grows back}
var place_ids := {}           # the map's place id -> its place entity ("homestead" -> homestead)
var people_placed := false    # the map's people have been put into the world
var passer := {}              # the passer-by now in the world: {id, place}, or {}
var lineage: Array = []       # the characters the player has been: {id, from, until (-1: now)}
var pending: Array = []       # offspring raised off-screen: {name, born, parents: [ids], home, arrive}
var far := {}                 # the wider world beyond the map (Slice 7, systems/far.gd): free-form, saved
var skipping := false         # a skip ahead is running: everyone, the player character too, is in the day step (not saved)
var checks := false           # check invariants on every tier move (tests, soak); not saved
var tuning := {}              # 0.66: the Arena's sliders, key -> a multiplier over config.combat.tuning (Combat.tune); never saved
var arena := {}               # 0.66: set only on an Arena's world (systems/arena.gd): its bout; never saved, and Store refuses to save a world that has it
var dreaming := {}            # 0.84 (dream): set only on the tutorial dream's world (systems/dreaming.gd): its steps; never saved, and Store refuses to save a world that has it
var ledger := {}              # item -> how many should exist: every creation and destruction is entered here,
                              # and Invariants checks the world's actual items against it
var entities := {}            # id -> Entity
var bonds: Array = []         # {id, type, a, b, since, state}
var opinions := {}            # Vector2i(from, to) -> -100..100, only for pairs that have met
var events: Array = []        # events, oldest first: {t, kind, who, data}
var homestead_history: Array = []
var obituaries: Array = []
var weather := {}             # {"day": n, "offset": C}: today's swing from the season's average (systems/weather.gd)
var paths := {}               # 0.53 (systems/paths.gd): tile index (y * width + x) -> the path kind laid or worn there
var footfall := {}            # 0.53: tile index -> footsteps on it, in tenths, fading by the day (desire lines)
var trodden := {}             # 1.6.2: tile index -> the steps on it since the last night, in tenths (Paths.settle puts them into footfall)
var paths_rev := 0            # 0.53: rises whenever a path is laid, worn or gone (the map view redraws; not saved)
var path_plans := {}          # 0.93 (systems/paths.gd): tile index -> the path kind planned there ("Plan a path as I walk"), laid by the player's household
var path_held := {}           # 0.93: tile index -> [kind, clearing done, laying done] (per mille): a path's tile part done, kept for whoever carries on
var _ids_cache: Array = []
var _air_at := -1             # Weather.air_temp's cache: the time, the day's swing, the value
var _air_offset := 0.0
var _air := 0.0
var _climate_cell := ""      # 1.0 (systems/climate.gd): the live map's band, kept while its cell and the atlas's rows hold (not saved)
var _climate_rows := -1
var _climate_band := "temperate"
var _stubs = null             # 1.2 (head_kept_away): the entities here that are away on another land (Atlas.stubs), found once a load; null until looked for
var _home_cache := {}
var _defs = null              # the definitions, for helpers that get only the world (set by the tiers)         # person -> home place id (Places.home_id); cleared when bonds change
var _structure_at := {}       # tile -> structure covering it (not saved: rebuilt by index_structures)
var _warmth_at := {}          # tile -> warmth C of the warmest fire reaching it
var ways_live := false        # 1.5 (systems/ways.gd): made or loaded: ground that changes from here on marks the ways by it (not saved)
var _bridge_at := {}          # 0.44: tiles a bridge stands on (rebuilt by index_structures)
var _chest_at := {}           # 0.99: tile -> the chest standing on it (systems/chest.gd); a chest is never structure_at's: the roof over it stays the hut's
var _dwelling_at := {}        # 0.49: tile -> the dwelling (capacity > 0) covering it, under any pile or nest (systems/doors.gd)
var _built_at := {}           # 0.91.1: tile -> true under a standing building (World.built_over: nothing is gathered there)
var _stores_at := {}          # 0.45 (speed): home rect -> its stores (Places.stores); cleared by index_structures
var _area_at := {}            # 0.45 (speed): rect -> the structures whose top-left is in it (Places.in_area); likewise
var _stores_n := -1           # ...and whenever the number of structures differs from when they were filled (belt and braces)
var _roster := {}             # 0.49 (speed): who lives where and sleeps where (Places._roster), kept while nobody's home, bed or life changes
var _herds := {}              # 0.49 (speed): the living animals each place keeps (Livestock.owned), kept likewise
var _pen_plan := {}           # 0.57 (systems/pens.gd): each place's joined pens, what's in them and each kind's pen, kept a game hour
var _pen_given := {}          # 1.5 (pasture_ground): pen id -> the pasture its ground gives (and "key", the ground it was read off)
var _pen_rev := 0             # 1.5 (pasture_marker): bumped when what's in a pen has changed (Pens.forget)
var _grown_key := -1   # 0.72: what the places' grown areas were worked out from (Places.grow_areas)
var structures_gen := 0       # 0.57 (perf057): bumped by every index_structures (the caches below are kept against it)
var _pens_key := []           # 0.57 (perf057): [structures_gen, structures.size()] the pen lists were made at (Livestock.pen_group)
var _pens: Array = []         # ...every pen, in the structures' order
var _pen_groups := {}         # ...pen id -> its joined pens (pen_group's answer); pen id -> its tiles (pen_tiles), under "t"
var fires: Array = []         # 0.77 (systems/burning.gd): the structures on fire, in the structures' order (not saved: rebuilt by index_structures)
var _burners_key := []        # 0.57 (perf057): [structures_gen, structures.size()] `burners` was listed at
var _burners: Array = []      # ...the structures whose kind burns, in the structures' order (Fire.tick, every game minute)
var _tier_check := {}         # 0.72.1 (speed): who Tiers.update looks at, and what that was made from (Tiers._to_check)
var _trails = null            # 0.72.1 (speed): ids of entities with a minute's going still to take (ai.trail: Animals.catch_up); null until first looked for
var _plantings := {}          # 0.54 (speed): each place's planting wants and site (systems/saplings.gd), kept for the day while nothing is built or planned


## Enters items appearing (+) or disappearing (-) in the ledger.
static var tapping := false   # 0.84 (folk; tools only): what leaves the ledger, counted in `tapped`
static var tapped := {}


static var tap_where := ""    # 0.85 (tools only): with `tapping`, the item whose every change is counted by where it came from, in `tapped_at`
static var tapped_at := {}

func ledger_change(item: String, qty: int) -> void:
	if tapping:
		if qty < 0:
			tapped[item] = int(tapped.get(item, 0)) - qty
		if item == tap_where:
			var st := get_stack()
			var k := "?"
			if st.size() > 1:
				k = "%s:%s" % [String(st[1].source).get_file(), String(st[1].function)]
				if st.size() > 2:
					k += " <- %s:%s" % [String(st[2].source).get_file(), String(st[2].function)]
			tapped_at[k] = int(tapped_at.get(k, 0)) + qty
	ledger[item] = int(ledger.get(item, 0)) + qty
	if ledger[item] == 0:
		ledger.erase(item)


func new_id() -> int:
	next_id += 1
	return next_id - 1


## Entity ids in order. Cached: it's read every tick.
func entity_ids() -> Array:
	if _ids_cache.size() != entities.size():
		_ids_cache = entities.keys()
		_ids_cache.sort()
	return _ids_cache


## 0.46 (speed; the player's world after the century: 140 people in the list, 63 of them alive):
## the living people in id order, the same list as filtering entity_ids() for kind "person"
## and alive, kept until an entity is added or removed or anyone's kind or alive changes
## (Entity.roster_rev). The scans run every minute for everyone use it. Callers that may kill
## someone mid-loop still check `alive` (the list is as it stood when the loop began).
var _people: Array = []
var _people_ids: Array = []   # the entity_ids() array it was made from
var _people_rev := -1

## 0.46: the hostile (alive or not: callers check), in id order, kept like living_people.
var _hostiles: Array = []
var _hostiles_ids: Array = []
var _hostiles_rev := -1

func hostiles() -> Array:
	var ids := entity_ids()
	if not is_same(ids, _hostiles_ids) or _hostiles_rev != Entity.hostile_rev:
		_hostiles = []
		for id in ids:
			if entities[id].hostile:
				_hostiles.append(entities[id])
		_hostiles_ids = ids
		_hostiles_rev = Entity.hostile_rev
	return _hostiles


## 0.72.1 (speed; the phone walking the woods, 343 entities of which one or two in the bubble):
## the bubble's entities (tier 1, alive or not) and any dead still in a fight, in id order, kept
## while no entity comes or goes and nobody's tier, kind or life changes (Entity.tier_rev,
## roster_rev). A step between minutes (Sim.step_some) and the minute's threats look at these,
## not at everyone. Callers check what they need of each (alive, tier) as before.
var _bubble: Array = []
var _bubble_ids: Array = []
var _bubble_key := []

func bubble() -> Array:
	var ids := entity_ids()
	if _bubble_key.is_empty() or not is_same(ids, _bubble_key[0]) or int(_bubble_key[1]) != Entity.tier_rev or int(_bubble_key[2]) != Entity.roster_rev:
		_bubble = []
		_bubble_ids = []
		for id in ids:
			var e = entities[id]
			if e.tier == 1 or (not e.alive and not e.combat.is_empty()):
				_bubble.append(e)
				_bubble_ids.append(id)
		_bubble_key = [ids, Entity.tier_rev, Entity.roster_rev]
	return _bubble


## bubble()'s ids, in id order (read only).
func bubble_ids() -> Array:
	bubble()
	return _bubble_ids


## 0.72.1 (speed; the same walk: each game minute's step passed over ~340 entities to find the
## few with a turn): who may have a turn in a minute's step (Sim.step_some), in id order: the
## bubble's, the people away (tier 2) whose minute of the hour it is (`m`, Sim's `id * 7 % 60`),
## everyone living in tier 3 (Tier3.has_turn says whose), and on the hour every living animal
## away. Kept with bubble()'s key. The step still asks of each what it always did; this only
## leaves out those it would have passed over.
var _turns := {}
var _turns_key := []
var _t2_by_minute := {}
var _t3_people: Array = []
var _t2_animals: Array = []

func turn_ids(m: int, hour: bool) -> Array:
	var ids := entity_ids()
	if _turns_key.is_empty() or not is_same(ids, _turns_key[0]) or int(_turns_key[1]) != Entity.tier_rev or int(_turns_key[2]) != Entity.roster_rev:
		_turns = {}
		_t2_by_minute = {}
		_t3_people = []
		_t2_animals = []
		for id in ids:
			var e = entities[id]
			if not e.alive:
				continue
			if e.kind == "person":
				if e.tier == 2:
					var at: int = int(id) * 7 % 60
					var l = _t2_by_minute.get(at)
					if l == null:
						_t2_by_minute[at] = [id]
					else:
						l.append(id)
				elif e.tier == 3:
					_t3_people.append(id)
			elif e.kind == "animal" and e.tier == 2:
				_t2_animals.append(id)
		_turns_key = [ids, Entity.tier_rev, Entity.roster_rev]
	var key := m * 2 + (1 if hour else 0)
	var got = _turns.get(key)
	if got == null:
		got = bubble_ids() + _t2_by_minute.get(m, []) + _t3_people
		if hour:
			got += _t2_animals
		got.sort()
		_turns[key] = got
	return got


func living_people() -> Array:
	var ids := entity_ids()
	if not is_same(ids, _people_ids) or _people_rev != Entity.roster_rev:
		_people = []
		for id in ids:
			var e = entities[id]
			if e.kind == "person" and e.alive:
				_people.append(e)
		_people_ids = ids
		_people_rev = Entity.roster_rev
	return _people


## Every entity enters here. A person gets their HP from the config (combat.base_hp) if
## nothing has set it yet (animals bring theirs from their definition).
func add(e: Entity) -> Entity:
	if e.kind == "person" and e.hp_max == 0 and _defs != null:
		e.hp_max = int(_defs.config.combat.base_hp)
		e.hp = e.hp_max
	if e.kind == "person" and _defs != null:
		Lazy.l("res://sim/systems/skill_split.gd").give(_defs, e)   # 1.6: everyone has the gathering skills
	entities[e.id] = e
	_ids_cache = []
	return e


func pc_entity() -> Entity:
	return entities[pc]


## Rounds every float in the world's state to 9 decimal places, in place. Called on every
## save and after every load: Godot's text-to-float parsing isn't exact, so a saved float
## can come back off in its last digit. Rounding both copies the same way makes the live
## world and the loaded one identical, so a reloaded world continues bit for bit.
func quantize() -> void:
	for id in entity_ids():
		quantize_entity(entities[id])
	quantize_things()
	for k in opinions:
		opinions[k] = q(opinions[k])


## 0.49: quantize's parts, so the autosave can take them a slice at a time (sim/save/snapshot.gd):
## one entity's floats; the structures', plans' and weather's. (Opinions: one by one.)
func quantize_entity(e: Entity) -> void:
	for k in e.needs:
		e.needs[k] = q(e.needs[k])
	e.health = q(e.health)
	for s in e.inventory:
		s.spoil = q(s.spoil)
	if e.ai.get("raft") is Dictionary:   # 0.77: a longship's hold, carried by its helm (systems/rafts.gd)
		for s in e.ai.raft.get("storage", []):
			s.spoil = q(s.spoil)
	for k in e.skills:
		e.skills[k] = q(e.skills[k])
	for m in e.modifiers:   # 0.70: a rate like 0.9590000000000001 (Bent's ways) didn't come back the same from the save
		if m.get("rate_mult") is float:
			m.rate_mult = q(m.rate_mult)


func quantize_things() -> void:
	for s in structures:
		if s.has("fuel"):
			var was_lit: bool = s.fuel > 0.0
			s.fuel = q(s.fuel)
			if was_lit and s.fuel <= 0.0:
				s.fuel = 1.0e-9  # rounding must never put a fire out: the warmth index wouldn't know
		for st in s.get("storage", []):
			st.spoil = q(st.spoil)
		if s.has("fire"):   # 0.77
			s.fire.h = q(s.fire.h)
			s.fire.b = q(s.fire.b)
	for pl in plans:
		pl.labour = q(pl.labour)
	if weather.has("offset"):
		weather.offset = q(weather.offset)


static func q(x: float) -> float:
	return roundf(x * 1.0e9) / 1.0e9


## Event data is saved too, so its floats are rounded like the world's (see quantize), and
## whole ones become ints, as they do when a save is loaded (Codec.whole_numbers).
static func _rounded(v):
	if v is float:
		var r := q(v)
		return int(r) if r == floorf(r) and absf(r) < 9.0e15 else r
	if v is Array:
		return v.map(_rounded)
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _rounded(v[k])
		return out
	return v


## The event log is not forever (Slice 6, speed): kinds the stories and the away card don't
## need are dropped after KEEP_DAYS, and old `made` events are folded into one per person,
## so a century's skip doesn't leave a hundred thousand lines in the save. History-worthy
## events were copied into homestead_history when recorded. `events_purged` counts what
## has been dropped since loading (not saved), so the screen's cursor can follow.
const KEEP_DAYS := 45
const KEEP_KINDS := ["founded", "renamed", "place_named", "arrived", "left", "joined", "settled", "born", "came_of_age", "died", "succeeded", "skipped",
	"bond_formed", "bond_ended", "obligation_broken", "kept_word", "break_started", "built", "learned", "learned_spell",
	"injured", "treated", "injury_healed", "killed", "hunted", "fled", "cast", "fell_ill", "recovered", "raided", "raid_foiled",
	"traded", "bought_animal", "tamed_animal", "born_animal", "livestock_killed", "livestock_starved", "strayed", "slaughtered",
	"crop_failed", "harvested", "imported", "rumour", "band_formed", "founded_group", "joined_group", "left_group",
	"expelled", "overthrown", "disbanded", "witnessed_dark", "suspects",
	"knitted", "sympathy_eased", "experiment_failed",  # magic2
	"fight",  # 0.43: a fight written down when it's over (systems/fights.gd)
	"took_road", "resents",   # 1.5: greed or being cast out led someone to the road; a village jealous of another (systems/outlaws.gd)
	"buried", "took_in", "took_refuge",   # 0.63: a lean band's hungriest taken in by a village (systems/groups.gd)
	"exodus", "founded_home", "founding_failed", "founded_village", "joined_village", "challenged", "left_home",
	"hollow_land", "ash_sown", "let_god_go"]  # 0.52: a group left a crowded village (systems/exodus.gd); 0.53: its first hut built, or the founding given up  # 0.45: a grave raised (systems/graves.gd); a fugitive taken in (how they came, for their story)
var events_purged := 0


func purge_events() -> void:
	var cutoff := time - KEEP_DAYS * 86400
	if events.is_empty() or int(events[0].t) >= cutoff:
		return
	var kept := []
	var folded := {}  # person id -> {item: n}
	var dropped := 0
	for ev in events:
		if int(ev.t) >= cutoff or ev.kind in KEEP_KINDS:
			kept.append(ev)
			continue
		if ev.kind == "made" and not ev.who.is_empty() and ev.data.has("made"):
			var who: int = int(ev.who[0])
			var tally: Dictionary = folded.get(who, {})
			for k in ev.data.made:
				tally[k] = int(tally.get(k, 0)) + int(ev.data.made[k])
			folded[who] = tally
		dropped += 1
	var fold_events := []
	var ids := folded.keys()
	ids.sort()
	for who in ids:
		fold_events.append({"t": cutoff, "kind": "made", "who": [who], "data": {"process": "folded", "made": folded[who]}})
	# The folds take the place of the oldest kept events' predecessors: before everything kept.
	events = fold_events + kept
	events_purged += dropped - fold_events.size()


## Writes an event to the log; `history` also writes it to the homestead's history.
func record(kind: String, who: Array, data := {}, history := false) -> void:
	var ev := {"t": time, "kind": kind, "who": who.duplicate(), "data": _rounded(data)}  # the record's own: never changed after
	events.append(ev)
	if not dreaming.is_empty():
		Lazy.l("res://sim/systems/dreaming.gd").saw(self, ev)   # 0.84 (dream): the tutorial's steps advance on the acts themselves
	if kind == "raided" or kind == "theft":
		Lazy.l("res://sim/systems/mercantile.gd").saw(self, ev)   # 1.3 (trading_partners): a raid or theft between partners ends it
	var Legacy = Lazy.l("res://sim/systems/legacy.gd")
	if Legacy.KINDS.has(kind):
		Legacy.saw(self, ev)   # 0.98 (legacy_story): a life's mark, tallied as the deed is written (systems/legacy.gd)
	if history and Lazy.l("res://sim/systems/history.gd").keeps(self, ev):   # 0.82: only the main points (systems/history.gd)
		homestead_history.append(ev.duplicate(true))


## Connects the world to its map (after founding or loading).
## `src` (0.56): a map made for this world ({meta, rows}, Mapgen); else the data's map of that id.
func attach(defs, p_map_id: String, src := {}) -> void:
	map_id = p_map_id
	map_src = src if not src.is_empty() else defs.maps[map_id]
	map = Map.new()
	map.setup(defs, map_id, map_src)


## 0.56: what the map gives the world: map.json's "map" (places, structures, the cast, gates),
## the data's or the one made for this world. Everything that read `map_meta()`.
func map_meta() -> Dictionary:
	return map_src.meta


## Puts up the structures the map starts with.
func lay_out_structures(defs) -> void:
	structures = []
	for s in map_meta().structures:
		add_structure(defs, s.type, Vector2i(s.pos[0], s.pos[1]), float(defs.config.start.fire_fuel_hours), false)
	index_structures(defs)


## A new structure, with the state its kind needs: fuel for a fire, storage for a store.
func add_structure(defs, type: String, pos: Vector2i, fuel := 0.0, reindex := true) -> Dictionary:
	var d: Dictionary = defs.get_def("structures", type)
	var s := {"id": new_id(), "type": type, "pos": [pos.x, pos.y]}
	if d.has("burns"):
		s["fuel"] = fuel
	if d.has("storage"):
		s["storage"] = []
	if bool(d.get("loose", false)):
		s["laid"] = time   # 0.72 (systems/piles.gd): when a pile was put down (left lying a while, it is tidied away)
	structures.append(s)
	if reindex:
		index_structures(defs)
	return s


## Rebuilds the per-tile lookups for structures and fires' warmth. Call after the
## structures change.
func index_structures(defs) -> void:
	structures_gen += 1
	_indexed_n = structures.size()
	_structure_at = {}
	_warmth_at = {}
	_bridge_at = {}
	_dwelling_at = {}
	_chest_at = {}
	_built_at = {}
	_stores_at = {}
	_area_at = {}
	fires = []
	_gate_at = {}
	var over := {}
	var walls := {}
	var slow := {}   # 1.6: a trench's tiles (systems/trench.gd)
	var r: int = defs.config.person.warm_radius
	for s in structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		var fp: Array = d.footprint
		if s.has("fire"):
			fires.append(s)
		if map != null and (d.has("cover") or bool(d.get("gate", false))):   # 0.95: walls close their tiles to walking, gates open them again
			for dy in fp[1]:
				for dx in fp[0]:
					var wp := Vector2i(s.pos[0] + dx, s.pos[1] + dy)
					if map.in_bounds(wp):
						if bool(d.get("gate", false)):
							_gate_at[wp] = s
						else:
							walls[wp.y * map.width + wp.x] = true
		if d.has("slows") and map != null:
			for dy in fp[1]:
				for dx in fp[0]:
					var tp := Vector2i(s.pos[0] + dx, s.pos[1] + dy)
					if map.in_bounds(tp):
						slow[tp.y * map.width + tp.x] = float(d.slows)
		if bool(d.get("chest", false)):   # 0.99 (systems/chest.gd): kept apart, so the dwelling or store it stands in is still what is there
			_chest_at[Vector2i(s.pos[0], s.pos[1])] = s
			continue
		for dy in fp[1]:
			for dx in fp[0]:
				_structure_at[Vector2i(s.pos[0] + dx, s.pos[1] + dy)] = s
		if takes_ground(d):   # 0.91.1: a building's tiles give nothing to gather (World.built_over)
			for dy in fp[1]:
				for dx in fp[0]:
					_built_at[Vector2i(s.pos[0] + dx, s.pos[1] + dy)] = true
		if int(d.get("capacity", 0)) > 0 or d.has("tent"):   # 0.49: doors (a pile dropped inside a hut doesn't hide the hut); 0.62: a tent is its pitcher's (systems/tents.gd)
			for dy in fp[1]:
				for dx in fp[0]:
					_dwelling_at[Vector2i(s.pos[0] + dx, s.pos[1] + dy)] = s
		if d.has("bridge") and map != null:   # 0.44: a bridge makes its tiles walkable (systems/bridges.gd)
			for dy in fp[1]:
				for dx in fp[0]:
					var bp := Vector2i(s.pos[0] + dx, s.pos[1] + dy)
					if map.in_bounds(bp):
						_bridge_at[bp] = true
						over[bp.y * map.width + bp.x] = float(d.bridge.move_cost)
		if d.has("burns") and s.get("fuel", 0.0) > 0.0:  # only a lit fire warms
			var warm: float = d.burns.warmth_c
			for dy in range(-r, fp[1] + r):
				for dx in range(-r, fp[0] + r):
					var p := Vector2i(s.pos[0] + dx, s.pos[1] + dy)
					_warmth_at[p] = maxf(_warmth_at.get(p, 0.0), warm)
	if map != null:
		var old_key := map.route_key()
		var changed: Array = map.set_bridges(over)
		for gp in _gate_at:
			walls.erase(gp.y * map.width + gp.x)
		changed.append_array(map.set_walls(walls))
		changed.append_array(map.set_slow(slow))
		if not changed.is_empty():
			Pathing.patch_tiles(map, changed, old_key)
			if ways_live:
				Lazy.l("res://sim/systems/ways.gd").touch(self, changed)   # 1.5: a bridge, a wall, or one gone
		Lazy.l("res://sim/systems/places.gd").grow_areas(self, defs)   # 0.72: the homes grow over what is built about them


## 0.79 (warm079; the phone: a fire going out or lit again ran index_structures whole, 7.5-10 ms,
## the `fire` part under 29-38 ms map frames): only a fire's warmth reads its fuel, so a fire whose
## fuel crossed zero (`changed`, the structures list itself as it was) has the warmth about it worked
## out again and nothing else: its warm square's tiles cleared, then every lit burner reaching into
## that square laid back over it as index_structures lays them (the warmest wins; a lamp's 0 is kept
## as a key too). `structures_gen` is bumped and the lazy lists dropped as index_structures does, so
## every cache keyed on it goes as it did. The same index, exactly (tools/check_warm079.gd
## `a_fire_rewarms_as_a_full_index`). A list that changed since the last index: index_structures.
var _gate_at := {}   # 0.95: tile -> the gate standing on it (index_structures): open to all but hostiles

func gate_at(p: Vector2i):
	return _gate_at.get(p)


var _indexed_n := -1   # the structures' number at the last index_structures

func rewarm(defs, changed: Array) -> void:
	if structures.size() != _indexed_n or map == null:
		index_structures(defs)
		return
	var bs: Array = burners(defs)   # (the list as it stands: the structures are the same)
	structures_gen += 1
	_burners_key = [structures_gen, structures.size()]
	_stores_at = {}
	_area_at = {}
	var r: int = defs.config.person.warm_radius
	var rects := []
	for s in changed:
		var d: Dictionary = defs.get_def("structures", s.type)
		if not d.has("burns"):
			continue
		var rc := _warm_rect(d, s, r)
		rects.append(rc)
		for y in range(rc.position.y, rc.end.y):
			for x in range(rc.position.x, rc.end.x):
				_warmth_at.erase(Vector2i(x, y))
	if rects.is_empty():
		return
	for s in bs:
		if float(s.get("fuel", 0.0)) <= 0.0:
			continue
		var d: Dictionary = defs.get_def("structures", s.type)
		var rs := _warm_rect(d, s, r)
		var warm: float = d.burns.warmth_c
		for rc in rects:
			var both: Rect2i = rs.intersection(rc)
			for y in range(both.position.y, both.end.y):
				for x in range(both.position.x, both.end.x):
					var p := Vector2i(x, y)
					_warmth_at[p] = maxf(_warmth_at.get(p, 0.0), warm)


## The tiles a burner's warmth reaches (its footprint and `r` about it), as index_structures lays them.
static func _warm_rect(d: Dictionary, s: Dictionary, r: int) -> Rect2i:
	var fp: Array = d.footprint
	return Rect2i(int(s.pos[0]) - r, int(s.pos[1]) - r, int(fp[0]) + 2 * r, int(fp[1]) + 2 * r)


## 0.57 (perf057): the structures whose kind `burns` (a fire, a hearth, a forge, a lamp), in the
## structures' order, listed afresh whenever the structures change (`structures_gen`, bumped by
## every index_structures, and their number). Fire.tick walked all of them every game minute
## asking each its kind (~1.3 ms of a minute on the dev PC with the player's 265).
func burners(defs) -> Array:
	var key := [structures_gen, structures.size()]
	if _burners_key != key:
		_burners_key = key
		_burners = []
		for s in structures:
			if defs.get_def("structures", s.type).has("burns"):
				_burners.append(s)
	return _burners


## 0.44: whether a built bridge stands on a tile (walkable, though a structure is there).
func bridge_at(pos: Vector2i) -> bool:
	return _bridge_at.has(pos)


## The structure standing on a tile, or null.
## 0.31+: bonds by who is in them, rebuilt when the list changes (Social.bonds_of was a scan
## of every bond, asked thousands of times a day). Whatever adds or removes a bond calls
## touch_bonds(); a change in the list's length is caught regardless.
var bonds_rev := 0
var _bond_index := {}
var _bond_index_at := [-1, -1]

func touch_bonds() -> void:
	bonds_rev += 1


func bond_index() -> Dictionary:
	if _bond_index_at[0] != bonds_rev or _bond_index_at[1] != bonds.size():
		_bond_index = {}
		for b in bonds:
			for side in [int(b.a), int(b.b)]:
				if not _bond_index.has(side):
					_bond_index[side] = []
				_bond_index[side].append(b)
		_bond_index_at = [bonds_rev, bonds.size()]
	return _bond_index


func structure_at(pos: Vector2i):
	return _structure_at.get(pos)


## 0.91.1 (designer: "I can drop a hut down on a forest and it doesn't cut down the trees under
## it"): whether a standing building covers a tile, so that nothing is gathered, felled or grubbed
## there (Work.check, Work.source_ok, the spot searches): see takes_ground.
func built_over(pos: Vector2i) -> bool:
	return _built_at.has(pos)


## 0.91.1: whether a kind of structure takes the ground it stands on (built_over): something
## built of more than one tile, but not ground worked as it is (a field: its `build.clear_of`; a pen's grazing; a grave;
## a quarry's stone), nor a pile, a bridge, a planting, a boat or a tent. Ruins are left as they lay.
static func takes_ground(d: Dictionary) -> bool:
	if not d.has("build") or bool(d.get("loose", false)) or d.has("bridge") or d.has("grows") or d.has("raft") or d.has("tent") or d.has("works_on"):
		return false
	var fp: Array = d.get("footprint", [1, 1])
	if int(fp[0]) * int(fp[1]) <= 1:
		return false   # a campfire, a torch, a well, a nest, a shrine's sticks: set among the trees, not over them
	return not (d.has("pen_room") or bool(d.get("grave", false)) or not d.build.get("clear_of", []).is_empty())


## 0.49: the dwelling (a structure that sleeps people) covering a tile, or null.
func dwelling_at(pos: Vector2i):
	return _dwelling_at.get(pos)


## Warmth from the warmest fire reaching a tile, C (0 if none).
func warmth_at(pos: Vector2i) -> float:
	return _warmth_at.get(pos, 0.0)


## Starts a brand-new world: the first place and its founder, and the map's people (tests
## about one person's needs can leave them out). Happens once per phone.
## 0.51 `opts`:
## - `start_place` (a map place id, default "homestead"): the village the player starts in. The
##   homestead is founded by them as before; anywhere else they are taken into its household
##   (a home bond as old as a founder's, standing at `Villages.arrival_spot`; event `joined`),
##   or found it, if nobody lives there.
## - `village_name`: the starting place's name (else an `unnamed` place is named from the data).
## - `map` (0.56): "made" for a map made from the seed: the new-world flow's;, a data map's id,
##   else the data's `start.map` (the hand-made 384 x 320: the tools and checks found on it).
## - `founds` (0.97): the player founds the default start even with people there (the old start; the checks written for it).
## - `pc`: the new character {name, people, colour, hair, skin, aim} as the new-world flow
##   (view/new_world_screen.gd) chose them, in `_apply_pc_opts`.
## Every map place marked `unnamed` gets its name here (`Villages.name_places`: 0.97 by a hash, no draw on `rng`).
func found(defs, p_seed: int, utc: String, with_people := true, opts := {}) -> void:
	_defs = defs
	world_seed = p_seed
	rng.seed = p_seed
	var start: Dictionary = defs.config.start
	time = int(start.hour) * Clock.HOUR
	if opts.has("time"):   # 0.79: a map of the cylinder built to its summary is founded in the world's past
		time = int(opts.time)
	if opts.has("next_id"):   # 0.79: ids are never reused across the cylinder
		next_id = maxi(next_id, int(opts.next_id))
	founded_utc = utc
	var on := String(opts.get("map", ""))
	if on == "made":
		# 0.56: a map made from the seed by systems/mapgen.gd, kept in the save (format 15). Its own
		# chance, never this world's rng: the world draws as it would on any map
		# 0.79: `map_seed` (a cell's own seed) and `wishes` (its summary's villages: Mapgen.make)
		var Mapgen = Lazy.l("res://sim/systems/mapgen.gd")
		var map_seed := int(opts.get("map_seed", p_seed))
		var src: Dictionary = Mapgen.make(defs, map_seed, opts.get("wishes", []))
		attach(defs, String(src.meta.id), src)
		map_made = Mapgen.save_form(src, map_seed)
		made_kinds = src.get("kinds", {})
	elif on != "" and defs.maps.has(on):
		attach(defs, on)   # 0.56: a data map by id (the checks: grown_region)
	elif opts.has("src"):
		attach(defs, String(opts.src.meta.id), opts.src)   # 0.84 (dream): a hand-made map given whole (systems/dreaming.gd's island; never saved)
	else:
		attach(defs, start.map)
	lay_out_structures(defs)
	Lazy.l("res://sim/systems/paths.gd").lay_map(self, defs)   # 0.95: a made map's forest paths (a woods village's lanes)

	var home := Entity.new()
	home.id = new_id()
	home.kind = "place"
	home.name = start.homestead_name
	for mp in map.places:   # 0.97: a made map names its first village as it names every village
		if String(mp.id) == "homestead" and not bool(mp.get("unnamed", false)) and not Lazy.l("res://sim/systems/villages.gd").placeholder(defs, String(mp.get("map_label", mp.get("label", "")))):
			home.name = String(mp.get("map_label", mp.label))
	homestead = add(home).id
	Lazy.l("res://sim/systems/plans.gd").mark_gated(self)   # 0.46: a new world's forge plan is learned from the start
	Lazy.l("res://sim/systems/history.gd").mark_new(self)   # 0.82: a new history keeps only the main points from the start
	Lazy.l("res://sim/systems/knowledge.gd").mark_new(self)   # 0.68: nothing to convert: people know their roles' recipes from the start
	Lazy.l("res://sim/systems/remedies.gd").mark_new(self)   # 0.89: likewise the healing draught
	Lazy.l("res://sim/systems/legacy.gd").mark_new(self)   # 0.98: nothing in a new log to read: life's marks are tallied from the start
	if entities.has(homestead):
		entities[homestead].ai["eyes093"] = 1   # 0.93 (Explore.retrofit_eyes): nothing to put right in a new world

	var p := Entity.new()
	p.id = new_id() if int(opts.get("pc_id", 0)) <= 0 else int(opts.pc_id)   # 0.79: the player's own id on every map (Atlas.build)
	p.kind = "person"
	p.name = start.pc_name
	p.born = time - int(start.pc_age_years) * Clock.year_seconds(defs.config.calendar)
	p.pos = map.spawn
	for n in defs.ids("needs"):
		p.needs[n] = 100.0
	for a in ["strength", "dexterity", "willpower"]:
		p.attributes[a] = 10
	for s in start.kit:
		p.inventory.append({"item": s.item, "qty": int(s.qty), "spoil": 0.0})
		ledger_change(s.item, int(s.qty))
	for sk in start.skills:
		p.skills[sk] = float(start.skills[sk])
	Peoples.become(defs, p, Peoples.default_id(defs))
	_apply_pc_opts(p, opts.get("pc", {}))   # 0.51: the new-world screens' character (a hook: see below)
	Lazy.l("res://sim/systems/knowledge.gd").seed_person(defs, p, {"skills": p.skills})   # 0.68: what the skills they start with imply, as a map person's
	Lazy.l("res://sim/systems/skill_split.gd").give(defs, p)   # 1.6
	pc = add(p).id
	lineage = [{"id": pc, "from": time, "until": -1}]
	Lazy.l("res://sim/systems/nature.gd").begin(self, p)   # 0.54.2: no traits yet: they are earned

	var start_place := String(opts.get("start_place", ""))
	if start_place == "":
		start_place = "homestead"   # (the new-world flow's "where a new life usually begins")
	if not map.places.any(func(mp): return String(mp.id) == start_place):
		push_error("World.found: no map place '%s'; starting at the homestead" % start_place)
		start_place = "homestead"
	# Founding the place is belonging enough: the founder's bond is as old as a settled one
	# (and so is the bond of one taken in at the start: they are the player's home from day one).
	var founder_since: int = time - int(defs.config.succession.min_days_at_home * Clock.DAY)
	var visit := bool(opts.get("visit", false))   # 0.79: a map built for the player to arrive on later: no home of theirs, nothing of theirs recorded (Atlas.build)
	if defs.has("bonds", "home") and start_place == "homestead" and not visit:
		bonds.append({"id": new_id(), "type": "home", "a": pc, "b": homestead, "since": founder_since, "state": {}})
		touch_bonds()
	place_ids = {"homestead": homestead}
	if with_people:
		populate(defs)
	else:
		_place_places(defs)  # the map's places exist even when nobody lives in them yet
		people_placed = true
	var start_id: int = int(place_ids[start_place])
	var joined := false
	if start_place == "homestead" and bool(opts.get("founds", false)):
		pass   # (`founds`: the old start, which the player founds: the checks written for it)
	else:
		# 0.97 (the designer: every place is a village; starting where people already live is joining
		# them "like anywhere else"): taken in by whoever lives there, so their head is chosen by the
		# usual rule; founded only when nobody does. (The default start's home bond is made above,
		# before the map's people, as it always was.)
		joined = living_people().any(func(o): return o.id != pc and bonds.any(func(b): return b.type == "home" and int(b.a) == o.id and int(b.b) == start_id))
		if start_place != "homestead" and defs.has("bonds", "home"):
			bonds.append({"id": new_id(), "type": "home", "a": pc, "b": start_id, "since": founder_since, "state": {}})
			touch_bonds()
		if joined or start_place != "homestead":
			p.pos = Lazy.l("res://sim/systems/villages.gd").arrival_spot(self, start_place)
			# 0.70: one of its people with a bed (a tent of their own when none is free), as a new
			# character arriving anywhere is (Newcomer.arrive)
			_home_cache = {}
			var bed: Vector2i = Lazy.l("res://sim/systems/places.gd").free_bed(self, defs, Lazy.l("res://sim/systems/places.gd").area(self, start_place), p)
			if bed.x >= 0:
				p.bed = bed
			elif defs.has("items", "tent"):
				p.inventory.append({"item": "tent", "qty": 1, "spoil": 0.0})
				ledger_change("tent", 1)
	var given := {}
	if String(opts.get("village_name", "")) != "":
		given[start_place] = String(opts.village_name)
	Lazy.l("res://sim/systems/villages.gd").name_places(self, defs, given)   # 0.51: the unnamed places get theirs
	Lazy.l("res://sim/systems/tongues.gd").assign(self, defs)   # 0.93: every village its naming culture (stamped)
	weather = {"day": Clock.day(time), "offset": 0.0}
	if not visit:
		record("arrived", [pc], {}, true)
		if joined:
			record("joined", [pc], {"place": start_place}, true)
		else:
			record("founded", [pc, start_id], {"name": entities[start_id].name}, true)
	Lazy.l("res://sim/systems/farming.gd").populate_map(self, defs, true)  # 0.21: a new world's seeded stores are marked (with or without its people)
	Lazy.l("res://sim/systems/names.gd").mark(self)  # 0.46: a new world's names are each their own already
	Lazy.l("res://sim/systems/feral.gd").populate(self, defs)  # 0.48: feral herds out on the land
	if with_people:
		Lazy.l("res://sim/systems/oaksong.gd").populate(self, defs)   # 0.95: someone on every map knows Oaksinging (a made map's hunters and wise folk do already)
	Lazy.l("res://sim/systems/settling.gd").recover(self, defs)  # 0.56: (nothing to recover in a new world: the stamp, so a reload is the same)
	Lazy.l("res://sim/systems/fights.gd").recover(self)  # 0.57: the same: the stamp
	Lazy.l("res://sim/systems/repute.gd").stamp(self)  # 0.59: nothing in a new world's log to read: the stamp, so a reload is the same
	Lazy.l("res://sim/systems/gates.gd").stamp(self)  # 0.95: a new map's walls have their gates (Mapgen's rings): nothing to convert
	Lazy.l("res://sim/systems/graves.gd").mark_all(self, defs)  # 0.96: any burial ground the map's places start with carries its marker (one chosen later is marked then)
	Lazy.l("res://sim/systems/couples.gd").populate(self, defs, true, not with_people or map_made.is_empty())  # 0.70: a couple in every village of a made map (as the cast; stamped, so a reload is the same; a world founded empty, or on the checks' hand-made maps, only stamped)
	Lazy.l("res://sim/systems/tools.gd").populate(self, defs, true)  # 0.54.2: stamped (a new world's smith has the map's pickaxe)
	Lazy.l("res://sim/systems/tools.gd").give_snares(self, defs)  # 0.91: the map's hunters start with a snare
	Lazy.l("res://sim/systems/calligraphy.gd").populate(self, defs, true)  # 0.68: a few villages have a scribe, with paper, ink and hemp seed
	Lazy.l("res://sim/systems/dyes.gd").populate(self, defs, true)  # 1.3: the weaving villages know the dye vat and the dyeing, with dye seed
	Lazy.l("res://sim/systems/mercantile.gd").populate(self, defs, true)  # 1.3 (warehouse_upgrade): the traders know the warehouse's plan
	Lazy.l("res://sim/systems/soil.gd").populate(self, defs, true)  # 0.70: every village's store has the new crops' seed
	if with_people and not map_made.is_empty():
		Lazy.l("res://sim/systems/orchard.gd").populate(self, defs)  # 1.5: a made map's farming villages have an orchard already
	Lazy.l("res://sim/systems/gods.gd").populate(self, defs)  # 0.81: everyone takes up a faith, or none (stamped, so a reload is the same)
	Lazy.l("res://sim/systems/magic.gd").seed_xp(self, defs)  # 0.82: the cast's casters start with XP from their magic level (stamped)
	Lazy.l("res://sim/systems/age_skills.gd").populate(self, defs)  # 1.3 (skill_pace_retrofit): made by the rule already: stamped, so a reload is the same
	ways_live = true   # 1.5 (systems/ways.gd)


## 0.51: the player character as the new-world flow chose them (`opts.pc` of `found`), through
## the paths everyone takes: `name`; `people` (a data id: made one of them by Peoples.become
## from the start's own attributes, skills and guard, so nothing of the default people's is
## left over); the look the sprites read (`colour`, a tunic as hex; `hair`, "cut:shade";
## `skin`, a whole number) kept on `ai.look` (free-form, whole numbers and words: no format
## change) with `colour` also on the entity; `aim`, a goal id or {id, skill}, taken up as
## `set_goal` takes one (Purpose's `ai.aim`). Anything missing or unknown is left as the start
## makes it. No draw on `rng`: the seed decides the world whoever is chosen.
func _apply_pc_opts(p: Entity, pc_opts: Dictionary) -> void:
	if pc_opts.is_empty():
		return
	var defs = _defs
	var start: Dictionary = defs.config.start
	var nm := clean_name(String(pc_opts.get("name", "")))
	if nm != "":
		p.name = nm
	var pid := String(pc_opts.get("people", ""))
	if pid != "" and pid != String(p.people) and defs.has("peoples", pid):
		for a in ["strength", "dexterity", "willpower"]:
			p.attributes[a] = 10
		p.skills = {}
		for sk in start.skills:
			p.skills[sk] = float(start.skills[sk])
		p.hp_max = 0
		Peoples.become(defs, p, pid)
		Lazy.l("res://sim/systems/skill_split.gd").give(defs, p)
	var look := {}
	var colour := String(pc_opts.get("colour", "")).trim_prefix("#")
	if colour != "" and colour.is_valid_html_color():
		look["tunic"] = colour.to_lower()
		p.colour = "#" + colour.to_lower()
	var hair := String(pc_opts.get("hair", ""))
	if hair != "":
		look["hair"] = hair.left(32)
	if pc_opts.has("skin"):
		look["skin"] = clampi(int(pc_opts.skin), 0, 31)   # 0.99: past the sheet's three, the tones (view/tile_art.gd PLAYER_SKINS)
		if int(pc_opts.get("skin_over", 0)) == 1:   # 1.2.1 (skin_all_peoples): chosen over a people's own skin
			look["skin_over"] = 1
	var eyes := String(pc_opts.get("eyes", ""))   # 0.99 (npe_eye_colour): an id of view/tile_art.gd PLAYER_EYES
	if eyes != "":
		look["eyes"] = eyes.left(16)
	if not look.is_empty():
		p.ai["look"] = look
	if pc_opts.has("god"):   # 0.96: the god chosen at creation ("" none)
		Lazy.l("res://sim/systems/gods.gd").chosen(self, defs, p, String(pc_opts.god))
	if pc_opts.has("traits"):   # 1.6 (pick_your_traits)
		Lazy.l("res://sim/systems/nature.gd").choose(defs, p, pc_opts.traits)
	var aim = pc_opts.get("aim", "")
	var gid := String(aim.get("id", "")) if aim is Dictionary else String(aim)
	if gid != "" and defs.has("goals", gid):
		var skill := String(aim.get("skill", "")) if aim is Dictionary else ""
		if String(defs.get_def("goals", gid).kind) == "skill_level" and not defs.has("skills", skill):
			skill = Lazy.l("res://sim/systems/purpose.gd").best_skill(p)
		elif String(defs.get_def("goals", gid).kind) != "skill_level":
			skill = ""
		p.ai["aim"] = {"id": gid, "skill": skill, "since": time}
		record("goal_set", [p.id], {"goal": gid, "skill": skill}, false)


## A name as a person may carry it (0.51: the new-world flow's, the same rule on both sides):
## no control characters, single spaces, at most NAME_MOST letters; "" if nothing is left.
const NAME_MOST := 20
static func clean_name(s: String) -> String:
	var out := ""
	for ch in s:
		if ch.unicode_at(0) < 32 or ch.unicode_at(0) == 127:
			continue
		out += ch
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges().left(NAME_MOST).strip_edges()


## Puts the map's people into the world, with their places, bonds, opinions and the stores'
## stock. Once per world (also for a world saved before people existed).
func populate(defs) -> void:
	_defs = defs
	var meta: Dictionary = map_meta()
	var ids := {"pc": pc}
	_place_places(defs)
	for k in place_ids:
		ids[k] = place_ids[k]
	for mp in meta.get("people", []):
		ids[mp.id] = _place_person(defs, mp).id
	var settled: int = time - Clock.year_seconds(defs.config.calendar)  # the cast have lived here a year
	for b in meta.get("bonds", []):
		var since: int = settled if b.a != "pc" and b.b != "pc" else time
		bonds.append({"id": new_id(), "type": b.type, "a": ids[b.a], "b": ids[b.b], "since": since, "state": {}})
		touch_bonds()
		if b.type != "home":
			record("bond_formed", [ids[b.a], ids[b.b]], {"type": b.type}, false)
	for o in meta.get("opinions", []):
		opinions[Vector2i(ids[o.from], ids[o.to])] = float(o.value)
	for st in meta.get("stores", []):
		var s = structure_at(Vector2i(st.at[0], st.at[1]))
		if s != null and s.has("storage"):
			for it in st.items:
				s.storage.append({"item": it.item, "qty": int(it.qty), "spoil": 0.0})
				ledger_change(it.item, int(it.qty))
	people_placed = true
	if not meta.get("people", []).is_empty():
		record("neighbours", [], {"count": meta.people.size()})
	Livestock.populate_map(self, defs, true)  # slice 5: the animals the map's places keep, into their pens


## The map's named places as entities (what a home bond points at), for any not placed yet.
func _place_places(defs) -> void:
	for p in map_meta().places:
		if not place_ids.has(p.id):
			var e := Entity.new()
			e.id = new_id()
			e.kind = "place"
			e.name = p.label
			place_ids[p.id] = add(e).id


## One of the map's people, into the world with their kit, skills and spells (magic, slice 4).
func _place_person(defs, mp: Dictionary) -> Entity:
	var e := Entity.new()
	e.id = new_id()
	e.kind = "person"
	e.name = mp.name
	e.born = time - int(mp.age_years) * Clock.year_seconds(defs.config.calendar)
	e.pos = Vector2i(mp.pos[0], mp.pos[1])
	e.bed = Vector2i(mp.bed[0], mp.bed[1])
	e.colour = mp.get("colour", "")
	e.offers_work = mp.get("offers_work", {}).duplicate(true)
	for n in defs.ids("needs"):
		e.needs[n] = 100.0
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = int(mp.get("attributes", {}).get(a, 10))   # 0.41: the map's build for them
	e.ai["map_build"] = true
	if not mp.get("traits", []).is_empty():   # 0.41: their personality
		e.ai["traits"] = mp.traits.duplicate()
		e.ai["traits_from_map"] = true
	for sk in mp.get("skills", {}):
		e.skills[sk] = float(mp.skills[sk])
	if not mp.get("lore", []).is_empty():   # 0.46: knowledge few hold (systems/poison.gd: the hermit's poisons)
		var lr: Array = mp.lore.duplicate()
		lr.sort()
		e.ai["lore"] = lr
		e.ai["lore_from_map"] = true
	if not mp.get("plans", []).is_empty():   # 0.35: building plans they know (systems/plans.gd)
		var ps: Array = mp.plans.duplicate()
		ps.sort()
		e.ai["plans"] = ps
	Lazy.l("res://sim/systems/knowledge.gd").seed_person(defs, e, mp)   # 0.68: their role's recipes (systems/knowledge.gd)
	for sp in mp.get("spells", []):
		if not e.spells.has(sp):
			e.spells.append(sp)
	e.spells.sort()
	for s in mp.get("kit", []):
		e.inventory.append({"item": s.item, "qty": int(s.qty), "spoil": 0.0})
		ledger_change(s.item, int(s.qty))
	var folk := String(mp.get("people", ""))   # 0.56: a map person may be of another people (the made map's dwarf smiths, elf hunters)
	Peoples.become(defs, e, folk if folk != "" and defs.has("peoples", folk) else Peoples.default_id(defs))
	return add(e)


## A place the map gained after this world was saved (the hermitage, slice 4) arrives on
## load, the way the map's people did for a world from before people: its place entity,
## the map's structures inside its area where nothing stands yet, the people whose home
## bond points at it (with their kit and spells), their bonds and opinions among those
## already here, and their stores' stock. The world is forever; so is the map's growth.
func populate_new_places(defs) -> void:
	var meta: Dictionary = map_meta()
	var fresh := []
	for p in meta.places:
		if not place_ids.has(p.id):
			fresh.append(p.id)
	if fresh.is_empty():
		return
	_defs = defs
	var ids := {"pc": pc}
	for k in place_ids:
		ids[k] = place_ids[k]
	var areas := []
	_place_places(defs)
	for p in meta.places:
		if p.id in fresh:
			ids[p.id] = place_ids[p.id]
			areas.append(Rect2i(p.area[0], p.area[1], p.area[2], p.area[3]))
			# 0.56: a place new to this world has been given no animals yet (Livestock's `stocked`;
			# absent, it would read as an old place given its goats and hens before 0.54)
			entities[int(place_ids[p.id])].ai["stocked"] = []
	var inside := func(pos: Vector2i) -> bool:
		return areas.any(func(a: Rect2i) -> bool: return a.has_point(pos))
	for s in meta.structures:
		var pos := Vector2i(s.pos[0], s.pos[1])
		if inside.call(pos) and structure_at(pos) == null:
			add_structure(defs, s.type, pos, float(defs.config.start.fire_fuel_hours), false)
	index_structures(defs)
	var homes := {}  # map person id -> the new place they live in
	for b in meta.get("bonds", []):
		if b.type == "home" and b.b in fresh:
			homes[b.a] = b.b
	var count := 0
	for mp in meta.get("people", []):
		if homes.has(mp.id):
			ids[mp.id] = _place_person(defs, mp).id
			count += 1
	var settled: int = time - Clock.year_seconds(defs.config.calendar)
	for b in meta.get("bonds", []):
		if not (homes.has(b.a) or homes.has(b.b)) or not (ids.has(b.a) and ids.has(b.b)):
			continue
		var since: int = settled if b.a != "pc" and b.b != "pc" else time
		bonds.append({"id": new_id(), "type": b.type, "a": ids[b.a], "b": ids[b.b], "since": since, "state": {}})
		touch_bonds()
		if b.type != "home":
			record("bond_formed", [ids[b.a], ids[b.b]], {"type": b.type}, false)
	for o in meta.get("opinions", []):
		if (homes.has(o.from) or homes.has(o.to)) and ids.has(o.from) and ids.has(o.to):
			opinions[Vector2i(ids[o.from], ids[o.to])] = float(o.value)
	for st in meta.get("stores", []):
		var at := Vector2i(st.at[0], st.at[1])
		var s = structure_at(at)
		if inside.call(at) and s != null and s.has("storage") and s.storage.is_empty():
			for it in st.items:
				s.storage.append({"item": it.item, "qty": int(it.qty), "spoil": 0.0})
				ledger_change(it.item, int(it.qty))
	_home_cache = {}
	if count > 0:
		record("neighbours", [], {"count": count})
