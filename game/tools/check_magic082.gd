extends SceneTree
## 0.82 Magic Expansion (the designer, 2026-12-06): per-spell hidden XP (Magic.gain), modifiers grown on
## an exponential curve from each spell's own list (data/spells `modifiers`, config spellcraft), what
## they do (the designer's examples: Firebolt's burn, free next and quick feet; Unweave's block, stun and
## reach) and the price they add; each spell's cooldown in a fight (`cooldown`, rounds), a recast
## blocked and the fallback (the next bolt, the method's own, a stance card's slot passed over);
## villagers the same; offering to teach (sim/systems/tutor.gd): only what they lack, taken by regard
## and honour, a lesson with the player as teacher, a refused offer of dark magic remembered and its
## regard lost; saves and loads; an older world's casters given XP from their magic, once; the
## designer's world loads.
## tests/test_magic082.py runs it.
##   godot --headless --path game --script res://tools/check_magic082.gd -- [--only name] [--playtest <world file>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Cards := preload("res://sim/systems/cards.gd")
const Dark := preload("res://sim/systems/dark.gd")
const Tutor := preload("res://sim/systems/tutor.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Social := preload("res://sim/systems/social.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Places := preload("res://sim/systems/places.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const EventText := preload("res://view/event_text.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-07T00:00:00Z"

var defs: Defs
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	var failed := 0
	var names := ["the_data_holds", "xp_per_cast", "thresholds_are_exponential", "modifiers_from_the_spells_own_list",
			"the_price_rises", "firebolt_burns", "firebolt_next_one_free", "firebolt_quick_feet",
			"unweave_blocks", "unweave_stuns", "unweave_reaches_further", "cooldowns_block_a_recast",
			"cooldowns_fall_back", "cooldowns_in_a_real_fight", "villagers_too",
			"offers_only_what_they_lack", "an_offer_taken_is_a_lesson", "an_offer_refused",
			"dark_magic_refused_is_remembered", "dark_magic_can_be_taken", "it_saves_and_loads",
			"older_worlds_start_with_xp", "on_the_playtest_world"]
	if args.has("only"):
		names = [String(args.only)]
	for name in names:
		var got = call(name)
		var msg: String = got if got is String else "a script error (see above)"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	return Duel.world(defs, p_seed)


func _peopled(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	w.checks = true
	return w


func _full(e) -> void:
	for n in defs.ids("needs"):
		e.needs[n] = 100.0


func _magic(w: World, e, spells: Array, level := 2.0) -> void:
	e.skills["magic"] = maxf(level, float(e.skills.get("magic", 0.0)))
	for sp in spells:
		if not Magic.knows(e, sp):
			Magic.learn(w, defs, e, sp)


## Gives `e` exactly these of the spell's modifiers (by id), and the XP that goes with that many.
func _mods(e, spell: String, ids: Array) -> void:
	var list: Array = defs.get_def("spells", spell).modifiers
	var mask := 0
	for i in list.size():
		if String(list[i].id) in ids:
			mask |= 1 << i
	var sm: Dictionary = e.ai.get(Magic.MODS, {})
	sm[spell] = mask
	e.ai[Magic.MODS] = sm
	var sx: Dictionary = e.ai.get(Magic.XP, {})
	sx[spell] = Magic.threshold(defs, maxi(1, ids.size())) if not ids.is_empty() else 0
	e.ai[Magic.XP] = sx


func _bare(e) -> void:
	e.ai.erase(Magic.XP)
	e.ai.erase(Magic.MODS)
	e.ai.erase(Magic.COOL)
	e.ai.erase(Magic.FREE)


func _land_at_rest(w: World) -> void:
	for pl in w.map.places:
		var pe = w.entities.get(int(w.place_ids.get(pl.id, -1)))
		if pe != null:
			pe.ai.erase("strain")


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind and int(ev.t) >= since)


## Two in a fight in the wild: `a` (a firebolt caster, hostile) going for `b`.
func _duel(p_seed := 7) -> Array:
	var w := _world(p_seed)
	var at := Duel.wild_tile(w, w.pc_entity().pos, 20, 4)
	var a = Duel.person(w, defs, "Ash", at, [], "aggressive", "magic")
	var b = Duel.person(w, defs, "Birch", at + Vector2i(3, 0), [], "protect", "melee")
	a.attributes["willpower"] = 30
	b.attributes["willpower"] = 30
	a.hostile = true
	_magic(w, a, ["firebolt"], 1.0)
	_bare(a)
	Combat.engage(w, defs, a, b)
	return [w, a, b]


## The player out in the wild with a wolf engaged.
func _pc_and_wolf(p_seed := 7) -> Array:
	var w := _world(p_seed)
	var pc := w.pc_entity()
	pc.pos = Duel.wild_tile(w, pc.pos, 20, 4)
	pc.bed = null
	pc.action = null
	_magic(w, pc, ["firebolt"], 4.0)
	_bare(pc)
	_full(pc)
	var wolf = Animals.spawn_at(w, defs, "wolf", pc.pos + Vector2i(3, 0))
	wolf.needs["food"] = 20.0
	Combat.engage(w, defs, wolf, pc)
	return [w, pc, wolf]


## A peopled world, the player in the wild with `who` beside them, free and awake.
func _pair(regard := 100.0, p_seed := 7) -> Array:
	var w := _peopled(p_seed)
	var pc := w.pc_entity()
	var t = null
	for e in w.living_people():
		if e.kind == "person" and e.id != pc.id and not Magic.knows(e, "dark_art") and not e.skills.has("magic"):
			t = e
			break
	pc.pos = Duel.wild_tile(w, pc.pos, 20, 4)
	pc.action = null
	t.pos = pc.pos + Vector2i(1, 0)
	t.action = null
	t.ai.erase("commit")
	t.ai[Gods.KEY] = {"g": "green", "f": 0}
	w.opinions[Vector2i(t.id, pc.id)] = regard
	_full(pc)
	_full(t)
	return [w, pc, t]


func _keys(rows: Array) -> Array:
	return rows.map(func(o): return String(o[0]))


# --- the data --------------------------------------------------------------------------------

func the_data_holds() -> String:
	for id in defs.ids("spells"):
		var d: Dictionary = defs.get_def("spells", id)
		var mods: Array = d.get("modifiers", [])
		if mods.size() < 2 or mods.size() > 3:
			return "%s has %d modifiers (2-3)" % [id, mods.size()]
		if not d.has("cooldown"):
			return "%s has no cooldown" % id
		for m in mods:
			if float(m.cost) <= 0.0 or float(m.cost) > 0.2:
				return "%s's %s costs %s (a slight rise)" % [id, m.id, m.cost]
			if String(m.words).strip_edges() == "":
				return "%s's %s says nothing" % [id, m.id]
	var fb: Dictionary = defs.get_def("spells", "firebolt")
	var has := {}
	for m in fb.modifiers:
		for k in ["burn", "free_next", "haste"]:
			if m.has(k):
				has[k] = true
	if has.size() != 3:
		return "firebolt's three: a burn, the next free, quick feet (got %s)" % [has.keys()]
	var uw: Dictionary = defs.get_def("spells", "unweave")
	var block := 0
	var stun := 0
	var wide := 0
	for m in uw.modifiers:
		block = maxi(block, int(m.get("block", 0)))
		stun = maxi(stun, int(m.get("stun", 0)))
		wide = maxi(wide, int(m.get("add", {}).get("radius", 0)))
	var round_s := int(defs.config.combat.round_seconds)
	if block * round_s != 60:
		return "unweave's block is a minute (%d rounds of %d s)" % [block, round_s]
	if stun * round_s != 10:
		return "unweave's stun is 10 s"
	if int(uw.effect.radius) != 6 or int(uw.effect.radius) + wide != 10:
		return "unweave's reach goes 6 -> 10 (got %d + %d)" % [int(uw.effect.radius), wide]
	if int(fb.cooldown) <= 1:
		return "firebolt can't be thrown every round (cooldown %d)" % int(fb.cooldown)
	return ""


# --- XP and growth ---------------------------------------------------------------------------

func xp_per_cast() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_magic(w, pc, ["hearthglow"])
	_bare(pc)
	_land_at_rest(w)
	for i in 3:
		_full(pc)
		if i > 0:
			pc.glow = {}   # (one glow at a time)
		var err := Magic.cast(w, defs, pc, "hearthglow", pc)
		if err != "":
			return "cast %d: %s" % [i, err]
	if Magic.xp_of(pc, "hearthglow") != 3:
		return "three casts, %d XP" % Magic.xp_of(pc, "hearthglow")
	if Magic.xp_of(pc, "firebolt") != 0:
		return "XP is per spell"
	if not (pc.ai[Magic.XP]["hearthglow"] is int):
		return "XP is a whole number"
	return ""


func thresholds_are_exponential() -> String:
	var t := [Magic.threshold(defs, 1), Magic.threshold(defs, 2), Magic.threshold(defs, 3)]
	if t[0] <= 1 or t[1] <= t[0] or t[2] <= t[1]:
		return "thresholds %s" % [t]
	if (t[2] - t[1]) <= (t[1] - t[0]):
		return "each step longer than the last (not uniform): %s" % [t]
	if absf(float(t[2]) / t[1] - float(t[1]) / t[0]) > 0.01:
		return "a steady ratio: %s" % [t]
	var w := _world()
	var pc := w.pc_entity()
	_magic(w, pc, ["hearthglow"])
	_bare(pc)
	var grew_at := []
	for i in int(t[2]) + 2:
		var before := Magic.mods_of(defs, pc, "hearthglow").size()
		Magic.gain(w, defs, pc, "hearthglow")
		if Magic.mods_of(defs, pc, "hearthglow").size() > before:
			grew_at.append(Magic.xp_of(pc, "hearthglow"))
	var n: int = defs.get_def("spells", "hearthglow").modifiers.size()
	if grew_at != t.slice(0, n):
		return "grown at XP %s (want %s)" % [grew_at, t.slice(0, n)]
	print("  thresholds %s; hearthglow grew at %s" % [t, grew_at])
	return ""


func modifiers_from_the_spells_own_list() -> String:
	var picks := {}
	for s in 12:
		var w := _world(100 + s)
		var pc := w.pc_entity()
		_magic(w, pc, ["firebolt"])
		_bare(pc)
		var rng_before = w.rng.state
		var ev_before := w.events.size()
		for i in Magic.threshold(defs, 1):
			Magic.gain(w, defs, pc, "firebolt")
		if w.rng.state != rng_before:
			return "growing draws on world.rng"
		var mods := Magic.mods_of(defs, pc, "firebolt")
		if mods.size() != 1:
			return "seed %d: %d modifiers at the first threshold" % [100 + s, mods.size()]
		var ids: Array = defs.get_def("spells", "firebolt").modifiers.map(func(m): return String(m.id))
		if not String(mods[0].id) in ids:
			return "a modifier not firebolt's own"
		picks[String(mods[0].id)] = int(picks.get(String(mods[0].id), 0)) + 1
		var grew := w.events.slice(ev_before).filter(func(ev): return ev.kind == "spell_grew")
		if grew.size() != 1 or String(grew[0].data.mod) != String(mods[0].id):
			return "one spell_grew event naming it"
		if w.events.filter(func(ev): return ev.kind == "spell_grew").is_empty():
			return "the player's growth goes in the history"
		if EventText.sentence(grew[0], w, defs).find(String(mods[0].label).to_lower()) < 0:
			return "the event says what grew: %s" % EventText.sentence(grew[0], w, defs)
		# the same world grows the same
		var w2 := _world(100 + s)
		var pc2 := w2.pc_entity()
		_magic(w2, pc2, ["firebolt"])
		_bare(pc2)
		for i in Magic.threshold(defs, 1):
			Magic.gain(w2, defs, pc2, "firebolt")
		if Magic.mask_of(pc2, "firebolt") != Magic.mask_of(pc, "firebolt"):
			return "the same world, the same growth"
	if picks.size() < 2:
		return "not chosen: twelve worlds grew %s" % [picks]
	print("  firebolt's first modifier over 12 worlds: %s" % [picks])
	return ""


func the_price_rises() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_magic(w, pc, ["hearthglow"])
	_bare(pc)
	_land_at_rest(w)
	var base := float(Magic.costs(defs, "hearthglow", pc)[0].drain)
	_mods(pc, "hearthglow", ["long_glow", "deep_glow"])
	var more := float(Magic.costs(defs, "hearthglow", pc)[0].drain)
	var want := base * (1.0 + 0.1 + 0.1)
	if absf(more - want) > 0.01:
		return "two modifiers: %.2f (want %.2f from %.2f)" % [more, want, base]
	_full(pc)
	var need := String(defs.get_def("spells", "hearthglow").cast_cost.need)
	Magic.cast(w, defs, pc, "hearthglow", pc)
	var paid := 100.0 - float(pc.needs[need])
	if absf(paid - more) > 0.01:
		return "paid %.2f, the price says %.2f" % [paid, more]
	var fx := Magic.effect_of(defs, pc, "hearthglow")
	var bfx: Dictionary = defs.get_def("spells", "hearthglow").effect
	if float(fx.hours) != float(bfx.hours) + 2.0 or float(fx.c) != float(bfx.c) + 4.0:
		return "the glow lasts longer and warms more: %s vs %s" % [fx, bfx]
	if float(pc.glow.get("c", 0.0)) != float(fx.c):
		return "the glow cast carries its warmth (%s)" % [pc.glow]
	if int(bfx.get("hours", 0)) != int(defs.get_def("spells", "hearthglow").effect.hours):
		return "the data's own effect was changed"
	return ""


# --- the designer's examples -------------------------------------------------------------------

func firebolt_burns() -> String:
	var s := _pc_and_wolf()
	var w: World = s[0]
	var pc = s[1]
	var wolf = s[2]
	_mods(pc, "firebolt", ["smoulder"])
	wolf.hp = 20
	wolf.hp_max = 20
	Magic.struck(w, defs, pc, wolf, "firebolt")
	var b: Dictionary = wolf.combat.get("burn", {})
	if int(b.get("n", 0)) != 2 or int(b.get("d", 0)) != 1:
		return "a burn of 2 rounds at 1 (got %s)" % [b]
	var hp0 := int(wolf.hp)
	Magic.burn_round(w, defs, wolf)
	Magic.burn_round(w, defs, wolf)
	Magic.burn_round(w, defs, wolf)
	if hp0 - int(wolf.hp) != 2:
		return "two rounds of 1 burned %d" % (hp0 - int(wolf.hp))
	if wolf.combat.has("burn"):
		return "the burn ends"
	var burns := _events(w, "attacked").filter(func(ev): return bool(ev.data.get("burn", false)))
	if burns.size() != 2 or EventText.sentence(burns[0], w, defs).find("burned") < 0:
		return "two burning blows, said so: %s" % [burns]
	# without it, a struck bolt sets nothing alight
	_bare(pc)
	Magic.struck(w, defs, pc, wolf, "firebolt")
	if wolf.combat.has("burn"):
		return "a burn without the modifier"
	return ""


func firebolt_next_one_free() -> String:
	var s := _pc_and_wolf()
	var w: World = s[0]
	var pc = s[1]
	var wolf = s[2]
	_land_at_rest(w)
	_mods(pc, "firebolt", ["kindling"])
	Magic.struck(w, defs, pc, wolf, "firebolt")
	if not pc.ai.get(Magic.FREE, {}).has("firebolt"):
		return "a firebolt that struck leaves the next free"
	_full(pc)
	Magic.pay(w, defs, pc, "firebolt", wolf.id)
	if float(pc.needs.warmth) < 100.0:
		return "the free one cost warmth %.1f" % (100.0 - float(pc.needs.warmth))
	if pc.ai.has(Magic.FREE):
		return "the free one is used up"
	Magic.cool(pc, 99)
	Magic.pay(w, defs, pc, "firebolt", wolf.id)
	if float(pc.needs.warmth) >= 100.0:
		return "the one after is paid again"
	return ""


func firebolt_quick_feet() -> String:
	var s := _pc_and_wolf()
	var w: World = s[0]
	var pc = s[1]
	var wolf = s[2]
	_mods(pc, "firebolt", ["fire_step"])
	var move := int(pc.combat.get("move", 0))
	Magic.struck(w, defs, pc, wolf, "firebolt")
	if int(pc.combat.get("move", 0)) - move != 10:
		return "+10 s of moving after a hit (got %d)" % (int(pc.combat.get("move", 0)) - move)
	if _events(w, "spell_haste").is_empty():
		return "said so"
	return ""


## Unweaves `a`'s firebolts with `b` (magic far above) until one takes; the unwove event's index.
func _unweave_once(w: World, a, b) -> bool:
	for i in 60:
		_full(a)
		_full(b)
		b.ai.erase("unwove_at")
		Magic.cool(a, 99)
		a.combat.erase("dazed_at")
		if not Magic.pay(w, defs, a, "firebolt", b.id):
			var uw := _events(w, "unwove")
			if not uw.is_empty() and int(uw[-1].data.took) == 1:
				return true
	return false


func unweave_blocks() -> String:
	var s := _duel()
	var w: World = s[0]
	var a = s[1]
	var b = s[2]
	_magic(w, b, ["ward", "unweave"], 3.0)
	b.skills["magic"] = 30.0
	_bare(b)
	_mods(b, "unweave", ["unravel"])
	if not _unweave_once(w, a, b):
		return "never unwove"
	var want := Magic.cooldown(defs, "firebolt") + 6
	if Magic.cooling(a, "firebolt") != want:
		return "the unwoven firebolt blocked a minute past its own gathering: %d rounds (got %d)" % [want, Magic.cooling(a, "firebolt")]
	if Combat._gives_way(w, defs, a, "magic") != "cooling":
		return "a blocked bolt can't be thrown: '%s'" % Combat._gives_way(w, defs, a, "magic")
	return ""


func unweave_stuns() -> String:
	var s := _duel()
	var w: World = s[0]
	var a = s[1]
	var b = s[2]
	_magic(w, b, ["ward", "unweave"], 3.0)
	b.skills["magic"] = 30.0
	_bare(b)
	_mods(b, "unweave", ["backlash"])
	a.combat["next"] = w.time
	if not _unweave_once(w, a, b):
		return "never unwove"
	if int(a.combat.get("next", 0)) - w.time < 10:
		return "the caster stunned 10 s (next round at +%d)" % (int(a.combat.get("next", 0)) - w.time)
	if _events(w, "spell_stun").is_empty():
		return "said so"
	return ""


func unweave_reaches_further() -> String:
	var s := _duel()
	var w: World = s[0]
	var a = s[1]
	var b = s[2]
	_magic(w, b, ["ward", "unweave"], 3.0)
	b.skills["magic"] = 30.0
	_bare(b)
	# b steps back to 8 tiles: beyond 6, within 10
	b.pos = a.pos + Vector2i(8, 0)
	if not w.map.walkable(b.pos):
		return "no room to step back"
	_full(a)
	_full(b)
	Magic.pay(w, defs, a, "firebolt", b.id)
	if not _events(w, "unwove").is_empty():
		return "unwove at 8 tiles without the reach"
	if int(Magic.effect_of(defs, b, "unweave").radius) != 6:
		return "base reach 6"
	_mods(b, "unweave", ["wide_unweave"])
	if int(Magic.effect_of(defs, b, "unweave").radius) != 10:
		return "reach 10 with it"
	for i in 10:
		_full(a)
		_full(b)
		b.ai.erase("unwove_at")
		Magic.cool(a, 99)
		Magic.pay(w, defs, a, "firebolt", b.id)
	if _events(w, "unwove").is_empty():
		return "no unweaving at 8 tiles with the reach"
	return ""


# --- cooldowns -------------------------------------------------------------------------------

func cooldowns_block_a_recast() -> String:
	var s := _pc_and_wolf()
	var w: World = s[0]
	var pc = s[1]
	var wolf = s[2]
	_land_at_rest(w)
	_magic(w, pc, ["mend"], 4.0)
	_full(pc)
	pc.hp = maxi(1, int(pc.hp_max) - 3)
	if Magic.can_cast(w, defs, pc, "mend", pc) != "":
		return "mend first: %s" % Magic.can_cast(w, defs, pc, "mend", pc)
	Magic.cast(w, defs, pc, "mend", pc)
	var cd := Magic.cooldown(defs, "mend")
	if Magic.cooling(pc, "mend") != cd:
		return "cast in a fight, mend cools %d rounds (got %d)" % [cd, Magic.cooling(pc, "mend")]
	pc.hp = maxi(1, int(pc.hp_max) - 3)
	var why := Magic.can_cast(w, defs, pc, "mend", pc)
	if why.find("gathering") < 0:
		return "a recast while cooling: '%s'" % why
	Magic.cool(pc, cd - 1)
	if Magic.cooling(pc, "mend") != 1:
		return "a round at a time"
	Magic.cool(pc, 1)
	if pc.ai.has(Magic.COOL) or Magic.can_cast(w, defs, pc, "mend", pc) != "":
		return "cooled, it can be cast again (and nothing kept on ai)"
	# out of a fight: no cooldown
	pc.combat = {}
	wolf.combat = {}
	pc.hp = maxi(1, int(pc.hp_max) - 3)
	_full(pc)
	Magic.cast(w, defs, pc, "mend", pc)
	if Magic.cooling(pc, "mend") != 0:
		return "out of a fight a cast is paced by its price, not a cooldown"
	return ""


func cooldowns_fall_back() -> String:
	var s := _pc_and_wolf()
	var w: World = s[0]
	var pc = s[1]
	_magic(w, pc, ["glimmer", "frost_shard"], 4.0)
	_full(pc)
	pc.ai["bolt"] = "firebolt"
	if String(Magic.ready_bolt(defs, pc, false).id) != "firebolt":
		return "firebolt first"
	Magic.set_cool(pc, "firebolt", 8)
	if String(Magic.ready_bolt(defs, pc, false).id) != "frost_shard":
		return "firebolt cooling: the next bolt (got %s)" % Magic.ready_bolt(defs, pc, false).get("id", "")
	if Combat._gives_way(w, defs, pc, "magic") != "":
		return "another bolt: the magic method holds"
	Magic.set_cool(pc, "frost_shard", 6)
	if not Magic.bolts_cooling(defs, pc, false):
		return "every bolt cooling"
	if Combat._gives_way(w, defs, pc, "magic") != "cooling":
		return "every bolt cooling: the method gives way (got '%s')" % Combat._gives_way(w, defs, pc, "magic")
	if Cards._slot(w, defs, pc, "firebolt", 0) != "":
		return "a stance card's firebolt slot passes while it cools"
	Magic.cool(pc, 99)
	if Cards._slot(w, defs, pc, "firebolt", 0) == "" and Combat._gives_way(w, defs, pc, "magic") == "":
		return "cooled, the card's slot throws it"
	var took := {"why": "cooling", "method": "melee", "from": "magic"}
	if EventText.took_up_words(w, defs, {"who": [pc.id], "data": took}).find("gathering") < 0:
		return "the fallback is said: %s" % EventText.took_up_words(w, defs, {"who": [pc.id], "data": took})
	return ""


## A wolf fight with the Magic method: the player's firebolts come no closer than its cooldown, and
## frost shards fill between them.
func cooldowns_in_a_real_fight() -> String:
	var cd := Magic.cooldown(defs, "firebolt") * int(defs.config.combat.round_seconds)
	var shards := 0
	var fires := 0
	for s in 6:
		var f := _pc_and_wolf(200 + s)
		var w: World = f[0]
		var pc = f[1]
		var wolf = f[2]
		_magic(w, pc, ["glimmer", "frost_shard"], 4.0)
		_bare(pc)
		pc.ai["bolt"] = "firebolt"
		wolf.hp = 40
		wolf.hp_max = 40
		Combat.set_stance(w, defs, pc, "defensive", "magic")
		Duel.until_over(w, defs, 30)
		var last: int = -1000000000
		for ev in _events(w, "cast"):
			if int(ev.who[0]) != pc.id:
				continue
			if String(ev.data.spell) == "firebolt":
				fires += 1
				if int(ev.t) - last < cd:
					return "seed %d: firebolts %d s apart (cooldown %d s)" % [200 + s, int(ev.t) - last, cd]
				last = int(ev.t)
			elif String(ev.data.spell) == "frost_shard":
				shards += 1
		var p := Invariants.check(w, defs)
		if not p.is_empty():
			return str(p)
	print("  six wolf fights: %d firebolts, %d frost shards between" % [fires, shards])
	if fires == 0 or shards == 0:
		return "both bolts thrown (%d fire, %d frost)" % [fires, shards]
	return ""


func villagers_too() -> String:
	var fires := 0
	var xp := 0
	for s in 4:
		var w := _world(300 + s)
		var at := Duel.wild_tile(w, w.pc_entity().pos, 20, 4)
		var v = Duel.person(w, defs, "Villager", at, [], "aggressive", "magic", {"willpower": 14})
		_magic(w, v, ["firebolt"], 4.0)
		_bare(v)
		var wolf = Animals.spawn_at(w, defs, "wolf", at + Vector2i(4, 0))
		wolf.needs["food"] = 20.0
		wolf.hp = 40
		wolf.hp_max = 40
		Combat.engage(w, defs, wolf, v)
		Duel.until_over(w, defs, 30)
		var cd := Magic.cooldown(defs, "firebolt") * int(defs.config.combat.round_seconds)
		var last: int = -1000000000
		var n := 0
		for ev in _events(w, "cast"):
			if int(ev.who[0]) == v.id and String(ev.data.spell) == "firebolt":
				n += 1
				if int(ev.t) - last < cd:
					return "a villager's firebolts %d s apart" % (int(ev.t) - last)
				last = int(ev.t)
		fires += n
		if Magic.xp_of(v, "firebolt") != n:
			return "a villager's XP %d for %d casts" % [Magic.xp_of(v, "firebolt"), n]
		xp += Magic.xp_of(v, "firebolt")
		# and they grow as the player does
		for i in Magic.threshold(defs, 1):
			Magic.gain(w, defs, v, "firebolt")
		if Magic.mods_of(defs, v, "firebolt").is_empty():
			return "a villager grows a modifier"
		if not w.homestead_history.filter(func(ev): return ev.kind == "spell_grew" and int(ev.who[0]) == v.id).is_empty():
			return "a villager's growth isn't history"
	if fires == 0:
		return "the villagers threw no firebolts"
	print("  four villager fights: %d firebolts, XP %d" % [fires, xp])
	return ""


# --- teaching offers -------------------------------------------------------------------------

func offers_only_what_they_lack() -> String:
	var s := _pair()
	var w: World = s[0]
	var pc = s[1]
	var t = s[2]
	_magic(w, pc, ["hearthglow", "mend", "firebolt"], 4.0)
	for sk in defs.listed("skills"):
		pc.skills[sk] = maxf(3.0, float(pc.skills.get(sk, 0.0)))
	var rows := Tutor.options(w, defs, pc, t)
	var keys := _keys(rows)
	for o in rows:
		var key := String(o[0])
		if String(o[1]).to_lower().find("already") >= 0 or String(o[2]).to_lower().find("already") >= 0:
			return "an 'already knows' row: %s" % [o]
		if not Tutor.lacks(w, defs, t, key):
			return "offered what they have: %s" % key
	if not "skill:magic" in keys or keys[0] != "skill:magic":
		return "magic offered first to someone without it: %s" % [keys.slice(0, 3)]
	# 0.91 (the designer: no buttons to teach spells after magic): a spell they could learn once they
	# know magic is shown, greyed, "Once they know magic." (never one that can be taken now)
	if rows.any(func(o): return String(o[0]).begins_with("spell:") and String(o[2]) != "Once they know magic."):
		return "spells offered to someone without magic"
	for sk in t.skills:
		if float(t.skills[sk]) >= 1.0 and ("skill:" + sk) in keys:
			return "offered %s they have" % sk
	if not keys.any(func(k): return k.begins_with("plan:")):
		print("  (no plan the player knows that they lack)")
	# with magic, the spells they could take on; never the dark art unless the player has it
	t.skills["magic"] = 1.0
	keys = _keys(Tutor.options(w, defs, pc, t))
	if "skill:magic" in keys:
		return "magic offered to someone who has it"
	if not "spell:hearthglow" in keys or not "spell:firebolt" in keys:
		return "spells offered once they know magic: %s" % [keys]
	if keys.any(func(k): return k.begins_with("spell:dark")):
		return "dark magic offered by someone without it"
	Magic.learn(w, defs, t, "hearthglow")
	if "spell:hearthglow" in _keys(Tutor.options(w, defs, pc, t)):
		return "a spell offered to someone who knows it"
	_magic(w, pc, ["dark_art", "raise_thrall"], 4.0)
	rows = Tutor.options(w, defs, pc, t)
	keys = _keys(rows)
	if not "spell:dark_art" in keys:
		return "the dark art offered: %s" % [keys]
	if "spell:raise_thrall" in keys:
		return "raising a thrall offered to someone without the art"
	for o in rows:
		var txt := (String(o[1]) + " " + String(o[2])).to_lower()
		if txt.find("deadly") >= 0 or txt.find(" kill") >= 0 or txt.begins_with("kill"):   # (0.91: the word, not "skill")
			return "dark magic worded as deadly: %s" % [o]
	if String(rows[-1][3]) != "dark":
		return "dark magic last"
	# the player and the dead are offered nothing
	if not Tutor.options(w, defs, pc, pc).is_empty():
		return "offers to oneself"
	return ""


func an_offer_taken_is_a_lesson() -> String:
	var s := _pair(100.0)
	var w: World = s[0]
	var pc = s[1]
	var t = s[2]
	_magic(w, pc, ["hearthglow"], 4.0)
	t.skills["magic"] = 1.0
	var agreed := false
	for i in 8:
		t.ai.erase("offered")
		var err := Commands.apply(w, defs, {"type": "offer_teach", "of": t.id, "what": "spell:hearthglow"})
		if err != "":
			return "offer: %s" % err
		if pc.action != null and String(pc.action.type) == "tutor":
			agreed = true
			break
	if not agreed:
		return "an offer to someone who thinks the world of you was never taken"
	var replies := _events(w, "reply")
	if replies.is_empty() or String(replies[-1].data.kind) != "agreed":
		return "an agreed reply"
	if t.action == null or String(t.action.type) != "chat" or int(t.action.with) != pc.id:
		return "the student stands with the player"
	var hours := 0
	while pc.action != null and String(pc.action.type) == "tutor" and hours < 24 * 6:
		w.time += 600
		Tutor.tick(w, defs, pc, 600)
		hours += 1
	if not Magic.knows(t, "hearthglow"):
		return "after %d ten-minutes the student hasn't learned it (learning %s)" % [hours, t.learning]
	if pc.action != null:
		return "the lesson ends when it's learned"
	if t.action != null and String(t.action.type) == "chat" and int(t.action.with) == pc.id:
		return "the student goes back to their day"
	var taught := _events(w, "taught").filter(func(ev): return int(ev.who[0]) == pc.id)
	if taught.is_empty() or String(taught[-1].data.get("spell", "")) != "hearthglow":
		return "a taught event with the player as teacher"
	if "spell:hearthglow" in _keys(Tutor.options(w, defs, pc, t)):
		return "still offered once known"
	# a skill: lesson hours land
	var sk := ""
	for k in defs.listed("skills"):
		if not bool(defs.get_def("skills", k).get("taught_gated", false)) and float(t.skills.get(k, 0.0)) < 1.0:
			sk = k
			break
	if sk != "":
		pc.skills[sk] = float(Tutor.TEACH_LEVEL)   # (0.86: level 20 to teach a skill)
		var before := float(t.skills.get(sk, 0.0))
		for i in 8:
			t.ai.erase("offered")
			t.action = null
			Commands.apply(w, defs, {"type": "offer_teach", "of": t.id, "what": "skill:" + sk})
			if pc.action != null:
				break
		if pc.action == null:
			return "a skill offer never taken"
		for i in 6:
			w.time += 600
			Tutor.tick(w, defs, pc, 600)
		if float(t.skills.get(sk, 0.0)) <= before:
			return "an hour of a %s lesson taught nothing" % sk
		# they walk off: it ends
		t.pos = t.pos + Vector2i(3, 0)
		w.time += 600
		Tutor.tick(w, defs, pc, 600)
		if pc.action != null:
			return "the lesson ends when the student walks off"
	return ""


func an_offer_refused() -> String:
	var s := _pair(-90.0)
	var w: World = s[0]
	var pc = s[1]
	var t = s[2]
	var sk := ""
	for k in defs.listed("skills"):
		if not bool(defs.get_def("skills", k).get("taught_gated", false)) and float(t.skills.get(k, 0.0)) < 1.0:
			sk = k
			break
	pc.skills[sk] = float(Tutor.TEACH_LEVEL)   # (0.86: level 20 to teach a skill)
	var refused := false
	for i in 20:
		t.ai.erase("offered")
		t.action = null
		pc.action = null
		Commands.apply(w, defs, {"type": "offer_teach", "of": t.id, "what": "skill:" + sk})
		if pc.action == null:
			refused = true
			break
	if not refused:
		return "someone who can't stand you took twenty offers"
	var replies := _events(w, "reply")
	if String(replies[-1].data.kind) != "declined":
		return "a declined reply"
	var row: Array = Tutor.options(w, defs, pc, t).filter(func(o): return String(o[0]) == "skill:" + sk)
	if row.is_empty() or String(row[0][2]).find("said no") < 0:
		return "not asked the same again today: %s" % [row]
	var err := Commands.apply(w, defs, {"type": "offer_teach", "of": t.id, "what": "skill:" + sk})
	if err.find("said no") < 0:
		return "the command refuses it too: '%s'" % err
	w.time += Tutor.OFFER_REST
	row = Tutor.options(w, defs, pc, t).filter(func(o): return String(o[0]) == "skill:" + sk)
	if String(row[0][2]) != "":
		return "a day on it can be offered again"
	# a spell's price only from someone trusted
	_magic(w, pc, ["hearthglow"], 4.0)
	t.skills["magic"] = 1.0
	w.opinions[Vector2i(t.id, pc.id)] = 20.0
	row = Tutor.options(w, defs, pc, t).filter(func(o): return String(o[0]) == "spell:hearthglow")
	if row.is_empty() or String(row[0][2]).find("trust") < 0:
		return "a spell offer needs trust: %s" % [row]
	return ""


func dark_magic_refused_is_remembered() -> String:
	var s := _pair(80.0)
	var w: World = s[0]
	var pc = s[1]
	var t = s[2]
	_magic(w, pc, ["dark_art"], 4.0)
	t.skills["magic"] = 1.0
	t.ai[Gods.KEY] = {"g": "quiet", "f": 0}
	var before := Social.opinion(w, t.id, pc.id)
	var err := Commands.apply(w, defs, {"type": "offer_teach", "of": t.id, "what": "spell:dark_art"})
	if err != "":
		return "offer: %s" % err
	if pc.action != null:
		return "a follower of the Quiet took the dark art"
	var after := Social.opinion(w, t.id, pc.id)
	if before - after < Tutor.DARK_SPURN - 0.01:
		return "regard %.0f -> %.0f (want a drop of %d)" % [before, after, int(Tutor.DARK_SPURN)]
	if not t.ai.has("spurned_dark"):
		return "remembered"
	if w.events.filter(func(ev): return ev.kind == "spurned_dark").is_empty():
		return "in the history"
	var ev: Dictionary = _events(w, "spurned_dark")[-1]
	if EventText.sentence(ev, w, defs).find("hollow magic") < 0:
		return "said: %s" % EventText.sentence(ev, w, defs)
	var row: Array = Tutor.options(w, defs, pc, t).filter(func(o): return String(o[0]) == "spell:dark_art")
	if row.is_empty() or String(row[0][2]).find("nothing of the hollow") < 0:
		return "the row says they won't hear of it: %s" % [row]
	if Commands.apply(w, defs, {"type": "offer_teach", "of": t.id, "what": "spell:dark_art"}) == "":
		return "offered again after a refusal"
	print("  a follower of the Quiet: regard %.0f -> %.0f" % [before, after])
	return ""


func dark_magic_can_be_taken() -> String:
	var took := 0
	var refused := 0
	for s in 16:
		var p := _pair(90.0, 400 + s)
		var w: World = p[0]
		var pc = p[1]
		var t = p[2]
		_magic(w, pc, ["dark_art"], 4.0)
		t.skills["magic"] = 1.0
		Commands.apply(w, defs, {"type": "offer_teach", "of": t.id, "what": "spell:dark_art"})
		if pc.action != null and String(pc.action.type) == "tutor":
			took += 1
		elif t.ai.has("spurned_dark"):
			refused += 1
	print("  the dark art offered at regard 90, 16 worlds: %d took it, %d recoiled" % [took, refused])
	if took == 0 or refused == 0:
		return "some take it, some refuse (%d, %d)" % [took, refused]
	return ""


# --- saves -----------------------------------------------------------------------------------

func it_saves_and_loads() -> String:
	var s := _pair(100.0)
	var w: World = s[0]
	var pc = s[1]
	var t = s[2]
	_magic(w, pc, ["hearthglow", "firebolt"], 4.0)
	_mods(pc, "firebolt", ["smoulder", "kindling"])
	Magic.set_cool(pc, "firebolt", 5)
	pc.ai[Magic.FREE] = {"firebolt": 1}
	t.ai["spurned_dark"] = 1
	t.ai["offered"] = {"skill:magic": w.time}
	t.skills["magic"] = 1.0
	for i in 8:
		t.ai.erase("offered")
		Commands.apply(w, defs, {"type": "offer_teach", "of": t.id, "what": "spell:hearthglow"})
		if pc.action != null:
			break
	if pc.action == null:
		return "no lesson under way to save"
	w.time += 600
	Tutor.tick(w, defs, pc, 600)
	var d1 := Codec.to_dict(w, defs, "check")
	var back: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(d1)), defs)
	if back.world == null:
		return "reload: %s" % back.error
	var w2: World = back.world
	var pc2 = w2.pc_entity()
	var t2 = w2.entities[t.id]
	for k in [Magic.XP, Magic.MODS, Magic.COOL, Magic.FREE]:
		if str(pc.ai.get(k)) != str(pc2.ai.get(k)):
			return "%s: %s vs %s" % [k, pc.ai.get(k), pc2.ai.get(k)]
	if not (pc2.ai[Magic.MODS]["firebolt"] is int) or not (pc2.ai[Magic.COOL]["firebolt"] is int):
		return "whole numbers come back whole"
	if str(t.ai.get("spurned_dark")) != str(t2.ai.get("spurned_dark")):
		return "the dark refusal is forgotten"
	if pc2.action == null or String(pc2.action.type) != "tutor" or int(pc2.action.c.left) != int(pc.action.c.left) or int(pc2.action.student) != t.id \
			or String(pc2.action.key) != String(pc.action.key):
		return "the lesson under way: %s" % [pc2.action]
	var d2 := Codec.to_dict(w2, defs, "check")   # (a loaded world against its own reload: a chat's ids come back as floats, as ever)
	d1 = Codec.to_dict(Codec.from_dict(JSON.parse_string(Codec.to_json(d2)), defs).world, defs, "check")
	d1.erase("saved_at_utc")
	d2.erase("saved_at_utc")
	if Codec.to_json(d1) != Codec.to_json(d2):
		var j1 := Codec.to_json(d1)
		var j2 := Codec.to_json(d2)
		var at := 0
		while at < mini(j1.length(), j2.length()) and j1[at] == j2[at]:
			at += 1
		return "a second save differs at %d: ...%s... vs ...%s..." % [at, j1.substr(maxi(0, at - 200), 300), j2.substr(maxi(0, at - 200), 300)]
	w2._defs = defs
	for i in 60:
		w2.time += 600
		Tutor.tick(w2, defs, pc2, 600)
		if pc2.action == null:
			break
	if not Magic.knows(t2, "hearthglow"):
		return "the lesson goes on after loading"
	return ""


func older_worlds_start_with_xp() -> String:
	var w := _peopled()
	var hs = w.entities[w.homestead]
	var casters := []
	for e in w.living_people():
		if e.skills.has("magic") and not e.spells.is_empty():
			casters.append(e)
	if casters.is_empty():
		return "the map has no caster"
	for e in casters:
		if Magic.xp_of(e, String(Magic.known(e)[0])) <= 0 and float(e.skills.magic) >= 1.0:
			return "a new world's caster %s starts with XP" % e.name
	# an older world: no stamp, no XP
	hs.ai.erase(Magic.SEEDED)
	for e in w.living_people():
		_bare(e)
	var back: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "check"))), defs)
	if back.world == null:
		return "reload: %s" % back.error
	var w2: World = back.world
	var given := 0
	for e in casters:
		var e2 = w2.entities[e.id]
		var lvl := float(e2.skills.get("magic", 0.0))
		for sp in Magic.known(e2):
			var want := roundi(lvl * float(defs.config.spellcraft.per_level))
			if Magic.xp_of(e2, sp) != want:
				return "%s's %s: XP %d (magic %.1f -> want %d)" % [e2.name, sp, Magic.xp_of(e2, sp), lvl, want]
			if want >= Magic.threshold(defs, 1) and Magic.mods_of(defs, e2, sp).is_empty():
				return "%s's %s has the XP for a modifier and none" % [e2.name, sp]
		given += 1
	if _events(w2, "spell_grew").size() != _events(w, "spell_grew").size():
		return "seeding is quiet (no spell_grew events)"
	# once: a second load gives the same
	var again: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w2, defs, "check"))), defs)
	for e in casters:
		if str(again.world.entities[e.id].ai.get(Magic.XP)) != str(w2.entities[e.id].ai.get(Magic.XP)):
			return "seeded twice"
	print("  %d map caster(s) given XP on load" % given)
	return ""


func on_the_playtest_world() -> String:
	if playtest == "":
		return ""   # (no world given)
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read %s" % playtest
	var raw = JSON.parse_string(f.get_as_text())
	var d := Codec.from_dict(raw, defs)
	if d.world == null:
		return str(d.error)
	var w: World = d.world
	w._defs = defs
	var casters := 0
	var grown := 0
	for e in w.living_people():
		if e.kind != "person" or not e.skills.has("magic") or e.spells.is_empty():
			continue
		var any := false
		for sp in Magic.known(e):
			if Magic.xp_of(e, sp) > 0 or float(e.skills.magic) < 1.0 / float(defs.config.spellcraft.per_level):
				any = true
			grown += Magic.mods_of(defs, e, sp).size()
		if not any:
			return "%s knows magic and spells and has no XP" % e.name
		casters += 1
	var pc = w.pc_entity()
	var offers := 0
	for e in w.living_people():
		if e.kind == "person" and e.id != pc.id and pc.pos != null and e.pos != null and (e.pos - pc.pos).length() < 40:
			offers += Tutor.options(w, defs, pc, e).size()
	print("  (the playtest world: %d casters seeded, %d modifiers between them; %d offers to those near the player)" % [casters, grown, offers])
	var again := Codec.from_dict(Codec.to_dict(w, defs, "check"), defs)
	for e in w.living_people():
		if str(again.world.entities[e.id].ai.get(Magic.XP)) != str(e.ai.get(Magic.XP)):
			return "seeded again on a second load"
	return ""
