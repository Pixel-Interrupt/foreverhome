extends "res://tools/check_droving150.gd"
## 1.7 (bandits_take_animals; sim/systems/rustle.gd): robbers on the road take an animal being driven to market, and it
## goes with them; the village counts it when it reckons what a caravan risks. tests/test_rustle170.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_rustle170.gd [-- <name> ...]

const Groups3 := preload("res://sim/systems/groups.gd")
const Waylay3 := preload("res://sim/systems/waylay.gd")
const Duel3 := preload("res://tools/duel_lib.gd")
const Petitions3 := preload("res://sim/systems/petitions.gd")
const Sim2 := preload("res://sim/sim.gd")
const Inv3 := preload("res://sim/systems/inventory.gd")
const EventText3 := preload("res://view/event_text.gd")
const RUSTLE := "res://sim/systems/rustle.gd"
const UTC := "2027-01-01T00:00:00Z"

const RUSTLES := ["they_take_her_away_from_the_eyes", "before_your_eyes_they_lead_her_off", "a_camp_short_of_food_eats_her", "a_villages_party_brings_her_home", "a_band_gone_leaves_her_wild",
		"what_a_caravan_risks_counts_her", "yours_on_a_rope", "left_alone_for_a_fortnight"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	if "--save" in only:   # (a world for ui_bands170_check: robbers ask the player for a cow on a rope)
		var t := _asked_for_her()
		var f := FileAccess.open(only[only.find("--save") + 1], FileAccess.WRITE)
		f.store_string(Codec.to_json(Codec.to_dict(t.w, defs, UTC)))
		f.close()
		quit(0)
		return
	for name in RUSTLES:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg = call(name)
		msg = msg if msg is String else "did not finish"
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A band of four, short of food, camped by `at`: [the band, its people].
func _band(w: World, at: Vector2i, food := 1) -> Array:
	var party := []
	for i in 4:
		var p = Duel3.person(w, defs, "Raider%d" % i, at, [], "aggressive", "melee", {"strength": 13})
		_hold(w, p, "club", 1)
		_hold(w, p, FOOD, food)
		p.ai["wandering"] = {"since": w.time, "from": a}
		p.ai["traits"] = ["bold", "steady"]
		party.append(p)
	if not Groups3.found_band(w, defs, party):
		return []
	var g = Groups3.group_of(w, party[0])
	g.pos = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at)
	for p in party:
		p.pos = Places.free_beside(w, Rect2i(g.pos, Vector2i.ONE), g.pos)
		p.tier = 2
	return [g, party]


func _hold(w: World, e, item: String, n: int) -> void:
	w.ledger_change(item, n)
	Inv3.add(e.inventory, item, n)


## A drover of `a` on the road out, in the wilds, the cow behind them: {w, e, cow, g, folk}.
func _on_the_road(near := false) -> Dictionary:
	var w := _herders()
	var e = _go(w)
	if e == null:
		return {}
	var cow = Drove.animal_of(w, e)
	for sk in e.inventory.duplicate():   # (only the cow to take)
		if not e.ai.round.kit.has(String(sk.item)):
			w.ledger_change(String(sk.item), -int(sk.qty))
			e.inventory.erase(sk)
	var from: Vector2i = Places.area(w, a).get_center()
	var to: Vector2i = Places.area(w, b).get_center()
	var at := from
	for k in range(5, 20):   # somewhere on the way that is no village's
		var t := Vector2i(Vector2(from).lerp(Vector2(to), k / 20.0).round())
		if Places.free_beside(w, Rect2i(t, Vector2i.ONE), t).x >= 0 and String(w.map.place_at(t).get("id", "")) == "" and maxi(absi(t.x - from.x), absi(t.y - from.y)) > 30:
			at = Places.free_beside(w, Rect2i(t, Vector2i.ONE), t)
			break
	e.pos = at
	cow.pos = at
	cow.tier = 2
	cow.ai["driven"] = int(e.id)
	var got := _band(w, at + Vector2i(8, 0))
	if got.is_empty():
		return {}
	if near:
		w.pc_entity().pos = Places.free_beside(w, Rect2i(at + Vector2i(0, 5), Vector2i.ONE), at)
	Tiers.update(w, defs)
	return {"w": w, "e": e, "cow": cow, "g": got[0], "folk": got[1]}


func _robbed(w: World) -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if w.events[i].kind == "waylaid":
			return w.events[i].data
	return {}


func they_take_her_away_from_the_eyes() -> String:
	var t := _on_the_road()
	if t.is_empty():
		return "nobody on the road, or no band"
	var w: World = t.w
	var had := _cows(w, a)
	t.e.ai["traits"] = ["timid"]   # (who hands it over)
	for i in 30:
		w.time += Clock.HOUR
		Waylay3.hour(w, defs)
		for m in t.folk:
			if m.alive:
				Waylay3.hour_away(w, defs, m)
		if not _robbed(w).is_empty():
			break
	var r := _robbed(w)
	if r.is_empty():
		return "they let a cow walk by: %s" % [Waylay3.weigh(w, defs, t.g, t.folk, t.e)]
	if int(r.get("beasts", {}).get("cow", 0)) != 1 or t.cow.owner != t.g.id:
		return "they took %s, and she is %d's" % [r, t.cow.owner]
	if _cows(w, a) != had - 1 or t.e.ai.get("round", {}).has("drove") or t.cow.ai.has("driven"):
		return "she still counts as %s's: %d of %d, %s" % [a, _cows(w, a), had, t.cow.ai]
	if t.e.ai.has("round") and String(t.e.ai.round.stage) != "back":
		return "robbed of all they had to sell, they went on to market: %s" % t.e.ai.round.stage
	for ev in w.events:
		if ev.kind == "waylaid":
			print("   ", EventText3.told(ev, w, defs))
			if not "1 cow" in EventText3.told(ev, w, defs):
				return "nobody says they took a cow"
	return _problems(w)


func before_your_eyes_they_lead_her_off() -> String:
	var t := _on_the_road(true)
	var w: World = t.w
	var R = Groups3.Lazy.l(RUSTLE)
	if t.cow.tier != 1 or t.folk[0].tier != 1:
		return "not in sight: %d %d" % [t.cow.tier, t.folk[0].tier]
	t.e.pos = Places.free_beside(w, Rect2i(t.g.pos + Vector2i(9, 0), Vector2i.ONE), t.g.pos)
	t.cow.pos = t.e.pos
	var got: Array = R.take(w, defs, t.g, t.folk, R.of_party(w, [t.e]))
	if got != [t.cow] or t.cow.owner != t.g.id or int(t.cow.ai.get("led_by", -1)) != t.folk[0].id:
		return "not on a rope behind one of them: %s %s" % [got, t.cow.ai]
	for i in 240:
		Sim2.run(w, defs, 60)
		if not t.cow.ai.has("led_by"):
			break
	var off: Vector2i = (t.cow.pos - t.g.pos).abs()
	print("   she is %s from their camp, %s" % [off, t.cow.ai])
	if t.cow.owner != t.g.id or maxi(off.x, off.y) > 12:
		return "she isn't at their camp: %s %s" % [off, t.cow.ai]
	for i in 600:
		Sim2.run(w, defs, 60)
	off = (t.cow.pos - t.g.pos).abs()
	if t.cow.alive and t.cow.owner == t.g.id and maxi(off.x, off.y) > 12:
		return "ten hours on she has strayed from it: %s" % off
	return _problems(w)


func a_camp_short_of_food_eats_her() -> String:
	var t := _on_the_road()
	var w: World = t.w
	var R = Groups3.Lazy.l(RUSTLE)
	R.take(w, defs, t.g, t.folk, [t.cow])
	for m in t.folk:   # (plenty to eat: they keep her)
		_hold(w, m, FOOD, 40)
	R.day(w, defs, t.g, t.folk)
	if not t.cow.alive:
		return "with the camp full of food they killed her"
	for m in t.folk:
		for sk in m.inventory.duplicate():
			if String(sk.item) == FOOD:
				w.ledger_change(FOOD, -int(sk.qty))
				m.inventory.erase(sk)
	var had := _meat(t.folk)
	R.day(w, defs, t.g, t.folk)
	print("   meat in their packs: %d, then %d" % [had, _meat(t.folk)])
	if t.cow.alive or _meat(t.folk) <= had:
		return "hungry, they let her be"
	var bad := _problems(w)
	w.time += Clock.DAY   # (1.7's suite: what was left of a goat they ate lay on as the band's for years)
	R.day(w, defs, t.g, t.folk)
	return bad if bad != "" else ("" if not w.entities.has(t.cow.id) else "a day on, what is left of her still lies there")


func _meat(folk: Array) -> int:
	var n := 0
	for m in folk:
		for s in defs.get_def("animals", "cow").drops:
			n += Inv3.count(m.inventory, String(s.item))
	return n


## A village's own party, its trip over: she is that village's. (1.7's first suite: a goat left to a band that was no more.)
func a_villages_party_brings_her_home() -> String:
	var t := _on_the_road()
	var w: World = t.w
	var R = Groups3.Lazy.l(RUSTLE)
	var TripS = Groups3.Lazy.l("res://sim/systems/trip.gd")
	var was: int = t.cow.owner
	var home := ""
	for p in w.map.places:
		if int(w.place_ids.get(String(p.id), -1)) != was and not Places.is_group_home(String(p.id)) and not Places.members(w, String(p.id)).is_empty():
			home = String(p.id)
	R.take(w, defs, t.g, t.folk, [t.cow])
	t.g.ai["trip"] = {"k": "raid", "to": "", "nm": "", "x": 0, "y": 0, "set": w.time, "stage": "out", "p": home, "out": w.time}
	if not TripS._camp(defs, t.g):
		return "the band here isn't one with a camp of its own"
	TripS.on_end(w, defs, t.g, "done")
	if t.cow.owner != t.g.id:   # (a permanent band keeps her at its camp)
		return "a camp's band lost her with its trip"
	for k in defs.ids("groups"):
		if not bool(defs.get_def("groups", k).get("camp", false)):
			t.g.ai["type"] = k
	t.g.ai["trip"] = {"k": "raid", "to": "", "nm": "", "x": 0, "y": 0, "set": w.time, "stage": "out", "p": home, "out": w.time}
	TripS.on_end(w, defs, t.g, "done")
	if t.cow.owner != int(w.place_ids[home]):
		return "she is %d's, not %s's" % [t.cow.owner, home]
	return "" if Places.area(w, home).grow(3).has_point(t.cow.pos) else "she is at %s, not at %s" % [t.cow.pos, home]


func a_band_gone_leaves_her_wild() -> String:
	var t := _on_the_road()
	var w: World = t.w
	var R = Groups3.Lazy.l(RUSTLE)
	R.take(w, defs, t.g, t.folk, [t.cow])
	Groups3.disband(w, defs, t.g, "no one left")
	if t.cow.owner != -1 or not preload("res://sim/systems/feral.gd").is_feral(t.cow):
		return "she is %d's, %s" % [t.cow.owner, t.cow.ai]
	w.time += Clock.DAY
	return _problems(w)


func what_a_caravan_risks_counts_her() -> String:
	var t := _on_the_road()
	var w: World = t.w
	var Escort = Groups3.Lazy.l("res://sim/systems/escort.gd")
	var bare: float = Waylay3.at_stake(w, defs, a, {})
	var with: float = float(Groups3.Lazy.l(RUSTLE).at_risk(w, defs, a, t.e))
	print("   at stake without her %.0f, with her %.0f more" % [bare, with])
	if with < 20.0:
		return "a cow is nothing to lose: %.1f" % with
	var key := "%s|%s" % ([a, b] if a < b else [b, a])
	var told: Array = w.entities[w.homestead].ai.get("loads", {}).get(key, [0, 0])
	return "" if int(told[0]) >= int(with * 2.0) or Escort == null else "the road they went down counts %s" % [told]


## The player on the road with a cow on a rope, and robbers asking for her.
func _asked_for_her() -> Dictionary:
	var t := _on_the_road(true)
	var w: World = t.w
	var pc = w.pc_entity()
	t.e.ai.erase("round")
	t.cow.owner = int(w.place_ids[Places.home_id(w, pc)])
	t.cow.ai.erase("driven")
	t.cow.ai["led_by"] = int(pc.id)
	t.cow.pos = pc.pos
	_hold(w, pc, FOOD, 12)
	t.g.ai["lay"] = {"e": int(pc.id), "who": t.folk.map(func(m): return int(m.id)), "x": pc.pos.x, "y": pc.pos.y, "t": w.time}
	for m in t.folk:
		m.ai["lay"] = {"g": int(t.g.id), "e": int(pc.id), "stage": "going"}
		m.ai["next_think"] = 0
	for i in 60:
		if pc.ai.has("petition"):
			break
		Sim2.run(w, defs, 60)
	return t


func yours_on_a_rope() -> String:
	var t := _asked_for_her()
	var w: World = t.w
	var pc = w.pc_entity()
	if String(pc.ai.get("petition", {}).get("kind", "")) != "waylay":
		return "nobody asked for her: %s" % [t.folk.map(func(m): return [m.pos - pc.pos, m.ai.get("lay")])]
	if Waylay3.quicker(w, defs, pc, t.folk):
		return "somebody outruns them with a cow on a rope"
	for o in Petitions3.options(w, defs, pc.ai.petition):
		if String(o.id) == "give" and int(o.get("animals", {}).get("cow", 0)) != 1:
			return "the card doesn't say they want the cow: %s" % [o]
	var why := Petitions3.answer(w, defs, "give")
	if why != "":
		return why
	return _problems(w) if t.cow.owner == t.g.id else "handed over, and she is still yours"


## A made world left alone for a fortnight, a band with two cows in it: nothing breaks, and they eat or keep them.
func left_alone_for_a_fortnight() -> String:
	var t := _on_the_road()
	var w: World = t.w
	var R = Groups3.Lazy.l(RUSTLE)
	R.take(w, defs, t.g, t.folk, [t.cow])
	var t0 := Time.get_ticks_usec()
	for k in 1000:
		R.day(w, defs, t.g, t.folk) if k == 0 else R.of_party(w, [t.e])
	print("   a thousand looks at a party: %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	Skip.begin(w, defs)
	Skip.run(w, defs, 10)
	Skip.finish(w, defs, 0)
	for d in 4:
		Sim2.run(w, defs, Clock.DAY)
		var bad := _problems(w)
		if bad != "":
			return "day %d: %s" % [d, bad]
	print("   a fortnight on: the cow %s, the band %s" % ["alive, of %d" % t.cow.owner if t.cow.alive else "eaten", "there" if t.g.alive else "gone"])
	return ""
