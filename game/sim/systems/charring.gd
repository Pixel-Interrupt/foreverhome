extends RefCounted
## Charring in a loaded smelter (1.3, charcoal_unattended; the designer: "auto charcoal - I hate
## making charcoal, it's boring as shit. Maybe allow players and villagers to load up a smelter (not
## a forge or a hut) with firewood, toggle something on, and it just makes and stores charcoal until
## the firewood runs out?"; then the shape: both this and a Make charcoal chore, "and, stop allowing
## it as fuel").
##
## A building whose kind `chars` a process (the smelter: make_charcoal) can be set going: the
## command `char {structure, load}` from beside it (a building of the actor's own home, its store
## holding a round's input once `load` from the pack is put in, nobody at work at it). Then, every
## game minute with the fires (Fire.tick) and the day step's day (Chronicle), it works the process's
## round by itself at the round's own pace (`labour_minutes`): the inputs out of its store and the
## outputs in, through the ledger (four firewood, two charcoal), until its store holds less than a
## round's input (or no room for what it makes). It ends there by itself: the leftover logs stay,
## event `charred` [structure] {type, n (made), why: "done" | "full"}. `char {structure, stop}` ends
## it early (nothing half-made is lost: a round's logs leave the store only when it is done).
## While it chars, nothing is worked at it (Work.check, Textiles.can_do): no smelt.
##
## State, whole numbers only: `char` {t: seconds into the round, n: made so far, by: who set it
## going} on the structure (codec: `char`).
##
## 1.3.2 (smelter_sheet; the designer: "should be a toggle that slides"): set going by the player it is a
## switch that stays on (`on`: 1): out of wood, or with no room for what it makes, it waits (`idle`: 1)
## rather than ending, smelting is worked at it as if it were off, and it starts again by itself once a
## round's wood and room are there and nobody is at work at it. A villager's run ends by itself as before.
## One rule for the wood: while `char` stands on a smelter, no fire is fed from its store (`holds_wood`).
##
## Driven by: the household's want for charcoal (Priorities' home_craft make_charcoal, which `feeds`
## its smith's smelt, and HomeCrafts' `_hearths_spare`: the hearths' wood first). A household whose
## smelter stands free meets that want by loading it (HomeCrafts.job's `oven`, every tier), with the
## wood past what its hearths want; the charcoal coming in a loaded smelter counts as had (`coming`),
## so nobody chars by hand beside it. The player's own household has no such want (make_charcoal is
## `not_pc_home`): the player loads it, or asks a housemate (ChoreList's `char` chore, honoured by
## regard as any ask).
## Over-optimised: the wood is chopped, and chopping wears the woods (the land's own numbers, as any
## firewood); a village that chars everything it fells strips its reach and walks ever further for
## its hearths' wood (AI's long walk), and its hearths come first.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const KEY := "char"
const NONE := {}

static var _defs_seen = null
static var _kinds := {}   # structure type -> the process it chars, fixed by the data


## The process a structure kind chars ("" for none: a forge, a hut).
static func process_of(defs, type: String) -> String:
	if not is_same(_defs_seen, defs):
		_defs_seen = defs
		_kinds = {}
		for id in defs.ids("structures"):
			var pid := String(defs.get_def("structures", id).get("chars", ""))
			if pid != "" and defs.has("processes", pid):
				_kinds[String(id)] = pid
	return String(_kinds.get(type, ""))


static func charring(s) -> bool:
	return s is Dictionary and s.has(KEY) and not s[KEY].has("idle")


## 1.3.2: whether the switch is on: charring now, or waiting for wood.
static func switched(s) -> bool:
	return s is Dictionary and s.has(KEY)


## 1.3.2: whether the `item` in `s`'s store is kept for charring (no fire is fed from it).
static func holds_wood(defs, s, item := "") -> bool:
	if not switched(s):
		return false
	var pid := process_of(defs, String(s.type))
	return pid != "" and (item == "" or item == String(round_of(defs, pid)[0]))


## 1.3.2: whether `s` has a round's wood in it and room for what it makes.
static func can_run(defs, s: Dictionary) -> bool:
	var r := round_of(defs, process_of(defs, String(s.type)))
	return Inventory.count(s.storage, String(r[0])) >= int(r[1]) and Places.room_for(defs, s, String(r[2]))


## [input item, its qty, output item, its qty, round seconds] of process `pid`.
static func round_of(defs, pid: String) -> Array:
	var d: Dictionary = defs.get_def("processes", pid)
	return [String(d.inputs[0].item), int(d.inputs[0].qty), String(d.outputs[0].item), int(d.outputs[0].qty), maxi(60, int(float(d.get("labour_minutes", 60)) * 60.0))]


## The buildings of `home` that char (charring or not), in the area's order.
static func ovens(world, defs, home: Rect2i) -> Array:
	var out := []
	if home.size == Vector2i.ZERO:
		return out
	for s in Places.in_area(world, home):
		if process_of(defs, String(s.type)) != "" and s.has("storage"):
			out.append(s)
	return out


## The first building of `home` that chars `pid` and stands free (not charring, nobody at work at
## it), or null.
static func free_oven(world, defs, home: Rect2i, pid: String):
	for s in ovens(world, defs, home):
		if process_of(defs, String(s.type)) == pid and not charring(s) and worker_at(world, defs, s) == null:
			return s
	return null


## What the charring buildings of `home` will yet make of `item` from the input in their stores.
static func coming(world, defs, home: Rect2i, item: String) -> int:
	var n := 0
	for s in ovens(world, defs, home):
		if not charring(s):
			continue
		var r := round_of(defs, process_of(defs, String(s.type)))
		if String(r[2]) == item:
			n += Inventory.count(s.storage, String(r[0])) / int(r[1]) * int(r[3])
	return n


## Someone at work at `s` (a round of any process it serves, beside it), or null.
static func worker_at(world, defs, s: Dictionary):
	var Work = Lazy.l("res://sim/systems/work.gd")
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var tags: Array = defs.get_def("structures", s.type).get("station_tags", [])
	for id in world.entity_ids():
		var e = world.entities[id]
		if not e.alive or e.action == null or String(e.action.get("type", "")) != "work" or e.pos == null:
			continue
		if Work.at_station(defs.get_def("processes", String(e.action.process)).get("requires", NONE), tags) and Fire.touches(defs, s, e.pos):
			return e
	return null


## Why `e` can't set `s` charring with `put_in` of the input from their pack put in first ("" if they can).
static func refusal(world, defs, e, s, put_in := 0) -> String:
	if s == null:
		return "There's nothing here to char in."
	var pid := process_of(defs, String(s.type))
	var label := String(defs.get_def("structures", s.type).get("label", "building")).to_lower()
	if pid == "":
		return "Only a smelter chars firewood by itself."
	if e.pos == null or not Lazy.l("res://sim/systems/fire.gd").touches(defs, s, e.pos):
		return "Stand beside the %s." % label
	if not Places.home_area(world, e).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
		return "That %s isn't your household's." % label
	if charring(s):
		return "The %s is charring already." % label
	if worker_at(world, defs, s) != null:
		return "Someone is working at the %s." % label
	var r := round_of(defs, pid)
	var word := String(defs.get_def("items", String(r[0])).get("label", r[0])).to_lower()
	if Inventory.count(s.storage, String(r[0])) + mini(maxi(0, put_in), Inventory.count(e.inventory, String(r[0]))) < int(r[1]):
		return "Load it with at least %d %s first." % [int(r[1]), word]
	if not Places.room_for(defs, s, String(r[0])) and put_in > 0 and Inventory.count(s.storage, String(r[0])) <= 0:
		return "The %s's store has no room for %s." % [label, word]
	if not Places.room_for(defs, s, String(r[2])):
		return "The %s's store has no room for what it makes." % label
	return ""


## `e` sets `s` charring, `put_in` of the input from their pack put into its store first. "" or why not.
static func start(world, defs, e, s, put_in := 0) -> String:
	var why := refusal(world, defs, e, s, put_in)
	if why != "":
		return why
	var r := round_of(defs, process_of(defs, String(s.type)))
	var n := mini(maxi(0, put_in), Inventory.count(e.inventory, String(r[0])))
	if n > 0:
		Inventory.move(e.inventory, s.storage, String(r[0]), n)   # (a move: the ledger is unchanged)
	var stays := switched(s) or int(e.id) == int(world.pc)
	s[KEY] = {"t": 0, "n": 0, "by": int(e.id)}
	if stays:
		s[KEY]["on"] = 1
	world.record("char_begun", [e.id, int(s.id)], {"type": String(s.type), "logs": Inventory.count(s.storage, String(r[0])), "loaded": n})
	return ""


## 1.3.2: why `e` can't work the switch on `s`, or put wood in it for charring ("" if they can).
static func hand_refusal(world, defs, e, s) -> String:
	if s == null or process_of(defs, String(s.type)) == "":
		return "Only a smelter chars firewood by itself."
	var label := String(defs.get_def("structures", s.type).get("label", "building")).to_lower()
	if e.pos == null or not Lazy.l("res://sim/systems/fire.gd").touches(defs, s, e.pos):
		return "Stand beside the %s." % label
	if not Places.home_area(world, e).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
		return "That %s isn't your household's." % label
	return ""


## 1.3.2: `e` turns the switch on: it chars now if it can (`start`), else waits for wood. "" or why not.
static func switch_on(world, defs, e, s) -> String:
	var why := hand_refusal(world, defs, e, s)
	if why != "":
		return why
	if switched(s):
		return "It is on already."
	if can_run(defs, s) and worker_at(world, defs, s) == null:
		return start(world, defs, e, s)
	s[KEY] = {"t": 0, "n": 0, "by": int(e.id), "on": 1, "idle": 1}
	return ""


## 1.3.2: why `e`'s carried wood can't go in for charring ("" if it can).
static func put_refusal(world, defs, e, s) -> String:
	var why := hand_refusal(world, defs, e, s)
	if why != "":
		return why
	var item := String(round_of(defs, process_of(defs, String(s.type)))[0])
	if Inventory.count(e.inventory, item) <= 0:
		return "You carry no %s." % String(defs.get_def("items", item).get("label", item)).to_lower()
	if not Places.room_for(defs, s, item):
		return "Its store has no room for more."
	return ""


## 1.3.2: all the wood `e` carries goes into `s` for charring, on or off; on and waiting, it starts at
## once. "" or why not.
static func put_wood(world, defs, e, s) -> String:
	var why := put_refusal(world, defs, e, s)
	if why != "":
		return why
	var item := String(round_of(defs, process_of(defs, String(s.type)))[0])
	var n := Inventory.count(e.inventory, item)
	Inventory.move(e.inventory, s.storage, item, n)   # (a move: the ledger is unchanged)
	world.record("stored", [e.id], {"item": item, "qty": n})
	_wake(world, defs, s)
	return ""


## 1.3.2: a waiting switch starts charring again when it can and nobody is at work at it.
static func _wake(world, defs, s: Dictionary) -> bool:
	if not s.has(KEY) or not s[KEY].has("idle") or not can_run(defs, s) or worker_at(world, defs, s) != null:
		return false
	s[KEY] = {"t": 0, "n": 0, "by": int(s[KEY].get("by", -1)), "on": 1}
	return true


## `e` stops `s` charring (1.3.2: or turns a waiting switch off). "" or why not.
static func stop(world, defs, e, s) -> String:
	if s == null or not switched(s):
		return "It isn't charring."
	if e.pos == null or not Lazy.l("res://sim/systems/fire.gd").touches(defs, s, e.pos):
		return "Stand beside it."
	if not charring(s):
		s.erase(KEY)   # (nothing was under way: nothing to tell)
		return ""
	s[KEY].erase("on")
	_end(world, s, "stopped")
	return ""


## `seconds` of charring at `s` (the minute's, or the day step's day): whole rounds out of its store.
static func step(world, defs, s: Dictionary, seconds: int) -> void:
	var pid := process_of(defs, String(s.type))
	var c = s.get(KEY)
	if pid == "" or not c is Dictionary or not s.has("storage"):
		s.erase(KEY)
		return
	if c.has("idle"):   # 1.3.2: on, and waiting for wood
		if not _wake(world, defs, s):
			return
		c = s[KEY]
	var r := round_of(defs, pid)
	var t := int(c.get("t", 0)) + seconds
	var made := int(c.get("n", 0))
	while Inventory.count(s.storage, String(r[0])) >= int(r[1]):
		if t < int(r[4]):
			c["t"] = t
			c["n"] = made
			return
		if not Places.room_for(defs, s, String(r[2])):
			c["n"] = made
			_end(world, s, "full")
			return
		Inventory.take(s.storage, String(r[0]), int(r[1]))
		world.ledger_change(String(r[0]), -int(r[1]))
		Inventory.add(s.storage, String(r[2]), int(r[3]))
		world.ledger_change(String(r[2]), int(r[3]))
		made += int(r[3])
		t -= int(r[4])
	c["n"] = made
	_end(world, s, "done")


static func _end(world, s: Dictionary, why: String) -> void:
	var c: Dictionary = s.get(KEY, NONE)
	if c.has("on"):   # 1.3.2: the player's switch stays on and waits (`n`: what the last run made)
		c["idle"] = 1
		c["t"] = 0
	else:
		s.erase(KEY)
	world.record("charred", [int(s.id)], {"type": String(s.type), "n": int(c.get("n", 0)), "why": why, "by": int(c.get("by", -1))})


# --- villagers -----------------------------------------------------------------------------------

## The firewood (input) `home`'s stores hold past what its hearths want (Priorities' fuel want's
## `hearths`, worked out the same way when the household isn't short), less what `but` holds (the
## oven's own, counted apart). A whole number, at least 0.
static func spare(world, defs, e, home: Rect2i, item: String, but = null) -> int:
	var P = Lazy.l("res://sim/systems/priorities.gd")
	var stacks: Array = Places.stock(world, defs, home)
	var have := float(Inventory.count(stacks, item)) - (float(Inventory.count(but.storage, item)) if but != null else 0.0)
	var f = P.of(world, defs, e).get("fuel") if e != null else null
	var hearths: float = float(f.get("hearths", f.want)) - float(P.held_in_hearths(world, defs, home)) if f != null else P.hearths_want(world, defs, home) - float(P.held_in_hearths(world, defs, home))
	return maxi(0, floori(have - maxf(0.0, hearths)))


## How much of the input a villager of `home` loads into `oven` for `short` of its output wanted:
## whole rounds for the shortfall (one at least), no more than the spare wood (beyond the hearths')
## and what home holds outside the oven, less what the oven holds already. 0 when none can go in.
static func load_for(world, defs, e, home: Rect2i, oven: Dictionary, short: int) -> int:
	var r := round_of(defs, process_of(defs, String(oven.type)))
	var inq := int(r[1])
	var rounds := maxi(1, ceili(float(maxi(1, short)) / float(r[3])))
	var in_oven := Inventory.count(oven.storage, String(r[0]))
	var free := spare(world, defs, e, home, String(r[0])) - in_oven   # (spare counts the oven's, which is the household's wood too)
	var outside := Inventory.count(Places.stock(world, defs, home), String(r[0])) - in_oven + Inventory.count(e.inventory, String(r[0]))
	var want: int = mini(rounds * inq - in_oven, mini(free, outside))
	if in_oven + want < inq:
		return 0
	return maxi(0, want)


## The bubble: a step a think toward loading `oven` with `put_in` and setting it going (fetch the wood
## from a store of home that isn't the oven, carry it there, the `char` command). Benched when it
## can't be done.
static func act(world, defs, e, home: Rect2i, oven_id: int, put_in: int, goal: String) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var oven = _structure(world, oven_id)
	if oven == null or charring(oven) or process_of(defs, String(oven.type)) == "":
		AI._bench(world, e, goal)
		return
	var r := round_of(defs, process_of(defs, String(oven.type)))
	var item := String(r[0])
	var carried := Inventory.count(e.inventory, item)
	put_in = mini(put_in, carried + maxi(0, Inventory.room_for(defs, e, item)))   # (one trip: what the pack holds)
	if carried < put_in:
		var from = null
		var best := 1 << 30
		for s in Places.stores(world, defs, home):
			if s == oven or Inventory.count(s.storage, item) <= 0:
				continue
			var d: int = absi(int(s.pos[0]) - e.pos.x) + absi(int(s.pos[1]) - e.pos.y)
			if d < best:
				best = d
				from = s
		if from != null:
			if Fire.touches(defs, from, e.pos):
				AI._fetch(world, defs, e, from, item, put_in - carried)
			else:
				AI._walk(world, defs, e, AI._beside(world, defs, from, e.pos))
			return
		if carried + Inventory.count(oven.storage, item) < int(r[1]):
			AI._bench(world, e, goal)
			return
	if not Fire.touches(defs, oven, e.pos):
		AI._walk(world, defs, e, AI._beside(world, defs, oven, e.pos))
		return
	if AI._do(world, defs, e, {"type": "char", "structure": int(oven.id), "load": mini(put_in, Inventory.count(e.inventory, item))}) != "":
		AI._bench(world, e, goal)


## The hourly tier and the day step: `oven` loaded with `put_in` from home's other stores (and the
## pack) and set going at once. True when it was set going.
static func load_now(world, defs, e, home: Rect2i, oven: Dictionary, put_in: int) -> bool:
	var r := round_of(defs, process_of(defs, String(oven.type)))
	var item := String(r[0])
	var short: int = put_in - Inventory.count(e.inventory, item)
	for s in Places.stores(world, defs, home):
		if short <= 0:
			break
		if s == oven:
			continue
		short -= int(Inventory.move(s.storage, e.inventory, item, short).qty)
	var at = e.pos
	e.pos = Places.beside(world, defs, oven, Vector2i(e.pos) if e.pos != null else Vector2i(int(oven.pos[0]), int(oven.pos[1])))   # (there and back in the hour, as the hourly tier's errands)
	var why := start(world, defs, e, oven, mini(put_in, Inventory.count(e.inventory, item)))
	e.pos = at   # (back where they were: the hour's or the day's errand is done)
	return why == ""


static func _structure(world, id: int):
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null
