extends SceneTree
## 1.2: coming home from another land (the designer's own world). The player away on another land is a
## stub on their home map (Atlas._stub: not living, `ai.away`), and the catch-up on coming back read
## them as dead: it handed Isolation to Mabel, the longest settled (head_kept_away), who sent a war party
## and died; and it passed the player's chest to Brida (chest_kept_away). Now someone away is not dead
## (Atlas.stubs): the head stays theirs while someone stands in (no war parties, no settings), the chest
## and the bed wait for them, and the welcome-home card tells of raids and war parties and who died in
## them (away_raids_told). tests/test_away120.py runs it.
##   godot --headless --path game --script res://tools/check_away120.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Places := preload("res://sim/systems/places.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Forays := preload("res://sim/systems/forays.gd")
const Chest := preload("res://sim/systems/chest.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const AwaySummary := preload("res://view/away_summary.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-24T00:00:00Z"
const SEED := 5
const DAYS := 4

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["the_head_is_kept_while_away", "a_head_who_dies_still_passes_it_on", "the_chest_and_bed_are_kept_while_away",
			"the_away_card_tells_of_war_parties_and_raids", "the_away_card_tells_the_news_and_no_chores"]:
		if only != "" and name != only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A made world on a cylinder at "0,1": [world, the player's home id], the player its head.
func _home_world() -> Array:
	var w := World.new()
	w.found(defs, SEED, UTC, true, {"map": "made", "map_seed": Atlas.cell_seed(SEED, "0,1")})
	Atlas.begin_world(w, defs, "0,1")
	w._defs = defs
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	if home == "":
		return [null, "(the player has no home)"]
	var pe = Trouble.place_entity(w, home)
	pe.ai["head"] = int(pc.id)
	return [w, home]


## The player at the east edge, then gone across it: the bundle (as the next map would take it in).
func _depart(w: World) -> Dictionary:
	var pc = w.pc_entity()
	var at := Vector2i(w.map.width - 1, w.map.height / 3)
	for i in 400:
		for s in [1, -1]:
			var p: Vector2i = at + Vector2i(0, i * s)
			if p.y >= 0 and p.y < w.map.height and w.map.walkable(p) and w.structure_at(p) == null:
				pc.pos = p
				pc.action = null
				return Atlas.depart(w, defs, Atlas.EAST)
	return {}


func _catch_up(w: World, days: int) -> void:
	var from := int(w.time)
	Atlas.catch_up_begin(w, defs)
	for i in days:
		Atlas.catch_up_day(w, defs)
	Atlas.catch_up_end(w, defs, from + days * Clock.DAY, from, days)


func the_head_is_kept_while_away() -> String:
	var got := _home_world()
	if got[0] == null:
		return got[1]
	var w: World = got[0]
	var home: String = got[1]
	var pc_id := int(w.pc)
	var grown := Places.members(w, home).filter(func(m): return m.id != pc_id)
	if grown.is_empty():
		return "(nobody else at home to stand in)"
	if Trouble.decider(w, defs, home).id != pc_id:
		return "the player should head home before leaving"
	var bundle := _depart(w)
	if bundle.is_empty():
		return "(couldn't reach the edge)"
	var pc = w.entities[pc_id]
	if not Atlas.is_stub(pc) or Atlas.stubs(w).find(pc) < 0:
		return "the player should be a stub on the map left"
	var si = Trouble.decider(w, defs, home)
	if si == null or si.id == pc_id:
		return "someone should stand in while the head is away: %s" % [si]
	var pe = Trouble.place_entity(w, home)
	if int(pe.ai.get("head", -1)) != pc_id:
		return "the headship was handed on: head %s" % pe.ai.get("head")
	if Trouble.land_away_head(w, home) != pc or Trouble.away_head(w, defs, home, si) != pc:
		return "the stand-in should know who they stand in for"
	if Trouble.setting_refusal(w, defs, home, si, "The covenant") == "":
		return "a stand-in shouldn't change a setting"
	if not Forays.weigh(w, defs, home).is_empty():
		return "a stand-in for a head away weighed a war party"
	_catch_up(w, DAYS)
	if int(pe.ai.get("head", -1)) != pc_id:
		return "the catch-up handed the headship to %s" % w.entities.get(int(pe.ai.get("head", -1)))
	for ev in w.events:
		if String(ev.kind) == "war_party" and String(ev.data.get("place", "")) == home:
			return "home sent a war party while the head was away"
		if String(ev.kind) in ["new_head", "stepped_down"] and String(ev.data.get("place", "")) == home:
			return "the headship moved in the catch-up: %s" % ev
	# back: the stub is taken in, and the head is the player again
	Atlas.arrive(w, defs, bundle)
	var now = Trouble.decider(w, defs, home)
	if now == null or now.id != pc_id:
		return "back home, the head should be the player: %s" % [now]
	if Trouble.land_away_head(w, home) != null:
		return "back home, nobody should be away"
	print("  %s stood in for %d days; the player heads %s again" % [si.name, DAYS, Places.label(w, home)])
	var probs: Array = Invariants.check(w, defs)
	return "" if probs.is_empty() else "invariants: %s" % str(probs.slice(0, 3))


## The control: a head who really dies hands the village on as before.
func a_head_who_dies_still_passes_it_on() -> String:
	var got := _home_world()
	if got[0] == null:
		return got[1]
	var w: World = got[0]
	var home: String = got[1]
	var pc_id := int(w.pc)
	var folk := Places.members(w, home).filter(func(m): return m.id != pc_id)
	if folk.size() < 2:
		return "(too few at home)"
	var pe = Trouble.place_entity(w, home)
	var head = folk[0]
	pe.ai["head"] = int(head.id)
	Needs.die(w, defs, head, "cold")
	w.skipping = true   # (the catch-up's way: no headship card)
	var nxt = Trouble.decider(w, defs, home)
	w.skipping = false
	if nxt == null or nxt == head or int(pe.ai.get("head", -1)) == int(head.id):
		return "a dead head should hand it on: %s" % [nxt]
	return ""


func the_chest_and_bed_are_kept_while_away() -> String:
	var got := _home_world()
	if got[0] == null:
		return got[1]
	var w: World = got[0]
	var home: String = got[1]
	var pc = w.pc_entity()
	var pc_id := int(pc.id)
	if pc.bed == null:
		return "(the player has no bed)"
	var k := Chest.kind(defs)
	var dw = w.dwelling_at(pc.bed)
	if k == "" or dw == null:
		return "(no chest kind, or the player sleeps under no roof)"
	var s: Dictionary = w.add_structure(defs, k, Chest.spot_in(w, defs, dw, pc))
	s["owner"] = pc_id
	s["storage"] = [{"item": "coin", "qty": 7, "spoil": 0.0}]
	w.ledger_change("coin", 7)
	w.index_structures(defs)
	var bed: Vector2i = pc.bed
	var bundle := _depart(w)
	if bundle.is_empty():
		return "(couldn't reach the edge)"
	if Chest.holder(w, defs, s) != pc_id:
		return "away, the chest should still be the player's to open: %d" % Chest.holder(w, defs, s)
	if not Places.roster(w).taken.has(bed):
		return "away, the player's bed should still be taken"
	_catch_up(w, DAYS)
	if Chest.owner_id(s) != pc_id:
		return "the catch-up passed the chest to %s" % w.entities.get(Chest.owner_id(s))
	for ev in w.events:
		if String(ev.kind) == "chest_passed" and int(ev.data.get("structure", -1)) == int(s.id):
			return "a chest_passed event for the player's chest"
	for o in w.living_people():
		if o.bed == bed:
			return "%s took the player's bed while they were away" % o.name
	Atlas.arrive(w, defs, bundle)
	if w.entities[pc_id].bed != bed:
		return "back home, the player should have their bed: %s" % [w.entities[pc_id].bed]
	return ""


func the_away_card_tells_of_war_parties_and_raids() -> String:
	var got := _home_world()
	if got[0] == null:
		return got[1]
	var w: World = got[0]
	var home: String = got[1]
	var pc_id := int(w.pc)
	var folk := Places.members(w, home).filter(func(m): return m.id != pc_id)
	if folk.size() < 2:
		return "(too few at home)"
	var target := ""
	for p in w.map.places:
		if String(p.id) != home and w.place_ids.has(String(p.id)) and Places.members(w, String(p.id)).size() >= 2:
			target = String(p.id)
			break
	if target == "":
		return "(no other village)"
	var since := int(w.time)
	# a war party from home, decided by the numbers as a caught-up day decides it (Forays.go, skipping)
	var store = Places.fullest_store(w, defs, Places.area(w, target))
	w.skipping = true
	Forays.go(w, defs, home, {"party": folk, "to": target, "store": store, "odds": 0.5})
	w.skipping = false
	w.time += Clock.HOUR
	# a raid on home by a band: one of home fell, and two of the raiders
	var fell = null
	for m in folk:
		if m.alive:
			fell = m
			break
	if fell != null:
		Needs.die(w, defs, fell, "wounds", "the Ashen Hand")
	w.record("clash", [], {"place": home, "raiders": 4, "defenders": 3, "held": true, "def_dead": 1 if fell != null else 0, "def_hurt": 0,
			"raid_dead": 2, "help": 0, "by": "the Ashen Hand"}, true)
	var lines: Array = Array(AwaySummary.lines(w, defs, since, home))
	var text := "\n".join(lines)
	print("  " + text.replace("\n", "\n  "))
	var hn := Places.mid(w, home)
	var tn := Places.mid(w, target)
	var party_line := ""
	for l in lines:
		if String(l).contains(tn) and (String(l).contains("raided") or String(l).contains("war party")):
			party_line = String(l)
	if party_line == "":
		return "no line for the war party against %s" % tn
	for m in folk:
		if not m.alive and m != fell and String(m.cause) == "wounds" and not party_line.contains(String(m.name)):
			return "%s fell in the war party but the line doesn't say so: %s" % [m.name, party_line]
	var raid_line := ""
	for l in lines:
		if String(l).contains("fought off a raid by the Ashen Hand"):
			raid_line = String(l)
	if raid_line == "":
		return "no line for the raid on %s" % hn
	if fell != null and not raid_line.contains(String(fell.name) + " and two of the raiders died."):
		return "the raid's line should name who fell: %s" % raid_line
	for l in lines:
		if fell != null and String(l).begins_with(String(fell.name) + " died of"):
			return "the one who fell in the raid is told twice"
	return ""


## 1.5 (home_again_short): the food, who isn't well, and the news; a week's chores aren't told, nor another village's news.
func the_away_card_tells_the_news_and_no_chores() -> String:
	var got := _home_world()
	if got[0] == null:
		return got[1]
	var w: World = got[0]
	var home: String = got[1]
	var folk := Places.members(w, home).filter(func(m): return m.id != w.pc)
	var other := ""
	for p in w.map.places:
		if String(p.id) != home and Places.members(w, String(p.id)).size() >= 2:
			other = String(p.id)
			break
	if folk.size() < 2 or other == "":
		return "(too few people)"
	var since := int(w.time)
	var a = folk[0]
	var b = folk[1]
	var theirs := Places.members(w, other)
	w.time += Clock.HOUR
	for i in 5:
		w.record("satisfied", [a.id], {"need": "food", "used": {"dried_meat": 1}})
		w.record("fed_fire", [a.id], {})
		w.record("made", [b.id], {"process": "chop_firewood", "made": {"firewood": 4}})
		w.record("fire_out", [int(w.structures[0].id)], {})
	for s in w.structures:
		w.record("fire_out", [int(s.id)], {})
	w.record("built", [b.id], {"type": "drying_rack"})
	w.record("built", [b.id], {"type": "forge"})
	w.record("born", [a.id, b.id], {"name": "Ysolt", "place": home, "child": -1}, true)
	w.record("born", [theirs[0].id, theirs[1].id], {"name": "Elsewhere", "place": other, "child": -1}, true)
	w.record("moved_in", [b.id, a.id], {"from": other, "to": home, "far": "", "s": 0}, true)
	w.record("bond_formed", [a.id, b.id], {"type": "partner"}, true)
	w.record("trader_at", [theirs[0].id], {"place": home, "home": "Sedgeham"})
	for i in 2:
		w.record("round_called", [theirs[0].id], {"from": other, "to": home, "name": theirs[0].name, "why": "sell", "item": "", "road": 0, "drove": ""})
		w.record("livestock_starved", [theirs[0].id], {"animal": "hen", "place": home})
	w.record("born_animal", [theirs[0].id], {"animal": "sheep", "place": home})
	for n in defs.ids("needs"):
		for m in folk:
			m.needs[n] = 100.0
	a.needs["food"] = 1.0
	b.conditions = [{"id": "flux", "since": since, "stage": 0, "stage_since": since, "treated": false}]
	var lines: Array = Array(AwaySummary.lines(w, defs, since, home))
	var text := "\n".join(lines)
	print("  " + text.replace("\n", "\n  "))
	for want in ["You were away 1 hour.", "%s isn't well: " % a.name, "%s isn't well: the flux." % b.name, "Ysolt was born to", "%s came to live at" % b.name, "%s and %s are partners now." % [a.name, b.name],
			"Built: a forge.", "Traders came from Sedgeham and %s." % Places.label(w, other), "Two hens starved for want of feed.", "A lamb was born."]:
		if not text.contains(want):
			return "the card should say \"%s\"" % want
	for no in ["ate ", "fire", "wood", "ine now", "drying", "Elsewhere", w.pc_entity().name, "kept to themselves"]:
		if text.contains(no):
			return "the card says \"%s\"" % no
	for m in folk:
		if m != a and m != b and text.contains(String(m.name)):
			return "%s is fine, and is told of" % m.name
	return ""
