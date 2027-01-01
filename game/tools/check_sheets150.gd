extends SceneTree
## 1.5: the simulation's half of the second batch of screen changes. Scenario names (`check_sheets150::<name>`)
## are the asks ledger's proof:
##  - recipe_teachers: only people of villages you have word of, nearest first, only what you don't know;
##  - markets_told_in_time (market_notice): your own this morning, one you've heard of the day before, once each,
##    never asleep, never one you haven't heard of or can't walk to in a day; an old save without the
##    key loads, and what is kept is whole numbers;
##  - a_page_on_markets (help_dream_market): met on seeing a stall or being told of a market, its page there and true;
##  - one_page_a_morning (help_dream_pacing): everything met at once still comes a page at a time, never two
##    mornings running, the first day's page counted;
##  - lessons_offered_less (teach_less): wanted less than it was, by nature and by want of company and regard;
##    other offers, and lessons asked for, as they were.
## tests/test_sheets150.py runs it.
##   godot --headless --path game --script res://tools/check_sheets150.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Known := preload("res://sim/systems/known.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const News := preload("res://sim/systems/news.gd")
const NewsFind := preload("res://sim/systems/news_find.gd")
const Mercantile := preload("res://sim/systems/mercantile.gd")
const MarketNotice := preload("res://sim/systems/market_notice.gd")
const HelpDreams := preload("res://sim/systems/help_dreams.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Commands := preload("res://sim/core/commands.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const BetweenScreens := preload("res://view/between_screens.gd")
const NewsText := preload("res://view/news_text.gd")
const Pictures := preload("res://view/pictures.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-24T00:00:00Z"
const NAMES := ["recipe_teachers", "markets_told_in_time", "a_page_on_markets", "one_page_a_morning", "lessons_offered_less"]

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


func _world(p_seed := 5) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	return w


## The other villages with people in them, nearest the player first.
func _others(w: World) -> Array:
	var home := Places.home_id(w, w.pc_entity())
	var out: Array = w.map.places.map(func(p): return String(p.id)).filter(func(id): return id != home and w.place_ids.has(id) and not Places.members(w, id).is_empty())
	out.sort_custom(func(a, b): return MarketNotice.hours_to(w, defs, w.pc_entity(), a) < MarketNotice.hours_to(w, defs, w.pc_entity(), b))
	return out


func _again(w: World) -> World:
	var got: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "1.5"))), defs)
	return got.world


# --- recipe_teachers --------------------------------------------------------------------------

func recipe_teachers() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var key := ""
	for k in Knowledge.learnable(defs):
		if String(k).begins_with(Knowledge.PROCESS) and not Knowledge.knows(w, defs, pc, String(k)):
			key = String(k)
			break
	var pid := Knowledge.id_of(key)
	for id in w.entity_ids():   # (nobody knows it, but those we say)
		var rs: Array = w.entities[id].ai.get(Knowledge.RECIPES, []).duplicate()
		rs.erase(pid)
		w.entities[id].ai[Knowledge.RECIPES] = rs
	var home := Places.home_id(w, pc)
	var near = Places.members(w, home).filter(func(m): return m.id != pc.id and m.kind == "person")[0]
	var strangers := _others(w).filter(func(id): return Known.of(w, id).is_empty())
	if strangers.is_empty():
		return "a new world should have a village nobody has word of"
	var far = Places.members(w, strangers[0]).filter(func(m): return m.kind == "person")[0]
	Knowledge._add(far, key)
	if NewsFind.who_knows(w, defs, pc).has(key):
		return "%s of a village you have no word of isn't told" % far.name
	Knowledge._add(near, key)
	var got: Array = NewsFind.who_knows(w, defs, pc).get(key, [])
	if got.size() != 1 or int(got[0].id) != near.id or not bool(got[0].home):
		return "someone at home who knows it is: %s" % [got]
	News.learn(w, pc, {"k": "prices", "p": strangers[0], "w": {}, "t": w.time})
	if Known.of(w, strangers[0]).is_empty():
		Known.heard(w, {"k": "ways", "p": strangers[0], "s": "trade", "m": 5, "b": 2, "t": w.time})
	if Known.of(w, strangers[0]).is_empty():
		return "word of %s should put it in the book" % strangers[0]
	got = NewsFind.who_knows(w, defs, pc).get(key, [])
	if got.size() != 2 or int(got[0].id) != near.id or int(got[1].id) != far.id:
		return "once you have word of the village, %s too, the nearer first: %s" % [far.name, got]
	Knowledge._add(pc, key)
	if NewsFind.who_knows(w, defs, pc).has(key):
		return "nothing for a recipe you know"
	return ""


# --- market_notice ----------------------------------------------------------------------------

## A market stall in the open at a village (check_mercantile130's way).
func _stall(w: World, pid: String) -> bool:
	if Buildings.market(w, defs, pid) != null:
		return true
	var a: Rect2i = Places.area(w, pid)
	for y in range(a.position.y, a.end.y):
		for x in range(a.position.x, a.end.x):
			var p := Vector2i(x, y)
			var q := Vector2i(x + 1, y)
			if w.map.walkable(p) and w.map.walkable(q) and w.structure_at(p) == null and w.structure_at(q) == null and Places.free_beside(w, Rect2i(p, Vector2i(2, 1)), p).x >= 0:
				w.add_structure(defs, "market_stall", p)
				return true
	return false


func _to_day(w: World, pid: String, before: int, hour: int) -> void:
	var d := Clock.day(w.time) + 1
	while (d + before) % Mercantile.MARKET_EVERY != Mercantile.market_offset(pid):
		d += 1
	w.time = d * Clock.DAY + hour * Clock.HOUR


func markets_told_in_time() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var near: String = _others(w)[0]
	if not _stall(w, home) or not _stall(w, near):
		return "no room for a stall"
	pc.ai.erase("news")
	pc.ai.erase(MarketNotice.KEY)
	var told := func(): return MarketNotice.due(w, defs).map(func(r): return String(r.p))
	# at home
	_to_day(w, home, 0, 3)
	if home in told.call():
		return "not in the small hours"
	w.time += 4 * Clock.HOUR
	pc.action = {"type": "sleep", "until": w.time + Clock.HOUR}
	if not told.call().is_empty():
		return "never asleep"
	pc.action = null
	var rows: Array = MarketNotice.due(w, defs)
	if rows.is_empty() or String(rows[0].p) != home or not bool(rows[0].own):
		return "on waking, your own village's market day is told: %s" % [rows]
	var own := "Market day at %s today" % Places.label(w, home)   # 1.6 (market_toast_place): named, wherever you are
	if not NewsText.market_notices(w, defs, rows)[0].begins_with(own):
		return "in these words: %s" % [NewsText.market_notices(w, defs, rows)]
	var was: Vector2i = pc.pos
	pc.pos = Places.area(w, near).get_center()
	var away: String = NewsText.market_notices(w, defs, rows)[0]
	pc.pos = was
	if not away.begins_with(own) or not "anyone there" in away:
		return "and from another village: %s" % away
	MarketNotice.mark(w, rows)
	if home in told.call():
		return "once"
	_to_day(w, home, 0, 20)
	if home in told.call():
		return "not when the day is all but over"
	# another village's, the day before
	_to_day(w, near, 1, 8)
	if near in told.call():
		return "not of a market you haven't heard of"
	News.learn(w, pc, {"k": "market", "p": near, "d": Clock.day(w.time) + 1, "t": w.time})
	var walk := MarketNotice.hours_to(w, defs, pc, near)
	if walk > MarketNotice.WALK_HOURS:
		pc.pos = Places.area(w, near).position - Vector2i(20, 0)
	rows = MarketNotice.due(w, defs).filter(func(r): return String(r.p) == near)
	if rows.size() != 1 or bool(rows[0].own):
		return "heard of, it's told the day before: %s" % [rows]
	var line := NewsText.market_notices(w, defs, rows)[0]
	if not "tomorrow" in line or not "walk" in line:
		return "in these words: %s" % line
	print("  \"%s\"" % line)
	MarketNotice.mark(w, rows)
	if near in told.call():
		return "once"
	# remembered: the next one, with the word of it long gone, and through a save
	w = _again(w)
	pc = w.pc_entity()
	for k in pc.ai[MarketNotice.KEY]:
		if not (pc.ai[MarketNotice.KEY][k] is int):
			return "whole numbers after a reload: %s" % [pc.ai[MarketNotice.KEY]]
	pc.ai.erase("news")
	_to_day(w, near, 1, 8)
	if not near in MarketNotice.due(w, defs).map(func(r): return String(r.p)):
		return "a market once heard of is told of every time it comes round"
	var stood: Vector2i = pc.pos
	pc.pos = Vector2i(0, 0) if (Vector2(Places.area(w, near).position)).length() > 500.0 else Vector2i(w.map.width - 1, w.map.height - 1)
	if MarketNotice.hours_to(w, defs, pc, near) > MarketNotice.WALK_HOURS and near in MarketNotice.due(w, defs).map(func(r): return String(r.p)):
		return "not one over a day's walk off"
	pc.pos = stood
	# an old save has no such key
	pc.ai.erase(MarketNotice.KEY)
	w = _again(w)
	if w.pc_entity().ai.has(MarketNotice.KEY):
		return "the old save had it already"
	MarketNotice.due(w, defs)
	return ""


# --- the help dreams --------------------------------------------------------------------------

func a_page_on_markets() -> String:
	var w := _world()
	var home = w.entities[w.homestead]
	home.ai["almanac"] = {}
	w.events.clear()
	w.time += 3 * Clock.DAY
	if HelpDreams.met_lately(w, defs).has("markets"):
		return "nothing met it yet"
	home.ai["almanac"] = {"structure:market_stall": Clock.day(w.time)}
	if not HelpDreams.met_lately(w, defs).has("markets"):
		return "a stall first seen meets it"
	home.ai["almanac"] = {}
	HelpDreams.meet(w, "markets")
	if not HelpDreams.met_lately(w, defs).has("markets"):
		return "so does being told of a market"
	var p: Dictionary = BetweenScreens.HELP.get("markets", {})
	var body := String(p.get("body", ""))
	for want in ["every day", "Every fifth day", "Leave goods", "cheap", "dear", "trading partners", "anyone there trades with anyone", "a little less"]:
		if not want in body:
			return "the page should say '%s'" % want
	if Mercantile.MARKET_EVERY != 5:
		return "the page says every fifth day"
	for k in p.pics:
		var key := String(k)
		if (Pictures.stat(key.get_slice(":", 1)) if key.begins_with("stat:") else Pictures.of(defs, key)) == null:
			return "no picture for %s" % key
	return ""


func one_page_a_morning() -> String:
	var w := _world()
	var home = w.entities[w.homestead]
	w.events.clear()
	HelpDreams.paced(w)   # (the first day's page)
	var first := Clock.day(w.time)
	var shown := []
	var book := {"structure:market_stall": 0, "animal:wolf": 0, "disease:flux": 0, "injury:cut": 0, "spell:mend": 0, "crop:barley": 0,
			"animal:goat": 0, "structure:ruin": 0, "structure:raft": 0, "structure:god_shrine": 0, "item:handcart": 0}
	for day in 24:
		w.time += Clock.DAY
		for k in book:
			book[k] = Clock.day(w.time)   # (all of it met again today, as if on the first morning)
		home.ai["almanac"] = book.duplicate()
		var today := 0
		for wake in 3:   # (slept again the same day)
			var th := HelpDreams.due(w, defs)
			if th == "":
				continue
			HelpDreams.mark(w, th)
			today += 1
			shown.append(Clock.day(w.time))
		if today > 1:
			return "%d pages on one day" % today
	if shown.is_empty() or int(shown[0]) - first < HelpDreams.EVERY_DAYS:
		return "none until the first day's page is a day behind: %s" % [shown]
	for i in range(1, shown.size()):
		if int(shown[i]) - int(shown[i - 1]) < HelpDreams.EVERY_DAYS:
			return "never two mornings running: %s" % [shown]
	if shown.size() < 10:
		return "but each still comes in its turn: %s" % [shown]
	return ""


# --- teach_less -------------------------------------------------------------------------------

func lessons_offered_less() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var e = Places.members(w, Places.home_id(w, pc)).filter(func(m): return m.id != pc.id and m.kind == "person")[0]
	var teach := {"what": "teach", "skill": "foraging"}
	var wait := func(traits: Array, needs: float) -> float:
		e.ai["traits"] = traits
		for n in ["belonging", "esteem"]:
			e.needs[n] = needs
		return Offers.teach_wait(defs, e)
	var plain: float = wait.call(["steady", "devout"], 60.0)
	var caring: float = wait.call(["caring", "steady"], 60.0)
	var timid: float = wait.call(["timid", "steady"], 60.0)
	var lazy: float = wait.call(["lazy", "steady"], 60.0)
	print("  days between: plain %.1f, caring %.1f, timid %.1f, lazy %.1f" % [plain, caring, timid, lazy])
	if not (caring < plain and plain < timid and plain < lazy):
		return "a caring one more, a timid or a lazy one less"
	var keenest: float = wait.call(["caring", "curious"], 0.0)
	if keenest * Clock.DAY <= Offers.COOLDOWN:
		return "less across the board: even the keenest waits longer than anyone did (%.1f days)" % keenest
	if wait.call(["steady", "devout"], 20.0) >= plain or wait.call(["steady", "devout"], 95.0) <= plain:
		return "someone short of company or regard is keener, someone with plenty of both less"
	wait.call(["steady", "devout"], 60.0)
	e.ai["offered_at"] = w.time - Clock.DAY
	var next_day := Offers.score(w, defs, e, teach)
	if next_day >= Offers.SCORE * 0.5:
		return "the next day they've better things to do: %.2f" % next_day
	e.ai["offered_at"] = w.time - int((plain + 0.1) * Clock.DAY)
	if not is_equal_approx(Offers.score(w, defs, e, teach), Offers.SCORE):
		return "and the wish is whole again after some days, so they do still come"
	e.ai["offered_at"] = w.time - Clock.DAY
	if not is_equal_approx(Offers.score(w, defs, e, {"what": "help", "plan": 1}), Offers.SCORE):
		return "an offer of help is as it was"
	return ""
