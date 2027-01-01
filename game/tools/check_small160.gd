extends SceneTree
## 1.6: what the sheets say, the simulation's half. Check names (`small160::<name>`) are the asks
## ledger's proof:
##  - reasons_add_up (regard_why): over real deeds (a gift, chats, a theft seen, a blow, work for their
##    household) and weeks of fading, for everyone and with the log forgotten too, the parts of a regard
##    add up to it; each deed's part is what the deed gave; the biggest is named first;
##  - resting_parts_are_the_drifts (regard_why): the pull of two villages' ways, and of cleared woods, in
##    parts, is Social.drift's own sum for every pair;
##  - an_idea_does_what_it_says (kindness_ideas): each suggestion done gives the points it was sorted by, and
##    none is offered that would do nothing (a chat past tiring, a gift they'd refuse, a hand past the
##    day's cap), nor one worth less than another above it;
##  - you_wake_when_it_says (sleep_when_wake): slept for real from the evening, from late, spent, until
##    morning, thirsty, and out in the winter cold: awake within a few minutes of the time given, with the
##    rest it said;
##  - short_of_what_you_know (village_short_of): nothing known, nothing said; prices, word, and an ask
##    each say what is short and when; stale or since mended, not said; standing there, what is so now;
##  - a_caller_steps_inside (come_inside): in a storehouse and a home open to them, beside the person, off
##    the chest and the doorway; walked for real; a home shut to them is called at from its door;
##  - villagers_sit_to_it (experiment_glow): a villager about the player whose day it is to try a spell sits by
##    the fire to it for its hours in the evening, and it ends as the player's does; the rest of the village
##    away from the player do it at the day's turn as before.
##  - rubble_leaves_the_ground_about_it (rubble_ground): picked clean among grass, in a meadow, and in a wood,
##    rubble leaves grass, meadow, and a wood's floor, and the same after a reload;
##  - a_dog_of_yours_is_no_stray (dog_not_stray): "Stray dog" while nobody's, "Dog" once it follows somebody, a
##    stray again if it goes; a name given is kept; one from an old save is put right at the day's turn.
##   godot --headless --path game --script res://tools/check_small160.gd [-- --only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Args := preload("res://tools/args.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Regard := preload("res://sim/systems/regard.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Theft := preload("res://sim/systems/theft.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Sleep := preload("res://sim/systems/sleep.gd")
const Known := preload("res://sim/systems/known.gd")
const News := preload("res://sim/systems/news.gd")
const Doors := preload("res://sim/systems/doors.gd")
const AI := preload("res://sim/systems/ai.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Parity := preload("res://sim/systems/parity.gd")
const Building := preload("res://sim/systems/building.gd")

const UTC := "2026-12-30T00:00:00Z"
const NAMES := ["reasons_add_up", "resting_parts_are_the_drifts", "an_idea_does_what_it_says", "you_wake_when_it_says",
		"short_of_what_you_know", "a_caller_steps_inside", "villagers_sit_to_it",
		"rubble_leaves_the_ground_about_it", "a_dog_of_yours_is_no_stray", "guards_are_mercenaries"]

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in NAMES:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func fresh():
	var w := World.new()
	w.found(defs, 5, UTC)
	return w


## The people of other villages, awake and beside the player one at a time (`_by`).
func _others(w) -> Array:
	var home := Places.home_id(w, w.pc_entity())
	return w.living_people().filter(func(o): return o.kind == "person" and o.id != w.pc and Places.home_id(w, o) != "" and Places.home_id(w, o) != home and not Places.is_group_home(Places.home_id(w, o)))


func _by(w, o) -> void:
	o.action = null
	w.pc_entity().pos = o.pos + Vector2i(1, 0)


func _sum(parts: Array) -> float:
	var s := 0.0
	for p in parts:
		s += float(p.v)
	return s


func _adds_up(w, who, when: String) -> String:
	var parts := Regard.parts(w, defs, who, w.pc_entity())
	var v := Social.opinion(w, who.id, w.pc)
	if absf(_sum(parts) - v) > 0.01:
		return "%s: %s's parts come to %.2f, the regard is %.2f (%s)" % [when, who.name, _sum(parts), v, parts]
	for i in range(1, parts.size()):
		if absf(float(parts[i].v)) > absf(float(parts[i - 1].v)) + 0.0001:
			return "%s: a smaller part before a bigger" % when
	return ""


func _part(w, who, k: String) -> Dictionary:
	for p in Regard.parts(w, defs, who, w.pc_entity()):
		if String(p.k) == k:
			return p
	return {}


func reasons_add_up() -> String:
	var w = fresh()
	var pc = w.pc_entity()
	var o = _others(w)[0]
	_by(w, o)
	w.opinions.erase(Vector2i(o.id, pc.id))
	if not Regard.reasons(w, defs, o, pc).is_empty():
		return "reasons before anything has passed between them: %s" % [Regard.reasons(w, defs, o, pc)]
	Inventory.add(pc.inventory, "wool_cloak", 1)
	var was := Social.opinion(w, o.id, pc.id)
	if Kindness.gift(w, defs, pc, o, "wool_cloak") != "":
		return "the gift was refused"
	var gave := Social.opinion(w, o.id, pc.id) - was
	var g := _part(w, o, "gift")
	if g.is_empty() or absf(float(g.v) - gave) > 0.01 or String(g.ev.data.item) != "wool_cloak":
		return "the gift gave %.2f, its part says %s" % [gave, g]
	for i in 3:
		was = Social.opinion(w, o.id, pc.id)
		var before := float(_part(w, o, "chat").get("v", 0.0))
		Social.chatted(w, defs, pc.id, o.id)
		if absf(Social.opinion(w, o.id, pc.id) - was - (float(_part(w, o, "chat").v) - before)) > 0.01:
			return "chat %d gave %.2f, its part grew by %.2f" % [i, Social.opinion(w, o.id, pc.id) - was, float(_part(w, o, "chat").v) - before]
	was = Social.opinion(w, o.id, pc.id)
	Kindness.lent_a_hand(w, pc, Places.home_id(w, o), true)
	if absf(float(_part(w, o, "hand").get("v", 0.0)) - (Social.opinion(w, o.id, pc.id) - was)) > 0.01:
		return "a hand lent: %s, gave %.2f" % [_part(w, o, "hand"), Social.opinion(w, o.id, pc.id) - was]
	var bad := _adds_up(w, o, "after kindnesses")
	if bad != "":
		return bad
	for d in 40:   # weeks go by: what was done fades, the oldest first
		Social.drift(w, defs)
		w.time += Clock.DAY
		bad = _adds_up(w, o, "day %d" % d)
		if bad != "":
			return bad
	was = Social.opinion(w, o.id, pc.id)
	var home := Places.home_id(w, o)
	pc.pos = o.pos + Vector2i(1, 0)
	Theft.stolen(w, defs, pc, {"pos": [o.pos.x, o.pos.y]}, home, {"iron": 3})
	var took := Social.opinion(w, o.id, pc.id) - was
	var why: Array = Regard.reasons(w, defs, o, pc)
	if took >= 0.0 or why.is_empty() or String(why[0].k) != "theft" or absf(float(why[0].v) - took) > 0.01:
		return "a theft cost %.2f, the first reason is %s" % [took, why]
	Combat._assault(w, defs, pc, o)
	Social.shift(w, o.id, pc.id, -Combat.ASSAULT_VICTIM)   # (as Combat.engage gives it, before _assault)
	if float(_part(w, o, "blow").get("v", 0.0)) != -Combat.ASSAULT_VICTIM:
		return "a blow isn't its own cost: %s" % [_part(w, o, "blow")]
	for who in w.living_people():
		if who.kind == "person" and who.id != pc.id:
			bad = _adds_up(w, who, "everyone")
			if bad != "":
				return bad
	w.events.clear()   # the log forgets
	bad = _adds_up(w, o, "the log forgotten")
	if bad != "":
		return bad
	for r in Regard.reasons(w, defs, o, pc):
		if String(r.k) in ["theft", "gift", "blow", "other"]:
			return "a reason with nothing left to read it from: %s" % [r]
	return ""


func resting_parts_are_the_drifts() -> String:
	var w = fresh()
	Bent.day(w, defs)   # (everyone's view, and the villages' ways)
	var ids := []
	var home := {}
	for o in w.living_people():
		if o.kind == "person":
			var h = Regard._home_entity(w, o.id)
			if h != null:
				home[o.id] = h
			ids.append(o.id)
	var pid := String(Places.home_id(w, w.pc_entity()))
	var any := 0
	var fits := {}
	fits["s%d" % int(w.place_ids[pid])] = 1.0   # the player's village has cleared its woods
	var woods := 0
	for a in ids.slice(0, 60):
		for b in [w.pc, ids[ids.size() - 1]]:
			if a == b:
				continue
			var p := Bent.rest_parts(w, defs, a, b, home, fits)
			var rest := Bent.rest_of(w, defs, a, b, home, fits)
			if absf(float(p.theirs) + float(p.yours) + float(p.woods) - rest) > 0.001:
				return "%d to %d: %s, the drift rests at %.3f" % [a, b, p, rest]
			any += int(rest != 0.0)
			woods += int(float(p.woods) < 0.0)
	if any == 0 or woods == 0:
		return "nothing to compare: %d with a pull, %d against cleared woods" % [any, woods]
	return ""


func _idea(list: Array, k: String) -> Dictionary:
	for i in list:
		if String(i.k) == k:
			return i
	return {}


func an_idea_does_what_it_says() -> String:
	var w = fresh()
	var pc = w.pc_entity()
	var o = _others(w)[0]
	_by(w, o)
	Inventory.add(pc.inventory, "wool_cloak", 1)
	Inventory.add(pc.inventory, "dried_meat", 8)
	o.needs["food"] = 40.0
	var list := Regard.ideas(w, defs, pc, o)
	for i in range(1, list.size()):
		if float(list[i].v) > float(list[i - 1].v):
			return "less use before more: %s" % [list]
	for step in [["favour", func(): return Kindness.favour(w, defs, pc, o, "food")], ["gift", func(): return Kindness.gift(w, defs, pc, o, "wool_cloak")],
			["chat", func():
				Social.chatted(w, defs, pc.id, o.id)
				return ""]]:
		var i := _idea(Regard.ideas(w, defs, pc, o), step[0])
		if i.is_empty():
			return "no %s among %s" % [step[0], Regard.ideas(w, defs, pc, o)]
		var was := Social.opinion(w, o.id, pc.id)
		var err: String = step[1].call()
		var got := Social.opinion(w, o.id, pc.id) - was
		if err != "" or absf(got - float(i.v)) > 0.01:
			return "%s said %.2f, gave %.2f %s" % [step[0], float(i.v), got, err]
	for k in 3:
		Social.chatted(w, defs, pc.id, o.id)
	if not _idea(Regard.ideas(w, defs, pc, o), "chat").is_empty():
		return "a chat with someone tired of talking"
	Inventory.add(pc.inventory, "iron_cap", 1)
	w.opinions[Vector2i(o.id, pc.id)] = -21.0
	if not _idea(Regard.ideas(w, defs, pc, o), "gift").is_empty():
		return "a gift they would refuse"
	var hand := ["short", "fire", "harvest"]
	var cap := {str(pc.id): [Clock.day(w.time), Kindness.HAND_DAY_CAP]}
	var offered := 0
	for x in _others(w):
		for i in Regard.ideas(w, defs, pc, x):
			if float(i.v) < Regard.LEAST:
				return "one worth nothing: %s" % [i]
			offered += int(String(i.k) in hand)
		x.ai["helped"] = cap.duplicate(true)
		for i in Regard.ideas(w, defs, pc, x):
			if String(i.k) in hand:
				return "a hand past the day's cap: %s" % [i]
	if offered == 0:
		return "no village wanted a hand with anything"
	return ""


## Sleeps for real from `set`'s state, and compares with what was said.
func _slept(name: String, set_up: Callable, cmd: Dictionary, why := "rested") -> String:
	var w = fresh()
	var pc = w.pc_entity()
	for o in w.living_people():   # (nobody to rouse them: what no one could foresee is left out)
		o.ai.erase("raid")
	set_up.call(w, pc)
	Weather.update(w, defs)
	var said := Sleep.would_wake(w, defs, pc, bool(cmd.get("morning", false)))
	var c := cmd.duplicate()
	c["type"] = "sleep"
	c["begin"] = true
	var err := Commands.apply(w, defs, c)
	if err != "":
		return "%s: %s" % [name, err]
	Commands.rest_some(w, defs, pc, Commands.night_limit(w, defs))
	var woke := {}
	for ev in w.events:
		if ev.kind == "woke" and int(ev.who[0]) == pc.id:
			woke = ev
	if woke.is_empty():
		return "%s: never woke" % name
	if absi(int(woke.t) - int(said.t)) > 10 * 60 or String(woke.data.reason) != String(said.why) or (why != "" and String(said.why) != why):
		return "%s: said %02d:%02d (%s), woke %02d:%02d (%s)" % [name, Clock.hour(said.t), Clock.minute(said.t), said.why, Clock.hour(int(woke.t)), Clock.minute(int(woke.t)), woke.data.reason]
	if absf(float(pc.needs.rest) - float(said.rest)) > 1.0:
		return "%s: said %.1f rest, had %.1f" % [name, said.rest, pc.needs.rest]
	return ""


func _at_hour(w, h: float) -> void:
	w.time = w.time - w.time % Clock.DAY + int(h * Clock.HOUR)


func you_wake_when_it_says() -> String:
	var fed := func(w, pc, h: float, rest: float):
		_at_hour(w, h)
		for id in ["food", "water", "warmth"]:
			pc.needs[id] = 100.0
		pc.needs["rest"] = rest
	for r in [
			["a nap's worth short, still a night's least", func(w, pc): fed.call(w, pc, 21.0, 80.0), {}, "rested"],
			["the evening, tired", func(w, pc): fed.call(w, pc, 20.0, 35.0), {}, "rested"],
			["late, until morning", func(w, pc): fed.call(w, pc, 20.0, 80.0), {"morning": true}, "rested"],
			["worn out", func(w, pc): fed.call(w, pc, 22.0, 5.0), {}, ""],
			["thirsty", func(w, pc):
				fed.call(w, pc, 21.0, 20.0)
				pc.needs["water"] = 5.0, {}, "water"],
			["out in the winter cold", func(w, pc):
				w.time += 3 * int(defs.config.calendar.season_days) * Clock.DAY
				fed.call(w, pc, 21.0, 20.0)
				pc.needs["warmth"] = 40.0
				pc.inventory.clear(), {}, ""]]:
		var bad := _slept(r[0], r[1], r[2], r[3])
		if bad != "":
			return bad
	return ""


func short_of_what_you_know() -> String:
	var w = fresh()
	var pc = w.pc_entity()
	var o = _others(w)[0]
	var pid := Places.home_id(w, o)
	pc.ai["news"] = []
	w.entities[w.homestead].ai.erase("known")
	pc.pos = Places.area(w, Places.home_id(w, pc)).get_center()
	if not Known.short_of(w, defs, pid).is_empty() or str(Known.summary(w, defs, pid).facts).contains("Short of"):
		return "nothing known, and something said: %s" % [Known.short_of(w, defs, pid)]
	var Trade = load("res://sim/systems/trade.gd")
	var iron := roundi(float(Trade.base_worth(defs, "iron")) * 10.0)
	var it := {"k": "prices", "p": pid, "t": w.time, "w": {"iron": iron * 3, "hide": roundi(float(Trade.base_worth(defs, "hide")) * 10.0)}, "f": 10}
	News.learn(w, pc, it)
	var said := Known.short_words(w, defs, pid)
	if said != "Iron (today)":
		return "iron dear, all else fair: \"%s\"" % said
	w.time += 3 * Clock.DAY
	News.learn(w, pc, {"k": "store_empty", "p": pid, "t": w.time})
	said = Known.short_words(w, defs, pid)
	if said != "Food (today) and iron (3d ago)":
		return "stores near empty: \"%s\"" % said
	w.time += Clock.DAY
	News.learn(w, pc, {"k": "prices", "p": pid, "t": w.time, "w": {"iron": iron}, "f": 9})
	if Known.short_words(w, defs, pid) != "":
		return "mended since, still said: \"%s\"" % Known.short_words(w, defs, pid)
	w.record("help_answered", [pc.id, o.id], {"need": "short_food", "place": pid, "for": o.id, "choice": "no"}, true)
	w.time += Clock.DAY
	if Known.short_words(w, defs, pid) != "Food (1d ago)":
		return "asked for food: \"%s\"" % Known.short_words(w, defs, pid)
	w.time += (Known.TROUBLE_DAYS + 1) * Clock.DAY
	if Known.short_words(w, defs, pid) != "":
		return "long ago, still said: \"%s\"" % Known.short_words(w, defs, pid)
	for s in Places.stores(w, defs, Places.area(w, pid)):   # stood there, with empty stores
		s.storage.clear()
	pc.pos = Places.area(w, pid).get_center()
	load("res://sim/systems/priorities.gd").forget(w)
	if not Known.short_words(w, defs, pid).to_lower().contains("food"):
		return "standing among empty stores: \"%s\"" % Known.short_words(w, defs, pid)
	return ""


func _open_box(w, size: Vector2i) -> Vector2i:
	var pc = w.pc_entity()
	for r in range(6, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var o: Vector2i = pc.pos + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and _clear(w, Rect2i(o, size)):
					return o
	return Vector2i(-1, -1)


func _clear(w, r: Rect2i) -> bool:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			if not w.map.walkable(p) or w.structure_at(p) != null or Building.plan_at(w, defs, p) != null:
				return false
	return true


func a_caller_steps_inside() -> String:
	var w = fresh()
	var pc = w.pc_entity()
	var o := _open_box(w, Vector2i(9, 9))
	if o.x < 0:
		return "no open ground"
	var caller = _others(w)[0]
	for e in w.living_people():
		if e != pc and e != caller and e.pos != null and Rect2i(o, Vector2i(9, 9)).has_point(e.pos):
			e.pos = o + Vector2i(20, 0)
	caller.tier = 1
	caller.action = null
	w.opinions[Vector2i(pc.id, caller.id)] = 0.0
	w.add_structure(defs, "storehouse", o + Vector2i(3, 3), 0.0)
	var r := Rect2i(o + Vector2i(3, 3), Vector2i(3, 3))
	var door := Vector2i(r.position.x + 1, r.end.y - 1)
	for y in 3:
		for x in 3:
			var at := r.position + Vector2i(x, y)
			for from in [o + Vector2i(0, 4), o + Vector2i(4, 8), o + Vector2i(8, 0)]:
				var p := Places.by_person(w, defs, at, from, caller)
				if not r.has_point(p) or p == at or (p - at).length() > 1.5 or p == door:
					return "storehouse, someone at %s, from %s: %s" % [Vector2i(x, y), from - o, p - r.position]
				if AI._free_beside(w, Rect2i(at, Vector2i.ONE), from) != p:
					return "the villagers' own way differs"
	var middle := r.position + Vector2i(1, 1)
	w.add_structure(defs, "chest", r.position + Vector2i(0, 1), 0.0)
	if Places.by_person(w, defs, middle, o + Vector2i(0, 4), caller) == r.position + Vector2i(0, 1):
		return "stood on the chest"
	# Walked for real: called over, they come in and stand beside you.
	pc.pos = middle
	caller.pos = o + Vector2i(4, 8)
	caller.ai = {"commit": {"kind": "come", "for": pc.id, "until": w.time + 6 * Clock.HOUR}}
	for i in 60:
		if caller.action == null and (caller.pos - pc.pos).length() <= 1.5:
			break
		caller.ai["next_think"] = w.time + Clock.HOUR   # (their walk is the check's, begun as the AI begins it)
		if caller.action == null:
			AI._walk(w, defs, caller, AI._free_beside(w, Rect2i(pc.pos, Vector2i.ONE), caller.pos))
		Sim.run(w, defs, 10)
	if not r.has_point(caller.pos) or caller.pos == door or (caller.pos - pc.pos).length() > 1.5:
		return "called over, they stopped at %s" % [caller.pos - r.position]
	# A home shut to them, and the same one open.
	var w2 = fresh()
	var pc2 = w2.pc_entity()
	var hut = null
	for s in w2.structures:
		if String(s.type) == "hut" and Doors.household(w2, defs, s) == Places.home_id(w2, pc2):
			hut = s
	if hut == null:
		o = _open_box(w2, Vector2i(9, 9))
		hut = w2.add_structure(defs, "hut", o + Vector2i(3, 3), 0.0)
		pc2.bed = o + Vector2i(3, 3)
		w2.touch_bonds()
	var hr := Rect2i(int(hut.pos[0]), int(hut.pos[1]), 3, 3)
	pc2.pos = hr.position + Vector2i(1, 1)
	var from2 := hr.position + Vector2i(1, 5)
	var guest = null
	for x in _others(w2):
		if Doors.is_shut(w2, defs, hut, x):
			guest = x
			break
	if guest == null:
		return "no one the home is shut to (household \"%s\")" % Doors.household(w2, defs, hut)
	guest.tier = 1
	guest.pos = from2
	var front := Places.door_front(w2, hr)
	if Places.by_person(w2, defs, pc2.pos, from2, guest) != front or front.y != hr.end.y:
		return "shut out, they stand at %s, the door is at %s" % [Places.by_person(w2, defs, pc2.pos, from2, guest) - hr.position, front - hr.position]
	guest.ai = {"calling": {"from": w2.time, "until": w2.time + 6 * Clock.HOUR, "met": false, "packed": true}}
	guest.pos = front
	if not Kindness.act_calling(w2, defs, guest) or not bool(guest.ai.calling.met):
		return "at the shut door, they don't call"
	w2.opinions[Vector2i(pc2.id, guest.id)] = 60.0
	if Doors.is_shut(w2, defs, hut, guest):
		return "the door stayed shut"
	var inside := Places.by_person(w2, defs, pc2.pos, from2, guest)
	if not hr.has_point(inside):
		return "the door open to them, they stand at %s" % [inside - hr.position]
	return ""


func villagers_sit_to_it() -> String:
	var w = fresh()
	var o = _others(w)[0]
	o.skills["magic"] = 3.0
	o.ai["traits"] = ["curious", "ambitious"]
	o.tier = 1
	var fire = null
	for s in w.structures:
		if s.has("fire_t") or defs.get_def("structures", s.type).has("burns"):
			fire = s
			break
	if fire == null:
		return "no fire"
	var day := 0
	while Parity._roll(w, o, Parity.SALT_X) >= Parity.EXPERIMENT_BOTH:
		w.time += Clock.DAY
		day += 1
		if day > 2000:
			return "their day never comes"
	w.time -= w.time % Clock.DAY
	fire["fuel"] = 20.0
	fire["lit"] = true
	var mark: int = w.events.size()
	Parity.day(w, defs)
	if o.ai.has("experimented"):
		return "made at the day's turn, out of sight"
	w.time += Parity.EVENING * Clock.HOUR
	o.pos = Vector2i(int(fire.pos[0]), int(fire.pos[1]) + 1)
	o.action = null
	if w.warmth_at(o.pos) <= 0.0:
		return "the fire is not lit: %s" % [fire]
	Parity.hour(w, defs)
	if o.action == null or String(o.action.type) != "experiment":
		return "they don't sit to it: %s" % [o.action]
	var began: int = w.time
	while o.action != null and String(o.action.type) == "experiment" and w.time < began + 6 * Clock.HOUR:
		o.needs = {} if o.needs.is_empty() else o.needs
		for k in o.needs:
			o.needs[k] = 90.0
		fire["fuel"] = 20.0
		Sim.run(w, defs, 300)
	if w.time - began < 4 * Clock.HOUR or not o.ai.has("experimented"):
		return "at it %d minutes, finished: %s" % [(w.time - began) / 60, o.ai.has("experimented")]
	for ev in w.events.slice(mark):
		if ev.kind in ["learned_spell", "experiment_failed", "seeking_killed"] and int(ev.who[0]) == o.id:
			return ""
	return "it ended in nothing"


const Codec := preload("res://sim/save/codec.gd")
const Work := preload("res://sim/systems/work.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Animals := preload("res://sim/systems/animals.gd")

func rubble_leaves_the_ground_about_it() -> String:
	var w = fresh()
	var at := _open_box(w, Vector2i(9, 9)) + Vector2i(4, 4)
	for want in [["grass", "grass"], ["meadow", "meadow"], ["fescue", "meadow"], ["forest", "forest_floor"], ["rock", "grass"]]:
		for dy in range(-4, 5):
			for dx in range(-4, 5):
				w.map.set_terrain(at + Vector2i(dx, dy), want[0])
		for dx in [-1, 0, 1]:   # (rubble beside it is looked past)
			w.map.set_terrain(at + Vector2i(dx, 0), "rubble")
		Work.work_out(w, defs, at)
		if w.map.terrain_at(at) != want[1]:
			return "among %s it left %s" % [want[0], w.map.terrain_at(at)]
		var again = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world
		if again.map.terrain_at(at) != want[1]:
			return "among %s, after a reload it is %s" % [want[0], again.map.terrain_at(at)]
	return ""


func a_dog_of_yours_is_no_stray() -> String:
	var w = fresh()
	var pc = w.pc_entity()
	var dog = Animals.spawn_at(w, defs, "dog", pc.pos + Vector2i(1, 0))
	if dog.name != "Stray dog":
		return "one nobody keeps is '%s'" % dog.name
	for k in 6:
		Companion.eat(w, defs, pc, dog, "dried_meat")
	if Companion.keeper(w, dog) != pc or dog.name != "Dog":
		return "following you it is '%s'" % dog.name
	dog.name = "Stray dog"   # (as an old save has it)
	Companion.day(w, defs)
	if dog.name != "Dog":
		return "an old save's is still '%s'" % dog.name
	if String(defs.get_def("animals", "dog").label) != "Dog":
		return "the kind is still called '%s'" % defs.get_def("animals", "dog").label
	dog.ai["fed_day"] = Clock.day(w.time) - 9
	for k in 40:
		if Companion.keeper(w, dog) != null:
			Companion.day(w, defs)
	if Companion.keeper(w, dog) != null or dog.name != "Stray dog":
		return "gone its own way it is '%s'" % dog.name
	dog.ai["named"] = 1
	dog.name = "Bracken"
	Companion.plain_name(defs, dog, true)
	return "" if dog.name == "Bracken" else "a name given was lost: '%s'" % dog.name


## mercenaries_kind: the kind of village that fights for pay is called mercenaries wherever it is named.
func guards_are_mercenaries() -> String:
	var kind: Dictionary = defs.config.mapgen.kinds.filter(func(k): return String(k.id) == "guards")[0]
	if String(kind.site.words) != "a village of mercenaries":
		return "Strike Out calls it '%s'" % kind.site.words
	for f in ["help", "event_text", "news_text", "between_screens", "new_world_screen", "ways_text"]:
		var text := FileAccess.get_file_as_string("res://view/%s.gd" % f).to_lower()
		for bad in ["guard village", "guards village", "village of guards"]:
			if text.contains(bad):
				return "%s.gd still says '%s'" % [f, bad]
	return ""
