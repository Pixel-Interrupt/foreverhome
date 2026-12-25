extends SceneTree
## 0.64: counterspells and auras (sim/systems/magic.gd; playtest: "counterspells, auras,
## enchantments, all sorts of cool shit like that"). Unweave (a hostile cast within 6 tiles in a
## fight turned, paid in full), Dispel (what stands on someone ends; a thrall's binding breaks),
## Lay to rest (the undead go down; the land eases), the auras Bulwark, Steadfast and Dread (held,
## paid by the hour, strain by the hour), the hermit teaching them past a magic minimum, Lay to rest
## from ruins only, band casters against casting villages, the off-screen clash.
## tests/test_spell064.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n";
## `--measure` prints the numbers the CLAUDE.md section quotes.
##   godot --headless --path game --script res://tools/check_spell064.gd [-- --measure] [only names...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Undead := preload("res://sim/systems/undead.gd")
const Ruins := preload("res://sim/systems/ruins.gd")
const Breaks := preload("res://sim/systems/breaks.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Story := preload("res://sim/systems/story.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Work := preload("res://sim/systems/work.gd")
const Places := preload("res://sim/systems/places.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Duel := preload("res://tools/duel_lib.gd")

const NEW_TAUGHT := ["unweave", "dispel", "bulwark", "steadfast", "dread"]

var defs: Defs
var measure := false


func _initialize() -> void:
	measure = "--measure" in OS.get_cmdline_user_args()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := Array(OS.get_cmdline_user_args()).filter(func(a): return not String(a).begins_with("--"))
	var failed := 0
	for name in ["the_data_holds_together", "the_hermit_teaches_them_further_on", "lay_to_rest_is_found_in_ruins",
			"an_unweaving_turns_a_cast", "the_odds_follow_the_magic", "no_cascade_and_only_foes",
			"the_player_unweaves_by_stance", "a_band_brings_a_caster", "a_raid_with_casters_on_both_sides",
			"dispel_ends_what_stands", "dispel_breaks_a_thrall", "dispel_hooks_are_read",
			"lay_to_rest_puts_the_dead_down", "an_aura_is_held_and_paid", "an_aura_drops",
			"bulwark_adds_armour_to_the_cap", "steadfast_and_dread_on_nerve", "steadfast_holds_off_a_break",
			"dread_turns_the_wild", "villagers_hold_auras_in_a_fight", "the_clash_counts_auras",
			"a_world_with_auras_survives_a_save"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	return Duel.world(defs, p_seed)


## A world with the map's people in it (Duel's has the player alone).
func _peopled(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w.checks = true
	return w


func _hermit(w: World):
	for e in Places.members(w, "hermitage"):
		if e.kind == "person" and e.alive:
			return e
	return null


func _full(e) -> void:
	for n in defs.ids("needs"):
		e.needs[n] = 100.0


func _magic(w: World, e, spells: Array, level := 1.0) -> void:
	e.skills["magic"] = maxf(level, float(e.skills.get("magic", 0.0)))
	for sp in spells:
		if not Magic.knows(e, sp):
			Magic.learn(w, defs, e, sp)


func _person(w: World, name: String, at: Vector2i, intent := "defensive", method := "melee"):
	var e = Duel.person(w, defs, name, at, [], intent, method)
	e.attributes["willpower"] = 30
	return e


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind and int(ev.t) >= since)


## 0.82: a spell's XP, modifiers, cooldowns and a free next cast taken away (checks that measure one
## spell's own odds or price over many casts).
func _ungrown(e) -> void:
	for k in [Magic.XP, Magic.MODS, Magic.COOL, Magic.FREE]:
		e.ai.erase(k)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


## Two in a fight in the wild: `a` (hostile, a firebolt) going for `b`.
func _duel(p_seed := 7) -> Array:
	var w := _world(p_seed)
	var at := Duel.wild_tile(w, w.pc_entity().pos, 20, 4)
	var a = _person(w, "Ash", at, "aggressive", "magic")
	var b = _person(w, "Birch", at + Vector2i(3, 0), "protect", "melee")
	a.hostile = true
	_magic(w, a, ["firebolt"], 1.0)
	Combat.engage(w, defs, a, b)
	return [w, a, b]


## An open tile in the homestead's land (outside its area, within its reach): casting there strains it.
func _near_home(w: World) -> Vector2i:
	var area: Rect2i = Places.area(w, Places.home_id(w, w.pc_entity()))
	return Duel.wild_tile(w, area.get_center(), 2, 3)


## The player stood on an open tile in the wilds, out of bed and doing nothing.
func _out(w: World, e, at := Vector2i(-1, -1)) -> Vector2i:
	if at.x < 0:
		at = Duel.wild_tile(w, e.pos, 20, 4)
	e.pos = at
	e.bed = null
	e.action = null
	e.combat = {}
	return at


# --- the data and learning -------------------------------------------------------------------

func the_data_holds_together() -> String:
	for sp in NEW_TAUGHT + ["lay_to_rest"]:
		if not defs.has("spells", sp):
			return "no spell %s" % sp
		if Magic.min_magic(defs, sp) <= 0:
			return "%s has no magic minimum" % sp
		if defs.get_def("spells", sp).get("experiment", false):
			return "%s can be worked out alone" % sp
	for sp in ["bulwark", "steadfast", "dread"]:
		if String(defs.get_def("spells", sp).effect.type) != "aura":
			return "%s isn't an aura" % sp
	if Magic.min_magic(defs, "firebolt") != 0 or Magic.min_magic(defs, "ward") != 0:
		return "the basic spells ask a magic minimum"
	var herm: Array = defs.config.mapgen.hermitage.spells
	for sp in NEW_TAUGHT:
		if not sp in herm:
			return "the made map's hermit lacks %s" % sp
	if "lay_to_rest" in herm:
		return "the hermit teaches Lay to rest"
	var maud = _hermit(_peopled())
	if maud == null:
		return "no hermit"
	for sp in NEW_TAUGHT:
		if not Magic.knows(maud, sp):
			return "Maud doesn't know %s" % sp
	if Magic.knows(maud, "lay_to_rest"):
		return "Maud knows Lay to rest"
	if int(float(maud.skills.get("magic", 0))) < Magic.min_magic(defs, "bulwark"):
		return "Maud is below her own spells' minimum"
	return ""


func the_hermit_teaches_them_further_on() -> String:
	var w := _peopled()
	var pc := w.pc_entity()
	_magic(w, pc, ["ward", "calm"], 1.0)
	var why := Magic.can_learn(defs, pc, "unweave")
	if not why.contains("magic 3"):
		return "magic 1 may learn Unweave: '%s'" % why
	if Magic.can_learn(defs, pc, "dispel").find("magic 2") < 0:
		return "magic 1 may learn Dispel"
	pc.skills["magic"] = 3.2
	if Magic.can_learn(defs, pc, "unweave") != "" or Magic.can_learn(defs, pc, "steadfast") != "":
		return "magic 3 can't learn Unweave or Steadfast: '%s'" % Magic.can_learn(defs, pc, "unweave")
	if Magic.can_learn(defs, pc, "bulwark") == "":
		return "magic 3 may learn Bulwark (4)"
	pc.skills["magic"] = 0.0
	pc.skills.erase("magic")
	# an older world: Maud without the new spells gets them on load (populate_map), the made map's too
	var maud = _hermit(w)
	if maud == null:
		return "no hermit"
	for sp in NEW_TAUGHT:
		maud.spells.erase(sp)
	var meta: Dictionary = w.map_meta()
	for mp in meta.people:
		if String(mp.name) == String(maud.name):
			var keep: Array = mp.spells.duplicate()
			mp.spells = mp.spells.filter(func(s): return not s in NEW_TAUGHT)
			Magic.populate_map(w, defs)
			mp.spells = keep
	for sp in NEW_TAUGHT:
		if not Magic.knows(maud, sp):
			return "an older world's Maud didn't learn %s on load" % sp
	return ""


func lay_to_rest_is_found_in_ruins() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var finds: Array = defs.get_def("structures", "ruin").finds
	if not finds.any(func(f): return String(f.what) == "spell" and "lay_to_rest" in f.get("spells", [])):
		return "no ruin writes Lay to rest"
	for p in w.map_meta().people:
		if "lay_to_rest" in p.get("spells", []):
			return "%s knows Lay to rest on the map" % p.name
	_magic(w, pc, [], 1.0)
	var r: Dictionary = {}
	for s in w.structures:
		if s.type == "ruin":
			r = s
			break
	if r.is_empty():
		return "no ruin"
	var spot := Vector2i(-1, -1)
	for dy in range(-2, 5):
		for dx in range(-2, 5):
			var q := Vector2i(int(r.pos[0]) + dx, int(r.pos[1]) + dy)
			if spot.x < 0 and w.map.walkable(q) and w.structure_at(q) == null:
				pc.pos = q
				if Ruins.beside(w, defs, pc) != null:
					spot = q
	if spot.x < 0:
		return "nowhere beside the ruin"
	pc.pos = spot
	pc.bed = null
	pc.action = null
	# 0.69.1: a ruin's spell is a scroll (systems/calligraphy.gd), never learned on the spot; Lay to
	# rest's can't be read below the magic it asks, and can at it
	var learned := 0
	var beyond := 0
	var key := "spell:lay_to_rest"
	for i in 400:
		r.erase("searched")
		pc.spells.erase("lay_to_rest")
		pc.skills["magic"] = 1.0 if i % 2 == 0 else 2.0
		var n0 := w.events.size()
		pc.hp = pc.hp_max
		pc.injuries = []
		Ruins.search(w, defs, pc)
		for ev in w.events.slice(n0):
			if ev.kind == "searched_ruin" and String(ev.data.get("spell", "")) == "lay_to_rest":
				if String(ev.data.get("what", "")) != "scroll" or pc.spells.has("lay_to_rest"):
					return "Lay to rest found as a scroll, not learned: %s" % [ev.data]
				var why := Commands.apply(w, defs, {"type": "read", "item": "spell_scroll", "plan": key})
				if i % 2 == 0:
					if why == "" or pc.spells.has("lay_to_rest"):
						return "read Lay to rest at magic 1"
					beyond += 1
				elif why == "" and pc.spells.has("lay_to_rest"):
					learned += 1
				else:
					return "read at magic 2: %s" % why
		for st in pc.inventory.duplicate():   # (what isn't read, put by)
			if String(st.item) == "spell_scroll":
				var got := Inventory.take(pc.inventory, "spell_scroll", int(st.qty), Inventory.LOWEST, null, Inventory.plan_of(st))
				w.ledger_change("spell_scroll", -int(got.qty))
	if learned == 0 or beyond == 0:
		return "in 400 searches: learned %d, beyond magic %d" % [learned, beyond]
	if measure:
		print("  ruins: Lay to rest read %d times in 200 searches at magic 2, beyond magic %d in 200 at magic 1" % [learned, beyond])
	return ""


# --- unweaving -------------------------------------------------------------------------------

func an_unweaving_turns_a_cast() -> String:
	var s := _duel()
	var w: World = s[0]
	var a = s[1]
	var b = s[2]
	_magic(w, b, ["ward", "unweave"], 3.0)
	b.skills["magic"] = 20.0   # out-magicked: the most it takes
	var took := 0
	var tries := 200
	var warmth_paid := 0.0
	var rest_paid := 0.0
	for i in tries:
		_full(a)
		_full(b)
		_ungrown(a)   # (0.82: growth and cooldowns kept out of the measure)
		_ungrown(b)
		b.ai.erase("unwove_at")
		var ok := Magic.pay(w, defs, a, "firebolt", b.id)
		warmth_paid += 100.0 - float(a.needs.warmth)
		rest_paid += 100.0 - float(b.needs.rest)
		if not ok:
			took += 1
	var rate := float(took) / tries
	if rate < 0.75 or rate > 0.95:
		return "out-magicked by 19, %d of %d turned (want ~85%%)" % [took, tries]
	var price := float(Magic.costs(defs, "firebolt", a)[0].drain)   # (0.68: the data's price, 15; it was 25)
	if absf(warmth_paid / tries - price) > 0.01:
		return "the turned bolt wasn't paid in full: warmth %.1f a cast (the price %.1f)" % [warmth_paid / tries, price]
	if absf(rest_paid / tries - 15.0) > 0.01:
		return "the unweaver paid rest %.1f a cast (want 15)" % (rest_paid / tries)
	var uw := _events(w, "unwove")
	if uw.size() != tries or uw.filter(func(ev): return int(ev.data.took) == 1).size() != took:
		return "%d unwove events for %d tries, %d took" % [uw.size(), tries, took]
	var casts := _events(w, "cast").filter(func(ev): return ev.data.has("unwoven"))
	if casts.size() != took or not _events(w, "cast_awry").is_empty():
		return "%d casts marked unwoven for %d turned; %d cast_awry" % [casts.size(), took, _events(w, "cast_awry").size()]
	# a strike's time between unweavings each
	_full(b)
	Magic.pay(w, defs, a, "firebolt", b.id)
	var n := _events(w, "unwove").size()
	Magic.pay(w, defs, a, "firebolt", b.id)
	if _events(w, "unwove").size() != n:
		return "unwove twice in one strike's time"
	# in a fight: Combat's bolt that is turned does no harm
	b.ai.erase("unwove_at")
	b.skills["magic"] = 100.0
	b.hp_max = 100
	b.hp = 100
	var hp0 := int(b.hp)
	var hits := 0
	for i in 40:
		_full(a)
		_full(b)
		b.ai.erase("unwove_at")
		_ungrown(a)   # (0.82: no cooldown between these bolts: each one is the measure)
		b.hp = hp0
		var r: Dictionary = Combat.attack(w, defs, a, b)
		if int(r.damage) > 0:
			hits += 1
	if hits > 12:
		return "bolts through an unweaver who out-magicks by 99: %d of 40 hit" % hits
	return _problems(w)


func the_odds_follow_the_magic() -> String:
	var out := PackedStringArray()
	for diff in [-10, -5, 0, 5, 10]:
		var s := _duel(11)
		var w: World = s[0]
		var a = s[1]
		var b = s[2]
		_magic(w, b, ["ward", "unweave"], 3.0)
		a.skills["magic"] = 10.0
		b.skills["magic"] = 10.0 + diff
		var want: float = Magic.unweave_chance(defs, b, a)
		var exp: float = clampf(0.45 + 0.04 * diff, 0.1, 0.85)
		if absf(want - exp) > 1e-6:
			return "chance at %+d: %.3f, want %.3f" % [diff, want, exp]
		var took := 0
		for i in 400:
			_full(a)
			_full(b)
			b.ai.erase("unwove_at")
			b.skills["magic"] = 10.0 + diff   # (casting practises it)
			a.skills["magic"] = 10.0
			if not Magic.pay(w, defs, a, "firebolt", b.id):
				took += 1
		var rate := float(took) / 400.0
		if absf(rate - exp) > 0.08:
			return "at %+d: %d of 400 (%.2f, want %.2f)" % [diff, took, rate, exp]
		out.append("%+d: %d%%" % [diff, roundi(rate * 100.0)])
	if measure:
		print("  unweave rates by the unweaver's magic over the caster's (400 bolts each): " + ", ".join(out))
	return ""


func no_cascade_and_only_foes() -> String:
	var s := _duel()
	var w: World = s[0]
	var a = s[1]
	var b = s[2]
	_magic(w, a, ["ward", "unweave"], 3.0)
	_magic(w, b, ["ward", "unweave"], 3.0)
	a.skills["magic"] = 50.0
	b.skills["magic"] = 50.0
	for i in 100:
		_full(a)
		_full(b)
		a.ai.erase("unwove_at")
		b.ai.erase("unwove_at")
		Magic.pay(w, defs, a, "firebolt", b.id)
	# b unweaves a's bolts; a never unweaves b's unweaving
	for ev in _events(w, "unwove"):
		if int(ev.who[0]) != b.id or String(ev.data.spell) != "firebolt":
			return "an unweaving was unwoven: %s" % str(ev)
	# a friend beside a caster doesn't turn their cast; nor anyone out of reach, or out of a fight
	var w2 := _world()
	var at := Duel.wild_tile(w2, w2.pc_entity().pos, 20, 4)
	var c = _person(w2, "Cole", at, "protect", "magic")
	var f = _person(w2, "Fern", at + Vector2i(1, 0), "protect", "magic")
	_magic(w2, c, ["ward"], 3.0)
	_magic(w2, f, ["ward", "unweave"], 3.0)
	Magic.cast(w2, defs, c, "ward", c)
	if not _events(w2, "unwove").is_empty():
		return "a friend unwove a ward"
	c.hostile = true   # a foe now, but no fight
	c.ai.erase("ward")
	Magic.cast(w2, defs, c, "ward", c)
	if not _events(w2, "unwove").is_empty():
		return "unwove out of a fight"
	return _problems(w)


func the_player_unweaves_by_stance() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var at := _out(w, pc)
	pc.attributes["willpower"] = 30
	var a = _person(w, "Ash", at + Vector2i(3, 0), "aggressive", "magic")
	a.hostile = true
	_magic(w, a, ["firebolt"], 1.0)
	_magic(w, pc, ["ward", "unweave"], 20.0)
	Combat.engage(w, defs, a, pc)
	var counts := {}
	for st in [["aggressive", "melee", false], ["protect", "melee", false], ["defensive", "magic", false], ["protect", "melee", true]]:
		pc.stance = {"intent": st[0], "method": st[1]}
		if st[2]:
			Commands.apply(w, defs, {"type": "unweave_auto", "who": pc.id, "on": false})
		var n0 := _events(w, "unwove").size()
		for i in 20:
			_full(a)
			_full(pc)
			pc.ai.erase("unwove_at")
			Magic.pay(w, defs, a, "firebolt", pc.id)
		counts["%s/%s/%s" % st] = _events(w, "unwove").size() - n0
	if counts["aggressive/melee/false"] != 0:
		return "Aggressive · Melee unwove: %s" % counts
	if counts["protect/melee/false"] != 20 or counts["defensive/magic/false"] != 20:
		return "Protect or Magic didn't unweave every time: %s" % counts
	if counts["protect/melee/true"] != 0:
		return "unwove with it turned off: %s" % counts
	Commands.apply(w, defs, {"type": "unweave_auto", "who": pc.id, "on": true})
	if pc.ai.has("unweave_off"):
		return "couldn't turn it back on"
	return _problems(w)


func a_band_brings_a_caster() -> String:
	var w := _peopled(5)
	var home := Places.home_id(w, w.pc_entity())
	if not Trouble.casters_against(w, defs, home).is_empty():
		return "a home with no casters is met by one: %s" % Trouble.casters_against(w, defs, home)
	var party := [_person(w, "B0", Vector2i(10, 10)), _person(w, "B1", Vector2i(11, 10))]
	Story._hedge_mage(w, defs, home, party)
	if not party[1].spells.is_empty():
		return "a hedge-mage against nobody who casts"
	for m in Places.members(w, home):
		if m.kind == "person" and m.id != w.pc:
			_magic(w, m, ["firebolt", "ward", "unweave"], 3.0)
			break
	var want := Trouble.casters_against(w, defs, home)
	if not want.has("bolt") or not want.has("unweave"):
		return "a home with an unweaver: %s" % want
	Story._hedge_mage(w, defs, home, party)
	var mage = party[1]
	for sp in ["firebolt", "ward", "unweave"]:
		if not Magic.knows(mage, sp):
			return "the hedge-mage lacks %s: %s" % [sp, mage.spells]
	if not Magic.magic_enough(defs, mage, "unweave") or String(mage.stance.method) != "magic":
		return "the hedge-mage: magic %.1f, %s" % [float(mage.skills.magic), mage.stance]
	if not party[0].spells.is_empty():
		return "the band's first is a mage too"
	return ""


## A band of four with a hedge-mage against a household of three, one a caster who unweaves:
## who unweaves whom, how often, and what it costs (the measure for the CLAUDE.md section).
func a_raid_with_casters_on_both_sides() -> String:
	var totals := {"bolts": 0, "unwove": 0, "took": 0, "house_alive": 0, "auras": 0, "band_left": 0}
	for p_seed in [3, 4, 5, 6]:
		var w := _world(p_seed)
		var at := Duel.wild_tile(w, w.pc_entity().pos, 20, 6)
		var house := []
		for i in 3:
			var h = _person(w, "House%d" % i, at + Vector2i(0, i - 1), "protect", "melee")
			Inventory.add(h.inventory, "spear", 1)
			w.ledger_change("spear", 1)
			house.append(h)
		_magic(w, house[0], ["firebolt", "ward", "unweave", "calm", "steadfast"], 4.0)
		house[0].stance = {"intent": "protect", "method": "magic"}
		var band := []
		for i in 4:
			var b = _person(w, "Band%d" % i, at + Vector2i(6, i - 2), "aggressive", "melee")
			Inventory.add(b.inventory, "club", 1)
			w.ledger_change("club", 1)
			b.hostile = true
			band.append(b)
		_magic(w, band[1], ["firebolt", "ward", "unweave"], 3.0)
		band[1].stance = {"intent": "aggressive", "method": "magic"}
		for b in band:
			Combat.engage(w, defs, b, house[mini(2, band.find(b))])
		var t0 := w.time
		Duel.until_over(w, defs, 60)
		totals.bolts += _events(w, "cast", t0).filter(func(ev): return String(ev.data.spell) == "firebolt").size()
		var uw := _events(w, "unwove", t0)
		totals.unwove += uw.size()
		totals.took += uw.filter(func(ev): return int(ev.data.took) == 1).size()
		totals.auras += _events(w, "aura_raised", t0).size()
		totals.house_alive += house.filter(func(h): return h.alive).size()
		totals.band_left += band.filter(func(b): return b.alive).size()
		var p := _problems(w)
		if p != "":
			return p
	if totals.unwove == 0:
		return "no unweaving in four raids with casters on both sides: %s" % totals
	if totals.auras == 0:
		return "the caring caster held no aura: %s" % totals
	if measure:
		print("  four raids (household of 3, one a magic-4 caster with Unweave and Steadfast; band of 4 with a magic-3 hedge-mage): %s" % totals)
	return ""


# --- dispel ----------------------------------------------------------------------------------

func dispel_ends_what_stands() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_magic(w, pc, ["ward", "dispel", "hearthglow", "glimmer", "keep", "bulwark"], 5.0)
	_out(w, pc)
	var friend = _person(w, "Fern", pc.pos + Vector2i(1, 0))
	_full(pc)
	if Magic.can_cast(w, defs, pc, "dispel", friend) == "":
		return "dispel offered with nothing to end"
	Magic.cast(w, defs, pc, "ward", friend)
	_full(pc)
	Magic.cast(w, defs, pc, "bulwark", pc)
	_full(pc)
	Magic.cast(w, defs, pc, "hearthglow", pc)
	_full(pc)
	Magic.cast(w, defs, pc, "glimmer", pc)
	_full(pc)
	Inventory.add(pc.inventory, "dried_berries", 1)
	w.ledger_change("dried_berries", 1)
	Magic.cast(w, defs, pc, "keep", pc)
	_full(pc)
	var on_me := Magic.dispel_on(w, defs, pc, pc, false)
	if on_me.size() < 4:
		return "on the caster: %s" % on_me
	if Commands.apply(w, defs, {"type": "cast", "who": pc.id, "spell": "dispel", "target": friend.id}) != "":
		return "couldn't dispel the friend's ward"
	if Magic.warded(w, friend):
		return "the ward stands"
	_full(pc)
	Commands.apply(w, defs, {"type": "cast", "who": pc.id, "spell": "dispel"})
	if Magic.aura_of(pc) != "" or Magic.glowing(w, pc) or pc.ai.has("light") or Magic.keeping(w, pc):
		return "still on the caster: %s" % Magic.dispel_on(w, defs, pc, pc, false)
	var ev: Array = _events(w, "dispelled")
	if ev.size() != 2 or ev[1].data.ended.size() < 4:
		return "dispelled events: %s" % str(ev)
	# a calmed animal
	var goat = Animals.spawn_at(w, defs, "deer", pc.pos + Vector2i(0, 1))
	goat.ai["calmed_until"] = w.time + 3600
	_full(pc)
	if Magic.cast(w, defs, pc, "dispel", goat) != "" or Magic.calmed(w, goat):
		return "a calming stands on the beast"
	return _problems(w)


func dispel_breaks_a_thrall() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_magic(w, pc, ["ward", "dispel"], 3.0)
	_out(w, pc)
	var dark = _person(w, "Mort", pc.pos + Vector2i(2, 0))
	var body = _person(w, "Body", pc.pos + Vector2i(1, 0))
	Needs.die(w, defs, body, "wounds")
	Undead.raise(w, defs, dark, body, "raise_thrall")
	if Undead.master_of(w, body) == null:
		return "not bound"
	_full(pc)
	var why := Magic.cast(w, defs, pc, "dispel", body)
	if why != "":
		return "can't dispel the thrall: %s" % why
	if Undead.master_of(w, body) != null or not body.hostile:
		return "the binding stands (hostile %s)" % body.hostile
	if _events(w, "thrall_turned").is_empty():
		return "no thrall_turned"
	return _problems(w)


func dispel_hooks_are_read() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_magic(w, pc, ["ward", "dispel"], 3.0)
	var seen := []
	var hook := func(_w, _d, _caster, target, do_it: bool) -> Array:
		if target.ai.has("test_enchant"):
			if do_it:
				target.ai.erase("test_enchant")
				seen.append(target.id)
			return ["an enchantment"]
		return []
	Magic.dispel_hooks.append(hook)
	pc.ai["test_enchant"] = 1
	var words := Magic.dispel_on(w, defs, pc, pc, false)
	var why := Magic.cast(w, defs, pc, "dispel", pc)
	Magic.dispel_hooks.erase(hook)
	if not "an enchantment" in words or why != "" or pc.ai.has("test_enchant") or seen != [pc.id]:
		return "the hook: words %s, why '%s', seen %s" % [words, why, seen]
	return ""


# --- lay to rest -----------------------------------------------------------------------------

func _risen(w: World, at: Vector2i, restless: bool):
	var g = _person(w, "Risen", at)
	g.hostile = true
	g.ai = {"undead": {"master": -1, "since": w.time, "spell": ""}}
	if restless:
		g.ai["restless"] = {"place": "", "grave": -1}
	return g


func lay_to_rest_puts_the_dead_down() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_magic(w, pc, ["lay_to_rest"], 2.0)
	_out(w, pc, _near_home(w))
	var place := Strain.place_of(w, defs, pc)
	if place == "":
		return "not in a place's land"
	if Magic.can_cast(w, defs, pc, "lay_to_rest", pc) == "":
		return "offered with no undead near"
	var laid := {"restless": 0, "guardian": 0}
	var n := 200
	for kind in ["restless", "guardian"]:
		for i in n:
			var u = _risen(w, pc.pos + Vector2i(2, 0), kind == "restless")
			_full(pc)
			pc.skills["magic"] = 2.0
			_ungrown(pc)   # (0.82: the spell's growth kept out of the measure)
			Magic.cast(w, defs, pc, "lay_to_rest", pc)
			if not w.entities.has(u.id) or not u.alive:
				laid[kind] += 1
			if w.entities.has(u.id) and u.alive:
				Animals.remove(w, u)
	var lvl := Work.effective_level(defs, 2.0)
	var want_r := 0.85 + 0.02 * lvl
	var want_g := 0.5 + 0.02 * lvl
	if absf(float(laid.restless) / n - want_r) > 0.08 or absf(float(laid.guardian) / n - want_g) > 0.1:
		return "laid %s of %d each (want %.2f / %.2f)" % [laid, n, want_r, want_g]
	# it puts no strain on the land, and eases it where the dead went down
	var pe = w.entities[int(w.place_ids[place])]
	pe.ai["strain"] = 10000
	var u2 = _risen(w, pc.pos + Vector2i(1, 0), true)
	_full(pc)
	var before := Strain.strain_of(w, place)
	for i in 10:
		if u2 == null or not w.entities.has(u2.id):
			break
		_full(pc)
		_ungrown(pc)
		Magic.cast(w, defs, pc, "lay_to_rest", pc)
	var after := Strain.strain_of(w, place)
	if not (after < before and before - after <= 0.4 + 1e-6):
		return "strain %.3f -> %.3f (want a fall of 0.4 at most)" % [before, after]
	if measure:
		print("  lay to rest at magic 2 (%d casts each): restless %d%%, guardians %d%%; the land eased %.2f (a tending: %.2f)" % [n,
				roundi(100.0 * laid.restless / n), roundi(100.0 * laid.guardian / n), before - after, float(defs.config.balance.rite_restores)])
	return _problems(w)


# --- auras -----------------------------------------------------------------------------------

func an_aura_is_held_and_paid() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_out(w, pc, _near_home(w))
	_magic(w, pc, ["ward", "bulwark"], 4.0)
	var place := Strain.place_of(w, defs, pc)
	if place == "":
		return "not in a place's land"
	_full(pc)
	for m in 60:   # an hour without it: rest's own run-down for this caster
		for n in defs.ids("needs"):
			if n != "rest":
				pc.needs[n] = 100.0
		Sim.run(w, defs, 60)
	var rest_rate: float = 100.0 - float(pc.needs.rest)
	_full(pc)
	var s0 := Strain.strain_of(w, place)
	if Commands.apply(w, defs, {"type": "cast", "who": pc.id, "spell": "bulwark"}) != "":
		return "couldn't raise Bulwark"
	if Magic.aura_of(pc) != "bulwark":
		return "not held"
	if Magic.can_cast(w, defs, pc, "bulwark", pc) == "":
		return "can raise it twice"
	var s1 := Strain.strain_of(w, place)
	var r1 := float(pc.needs.rest)
	# three game hours held, the needs kept but rest
	for m in 180:
		for n in defs.ids("needs"):
			if n != "rest":
				pc.needs[n] = 100.0
		Sim.run(w, defs, 60)
	var drained := r1 - float(pc.needs.rest)
	var want := 3.0 * (10.0 + rest_rate)
	if absf(drained - want) > 1.5:
		return "rest down %.1f in 3 h held (want ~%.1f)" % [drained, want]
	var s2 := Strain.strain_of(w, place)
	var per_hour := (s2 - s1) / 3.0
	if absf(per_hour - 0.4) > 0.06:
		return "strain %.3f an hour held (want 0.4); raising %.3f" % [per_hour, s1 - s0]
	if Magic.active_words(w, defs, pc).is_empty() or not Magic.active_words(w, defs, pc)[0].contains("Bulwark"):
		return "not in the active words: %s" % Magic.active_words(w, defs, pc)
	if measure:
		print("  Bulwark held 3 h: rest %.1f an hour with the spell (%.1f of its own), the land %.2f an hour (a firebolt is %.2f once)" % [drained / 3.0, rest_rate, per_hour, Strain.draw_of(defs, "firebolt")])
	if Commands.apply(w, defs, {"type": "drop_aura", "who": pc.id}) != "" or Magic.aura_of(pc) != "":
		return "couldn't drop it"
	if Commands.apply(w, defs, {"type": "drop_aura", "who": pc.id}) == "":
		return "dropped nothing without a word"
	return _problems(w)


func an_aura_drops() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_magic(w, pc, ["ward", "bulwark", "calm", "steadfast"], 4.0)
	_full(pc)
	Magic.cast(w, defs, pc, "bulwark", pc)
	# spent: rest down to its weak stage
	pc.needs["rest"] = 40.1
	Magic.tick(w, defs, pc)
	if Magic.aura_of(pc) != "" or _events(w, "aura_dropped").filter(func(ev): return String(ev.data.why) == "spent").is_empty():
		return "held past the weak stage (rest %.1f)" % float(pc.needs.rest)
	_full(pc)
	Magic.cast(w, defs, pc, "bulwark", pc)
	_full(pc)
	Magic.cast(w, defs, pc, "steadfast", pc)
	if Magic.aura_of(pc) != "steadfast":
		return "a second aura didn't replace the first"
	pc.action = {"type": "sleep", "since": w.time}
	Magic.tick(w, defs, pc)
	if Magic.aura_of(pc) != "":
		return "held asleep"
	pc.action = null
	return _problems(w)


func bulwark_adds_armour_to_the_cap() -> String:
	var s := _duel()
	var w: World = s[0]
	var a = s[1]
	var b = s[2]
	var c = _person(w, "Cole", b.pos + Vector2i(0, 1), "protect", "melee")
	var far = _person(w, "Far", a.pos + Vector2i(-1, -4), "protect", "melee")
	_magic(w, c, ["ward", "bulwark"], 4.0)
	var b0 := Combat.armour_of(defs, b, w)
	var a0 := Combat.armour_of(defs, a, w)
	Magic.cast(w, defs, c, "bulwark", c)
	if Combat.armour_of(defs, b, w) != b0 + 1 or Combat.armour_of(defs, c, w) != Combat.armour_of(defs, c) + 1:
		return "an ally beside: %d -> %d" % [b0, Combat.armour_of(defs, b, w)]
	if Combat.armour_of(defs, far, w) != Combat.armour_of(defs, far):
		return "five tiles off got it"
	if Combat.armour_of(defs, a, w) != a0:
		return "the foe got it"
	for it in ["iron_cap", "hide_cloak", "quilted_jerkin", "shield", "iron_spear"]:
		if defs.has("items", it):
			Inventory.add(b.inventory, it, 1)
			w.ledger_change(it, 1)
	if Combat.armour_of(defs, b, w) > Needs.ARMOUR_MAX:
		return "past the cap: %d" % Combat.armour_of(defs, b, w)
	# spells still go through it
	var hp0 := int(b.hp)
	b.hp = 100
	b.hp_max = 100
	var dmg := 0
	for i in 30:
		_full(a)
		var r := Combat.attack(w, defs, a, b)
		dmg += int(r.damage)
	b.hp = hp0
	if dmg == 0:
		return "bolts don't go through a Bulwark's armour"
	return _problems(w)


func steadfast_and_dread_on_nerve() -> String:
	var s := _duel()
	var w: World = s[0]
	var a = s[1]
	var b = s[2]
	var c = _person(w, "Cole", b.pos + Vector2i(0, 1), "protect", "melee")
	_magic(w, c, ["ward", "calm", "steadfast"], 4.0)
	_magic(w, a, ["ward", "calm", "dread"], 4.0)
	if Magic.aura_nerve(w, defs, b) != 0:
		return "nerve without auras"
	Magic.cast(w, defs, c, "steadfast", c)
	if Magic.aura_nerve(w, defs, b) != 3 or Magic.aura_nerve(w, defs, a) != 0:
		return "Steadfast: friend %d, foe %d" % [Magic.aura_nerve(w, defs, b), Magic.aura_nerve(w, defs, a)]
	_full(a)
	Magic.cast(w, defs, a, "dread", a)
	if Magic.aura_nerve(w, defs, b) != 0 or Magic.aura_nerve(w, defs, c) != 0 or Magic.aura_nerve(w, defs, a) != 0:
		return "both: b %d, c %d, a %d" % [Magic.aura_nerve(w, defs, b), Magic.aura_nerve(w, defs, c), Magic.aura_nerve(w, defs, a)]
	Magic.drop_aura(w, defs, c, "dropped")
	if Magic.aura_nerve(w, defs, b) != -3:
		return "Dread on a foe: %d" % Magic.aura_nerve(w, defs, b)
	# measured: how often a Willpower-10 Protect holds its nerve under each
	var held := {}
	for k in ["none", "steadfast", "dread"]:
		Magic.drop_aura(w, defs, a, "dropped")
		Magic.drop_aura(w, defs, c, "dropped")
		if k == "steadfast":
			c.ai["aura"] = {"spell": "steadfast", "since": w.time, "h": 0}
		elif k == "dread":
			a.ai["aura"] = {"spell": "dread", "since": w.time, "h": 0}
		w.time += 1   # (the holders' memo is a game second's)
		b.attributes["willpower"] = 10
		var n := 0
		for i in 400:
			b.combat.erase("panic")
			b.stance.intent = "protect"
			if Combat.morale_check(w, defs, b):
				n += 1
			b.combat.erase("was")
		held[k] = n
	b.combat.erase("panic")
	if not (held.steadfast > held.none and held.none > held.dread):
		return "nerve held: %s" % held
	if measure:
		print("  a Willpower-10 Protect holds its nerve (of 400): %s" % held)
	return ""


func steadfast_holds_off_a_break() -> String:
	var w := _world()
	var at := Duel.wild_tile(w, w.pc_entity().pos, 20, 4)
	var counts := {}
	for k in ["none", "steadfast"]:
		var v = _person(w, "Low" + k, at + Vector2i(0, 2 if k == "none" else -2))
		var c = _person(w, "Cole" + k, v.pos + Vector2i(1, 0))
		_magic(w, c, ["ward", "calm", "steadfast"], 4.0)
		if k == "steadfast":
			Magic.cast(w, defs, c, "steadfast", c)
		w.time += 1
		var n := 0
		for i in 300:
			for nd in defs.ids("needs"):
				v.needs[nd] = 5.0
			v.in_break = false
			v.break_state = {}
			Breaks.tick(w, defs, v, 3600)
			if v.in_break:
				n += 1
		counts[k] = n
		v.in_break = false
		v.break_state = {}
	if counts.none == 0 or counts.steadfast != 0:
		return "breaks begun in 300 bad hours: %s" % counts
	return ""


func dread_turns_the_wild() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var at := _out(w, pc, Duel.wild_tile(w, pc.pos, 20, 5))
	pc.hp_max = 100
	pc.hp = 100
	pc.attributes["willpower"] = 30
	_magic(w, pc, ["ward", "calm", "dread"], 4.0)
	var wolf = Animals.spawn_at(w, defs, "wolf", at + Vector2i(3, 0))
	wolf.needs["food"] = 20.0
	Combat.engage(w, defs, wolf, pc)
	_full(pc)
	Magic.cast(w, defs, pc, "dread", pc)
	var bites := 0
	for i in 20:
		Sim.run(w, defs, 10)
		_full(pc)
	bites = _events(w, "attacked").filter(func(ev): return int(ev.who[0]) == wolf.id).size()
	if bites > 0 or _events(w, "dreaded").is_empty():
		return "a wolf in Dread bit %d times, dreaded %d" % [bites, _events(w, "dreaded").size()]
	return _problems(w)


func villagers_hold_auras_in_a_fight() -> String:
	var Traits = load("res://sim/systems/traits.gd")
	var out := {}
	for k in ["bold", "caring", "protect"]:
		var s := _duel(9)
		var w: World = s[0]
		var a = s[1]
		var b = s[2]
		_magic(w, b, ["ward", "calm", "bulwark", "steadfast", "dread"], 4.0)
		b.ai["traits"] = ["bold", "steady"] if k == "bold" else (["caring", "curious"] if k == "caring" else ["steady", "curious"])
		b.stance = {"intent": "protect" if k != "bold" else "aggressive", "method": "melee"}
		Combat.engage(w, defs, b, a)
		for i in 6:
			Sim.run(w, defs, 10)
			_full(b)
		out[k] = Magic.aura_of(b)
		Duel.until_over(w, defs, 30)
		if b.alive and Magic.aura_of(b) != "":
			return "%s still held after the fight" % k
		var p := _problems(w)
		if p != "":
			return p
	if out.bold != "dread" or out.caring != "steadfast" or out.protect != "bulwark":
		return "auras by nature: %s" % out
	return ""


func the_clash_counts_auras() -> String:
	var w := _peopled(5)
	var home := Places.home_id(w, w.pc_entity())
	var ds := Trouble.fighters(w, defs, home)
	if ds.is_empty():
		return "no fighters at home"
	var m = ds[0][1]
	_magic(w, m, ["ward", "calm"], 4.0)
	_full(m)
	var t0 := Trouble.night_strength(w, defs, home, true, ds)
	_magic(w, m, ["bulwark", "steadfast"], 4.0)
	_full(m)
	var t1 := Trouble.night_strength(w, defs, home, true, ds)
	if t1 <= t0:
		return "auras added nothing: %.2f -> %.2f" % [t0, t1]
	if measure:
		print("  a home's night strength %.2f -> %.2f when the one who wards knows Bulwark and Steadfast too (%d fighters)" % [t0, t1, ds.size()])
	return ""


func a_world_with_auras_survives_a_save() -> String:
	var w := _world(14)
	var pc := w.pc_entity()
	_magic(w, pc, ["ward", "bulwark", "unweave"], 4.0)
	_full(pc)
	Magic.cast(w, defs, pc, "bulwark", pc)
	Commands.apply(w, defs, {"type": "unweave_auto", "who": pc.id, "on": false})
	Sim.run(w, defs, 3700)
	var d := Codec.to_dict(w, defs, "0.64-check")
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs)
	if r.get("world") == null:
		return "didn't load: %s" % r.get("error", "")
	var w2: World = r.world
	var p2 := w2.pc_entity()
	if Magic.aura_of(p2) != "bulwark" or not p2.ai.has("unweave_off") or int(p2.ai.aura.h) != int(pc.ai.aura.h) or not (p2.ai.aura.since is int):
		return "lost in the save: %s" % str(p2.ai.get("aura", {}))
	Sim.run(w, defs, 600)
	Sim.run(w2, defs, 600)
	if absf(float(pc.needs.rest) - float(p2.needs.rest)) > 1e-6 or Magic.aura_of(p2) != Magic.aura_of(pc):
		return "the reloaded world runs differently: rest %.4f / %.4f" % [float(pc.needs.rest), float(p2.needs.rest)]
	return _problems(w2)
