extends SceneTree
## 1.6 (strangers_unease, unease_name): a stranger whose business people can't explain (sim/systems/unease.gd). Check
## names (`check_unease160.gd::<name>`) are the asks ledger's proof:
##  - asked_then_told: a stranger studying a village's building is asked their business, at it again is told to
##    leave, and is never set on before both, nor in the hour they are given to go;
##  - cover_is_ordinary: walking in, standing about, and sleeping there is nothing; by a store it is nothing while they
##    talk to people, and somebody they like may stare all day;
##  - it_is_safety: what they saw is a part of the Safety need while the stranger is there, and gone when they go; it
##    fades in FADE_DAYS;
##  - bold_sets_on: told to go and still there, a village with a bold head sets on them; a timid one shuts its doors
##    and watches its stores;
##  - in_the_players_village: a stranger who pries where the player is head is asked by a housemate, and it is the
##    player's to say whether they go;
##  - the_name_gets_about: told to go, they are known to make people uneasy; who has heard it is uneasy the sooner;
##  - traders_are_let_be: a village life lived for a day and a half with its traders and callers: nobody asked their business.
##   godot --headless --path game --script res://tools/check_unease160.gd [-- --only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Args := preload("res://tools/args.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const News := preload("res://sim/systems/news.gd")
const Repute := preload("res://sim/systems/repute.gd")
const Standing := preload("res://sim/systems/standing.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Theft := preload("res://sim/systems/theft.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Unease := preload("res://sim/systems/unease.gd")
const EventText := preload("res://view/event_text.gd")

const UTC := "2026-12-31T00:00:00Z"
const NAMES := ["asked_then_told", "cover_is_ordinary", "it_is_safety", "bold_sets_on", "in_the_players_village", "the_name_gets_about", "traders_are_let_be"]
const LEFT_HOURS := 36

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


## The player, a stranger, in the biggest other village by day, its people awake about them and thinking nothing of them.
func _there() -> Array:
	var w := World.new()
	w.found(defs, 5, UTC)
	w._defs = defs
	w.time += 12 * Clock.HOUR - w.time % Clock.DAY
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var best := ""
	for p in w.map.places:
		var pid := String(p.id)
		if pid != home and w.place_ids.has(pid) and (best == "" or Places.members(w, pid).size() > Places.members(w, best).size()):
			best = pid
	_gather(w, best, pc, Places.members(w, best))
	return [w, best, Places.members(w, best).filter(func(m): return m.kind == "person")]


## `x` set down in the middle of `pid`, `folk` awake a few tiles off.
func _gather(w, pid: String, x, folk: Array) -> void:
	var c: Vector2i = Places.area(w, pid).get_center()
	x.pos = c
	x.tier = 1
	x.action = null
	for i in folk.size():
		var o = folk[i]
		o.pos = c + Vector2i(2 + i % 3, -1 + i % 3)
		o.tier = 1
		o.action = null
		o.in_break = false
		w.opinions.erase(Vector2i(o.id, x.id))


## An hour of `x` studying there, `n` times over.
func _stare(w, x, n: int) -> void:
	for i in n:
		x.action = {"type": "study", "structure": -1, "plan": "hut"}
		w.time += Clock.HOUR
		Unease.hour(w, defs)
		x.action = null


func _count(w, kind: String) -> int:
	return w.events.filter(func(e): return String(e.kind) == kind).size()


func asked_then_told() -> String:
	var t := _there()
	var w = t[0]
	var pc = w.pc_entity()
	_stare(w, pc, 1)
	if _count(w, "asked_business") != 1 or _count(w, "told_to_leave") != 0:
		return "after an hour: asked %d, told %d (%s)" % [_count(w, "asked_business"), _count(w, "told_to_leave"), t[2].map(func(o): return Unease.of(w, o, pc.id))]
	var ev: Dictionary = w.events.filter(func(e): return String(e.kind) == "asked_business")[0]
	print("  " + EventText.told(ev, w, defs))
	var hours := 1
	while _count(w, "told_to_leave") == 0 and hours < 8:
		_stare(w, pc, 1)
		hours += 1
	if _count(w, "told_to_leave") != 1 or _count(w, "asked_business") != 1:
		return "at it for %d hours: asked %d, told %d" % [hours, _count(w, "asked_business"), _count(w, "told_to_leave")]
	ev = w.events.filter(func(e): return String(e.kind) == "told_to_leave")[0]
	print("  after %d hours: %s" % [hours, EventText.told(ev, w, defs)])
	if hours < 2:
		return "told to go in the same hour as asked"
	Bent.hour(w, defs)
	if _count(w, "set_upon") != 0:
		return "set on with no time to go"
	var text: String = Codec.to_json(Codec.to_dict(w, defs, "t"))
	var r = Codec.from_dict(JSON.parse_string(text), defs).world
	var again: Dictionary = Codec.to_dict(r, defs, "t")
	again["saved_at_utc"] = JSON.parse_string(text).saved_at_utc   # (the clock's own second)
	if Codec.to_json(again) != text:
		return "a save doesn't come back the same"
	if not Bent.banned_from(r, r.pc_entity(), t[1]):
		return "forgotten by a save"
	w.time += Unease.BARRED_DAYS * Clock.DAY
	return "still barred days after" if Bent.banned_from(w, pc, t[1]) else ""


func cover_is_ordinary() -> String:
	var t := _there()
	var w = t[0]
	var pc = w.pc_entity()
	var stores: Array = Places.stores(w, defs, Places.area(w, t[1]))
	if stores.is_empty():
		return "no store to stand by"
	var far: Vector2i = Places.area(w, t[1]).position
	for i in 10:   # standing about, away from the stores, then asleep
		pc.pos = far if not stores.any(func(s): return maxi(absi(int(s.pos[0]) - far.x), absi(int(s.pos[1]) - far.y)) <= Unease.NEAR_STORE) else Places.area(w, t[1]).end - Vector2i.ONE
		pc.action = {"type": "sleep"} if i >= 5 else null
		w.time += Clock.HOUR
		Unease.hour(w, defs)
	if t[2].any(func(o): return o.ai.has("unease")):
		return "standing about made them uneasy"
	pc.pos = Vector2i(int(stores[0].pos[0]), int(stores[0].pos[1])) + Vector2i(1, 1)
	for o in t[2]:
		o.pos = pc.pos + Vector2i(2, 0)
	pc.action = null
	for i in 6:
		w.time += Clock.HOUR
		w.record("chatted", [pc.id, t[2][0].id], {})
		Unease.hour(w, defs)
	if t[2].any(func(o): return o.ai.has("unease")):
		return "by the stores, talking to people, made them uneasy"
	for i in Unease.STORE_HOURS + 1:
		w.time += Clock.HOUR
		Unease.hour(w, defs)
	if _count(w, "asked_business") != 1:
		return "by the stores for hours with a word to nobody: asked %d" % _count(w, "asked_business")
	t = _there()
	w = t[0]
	for o in t[2]:
		Social.shift(w, o.id, w.pc, 40.0)
	_stare(w, w.pc_entity(), 8)
	return "somebody they like was asked their business" if _count(w, "asked_business") != 0 else ""


func it_is_safety() -> String:
	var t := _there()
	var w = t[0]
	var pc = w.pc_entity()
	var o = t[2][0]
	var c: Dictionary = defs.get_def("needs", "safety").change
	var was: float = Standing.safety(w, defs, o, c).target
	_stare(w, pc, 2)
	var parts: Dictionary = Standing.safety(w, defs, o, c)
	if not parts.has("stranger") or float(parts.stranger) >= 0.0 or float(parts.target) >= was:
		return "no part of their safety: %s, was %.0f" % [parts, was]
	print("  %.0f of %s's safety" % [parts.stranger, o.name])
	pc.pos = Places.area(w, t[1]).position - Vector2i(6, 6)
	if Standing.safety(w, defs, o, c).has("stranger"):
		return "still on their mind once gone"
	pc.pos = Places.area(w, t[1]).get_center()
	w.time += Unease.FADE_DAYS * Clock.DAY
	return "never forgotten" if Standing.safety(w, defs, o, c).has("stranger") else ""


func bold_sets_on() -> String:
	for bold in [true, false]:
		var t := _there()
		var w = t[0]
		var pc = w.pc_entity()
		var head = Trouble.decider(w, defs, t[1])
		if head == null:
			return "nobody heads it"
		head.ai["traits"] = load("res://sim/systems/traits.gd").of(defs, head).filter(func(x): return not String(x) in ["bold", "timid"]) + ["bold" if bold else "timid"]
		_stare(w, pc, 6)
		var u: Dictionary = pc.ai.get(Bent.UNWELCOME, {})
		if not u.has("pry"):
			return "never told to go"
		u["t"] = w.time
		if Unease.sets_on(w, defs, t[1], u):
			return "set on with no time to go"
		w.time += Unease.GRACE
		var warlike: bool = Bent.strength(w, defs, t[1], "warlike") >= Unease.WARLIKE
		if Unease.sets_on(w, defs, t[1], u) != (bold or warlike):
			return "%s head, warlike %s: sets on them %s" % ["a bold" if bold else "a timid", warlike, not bold]
		if not t[2].any(func(o): return Unease.wary(w, o, pc.id)):
			return "nobody keeps an eye on the stores"
	return ""


func in_the_players_village() -> String:
	for heads in [true, false]:
		var msg := _home_pried_in(heads)
		if msg != "":
			return "the player %s: %s" % ["its head" if heads else "not its head", msg]
	return ""


func _home_pried_in(heads: bool) -> String:
	var w := World.new()
	w.found(defs, 5, UTC)
	w._defs = defs
	w.time += 12 * Clock.HOUR - w.time % Clock.DAY
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var x = w.living_people().filter(func(o): return o.kind == "person" and Places.home_id(w, o) != home and Places.home_id(w, o) != "" and w.place_ids.has(Places.home_id(w, o)))[0]
	var folk: Array = Places.members(w, home).filter(func(m): return m.kind == "person" and m.id != pc.id)
	w.entities[int(w.place_ids[home])].ai["head"] = pc.id if heads else folk[0].id
	if (Trouble.decider(w, defs, home) == pc) != heads:
		return "who heads it"
	_gather(w, home, x, folk)
	pc.pos = x.pos + Vector2i(1, 0)
	_stare(w, x, 1)
	var asked: Array = w.events.filter(func(e): return String(e.kind) == "asked_business")
	if asked.size() != 1 or int(asked[0].who[0]) == pc.id:
		return "a housemate asks them: %s" % [asked]
	_stare(w, x, 5)
	if not heads:
		return "" if Bent.banned_from(w, x, home) else "never told to go"
	var p: Dictionary = Petitions.pending(w)
	if String(p.get("pry", "")) != "study":
		return "the player heads it, and isn't asked: %s" % [p]
	var E = load("res://sim/systems/expel.gd")
	print("  " + E.words(w, defs, p))
	print("  %s" % [E.options(w, defs, p)[0].sub])
	E.answered(w, defs, p, "tell")
	return "" if Bent.banned_from(w, x, home) else "told by the player, and not barred"


func the_name_gets_about() -> String:
	var t := _there()
	var w = t[0]
	var pc = w.pc_entity()
	_stare(w, pc, 6)
	for ev in w.events.filter(func(e): return String(e.kind) in ["asked_business", "told_to_leave"]):
		Repute.from_event(w, defs, ev)
	if not pc.ai.get("deeds", {}).has("prier"):
		return "no name for it: %s" % [pc.ai.get("deeds", {})]
	var knew = t[2].filter(func(o): return Repute.heard_as(w, o, pc.id, "prier") >= 5.0)
	if knew.is_empty():
		return "nobody there has word of it"
	var far = w.living_people().filter(func(o): return o.kind == "person" and o != pc and not o in t[2] and Places.home_id(w, o) != Places.home_id(w, pc))[0]
	News.tell(w, defs, knew[0], far, 24)
	Repute.chatted(w, defs, knew[0], far, 1.0)
	if Repute.heard_as(w, far, pc.id, "prier") < 5.0:
		return "it never got about"
	var other = w.living_people().filter(func(o): return o.kind == "person" and o != pc and o != far and not o in t[2] and Places.home_id(w, o) != Places.home_id(w, pc) and w.place_ids.has(Places.home_id(w, o)) and Repute.heard_as(w, o, pc.id, "prier") < 5.0)[0]
	for o in [far, other]:   # the same thing seen by one who has heard and one who hasn't, thinking the same of them
		w.opinions[Vector2i(o.id, pc.id)] = w.opinions.get(Vector2i(other.id, pc.id), 0.0)
		_gather(w, Places.home_id(w, o), pc, [o])
		pc.ai.erase(Unease.PRYING)
		pc.ai.erase(Bent.UNWELCOME)
		_stare(w, pc, 1)
	var a: float = float(far.ai.get("unease", {}).get(str(pc.id), [0.0])[0])
	var b: float = float(other.ai.get("unease", {}).get(str(pc.id), [0.0])[0])
	return "" if a > b and b > 0.0 else "forewarned %.1f, not %.1f" % [a, b]


func traders_are_let_be() -> String:
	var w := World.new()
	w.found(defs, 11, UTC)
	w._defs = defs
	var guests := {}
	for h in LEFT_HOURS:
		Sim.run(w, defs, Clock.HOUR)
		var pc = w.pc_entity()
		for id in pc.needs:
			pc.needs[id] = 100.0
		pc.hp = pc.hp_max
		for x in w.living_people():
			if x.tier == 1 and Unease._strange_ground(w, x) != "":
				guests[x.id] = true
	print("  %d strangers on a village's ground in %d hours, %d asked their business" % [guests.size(), LEFT_HOURS, _count(w, "asked_business")])
	return "" if _count(w, "asked_business") == 0 else "%s" % [w.events.filter(func(e): return String(e.kind) == "asked_business")]
