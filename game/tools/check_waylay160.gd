extends SceneTree
## 1.6 (systems/waylay.gd; docs/ROAD_160_PLAN.md): robbed on the road. tests/test_waylay160.py runs it.
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_waylay160.gd [-- --only name]

const Args := preload("res://tools/args.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Commands := preload("res://sim/core/commands.gd")
const News := preload("res://sim/systems/news.gd")
const NewsText := preload("res://view/news_text.gd")
const EventText := preload("res://view/event_text.gd")
const Waylay := preload("res://sim/systems/waylay.gd")

const UTC := "2026-12-31T00:00:00Z"
const NAMES := ["who_goes_and_who_doesnt", "they_take_and_go", "each_by_their_nature", "the_busy_road_is_watched", "word_gets_home", "a_camp_by_the_road_is_word_enough", "the_hungry_risk_the_road", "what_comes_home_counts", "the_word_goes_far",
	"you_hand_it_over", "you_fight", "you_run", "a_save_in_the_middle"]

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	if args.has("save"):   # (a world for ui_road160_check: the player stopped on the road)
		var f := FileAccess.open(String(args.save), FileAccess.WRITE)
		f.store_string(Codec.to_json(Codec.to_dict(_stopped().w, defs, UTC)))
		f.close()
		quit(0)
		return
	var only := String(args.get("only", ""))
	var failed := 0
	for name in NAMES:
		if only != "" and name != only:
			continue
		var got = call(name)
		var msg: String = got if got is String else "a script error"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A band of `n` camped in the wilds with `days` of food, and a carrier of another village by it with goods. {w, g, folk, e}.
func _there(n: int, days: float, goods := {"cheese": 20, "axe": 2}, traits := ["steady"], kit := []) -> Dictionary:
	var w := World.new()
	w.found(defs, 5, UTC)
	w._defs = defs
	w.checks = true
	w.time += 9 * Clock.HOUR - w.time % Clock.DAY + Clock.DAY
	var home := Places.home_id(w, w.pc_entity())
	var party := []
	for i in n:
		var p = Duel.person(w, defs, "Raider%d" % i, Places.area(w, home).get_center(), [], "aggressive", "melee", {"strength": 13 if i == 0 else 11})
		_give(w, p.inventory, "club", 1)
		p.ai["wandering"] = {"since": w.time, "from": home}
		p.ai["traits"] = ["bold", "steady"]
		party.append(p)
	if not Groups.found_band(w, defs, party):
		return {}
	var g = Groups.group_of(w, party[0])
	var folk := Groups.members(w, g)
	for p in folk:
		p.pos = Vector2i(g.pos)
		p.tier = 2
	var guard := 0
	while preload("res://sim/systems/scouts.gd").food_days(w, defs, g) < days and guard < 200:
		_give(w, folk[guard % folk.size()].inventory, "cheese", 1)
		guard += 1
	var from := ""
	for p in w.map.places:
		if String(p.id) != home and not Places.members(w, String(p.id)).is_empty():
			from = String(p.id)
			break
	var e = Places.members(w, from)[0]
	e.ai["traits"] = traits
	for sk in e.inventory.duplicate():
		w.ledger_change(String(sk.item), -int(sk.qty))
	e.inventory.clear()
	for item in kit:
		_give(w, e.inventory, item, 1)
	var own := {}
	for sk in e.inventory:
		own[String(sk.item)] = int(sk.qty)
	for item in goods:
		_give(w, e.inventory, item, int(goods[item]))
	e.tier = 2
	e.pos = Vector2i(g.pos) + Vector2i(6, 0)
	e.ai["round"] = {"from": from, "to": home, "x": Places.area(w, home).get_center().x, "y": Places.area(w, home).get_center().y, "stage": "out", "kit": own, "why": "sell",
			"until": w.time + 3 * Clock.DAY, "set": w.time}
	return {"w": w, "g": g, "folk": folk, "e": e, "from": from, "home": home}


func _give(w, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _last(w, kind: String) -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if String(w.events[i].kind) == kind:
			return w.events[i]
	return {}


func _count(people: Array, item: String) -> int:
	var n := 0
	for p in people:
		n += Inventory.count(p.inventory, item)
	return n


func _pass(t: Dictionary) -> Dictionary:
	Waylay.passing(t.w, defs, t.e, Vector2(t.e.pos), Vector2(t.e.pos) + Vector2(8, 0))
	return _last(t.w, "waylaid")


## Hunger and greed send them; a full belly, a poor load, or a strong escort doesn't.
func who_goes_and_who_doesnt() -> String:
	if _pass(_there(3, 0.2)).is_empty():
		return "a starving band of three let food go by"
	if not _pass(_there(3, 6.0)).is_empty():
		return "a fed band with an ordinary leader robbed somebody"
	if not _pass(_there(3, 0.2, {"cheese": 1})).is_empty():
		return "they went out for one cheese"
	var t := _there(3, 6.0, {"axe": 8})
	Groups.leader(t.w, t.g).ai["traits"] = ["greedy", "ambitious"]
	if _pass(t).is_empty():
		return "a greedy leader let eight axes go by"
	t = _there(2, 0.2, {"cheese": 6}, ["bold"], ["spear"])
	t.e.ai["sally"] = {"k": "trip", "f": []}
	for i in 5:
		var p = Duel.person(t.w, defs, "Guard%d" % i, t.e.pos, ["spear", "wooden_shield"] if defs.has("items", "wooden_shield") else ["spear"], "aggressive", "melee", {"strength": 14})
		p.ai["follow"] = {"l": t.e.id}
		t.e.ai.sally.f.append(p.id)
	if not _pass(t).is_empty():
		return "two of them set on six"
	t = _there(3, 0.2)
	t.e.pos += Vector2i(70, 0)
	if not _pass(t).is_empty():
		return "seen from seventy tiles off"
	return ""


## What is taken goes to them and nothing is made or lost; the carrier keeps their own, and turns for home.
func they_take_and_go() -> String:
	var t := _there(3, 0.2, {"cheese": 20, "axe": 2}, ["timid"], ["knife"] if defs.has("items", "knife") else [])
	var had := _count(t.folk, "cheese")
	var own: Dictionary = t.e.ai.round.kit.duplicate()
	var ev := _pass(t)
	if ev.is_empty():
		return "nobody robbed"
	if String(ev.data.how) != "gave":
		return "timid, alone against three, they %s" % ev.data.how
	var took := int(ev.data.taken.get("cheese", 0))
	if took <= 0 or _count(t.folk, "cheese") - had != took or Inventory.count(t.e.inventory, "cheese") != 20 - took:
		return "%d cheese told, %d got, %d left" % [took, _count(t.folk, "cheese") - had, Inventory.count(t.e.inventory, "cheese")]
	for item in own:
		if Inventory.count(t.e.inventory, item) < int(own[item]):
			return "their own %s went too" % item
	if String(t.e.ai.round.stage) != "back":
		return "robbed of nearly all of it, they went on"
	var bad: Array = Array(Invariants.check(t.w, defs))
	if not bad.is_empty():
		return str(bad.slice(0, 3))
	Waylay.passing(t.w, defs, t.e, Vector2(t.e.pos), Vector2(t.e.pos) + Vector2(8, 0))
	var n := 0
	for x in t.w.events:
		n += int(String(x.kind) == "waylaid")
	return "" if n == 1 else "robbed again on the way home of next to nothing"


## The same three of a band, and carriers of three natures: one gives, one fights, one is off.
func each_by_their_nature() -> String:
	var t := _there(2, 0.2, {"cheese": 30}, ["bold"], ["spear"])
	t.e.attributes["strength"] = 18
	var w := Waylay.weigh(t.w, defs, t.g, t.folk, t.e)
	if Waylay.answer(t.w, defs, t.e, t.folk, 0.35, 1.0) != "fought":
		return "bold, and the stronger, they gave it up"
	t.e.ai["traits"] = ["timid"]
	if Waylay.answer(t.w, defs, t.e, t.folk, 0.9, 1.0) == "fought":
		return "timid, at nine to one, they fought"
	for m in t.folk:
		_give(t.w, m.inventory, "stone", 18)
	Inventory.take(t.e.inventory, "cheese", 28)
	t.w.ledger_change("cheese", -28)
	if Waylay.answer(t.w, defs, t.e, t.folk, 0.9, 1.0) != "ran":
		return "lightly laden, with laden men after them, they didn't run"
	return "" if w.has("v") else "nothing weighed"


## Of two roads in reach they watch the one loads go down, and none when nobody wants for anything.
func the_busy_road_is_watched() -> String:
	var t := _there(3, 0.2)
	var w = t.w
	if Waylay.watch(w, defs, t.g).x >= 0:
		return "they watch a road no load was ever sent down"
	var ids: Array = w.map.places.map(func(p): return String(p.id))
	var by := []
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var at := Geometry2D.get_closest_point_to_segment(Vector2(t.g.pos), Vector2(Places.area(w, ids[i]).get_center()), Vector2(Places.area(w, ids[j]).get_center()))
			if at.distance_to(Vector2(t.g.pos)) < 60.0:
				by.append([ids[i], ids[j]])
	if by.size() < 2:
		return "the map has no two roads by the camp"
	for i in 6:
		Waylay.sent(w, by[1][0], by[1][1], 50.0)
	Waylay.sent(w, by[0][0], by[0][1], 50.0)
	t.g.ai.erase(Waylay.ROAD)
	var at := Waylay.watch(w, defs, t.g)
	if at.x < 0:
		return "a road loads go down isn't watched"
	var a := Vector2(Places.area(w, by[1][0]).get_center())
	var b := Vector2(Places.area(w, by[1][1]).get_center())
	if Geometry2D.get_closest_point_to_segment(Vector2(at), a, b).distance_to(Vector2(at)) > 3.0:
		return "they watch the quieter road"
	w.time += 7 * Clock.HOUR - w.time % Clock.DAY + Clock.DAY
	Waylay.hour(w, defs)
	var out: Array = t.folk.filter(func(m): return String(m.ai.get("lay", {}).get("stage", "")) == "wait")
	if out.size() != 2:
		return "%d of three went to wait by it" % out.size()
	for i in 12:
		w.time += Clock.HOUR
		for m in out:
			Waylay.hour_away(w, defs, m)
		if i == 6 and Vector2(out[0].pos).distance_to(Vector2(at)) > 6.0 and out[0].ai.has("lay") and String(out[0].ai.lay.stage) == "wait":
			return "seven hours on they are %d tiles from it" % int(Vector2(out[0].pos).distance_to(Vector2(at)))
		Waylay.hour(w, defs)
	if out.any(func(m): return String(m.ai.get("lay", {}).get("stage", "")) == "wait"):
		return "still there after dark"
	var fed := _there(3, 9.0)
	for i in 6:
		Waylay.sent(fed.w, by[1][0], by[1][1], 50.0)
	return "" if Waylay.watch(fed.w, defs, fed.g).x < 0 else "a fed band, and no greed in it, watches the road"


## The robbed know, their village knows once they're home, the road is thought dangerous, and it fades.
## Heard to be camped by the road, a band makes it dangerous before anybody is robbed; one nobody has told of doesn't.
func a_camp_by_the_road_is_word_enough() -> String:
	var t := _there(3, 6.0)
	var w = t.w
	var ids: Array = w.map.places.map(func(x): return String(x.id)).filter(func(i): return not Places.members(w, i).is_empty())
	var a := Vector2(Places.area(w, ids[0]).get_center())
	var b := Vector2(Places.area(w, ids[1]).get_center())
	for e in Places.members(w, ids[0]):
		e.ai["news"] = []
	if Waylay.danger(w, ids[0], ids[1]) > 0.0:
		return "dangerous, and nobody has said so"
	var at := Vector2i(a.lerp(b, 0.5))
	var News = load("res://sim/systems/news.gd")
	News.learn(w, Places.members(w, ids[0])[0], {"k": "band", "p": ids[0], "s": "", "t": w.time, "a": int(t.g.id), "nm": "Greyfell", "n": 4, "x": at.x, "y": at.y})
	w.time += 5
	var d: float = Waylay.danger(w, ids[0], ids[1])
	print("   danger %.2f, %d robbers" % [d, Waylay.robbers(w, ids[0], ids[1])])
	if d < 0.3 or Waylay.robbers(w, ids[0], ids[1]) != 4:
		return "they were told of a camp of four on the road and think nothing of it"
	w.time += 30 * Clock.DAY
	return "" if Waylay.danger(w, ids[0], ids[1]) == 0.0 else "a month-old word still counts"


## A village learns what its loads bring home, and reckons a nearly empty cart by it; the full one coming back is talked of.
func what_comes_home_counts() -> String:
	var t := _there(3, 6.0)
	var w = t.w
	var ids: Array = w.map.places.map(func(x): return String(x.id)).filter(func(i): return not Places.members(w, i).is_empty())
	if Waylay.at_stake(w, defs, ids[0], {"coin": 1}) != Waylay.worth_of(defs, {"coin": 1}):
		return "a village that never sent anybody thinks it knows"
	var before: float = Waylay.pickings(w, ids[0])
	for i in 6:
		Waylay.came_home(w, defs, ids[0], ids[1], {"dried_plums": 28, "apples": 15}, false)
	var full: float = Waylay.worth_of(defs, {"dried_plums": 28, "apples": 15})
	var stake: float = Waylay.at_stake(w, defs, ids[0], {"coin": 1})
	print("   home with %.0f, reckons %.0f at stake" % [full, stake])
	if stake < 0.8 * full or stake > full:
		return "home full six times, and %.0f reckoned of %.0f" % [stake, full]
	if Waylay.pickings(w, ids[0]) <= before:
		return "nobody talks of the full carts"
	var talk: float = Waylay.pickings(w, ids[0])
	Waylay.came_home(w, defs, ids[0], ids[1], {"dried_plums": 28}, true)
	return "" if Waylay.pickings(w, ids[0]) == talk else "a guarded load is easy pickings"


## A far place's traders tell of the carts nobody guards, and its greedy come for them the likelier; guarded ones aren't told of.
## 1.6 (hungry_risk_the_road): a carrier's own kit never crowds out all they meant to take, and a road people are robbed on
## makes a pack lighter for those out to sell, never for those out to buy food.
func the_hungry_risk_the_road() -> String:
	var Rounds = load("res://sim/systems/rounds.gd")
	var got := {}
	for how in [["sell", false, 0.4], ["sell", true, 0.4], ["buy", true, 0.4], ["buy", true, 0.85], ["sell", false, 0.75]]:   # (why, robbed there today, the share of what they can carry that their own things weigh)
		var w := World.new()
		w.found(defs, 5, UTC)
		w._defs = defs
		w.checks = true
		var from := Places.home_id(w, w.pc_entity())
		var to := ""
		for p in w.map.places:
			if String(p.id) != from and not Places.members(w, String(p.id)).is_empty():
				to = String(p.id)
		var c = Places.members(w, from).filter(func(o): return o.id != w.pc)[0]
		for st in c.inventory.duplicate():
			w.ledger_change(String(st.item), -int(Inventory.take(c.inventory, String(st.item), int(st.qty)).qty))
		var each: float = defs.get_def("items", "stone").weight
		_give(w, c.inventory, "stone", int(Inventory.carry_limit(defs, c) * float(how[2]) / each))
		var axes := int(Inventory.carry_limit(defs, c) * 0.6 / float(defs.get_def("items", "axe").weight))
		_give(w, c.inventory, "axe", axes)
		if how[1]:
			for i in 3:
				Waylay.ill(w, from, Vector2i((Vector2(Places.area(w, from).get_center()) + Vector2(Places.area(w, to).get_center())) / 2.0) + Vector2i(i, 0))
			if Waylay.danger(w, from, to) < 0.8:
				return "three robberies there today should be a dangerous road: %.2f" % Waylay.danger(w, from, to)
		var goods := {"axe": axes}
		Rounds._lighten(w, defs, c, goods, from, "", to, String(how[0]))
		got["%s %s %s" % [how[0], how[1], how[2]]] = int(goods.get("axe", 0))
		var bad := Invariants.check(w, defs)
		if not bad.is_empty():
			return "%s: %s" % [how, bad[0]]
	print("  axes taken: %s" % [got])
	if got["sell true 0.4"] >= got["sell false 0.4"]:
		return "selling, they take less down a dangerous road: %s" % [got]
	if got["buy true 0.4"] != got["sell false 0.4"]:
		return "the hungry take as much as down a safe one: %s" % [got]
	if got["buy true 0.85"] < 1 or got["sell false 0.75"] < 1:
		return "heavily laden with their own, they still take some of it: %s" % [got]
	return ""


func the_word_goes_far() -> String:
	var w = _there(3, 6.0).w
	var Outlaws = load("res://sim/systems/outlaws.gd")
	load("res://sim/systems/far.gd").ensure(w, defs)
	var p: Dictionary = w.far.places[0]
	var ids: Array = w.map.places.map(func(x): return String(x.id)).filter(func(i): return not Places.members(w, i).is_empty() and Places.fullest_store(w, defs, Places.area(w, i)) != null)
	if ids.size() < 2:
		return "no two villages with a store"
	Outlaws.far_word(w, defs, p, ids[0])
	var before: float = Outlaws._drawn(p)
	for i in 8:
		Waylay.sent(w, ids[0], ids[1], 100.0)
	Outlaws.far_word(w, defs, p, ids[0])
	var after: float = Outlaws._drawn(p)
	print("   drawn %.2f, and %.2f with eight rich loads gone by" % [before, after])
	if after <= before + 0.3:
		return "the loads on the road were not told of"
	var took := []
	for road in [100, 20, 0]:   # (no chance in it: the richer and less guarded the road, the sooner)
		p.merge({"word_b": 50, "word_g": 0, "word_l": road}, true)
		p.erase("word_r")
		var n := 0
		var t0: int = w.time
		while n < 400:
			n += 1
			w.time += Clock.DAY
			p["word_t"] = Clock.day(w.time)
			if not Outlaws.far_mark(w, defs, p).is_empty():
				break
		took.append(n)
		w.time = t0
	print("   set out after %s days: a rich road, a poor one, and none" % [took])
	if not (took[0] < took[1] and took[1] < took[2]) or took[0] < 15:
		return "sooner for a richer road, and never at once: %s" % [took]
	var out := {}   # (their minds made up long since: the days of a year they go on)
	for d in Clock.year_days(defs.config.calendar):
		w.time += Clock.DAY
		p.merge({"word_r": 100000, "word_t": Clock.day(w.time)}, true)
		var s := Clock.season(w.time, defs.config.calendar)
		if not Outlaws.far_mark(w, defs, p).is_empty():
			out[s] = int(out.get(s, 0)) + 1
	print("   days of the year they would set out: %s" % [out])
	if out.has("winter") or int(out.get("autumn", 99)) >= int(out.get("summer", 0)) or int(out.get("spring", 0)) == 0:
		return "nobody goes for riches in the snow, or with it coming: %s" % [out]
	p["word_r"] = 100000
	p["word_t"] = Clock.day(w.time)
	w.time += Outlaws.WORD_DAYS * Clock.DAY * 2
	if not Outlaws.far_mark(w, defs, p).is_empty() or p.has("word_r"):
		return "old word still draws them"
	return "" if Waylay.pickings(w, ids[0]) < 0.1 else "a road quiet for so long still tempts"


func word_gets_home() -> String:
	var t := _there(3, 0.2, {"cheese": 20, "axe": 2}, ["timid"])
	var ev := _pass(t)
	if ev.is_empty():
		return "nobody robbed"
	News._from_event(t.w, defs, ev)
	var it := {}
	for x in t.e.ai.get("news", []):
		if String(x.k) == "waylaid":
			it = x
	if it.is_empty():
		return "the robbed don't know it"
	if Waylay.danger(t.w, t.from, t.home) > 0.0:
		return "the village knew before they were home"
	var said := NewsText.words(t.w, defs, it, t.w.pc_entity())
	if not said.contains("robbed") or not EventText.told(ev, t.w, defs).contains("robbed"):
		return "told as: %s / %s" % [said, EventText.told(ev, t.w, defs)]
	print("  ", said, "\n  ", EventText.told(ev, t.w, defs))
	t.e.ai.erase("round")
	var o = t.folk[0]
	for m in Places.members(t.w, t.from):
		if m != t.e:
			o = m
	if o == t.folk[0]:
		o = Duel.person(t.w, defs, "Neighbour", Places.area(t.w, t.from).get_center(), [], "defensive", "melee", {})
		preload("res://sim/systems/social.gd").form(t.w, "home", o.id, t.w.place_ids[t.from], {}, true)
	News.learn(t.w, o, it, t.e.id)
	Waylay.ill(t.w, t.from, Vector2i(int(ev.data.x), int(ev.data.y)))
	var a := Vector2(Places.area(t.w, t.from).get_center())
	var b := Vector2(Places.area(t.w, t.home).get_center())
	var off := Geometry2D.get_closest_point_to_segment(Vector2(int(ev.data.x), int(ev.data.y)), a, b).distance_to(Vector2(int(ev.data.x), int(ev.data.y)))
	Waylay.ill(t.w, t.from, Vector2i(a.lerp(b, 0.5)))
	var now := Waylay.danger(t.w, t.from, t.home)
	if now < 0.5:
		return "robbed on it (%d tiles off the line), the road is %.2f dangerous" % [int(off), now]
	t.w.time += 60 * Clock.DAY
	return "" if Waylay.danger(t.w, t.from, t.home) < now * 0.4 else "sixty days on it is as dangerous as ever"


# --- the player --------------------------------------------------------------------------------------------------

## The player on the road by a hungry band's camp with a load, the band come out to them and asking.
func _stopped(n := 3) -> Dictionary:
	var t := _there(n, 0.2)
	var w = t.w
	var pc = w.pc_entity()
	t.e.ai.erase("round")
	pc.pos = Places.free_beside(w, Rect2i(Vector2i(t.g.pos) + Vector2i(9, 0), Vector2i.ONE), t.g.pos)
	_give(w, pc.inventory, "cheese", 25)
	preload("res://sim/systems/tiers.gd").update(w, defs)
	Waylay.hour(w, defs)
	if not t.g.ai.has("lay"):
		return {}
	for i in 90:
		Sim.run(w, defs, 60)
		if pc.ai.has("petition"):
			break
	return t


func _card(t: Dictionary) -> String:
	if t.is_empty():
		return "nobody came out for the player's load"
	var p: Dictionary = t.w.pc_entity().ai.get("petition", {})
	if String(p.get("kind", "")) != "waylay":
		return "no card: %s, %s" % [p, t.folk.map(func(m): return [m.pos, m.ai.get("lay"), m.ai.get("goal")])]
	return ""


func you_hand_it_over() -> String:
	var t := _stopped()
	var bad := _card(t)
	if bad != "":
		return bad
	var pc = t.w.pc_entity()
	print("  ", Petitions.words(t.w, defs, pc.ai.petition))
	for o in Petitions.options(t.w, defs, pc.ai.petition):
		print("  ", o.label, " / ", o.sub, " / ", o.can)
	var had := Inventory.count(pc.inventory, "cheese")
	var why := Petitions.answer(t.w, defs, "give")
	if why != "":
		return why
	if Inventory.count(pc.inventory, "cheese") >= had:
		return "nothing was taken"
	if not pc.combat.is_empty() or t.folk.any(func(m): return m.hostile):
		return "handed over, and they set on you all the same"
	for i in 300:
		Sim.run(t.w, defs, 60)
		if not t.folk.any(func(m): return m.alive and m.ai.has("lay")):
			break
	if t.folk.any(func(m): return m.alive and m.ai.has("lay")):
		return "five hours on they aren't home: %s" % [t.folk.map(func(m): return [m.pos, m.ai.get("lay")])]
	var probs: Array = Array(Invariants.check(t.w, defs))
	return "" if probs.is_empty() else str(probs.slice(0, 3))


func you_fight() -> String:
	var t := _stopped()
	var bad := _card(t)
	if bad != "":
		return bad
	var pc = t.w.pc_entity()
	pc.hp_max = 200
	pc.hp = 200
	Petitions.answer(t.w, defs, "fight")
	if pc.combat.is_empty() or not t.folk.any(func(m): return m.hostile):
		return "no fight came of it"
	for i in 240:
		Sim.run(t.w, defs, 60)
		if not _last(t.w, "waylaid").is_empty() or not t.folk.any(func(m): return m.alive):
			break
	var ev := _last(t.w, "waylaid")
	if not t.folk.any(func(m): return m.alive):
		return ""   # (a band wiped out is a band gone: the fight's own words tell it)
	if ev.is_empty():
		return "never settled: %s" % [t.folk.map(func(m): return [m.alive, m.hp, m.combat, m.ai.get("lay")])]
	if String(ev.data.how) != "fought" or not ev.data.taken.is_empty():
		return "settled as %s" % [ev.data]
	return "" if not t.folk.any(func(m): return m.alive and m.hostile) else "still foes after it"


func you_run() -> String:
	var t := _stopped()
	var bad := _card(t)
	if bad != "":
		return bad
	var pc = t.w.pc_entity()
	var run: Dictionary = Petitions.options(t.w, defs, pc.ai.petition)[2]
	if bool(run.can):
		return "laden with cheese, the player outruns them"
	Inventory.take(pc.inventory, "cheese", 24)
	t.w.ledger_change("cheese", -24)
	for m in t.folk:
		_give(t.w, m.inventory, "stone", 14)
	run = Petitions.options(t.w, defs, pc.ai.petition)[2]
	if not bool(run.can):
		return "with nothing on their back the player can't outrun laden men"
	Petitions.answer(t.w, defs, "run")
	if not pc.combat.is_empty() or String(_last(t.w, "waylaid").get("data", {}).get("how", "")) != "ran":
		return "ran, and %s" % [_last(t.w, "waylaid")]
	return ""


func a_save_in_the_middle() -> String:
	var t := _stopped()
	var bad := _card(t)
	if bad != "":
		return bad
	var r = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(t.w, defs, "t"))), defs).world
	r._defs = defs
	var pc = r.pc_entity()
	if Petitions.stale(r, defs, pc.ai.get("petition", {})) != "":
		return "after a reload they've gone"
	var had := Inventory.count(pc.inventory, "cheese")
	Petitions.answer(r, defs, "give")
	Petitions.answer(t.w, defs, "give")
	if Inventory.count(pc.inventory, "cheese") >= had:
		return "after a reload nothing is taken"
	for i in 60:
		Sim.run(r, defs, 60)
		Sim.run(t.w, defs, 60)
	var one: Dictionary = Codec.to_dict(r, defs, "t")
	var other: Dictionary = Codec.to_dict(t.w, defs, "t")
	one.erase("saved_at_utc")   # (the clock on the wall: a second may go by between the two)
	other.erase("saved_at_utc")
	for k in one:
		if JSON.stringify(one[k]) != JSON.stringify(other.get(k)):
			return "an hour on, the two worlds differ, in %s" % k
	return ""
