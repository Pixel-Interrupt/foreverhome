extends SceneTree
## 0.59: services (sim/systems/services.gd; playtest: "offer yourself to a village as healer,
## hunter, builder, smith or caster; paid mostly in regard, sometimes goods"). What a village says
## it needs is read off it, never made up, and nothing needed says so; what you can offer follows
## your skills; an offer agreed is a pledge kept by the real work (a healing, game handed over,
## hours on their plan, arms, their land tended, a beast driven off), released if the need passes,
## broken if it runs out; kept, it pays in regard by urgency x worth and sometimes in goods from
## their own stores (the ledger exact); `served {place, kind, by}` is recorded for reputation;
## villagers serve neighbours by the same rules, and a healer sent for from another village counts;
## a save mid-service goes on. tests/test_serv059.py runs it.
##   godot --headless --path game --script res://tools/check_serv059.gd -- [--world8 /abs/world8.json] [--only name ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Services := preload("res://sim/systems/services.gd")
const Asks := preload("res://sim/systems/asks.gd")
const Sight := preload("res://sim/systems/sight.gd")
const Places := preload("res://sim/systems/places.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Building := preload("res://sim/systems/building.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")
const EventText := preload("res://view/event_text.gd")
const Help := preload("res://view/help.gd")

const DEFAULT := [
	"what_you_can_offer_follows_your_skills", "not_to_your_own_village", "nothing_needed_says_so",
	"a_healing_offered_is_kept_by_healing", "a_healing_passes_and_is_released",
	"game_for_a_hungry_village", "hours_on_their_plan", "arms_for_the_unarmed", "a_tool_their_work_lacks",
	"their_land_tended", "a_beast_driven_off", "a_broken_word_costs_and_is_remembered",
	"pay_scales_with_urgency_and_worth", "goods_only_from_what_they_can_spare",
	"villagers_serve_their_neighbours", "a_healer_sent_for_is_served", "no_draws_with_nothing_needed",
	"a_save_mid_service_goes_on", "the_words_for_it", "playtest_world8",
]

var defs: Defs
var world8 := ""


func _initialize() -> void:
	var args := Args.parse()
	world8 = String(args.get("world8", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names: Array = DEFAULT.duplicate()
	var raw: Array = Array(OS.get_cmdline_user_args())
	var at := raw.find("--only")
	if at >= 0:
		names = raw.slice(at + 1).filter(func(n): return not String(n).begins_with("--"))
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.passer = {"place": "brackenford", "settled": true}
	w.time = 3 * Clock.DAY + 11 * Clock.HOUR
	Services.off = true   # (villagers' own services held off unless a scenario wants them)
	return w


func _folk(w: World, pid: String) -> Array:
	return Services._members(w, pid)


func _head(w: World, pid := "brackenford"):
	return _folk(w, pid)[0]


## The player beside `b`, both idle.
func _beside(w: World, b) -> void:
	var a := w.pc_entity()
	b.action = null
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var p: Vector2i = b.pos + d
		if w.map.walkable(p) and w.structure_at(p) == null:
			a.pos = p
			break
	a.action = null


func _skills(w: World, s: Dictionary) -> void:
	var pc := w.pc_entity()
	for k in ["medicine", "hunting", "construction", "smithing", "magic"]:
		pc.skills.erase(k)
	for k in s:
		pc.skills[k] = float(s[k])
	pc.spells = []


func _sicken(w: World, e, disease := "fever", stage := 1) -> void:
	Disease.fall_ill(w, defs, e, disease)
	for c in e.conditions:
		if c.id == disease:
			c.stage = stage


func _no_healers(w: World) -> void:
	for e in w.living_people():
		if e.kind == "person" and e.id != w.pc:
			e.skills["medicine"] = 0.0
			e.spells = e.spells.filter(func(s): return not String(defs.get_def("spells", s).get("effect", {}).get("type", "")) in ["mend", "knit"])
			e.inventory = e.inventory.filter(func(st): return not _remedy(String(st.item)))
	for s in w.structures:
		if s.has("storage"):
			for st in s.storage.duplicate():
				if _remedy(String(st.item)):
					w.ledger_change(String(st.item), -int(st.qty))
					s.storage.erase(st)


func _remedy(item: String) -> bool:
	return load("res://sim/systems/remedies.gd").is_remedy(defs, item)


## A village's food taken away, through the ledger.
func _empty_larders(w: World, pid: String) -> void:
	for s in Places.stores(w, defs, Places.area(w, pid)):
		for st in s.storage.duplicate():
			if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(st.item, -int(st.qty))
				s.storage.erase(st)
	for m in _folk(w, pid):
		for st in m.inventory.duplicate():
			if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(st.item, -int(st.qty))
				m.inventory.erase(st)


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func _stock(w: World, pid: String, item: String, n: int) -> void:
	var s = Places.stores(w, defs, Places.area(w, pid))[0]
	Inventory.add(s.storage, item, n)
	w.ledger_change(item, n)


func _offer(w: World, of, kind: String, task := "") -> String:
	return Commands.apply(w, defs, {"type": "offer_service", "of": of.id, "kind": kind, "task": task})


func _served(w: World, kind: String, by := -1) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == "served" and String(ev.data.get("kind", "")) == kind and (by < 0 or int(ev.who[0]) == by))


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _disarm(w: World, pid: String) -> void:
	for m in _folk(w, pid):
		for st in m.inventory.duplicate():
			if Services.is_arm(defs, String(st.item)):
				w.ledger_change(String(st.item), -int(st.qty))
				m.inventory.erase(st)
	for s in Places.stores(w, defs, Places.area(w, pid)):
		for st in s.storage.duplicate():
			if Services.is_arm(defs, String(st.item)):
				w.ledger_change(String(st.item), -int(st.qty))
				s.storage.erase(st)


func _strain(w: World, pid: String, strain: float) -> void:
	var pe = w.entities[int(w.place_ids[pid])]
	pe.ai["strain"] = int(round(strain * 1000.0))


func _hour(w: World) -> void:
	Asks.hour(w, defs)


# --- scenarios ----------------------------------------------------------------------------------------

func what_you_can_offer_follows_your_skills() -> String:
	var w := _world()
	var head = _head(w)
	_beside(w, head)
	_skills(w, {})
	for kind in Services.KINDS:
		var why := _offer(w, head, kind)
		if why != Services.skill_refusal(defs, w.pc_entity(), kind) or why == "":
			return "%s without the skill: %s" % [kind, why]
	_skills(w, {"construction": 0.5})
	if Services.skill_refusal(defs, w.pc_entity(), "builder") == "":
		return "half a level of construction isn't enough to offer"
	_skills(w, {"construction": 2.0, "medicine": 0.0})
	if Services.skill_refusal(defs, w.pc_entity(), "builder") != "":
		return "construction 2 can be offered"
	w.pc_entity().spells = ["mend"]
	if Services.skill_refusal(defs, w.pc_entity(), "healer") != "":
		return "a mending spell can heal"
	return ""


func not_to_your_own_village() -> String:
	var w := _world()
	_skills(w, {"construction": 5})
	var mate = null
	var home := Places.home_id(w, w.pc_entity())
	for m in _folk(w, home):
		if m.id != w.pc:
			mate = m
	if mate == null:
		return "the homestead has someone else"
	_beside(w, mate)
	var why := _offer(w, mate, "builder")
	if not "own village" in why:
		return "a housemate: %s" % why
	var head = _head(w)
	w.pc_entity().pos = head.pos + Vector2i(6, 0)
	why = _offer(w, head, "builder")
	if not why.begins_with("Walk over"):
		return "from across the green: %s" % why
	return ""


func nothing_needed_says_so() -> String:
	var w := _world()
	var head = _head(w)
	_beside(w, head)
	_skills(w, {"medicine": 5, "magic": 3, "construction": 5, "smithing": 5, "hunting": 5})
	for e in w.living_people():
		e.conditions.clear()
		e.injuries = []
	for s in Places.stores(w, defs, Places.area(w, "brackenford")):
		pass
	w.plans = w.plans.filter(func(pl): return not Building.of_home(w, pl, Places.area(w, "brackenford")))
	_stock(w, "brackenford", "dried_meat", 400)
	for m in _folk(w, "brackenford"):
		if Needs.carried_weapon(defs, m, "melee").is_empty():
			_give(w, m, "club", 1)
	var ns := Services.needs(w, defs, "brackenford", w.pc_entity())
	for n in ns:
		if String(n.kind) in ["healer", "hunter", "builder", "caster"] or (String(n.kind) == "smith" and String(n.goods) == "arms"):
			return "a need where none is: %s" % [n]
	for kind in ["healer", "hunter", "builder", "caster"]:
		var why := _offer(w, head, kind)
		if why != Services.nothing_words(w, kind, "brackenford"):
			return "%s: %s" % [kind, why]
	if w.pc_entity().ai.has("pledge"):
		return "no pledge from nothing"
	return ""


func a_healing_offered_is_kept_by_healing() -> String:
	var w := _world()
	_no_healers(w)
	var folk := _folk(w, "brackenford")
	var head = folk[0]
	var sick = folk[folk.size() - 1]
	_sicken(w, sick)
	_skills(w, {"medicine": 5})
	_beside(w, head)
	var needs := Services.needs(w, defs, "brackenford", w.pc_entity()).filter(func(n): return String(n.kind) == "healer")
	if needs.is_empty() or int(needs[0].who) != sick.id:
		return "Brackenford says it needs %s healed: %s" % [sick.name, needs]
	var r0: float = Social.opinion(w, head.id, w.pc)
	var why := _offer(w, head, "healer")
	if why != "":
		return "offered: %s" % why
	var pl: Dictionary = w.pc_entity().ai.get("pledge", {})
	if String(pl.get("svc", "")) != "healer" or int(pl.who) != sick.id:
		return "a pledge to heal them: %s" % [pl]
	if _offer(w, head, "hunter") == "":
		return "one service at a time"
	_hour(w)
	if not w.pc_entity().ai.has("pledge"):
		return "not kept before the work"
	_beside(w, sick)
	var err := Commands.apply(w, defs, {"type": "treat", "target": sick.id})
	if err != "":
		return "treated: %s" % err
	_hour(w)
	if w.pc_entity().ai.has("pledge"):
		return "kept by the treating"
	if _served(w, "healer", w.pc).size() != 1:
		return "served healer recorded once: %d" % _served(w, "healer", w.pc).size()
	var ev = _served(w, "healer", w.pc)[0]
	if String(ev.data.place) != "brackenford" or int(ev.data.by) != w.pc or ev.who != [w.pc]:
		return "the contract {place, kind, by}, who = [by]: %s" % [ev]
	var r1: float = Social.opinion(w, head.id, w.pc)
	if r1 - r0 < 2.0 + 0.5 * float(defs.config.services.regard_asked) * 0.45:
		return "the one asked thinks better of you: %.1f -> %.1f" % [r0, r1]
	return _problems(w)


func a_healing_passes_and_is_released() -> String:
	var w := _world()
	_no_healers(w)
	var folk := _folk(w, "brackenford")
	var sick = folk[folk.size() - 1]
	_sicken(w, sick)
	_skills(w, {"medicine": 5})
	_beside(w, folk[0])
	if _offer(w, folk[0], "healer") != "":
		return "offered"
	sick.conditions.clear()
	var r0: float = Social.opinion(w, folk[0].id, w.pc)
	_hour(w)
	if w.pc_entity().ai.has("pledge"):
		return "released once they came through"
	if not w.events.any(func(ev): return String(ev.kind) == "pledge_released" and String(ev.data.get("svc", "")) == "healer"):
		return "said so"
	if Social.opinion(w, folk[0].id, w.pc) < r0 - 0.01 or not _served(w, "healer").is_empty():
		return "nothing owed either way"
	return ""


func game_for_a_hungry_village() -> String:
	var w := _world()
	_empty_larders(w, "brackenford")
	_skills(w, {"hunting": 4})
	var head = _head(w)
	_beside(w, head)
	var n: Dictionary = Services.pick(w, defs, w.pc_entity(), head, "hunter", "bring")[0]
	if n.is_empty() or int(n.want) < int(defs.config.services.bring_least) or int(n.want) > int(defs.config.services.bring_most):
		return "Brackenford asks for game: %s" % [n]
	if _offer(w, head, "hunter", "bring") != "":
		return "offered"
	var pl: Dictionary = w.pc_entity().ai.pledge
	if Commands.apply(w, defs, {"type": "serve_hand", "of": head.id}) == "":
		return "nothing carried, nothing handed"
	_give(w, w.pc_entity(), "raw_meat", int(pl.want) - 1)
	_give(w, w.pc_entity(), "roots", 5)
	var led: Dictionary = w.ledger.duplicate()
	if Commands.apply(w, defs, {"type": "serve_hand", "of": head.id}) != "":
		return "handed over"
	if int(pl.done) != int(pl.want) - 1 or not w.pc_entity().ai.has("pledge"):
		return "one short: %d of %d" % [int(pl.done), int(pl.want)]
	if Inventory.count(w.pc_entity().inventory, "roots") != 5:
		return "roots aren't game"
	var food: float = Places.food_at(w, defs, Places.area(w, "brackenford"))
	if food < 6.0 * (int(pl.want) - 1) - 0.01:
		return "the meat is in their stores: %.1f" % food
	_give(w, w.pc_entity(), "dried_fish", 3)
	if Commands.apply(w, defs, {"type": "serve_hand", "of": head.id}) != "" or w.pc_entity().ai.has("pledge"):
		return "kept with the last of it"
	if Inventory.count(w.pc_entity().inventory, "dried_fish") != 2:
		return "only what was asked is taken: %d" % Inventory.count(w.pc_entity().inventory, "dried_fish")
	if _served(w, "hunter", w.pc).size() != 1:
		return "served hunter"
	for k in led:
		if int(w.ledger.get(k, 0)) != int(led[k]) and not k in ["dried_fish"]:
			return "handing over moves things, it makes none: %s %d -> %d" % [k, led[k], w.ledger.get(k, 0)]
	return _problems(w)


func _a_plan(w: World, pid: String, type := "hut") -> Dictionary:
	var area := Places.area(w, pid)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if Building.placement_problem(w, defs, type, Vector2i(x, y)) == "":
				var why := Building.place(w, defs, type, Vector2i(x, y), _head(w, pid).id)
				if why == "":
					var pl = w.plans[-1]
					for item in Building.missing(defs, pl):
						pl.delivered[item] = int(Building.missing(defs, pl)[item])
						w.ledger_change(item, int(pl.delivered[item]))
					return pl
	return {}


func hours_on_their_plan() -> String:
	var w := _world()
	var pl := _a_plan(w, "brackenford")
	if pl.is_empty():
		return "a hut planned at Brackenford"
	_skills(w, {"construction": 4})
	var head = _head(w)
	_beside(w, head)
	var n: Dictionary = Services.pick(w, defs, w.pc_entity(), head, "builder")[0]
	if n.is_empty() or int(n.plan) != int(pl.id) or int(n.want) > int(defs.config.services.labour_most):
		return "their plan: %s" % [n]
	if _offer(w, head, "builder") != "":
		return "offered"
	var want: int = int(w.pc_entity().ai.pledge.want)
	Building.add_labour(w, defs, w.pc_entity(), pl, (want - 1) * Clock.HOUR)
	_hour(w)
	if not w.pc_entity().ai.has("pledge"):
		return "an hour short isn't kept"
	var other := _a_plan(w, "brackenford", "hut")
	if not other.is_empty():
		Building.add_labour(w, defs, w.pc_entity(), other, 3 * Clock.HOUR)
		if int(w.pc_entity().ai.pledge.done) != (want - 1) * Clock.HOUR:
			return "only that plan's hours count"
	Building.add_labour(w, defs, w.pc_entity(), pl, Clock.HOUR)
	_hour(w)
	if w.pc_entity().ai.has("pledge") or _served(w, "builder", w.pc).size() != 1:
		return "kept: %s" % [w.pc_entity().ai.get("pledge", {})]
	return _problems(w)


func arms_for_the_unarmed() -> String:
	var w := _world()
	_disarm(w, "brackenford")
	_skills(w, {"smithing": 3})
	var head = _head(w)
	_beside(w, head)
	var n: Dictionary = Services.pick(w, defs, w.pc_entity(), head, "smith")[0]
	if n.is_empty() or String(n.goods) != "arms":
		return "Brackenford's unarmed: %s" % [n]
	if _offer(w, head, "smith") != "":
		return "offered"
	var want: int = int(w.pc_entity().ai.pledge.want)
	_give(w, w.pc_entity(), "spear", want)
	_give(w, w.pc_entity(), "torch", 1)
	if Commands.apply(w, defs, {"type": "serve_hand", "of": head.id}) != "":
		return "handed over"
	if w.pc_entity().ai.has("pledge") or _served(w, "smith", w.pc).size() != 1:
		return "kept"
	var armed := 0
	for m in _folk(w, "brackenford"):
		if not Needs.carried_weapon(defs, m, "melee").is_empty():
			armed += 1
	if armed != want:
		return "the spears went to the unarmed: %d armed" % armed
	if Inventory.count(w.pc_entity().inventory, "torch") != 1:
		return "a torch isn't arms"
	return _problems(w)


func a_tool_their_work_lacks() -> String:
	var w := _world()
	var Tools = load("res://sim/systems/tools.gd")
	var folk := _folk(w, "brackenford")
	var wants: Array = Tools.wants(w, defs, "brackenford", folk).filter(func(x): return String(x.kind) == "missing")
	var ns: Array = Services.needs(w, defs, "brackenford", w.pc_entity()).filter(func(n): return String(n.kind) == "smith")
	if wants.is_empty():
		if not ns.is_empty() and String(ns[0].goods) == "tool":
			return "a tool asked for that their work doesn't lack"
		print("  (Brackenford lacks no tool in this world: the rule is the tools' own)")
		return ""
	# (1.2: the want names the family by its head below steel, Tools.plain_head)
	if ns.is_empty() or (String(ns[0].goods) == "tool" and String(ns[0].fam) != Tools.plain_head(wants[0].fam)):
		return "the smith's want is Tools.wants: %s against %s" % [ns, wants[0].fam.id]
	return ""


func their_land_tended() -> String:
	var w := _world()
	_strain(w, "brackenford", 30.0)
	_skills(w, {"magic": 3})
	var head = _head(w)
	_beside(w, head)
	for m in _folk(w, "brackenford"):
		m.ai.erase("news")
		m.skills.erase("magic")
	var n: Dictionary = Services.pick(w, defs, w.pc_entity(), head, "caster")[0]
	if n.is_empty():
		return "the player reads it strained: %s" % Services.pick(w, defs, w.pc_entity(), head, "caster")[1]
	_skills(w, {"magic": 1})   # (a caster who can't read the land: nobody there knows it either)
	if Services.pick(w, defs, w.pc_entity(), head, "caster")[0].size() > 0:
		return "a strain nobody knows of is not a need"
	_skills(w, {"magic": 3})
	if _offer(w, head, "caster") != "":
		return "offered"
	Strain.rite(w, defs, w.pc_entity())
	_hour(w)
	if w.pc_entity().ai.has("pledge") or _served(w, "caster", w.pc).size() != 1:
		return "kept by tending it there: %s" % [w.pc_entity().ai.get("pledge", {})]
	return _problems(w)


func a_beast_driven_off() -> String:
	var w := _world()
	_skills(w, {"hunting": 3})
	var pc := w.pc_entity()
	_give(w, pc, "iron_spear", 1)
	var head = _head(w)
	_beside(w, head)
	var Animals = load("res://sim/systems/animals.gd")
	var wolf = Animals.spawn_at(w, defs, "wolf", head.pos + Vector2i(3, 0))
	if wolf == null:
		return "a wolf at hand"
	wolf.hostile = true
	var n: Dictionary = Services.pick(w, defs, pc, head, "hunter", "guard")[0]
	if n.is_empty():
		return "a wolf at hand is a need: %s (fighter %.2f, weapon %s, age %.1f)" % [Services.pick(w, defs, pc, head, "hunter", "guard")[1], load("res://sim/systems/threat.gd").fighter(w, defs, pc), Needs.carried_weapon(defs, pc, "melee").get("id", "-"), float(w.time - pc.born) / Clock.year_seconds(defs.config.calendar)]
	if _offer(w, head, "hunter", "guard") != "":
		return "offered"
	w.record("killed", [pc.id, wolf.id], {"victim": wolf.id, "animal": "wolf"})
	_hour(w)
	if pc.ai.has("pledge") or _served(w, "hunter", pc.id).size() != 1:
		return "kept by the kill"
	return ""


func a_broken_word_costs_and_is_remembered() -> String:
	var w := _world()
	_empty_larders(w, "brackenford")
	_skills(w, {"hunting": 4})
	var folk := _folk(w, "brackenford")
	_beside(w, folk[0])
	if _offer(w, folk[0], "hunter", "bring") != "":
		return "offered"
	var r0: float = Social.opinion(w, folk[0].id, w.pc)
	var r1: float = Social.opinion(w, folk[-1].id, w.pc) if folk.size() > 1 else 0.0
	w.time = int(w.pc_entity().ai.pledge.until) + 1
	_hour(w)
	if w.pc_entity().ai.has("pledge"):
		return "broken once it ran out"
	var c: Dictionary = defs.config.services
	if absf(Social.opinion(w, folk[0].id, w.pc) - (r0 - float(c.broken_asked))) > 0.01:
		return "the one asked: %.1f -> %.1f" % [r0, Social.opinion(w, folk[0].id, w.pc)]
	if folk.size() > 1 and absf(Social.opinion(w, folk[-1].id, w.pc) - (r1 - float(c.broken_house))) > 0.01:
		return "the household"
	if not w.pc_entity().ai.get("let_down", []).any(func(it): return String(it.place) == "brackenford"):
		return "remembered as a let-down"
	_beside(w, folk[0])
	if not "let down" in _offer(w, folk[0], "hunter", "bring"):
		return "they won't take your word again yet"
	return ""


func pay_scales_with_urgency_and_worth() -> String:
	var lo := Services.weight(defs, {"task": "labour", "u": 300, "want": 2})
	var hi := Services.weight(defs, {"task": "labour", "u": 600, "want": 8})
	var heal_deadly := Services.weight(defs, {"task": "heal", "u": 1000})
	var heal_mild := Services.weight(defs, {"task": "heal", "u": 350})
	if not (lo < hi and heal_mild < heal_deadly):
		return "more urgent and more work pays more: %.2f %.2f %.2f %.2f" % [lo, hi, heal_mild, heal_deadly]
	var c: Dictionary = defs.config.services
	var game_lo := Services.weight(defs, {"task": "bring", "u": 500, "val": 5})
	var game_hi := Services.weight(defs, {"task": "bring", "u": 500, "val": 500})
	if absf(game_lo - 0.5 * float(c.worth_least)) > 0.001 or absf(game_hi - 0.5 * float(c.worth_most)) > 0.001:
		return "worth is clamped: %.3f %.3f" % [game_lo, game_hi]
	# continuous: a little more urgency, a little more pay
	var a := Services.weight(defs, {"task": "tend", "u": 500, "sev": 40})
	var b := Services.weight(defs, {"task": "tend", "u": 501, "sev": 40})
	if b <= a or b - a > 0.01:
		return "continuous in urgency"
	return ""


func goods_only_from_what_they_can_spare() -> String:
	var w := _world()
	_empty_larders(w, "brackenford")
	var pc := w.pc_entity()
	var draws: int = w.rng.state
	var got := Services.pay(w, defs, pc, "brackenford", _head(w).id, 1.0, true)
	if not got.is_empty() or w.rng.state != draws:
		return "nothing to spare: no goods and no draw"
	_stock(w, "brackenford", "dried_meat", 600)
	_stock(w, "brackenford", "coin", 20)
	var had := 0
	for s in Places.stores(w, defs, Places.area(w, "brackenford")):
		had += Inventory.count(s.storage, "coin")
	var led: Dictionary = w.ledger.duplicate()
	var n := 0
	var coin := 0
	for i in 40:
		var g := Services.pay(w, defs, pc, "brackenford", _head(w).id, 1.0, true)
		if not g.is_empty():
			n += 1
			coin += int(g.get("coin", 0))
	if n == 0 or n == 40:
		return "sometimes: %d of 40" % n
	if coin <= 0 or coin > had:
		return "coin first, never more than they have: %d" % coin
	if w.ledger != led:
		return "goods move, none are made"
	print("  goods %d times of 40 at full spare (chance %.2f); %d coin in all" % [n, float(defs.config.services.goods_chance), coin])
	return _problems(w)


func villagers_serve_their_neighbours() -> String:
	var w := _world()
	Services.off = false
	_empty_larders(w, "brackenford")
	var hunter = null
	for e in w.living_people():
		if e.kind == "person" and e.id != w.pc and Places.home_id(w, e) == "eastmere":
			hunter = e
			break
	if hunter == null:
		return "someone at Eastmere"
	hunter.skills["hunting"] = 6.0
	_stock(w, "eastmere", "dried_fish", 300)
	var need: Dictionary = Services.needs(w, defs, "brackenford", null, true)[0]
	if String(need.task) != "bring":
		return "Brackenford's need: %s" % [need]
	var cands := Services.candidates(w, defs, "brackenford", need)
	if not cands.any(func(r): return r[0] == hunter):
		return "the Eastmere hunter could: %s" % [cands.map(func(r): return r[0].name)]
	if cands.any(func(r): return Places.home_id(w, r[0]) == "brackenford" or r[0].id == w.pc):
		return "never their own, never the player"
	var r0: float = Social.opinion(w, _head(w).id, hunter.id)
	var led: Dictionary = w.ledger.duplicate()
	if not Services.npc_serve(w, defs, hunter, "brackenford", need):
		return "served"
	if Places.food_at(w, defs, Places.area(w, "brackenford")) <= 0.0:
		return "the game went into Brackenford's stores"
	if _served(w, "hunter", hunter.id).size() != 1 or Social.opinion(w, _head(w).id, hunter.id) <= r0:
		return "paid and recorded"
	for k in led:
		if int(w.ledger.get(k, 0)) != int(led[k]):
			return "the ledger: %s" % k
	# by the clock: the serving hour, a place at its minute, a draw only with a need and someone able
	var w2 := _world()
	Services.off = false
	_empty_larders(w2, "brackenford")
	var h2 = null
	for e in w2.living_people():
		if e.kind == "person" and e.id != w2.pc and Places.home_id(w2, e) == "eastmere":
			h2 = e
			break
	h2.skills["hunting"] = 6.0
	_stock(w2, "eastmere", "dried_fish", 300)
	var before := _served(w2, "hunter").size()
	for day in 30:
		w2.time = (3 + day) * Clock.DAY + int(defs.config.services.serve_hour) * Clock.HOUR + Services.minute_of("brackenford") * Clock.MINUTE
		Services.minute(w2, defs)
		_empty_larders(w2, "brackenford")
	var by_clock := _served(w2, "hunter").size() - before
	print("  served Brackenford by the clock: %d times in 30 days (chance %.2f x urgency)" % [by_clock, float(defs.config.services.npc_chance)])
	if by_clock < 1 or by_clock > 15:
		return "rare and real: %d in 30 days" % by_clock
	Services.off = true
	return _problems(w)


func a_healer_sent_for_is_served() -> String:
	var w := _world()
	_no_healers(w)
	var folk := _folk(w, "brackenford")
	var sick = folk[-1]
	_sicken(w, sick)
	var healer = null
	for e in w.living_people():
		if e.kind == "person" and e.id != w.pc and Places.home_id(w, e) == "eastmere":
			healer = e
	healer.skills["medicine"] = 5.0
	var c: Dictionary = {}
	for cs in Sight.household_cases(w, defs, "brackenford", folk):
		if String(cs.k) == "sick" and int(cs.who) == sick.id:
			c = cs
	w.opinions[Vector2i(healer.id, folk[0].id)] = 100.0
	Asks._npc_answer(w, defs, folk[0], healer, c, "treat")
	var yes: bool = w.events.any(func(ev): return String(ev.kind) == "asked_help" and int(ev.data.get("yes", 0)) == 1)
	if yes and healer.tier != 3:   # (1.7, healers_sent_out: they walk there first)
		for h in 30:
			if not _served(w, "healer", healer.id).is_empty():
				break
			Sim.run(w, defs, Clock.HOUR)
	if yes != (_served(w, "healer", healer.id).size() == 1):
		return "a healer who came from Eastmere served Brackenford: yes %s, served %d" % [yes, _served(w, "healer", healer.id).size()]
	return ""


func no_draws_with_nothing_needed() -> String:
	var w := _world()
	Services.off = false
	var s0: int = w.rng.state
	for p in w.map.places:
		if Services.needs(w, defs, String(p.id), null, true).is_empty():
			Services.place_day(w, defs, String(p.id))
	if w.rng.state != s0:
		return "a village needing nothing draws nothing"
	w.time = 3 * Clock.DAY + 2 * Clock.HOUR   # (the night: nothing at all)
	var t0 := Time.get_ticks_usec()
	for m in 60:
		Services.minute(w, defs)
		w.time += Clock.MINUTE
	Services.off = true
	if w.rng.state != s0:
		return "nothing at night"
	print("  an hour of minutes outside the serving hour: %d us" % (Time.get_ticks_usec() - t0))
	return ""


func a_save_mid_service_goes_on() -> String:
	var w := _world()
	_empty_larders(w, "brackenford")
	_skills(w, {"hunting": 4})
	var head = _head(w)
	_beside(w, head)
	if _offer(w, head, "hunter", "bring") != "":
		return "offered"
	_give(w, w.pc_entity(), "raw_meat", 2)
	Commands.apply(w, defs, {"type": "serve_hand", "of": head.id})
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	var r: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(d)), defs)
	var w2: World = r.world
	w2._defs = defs
	var pl: Dictionary = w2.pc_entity().ai.get("pledge", {})
	if String(pl.get("svc", "")) != "hunter" or int(pl.done) != 2 or not pl.done is int:
		return "the pledge comes back whole, in whole numbers: %s" % [pl]
	_give(w2, w2.pc_entity(), "raw_meat", int(pl.want))
	var h2 = w2.entities[head.id]
	if Commands.apply(w2, defs, {"type": "serve_hand", "of": h2.id}) != "" or w2.pc_entity().ai.has("pledge"):
		return "kept after the reload"
	return _problems(w2)


func the_words_for_it() -> String:
	var w := _world()
	_no_healers(w)
	_empty_larders(w, "brackenford")
	var folk := _folk(w, "brackenford")
	_sicken(w, folk[-1])
	for n in Services.needs(w, defs, "brackenford", w.pc_entity()):
		var s := Services.need_words(w, defs, n)
		if s == "" or s == "Help them" or "%" in s.replace("% strained", ""):
			return "words for %s: %s" % [n, s]
	_skills(w, {"medicine": 5})
	_beside(w, folk[0])
	_offer(w, folk[0], "healer")
	var pw := Asks.pledge_words(w, defs, w.pc_entity().ai.pledge)
	if not "heal" in pw or not "Brackenford" in pw:
		return "the Need you tab says it: %s" % pw
	for ev in w.events:
		if String(ev.kind) in ["service_agreed", "served"]:
			var s := EventText.sentence(ev, w, defs)
			if s == "" or s.begins_with("(") or "%" in s:
				return "event words %s: %s" % [ev.kind, s]
	return ""


func playtest_world8() -> String:
	if world8 == "" or not FileAccess.file_exists(world8):
		print("  (no world given: --world8)")
		return ""
	var r := Store.read_world_file(world8, defs)
	if r.world == null:
		return "loads: %s" % r.error
	var w: World = r.world
	w._defs = defs
	var pc := w.pc_entity()
	print("  %s, day %d, %d entities; skills: medicine %.1f, hunting %.1f, construction %.1f, smithing %.1f, magic %.1f; spells %s" % [pc.name, Clock.day(w.time), w.entity_ids().size(),
			float(pc.skills.get("medicine", 0)), float(pc.skills.get("hunting", 0)), float(pc.skills.get("construction", 0)), float(pc.skills.get("smithing", 0)), float(pc.skills.get("magic", 0)), pc.spells])
	print("  home %s; can offer: %s" % [Places.home_id(w, pc), Services.KINDS.filter(func(k): return Services.skill_refusal(defs, pc, k) == "")])
	var t0 := Time.get_ticks_usec()
	for p in w.map.places:
		var pid := String(p.id)
		if not w.place_ids.has(pid) or pid == Places.home_id(w, pc) or _folk(w, pid).is_empty():
			continue
		var folk := _folk(w, pid)
		var ns := Services.needs(w, defs, pid, pc)
		print("  %s (%d, %d tiles): %s" % [Places.label(w, pid), folk.size(), Sight._dist(pc.pos, Places.area(w, pid).get_center()), "needs nothing" if ns.is_empty() else ""])
		for n in ns:
			var why := Services._meet_refusal(w, defs, pc, n, defs.config.services)
			var sk := Services.skill_refusal(defs, pc, String(n.kind))
			print("    %s %s · u %.2f · %s" % [String(n.kind), Services.need_words(w, defs, n), float(n.u), "Yara could" if why == "" and sk == "" else (sk if sk != "" else why)])
		for n in Services.needs(w, defs, pid, null, true):
			var cands := Services.candidates(w, defs, pid, n)
			print("    villagers who could: %s" % (", ".join(cands.map(func(r): return "%s of %s" % [r[0].name, Places.label(w, Places.home_id(w, r[0]))])) if not cands.is_empty() else "none (skill %d+, within %d tiles, with one to spare)" % [int(defs.config.services.npc_skill_least), int(defs.config.services.npc_reach)]))
		for kind in Services.KINDS:
			if not ns.any(func(n): return String(n.kind) == kind):
				print("    %s: %s" % [kind, Services.nothing_words(w, kind, pid)])
	print("  read in %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	# a day lived with villagers serving each other, the invariants holding
	Services.off = false
	var served0 := w.events.filter(func(ev): return String(ev.kind) == "served").size()
	var t1 := Time.get_ticks_usec()
	var worst := 0
	var day0 := Clock.day(w.time)
	while Clock.day(w.time) < day0 + 1 or Clock.hour(w.time) < int(defs.config.services.serve_hour) + 1:
		for n in ["food", "water", "warmth", "rest"]:
			pc.needs[n] = 100.0
		var tt := Time.get_ticks_usec()
		Services.minute(w, defs)
		worst = maxi(worst, Time.get_ticks_usec() - tt)
		Sim.run(w, defs, Clock.MINUTE * 10)
	Services.off = true
	var served := w.events.filter(func(ev): return String(ev.kind) == "served")
	print("  a day on: %d served (%s); the serving hour's dearest minute %.1f ms (%.0f s run)" % [served.size() - served0,
			", ".join(served.slice(served0).map(func(ev): return "%s for %s by %s" % [ev.data.kind, ev.data.place, w.entities[int(ev.who[0])].name])), worst / 1000.0, (Time.get_ticks_usec() - t1) / 1e6])
	return _problems(w)
