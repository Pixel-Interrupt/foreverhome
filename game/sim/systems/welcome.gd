extends RefCounted
## 0.96 (playtest: "Suddenly I have someone named Hulda in my village, where the fuck did they come
## from?"; the designer chose: ask the head first). Someone moving of their own accord (Moving.day)
## asks the head of the village they'd move to (Trouble.decider) before they go:
##  - **No head** (nobody lives there, or nobody decides): they go.
##  - **An NPC head** says yes with chance clamp(BASE + regard/100, LEAST, MOST) of the head's regard
##    for them (`world.rng`); kin or a friend of the head always. Their own housemates: no asking.
##  - **The player heads it**: a petition of kind "settle" (Petitions' modal card): Take them in
##    (they move now, +THANKS) or Turn them away (−SNUB; they don't ask there again for REST_DAYS).
##    Left unanswered, it lapses as a no with nothing owed. While another petition waits, or in a
##    skip, they don't ask today (they may tomorrow: Moving's daily chance).
## A refusal is remembered on the asker (`ai.turned_from` {place: day}), so `better_place` passes
## over that village for REST_DAYS. Whole numbers only (rule 7).
## Ties and cost: Moving's daily chance, the head rule (Trouble), Petitions' card, regard; one
## dictionary look per mover per day.
const Lazy := preload("res://sim/core/lazy.gd")
const Words := preload("res://sim/core/words.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const KIND := "settle"
const HOURS := 24
const BASE := 0.5
const LEAST := 0.1
const MOST := 0.95
const REST_DAYS := 30
const THANKS := 6.0
const SNUB := 4.0
const TURNED := "turned_from"


static func _trouble():
	return Lazy.l("res://sim/systems/trouble.gd")


## Whether `e` was turned away from `pid` lately.
static func turned_from(world, e, pid: String) -> bool:
	var t = e.ai.get(TURNED)
	return t is Dictionary and t.has(pid) and Clock.day(world.time) - int(t[pid]) < REST_DAYS


static func _turned(world, e, pid: String) -> void:
	var t: Dictionary = (e.ai.get(TURNED) if e.ai.get(TURNED) is Dictionary else {}).duplicate()
	for k in t.keys():   # (forget the old ones)
		if Clock.day(world.time) - int(t[k]) >= REST_DAYS:
			t.erase(k)
	t[pid] = Clock.day(world.time)
	e.ai[TURNED] = t


## Moving.day's mover `e` would go to `to`: true when they may go now (else they ask, or were refused).
static func may_move(world, defs, e, to: String, why: String) -> bool:
	if turned_from(world, e, to):
		return false
	var head = _trouble().decider(world, defs, to)
	if head == null or head.id == e.id or not head.alive:
		return true
	if head.id == world.pc:
		if world.skipping:   # (nobody to ask in a skip: the player's own regard decides, as a head's would)
			return _npc_says_yes(world, head, e, to)
		_ask(world, defs, e, to, why)
		return false
	return _npc_says_yes(world, head, e, to)


static func _npc_says_yes(world, head, e, to: String) -> bool:
	for b in Social.bonds_between(world, head.id, e.id):   # kin, a partner, or a friend of the head's
		if String(b.type) in ["friend", "partner", "parent"]:
			return true
	var p := clampf(BASE + Social.opinion(world, head.id, e.id) / 100.0, LEAST, MOST)
	if world.rng.randf() < p:
		return true
	_turned(world, e, to)
	world.record("turned_away_settler", [head.id, e.id], {"place": to}, false)
	return false


static func _ask(world, defs, e, to: String, why: String) -> void:
	var Petitions = Lazy.l("res://sim/systems/petitions.gd")
	if not Petitions.pending(world).is_empty():
		return
	var Moving = Lazy.l("res://sim/systems/moving.gd")   # 1.5 (partners_move_together): who would come with them
	var mates: Array = Moving.partners_in(world, e, Places.home_id(world, e)) if Moving.all_follow(world, defs, e, to) else []
	Petitions.arrive(world, defs, {"mates": mates.map(func(m): return String(m.name)), "kind": KIND, "need": KIND, "from": int(e.id), "who": int(e.id), "nm": String(e.name),
			"place": to, "far_name": Places.label(world, to), "home": Places.home_id(world, e), "why": why, "hours": HOURS})


static func owns(kind: String) -> bool:
	return kind == KIND


static func stale(world, defs, p: Dictionary) -> String:
	var e = world.entities.get(int(p.get("who", -1)))
	var pid := String(p.get("place", ""))
	if e == null or not e.alive:
		return "%s is dead." % String(p.get("nm", "They"))
	if not world.place_ids.has(pid):
		return "%s is no more." % String(p.get("far_name", "The village"))
	if Places.home_id(world, e) == pid:
		return "%s lives in %s already." % [String(e.name), Places.label(world, pid)]
	var head = _trouble().decider(world, defs, pid)
	if head == null or head.id != world.pc:
		return "You don't head %s now." % Places.label(world, pid)
	return ""


const WHY := {"food": "there's too little to eat at home", "bed": "there's no bed for them at home", "fire": "the hearth at home is cold",
		"people": "they'd rather be among your people", "comfort": "they want more than home gives them", "view": "your people think as they do",
		"homesick": "they can't settle where they are", "faith": "your people follow their god", "hollow": "the land about their home is going grey",
		"company": "they're lonely where they are", "asked": "one of your people asked them to"}


static func words(world, _defs, p: Dictionary) -> String:
	var from := String(p.get("home", ""))
	return "%s%s asks to come and live in %s: %s.%s As its head, it's yours to say." % [String(p.get("nm", "Someone")),
			(" of " + Places.label(world, from)) if from != "" and world.place_ids.has(from) else "", String(p.get("far_name", "the village")),
			WHY.get(String(p.get("why", "")), "life looks better there"),
			"" if p.get("mates", []).is_empty() else " %s, their partner%s, would come too." % [Words.and_list(p.mates), "s" if p.mates.size() > 1 else ""]]


static func lapse_words(_p: Dictionary) -> String:
	return "Leave it unanswered and they look elsewhere."


static func options(world, defs, p: Dictionary) -> Array:
	var ok: bool = stale(world, defs, p) == ""
	var nm := String(p.get("nm", "They"))
	var bed: bool = Places.free_bed(world, defs, Places.area(world, String(p.get("place", "")))).x >= 0 if ok else false
	return [{"id": "take_in", "label": "Take them in", "can": ok, "sub": "%s moves in%s. They think better of you." % [nm, " and takes a free bed" if bed else " (there's no free bed: they'll sleep where they can)"]},
			{"id": "turn_away", "label": "Turn them away", "can": true, "sub": "%s looks elsewhere, and thinks a little less of you." % nm}]


static func answered(world, defs, p: Dictionary, choice: String) -> void:
	if stale(world, defs, p) != "":
		return
	var e = world.entities.get(int(p.get("who", -1)))
	var pid := String(p.get("place", ""))
	var pc = world.pc_entity()
	if choice == "take_in":
		Social.shift(world, e.id, pc.id, THANKS)
		Lazy.l("res://sim/systems/moving.gd").go(world, defs, e, pid, String(p.get("why", "")))
		return
	_turned(world, e, pid)
	if choice == "turn_away":
		Social.shift(world, e.id, pc.id, -SNUB)
		world.record("turned_away_settler", [pc.id, e.id], {"place": pid}, true)
