extends "res://tools/check_trip067.gd"
## 1.7 strike_out_band (sim/systems/settlers.gd): an oxcart loaded with food, whoever will come, and a village founded on
## new land; young children turn up beside their parents, but for one whose other parent stayed. tests/test_strike170.py
## runs it. `--save FILE`: the band out on new land, for the screen's check.
##   godot --headless --path game --script res://tools/check_strike170.gd [-- --only name]

const Args := preload("res://tools/args.gd")
const Cart := preload("res://sim/systems/oxcarts.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Children := preload("res://sim/systems/children.gd")
const Exodus := preload("res://sim/systems/exodus.gd")
const Strikeout := preload("res://sim/systems/strikeout.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Text := preload("res://view/event_text.gd")
const UTC := "2026-01-01T00:00:00Z"
const SETTLERS := "res://sim/systems/settlers.gd"   # (looked up, for what the old code hasn't got)

const STRIKES := ["they_strike_out_and_found_it", "a_partner_who_says_no_keeps_the_child", "nobody_comes_unasked", "what_stops_it", "what_each_of_them_says",
		"they_eat_from_the_cart", "walked_there_with_the_cart", "left_alone_it_lives", "years_passing_call_it_off"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	if args.has("save"):
		_save(String(args.save))
		return
	var failed := 0
	for name in STRIKES:
		if args.has("only") and name != String(args.only):
			continue
		var t0 := Time.get_ticks_msec()
		var got = call(name)
		var msg: String = got if got is String else "a script error"
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The player at home with a partner (Elin), their young child (Pip), two who would go (Dace, and Gorm with a child of
## his own, Una), one who wouldn't (Osk), and an oxcart with its cow; Strike out set.
func _ready(w: World, load_days := 20) -> Dictionary:
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	var t := {"w": w, "pc": pc, "home": home}
	t.elin = _person(w, "Elin", home, ["steady"], 70.0)
	Social.form(w, "partner", pc.id, t.elin.id, {}, true)
	t.dace = _person(w, "Dace", home, ["curious", "ambitious"], 60.0)
	t.gorm = _person(w, "Gorm", home, ["steady"], 45.0)
	t.osk = _person(w, "Osk", home, ["timid"], 5.0)
	var born: int = w.time - 6 * Clock.year_seconds(defs.config.calendar)
	t.pip = Children.make(w, defs, "Pip", born, pc.people, [pc.id, t.elin.id], home)
	t.una = Children.make(w, defs, "Una", born, pc.people, [t.gorm.id], home)
	w.bonds_rev += 1
	w._home_cache = {}
	t.cart = w.add_structure(defs, "oxcart", _open(w, pc.pos))
	t.cart["owner"] = home
	t.cow = Livestock.keep(w, defs, "cow", home, Cart.at(t.cart))
	Cart.hitch_now(w, t.cart, t.cow)
	if load_days > 0:
		_give(w, t.cart.storage, "bread" if defs.has("items", "bread") else "barley", 1)
		var it := String(t.cart.storage[0].item)
		var each: float = float(defs.get_def("items", it).properties.nutrition)
		_give(w, t.cart.storage, it, ceili(load_days * load("res://sim/systems/raids.gd").per_day_food(defs) / each))
		_give(w, t.cart.storage, "poles", 20)
	t.why = _go(w, {"type": "trip_set", "k": "settle", "to": "wild"})
	return t


func _open(w: World, near: Vector2i) -> Vector2i:
	return Cart.park_near(w, defs, near)


## Ask each, beside you; who said yes.
func _ask(t: Dictionary, people: Array) -> Array:
	var out := []
	for e in people:
		_place_at(t.w, t.pc.pos, [e])
		var why := _go(t.w, {"type": "ask_join", "of": e.id})
		var d: Dictionary = _last(t.w, "trip_asked").get("data", {})
		print("   %s: %s %s %s" % [e.name, why, d.get("yes", "?"), d.get("why", "")])
		if why == "" and int(d.get("yes", 0)) == 1:
			out.append(e)
	return out


## New land: the nearest to them where a village could stand.
func _land(w: World) -> Vector2i:
	var S = Trip.Lazy.l(SETTLERS)
	var c: Vector2i = w.pc_entity().pos
	for r in range(20, maxi(w.map.width, w.map.height), 6):
		for dy in range(-r, r + 1, 6):
			for dx in ([-r, r] if absi(dy) < r else range(-r, r + 1, 6)):
				var p := c + Vector2i(dx, dy)
				if w.map.in_bounds(p) and w.map.walkable(p) and Cart.parkable(w, defs, p) and String(S.site(w, defs, p).why) == "":
					return p
	return Vector2i(-1, -1)


## Everyone out, and set down at `at` with the cart.
func _take_there(t: Dictionary, at: Vector2i) -> void:
	var w: World = t.w
	t.pc.pos = at
	w.structures.erase(t.cart)
	var spot := _open(w, at + Vector2i(1, 0))
	t.cart.pos = [spot.x, spot.y]
	w.structures.append(t.cart)
	w.index_structures(defs)
	t.cow.pos = spot
	_place_at(w, at, [t.pc] + Trip._following(w, t.pc))


func they_strike_out_and_found_it() -> String:
	var t := _ready(_world())
	if t.why != "":
		return "it should be a thing to set: " + t.why
	var w: World = t.w
	var come := _ask(t, [t.elin, t.dace, t.gorm, t.osk])
	if come != [t.elin, t.dace, t.gorm]:
		return "Elin, Dace, and Gorm should come: %s" % [come.map(func(e): return e.name)]
	_place_at(w, t.pc.pos, [t.pc] + come)
	var why := _go(w, {"type": "set_out"})
	if why != "" or Trip._following(w, t.pc).size() != 3:
		return "three should be out with them: %s %d" % [why, Trip._following(w, t.pc).size()]
	print("   " + Text.told(_last(w, "trip_out"), w, defs))
	var at := _land(w)
	if at.x < 0:
		return "no land for it"
	_take_there(t, at)
	var at_osk: Vector2i = t.osk.pos
	why = _go(w, {"type": "settle_found", "name": "Newcombe"})
	if why != "":
		return "it should be founded: " + why
	var pid := Places.home_id(w, t.pc)
	var area := Places.area(w, pid)
	var pe = w.entities[int(w.place_ids[pid])]
	print("   " + Text.told(_last(w, "founded_village"), w, defs))
	if pe.name != "Newcombe" or not area.has_point(at) or Trouble.decider(w, defs, pid) != t.pc:
		return "the player should head Newcombe there: %s %s" % [pe.name, area]
	for e in [t.elin, t.dace, t.gorm, t.pip, t.una]:
		if Places.home_id(w, e) != pid or not area.has_point(e.pos):
			return "%s should live there and be there: %s %s" % [e.name, Places.home_id(w, e), e.pos]
		if e.kind == "person" and (e.bed == null or e.ai.has("homeward") or e.ai.has("follow")):
			return "%s should have a bed and be let go: %s %s" % [e.name, e.bed, e.ai.keys()]
	if Places.home_id(w, t.osk) != t.home or t.osk.pos != at_osk or Trouble.decider(w, defs, t.home) in [null, t.pc]:
		return "the old village should go on under somebody else"
	if String(t.cart.owner) != pid or t.cow.owner != pe.id or Cart.ox(w, t.cart) != t.cow:
		return "the cart and its cow should be the new village's"
	var fed := Places.food_at(w, defs, area)
	if fed <= 0.0 or not t.cart.storage.is_empty() or Places.count_at(w, defs, area, "poles") != 20:
		return "what was in the cart should be in the camp: %.0f, %s" % [fed, t.cart.storage]
	if not w.plans.any(func(p): return String(p.type) == String(Exodus.cfg(defs).site.home) and area.has_point(Vector2i(int(p.pos[0]), int(p.pos[1])))):
		return "no first hut planned"
	if Trip.band_of(w, t.pc) != null or t.pc.ai.has("sally") or not _events(w, "trip_over").is_empty():
		return "the band should be over, without a word of it"
	var back: World = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, UTC))), defs).world
	if Places.home_id(back, back.pc_entity()) != pid or Places.home_id(back, back.entities[t.pip.id]) != pid or Places.area(back, pid) != area:
		return "a save should keep it"
	return _problems(w)


func a_partner_who_says_no_keeps_the_child() -> String:
	var t := _ready(_world())
	if t.why != "":
		return "it should be a thing to set: " + t.why
	var w: World = t.w
	Social.shift(w, t.elin.id, w.pc, -110.0)
	if not _ask(t, [t.elin]).is_empty():
		return "she thinks nothing of them, and comes"
	_ask(t, [t.gorm])
	_place_at(w, t.pc.pos, [t.pc, t.gorm])
	_go(w, {"type": "set_out"})
	var c: Dictionary = Trip.Lazy.l(SETTLERS).children(w, [t.pc, t.gorm])
	if c.come != [t.una] or c.stay != [t.pip]:
		return "the sheet should say Una comes and Pip stays: %s" % [c]
	_take_there(t, _land(w))
	var was: Vector2i = t.pip.pos
	var why := _go(w, {"type": "settle_found", "name": "Newcombe"})
	var pid := Places.home_id(w, t.pc)
	if why != "" or Places.home_id(w, t.una) != pid:
		return "Una should be at Newcombe with Gorm: %s" % why
	Children.day(w, defs)
	if Places.home_id(w, t.elin) != t.home or Places.home_id(w, t.pip) != t.home or t.pip.pos != was:
		return "Pip should be at home with Elin"
	return _problems(w)


func nobody_comes_unasked() -> String:
	var t := _ready(_world())
	if t.why != "":
		return "it should be a thing to set: " + t.why
	var w: World = t.w
	_place_at(w, t.pc.pos, [t.pc, t.elin, t.dace])
	_go(w, {"type": "set_out"})
	if Trip._following(w, t.pc).size() != 0:
		return "somebody came along unasked"
	_take_there(t, _land(w))
	var why := _go(w, {"type": "settle_found", "name": "Newcombe"})
	if why != "" or Places.home_id(w, t.elin) != t.home or Places.home_id(w, t.pip) != t.home or Places.members(w, Places.home_id(w, t.pc)).size() != 1:
		return "alone is allowed, and alone it is: %s" % why
	return _problems(w)


func what_stops_it() -> String:
	var t := _ready(_world(), 0)
	if t.why != "":
		return "it should be a thing to set: " + t.why
	var w: World = t.w
	var S = Trip.Lazy.l(SETTLERS)
	var said := {}
	said["not out"] = S.refusal(w, defs, t.pc)
	_ask(t, [t.dace])
	_place_at(w, t.pc.pos, [t.pc, t.dace])
	_go(w, {"type": "set_out"})
	said["home's ground"] = S.refusal(w, defs, t.pc)
	var at := _land(w)
	_take_there(t, at)
	said["no food"] = S.refusal(w, defs, t.pc)
	var was: String = t.cart.owner
	t.cart.owner = "brackenford"
	said["no cart"] = S.refusal(w, defs, t.pc)
	t.cart.owner = was
	for k in said:
		print("   %s: %s" % [k, said[k]])
		if String(said[k]) == "" or _go(w, {"type": "settle_found", "name": "Newcombe"}) == "":
			return "%s should stop it" % k
	_give(w, t.cart.storage, "barley" if not defs.has("items", "bread") else "bread", 200)
	if S.refusal(w, defs, t.pc) != "":
		return "and nothing now: %s" % S.refusal(w, defs, t.pc)
	if _go(w, {"type": "settle_found", "name": Places.label(w, t.home)}) == "":
		return "a name already taken should be refused"
	return _problems(w)


func what_each_of_them_says() -> String:
	var t := _ready(_world())
	if t.why != "":
		return "it should be a thing to set: " + t.why
	var w: World = t.w
	var S = Trip.Lazy.l(SETTLERS)
	var g = Trip.band_of(w, t.pc)
	var content = _person(w, "Hild", t.home, ["steady"], 35.0)
	var a: Dictionary = S.answer(w, defs, t.pc, content, g)
	content.needs["belonging"] = 5.0
	var b: Dictionary = S.answer(w, defs, t.pc, content, g)
	print("   content: %s; unhappy: %s" % [a, b])
	if a.yes or not b.yes:
		return "the unhappy should come sooner than the content"
	var wife = _person(w, "Signe", t.home, ["steady"], 30.0)
	Social.form(w, "partner", t.dace.id, wife.id, {}, true)
	w.bonds_rev += 1
	var before: Dictionary = S.answer(w, defs, t.pc, wife, g)
	_ask(t, [t.dace])
	Social.shift(w, wife.id, t.dace.id, 80.0)
	var after: Dictionary = S.answer(w, defs, t.pc, wife, g)
	print("   without Dace: %s; with: %s" % [before, after])
	if before.yes or not after.yes:
		return "she should come for Dace, and not without"
	return _problems(w)


func they_eat_from_the_cart() -> String:
	var t := _ready(_world())
	if t.why != "":
		return "it should be a thing to set: " + t.why
	var w: World = t.w
	_ask(t, [t.dace])
	_place_at(w, t.pc.pos, [t.pc, t.dace])
	_go(w, {"type": "set_out"})
	_take_there(t, _land(w))
	var S = Trip.Lazy.l(SETTLERS)
	for e in [t.dace, t.pc, t.osk]:
		for st in e.inventory.duplicate():
			w.ledger_change(String(st.item), -int(st.qty))
		e.inventory = []
		e.needs["food"] = 20.0
	var had: float = S.food(defs, t.cart, 1)[0]
	for i in 20:
		Sim.run(w, defs, 60)
	print("   %.1f days in the cart, then %.1f; Dace's food %.0f" % [had, S.food(defs, t.cart, 1)[0], t.dace.needs.food])
	if float(t.dace.needs.food) < 50.0 or S.food(defs, t.cart, 1)[0] >= had or Trip.band_of(w, t.dace) == null:
		return "Dace should have eaten from it, and not gone home hungry"
	if _go(w, {"type": "satisfy", "need": "food"}) != "":
		return "and so should the player"
	return _problems(w)


## Driven there, a tile at a time, the others beside it.
func walked_there_with_the_cart() -> String:
	var t := _ready(_world())
	if t.why != "":
		return "it should be a thing to set: " + t.why
	var w: World = t.w
	var come := _ask(t, [t.elin, t.dace])
	_place_at(w, Cart.at(t.cart), [t.pc] + come)
	_go(w, {"type": "set_out"})
	t.pc.pos = Places.free_beside(w, Rect2i(Cart.at(t.cart), Vector2i.ONE), t.pc.pos)
	var why := _go(w, {"type": "board", "raft": int(t.cart.id)})
	if not Cart.driving(t.pc):
		return "up on the cart: %s" % why
	var S = Trip.Lazy.l(SETTLERS)
	var at := Vector2i(-1, -1)
	for r in range(24, 90, 4):
		for p in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r), Vector2i(r, r), Vector2i(-r, r), Vector2i(r, -r), Vector2i(-r, -r)]:
			var q: Vector2i = t.pc.pos + p
			if at.x < 0 and w.map.in_bounds(q) and w.map.walkable(q) and String(S.site(w, defs, q).why) == "" and not Cart.route(w, defs, t.pc.pos, q).is_empty():
				at = Cart.park_near(w, defs, q)
	if at.x < 0:
		return "nowhere the cart can get to"
	why = _go(w, {"type": "walk_to", "x": at.x, "y": at.y})
	var t0: int = w.time
	var from: Vector2i = t.pc.pos
	_run_min(w, 900, func(): return t.pc.pos == at, come)
	print("   %s tiles in %.1f hours: %s, %s" % [(at - from).abs(), (w.time - t0) / 3600.0, t.pc.pos == at, why])
	why = _go(w, {"type": "settle_found", "name": "Newcombe"})
	if why != "" or Cart.driving(t.pc) or not w.structures.has(t.cart):
		return "founded from the seat of the cart, and off it: %s" % why
	var pid := Places.home_id(w, t.pc)
	for e in come:
		if Places.home_id(w, e) != pid:
			return "%s should have kept up" % e.name
	return _problems(w)


## On the made world: ten days by the clock with nobody lifting a finger for them, then a season's skip.
func left_alone_it_lives() -> String:
	var w := World.new()
	w.found(defs, 11, "2026-01-01T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	var t := _ready(w, 40)
	if t.why != "":
		return "it should be a thing to set: " + t.why
	var come := _ask(t, [t.elin, t.dace, t.gorm])
	_place_at(w, t.pc.pos, [t.pc] + come)
	_go(w, {"type": "set_out"})
	var at := _land(w)
	if at.x < 0:
		return "no land for it"
	_take_there(t, at)
	var t0 := Time.get_ticks_usec()
	var s: Dictionary = Trip.Lazy.l(SETTLERS).site(w, defs, at)
	var t1 := Time.get_ticks_usec()
	var why := _go(w, {"type": "settle_found", "name": "Newcombe"})
	print("   the ground looked over in %.1f ms, founded in %.1f ms %s" % [(t1 - t0) / 1000.0, (Time.get_ticks_usec() - t1) / 1000.0, s.rect])
	if why != "":
		return why
	var pid := Places.home_id(w, t.pc)
	var area := Places.area(w, pid)
	for d in 10:
		for h in 24:
			Sim.run(w, defs, Clock.HOUR)
			_keep_well(w, [t.pc])
	var hut: String = Exodus.cfg(defs).site.home
	var huts := w.structures.filter(func(st): return String(st.type) == hut and area.has_point(Vector2i(int(st.pos[0]), int(st.pos[1])))).size()
	print("   after ten days: %d live there, %d huts, food %.0f" % [Places.members(w, pid).size(), huts, Places.food_at(w, defs, area)])
	for e in come:
		if not e.alive or Places.home_id(w, e) != pid:
			return "%s should be there yet: %s" % [e.name, Places.home_id(w, e)]
	Skip.begin(w, defs)
	Skip.run(w, defs, 70)
	Skip.finish(w, defs, 0)
	var people := Places.members(w, pid)
	huts = w.structures.filter(func(st): return String(st.type) == hut and area.has_point(Vector2i(int(st.pos[0]), int(st.pos[1])))).size()
	print("   and seventy more: %d live there, %d huts" % [people.size(), huts])
	if not w.place_ids.has(pid) or Places.area(w, pid).size == Vector2i.ZERO or Places.home_id(w, t.pc) != pid:
		return "the village should stand yet"
	return _problems(w)


func years_passing_call_it_off() -> String:
	var t := _ready(_world())
	if t.why != "":
		return "it should be a thing to set: " + t.why
	var w: World = t.w
	_ask(t, [t.dace])
	_place_at(w, t.pc.pos, [t.pc, t.dace])
	_go(w, {"type": "set_out"})
	Skip.begin(w, defs)
	Skip.run(w, defs, 5)
	Skip.finish(w, defs, 0)
	if Trip.band_of(w, t.pc) != null or Places.home_id(w, t.pc) != t.home or t.pc.ai.has("sally"):
		return "the band should be over and everyone at home"
	print("   " + Text.told(_last(w, "trip_over"), w, defs))
	return _problems(w)


func _save(path: String) -> void:
	var t := _ready(_world())
	var w: World = t.w
	t.elin.ai["asked_join"] = {}
	_ask(t, [t.dace, t.gorm])
	_place_at(w, t.pc.pos, [t.pc, t.dace, t.gorm])
	w.time += 9 * Clock.HOUR - w.time % Clock.DAY + Clock.DAY
	_keep_well(w, [t.pc])
	w.checks = false
	FileAccess.open(path, FileAccess.WRITE).store_string(Codec.to_json(Codec.to_dict(w, defs, UTC)))
	var at := _land(w)
	FileAccess.open(path.get_base_dir().path_join("land.json"), FileAccess.WRITE).store_string(JSON.stringify([at.x, at.y]))
	quit(0)
