extends SceneTree
## 0.88, three playtest items: taking someone else's boat is theft (seen and unseen, a bold witness
## comes at you, a timid one only thinks the less of you, your own or a free boat boards as ever);
## the jerkins each have a reason (quilted the warm one, leather the tough one, studded the toughest)
## and villagers wear them sensibly; a village's beds, store and well are opened to travellers only
## by its head, and NPC heads open and shut them by the village's ways, their nature and trouble.
## tests/test_play088.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
## `-- --only <name> ...` runs just those.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Rafts := preload("res://sim/systems/rafts.gd")
const Theft := preload("res://sim/systems/theft.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Repute := preload("res://sim/systems/repute.gd")
const Orders := preload("res://sim/systems/orders.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Clothes := preload("res://sim/systems/clothes.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Hospitality := preload("res://sim/systems/hospitality.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Bent := preload("res://sim/systems/bent.gd")

const UTC := "2026-12-13T00:00:00Z"
const VILLAGE := "brackenford"
const V := "0.88.0-check"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["stealing_a_boat_seen", "ones_own_boat_from_away_is_no_theft", "stealing_a_boat_unseen", "a_bold_witness_fights_a_timid_one_glares",
			"your_own_or_a_free_boat_is_untouched", "the_jerkin_ladder", "villagers_wear_jerkins_sensibly",
			"only_the_head_sets_guests", "npc_heads_open_by_ways_and_nature", "trouble_shuts_the_doors"]:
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

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	w.checks = true
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	w.time += 10 * Clock.HOUR   # (by day)
	return w


func _pe(w: World, pid: String):
	return w.entities[int(w.place_ids[pid])]


func _dry(w: World, p: Vector2i) -> bool:
	return w.map.in_bounds(p) and w.map.walkable(p) and not w.map.has_tag(p, "water") and w.structure_at(p) == null \
			and not w.bridge_at(p) and w.dwelling_at(p) == null


## A dry tile in the village's area with dry ground round it (a 5 x 5 block), nearest its centre.
func _spot(w: World, pid: String) -> Vector2i:
	var a := Places.area(w, pid)
	var c := a.get_center()
	for r in range(0, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := c + Vector2i(dx, dy)
				var ok := true
				for y in range(-2, 3):
					for x in range(-2, 3):
						if not _dry(w, p + Vector2i(x, y)):
							ok = false
				if ok:
					return p
	return Vector2i(-1, -1)


## Someone of `pid`, grown, awake, in the bubble at `at`, with `traits`.
func _villager(w: World, pid: String, name: String, traits: Array, at: Vector2i):
	var e = Chronicle._new_adult(w, defs, name, w.time - 30 * Clock.year_seconds(defs.config.calendar), pid)
	e.ai["traits"] = traits.duplicate()
	e.ai["offered_at"] = 1 << 40
	Tiers.promote(w, defs, e)
	e.pos = at
	e.action = null
	return e


## The player beside the village's boat: [world, the boat, where it lies].
func _scene(type := "longship") -> Array:
	var w := _world()
	var at := _spot(w, VILLAGE)
	if at.x < 0:
		return [null, null, at]
	var pc := w.pc_entity()
	pc.pos = at + Vector2i(-1, 0)
	pc.action = null
	var s: Dictionary = w.add_structure(defs, type, at)
	s["owner"] = VILLAGE
	for m in Places.members(w, VILLAGE):   # (the map's own villagers asleep: the scenario sets its witnesses)
		m.action = {"type": "sleep", "since": w.time}
	return [w, s, at]


func _ev(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == kind)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p.slice(0, 3)]


# --- 1. boats ---------------------------------------------------------------------------------

## 1.1 (longship_own_steal; the designer: "warning for stealing my own longship"): a boat that became
## the player's own while they had no home on that map ("bed:<id>", away on another land) is theirs
## at home again: no "Steal", boarded freely, and their household's once more.
func ones_own_boat_from_away_is_no_theft() -> String:
	var sc := _scene()
	var w: World = sc[0]
	if w == null:
		return "(no spot in the village)"
	var s: Dictionary = sc[1]
	var pc := w.pc_entity()
	if Places.home_id(w, pc) == "":
		return "(the player should have a home)"
	s["owner"] = "bed:%d" % pc.id
	if Rafts.owner_for(w, defs, s, pc) != "":
		return "the player's own longship from away should be theirs: owner_for says %s" % Rafts.owner_for(w, defs, s, pc)
	if Rafts.theirs_refusal(w, defs, pc, s) != "":
		return "no refusal for one's own boat: %s" % Rafts.theirs_refusal(w, defs, pc, s)
	var yes := Commands.apply(w, defs, {"type": "board", "raft": int(s.id)})
	if yes != "" or not Rafts.at_helm(pc):
		return "boarded without stealing: %s" % yes
	if not _ev(w, "boat_taken").is_empty():
		return "no theft recorded: %s" % [_ev(w, "boat_taken")]
	if String(pc.ai.raft.get("owner", "")) != Rafts.home_of(w, pc):
		return "boarded at home, it is the household's again: %s" % [pc.ai.raft]
	return _problems(w)


func stealing_a_boat_seen() -> String:
	var sc := _scene()
	var w: World = sc[0]
	if w == null:
		return "(no spot in the village)"
	var s: Dictionary = sc[1]
	var at: Vector2i = sc[2]
	var pc := w.pc_entity()
	var seer = _villager(w, VILLAGE, "Seer", ["steady", "caring"], at + Vector2i(3, 0))
	var home = _villager(w, VILLAGE, "Homebody", ["steady", "curious"], at + Vector2i(40, 40))
	home.tier = 2
	var was_seer := Social.opinion(w, seer.id, pc.id)
	var was_home := Social.opinion(w, home.id, pc.id)
	if Rafts.owner_for(w, defs, s, pc) != VILLAGE:
		return "the longship should be %s's to the player, is %s" % [VILLAGE, Rafts.owner_for(w, defs, s, pc)]
	var no := Commands.apply(w, defs, {"type": "board", "raft": int(s.id)})
	if not no.contains("stealing") or not no.contains(Places.mid(w, VILLAGE)) or Rafts.aboard(pc):
		return "boarding without steal should be refused in words naming the owner: %s" % no
	var yes := Commands.apply(w, defs, {"type": "board", "raft": int(s.id), "steal": true})
	if yes != "" or not Rafts.at_helm(pc):
		return "boarding with steal: %s" % yes
	var evs := _ev(w, "boat_taken")
	if evs.size() != 1 or not bool(evs[0].data.seen) or not seer.id in evs[0].who:
		return "one seen boat_taken with the seer in it: %s" % [evs]
	var anger := Theft.boat_anger(defs, "longship")
	var d_seer := Social.opinion(w, seer.id, pc.id) - was_seer
	var d_home := Social.opinion(w, home.id, pc.id) - was_home
	if anger < 40.0 or absf(d_seer + anger) > 0.6:
		return "the seer should think a longship's anger (%.1f) less: %.1f" % [anger, d_seer]
	if not seer.id in evs[0].data.get("shouted", []):
		return "a steady witness shouts it: %s" % [evs[0].data]
	if d_home > -anger * 0.5 or d_home < -anger:
		return "the household hears it shouted (%.1f of %.1f)" % [d_home, anger]
	var raft: Dictionary = pc.ai.raft
	if String(raft.get("owner", "")) != Rafts.home_of(w, pc) or String(raft.get("taken_from", "")) != VILLAGE:
		return "taken, it is the thief's household's, taken from the village: %s" % [raft]
	if not Repute.from_event(w, defs, evs[0]) or Repute.strength(w, defs, pc, "thief") <= 0.0:
		return "a thief's name from it"
	if int(_pe(w, VILLAGE).ai.get(Hospitality.ROBBED, -1)) != w.time:
		return "the village marked as stolen from"
	# saved and loaded aboard, then stepped off: the keys ride on the boat
	var back = Codec.from_dict(Codec.to_dict(w, defs, V), defs)
	var w2: World = back.world
	var pc2 = w2.pc_entity()
	if String(pc2.ai.raft.get("taken_from", "")) != VILLAGE:
		return "aboard after a reload: %s" % [pc2.ai.raft]
	var off := Commands.apply(w2, defs, {"type": "leave_raft"})
	if off != "":
		return "(leave: %s)" % off
	var moored = null
	for st in w2.structures:
		if int(st.id) == int(s.id):
			moored = st
	var back2 = Codec.from_dict(Codec.to_dict(w2, defs, V), defs)
	var w3: World = back2.world
	var m3 = null
	for st in w3.structures:
		if int(st.id) == int(s.id):
			m3 = st
	if moored == null or m3 == null or String(m3.get("owner", "")) != Rafts.home_of(w3, w3.pc_entity()) or String(m3.get("taken_from", "")) != VILLAGE:
		return "moored and reloaded, owner and taken_from kept: %s" % [m3]
	return _problems(w)


func stealing_a_boat_unseen() -> String:
	# someone about (within 16, not 6): suspected at once
	var sc := _scene("coracle")
	var w: World = sc[0]
	if w == null:
		return "(no spot in the village)"
	var s: Dictionary = sc[1]
	var at: Vector2i = sc[2]
	var pc := w.pc_entity()
	var about = _villager(w, VILLAGE, "About", ["steady", "caring"], at + Vector2i(10, 0))
	var was := Social.opinion(w, about.id, pc.id)
	if Commands.apply(w, defs, {"type": "board", "raft": int(s.id), "steal": true}) != "":
		return "(steal the coracle)"
	var evs := _ev(w, "boat_taken")
	if evs.size() != 1 or bool(evs[0].data.seen) or not bool(evs[0].data.get("suspected", false)):
		return "suspected, not seen: %s" % [evs]
	var dropped := was - Social.opinion(w, about.id, pc.id)
	var want := Theft.boat_anger(defs, "coracle") * Theft.SUSPECT_SHARE
	if absf(dropped - want) > 0.6:
		return "suspicion costs %.1f, not %.1f" % [dropped, want]
	if about.combat.size() > 0:
		return "nobody fights what they didn't see"
	# nobody about at all: nobody knows
	var sc2 := _scene("raft")
	var w2: World = sc2[0]
	var s2: Dictionary = sc2[1]
	var pc2 := w2.pc_entity()
	var asleep = _villager(w2, VILLAGE, "Sleeper", ["steady", "caring"], sc2[2] + Vector2i(2, 0))
	asleep.action = {"type": "sleep", "since": w2.time}
	var was2 := Social.opinion(w2, asleep.id, pc2.id)
	if Commands.apply(w2, defs, {"type": "board", "raft": int(s2.id), "steal": true}) != "":
		return "(steal the raft)"
	var evs2 := _ev(w2, "boat_taken")
	if evs2.size() != 1 or bool(evs2[0].data.seen) or bool(evs2[0].data.get("suspected", false)):
		return "nobody awake: neither seen nor suspected: %s" % [evs2]
	if Social.opinion(w2, asleep.id, pc2.id) != was2:
		return "a sleeper thinks nothing of it"
	if Repute.from_event(w2, defs, evs2[0]):
		return "an unseen theft is no name"
	return _problems(w)


func a_bold_witness_fights_a_timid_one_glares() -> String:
	var sc := _scene()
	var w: World = sc[0]
	if w == null:
		return "(no spot in the village)"
	var s: Dictionary = sc[1]
	var at: Vector2i = sc[2]
	var pc := w.pc_entity()
	var bold = _villager(w, VILLAGE, "Bold", ["bold", "steady"], at + Vector2i(2, 1))
	bold.attributes["willpower"] = 12
	var timid = _villager(w, VILLAGE, "Timid", ["timid", "caring"], at + Vector2i(1, 2))
	var faint = _villager(w, VILLAGE, "Faint", ["bold", "caring"], at + Vector2i(2, -1))   # bold without the nerve
	faint.attributes["willpower"] = 7
	faint.attributes["strength"] = 8
	if Theft.reaction(w, defs, bold) != "fights" or Theft.reaction(w, defs, timid) != "dislikes" or Theft.reaction(w, defs, faint) != "shouts":
		return "reactions: bold %s, timid %s, faint %s" % [Theft.reaction(w, defs, bold), Theft.reaction(w, defs, timid), Theft.reaction(w, defs, faint)]
	var was_t := Social.opinion(w, timid.id, pc.id)
	if Commands.apply(w, defs, {"type": "board", "raft": int(s.id), "steal": true}) != "":
		return "(steal)"
	var ev: Dictionary = _ev(w, "boat_taken")[0]
	if ev.data.get("fought", []) != [bold.id] or ev.data.get("shouted", []) != [faint.id]:
		return "fought %s, shouted %s" % [ev.data.get("fought"), ev.data.get("shouted")]
	if not Combat.in_combat(w, bold) or int(bold.combat.get("target", -1)) != pc.id:
		return "the bold one comes at the thief: %s" % [bold.combat]
	if Combat.unprovoked(w, bold, pc):
		return "setting on a boat thief is no assault"
	if Combat.in_combat(w, timid) or Combat.in_combat(w, faint):
		return "the timid and the faint-hearted don't fight"
	if Social.opinion(w, timid.id, pc.id) - was_t > -Theft.boat_anger(defs, "longship") + 0.6:
		return "the timid one still thinks far less of the thief"
	if not pc.ai.has(Theft.THIEF):
		return "the thief marked"
	return ""


func your_own_or_a_free_boat_is_untouched() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	var at := _spot(w, VILLAGE)
	if at.x < 0 or home == "":
		return "(setup)"
	# your own household's, moored in someone else's village: yours
	pc.pos = at + Vector2i(-1, 0)
	var mine: Dictionary = w.add_structure(defs, "longship", at)
	mine["owner"] = home
	for m in Places.members(w, VILLAGE):
		m.action = {"type": "sleep", "since": w.time}
	var witness = _villager(w, VILLAGE, "Watcher", ["bold", "steady"], at + Vector2i(2, 0))
	witness.attributes["willpower"] = 13
	if Rafts.owner_for(w, defs, mine, pc) != "" or Commands.apply(w, defs, {"type": "board", "raft": int(mine.id)}) != "":
		return "your own household's boat boards without a word"
	if not _ev(w, "boat_taken").is_empty() or Combat.in_combat(w, witness):
		return "nothing comes of boarding your own"
	if Commands.apply(w, defs, {"type": "leave_raft"}) != "":
		return "(leave)"
	# a free boat in the wilds: free, and yours once boarded
	var wild := Vector2i(-1, -1)
	for r in range(20, 200, 5):
		var p := Places.area(w, VILLAGE).get_center() + Vector2i(r, r / 2)
		if _dry(w, p) and _dry(w, p + Vector2i(-1, 0)) and Hospitality.place_of(w, {"pos": [p.x, p.y]}) == "" and w.map.place_at(p).is_empty():
			wild = p
			break
	if wild.x < 0:
		return "(no wild spot)"
	var free: Dictionary = w.add_structure(defs, "coracle", wild)
	if Rafts.holder(w, defs, free) != "":
		return "a boat in the wilds with no owner is nobody's: %s" % Rafts.holder(w, defs, free)
	pc.pos = wild + Vector2i(-1, 0)
	if Commands.apply(w, defs, {"type": "board", "raft": int(free.id)}) != "" or String(pc.ai.raft.get("owner", "")) != home:
		return "a free boat boards and is the boarder's household's: %s" % [pc.ai.get("raft")]
	if Commands.apply(w, defs, {"type": "leave_raft"}) != "":
		return "(leave 2)"
	# a village's boat with nobody left alive of its owners, in the wilds: free again
	var lost: Dictionary = w.add_structure(defs, "raft", wild + Vector2i(0, 3))
	lost["owner"] = "group:999999"
	if Rafts.holder(w, defs, lost) != "":
		return "an owner long gone holds nothing"
	# the village's boat: not free, and the band isn't sent to it
	var theirs: Dictionary = w.add_structure(defs, "raft", at + Vector2i(0, 2))
	theirs["owner"] = VILLAGE
	pc.pos = at + Vector2i(-3, 1)   # (beside neither: the boat a leader stands by is their own to board, not the band's)
	if Orders.boats_near(w, defs, pc).any(func(b): return int(b.id) == int(theirs.id)):
		return "a band isn't sent to someone else's boat"
	if not Orders.boats_near(w, defs, pc).any(func(b): return int(b.id) == int(mine.id)):
		return "...but is to your own"
	# taken back: those it was taken from board it as their own
	theirs["owner"] = home
	theirs["taken_from"] = VILLAGE
	if Rafts.owner_for(w, defs, theirs, witness) != "":
		return "those it was taken from may take it back"
	if Rafts.owner_for(w, defs, theirs, pc) != "":
		return "the thief's household holds it now"
	witness.action = null
	witness.pos = Vector2i(int(theirs.pos[0]), int(theirs.pos[1])) + Vector2i(1, 0)
	if Commands.apply(w, defs, {"type": "board", "raft": int(theirs.id), "who": witness.id}) != "" or String(witness.ai.raft.get("owner", "")) != VILLAGE or witness.ai.raft.has("taken_from"):
		return "taken back, it is theirs again: %s" % [witness.ai.get("raft")]
	if not _ev(w, "boat_taken").is_empty():
		return "taking your own back is no theft"
	Commands.apply(w, defs, {"type": "leave_raft", "who": witness.id})
	# an unowned boat lying in the village (from before 0.88) is the village's
	var old: Dictionary = w.add_structure(defs, "coracle", at + Vector2i(1, 2))
	if Rafts.holder(w, defs, old) != VILLAGE:
		return "an owner-less boat in a village is the village's: %s" % Rafts.holder(w, defs, old)
	return _problems(w)


# --- 2. jerkins -------------------------------------------------------------------------------

func the_jerkin_ladder() -> String:
	var q: Dictionary = defs.get_def("items", "quilted_jerkin")
	var l: Dictionary = defs.get_def("items", "leather_jerkin")
	var s: Dictionary = defs.get_def("items", "studded_jerkin")
	if s.is_empty():
		return "no studded jerkin"
	var warm := func(d): return float(d.properties.insulation)
	if not (warm.call(q) > warm.call(l) and warm.call(l) > warm.call(s)):
		return "warmth: quilted %s > leather %s > studded %s" % [warm.call(q), warm.call(l), warm.call(s)]
	if not (int(s.armour) > int(l.armour) and int(l.armour) > int(q.armour) and int(q.armour) >= 1):
		return "armour: studded %d > leather %d > quilted %d >= 1" % [int(s.armour), int(l.armour), int(q.armour)]
	if float(s.weight) <= float(l.weight) or float(s.get("encumbrance", 0.0)) <= float(l.get("encumbrance", 0.0)):
		return "studded is heavier than leather"
	for id in ["quilted_jerkin", "leather_jerkin", "studded_jerkin"]:
		if String(defs.get_def("items", id).get("slot", "")) != "body":
			return "%s on the body" % id
	var best := 0
	for id in defs.ids("items"):
		var d: Dictionary = defs.get_def("items", id)
		if String(d.get("slot", "")) == "body" and id != "studded_jerkin":
			best = maxi(best, int(d.get("armour", 0)))
	if best >= int(s.armour):
		return "studded has the most armour on the body (%d against %d)" % [int(s.armour), best]
	var p: Dictionary = defs.get_def("processes", "stud_leather_jerkin")
	if p.is_empty() or String(p.requires.get("station", "")) != "forge" or String(p.skill) != "smithing":
		return "studded at the forge by a smith"
	var ins := {}
	for i in p.inputs:
		ins[String(i.item)] = int(i.qty)
	if ins != {"leather_jerkin": 1, "iron": 1} or String(p.outputs[0].item) != "studded_jerkin":
		return "a leather jerkin and an iron make it: %s" % [ins]
	if Trade.base_worth(defs, "studded_jerkin") < Trade.base_worth(defs, "leather_jerkin") + Trade.base_worth(defs, "iron"):
		return "worth at least what goes in: %.1f < %.1f + %.1f" % [Trade.base_worth(defs, "studded_jerkin"), Trade.base_worth(defs, "leather_jerkin"), Trade.base_worth(defs, "iron")]
	if not ResourceLoader.exists("res://art/icons/" + String(s.icon) + ".png"):
		return "its icon"
	if String(s.get("look", {}).get("shape", "")) != "studded":
		return "drawn studded"
	return ""


func villagers_wear_jerkins_sensibly() -> String:
	var w := _world()
	var at := _spot(w, VILLAGE)
	var e = _villager(w, VILLAGE, "Wearer", ["steady", "caring"], at)
	e.inventory = e.inventory.filter(func(st): return String(defs.get_def("items", String(st.item)).get("slot", "")) != "body")
	for id in ["peasant_clothes", "leather_jerkin", "studded_jerkin", "quilted_jerkin"]:
		Inventory.add(e.inventory, id, 1)
		w.ledger_change(id, 1)
	if String(Needs.worn(defs, e).get("body", "")) != "quilted_jerkin":
		return "day to day the warmest: %s" % Needs.worn(defs, e).get("body", "")
	e.ai[Needs.ARMED] = []
	if String(Needs.worn(defs, e).get("body", "")) != "studded_jerkin":
		return "armed up, the most armour: %s" % Needs.worn(defs, e).get("body", "")
	e.ai.erase(Needs.ARMED)
	# from the stores: nothing colder is put on to dress, the studded one taken up for a fight
	e.inventory = e.inventory.filter(func(st): return String(st.item) != "studded_jerkin" and String(st.item) != "leather_jerkin")
	var store = Places.stores(w, defs, Places.area(w, VILLAGE))[0] if not Places.stores(w, defs, Places.area(w, VILLAGE)).is_empty() else null
	if store == null:
		return "(no store)"
	Inventory.add(store.storage, "studded_jerkin", 1)
	Inventory.add(store.storage, "leather_jerkin", 1)
	if Clothes.better_in(defs, e, store).any(func(x): return String(x[0]) in ["studded_jerkin", "leather_jerkin"]):
		return "no colder jerkin is put on to dress"
	e.pos = Places.area(w, VILLAGE).get_center()
	var took: Array = Clothes.arm_up(w, defs, e)
	if not "studded_jerkin" in took or String(Needs.worn(defs, e).get("body", "")) != "studded_jerkin":
		return "arming up takes the studded jerkin: %s, wears %s" % [took, Needs.worn(defs, e).get("body", "")]
	if Needs.carried_armour(defs, e) < 3:
		return "three armour from it"
	return ""


# --- 3. guests --------------------------------------------------------------------------------

## A dwelling of `pid` (in its area).
func _hut(w: World, pid: String) -> Variant:
	for s in Places.in_area(w, Places.area(w, pid)):
		if Hospitality.GUESTS in Hospitality.keys_for(defs, s) and Hospitality.place_of(w, s) == pid:
			return s
	return null


func only_the_head_sets_guests() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	var hut = _hut(w, home)
	if hut == null:
		return "(no hut at home)"
	pc.pos = Vector2i(int(hut.pos[0]), int(hut.pos[1])) + Vector2i(-1, 0)
	var other = _villager(w, home, "Elder", ["steady", "caring"], pc.pos + Vector2i(0, 3))
	Trouble.heads_stay = true
	var pe = _pe(w, home)
	pe.ai["head"] = other.id
	var why := Commands.apply(w, defs, {"type": "set_open", "structure": int(hut.id), "key": Hospitality.GUESTS, "on": true})
	if not why.contains(other.name) or Hospitality.is_on(hut, Hospitality.GUESTS):
		Trouble.heads_stay = false
		return "not head: refused in words naming the head: %s" % why
	pe.ai["head"] = pc.id
	why = Commands.apply(w, defs, {"type": "set_open", "structure": int(hut.id), "key": Hospitality.GUESTS, "on": true})
	Trouble.heads_stay = false
	if why != "" or not Hospitality.is_on(hut, Hospitality.GUESTS):
		return "the head sets it: %s" % why
	# the player as head: the NPC day leaves it alone
	if not Hospitality.head_day(w, defs, home, pc).is_empty():
		return "the player's own say stands"
	return ""


func npc_heads_open_by_ways_and_nature() -> String:
	var w := _world()
	var pe = _pe(w, VILLAGE)
	var at := _spot(w, VILLAGE)
	var head = _villager(w, VILLAGE, "Hostess", ["caring", "curious"], at)
	pe.ai["head"] = head.id
	_set_bent(w, VILLAGE, {"hearth": 0.35, "mercantile": 0.25})
	var hut = _hut(w, VILLAGE)
	if hut == null:
		return "(no hut)"
	var open := Hospitality.openness(w, defs, VILLAGE, head)
	if open < Hospitality.OPEN_AT:
		return "a caring head of a caring trading village is open: %.2f" % open
	# food enough to share
	var store = Places.fullest_store(w, defs, Places.area(w, VILLAGE))
	Inventory.add(store.storage, "dried_meat", 400)
	w.ledger_change("dried_meat", 400)
	var changed := Hospitality.head_day(w, defs, VILLAGE, head)
	if not Hospitality.is_on(hut, Hospitality.GUESTS):
		return "the beds opened: %s" % [changed]
	if open >= Hospitality.FOOD_AT and not Hospitality.is_on(Places.fullest_store(w, defs, Places.area(w, VILLAGE)), Hospitality.SHARE_FOOD):
		return "the fullest store shared (openness %.2f): %s" % [open, changed]
	if _ev(w, "hosting").is_empty():
		return "said in the log"
	# a traveller in peace may walk in now
	var guest = _villager(w, "hermitage", "Wayfarer", ["steady", "caring"], at + Vector2i(5, 5))
	var Doors = load("res://sim/systems/doors.gd")
	if String(Doors.door(w, defs, hut, guest).why) != "guests":
		return "open to a guest: %s" % Doors.door(w, defs, hut, guest).why
	# a new head, timid, of a warlike village: shut
	var guard = _villager(w, VILLAGE, "Gatekeeper", ["timid", "steady"], at + Vector2i(1, 0))
	pe.ai["head"] = guard.id
	_set_bent(w, VILLAGE, {"warlike": 0.4})
	var shut := Hospitality.openness(w, defs, VILLAGE, guard)
	if shut >= Hospitality.SHUT_AT:
		return "a timid head of a warlike village is closed: %.2f" % shut
	Hospitality.head_day(w, defs, VILLAGE, guard)
	if Hospitality.is_on(hut, Hospitality.GUESTS) or Hospitality.is_on(store, Hospitality.SHARE_FOOD):
		return "shut again"
	# the daily turn does it for every NPC head (Covenant.day)
	pe.ai["head"] = head.id
	_set_bent(w, VILLAGE, {"hearth": 0.35, "mercantile": 0.25})
	Trouble.heads_stay = true
	Covenant.day(w, defs)
	Trouble.heads_stay = false
	if Trouble.decider(w, defs, VILLAGE) == head and not Hospitality.is_on(hut, Hospitality.GUESTS):
		return "the day's turn opens it"
	# older worlds: a setting a non-head made stays until the head decides (neither open nor shut)
	var mid = _villager(w, VILLAGE, "Middling", ["steady", "curious"], at + Vector2i(0, 1))
	pe.ai["head"] = mid.id
	_set_bent(w, VILLAGE, {})
	var v := Hospitality.openness(w, defs, VILLAGE, mid)
	var other = _hut_other(w, hut)
	if other != null and v >= Hospitality.SHUT_AT and v < Hospitality.OPEN_AT:
		var o2: Dictionary = other
		var h2: Dictionary = hut
		o2.erase(Hospitality.GUESTS)
		h2[Hospitality.GUESTS] = 1
		Hospitality.head_day(w, defs, VILLAGE, mid)
		if not Hospitality.is_on(hut, Hospitality.GUESTS) or Hospitality.is_on(other, Hospitality.GUESTS):
			return "between open and shut, each stays as it was"
	return _problems(w)


func trouble_shuts_the_doors() -> String:
	var w := _world()
	var pe = _pe(w, VILLAGE)
	var at := _spot(w, VILLAGE)
	var head = _villager(w, VILLAGE, "Hostess", ["caring", "curious"], at)
	pe.ai["head"] = head.id
	_set_bent(w, VILLAGE, {"hearth": 0.35, "mercantile": 0.25})
	var hut = _hut(w, VILLAGE)
	Hospitality.head_day(w, defs, VILLAGE, head)
	if not Hospitality.is_on(hut, Hospitality.GUESTS):
		return "(open first)"
	var calm := Hospitality.openness(w, defs, VILLAGE, head)
	pe.ai["trouble"] = {"k": "band", "t": w.time, "until": w.time + 24 * Clock.HOUR, "n": 4, "band": -1}
	if Hospitality.openness(w, defs, VILLAGE, head) > calm - Hospitality.TROUBLE_SHUT + 0.01:
		return "a band camped near weighs on it"
	Hospitality.head_day(w, defs, VILLAGE, head)
	if Hospitality.is_on(hut, Hospitality.GUESTS):
		return "a band camped near shuts the doors (%.2f)" % Hospitality.openness(w, defs, VILLAGE, head)
	pe.ai.erase("trouble")
	w.time += Clock.DAY
	Hospitality.head_day(w, defs, VILLAGE, head)
	if not Hospitality.is_on(hut, Hospitality.GUESTS):
		return "open again once the band has gone"
	# a theft lately (a store robbed in sight) shuts them for a while
	Hospitality.wronged(w, VILLAGE)
	var robbed := Hospitality.openness(w, defs, VILLAGE, head)
	if robbed > calm - Hospitality.WRONGED_SHUT + 0.01:
		return "a theft lately weighs on it"
	w.time += (Hospitality.WRONGED_DAYS + 1) * Clock.DAY
	if absf(Hospitality.openness(w, defs, VILLAGE, head) - calm) > 0.01:
		return "and is forgotten after %d days" % Hospitality.WRONGED_DAYS
	return ""


func _hut_other(w: World, not_this) -> Variant:
	for s in Places.in_area(w, Places.area(w, VILLAGE)):
		if s != not_this and Hospitality.GUESTS in Hospitality.keys_for(defs, s) and Hospitality.place_of(w, s) == VILLAGE:
			return s
	return null


func _set_bent(w: World, pid: String, mix: Dictionary) -> void:
	var out := {}
	var rest := 1.0
	for th in mix:
		rest -= float(mix[th])
	var others: Array = Bent.ids(defs).filter(func(t): return not mix.has(t))
	for th in Bent.ids(defs):
		out[th] = float(mix[th]) if mix.has(th) else rest / float(maxi(1, others.size()))
	_pe(w, pid).ai[Bent.KEY] = Bent._thousandths(out)
	Bent._rev += 1
