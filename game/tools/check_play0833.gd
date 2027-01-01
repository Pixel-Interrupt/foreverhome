extends SceneTree
## 0.83.3 playtest fixes (sim0833), one scenario a finding, with the designer's save where it shows
## the case (pull-1: skipped cleanly when absent):
##  - the watchtower's word says whose tower and which way they come (story.gd `_watch`/`_coming_from`,
##    view/news_text.gd "sighted"); a tower's word doesn't cross to another map (atlas.gd `_take_in`)
##  - far places' ways in said by the map's real gates (NewsText.road / gate_where)
##  - one let go with their home on another map walks to the edge and crosses (Sally.act_home,
##    Atlas.away_home / edge_toward / cross_home); a home made here clears the old map (Social.form)
##  - a body buried where it lies gives up the grave begun elsewhere, its stone back; a grave begun
##    elsewhere raised where they lie instead; a plan nobody is left to raise is given up (graves.gd)
##  - a quarry stands with a tile on stone, or not at all; one off the stone gives nothing (building.gd,
##    buildings.gd `works_ground`, priorities.gd `_stone_site`)
##  - cooking, drying and smoking in batches of up to four, the time in proportion (work.gd `batch`)
##  - Put away names a store by its place, and says what has no room (buildings.gd)
##  - who heads a place (Places.head_of / head_words)
## tests/test_play0833.py runs it.
##   godot --headless --path game --script res://tools/check_play0833.gd -- [--only name] [--pulls <dir>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Story := preload("res://sim/systems/story.gd")
const News := preload("res://sim/systems/news.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Sally := preload("res://sim/systems/sally.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Social := preload("res://sim/systems/social.gd")
const Graves := preload("res://sim/systems/graves.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Building := preload("res://sim/systems/building.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Work := preload("res://sim/systems/work.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Commands := preload("res://sim/core/commands.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const NewsText := preload("res://view/news_text.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Strikeout := preload("res://sim/systems/strikeout.gd")
const Args := preload("res://tools/args.gd")

const PULL := "pull-1"
const PULL_FIRE := "pull-2"   # (the Strike Out card after a fire and a pack of coin)

var defs: Defs
var pulls := ""
var _pulled := {}   # name -> the loaded world, or null (absent)


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	pulls = String(args.get("pulls", ""))
	var failed := 0
	var names := ["sighted_says_whose_and_which_way", "sighted_stays_on_its_map", "roads_by_the_map", "home_over_the_edge",
			"bury_where_they_lie", "raise_it_where_they_lie", "a_grave_nobody_can_raise", "quarry_on_stone",
			"batches_of_four", "put_away_says_where", "who_heads_it", "the_playtest_save", "strike_out_not_from_a_fire"]
	if args.has("only"):
		names = [String(args.only)]
	for name in names:
		var t0 := Time.get_ticks_msec()
		var got = call(name)
		var msg: String = got if got is String else "a script error (see above)"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg) + "  (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	Sim.run(w, defs, 60)
	return w


## A village other than the player's home with people in it.
func _village(w: World) -> String:
	var out := []
	for p in w.place_ids:
		if String(p) != "homestead" and not Places.members(w, String(p)).is_empty():
			out.append(String(p))
	out.sort()
	return out[0] if not out.is_empty() else ""


## An open tile in `area` (nothing built or planned there).
func _open_in(w: World, area: Rect2i) -> Vector2i:
	for y in range(area.position.y + 1, area.end.y - 1):
		for x in range(area.position.x + 1, area.end.x - 1):
			var p := Vector2i(x, y)
			if w.map.walkable(p) and w.structure_at(p) == null and Building.plan_at(w, defs, p) == null:
				return p
	return Vector2i(-1, -1)


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind and int(ev.t) >= since)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


## A villager of `pid` who isn't its head, killed at `at`: their body.
func _body_at(w: World, pid: String, at: Vector2i):
	for m in Places.members(w, pid):
		if m.id != w.pc and Places.head_of(w, defs, pid) != m:
			m.pos = at
			m.action = null
			m.tier = 1
			Needs.die(w, defs, m, "wounds")
			return m
	return null


func _sighted(w: World, who) -> Array:
	return who.ai.get("news", []).filter(func(it): return String(it.get("k", "")) == "sighted")


# --- 1, 2: the watchtower's word ---------------------------------------------------------------------

## A village with a watchtower sights a band a day out: the word says whose tower and the way they
## come (from the place watched), "From the watchtower" to one who lives there. The player hears it
## near the place, and it names the place for one whose home it isn't.
func sighted_says_whose_and_which_way() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var pid := _village(w)
	if pid == "":
		return "no village"
	var area := Places.area(w, pid)
	var spot := _open_in(w, area)
	if spot.x < 0:
		return "no room in %s" % pid
	w.add_structure(defs, "watchtower", spot)
	if not Story._tower(w, defs, pid):
		return "%s keeps no watch with a tower there" % pid
	pc.pos = Places.free_beside(w, area, area.get_center())
	Story.state(w, pid).next.append({"do": "band", "at": w.time + 12 * Clock.HOUR, "kind": "greedy", "extra": {}})
	Story._watch(w, defs, pid)
	var heard := _sighted(w, pc)
	if heard.size() != 1:
		return "the player heard %d sightings standing by %s" % [heard.size(), pid]
	var it: Dictionary = heard[0]
	if int(it.get("x", -1)) < 0:
		return "the word says nothing of where they come from: %s" % it
	var words: String = NewsText.words(w, defs, it, pc)
	var name: String = NewsText.place(w, pid)
	if not words.contains(name + "'s watchtower") or not (words.contains("coming from the ") or words.contains("on their way to")) or not words.contains("a day out"):
		return "words: %s" % words
	if words.contains("toward home"):
		return "still 'toward home': %s" % words
	var b: String = Places.bearing(area, Vector2i(int(it.x), int(it.y)))
	if b != "middle" and not words.contains("from the " + b):
		return "the way (%s) isn't said: %s" % [b, words]
	# one of the place hears it as their own tower's
	var m = Places.members(w, pid)[0]
	var mine: String = NewsText.words(w, defs, it, m)
	if not mine.begins_with("From the watchtower:"):
		return "to one of %s: %s" % [pid, mine]
	print("  %s" % words)
	print("  %s" % mine)
	# far men by their gate
	var fp: Dictionary = w.far.places[0]
	var from: Vector2i = Story._coming_from(w, defs, pid, {"do": "enforcers", "far": int(fp.id)})
	if from != Far.gate_pos(w, defs, String(fp.gate)):
		return "enforcers from %s come from %s, not its gate" % [fp.name, from]
	return ""


## A tower's word doesn't cross to another map with the people who carried it (place ids there are
## another map's), and the towers that see are the live map's own.
func sighted_stays_on_its_map() -> String:
	var w := _world()
	w.cell = "4,1"
	w.atlas = {"v": 1, "cols": 10, "rows": 4, "maps": {}, "next_id": w.next_id}
	var pid := _village(w)
	var m = Places.members(w, pid).filter(func(o): return o.id != w.pc)[0]
	m.ai["news"] = [{"k": "sighted", "p": "homestead", "t": w.time, "s": "greedy", "a": 1, "id": "sighted|homestead|1|greedy|0"},
			{"k": "prices", "p": pid, "t": w.time, "id": "prices|%s|" % pid}]
	var d: Dictionary = m.to_dict()
	var got: Dictionary = Atlas._take_in(w, defs, {"from": "3,1", "ents": [d], "bonds": [], "opinions": [], "homes": {}})
	var e = got.arrived[0] if not got.arrived.is_empty() else null
	if e == null:
		return "nobody arrived"
	if not _sighted(w, e).is_empty():
		return "the tower's word crossed: %s" % [e.ai.news]
	if e.ai.get("news", []).size() != 1:
		return "other news lost too: %s" % [e.ai.news]
	return ""


# --- 3: roads by the map ----------------------------------------------------------------------------

## A far place's way in is said by the map's gates: "the south road" where a road runs to the south
## gate, and where it lies from the hearer when that isn't the way its name says; never "come up the
## south road" as if it ran out of the hearer's village.
func roads_by_the_map() -> String:
	var w := _world()
	var pc := w.pc_entity()
	for g in ["east", "south"]:
		var at: Vector2i = Far.gate_pos(w, defs, g)
		var r: String = NewsText.road(w, defs, g)
		var paved: bool = w.map.terrain_at(at) == "path"
		if r != ("the %s road" % g if paved else "the land's %s edge" % g):
			return "%s gate at %s (%s): %s" % [g, at, w.map.terrain_at(at), r]
	var fp: Dictionary = w.far.places[0]
	var words: String = NewsText.words(w, defs, {"k": "far_band", "p": "far:%d" % int(fp.id), "nm": String(fp.name), "s": String(fp.gate), "n": 3, "t": w.time}, pc)
	if words.contains("come up the") or not words.contains("onto the land by"):
		return "far_band: %s" % words
	var where: String = NewsText.gate_where(w, defs, pc, String(fp.gate))
	var b: String = NewsText.bearing(w, pc, Far.gate_pos(w, defs, String(fp.gate)))
	if where != "" and not where.contains(b):
		return "gate_where %s, bearing %s" % [where, b]
	print("  %s" % words)
	return ""


# --- 4: home over the edge --------------------------------------------------------------------------

## One let go with their home on another map (no home here) walks to the edge toward it and crosses:
## a stub here, queued to step in at home there; out of sight they go at once. Once they have a home
## here, the other map is no longer theirs.
func home_over_the_edge() -> String:
	var w := _world()
	w.cell = "4,1"
	w.atlas = {"v": 1, "cols": 10, "rows": 4, "maps": {}, "next_id": w.next_id}
	if not Atlas.on(w):
		return "no atlas"
	var pid := ""
	for p in w.place_ids:
		if pid == "" or Places.members(w, String(p)).size() > Places.members(w, pid).size():
			pid = String(p)
	var folk: Array = Places.members(w, pid).filter(func(m): return m.id != w.pc)
	if folk.size() < 2:
		return "too few in %s" % pid
	var e = folk[0]
	for b in Social.bonds_of(w, e.id, "home"):
		Social.end(w, b, "test")
	e.bed = null
	e.ai["homemap"] = "5,1"   # (east)
	w._home_cache = {}
	if Atlas.away_home(w, e) != "5,1":
		return "away_home: %s" % Atlas.away_home(w, e)
	var edge: Vector2i = Atlas.edge_toward(w, "5,1", e.pos)
	if edge.x < w.map.width - 61:
		return "the edge toward the east is %s" % edge
	e.tier = 1
	e.action = null
	Sally.release(w, e)
	Sally.act_home(w, defs, e)
	if e.action == null or String(e.action.get("type", "")) != "walk" or not e.ai.has("homeward"):
		return "they don't set off for the edge: %s" % [e.action]
	var t0 := w.time
	e.pos = edge
	e.action = null
	Sally.act_home(w, defs, e)
	if not Atlas.is_stub(e):
		return "at the edge they didn't cross"
	var arr: Array = w.atlas.get("arrivals", {}).get("5,1", [])
	if arr.size() != 1 or int(arr[0].ents[0].id) != int(e.id):
		return "not queued for home: %s" % [w.atlas.get("arrivals", {})]
	if _events(w, "went_home_away", t0).size() != 1:
		return "no went_home_away"
	# away from the bubble: at once
	var f = folk[1]
	for b in Social.bonds_of(w, f.id, "home"):
		Social.end(w, b, "test")
	f.ai["homemap"] = "4,0"   # (north)
	w._home_cache = {}
	f.tier = 2
	Tiers.step_do(w, defs, f, {"name": "go_home"})
	if not Atlas.is_stub(f) or w.atlas.arrivals.get("4,0", []).size() != 1:
		return "away, they didn't go"
	# a home made here: the old map is no longer theirs
	var g = null
	for o in w.living_people():
		if g == null and o.id != w.pc and o != e and o != f and Places.home_id(w, o) != "" and w.place_ids.has(Places.home_id(w, o)):
			g = o
	if g == null:
		return "nobody else at home anywhere"
	g.ai["homemap"] = "5,1"
	if Atlas.away_home(w, g) != "":
		return "one with a home here is sent to another map"
	var gh: String = Places.home_id(w, g)
	for b in Social.bonds_of(w, g.id, "home"):
		Social.end(w, b, "test")
	Social.form(w, "home", g.id, int(w.place_ids[gh]))
	if g.ai.has("homemap"):
		return "a home made here kept the old map"
	return ""


# --- 5: graves --------------------------------------------------------------------------------------

## A headstone begun in the burial ground for someone lying away from it: the player, there first,
## buries them where they lie; the plan is given up and its stone goes back to the household's store.
func bury_where_they_lie() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var pid := _village(w)
	var spot := Duel.wild_tile(w, Places.area(w, pid).get_center(), 6, 2)
	var b = _body_at(w, pid, spot)
	if b == null:
		return "nobody to bury"
	var stores := Places.stores(w, defs, Places.area(w, pid))
	if stores.is_empty():
		return "%s has no store" % pid
	_give(w, pc, "stone", 2)
	var pl = Graves.lay_plan(w, defs, b, "headstone", pid, -1, [pc.inventory])
	if pl == null or int(pl.delivered.get("stone", 0)) != 2:
		return "no headstone plan with its stone: %s" % [pl]
	if Graves._beside_body(pl, b):
		return "the burial ground is beside the body"
	var stone0 := Places.count_at(w, defs, Places.area(w, pid), "stone")
	pc.pos = Places.free_beside(w, Rect2i(b.pos, Vector2i.ONE), b.pos)
	if Graves.plain_refusal(w, defs, pc) != "":
		return "refused: %s" % Graves.plain_refusal(w, defs, pc)
	var t0 := w.time
	if Commands.apply(w, defs, {"type": "work", "process": Graves.PLAIN_PROCESS, "repeat": false, "target": b.id}) != "":
		return "can't start: %s" % Work.check(w, defs, pc, Graves.PLAIN_PROCESS).why
	Sim.run(w, defs, int(defs.get_def("processes", Graves.PLAIN_PROCESS).labour_minutes) * 60 * 2 + 120)
	if Graves.lying(b):
		return "still lying"
	if Graves.plan_for(w, b.id) != null:
		return "the headstone plan stands"
	var c := _events(w, "plan_cancelled", t0).filter(func(ev): return String(ev.data.get("why", "")) == "buried")
	if c.size() != 1:
		return "no plan_cancelled: %s" % [_events(w, "plan_cancelled", t0)]
	if Places.count_at(w, defs, Places.area(w, pid), "stone") != stone0 + 2:
		return "the stone didn't go back to %s's stores (%d -> %d)" % [pid, stone0, Places.count_at(w, defs, Places.area(w, pid), "stone")]
	return _problems(w)


## "Raise it here, where they lie": the grave begun elsewhere comes to the body, its stone and work
## with it, and raised there it holds them.
func raise_it_where_they_lie() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var pid := _village(w)
	var spot := Duel.wild_tile(w, Places.area(w, pid).get_center(), 6, 2)
	var b = _body_at(w, pid, spot)
	if b == null:
		return "nobody"
	_give(w, pc, "stone", 2)
	var pl = Graves.lay_plan(w, defs, b, "headstone", pid, -1, [pc.inventory])
	if pl == null:
		return "no plan"
	pl.labour = 0.5
	var n0 := w.plans.size()
	pc.pos = Places.free_beside(w, Rect2i(b.pos, Vector2i.ONE), b.pos)
	if Graves.lay_refusal(w, defs, pc, b, "headstone", true) != "":
		return "refused: %s" % Graves.lay_refusal(w, defs, pc, b, "headstone", true)
	if Commands.apply(w, defs, {"type": "lay_to_rest", "body": b.id, "marker": "headstone", "here": true}) != "":
		return "lay_to_rest here refused"
	var moved = Graves.plan_for(w, b.id)
	if moved == null or w.plans.size() != n0 or not Graves._beside_body(moved, b) and maxi(absi(int(moved.pos[0]) - b.pos.x), absi(int(moved.pos[1]) - b.pos.y)) > 5:
		return "the plan didn't come: %s" % [moved]
	if int(moved.delivered.get("stone", 0)) != 2 or float(moved.labour) != 0.5:
		return "its stone or work was lost: %s" % [moved]
	Building.add_labour(w, defs, pc, moved, 6 * Clock.HOUR)
	if Graves.lying(b):
		return "not buried when it stood"
	var g = Graves.grave_of(w, b)
	if g == null or (Vector2i(int(g.pos[0]), int(g.pos[1])) - spot).length() > 6.0:
		return "the grave isn't where they lay: %s" % [g]
	# no plan begun: a grave right there, the marker
	var b2 = null
	for p in w.place_ids:
		if b2 == null and String(p) != Places.home_id(w, pc):
			b2 = _body_at(w, String(p), Duel.wild_tile(w, Places.area(w, String(p)).get_center(), 10, 2))
	if b2 == null:
		return "no second body"
	pc.pos = Places.free_beside(w, Rect2i(b2.pos, Vector2i.ONE), b2.pos)
	if Graves.lay(w, defs, pc, b2, "grave_marker", true) != "" and Graves.plan_for(w, b2.id) == null:
		return "no marker where they lie"
	var p2 = Graves.plan_for(w, b2.id)
	if p2 != null and (Vector2i(int(p2.pos[0]), int(p2.pos[1])) - b2.pos).length() > 6.0:
		return "the marker went elsewhere: %s" % [p2]
	return _problems(w)


## A grave plan nobody is left to raise (its household gone, the body out of any village's reach) is
## given up after STALE_DAYS, and the body is seen to like any other: the wild in time.
func a_grave_nobody_can_raise() -> String:
	var w := _world()
	var pid := _village(w)
	var spot := Duel.wild_tile(w, Places.area(w, pid).get_center(), Graves.REACH + 4, 2)
	var b = _body_at(w, pid, spot)
	if b == null:
		return "nobody"
	var pl = Graves.lay_plan(w, defs, b, "grave_marker", pid, -1, [])
	if pl == null:
		return "no plan"
	# the household gone: everyone of it moves away (their home bonds ended)
	for m in Places.members(w, pid):
		for bd in Social.bonds_of(w, m.id, "home"):
			Social.end(w, bd, "test")
	w._home_cache = {}
	b.died = w.time - (Graves.STALE_DAYS + 1) * Clock.DAY
	var home = w.entities[w.homestead]
	home.ai["unburied"] = [b.id]
	home.ai["graves_seen"] = w.obituaries.size()
	var t0 := w.time
	Graves.day(w, defs)
	if Graves.plan_for(w, b.id) != null:
		return "the plan stands with nobody to raise it"
	if _events(w, "plan_cancelled", t0).filter(func(ev): return String(ev.data.get("why", "")) == "nobody").size() != 1:
		return "no plan_cancelled (nobody)"
	b.died = w.time - (Graves.WILD_DAYS + 1) * Clock.DAY
	home.ai["unburied"] = [b.id]
	Graves.day(w, defs)
	if Graves.lying(b):
		return "the wild never takes them"
	return ""


# --- 6: the quarry on stone --------------------------------------------------------------------------

## A quarry may be planned only with a tile of its ground on stone (rock, an ore outcrop, rubble), and
## gives its boon only standing so; one off the stone stands but gives nothing, and says so. A village
## that wants one finds a stone spot or raises none.
func quarry_on_stone() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var grass := Vector2i(-1, -1)
	var stone := Vector2i(-1, -1)
	var c := Places.area(w, "homestead").get_center()
	for r in range(1, 200):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := c + Vector2i(dx, dy)
				if not w.map.in_bounds(p):
					continue
				if Building.placement_problem(w, defs, "quarry", p) != "":
					continue
				var on := false
				for oy in 2:
					for ox in 2:
						var q := p + Vector2i(ox, oy)
						on = on or w.map.has_tag(q, "rock") or w.map.has_tag(q, "ore") or w.map.has_tag(q, "rubble")
				if on and stone.x < 0:
					stone = p
		if stone.x >= 0:
			break
	var area := Places.area(w, "homestead")
	for y in range(area.position.y, area.end.y - 1):
		for x in range(area.position.x, area.end.x - 1):
			var p := Vector2i(x, y)
			var ok := true
			for oy in 2:
				for ox in 2:
					var q := p + Vector2i(ox, oy)
					ok = ok and w.map.walkable(q) and w.structure_at(q) == null and not (w.map.has_tag(q, "rock") or w.map.has_tag(q, "ore") or w.map.has_tag(q, "rubble"))
			if ok and grass.x < 0:
				grass = p
	if stone.x < 0 or grass.x < 0:
		return "no spots (stone %s, open %s)" % [stone, grass]
	var why: String = Building.placement_problem(w, defs, "quarry", grass)
	if not why.contains("has to stand on") or not why.contains("rock"):
		return "off the stone: %s" % why
	if Building.placement_problem(w, defs, "quarry", stone) != "":
		return "on the stone: %s" % Building.placement_problem(w, defs, "quarry", stone)
	# one raised off the stone before: stands, gives nothing, says so
	var q: Dictionary = w.add_structure(defs, "quarry", grass)
	if Buildings.works_ground(w, defs, q):
		return "a quarry on open ground counts as on stone"
	var d: Dictionary = defs.get_def("processes", "quarry_stone")
	if Buildings.works_mult(w, defs, pc, d) != 1.0:
		return "the quarry off the stone still gives %.2f" % Buildings.works_mult(w, defs, pc, d)
	if not Buildings.state_words(w, defs, q).contains("gives nothing"):
		return "its sheet: %s" % Buildings.state_words(w, defs, q)
	var q2: Dictionary = w.add_structure(defs, "quarry", stone)
	if not Buildings.works_ground(w, defs, q2):
		return "a quarry on the stone isn't on it"
	# a village's site for one: on stone or none
	for p in w.place_ids:
		var at: Vector2i = Priorities.site_for(w, defs, Places.area(w, String(p)), "quarry")
		if at.x >= 0 and (Building.placement_problem(w, defs, "quarry", at) != "" or not Buildings.works_ground(w, defs, {"type": "quarry", "pos": [at.x, at.y]})):
			return "%s's quarry site %s isn't on stone" % [p, at]
	return ""


# --- 7: batches ------------------------------------------------------------------------------------

## Cooking at a lit fire takes up to four a round, fewer when there are fewer, the time in proportion;
## drying wants only one to begin. A round made away from the bubble is the data's, as before.
func batches_of_four() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var fire = null
	for s in w.structures:
		if "fire" in defs.get_def("structures", s.type).get("station_tags", []) and float(s.get("fuel", 0.0)) > 0.0:
			fire = s
			break
	if fire == null:
		return "no lit fire"
	fire["fuel"] = 50.0
	pc.pos = Places.beside(w, defs, fire, Vector2i(int(fire.pos[0]), int(fire.pos[1])))
	pc.action = null
	for st in pc.inventory.duplicate():
		if String(st.item) in ["raw_fish", "cooked_fish"]:
			w.ledger_change(String(st.item), -int(st.qty))
			pc.inventory.erase(st)
	_give(w, pc, "raw_fish", 1)
	var d: Dictionary = defs.get_def("processes", "cook_fish")
	var one := Work.labour_seconds(defs, pc, "cook_fish", w)
	_give(w, pc, "raw_fish", 5)
	if Work.batch_units(w, defs, pc, d) != 4:
		return "6 fish, a round of %d" % Work.batch_units(w, defs, pc, d)
	var four := Work.labour_seconds(defs, pc, "cook_fish", w)
	if absi(four - 4 * one) > 4:
		return "four take %d s, one %d s" % [four, one]
	var r2: Dictionary = Work.round_of(defs.get_def("processes", "dry_fish"), 2)
	if int(r2.inputs[0].qty) != 2 or absf(float(r2.outputs[0].qty) - 2.0) > 1e-6 or absf(float(r2.labour_minutes) - 20.0) > 1e-6:
		return "two to dry: %s" % [r2]
	var sm: Dictionary = Work.round_of(defs.get_def("processes", "smoke_meat"), 4)
	if int(sm.inputs[0].qty) != 4 or int(sm.inputs[1].qty) != 1 or absf(float(sm.outputs[0].qty) - 4.0) > 1e-6:
		return "four to smoke: %s" % [sm]
	if Commands.apply(w, defs, {"type": "work", "process": "cook_fish", "repeat": false}) != "":
		return "can't cook: %s" % Work.check(w, defs, pc, "cook_fish").why
	Sim.run(w, defs, four + 120)
	var raw := Inventory.count(pc.inventory, "raw_fish")
	var cooked := Inventory.count(pc.inventory, "cooked_fish")
	if raw != 2 or cooked < 3 or cooked > 5:
		return "after a round: %d raw, %d cooked" % [raw, cooked]
	# two left: a round of two, half the time
	if Work.batch_units(w, defs, pc, d) != 2 or absi(Work.labour_seconds(defs, pc, "cook_fish", w) - 2 * one) > 4:
		return "two left: a round of %d, %d s" % [Work.batch_units(w, defs, pc, d), Work.labour_seconds(defs, pc, "cook_fish", w)]
	# the data's round away from the bubble (k 0): dry_fish's four when there are four
	for st in pc.inventory.duplicate():
		if String(st.item) == "raw_fish":
			w.ledger_change("raw_fish", -int(st.qty))
			pc.inventory.erase(st)
	_give(w, pc, "raw_fish", 6)
	Work._complete(w, defs, pc, "dry_fish", null)
	if Inventory.count(pc.inventory, "raw_fish") != 2:
		return "away, a drying round took %d of 6" % (6 - Inventory.count(pc.inventory, "raw_fish"))
	# one fish is enough to begin drying (where it can be dried)
	var rack = null
	for t in defs.listed("structures"):
		if "drying" in defs.get_def("structures", t).get("station_tags", []):
			rack = t
			break
	if rack != null:
		var at := Duel.wild_tile(w, pc.pos, 2, 2)
		w.add_structure(defs, rack, at)
		pc.pos = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at)
		for st in pc.inventory.duplicate():
			if String(st.item) == "raw_fish":
				w.ledger_change("raw_fish", -int(st.qty))
				pc.inventory.erase(st)
		_give(w, pc, "raw_fish", 1)
		var why: String = Work.check(w, defs, pc, "dry_fish").why
		if why.contains("Needs") and why.contains("raw fish"):
			return "one fish to dry: %s" % why
	return _problems(w)


# --- 8: Put away -----------------------------------------------------------------------------------

## What belongs in a store out of reach is said with its place and where in it it stands; what no
## store has room for is said plainly.
func put_away_says_where() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var home := Places.home_area(w, pc)
	var stores := Places.stores(w, defs, home)
	if stores.is_empty():
		return "no stores at home"
	var s: Dictionary = stores[0]
	var where: String = Buildings._kept_where(w, defs, s)
	var nm: String = Places.label(w, Places.home_id(w, pc))
	if not where.begins_with(nm + "'s "):
		return "kept where: %s" % where
	var words: String = Buildings.far_words(w, defs, pc, {int(s.id): ["poles"]})
	if not words.contains(nm + "'s ") or not words.contains("tiles"):
		return "far words: %s" % words
	if Buildings.no_room_words(w, defs, pc) != "" and Buildings.put_away_plan(w, defs, pc).all(func(p): return p.belongs != null):
		return "no room said when there is"
	print("  %s" % words)
	return ""


# --- 9: who heads it -------------------------------------------------------------------------------

func who_heads_it() -> String:
	var w := _world()
	var n := 0
	for p in w.place_ids:
		var pid := String(p)
		if Places.members(w, pid).filter(func(m): return m.alive).is_empty():
			continue
		var h = Places.head_of(w, defs, pid)
		if h == null:
			continue
		n += 1
		if Places.home_id(w, h) != pid:
			return "%s's head %s lives elsewhere" % [pid, h.name]
		var words: String = Places.head_words(w, defs, pid)
		if not words.contains(h.name if h.id != w.pc else "You head") or not words.contains(NewsText.place(w, pid).trim_prefix("the ").trim_prefix("The ")):
			return "%s: %s" % [pid, words]
	if n == 0:
		return "no place has a head"
	return ""


# --- the designer's save --------------------------------------------------------------------------------

## pull-1: Yara lives in Lindenthorpe (head Petronel, 4751); its watchtower's word of the
## enforcers from Hearthfold (east gate) says north-east; the south road's far places are said by the
## south gate, west of Lindenthorpe; Brida (homemap 0,1, home Lindenthorpe) is not sent to another
## map; Hodge (4745) lies by Lindenthorpe under a grave marker plan at empty Foxham: the day gives it
## up, and the player can bury him where he lies; poles belong in Lindenthorpe's workshop.
func the_playtest_save() -> String:
	var w = _pull(PULL)
	if w == null:
		print("  (no %s: skipped)" % PULL)
		return ""
	var pc = w.pc_entity()
	if Places.home_id(w, pc) != "lindenthorpe":
		return "the pull isn't the one expected"
	var h = Places.head_of(w, defs, "lindenthorpe")
	if h == null or int(h.id) != 4751 or Places.head_words(w, defs, "lindenthorpe") != "Petronel heads Lindenthorpe.":
		return "head: %s" % Places.head_words(w, defs, "lindenthorpe")
	# 1: the enforcers' word
	var s: Dictionary = Story.state(w, "lindenthorpe")
	var due: Array = s.get("next", []).filter(func(it): return String(it.do) == "enforcers")
	if due.is_empty():
		return "no enforcers due"
	var from: Vector2i = Story._coming_from(w, defs, "lindenthorpe", due[0])
	var word := {"k": "sighted", "p": "lindenthorpe", "t": w.time, "s": "enforcers", "a": 1, "x": from.x, "y": from.y}
	var said: String = NewsText.words(w, defs, word, pc)
	if said != "From the watchtower: armed men coming from the north-east, a day out.":
		return "sighted: %s" % said
	print("  %s" % said)
	# 3: the south road from Lindenthorpe
	var fb: String = NewsText.words(w, defs, {"k": "far_band", "p": "far:4", "nm": "Bramton", "s": "south", "n": 3, "t": w.time}, pc)
	if not fb.contains("by the south road, west of ") or fb.contains("of home"):   # (1.6: home by its name)
		return "far_band: %s" % fb
	print("  %s" % fb)
	# 4: Brida is home here
	var brida = w.entities.get(1129)
	if brida == null or Atlas.away_home(w, brida) != "" or Atlas.band_from_away(w).has(brida):
		return "Brida is still sent to another map"
	# 5: Hodge
	var hodge = w.entities.get(4745)
	if hodge == null or not Graves.lying(hodge) or Graves.plan_for(w, 4745) == null:
		return "Hodge isn't lying under a plan"
	pc.pos = Places.free_beside(w, Rect2i(hodge.pos, Vector2i.ONE), hodge.pos)
	if Graves.plain_refusal(w, defs, pc) != "":
		return "the player can't bury Hodge: %s" % Graves.plain_refusal(w, defs, pc)
	var t0: int = w.time
	Graves.day(w, defs)
	if Graves.plan_for(w, 4745) != null:
		return "Foxham's plan for Hodge stands"
	if _events(w, "plan_cancelled", t0).is_empty():
		return "no plan_cancelled"
	if Graves.bury_plain(w, defs, pc, 4745) != 4745 or Graves.lying(hodge):
		return "Hodge not buried"
	# 8: the poles
	pc.pos = Vector2i(667, 539)
	_give(w, pc, "poles", 2)
	var far := {}
	for p in Buildings.put_away_plan(w, defs, pc):
		if p.to == null and p.belongs != null and String(p.item) == "poles":
			far[int(p.belongs.id)] = ["poles"]
	if not far.is_empty():
		var fw: String = Buildings.far_words(w, defs, pc, far)
		if not fw.contains("Lindenthorpe's "):
			return "far words: %s" % fw
		print("  %s" % fw)
	return ""


# --- 10: Strike Out asks only of a real start ----------------------------------------------------------

## pull-2: the player slept by a lone campfire at (404, 449) with 105 coin in a full pack
## and was asked to found a village (draw 10 of 8, 5 of it the pack). The pack is no village's, and a
## fire is no start: no roof of the ground slept under, no store with food. Not asked.
func strike_out_not_from_a_fire() -> String:
	var w = _pull(PULL_FIRE)
	if w == null:
		print("  (no %s: skipped)" % PULL_FIRE)
		return ""
	var pc = w.pc_entity()
	var r: Dictionary = Strikeout.reckon(w, defs, pc)
	var why: String = Strikeout.refusal(w, defs, pc, r)
	print("  spot %s: %s = %d; %s" % [r.at, r.parts.map(func(x): return snappedf(float(x), 0.1)), int(r.draw), why])
	if why == "":
		return "the fire still qualifies: draw %d" % int(r.draw)
	if float(r.parts[2]) > 1.0:
		return "the wealth still counts the pack: %.2f" % float(r.parts[2])
	var st: Dictionary = Strikeout.state(pc)
	st.erase("a")
	st.erase("r")
	st["up"] = 0
	Strikeout.woke(w, defs, pc)
	if Strikeout.asking(pc):
		return "asked as they wake"
	return ""


func _pull(name: String):
	if _pulled.has(name):
		return _pulled[name]
	_pulled[name] = null
	var dirs := []
	if pulls != "":
		dirs.append(pulls.path_join(name))
	var here := ProjectSettings.globalize_path("res://").path_join("..")
	for up in ["", "..", "../..", "../../..", "../../../.."]:
		dirs.append(here.path_join(up).path_join("build/logs/phone").path_join(name))
	for d in dirs:
		if FileAccess.file_exists(String(d).path_join("world.json")):
			# (a copy in user://, so nothing is ever written beside the designer's files)
			var to := "user://play0833/" + name
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(to).path_join("maps"))
			for f in ["world.json", "atlas.json"]:
				if FileAccess.file_exists(String(d).path_join(f)):
					DirAccess.copy_absolute(String(d).path_join(f), ProjectSettings.globalize_path(to).path_join(f))
			var md := DirAccess.open(String(d).path_join("maps"))
			if md != null:
				for f in md.get_files():
					DirAccess.copy_absolute(String(d).path_join("maps").path_join(f), ProjectSettings.globalize_path(to).path_join("maps").path_join(f))
			var r: Dictionary = Store.new(to).load_world(defs)
			if r.world == null:
				push_error("can't load %s: %s" % [name, r.fatal])
				return null
			r.world._defs = defs
			_pulled[name] = r.world
			return r.world
	return null
