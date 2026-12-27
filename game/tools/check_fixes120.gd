extends SceneTree
## 1.2's smaller fixes (branch w120b), sim side: a writing read is used up (writings_used_up), a coracle
## costs more than three poles (coracle_cost), wounds say who or what dealt them (wounds_by), wolves keep
## feral herds down (feral_wolves), and fishers, herders, and weavers have ways of their own
## (kind_themes). tests/test_fixes120.py runs it.
##   godot --headless --path game --script res://tools/check_fixes120.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Poison := preload("res://sim/systems/poison.gd")
const Casting := preload("res://sim/systems/casting.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Feral := preload("res://sim/systems/feral.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const EventText := preload("res://view/event_text.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Siting := preload("res://sim/systems/siting.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-24T00:00:00Z"

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["writings_are_used_up", "a_coracle_costs_more_than_three_poles", "wounds_say_who_dealt_them",
			"wolves_keep_feral_herds_down", "fishers_herders_and_weavers_have_ways"]:
		if only != "" and name != only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(with_people := true) -> World:
	var w := World.new()
	w.found(defs, 5, UTC, with_people)
	w._defs = defs
	return w


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n, 0.0)
	w.ledger_change(item, n)


func writings_are_used_up() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills["medicine"] = 6.0
	pc.skills["magic"] = 3.0
	# the poisoner's notes
	_give(w, pc, "poisoners_notes", 2)
	var why := Poison.read(w, defs, pc, "poisoners_notes")
	if why != "":
		return "the notes: " + why
	if Inventory.count(pc.inventory, "poisoners_notes") != 1:
		return "reading the poisoner's notes should use one up: %d left" % Inventory.count(pc.inventory, "poisoners_notes")
	# a staff-maker's writing (through Poison.read, as the Do sheet reads any lore)
	_give(w, pc, "staff_writing", 1)
	why = Poison.read(w, defs, pc, "staff_writing")
	if why != "":
		return "the staff writing: " + why
	if Inventory.count(pc.inventory, "staff_writing") != 0 or not Casting.knows(pc, "staffcraft"):
		return "reading the staff-maker's writing should teach it and use it up"
	# a written plan
	_give(w, pc, "written_plan_granary", 1)
	why = Plans.read(w, defs, pc, "written_plan_granary")
	if why != "":
		return "the written plan: " + why
	if Inventory.count(pc.inventory, "written_plan_granary") != 0:
		return "reading a written plan should use it up"
	# a villager reads an idol-carver's writing in their pack at the day's turn
	var v = null
	for o in w.living_people():
		if o.id != w.pc:
			v = o
			break
	if v == null:
		return "(no villager)"
	v.skills["magic"] = 2.0
	_give(w, v, "idol_writing", 1)
	Casting._read_day(w, defs, v)
	if not Casting.knows(v, "idolcraft") or Inventory.count(v.inventory, "idol_writing") != 0:
		return "a villager's reading should teach and use up the writing"
	var probs: Array = Invariants.check(w, defs)
	return "" if probs.is_empty() else "invariants: %s" % str(probs.slice(0, 3))


func a_coracle_costs_more_than_three_poles() -> String:
	var c: Dictionary = defs.get_def("structures", "coracle").build
	var r: Dictionary = defs.get_def("structures", "raft").build
	var poles := 0
	var units := 0
	for i in c.inputs:
		units += int(i.qty)
		if String(i.item) == "poles":
			poles = int(i.qty)
	var raft_units := 0
	for i in r.inputs:
		raft_units += int(i.qty)
	if poles <= 3:
		return "a coracle should take more than three poles: %d" % poles
	if units <= raft_units or float(c.labour_hours) <= float(r.labour_hours):
		return "a coracle (holds a heading) should cost more than a raft: %d units %s h against %d, %s h" % [units, c.labour_hours, raft_units, r.labour_hours]
	return ""


func wounds_say_who_dealt_them() -> String:
	var w := _world()
	var folk := w.living_people().filter(func(o): return o.id != w.pc)
	if folk.size() < 2:
		return "(too few people)"
	# a wolf's kill (Combat notes the slayer on the obituary)
	var a = folk[0]
	Needs.die(w, defs, a, "wounds")
	var wolf := {"kind": "animal", "animal": "wolf", "id": 9999}
	Combat._note_slayer(w, _Ent.new(wolf), a)
	var line := EventText.death_cause("wounds", defs, EventText.obituary_of(w, a.id))
	if line != "Died of wounds inflicted by a wolf":
		return "a wolf's kill: %s" % line
	if EventText.died_of_who(w, defs, a) != "wounds inflicted by a wolf":
		return "the burial words: %s" % EventText.died_of_who(w, defs, a)
	# a fight decided by the numbers names the other side
	var b = folk[1]
	Needs.die(w, defs, b, "wounds", "a war party from Isolation")
	line = EventText.death_cause("wounds", defs, EventText.obituary_of(w, b.id))
	if line != "Died of wounds inflicted by a war party from Isolation":
		return "a numbers fight: %s" % line
	# anything else is as it was
	if EventText.death_cause("cold", defs, {}) != "Died of " + EventText.died_of(defs, "cold"):
		return "other causes changed"
	return ""


## A stand-in for an attacker (Combat._note_slayer reads kind, animal or name, and id).
class _Ent:
	var kind := ""
	var animal := ""
	var name := ""
	var id := -1
	func _init(d: Dictionary) -> void:
		kind = String(d.kind)
		animal = String(d.get("animal", ""))
		name = String(d.get("name", ""))
		id = int(d.id)


const FERAL_YEARS := 10

## The herds out of sight over ten years of days (the day step's way): wolves take from a herd grown
## past the size it began at, so herds sit below their most and don't keep to it.
func wolves_keep_feral_herds_down() -> String:
	var w := _world(false)
	w.skipping = true
	var days := FERAL_YEARS * 60
	var at_max := 0
	var herd_days := 0
	var share := 0.0
	var wolves := 0
	var by_kind := {}
	for d in days:
		w.time += Clock.DAY
		var before := Feral.wolf_kills
		Feral.day(w, defs)
		wolves += Feral.wolf_kills - before
		var all := Feral.herds(w)
		for kind in all:
			var most := int(Feral.block(defs, kind).max_herd)
			for hid in all[kind]:
				var n: int = all[kind][hid].size()
				herd_days += 1
				share += float(n) / most
				if n >= most:
					at_max += 1
				by_kind[kind] = by_kind.get(kind, 0) + n
	if herd_days == 0:
		return "no herds"
	var mean := share / herd_days
	var full := float(at_max) / herd_days
	var sizes := {}
	for k in by_kind:
		sizes[k] = snappedf(float(by_kind[k]) / days, 0.1)
	print("  %d years: herds at %.0f%% of their most on average, %.0f%% of herd-days at the most; %d taken by wolves; head by kind %s" % [FERAL_YEARS, mean * 100.0, full * 100.0, wolves, sizes])
	if wolves < FERAL_YEARS * 4:
		return "wolves took only %d in %d years" % [wolves, FERAL_YEARS]
	if full > 0.25:
		return "herds kept at their most %.0f%% of the time" % (full * 100.0)
	for kind in Feral.kinds(defs):
		if int(sizes.get(kind, 0)) <= 0:
			return "the %s herds died out" % kind
	return ""


## Fishers, herders, and weavers: a way (theme) each, with a village kind, covenants, and a test for the
## head; a herder's and a weaver's view lean their own way and would found their own kind; a village by
## the water (Eastmere, on its mere) has land that leans to fishing.
func fishers_herders_and_weavers_have_ways() -> String:
	var ids: Array = Bent.ids(defs)
	for th in ["fishing", "herding", "weaving"]:
		if not th in ids:
			return "no %s way" % th
		var k := String(Siting.THEME_KIND.get(th, ""))
		if k == "" or Siting.kind(defs, k).is_empty():
			return "the %s way has no village kind: %s" % [th, k]
		if Covenant.of_theme(th).size() < 2:
			return "the %s way should have a few covenants" % th
		if not Covenant.TESTS.has(th):
			return "the %s way has no test for its head" % th
	var w := _world()
	var folk := w.living_people().filter(func(o): return o.id != w.pc)
	if folk.size() < 2:
		return "(too few people)"
	var herder = folk[0]
	herder.skills = {"animal_handling": 9.0}
	var hv: Dictionary = Bent.view(w, defs, herder)
	if float(hv.get("herding", 0.0)) <= float(hv.get("farming", 0.0)):
		return "a herder's view should lean to the herds before farming: %s" % hv
	var weaver = folk[1]
	weaver.skills = {"crafting": 9.0}
	var wv: Dictionary = Bent.view(w, defs, weaver)
	if float(wv.get("weaving", 0.0)) <= float(wv.get("mercantile", 0.0)) or float(wv.get("weaving", 0.0)) <= float(wv.get("mining", 0.0)):
		return "a weaver's view should lean to the loom before trade or the forge: %s" % wv
	herder.ai.erase("view")
	weaver.ai.erase("view")
	var hk := Siting.intended(w, defs, [herder])
	var wk := Siting.intended(w, defs, [weaver])
	if hk != "herders" or wk != "weavers":
		return "a herder would found %s, a weaver %s" % [hk, wk]
	var land: Dictionary = Bent.land_of(w, defs, "eastmere")
	if float(land.get("fishing", 0.0)) <= 0.0:
		return "Eastmere's mere should lean its land to fishing: %s" % land
	print("  herder leans herding %.2f (farming %.2f); weaver weaving %.2f (trade %.2f); Eastmere's land fishing %.2f" % [
			float(hv.herding), float(hv.get("farming", 0.0)), float(wv.weaving), float(wv.get("mercantile", 0.0)), float(land.fishing)])
	return ""
