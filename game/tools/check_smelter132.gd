extends "res://tools/check_char130.gd"
## 1.3.2 (smelter_sheet): the player's charring is a switch that stays on (systems/charring.gd):
## - the designer's four steps: get firewood, switch it on, put it in, come back with more: it chars what
##   there is, waits when the wood runs out, and goes on by itself when more is put in
## - waiting, the smelter smelts as if it were off; a round somebody is at there is never cut short
## - no fire is fed from the wood put in to be charred while the switch is on, by a command or a helper
## - a villager's run still ends by itself, and the switch the player set going in a save from before stays on
## - the switch, waiting or charring, comes back from a save the same
##   godot --headless --path game --script res://tools/check_smelter132.gd [-- --only name]

const MINE := ["the_four_steps", "waiting_it_smelts", "the_fire_leaves_the_charring_wood", "a_villagers_run_ends_by_itself",
		"saves_old_and_new", "full_it_waits_for_room"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in MINE:
		if only != "" and name != only:
			continue
		var msg = call(name)
		if not msg is String:
			msg = "stopped by an error"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A smelter at home (its fire holding `fuel`), the player beside it with no firewood.
func _set_up(fuel := 0.0) -> Dictionary:
	var w := _world()
	var sm := _build(w, Places.area(w, HOME), "smelter", fuel)
	var pc = w.pc_entity()
	pc.pos = _beside(w, sm)
	_take(w, pc.inventory, "firewood")
	return {"w": w, "sm": sm, "pc": pc}


func _wood(sm) -> int:
	return Inventory.count(sm.storage, "firewood")


func _coal(sm) -> int:
	return Inventory.count(sm.storage, "charcoal")


func the_four_steps() -> String:
	var v := _set_up()
	var w: World = v.w
	var sm: Dictionary = v.sm
	var pc = v.pc
	var id := int(sm.id)
	# on with nothing in it: it waits
	var why := _run(w, {"type": "char", "structure": id, "on": true})
	if why != "" or not Charring.switched(sm) or Charring.charring(sm):
		return "switched on empty, it waits (%s, %s)" % [why, sm.get("char")]
	# firewood fetched and put in: it starts at once
	_give(w, pc.inventory, "firewood", 9)
	why = _run(w, {"type": "char", "structure": id, "put": true})
	if why != "" or _wood(sm) != 9 or Inventory.count(pc.inventory, "firewood") != 0 or not Charring.charring(sm):
		return "all nine go in and it chars (%s, %d in it, %s)" % [why, _wood(sm), sm.get("char")]
	var t0 := w.time
	_minutes(w, 6.5)
	if _coal(sm) != 4 or _wood(sm) != 1 or not Charring.switched(sm) or Charring.charring(sm):
		return "two batches, one log left, still on and waiting (%d charcoal, %d firewood, %s)" % [_coal(sm), _wood(sm), sm.get("char")]
	var done := _events(w, "charred", t0)
	if done.size() != 1 or int(done[0].data.n) != 4 or String(done[0].data.why) != "done":
		return "told once that it is done: %s" % [done]
	_minutes(w, 5.0)
	if _events(w, "charred", t0).size() != 1:
		return "waiting, it says nothing more"
	# back with more
	_give(w, pc.inventory, "firewood", 7)
	why = _run(w, {"type": "char", "structure": id, "put": true})
	if why != "" or not Charring.charring(sm):
		return "more put in and it goes on by itself (%s, %s)" % [why, sm.get("char")]
	_give(w, pc.inventory, "firewood", 4)
	why = _run(w, {"type": "char", "structure": id, "put": true})
	if why != "" or _wood(sm) != 12:
		return "and more again while it chars (%s, %d)" % [why, _wood(sm)]
	_minutes(w, 3.1)
	if _coal(sm) != 6 or _wood(sm) != 8:
		return "a batch on: %d charcoal, %d firewood" % [_coal(sm), _wood(sm)]
	# off: the wood stays, and more can be put in all the same
	why = _run(w, {"type": "char", "structure": id, "stop": true})
	if why != "" or Charring.switched(sm) or _wood(sm) != 8:
		return "switched off the wood stays in it (%s, %s)" % [why, sm.get("char")]
	_give(w, pc.inventory, "firewood", 2)
	why = _run(w, {"type": "char", "structure": id, "put": true})
	_minutes(w, 4.0)
	if why != "" or _wood(sm) != 10 or _coal(sm) != 6 or Charring.switched(sm):
		return "off, wood can be put in and nothing chars (%s)" % why
	# stored the ordinary way, it wakes too, at the next minute
	_run(w, {"type": "char", "structure": id, "on": true})
	Charring.step(w, defs, sm, Clock.DAY)
	if _wood(sm) != 2 or _coal(sm) != 10 or not Charring.switched(sm):
		return "a day's step: two batches, then it waits (%d, %d)" % [_wood(sm), _coal(sm)]
	_give(w, sm.storage, "firewood", 2)
	_minutes(w, 0.1)
	_minutes(w, 3.1)
	if _coal(sm) != 12:
		return "wood that comes to its store any other way is charred too (%d)" % _coal(sm)
	return _problems(w)


func waiting_it_smelts() -> String:
	var v := _set_up(6.0)
	var w: World = v.w
	var sm: Dictionary = v.sm
	var pc = v.pc
	pc.skills["smithing"] = 10.0
	_give(w, pc.inventory, "iron_ore", 4)
	_give(w, pc.inventory, "charcoal", 4)
	_run(w, {"type": "char", "structure": int(sm.id), "on": true})
	var no := String(Work.check(w, defs, pc, "smelt_blooms").why)
	if no != "":
		return "on with no wood in it, it smelts as if off: '%s'" % no
	if Charring.free_oven(w, defs, Places.area(w, HOME), "make_charcoal") != sm:
		return "waiting, it is free for a household to load"
	var why := _run(w, {"type": "work", "process": "smelt_blooms"})
	if why != "" or Charring.worker_at(w, defs, sm) != pc:
		return "setup: the player smelts at it (%s)" % why
	_give(w, sm.storage, "firewood", 8)
	_minutes(w, 1.0)
	if Charring.charring(sm):
		return "it doesn't start while somebody is smelting at it"
	pc.action = null
	_minutes(w, 0.1)
	if not Charring.charring(sm):
		return "it starts when they're done"
	if String(Work.check(w, defs, pc, "smelt_blooms").why) == "":
		return "charring, it smelts nothing"
	return ""


func the_fire_leaves_the_charring_wood() -> String:
	var v := _set_up(2.0)
	var w: World = v.w
	var sm: Dictionary = v.sm
	var pc = v.pc
	_give(w, sm.storage, "firewood", 8)
	if Fire.store_at_hand(w, defs, pc, sm, "firewood") != sm:
		return "setup: off, its fire is fed from its own store"
	_run(w, {"type": "char", "structure": int(sm.id), "on": true})
	for waiting in [false, true]:
		if waiting:
			_minutes(w, 6.5)
			_give(w, sm.storage, "firewood", 3)   # (short of a batch: on, and waiting)
			if Charring.charring(sm):
				return "setup: waiting"
		var had := _wood(sm)
		if Fire.store_at_hand(w, defs, pc, sm, "firewood") == sm or not Fire.own_feed(defs, sm, 1).is_empty():
			return "the wood to be charred is offered to its fire (waiting %s)" % waiting
		var why := _run(w, {"type": "feed_fire", "qty": 1, "fire": int(sm.id), "item": "firewood", "from": int(sm.id)})
		if why == "" or _wood(sm) != had:
			return "its fire was fed from the wood to be charred (waiting %s)" % waiting
	_give(w, pc.inventory, "firewood", 1)
	var fuel := float(sm.fuel)
	var why := _run(w, {"type": "feed_fire", "qty": 1, "fire": int(sm.id), "item": "firewood"})
	if why != "" or float(sm.fuel) <= fuel:
		return "carried firewood still feeds it (%s)" % why
	return _problems(w)


func a_villagers_run_ends_by_itself() -> String:
	var v := _brackenford(0)
	var w: World = v.w
	var sm: Dictionary = v.sm
	var e = v.smith
	e.pos = _beside(w, sm)
	_give(w, e.inventory, "firewood", 6)
	var why := Charring.start(w, defs, e, sm, 6)
	if why != "" or sm.char.has("on"):
		return "a villager's run is no standing switch (%s, %s)" % [why, sm.get("char")]
	_minutes(w, 3.5)
	return "" if not sm.has("char") and _coal(sm) == 2 and _wood(sm) == 2 else "it ended by itself, nothing left on it (%s)" % [sm.get("char")]


func _reload(w: World):
	return Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs).world


func saves_old_and_new() -> String:
	var v := _set_up()
	var w: World = v.w
	var sm: Dictionary = v.sm
	_run(w, {"type": "char", "structure": int(sm.id), "on": true})
	var back = Charring._structure(_reload(w), int(sm.id))
	if str(back.char) != str(sm.char):
		return "waiting: %s came back %s" % [sm.char, back.char]
	_give(w, sm.storage, "firewood", 8)
	_minutes(w, 1.0)
	back = Charring._structure(_reload(w), int(sm.id))
	if str(back.char) != str(sm.char) or not Charring.charring(back):
		return "charring: %s came back %s" % [sm.char, back.char]
	# a save from 1.3 and 1.3.1: {t, n, by} alone
	sm.char = {"t": 360, "n": 2, "by": int(w.pc)}
	back = Charring._structure(_reload(w), int(sm.id))
	if not Charring.charring(back) or not back.char.has("on") or int(back.char.t) != 360 or int(back.char.n) != 2:
		return "the player's own from before goes on, and stays on: %s" % back.char
	var other := -1
	for id in w.entity_ids():
		if id != w.pc:
			other = id
			break
	sm.char = {"t": 360, "n": 2, "by": other}
	back = Charring._structure(_reload(w), int(sm.id))
	return "" if Charring.charring(back) and not back.char.has("on") else "a villager's from before is as it was: %s" % back.char


func full_it_waits_for_room() -> String:
	var v := _set_up()
	var w: World = v.w
	var sm: Dictionary = v.sm
	_give(w, sm.storage, "firewood", 9)
	var k := 0
	for it in ["iron_ore", "stone", "iron", "clay", "poles"]:
		if k < 3 and defs.has("items", it):
			_give(w, sm.storage, it, 1)
			k += 1
	if Places.room_for(defs, sm, "charcoal"):
		return "setup: no room for charcoal (%s)" % [sm.storage]
	var why := _run(w, {"type": "char", "structure": int(sm.id), "on": true})
	if why != "" or Charring.charring(sm):
		return "on, it waits for room (%s)" % why
	var item := String(sm.storage[-1].item)
	_take(w, sm.storage, item)
	_minutes(w, 3.1)
	return "" if _coal(sm) == 2 and _wood(sm) == 5 else "room made, it chars (%d charcoal)" % _coal(sm)
