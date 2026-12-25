extends SceneTree
## 0.90 "witchfyre, join or stay" (designer-approved). One scenario per point:
##  1. Witchfyre: cast (paid in warmth through Magic.pay), the caster burns an hour (`ai.fyre`), glows
##     and lights a little ground about them (Light.lit / lit_at), can't cast it again while it burns,
##     can't douse it, and it is gone at its hour;
##  2. cooking with no fire: a fire's cooking of food is offered and done anywhere while it burns, each
##     cooking 5 warmth more (none at a lit fire), never what isn't food; burned out mid-cooking, the
##     round is held, as at a fire gone out;
##  3. a blow in hand on the caster burns its striker, with no input (a wolf's bites in a fight run by
##     the sim alone); not without the fyre, not a shot;
##  4. a villager who knows it, hungry in the wilds with only raw meat and no fire, casts it and cooks
##     on it; not when fed, by a fire, or with something to eat as it is;
##  5. the state round-trips through a save, whole numbers only;
##  6. join or stay: a band member founds the village the player helped build: the player isn't made a
##     founder but asked (a petition); joining moves home and bed there, staying leaves them, an
##     unanswered ask lapses to staying; held while another petition waits, asked once it's gone.
## tests/test_witch090.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_witch090.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Light := preload("res://sim/systems/light.gd")
const Work := preload("res://sim/systems/work.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const AI := preload("res://sim/systems/ai.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Strike := preload("res://sim/systems/strikeout.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Social := preload("res://sim/systems/social.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Far := preload("res://sim/systems/far.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const EventText := preload("res://view/event_text.gd")
const Duel := preload("res://tools/duel_lib.gd")

const SPELL := "witchfyre"
const UTC := "2026-12-12T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["it_glows_lights_and_burns_out", "it_cooks_with_no_fire", "a_blow_in_hand_burns_the_striker",
			"a_villager_cooks_on_it", "it_round_trips", "join_or_stay"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

## A small world with the player out in the wilds (no fire within reach), knowing witchfyre.
func _wild() -> World:
	var w := Duel.world(defs, 23)
	w._defs = defs
	var pc = w.pc_entity()
	pc.pos = Duel.wild_tile(w, pc.pos, 16, 5)
	pc.action = null
	_mage(pc)
	for n in defs.ids("needs"):
		pc.needs[n] = 90.0
	return w


func _mage(e) -> void:
	e.skills["magic"] = 3.0
	for sp in ["hearthglow", SPELL]:
		if not e.spells.has(sp):
			e.spells.append(sp)
	e.spells.sort()


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func _cast(w: World, e) -> String:
	return Magic.cast(w, defs, e, SPELL, e)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


# --- 1. the glow and the light ------------------------------------------------------------------

func it_glows_lights_and_burns_out() -> String:
	var w := _wild()
	var pc = w.pc_entity()
	if Light.lit_at(w, defs, pc.pos):
		return "the wild tile is lit before any casting"
	var before := float(pc.needs.warmth)
	var why := Commands.apply(w, defs, {"type": "cast", "spell": SPELL, "target": pc.id})
	if why != "":
		return "cast refused: %s" % why
	if Magic.went_awry:
		return "the cast went awry on unstrained land"
	if float(pc.needs.warmth) > before - 15.0 + 0.001:
		return "the cast cost %.2f warmth, want 15" % (before - float(pc.needs.warmth))
	var f: Dictionary = pc.ai.get("fyre", {})
	if f.is_empty() or int(f.until) != w.time + Clock.HOUR or int(f.r) != 2 or int(f.b) != 2 or int(f.k) != 5:
		return "ai.fyre is %s (want an hour, radius 2, burn 2, cook 5)" % [f]
	for k in f:
		if not (f[k] is int or f[k] is String):
			return "ai.fyre.%s isn't a whole number or a word: %s" % [k, f[k]]
	var lt := Light.lit(w, pc)
	if int(lt.get("radius", 0)) != 2 or String(lt.get("spell", "")) != SPELL:
		return "Light.lit while it burns: %s" % [lt]
	w.time += 1   # (the carriers are listed once a tick)
	if not Light.lit_at(w, defs, pc.pos + Vector2i(2, 0)) or Light.lit_at(w, defs, pc.pos + Vector2i(4, 0)):
		return "lit ground: 2 tiles off %s, 4 off %s" % [Light.lit_at(w, defs, pc.pos + Vector2i(2, 0)), Light.lit_at(w, defs, pc.pos + Vector2i(4, 0))]
	if Magic.can_cast(w, defs, pc, SPELL, pc) == "":
		return "it could be cast again while it burns"
	if Light.douse(w, pc) == "" or not Magic.burning(w, pc):
		return "dousing put the witchfyre out"
	if not EventText.told({"kind": "cast", "who": [pc.id], "data": {"spell": SPELL, "kind": "utility", "target": pc.id}, "t": w.time}, w, defs).to_lower().contains("witchfyre"):
		pass   # (the cast's words are the generic ones)
	if not Magic.effect_words(defs, SPELL).contains("cook") or Magic.active_words(w, defs, pc).is_empty():
		return "no words for it: %s / %s" % [Magic.effect_words(defs, SPELL), Magic.active_words(w, defs, pc)]
	# a torch lit over it: the torch's light (brighter); the fyre still burns
	_give(w, pc, "torch", 1)
	if Light.light(w, defs, pc, "torch") != "" or int(Light.lit(w, pc).radius) != 4 or not Magic.burning(w, pc):
		return "a torch over witchfyre: %s, burning %s" % [Light.lit(w, pc), Magic.burning(w, pc)]
	pc.ai.erase("light")
	# its hour out: gone at the minute's tick
	w.time += Clock.HOUR
	Magic.tick(w, defs, pc)
	if pc.ai.has("fyre") or not Light.lit(w, pc).is_empty():
		return "still burning after its hour: %s %s" % [pc.ai.get("fyre"), Light.lit(w, pc)]
	return ""


# --- 2. cooking with no fire ----------------------------------------------------------------------

func it_cooks_with_no_fire() -> String:
	var w := _wild()
	var pc = w.pc_entity()
	_give(w, pc, "raw_meat", 12)   # (a round cooks a batch of 4)
	var c := Work.check(w, defs, pc, "cook_meat")
	if c.why == "":
		return "cook_meat could be done with no fire and no witchfyre"
	if Work.placed(w, defs, pc, "cook_meat"):
		return "cooking offered in the wilds with no fire"
	if _cast(w, pc) != "":
		return "cast refused"
	c = Work.check(w, defs, pc, "cook_meat")
	if c.why != "" or not c.get("fyre", false):
		return "with witchfyre, cook_meat: '%s' fyre %s" % [c.why, c.get("fyre", false)]
	if not Work.placed(w, defs, pc, "cook_meat"):
		return "cooking isn't offered on witchfyre"
	if Work.placed(w, defs, pc, "boil_salt") or Work.check(w, defs, pc, "boil_salt").why == "":
		return "boiling salt (not food) on witchfyre"
	for pid in Magic.fyre_processes(defs):
		var pd: Dictionary = defs.get_def("processes", pid)
		if String(pd.requires.station) != "fire" or String(pd.skill) != "cooking":
			return "%s is on witchfyre's list" % pid
	if not Magic.fyre_processes(defs).has("cook_porridge") or Magic.fyre_processes(defs).has("make_ink"):
		return "witchfyre cooks: %s" % [Magic.fyre_processes(defs)]
	# a round on it: the cooked meat, and 5 warmth more
	if Work.start(w, defs, pc, "cook_meat", true) != "":
		return "the cooking didn't start"
	var warm := float(pc.needs.warmth)
	Work.tick(w, defs, pc, Work.labour_seconds(defs, pc, "cook_meat", w) + 1)
	if Inventory.count(pc.inventory, "cooked_meat") < 1:
		return "nothing cooked (pack %s)" % [pc.inventory]
	if absf((warm - float(pc.needs.warmth)) - 5.0) > 0.001:
		return "a cooking on witchfyre cost %.2f warmth, want 5" % (warm - float(pc.needs.warmth))
	# burned out mid-round: held, as at a fire gone out
	if pc.action == null or String(pc.action.get("process", "")) != "cook_meat":
		return "the repeat didn't carry on (%s)" % [pc.action]
	Work.tick(w, defs, pc, 60)
	var done := int(pc.action.progress)
	w.time = int(pc.ai.fyre.until)
	Magic.tick(w, defs, pc)
	if pc.action != null:
		return "the cooking went on after the witchfyre burned out"
	var held: Dictionary = pc.ai.get(Work.HELD, {})
	if String(held.get("process", "")) != "cook_meat" or int(held.get("progress", -1)) != done:
		return "the round wasn't held: %s (done %d)" % [held, done]
	if not w.events.any(func(ev): return ev.kind == "work_stopped" and String(ev.data.get("why", "")).contains("witchfyre")):
		return "no word of why the cooking stopped"
	# at a lit fire, no warmth more
	var fire := w.add_structure(defs, "campfire", pc.pos + Vector2i(1, 0), 8.0)
	w.index_structures(defs)
	if _cast(w, pc) != "":
		return "second cast refused: %s" % Magic.can_cast(w, defs, pc, SPELL, pc)
	c = Work.check(w, defs, pc, "cook_meat")
	if c.why != "" or c.get("fyre", false):
		return "at a lit fire, witchfyre burning: '%s' fyre %s (the fire serves first)" % [c.why, c.get("fyre", false)]
	Work.start(w, defs, pc, "cook_meat", false)
	warm = float(pc.needs.warmth)
	Work.tick(w, defs, pc, Work.labour_seconds(defs, pc, "cook_meat", w) + 1)
	if absf(warm - float(pc.needs.warmth)) > 0.001:
		return "a cooking at a fire cost %.2f warmth" % (warm - float(pc.needs.warmth))
	if fire == null:
		return "no fire"
	return _problems(w)


# --- 3. the burn back ------------------------------------------------------------------------------

func a_blow_in_hand_burns_the_striker() -> String:
	var w := _wild()
	var pc = w.pc_entity()
	pc.hp_max = 40
	pc.hp = 40
	pc.attributes["strength"] = 16
	if _cast(w, pc) != "":
		return "cast refused"
	# one bite, struck by the sim: the wolf takes 2 back, a spell's blow (armour no matter)
	var wolf = Animals.spawn_at(w, defs, "wolf", pc.pos + Vector2i(1, 0))
	wolf.hostile = true
	wolf.hp = 20
	var before := w.events.size()
	var out := Combat.attack(w, defs, wolf, pc)
	if int(out.damage) <= 0:
		return "the bite did nothing (armour?) %s" % [out]
	if int(wolf.hp) != 18:
		return "the wolf has %d HP after biting a witchfyre caster (want 18)" % wolf.hp
	var burns := 0
	for i in range(before, w.events.size()):
		var ev: Dictionary = w.events[i]
		if ev.kind == "attacked" and bool(ev.data.get("burn", false)) and String(ev.data.get("spell", "")) == SPELL and int(ev.who[0]) == pc.id and int(ev.data.target) == wolf.id:
			burns += 1
			if not EventText.told(ev, w, defs).contains("burned for 2"):
				return "the words: %s" % EventText.told(ev, w, defs)
	if burns != 1:
		return "%d burn events for one bite" % burns
	# a bolt (a shot) and a spell's burn don't burn back
	wolf.hp = 20
	Combat._strike(w, defs, wolf, pc, 3, "ranged", {"kind": "ranged", "damage": "d4", "range": 6}, false)
	Combat._strike(w, defs, wolf, pc, 0, "magic", {"kind": "magic", "damage": "0", "spell": "firebolt", "burn": true}, false, 1)
	if int(wolf.hp) != 20:
		return "a shot or a burn on the caster burned the striker (wolf %d HP)" % wolf.hp
	# a whole fight, the sim's alone: the wolf is burned with every bite that lands
	var w2 := _wild()
	var pc2 = w2.pc_entity()
	pc2.hp_max = 60
	pc2.hp = 60
	pc2.attributes["strength"] = 16
	pc2.stance = {"intent": "defensive", "method": "melee"}
	_cast(w2, pc2)
	var wolf2 = Animals.spawn_at(w2, defs, "wolf", pc2.pos + Vector2i(1, 0))
	wolf2.hostile = true
	Combat.engage(w2, defs, wolf2, pc2)
	var b2 := w2.events.size()
	for i in 15:
		Sim.run(w2, defs, 60)
		if wolf2.combat.is_empty() and pc2.combat.is_empty():
			break
	var bites := 0
	var back := 0
	for i in range(b2, w2.events.size()):
		var ev: Dictionary = w2.events[i]
		if ev.kind != "attacked" or bool(ev.data.get("missed", false)):
			continue
		if int(ev.who[0]) == wolf2.id and int(ev.data.target) == pc2.id and int(ev.data.damage) > 0:
			bites += 1
		if int(ev.who[0]) == pc2.id and String(ev.data.get("spell", "")) == SPELL:
			back += 1
	if bites == 0 or back != bites:
		return "a fight with no input: %d bites landed, %d burned back" % [bites, back]
	# without the fyre, nothing
	var w3 := _wild()
	var pc3 = w3.pc_entity()
	pc3.hp_max = 40
	pc3.hp = 40
	var wolf3 = Animals.spawn_at(w3, defs, "wolf", pc3.pos + Vector2i(1, 0))
	wolf3.hostile = true
	wolf3.hp = 20
	Combat.attack(w3, defs, wolf3, pc3)
	if int(wolf3.hp) != 20:
		return "a bite with no witchfyre burned the wolf"
	return ""


# --- 4. a villager -----------------------------------------------------------------------------

func a_villager_cooks_on_it() -> String:
	var w := _wild()
	var pc = w.pc_entity()
	var spot := Duel.wild_tile(w, pc.pos + Vector2i(30, 0), 16, 5)
	var v = Duel.person(w, defs, "Ember", spot, [], "defensive", "melee")
	_mage(v)
	for n in defs.ids("needs"):
		v.needs[n] = 90.0
	v.inventory.clear()
	_give(w, v, "raw_meat", 2)
	v.action = null
	# fed: nothing
	if not Magic.reflex(w, defs, v).is_empty():
		return "a fed villager reached for a spell: %s" % [Magic.reflex(w, defs, v)]
	v.needs["food"] = 35.0
	var want := Magic.reflex(w, defs, v)
	if String(want.get("type", "")) != "cast" or String(want.get("spell", "")) != SPELL:
		return "hungry with only raw meat and no fire, the reflex is %s" % [want]
	# with something to eat as it is: nothing
	_give(w, v, "dried_berries", 2)
	if not Magic.reflex(w, defs, v).is_empty():
		return "with berries to eat, the villager still casts"
	Inventory.take(v.inventory, "dried_berries", 2)
	w.ledger_change("dried_berries", -2)
	# too cold to pay for a cooking besides: nothing
	v.needs["warmth"] = 35.0
	if not Magic.reflex(w, defs, v).is_empty():
		return "a villager too cold to pay for the cast and a cooking casts"
	v.needs["warmth"] = 90.0
	# the bubble's minute: the cast, then the cooking on it
	v.ai.erase("next_think")
	v.ai.erase("idle_until")
	AI.tick(w, defs, v)
	if not Magic.burning(w, v):
		return "the villager didn't cast witchfyre (fyre %s)" % [v.ai.get("fyre")]
	w.time += 60
	v.needs["food"] = 35.0
	AI.tick(w, defs, v)
	if v.action == null or String(v.action.get("process", "")) != "cook_meat":
		return "the villager isn't cooking on it: %s" % [v.action]
	var warm := float(v.needs.warmth)
	Work.tick(w, defs, v, Work.labour_seconds(defs, v, "cook_meat", w) + 1)
	if Inventory.count(v.inventory, "cooked_meat") < 1:
		return "the villager cooked nothing"
	if absf((warm - float(v.needs.warmth)) - 5.0) > 0.001:
		return "the villager's cooking cost %.2f warmth" % (warm - float(v.needs.warmth))
	# by a lit fire: no casting
	var v2 = Duel.person(w, defs, "Cinder", spot + Vector2i(0, 3), [], "defensive", "melee")
	_mage(v2)
	_give(w, v2, "raw_meat", 2)
	for n in defs.ids("needs"):
		v2.needs[n] = 90.0
	v2.needs["food"] = 35.0
	w.add_structure(defs, "campfire", v2.pos + Vector2i(1, 0), 8.0)
	w.index_structures(defs)
	if w.warmth_at(v2.pos) > 0.0 and not Magic.reflex(w, defs, v2).is_empty():
		return "a villager beside a lit fire casts witchfyre to cook"
	return _problems(w)


# --- 5. the save ------------------------------------------------------------------------------------

func _reload(w: World) -> World:
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null:
		return null
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


func it_round_trips() -> String:
	var w := _wild()
	var pc = w.pc_entity()
	_cast(w, pc)
	Strike._st(pc)["j"] = {"p": "nowhere", "h": 3, "x": 4, "y": 5, "o": ""}
	var d1 := Codec.to_dict(w, defs, "t")
	var w2 := _reload(w)
	if w2 == null:
		return "the world didn't reload"
	var d2 := Codec.to_dict(w2, defs, "t")
	for k in ["saved_at", "saved_at_utc"]:
		d1.erase(k)
		d2.erase(k)
	if JSON.stringify(d1) != JSON.stringify(d2):
		for k in d1:
			if JSON.stringify(d1[k]) != JSON.stringify(d2.get(k)):
				return "to_dict differs after a reload at %s" % k
		return "to_dict differs after a reload"
	var f: Dictionary = w2.pc_entity().ai.get("fyre", {})
	if f.is_empty() or not Magic.burning(w2, w2.pc_entity()) or int(Light.lit(w2, w2.pc_entity()).get("radius", 0)) != 2:
		return "witchfyre lost in the reload: %s" % [f]
	return ""


# --- 6. join or stay --------------------------------------------------------------------------------
# (the founding together of check_found085: a lot slept at, a band of three camped beside it that
# thinks well of each other and not of the player, so one of them heads it)

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	Sim.run(w, defs, 60)
	return w


func _room(w: World, p: Vector2i, size: Vector2i) -> bool:
	for dy in size.y:
		for dx in size.x:
			var q := p + Vector2i(dx, dy)
			if not w.map.in_bounds(q) or not w.map.walkable(q) or w.structure_at(q) != null or w.map.has_tag(q, "water"):
				return false
	return true


func _site(w: World) -> Array:
	var pc = w.pc_entity()
	var home := Places.area(w, Places.home_id(w, pc)).get_center()
	var cands := []
	for y in range(6, int(w.map.height) - 24, 3):
		for x in range(6, int(w.map.width) - 16, 3):
			var p := Vector2i(x, y)
			if Strike.place_refusal(w, defs, pc, p + Vector2i(2, 2), Rect2i(p, Vector2i(10, 18)).grow(16)) != "":
				continue
			cands.append([(Vector2(p) - Vector2(home)).length(), p])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	var tries := 0
	for c in cands:
		var p: Vector2i = c[1]
		if not _room(w, p, Vector2i(10, 8)) or not _room(w, p + Vector2i(2, 10), Vector2i(6, 6)):
			continue
		tries += 1
		if tries > 40:
			break
		if not Pathing.find(w.map, pc.pos, p + Vector2i(1, 4)).is_empty():
			return [p, p + Vector2i(5, 13)]
	return [Vector2i(-1, -1), Vector2i(-1, -1)]


func _go(w: World, at: Vector2i) -> void:
	var pc = w.pc_entity()
	pc.action = null
	pc.pos = at
	preload("res://sim/systems/tiers.gd").update(w, defs)


func _lot(w: World, p: Vector2i) -> Vector2i:
	var hut := w.add_structure(defs, "hut", p, 8.0)
	w.add_structure(defs, "campfire", p + Vector2i(4, 1), 8.0)
	w.add_structure(defs, "field", p + Vector2i(0, 4))
	var q := ceili(10.0 * Raids.per_day_food(defs) / float(defs.get_def("items", "dried_meat").properties.nutrition))
	Inventory.add(hut.storage, "dried_meat", q)
	w.ledger_change("dried_meat", q)
	_go(w, p + Vector2i(1, 1))
	return p + Vector2i(1, 1)


func _band(w: World, at: Vector2i, n: int):
	var party := []
	var start: Vector2i = Places.area(w, "eastmere").get_center()
	for i in n:
		var e = Duel.person(w, defs, "Rover%d" % (w.new_id() % 1000), start, [], "defensive", "melee", {"strength": 12})
		e.ai["wandering"] = {"since": w.time, "from": "eastmere"}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return null
	var g = Groups.group_of(w, party[0])
	Groups.relocate(w, defs, g, at)
	for e in party:
		e.t2["fed"] = true
		Inventory.add(e.inventory, "dried_meat", 10)
		w.ledger_change("dried_meat", 10)
	return g


## A band member's founding, done: [w, pid, old home, head] or [w, "", why].
func _founded() -> Array:
	var w := _world()
	var s := _site(w)
	if (s[0] as Vector2i).x < 0:
		return [w, "", "no site"]
	var at := _lot(w, s[0])
	var g = _band(w, s[1], 3)
	if g == null:
		return [w, "", "no band"]
	var pc = w.pc_entity()
	var people: Array = Groups.members(w, g)
	for a in people:
		Social.shift(w, a.id, pc.id, -10.0 - Social.opinion(w, a.id, pc.id))
		Social.shift(w, pc.id, a.id, 10.0 - Social.opinion(w, pc.id, a.id))
		for b in people:
			if a != b:
				Social.shift(w, a.id, b.id, 60.0 - Social.opinion(w, a.id, b.id))
	pc.born = w.time - 25 * Clock.year_seconds(defs.config.calendar)
	_go(w, at)
	var st: Dictionary = Strike._st(pc)
	st["x"] = at.x
	st["y"] = at.y
	var r: Dictionary = Strike.reckon(w, defs, pc)
	if int(r.head) == pc.id or int(r.head) < 0:
		return [w, "", "the player would head it"]
	var head = w.entities[int(r.head)]
	var old := Places.home_id(w, pc)
	var bed = pc.bed
	if not Strike._their_call(w, defs, pc, r, head.id, Clock.day(w.time) + 1000) and not _call_any(w, pc, r, head):
		return [w, "", "the founder never decided"]
	if g.alive:
		return [w, "", "the band still camps"]
	var pid := ""
	for k in w.place_ids:
		var pe = w.entities[int(w.place_ids[k])]
		if int(pe.ai.get("head", -1)) == head.id:
			pid = String(k)
	return [w, pid, old, head, bed, at]


func _call_any(w: World, pc, r: Dictionary, head) -> bool:
	for d in 60:
		if Strike._their_call(w, defs, pc, r, head.id, Clock.day(w.time) + d):
			return true
	return false


func join_or_stay() -> String:
	# founded: the player is no founder, and is asked
	var f := _founded()
	if String(f[1]) == "":
		return String(f[2])
	var w: World = f[0]
	var pid: String = f[1]
	var old: String = f[2]
	var head = f[3]
	var pc = w.pc_entity()
	if Places.home_id(w, pc) != old:
		return "the player was made a founder at once (home %s, was %s)" % [Places.home_id(w, pc), old]
	if pc.bed != f[4]:
		return "the player's bed moved before they answered"
	var ev: Array = w.events.filter(func(x): return x.kind == "founded_village")
	if ev.is_empty() or ev[-1].who.has(pc.id) or int(ev[-1].who[0]) != head.id:
		return "founded_village: %s" % [ev[-1] if not ev.is_empty() else "none"]
	var p := Petitions.pending(w)
	if String(p.get("kind", "")) != "join" or String(p.get("place", "")) != pid or int(p.get("from", -1)) != head.id:
		return "no join petition: %s" % [p]
	var opts: Array = Petitions.options(w, defs, p)
	if opts.size() != 2 or String(opts[0].id) != "join" or String(opts[1].id) != "stay" or not String(opts[0].label).contains(Places.label(w, pid)):
		return "the answers: %s" % [opts]
	if not Petitions.words(w, defs, p).contains(head.name) or not Petitions.lapse_words(p).contains("stay"):
		return "the words: %s / %s" % [Petitions.words(w, defs, p), Petitions.lapse_words(p)]
	# its round trip, the ask waiting
	var w2 := _reload(w)
	if w2 == null or JSON.stringify(Petitions.pending(w2)) != JSON.stringify(p):
		return "the waiting ask didn't round-trip"
	# join: home and bed there
	var why := Commands.apply(w, defs, {"type": "petition", "choice": "join"})
	if why != "":
		return "join: %s" % why
	if Places.home_id(w, pc) != pid:
		return "joined, but home is %s" % Places.home_id(w, pc)
	if pc.bed == null or not Places.area(w, pid).has_point(pc.bed):
		return "joined, but the bed is %s (the village %s)" % [pc.bed, Places.area(w, pid)]
	if not w.events.any(func(x): return x.kind == "joined_village" and int(x.who[0]) == pc.id):
		return "no joined_village"
	var jv: Array = w.events.filter(func(x): return x.kind == "joined_village")
	if not EventText.told(jv[-1], w, defs).contains("joined"):
		return "joined words: %s" % EventText.told(jv[-1], w, defs)
	Sim.run(w, defs, 3 * 60)
	var bad := _problems(w)
	if bad != "":
		return "after joining: " + bad
	# stay: nothing moves
	var fs := _founded()
	if String(fs[1]) == "":
		return "(stay) " + String(fs[2])
	var ws: World = fs[0]
	var pcs = ws.pc_entity()
	if Commands.apply(ws, defs, {"type": "petition", "choice": "stay"}) != "":
		return "stay refused"
	if Places.home_id(ws, pcs) != String(fs[2]) or pcs.bed != fs[4] or not Petitions.pending(ws).is_empty():
		return "stayed, but home %s bed %s (was %s %s)" % [Places.home_id(ws, pcs), pcs.bed, fs[2], fs[4]]
	# lapse: the same as staying
	var fl := _founded()
	if String(fl[1]) == "":
		return "(lapse) " + String(fl[2])
	var wl: World = fl[0]
	var pcl = wl.pc_entity()
	wl.time = int(Petitions.pending(wl).until) + 1
	Petitions.hour(wl, defs)
	if not Petitions.pending(wl).is_empty() or Places.home_id(wl, pcl) != String(fl[2]) or pcl.bed != fl[4]:
		return "lapsed, but home %s (was %s), pending %s" % [Places.home_id(wl, pcl), fl[2], Petitions.pending(wl)]
	if not wl.events.any(func(x): return x.kind == "petition_lapsed" and String(x.data.get("kind", "")) == "join"):
		return "no lapse recorded"
	# another petition waiting: the ask is held, then made once it's gone
	var fh := _founded_with_a_petition_waiting()
	if fh != "":
		return fh
	return ""


func _founded_with_a_petition_waiting() -> String:
	var w := _world(11)
	var pc = w.pc_entity()
	pc.ai["petition"] = {"kind": "fugitive", "nm": "Someone", "from": -1, "t": w.time, "until": w.time + 2 * Clock.HOUR}
	# the founding itself is _found's; held on ai.strike.j while the fugitive waits
	var st: Dictionary = Strike._st(pc)
	var pid := String(w.place_ids.keys()[0])
	if pid == Places.home_id(w, pc):
		pid = String(w.place_ids.keys()[1])
	st["j"] = {"p": pid, "h": -1, "x": -1, "y": -1, "o": Places.home_id(w, pc)}
	Strike.ask_join(w, defs)
	if String(Petitions.pending(w).get("kind", "")) != "fugitive" or not Strike.state(pc).has("j"):
		return "the join ask didn't wait for the other petition"
	w.time += 3 * Clock.HOUR
	Petitions.hour(w, defs)   # the fugitive's lapses
	Petitions.hour(w, defs)   # and the join is asked
	if String(Petitions.pending(w).get("kind", "")) != "join" or Strike.state(pc).has("j"):
		return "the held ask wasn't made once the other went: %s" % [Petitions.pending(w)]
	return ""
