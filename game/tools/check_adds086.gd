extends SceneTree
## 0.86: the smaller items of the designer's notes of 2026-12-12.
##  - grubbing spills (`Work.clears_anyway`): clearing ground starts on a full pack and what won't fit
##    lies on a pile where they stand;
##  - the minimap over the toasts (view/main.gd: the minimap's layer above the HUD's);
##  - the hunting chore (`systems/hunt_chore.gd`): game loose in a village is hunted by a villager with
##    a weapon, shown on the chore board;
##  - traders at the marketplace (`Buildings.market_spot`): far traders and village rounds stand and deal
##    by a village's marketplace;
##  - shrines and the gods (`Gods.shrine_wronged`): taking down a shrine displeases its god, burning
##    one angers it (its answer turned against the fire-raiser); its followers who know think less of
##    the doer; a villager who does it is dealt with the same.
## tests/test_adds086.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_adds086.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Work := preload("res://sim/systems/work.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const HuntChore := preload("res://sim/systems/hunt_chore.gd")
const AI := preload("res://sim/systems/ai.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Entity := preload("res://sim/state/entity.gd")
const Far := preload("res://sim/systems/far.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Social := preload("res://sim/systems/social.gd")
const Burning := preload("res://sim/systems/burning.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")
const UTC := "2026-12-12T00:00:00Z"

var defs: Defs
const NAMES := ["grubbing_a_full_pack_spills", "the_open_map_is_over_the_toasts",
		"game_at_home_is_a_chore_and_hunted", "away_the_hour_hunts_it", "nothing_near_you_dies_by_the_hour", "nobody_stands_by_game_that_is_gone", "no_weapon_no_hunt",
		"traders_stand_by_the_market_stall", "a_shrine_taken_down_displeases_its_god",
		"a_villager_taking_one_down_too", "a_shrine_burned_angers_its_god",
		"the_fire_in_the_building_goes_out", "music_plays_on_through_a_fight", "a_goat_hide_is_tanned",
		"dreams_are_rarer_and_vary", "a_plan_lesson_says_what_it_takes",
		"one_villager_a_plan_a_few_a_day", "tired_work_slides_toward_plain",
		"the_year_card_scrolls_by_touch", "every_spell_has_a_look_of_its_own",
		"offering_to_teach_or_improve_a_skill"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in NAMES:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------------

func _world(people := true, season := "summer") -> World:
	var w := World.new()
	w.found(defs, 7, UTC, people)
	w._defs = defs
	w.checks = true
	var start: int = int(defs.config.calendar.seasons.find(season)) * int(defs.config.calendar.season_days)
	w.time = (start + 2) * Clock.DAY + 9 * Clock.HOUR
	w.weather = {"day": int(w.time / Clock.DAY), "offset": 0.0}
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _events(w: World, kind: String, since: int) -> Array:
	return w.events.filter(func(ev): return int(ev.t) >= since and ev.kind == kind)


## A walkable forest tile with forest all round it, near `from`.
func _in_woods(w: World, from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(maxi(1, from.y - 60), mini(w.map.height - 1, from.y + 60)):
		for x in range(maxi(1, from.x - 60), mini(w.map.width - 1, from.x + 60)):
			var p := Vector2i(x, y)
			if w.map.terrain_at(p) != "forest" or w.structure_at(p) != null:
				continue
			var all := true
			for off in Work.AROUND:
				if w.map.terrain_at(p + off) != "forest":
					all = false
			var d: int = absi(x - from.x) + absi(y - from.y)
			if all and d < best_d:
				best = p
				best_d = d
	return best


# --- 3. grubbing stumps on a full pack ------------------------------------------------------------

## Grub out stumps with a pack too full for what the roots give: it starts, the stumps come out, and
## the firewood that won't fit lies on a pile at their feet. Felling starts too (0.91.1: wood is stacked where it is cut).
func grubbing_a_full_pack_spills() -> String:
	var w := _world(false)
	var pc = w.pc_entity()
	var at := _in_woods(w, pc.pos)
	if at.x < 0:
		return "no woods near the start"
	pc.pos = at
	var stump := at + Vector2i(1, 0)
	if not w.depleted.has("fell_timber"):
		w.depleted["fell_timber"] = {}
	w.depleted["fell_timber"][stump] = w.time + 30 * Clock.DAY   # (a tree felled there: its stump)
	_give(w, pc, "axe", 1)
	var kg: float = float(defs.get_def("items", "stone").get("weight", 1.0))
	_give(w, pc, "stone", int(floor((Inventory.carry_limit(defs, pc) - 0.5 - Inventory.weight(defs, pc.inventory)) / kg)))
	var fell := Commands.apply(w, defs, {"type": "work", "process": "fell_timber", "repeat": false})
	if fell != "":   # 0.91.1: felling stacks what won't fit where it is cut, as grubbing does
		return "felling on a full pack starts, piling what won't fit: %s" % fell
	Commands.apply(w, defs, {"type": "stop"})
	var since: int = w.time
	var err := Commands.apply(w, defs, {"type": "work", "process": "grub_stumps", "repeat": false})
	if err != "":
		return "grubbing starts on a full pack: %s" % err
	for h in 6:
		_feed(pc)
		Sim.run(w, defs, Clock.HOUR)
		if pc.action == null:
			break
	var piled := 0
	for s in w.structures:
		if Commands.is_loose(defs, s) and absi(int(s.pos[0]) - pc.pos.x) <= 1 and absi(int(s.pos[1]) - pc.pos.y) <= 1:
			piled += Inventory.count(s.storage, "firewood")
	print("  grubbed: %s; firewood piled %d; pack %.1f of %.1f kg" % [w.map.terrain_at(stump), piled, Inventory.weight(defs, pc.inventory), Inventory.carry_limit(defs, pc)])
	if w.map.terrain_at(stump) == "forest":
		return "the stump is grubbed out (the ground is %s)" % w.map.terrain_at(stump)
	if piled <= 0:
		return "the roots' firewood lies on a pile where they stand"
	if _events(w, "spilled", since).size() != 1:
		return "told once: %d" % _events(w, "spilled", since).size()
	if Inventory.weight(defs, pc.inventory) > Inventory.carry_limit(defs, pc) + 1e-6:
		return "the pack is never over its limit"
	return _problems(w)



# --- 1. the minimap over the toasts ----------------------------------------------------------------

## The HUD and the minimap share one layer, the minimap added after; the toasts float over sheets
## (z_index) except while the minimap shows, when they drop back under it. View only, so read
## from the HUD itself and main.gd's wiring.
func the_open_map_is_over_the_toasts() -> String:
	var Hud = load("res://view/hud.gd")
	var hud = Hud.new()
	root.add_child(hud)
	hud.build(Vector2.ZERO)
	var panel = hud._toast_panel
	var was: int = panel.z_index
	hud.toasts_under_map(true)
	var under: int = panel.z_index
	hud.toasts_under_map(false)
	var back: int = panel.z_index
	hud.queue_free()
	print("  toast z: %d, under the map %d, after %d" % [was, under, back])
	if was <= 0 or under != 0 or back != was:
		return "the toasts float over the sheets, under the open map, and back again (%d, %d, %d)" % [was, under, back]
	var src := FileAccess.get_file_as_string("res://view/main.gd")
	var i_hud := src.find("ui.add_child(hud)")
	var i_map := src.find("ui.add_child(minimap)")
	if i_hud < 0 or i_map < 0 or i_map < i_hud:
		return "the minimap is added to the HUD's layer after the HUD"
	if not src.contains("minimap.visibility_changed.connect(func(): hud.toasts_under_map(minimap.visible))"):
		return "showing or hiding the minimap moves the toasts"
	return ""


# --- 2. the hunting chore --------------------------------------------------------------------------

## A walkable tile in `area`, free of structures, nearest its middle.
func _open_in(w: World, area: Rect2i) -> Vector2i:
	var mid := area.get_center()
	for r in range(0, 20):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var q := mid + Vector2i(dx, dy)
				if area.has_point(q) and w.map.walkable(q) and w.structure_at(q) == null:
					return q
	return Vector2i(-1, -1)


## The homestead's household (not the player), each fed, and a rabbit asleep in the yard.
func _game_at_home(w: World) -> Dictionary:
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var area := Places.area(w, home)
	var folk := Priorities.members(w, home).filter(func(o): return o.id != w.pc)
	var at := _open_in(w, area)
	var rabbit = Animals.spawn_at(w, defs, "rabbit", at)
	rabbit.ai["asleep"] = w.time
	for o in folk:
		_feed(o)
		o.ai.erase("goal")
	Priorities._cache.clear()
	return {"home": home, "area": area, "folk": folk, "rabbit": rabbit}


## A rabbit asleep in the homestead's yard is on the chore board ("A rabbit loose at home, to hunt"),
## a housemate with a weapon goes after it (one of them) and engages it the way the player would.
func game_at_home_is_a_chore_and_hunted() -> String:
	var w := _world(true)
	var g := _game_at_home(w)
	if g.folk.is_empty():
		return "the homestead has housemates"
	var hunter = g.folk[0]
	_give(w, hunter, "sling", 1)
	var pri: Dictionary = Priorities.of(w, defs, hunter)
	if not pri.has("game") or int(pri.game.target) != int(g.rabbit.id):
		return "the household wants the rabbit hunted: %s" % [pri.get("game", {})]
	var line := ""
	for c in ChoreList.wants(w, defs, g.home):
		if c.id == "want:game":
			line = c.text
	print("  chore: %s" % line)
	if line != "A rabbit loose at home, to hunt":
		return "the chore board names it: '%s'" % line
	var since: int = w.time
	var hunters := {}
	var engaged := false
	for i in 24:
		for o in g.folk:
			_feed(o)
			if String(o.ai.get("goal", "")) == "hunt_game":
				hunters[o.id] = true
		Sim.run(w, defs, 10 * Clock.MINUTE)
		for ev in _events(w, "engaged", since):
			if int(ev.data.get("target", -1)) == int(g.rabbit.id) and g.folk.any(func(o): return int(ev.who[0]) == o.id):
				engaged = true
		if engaged and not g.rabbit.alive:
			break
	print("  hunters %s; engaged %s; the rabbit %s; hunted %d" % [hunters.keys(), engaged, "dead" if not g.rabbit.alive else "alive", _events(w, "hunted", since).size()])
	if hunters.is_empty():
		return "someone of the household goes after it"
	if hunters.size() > 1 and not engaged:
		return "one hunter at a time: %s" % [hunters.keys()]
	if not engaged:
		return "the hunter goes for it as the player would (engaged)"
	Priorities._cache.clear()
	if not g.rabbit.alive and Priorities.of(w, defs, hunter).has("game"):
		return "the want goes with the rabbit"
	return _problems(w)


## Away, the hunter's hour takes it (Tiers.step_do's arm: the drops into their pack, a `hunted`).
func away_the_hour_hunts_it() -> String:
	var w := _world(true)
	var g := _game_at_home(w)
	if g.folk.is_empty():
		return "the homestead has housemates"
	var hunter = g.folk[0]
	_give(w, hunter, "sling", 1)
	var since: int = w.time
	var meat: int = Inventory.count(hunter.inventory, "raw_meat")
	g.rabbit.tier = 2   # (1.5: away from the player, all of it)
	Tiers.step_do(w, defs, hunter, {"name": "hunt_game", "target": int(g.rabbit.id), "score": HuntChore.SCORE})
	print("  rabbit %s; meat %d -> %d" % ["dead" if not g.rabbit.alive else "alive", meat, Inventory.count(hunter.inventory, "raw_meat")])
	if g.rabbit.alive:
		return "the hour's hunt kills it"
	if _events(w, "hunted", since).size() != 1 or Inventory.count(hunter.inventory, "raw_meat") <= meat:
		return "its meat into the hunter's pack, and a hunted event"
	return _problems(w)


## 1.5 (the designer: "rabbit dropped dead next to me for no reason, no notifications"): one living by the
## hour, across the village, neither kills nor sets out for a rabbit about the player; one there does.
func nothing_near_you_dies_by_the_hour() -> String:
	var w := _world(true)
	var g := _game_at_home(w)
	var hunter = g.folk[0]
	_give(w, hunter, "sling", 1)
	hunter.tier = 2
	Tiers.step_do(w, defs, hunter, {"name": "hunt_game", "target": int(g.rabbit.id), "score": HuntChore.SCORE})
	if not g.rabbit.alive:
		return "it dropped dead beside the player"
	if HuntChore.within_reach(w, hunter, int(g.rabbit.id)):
		return "nor is it theirs to go for"
	hunter.tier = 1
	return "" if HuntChore.within_reach(w, hunter, int(g.rabbit.id)) else "one who is there goes for it"


## 1.6.2 (nobody_stuck_at_the_pen): the want stands for an hour, and by then the rabbit may be dead, or off and
## away: nobody sets out for it, or stands where it was.
func nobody_stands_by_game_that_is_gone() -> String:
	for gone in ["dead", "away"]:
		var w := _world(true)
		var g := _game_at_home(w)
		var hunter = g.folk[0]
		_give(w, hunter, "sling", 1)
		if not Priorities.of(w, defs, hunter).has("game") or not HuntChore.still(w, defs, hunter, g.area, int(g.rabbit.id)):
			return "a rabbit in the yard is there to be hunted"
		if gone == "dead":
			g.rabbit.alive = false
		else:
			g.rabbit.pos = g.area.end + Vector2i(40, 40)
		if not Priorities.of(w, defs, hunter).has("game"):
			return "the hour's want stands yet"
		var best: Dictionary = AI.choose(w, defs, hunter)
		if String(best.name) == "hunt_game":
			return "%s, and %s goes after it" % [gone, hunter.name]
	return ""


## Nobody unarmed goes (the board says why), and game off the home's ground is nobody's chore.
func no_weapon_no_hunt() -> String:
	var w := _world(true)
	var g := _game_at_home(w)
	if g.folk.is_empty():
		return "the homestead has housemates"
	for o in g.folk:
		for st in o.inventory.duplicate():
			if _is_weapon(st):
				w.ledger_change(String(st.item), -int(st.qty))
				o.inventory.erase(st)
	var why: String = ChoreList._can_want(w, defs, g.folk[0], "game")
	print("  unarmed: %s" % why)
	if not why.contains("no weapon"):
		return "an unarmed housemate can't be asked: '%s'" % why
	var t := AI.choose(w, defs, g.folk[0])
	if String(t.get("name", "")) == "hunt_game":
		return "nobody unarmed goes hunting"
	g.rabbit.pos = Vector2i(g.area.end.x + Places.OUTSKIRTS + 6, g.area.get_center().y)
	Priorities._cache.clear()
	if HuntChore.want(w, defs, g.area).has("target"):
		return "game off the home's ground is nobody's chore"
	return _problems(w)


func _is_weapon(st: Dictionary) -> bool:
	return defs.get_def("items", String(st.item)).has("weapon") or String(st.item) == "sling"



# --- 5. traders at the marketplace -----------------------------------------------------------------

## A market stall put up in `pid`'s area on open ground, or {}.
func _stall_in(w: World, pid: String) -> Dictionary:
	var area := Places.area(w, pid)
	for y in range(area.position.y + 1, area.end.y - 1):
		for x in range(area.position.x + 1, area.end.x - 2):
			var a := Vector2i(x, y)
			var b := Vector2i(x + 1, y)
			if w.map.walkable(a) and w.map.walkable(b) and w.structure_at(a) == null and w.structure_at(b) == null \
					and Places.free_beside(w, Rect2i(a, Vector2i(2, 1)), a).x >= 0:
				return w.add_structure(defs, "market_stall", a)
	return {}


## With no stall a far trader heads for the fullest store and a round for it too; with one, both go to
## the stall, and the far trader's stay is passed about it (its ground, not the whole village).
func traders_stand_by_the_market_stall() -> String:
	var w := _world(true)
	var pid := "brackenford"
	if not w.place_ids.has(pid):
		return "Brackenford stands"
	var area := Places.area(w, pid)
	var from := Vector2i(area.end.x + 30, area.get_center().y)
	var before := Rounds._deal_spot(w, defs, pid, from)
	var s = Buildings.market(w, defs, pid)
	if s == null and before != Rounds._store_spot(w, defs, pid, from):
		return "with no stall a round deals at the store"
	if s == null:
		s = _stall_in(w, pid)
	if s.is_empty():
		return "room for a stall in Brackenford"
	var rect := Rect2i(int(s.pos[0]), int(s.pos[1]), 2, 1)
	var near := func(p: Vector2i) -> bool: return p.x >= 0 and rect.grow(1).has_point(p)
	var r_spot := Rounds._deal_spot(w, defs, pid, from)
	var e := Entity.new()
	e.id = w.new_id()
	e.kind = "person"
	e.name = "Trader"
	e.pos = from
	e.ai["trader"] = {"stops": [pid], "at": -1, "gate": "east", "home": "Far", "from": -1, "stage": "going", "kit": {}}
	Far._move_on(w, defs, e)
	var f_spot := Vector2i(int(e.ai.trader.spot[0]), int(e.ai.trader.spot[1]))
	e.pos = f_spot
	Far._reach(w, defs, e)
	var v: Array = e.ai.get("visit", [])
	print("  stall at %s; round to %s (was %s); far trader to %s, stays about %s" % [rect.position, r_spot, before, f_spot, v])
	if not near.call(r_spot):
		return "a round deals beside the stall: %s" % r_spot
	if not near.call(f_spot):
		return "a far trader goes to the stall: %s" % f_spot
	if v.size() != 4 or not Rect2i(int(v[0]), int(v[1]), int(v[2]), int(v[3])).encloses(rect) or int(v[2]) * int(v[3]) >= area.size.x * area.size.y:
		return "the stay is passed about the stall: %s" % [v]
	if String(e.ai.trader.stage) != "staying":
		return "they stay (%s)" % e.ai.trader.stage
	return _problems(w)



# --- 4. shrines and the gods ------------------------------------------------------------------------

## The homestead with a stick shrine to the Sower beside the player, the player and a housemate
## following the Sower (favour 60), another housemate following the Green.
func _shrine_world() -> Dictionary:
	var w := _world(true)
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var folk := Priorities.members(w, home).filter(func(o): return o.id != w.pc)
	var at := Vector2i(-1, -1)
	for off in Work.AROUND:
		var q: Vector2i = pc.pos + off
		if w.map.walkable(q) and w.structure_at(q) == null and q != pc.pos:
			at = q
			break
	var s := w.add_structure(defs, "god_sticks", at)
	s["god"] = "sower"
	var day := Clock.day(w.time)
	pc.ai[Gods.KEY] = {"g": "sower", "f": 60, "d": day}
	if folk.size() > 0:
		folk[0].ai[Gods.KEY] = {"g": "sower", "f": 60, "d": day}
	if folk.size() > 1:
		folk[1].ai[Gods.KEY] = {"g": "green", "f": 60, "d": day}
	return {"w": w, "s": s, "folk": folk, "home": home}


## The player takes down a shrine to their own god: favour 30 less, a weight on their mood, and the
## Sower's follower at home thinks the less of them; the Green's follower doesn't mind.
func a_shrine_taken_down_displeases_its_god() -> String:
	var g := _shrine_world()
	var w: World = g.w
	var pc = w.pc_entity()
	if g.folk.size() < 2:
		return "the homestead has two housemates"
	var a: float = Social.opinion(w, g.folk[0].id, pc.id)
	var b: float = Social.opinion(w, g.folk[1].id, pc.id)
	var since: int = w.time
	var err := Commands.apply(w, defs, {"type": "dismantle", "structure": int(g.s.id)})
	if err != "":
		return "the player can take down their own village's shrine: %s" % err
	var ev := _events(w, "shrine_wronged", since)
	print("  favour %d; the Sower's follower %.1f -> %.1f; the Green's %.1f -> %.1f; %s" % [Gods.favour(pc), a, Social.opinion(w, g.folk[0].id, pc.id), b, Social.opinion(w, g.folk[1].id, pc.id), ev])
	if Gods.favour(pc) != 60 - int(Gods.WRONG_FAVOUR.dismantle):
		return "favour falls by %d: %d" % [int(Gods.WRONG_FAVOUR.dismantle), Gods.favour(pc)]
	if Social.opinion(w, g.folk[0].id, pc.id) > a - Gods.WRONG_REGARD.dismantle + 0.01:
		return "the Sower's follower thinks the less of them"
	if absf(Social.opinion(w, g.folk[1].id, pc.id) - b) > 0.01:
		return "the Green's follower doesn't mind"
	if ev.size() != 1 or int(ev[0].data.n) != 1 or ev[0].data.has("k"):
		return "one shrine_wronged, one who knew, no anger: %s" % [ev]
	if pc.ai.get(Gods.BLESS, {}).has("angry"):
		return "taking it down doesn't anger the god"
	return _problems(w)


## Parity: a housemate who takes it down is dealt with the same (favour, the player's regard of them
## untouched: the player follows the Sower too, so the player counts among those who knew).
func a_villager_taking_one_down_too() -> String:
	var g := _shrine_world()
	var w: World = g.w
	var pc = w.pc_entity()
	if g.folk.is_empty():
		return "the homestead has a housemate"
	var mate = g.folk[0]
	mate.pos = pc.pos
	var a: float = Social.opinion(w, pc.id, mate.id)
	var err: String = Dismantle.dismantle(w, defs, mate, g.s)
	if err != "":
		return "a housemate can take it down: %s" % err
	print("  their favour %d; the player's regard %.1f -> %.1f" % [Gods.favour(mate), a, Social.opinion(w, pc.id, mate.id)])
	if Gods.favour(mate) != 60 - int(Gods.WRONG_FAVOUR.dismantle):
		return "their favour falls too"
	if Social.opinion(w, pc.id, mate.id) > a - Gods.WRONG_REGARD.dismantle + 0.01:
		return "the player, of the same god, thinks the less of them"
	return _problems(w)


## Burned down: more favour lost, more regard, and the Sower's answer turned against the fire-raiser
## (its yield in farming, cooking and herding x ANGER_MULT for a few days), shown and toasted.
func a_shrine_burned_angers_its_god() -> String:
	var g := _shrine_world()
	var w: World = g.w
	var pc = w.pc_entity()
	if g.folk.is_empty():
		return "the homestead has a housemate"
	var a: float = Social.opinion(w, g.folk[0].id, pc.id)
	var since: int = w.time
	g.s["fire"] = {"h": 1.0, "b": 1.0, "by": int(pc.id), "t": w.time, "c": 1}
	w.index_structures(defs)
	Burning._burned_down(w, defs, g.s)
	var ev := _events(w, "shrine_wronged", since)
	var bl: Dictionary = pc.ai.get(Gods.BLESS, {})
	print("  favour %d; regard %.1f -> %.1f; blessed %s; %s" % [Gods.favour(pc), a, Social.opinion(w, g.folk[0].id, pc.id), bl, ev])
	if Gods.favour(pc) != maxi(0, 60 - int(Gods.WRONG_FAVOUR.burn)):
		return "favour falls by %d" % int(Gods.WRONG_FAVOUR.burn)
	if Social.opinion(w, g.folk[0].id, pc.id) > a - Gods.WRONG_REGARD.burn + 0.01:
		return "the follower thinks far less of them"
	if not bl.has("angry") or absf(Gods.blessed_mult(pc, "yield", "farming") - Gods.ANGER_MULT) > 0.001:
		return "the Sower's yield turned against them: %s" % [bl]
	if ev.size() != 1 or String(ev[0].data.get("k", "")) != "yield":
		return "one shrine_wronged, angered: %s" % [ev]
	var line := _told(w, ev[0])
	print("  " + line)
	if not line.contains("burned down") or not line.contains("angry"):
		return "the words say so: %s" % line
	Gods.turn(w, defs, pc, "green")
	if not pc.ai.get(Gods.BLESS, {}).has("angry"):
		return "turning to another god doesn't shake it off"
	return _problems(w)


func _told(w: World, ev: Dictionary) -> String:
	return load("res://view/event_text.gd").told(ev, w, defs)



# --- 10. the fire in the building ------------------------------------------------------------------

## A building with a fire in it: "The fire in the infirmary has gone out"; a campfire (or a torch on
## its stake) is the fire: "The campfire has gone out". The toast, the event's words and Work's stop.
func the_fire_in_the_building_goes_out() -> String:
	var Fire = load("res://sim/systems/fire.gd")
	var inside := ["infirmary", "hut", "forge", "stone_house", "lean_to"]
	var itself := ["campfire", "standing_torch"]
	for t in inside + itself:
		if not defs.has("structures", t):
			continue
		var label := String(defs.get_def("structures", t).label).to_lower()
		var want: String = ("The fire in the " + label) if t in inside else ("The " + label)
		var got: String = Fire.out_words(defs, t, true)
		print("  %s has gone out." % got)
		if got != want:
			return "%s: '%s', not '%s'" % [t, got, want]
	var w := _world(false)
	var line: String = _told(w, {"kind": "fire_out", "t": w.time, "who": [], "data": {"type": "infirmary"}})
	if line != "The fire in the infirmary went out.":
		return "the event's words: '%s'" % line
	var src := FileAccess.get_file_as_string("res://view/main.gd")
	if not src.contains("hud.toast(\"%s has gone out.\" % Fire.out_words(defs, String(ev.data.type), true)"):
		return "the toast uses the same words"
	return ""


# --- 14. the music plays on ------------------------------------------------------------------------

## A fight neither stops nor switches the music: the screen never asks for the danger mood.
func music_plays_on_through_a_fight() -> String:
	var src := FileAccess.get_file_as_string("res://view/main.gd")
	if src.contains("Sound.mood(\"danger\")"):
		return "the screen still switches to the danger music in a fight"
	if not src.contains("Sound.mood(\"day\" if daylight > 0.3 else \"night\")"):
		return "the music follows the time of day"
	return ""



# --- 16. tan a hide ---------------------------------------------------------------------------------

## "Tan a hide": a hide into leather on the drying rack; a village with a
## rack and a hide in store, short of leather, keeps it up (Priorities' home_craft).
func a_goat_hide_is_tanned() -> String:
	if not defs.has("processes", "tan_hide"):
		return "the process stands"
	var d: Dictionary = defs.get_def("processes", "tan_hide")
	if String(d.requires.get("station", "")) != "drying" or String(d.inputs[0].item) != "hide" or String(d.outputs[0].item) != "leather":
		return "a hide into leather at the drying rack"
	var HC = load("res://sim/systems/home_crafts.gd")
	if not HC.crafts(defs).any(func(c): return String(c[0]) == "tan_hide"):
		return "villagers keep it up"
	var w := _world(true)
	var pid := "brackenford"
	var home := Places.area(w, pid)
	var folk := Priorities.members(w, pid).filter(func(o): return o.id != w.pc)
	for st in Places.stores(w, defs, home):
		for item in ["leather", "hide", "rabbit_pelt"]:
			var n := Inventory.count(st.storage, item)
			if n > 0:
				Inventory.take(st.storage, item, n)
				w.ledger_change(item, -n)
	for o in folk:
		for item in ["leather", "hide"]:
			var n := Inventory.count(o.inventory, item)
			if n > 0:
				Inventory.take(o.inventory, item, n)
				w.ledger_change(item, -n)
	var store = Places.stores(w, defs, home)[0]
	Inventory.add(store.storage, "hide", 1)
	w.ledger_change("hide", 1)
	var want: Dictionary = HC.want(w, defs, home, folk, Places.stock(w, defs, home))
	print("  Brackenford's home craft with a hide in store: %s" % [want])
	if String(want.get("pid", "")) != "tan_hide":
		return "a hide in store and no leather: tan it (%s)" % [want]
	return _problems(w)



# --- 12. goal dreams --------------------------------------------------------------------------------

## Every goal with a dream has three or four of them; a merchant (aim trade_2, whose next step is
## trade_3: "a road of carts") dreams of it seldom, never twice within DREAM_SAME_DAYS, in more than
## one form; an old save's single-text dream still reads.
func dreams_are_rarer_and_vary() -> String:
	var Omens = load("res://sim/systems/omens.gd")
	var AimText = load("res://view/aim_text.gd")
	for gid in defs.ids("goals"):
		var dr = defs.get_def("goals", gid).get("dream", null)
		if dr == null:
			continue
		if not dr is Array or dr.size() < 3 or dr.size() > 4:
			return "%s: three or four dreams (%s)" % [gid, dr]
	var w := _world(false)
	var pc = w.pc_entity()
	pc.ai["aim"] = {"id": "trade_2", "skill": "", "since": w.time}
	var n0 := w.events.size()
	var nights := 120
	for i in nights:
		w.time += Clock.DAY
		Omens.dream(w, defs, pc, 8 * Clock.HOUR)
	var carts := []
	var all := 0
	var said := {}
	for ev in w.events.slice(n0):
		if String(ev.kind) != "dream":
			continue
		all += 1
		if String(ev.data.get("goal", "")) == "trade_3":
			carts.append(Clock.day(int(ev.t)))
			said[AimText.dream(w, defs, ev)] = true
	print("  %d dreams in %d nights, %d of trade_3's (days %s): %s" % [all, nights, carts.size(), carts, said.keys()])
	if all > nights / Omens.DREAM_EVERY:
		return "fewer dreams overall: %d" % all
	if carts.size() > nights / Omens.DREAM_SAME_DAYS + 1:
		return "the carts dreamt %d times" % carts.size()
	for i in range(1, carts.size()):
		if int(carts[i]) - int(carts[i - 1]) < Omens.DREAM_SAME_DAYS:
			return "the same dream %d days apart" % (int(carts[i]) - int(carts[i - 1]))
	if String(Omens.dream_words(defs, "trade_3", 1)) == String(Omens.dream_words(defs, "trade_3", 0)):
		return "its variants differ"
	var old_ev := {"kind": "dream", "t": w.time, "who": [pc.id], "data": {"goal": "trade_3"}}
	if not String(AimText.dream(w, defs, old_ev)).begins_with("You dreamt of a road of carts"):
		return "an old dream (no variant) reads as the first: %s" % AimText.dream(w, defs, old_ev)
	return ""



# --- 11. teaching a building plan ------------------------------------------------------------------

## The player teaching a housemate how a pen is built: the row's hours, the timer's and the lesson's
## own are one figure (the lesson's hours, less what they have had of it); taught hour by hour it is
## learned just as the timer runs out.
func a_plan_lesson_says_what_it_takes() -> String:
	var Tutor = load("res://sim/systems/tutor.gd")
	var K = load("res://sim/systems/knowledge.gd")
	var w := _world(true)
	var pc = w.pc_entity()
	var folk := Priorities.members(w, Places.home_id(w, pc)).filter(func(o): return o.id != w.pc)
	if folk.is_empty():
		return "a housemate"
	var mate = folk[0]
	var key: String = "plan:" + K.STRUCTURE + "pen"
	var row_h: float = Tutor.lesson_hours(w, defs, mate, key)
	if absf(row_h - K.LESSON_HOURS) > 0.001:
		return "the row says the lesson's hours: %.2f, not %.2f" % [row_h, K.LESSON_HOURS]
	Tutor._begin(w, defs, pc, mate, key)
	var c: Dictionary = pc.action.c
	print("  row %.1f h; timer %s; lesson %.1f h" % [row_h, _told_minutes(int(c.left)), K.LESSON_HOURS])
	if int(c.left) != int(K.LESSON_HOURS * Clock.HOUR):
		return "the timer says %d s, not the lesson's %d" % [int(c.left), int(K.LESSON_HOURS * Clock.HOUR)]
	# taught all but the last hour: the hours left read one
	mate.learning["plan:pen"] = K.LESSON_HOURS - 1.0
	if absf(Tutor.lesson_hours(w, defs, mate, key) - 1.0) > 0.001:
		return "what they have had of it counts: %.2f" % Tutor.lesson_hours(w, defs, mate, key)
	var src := FileAccess.get_file_as_string("res://view/main.gd")
	if not src.contains("int(ceil(Tutor.lesson_hours(world, defs, who, key)))"):
		return "the Talk row's hourglass reads the same figure"
	return ""


func _told_minutes(s: int) -> String:
	return "%d h %02d" % [s / 3600, (s % 3600) / 60]



# --- 13. help with the player's plans ---------------------------------------------------------------

## The player's plans laid at home, materials in: a stone house's worth of work each.
func _player_plans(w: World, n: int) -> Array:
	var Building = load("res://sim/systems/building.gd")
	var home := Places.area(w, Places.home_id(w, w.pc_entity()))
	var out := []
	for y in range(home.position.y - 6, home.end.y + 6):
		for x in range(home.position.x - 6, home.end.x + 6):
			if out.size() >= n:
				break
			if Building.placement_problem(w, defs, "stone_house", Vector2i(x, y)) != "":
				continue
			Building.place(w, defs, "stone_house", Vector2i(x, y), w.pc)
			var pl: Dictionary = w.plans[-1]
			for inp in defs.get_def("structures", "stone_house").build.inputs:
				pl.delivered[inp.item] = int(inp.qty)
				w.ledger_change(inp.item, int(inp.qty))
			out.append(pl)
	return out


## Several willing villagers and the player's plans: the first to set out has the plan (nobody else
## comes for it), and after HELP_VISITS set out in a day no more come that day; the next day they may.
func one_villager_a_plan_a_few_a_day() -> String:
	var Offers = load("res://sim/systems/offers.gd")
	var w := _world(true)
	var pc = w.pc_entity()
	var plans := _player_plans(w, 3)
	if plans.size() < 3:
		return "room for three plans at home"
	var folk := []
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and o.id != w.pc and o.tier == 1:
			folk.append(o)
	if folk.size() < 4:
		return "four villagers about (%d)" % folk.size()
	var help_for := func(e, pl) -> bool: return Offers.help_free(w, e, pl)
	if not help_for.call(folk[0], plans[0]) or not help_for.call(folk[1], plans[0]):
		return "before anyone sets out, anyone may come"
	Offers.set_out(w, folk[0], {"what": "help", "plan": int(plans[0].id)})
	if help_for.call(folk[1], plans[0]):
		return "once one has set out for a plan, nobody else comes for it"
	if not help_for.call(folk[0], plans[0]):
		return "the one on their way still may"
	Offers.set_out(w, folk[1], {"what": "help", "plan": int(plans[1].id)})
	print("  visits today: %s" % [pc.ai.get("help_visits", {})])
	if help_for.call(folk[2], plans[2]):
		return "no more than %d a day" % Offers.HELP_VISITS
	w.time += Clock.DAY
	if not help_for.call(folk[2], plans[2]):
		return "the next day another may"
	if help_for.call(folk[3], plans[0]):
		return "a plan offered for stays one villager's"
	var src := FileAccess.get_file_as_string("res://sim/systems/ai.gd")
	if src.count("Offers.set_out(world, e, offer)") < 2:
		return "the villager's walk over and their offer both go through set_out"
	return _problems(w)



# --- 15. working tired ------------------------------------------------------------------------------

## A master crafter's 300 clubs at full capacity, worn out (exhausted, 0.7) and starving (0.5): good
## and fine grow rarer as capacity falls (fine faster), none at the worst; the warning is the designer's.
func tired_work_slides_toward_plain() -> String:
	var Quality = load("res://sim/systems/quality.gd")
	var Needs = load("res://sim/systems/needs.gd")
	var w := _world(false)
	var pc = w.pc_entity()
	pc.skills["crafting"] = 20.0
	for k in pc.needs.keys():
		pc.needs[k] = 100.0
	pc.injuries.clear()
	pc._stages = {}
	if not Quality.fit(defs, pc):
		return "fed, rested and whole, at full capacity (%.2f)" % Needs.capacity(defs, pc)
	var tally := func() -> Array:
		pc._stages = {}
		var n := [0, 0, 0]
		for i in 300:
			n[Quality.roll(w, defs, pc, "crafting")] += 1
		return n
	var full: Array = tally.call()
	# worn out: the rest stage whose capacity is 0.7
	var rest := 100.0
	while rest > 0.0:
		pc.needs["rest"] = rest
		pc._stages = {}
		if Needs.capacity(defs, pc) < 1.0:
			break
		rest -= 1.0
	var cap: float = Needs.capacity(defs, pc)
	if cap >= 1.0 or cap <= Quality.PLAIN_AT:
		return "worn out sits between plain and full (%.2f)" % cap
	var tired: Array = tally.call()
	pc.needs["rest"] = 100.0
	pc.needs["food"] = 0.0   # starving (Weak from hunger, 0.7, still works well now and then)
	pc._stages = {}
	print("  starving: capacity %.2f, x%.2f" % [Needs.capacity(defs, pc), Quality.state_mult(defs, pc)])
	var state: int = w.rng.state
	if Quality.roll(w, defs, pc, "crafting") != 0 or w.rng.state != state:
		return "starving: plain, and no draw"
	print("  full %s; worn out (%.2f) %s" % [full, cap, tired])
	if tired[1] + tired[2] == 0:
		return "worn out, good work still comes now and then: %s" % [tired]
	if tired[1] + tired[2] >= (full[1] + full[2]) * 0.75:
		return "worn out, it comes clearly less often: %s against %s" % [tired, full]
	if float(tired[2]) / maxf(1.0, full[2]) >= float(tired[1] + tired[2]) / maxf(1.0, full[1] + full[2]):
		return "fine work falls faster than good: %s against %s" % [tired, full]
	if not FileAccess.get_file_as_string("res://view/main.gd").contains('const TIRED_CRAFT := "Tired: crafted items likely plain"'):
		return "the rows' warning is the designer's words"
	return _problems(w)



# --- 8. the year card ---------------------------------------------------------------------------

## The year card lets a drag through to the sheet's list (MOUSE_FILTER_PASS), as the sheet's rows do,
## and the list scrolls from a drag past its dead zone.
func the_year_card_scrolls_by_touch() -> String:
	var card: Control = load("res://view/year_card.gd").new()
	card.setup(defs, Clock.DAY * 3)
	var f := card.mouse_filter
	card.free()
	if f != Control.MOUSE_FILTER_PASS:
		return "a drag on the year card passes on to the list (filter %d)" % f
	var src := FileAccess.get_file_as_string("res://view/sheet.gd")
	if not src.contains("scroll.scroll_deadzone = 12"):
		return "the sheet's list scrolls by touch past a dead zone"
	return ""



# --- 7. spells you can see --------------------------------------------------------------------------

## Every spell in the data has [trail, splash, afterglow] looks the map knows, keyed on its id (a spell
## not listed takes its kind's); every id the looks name is a spell (a rename would leave it behind).
func every_spell_has_a_look_of_its_own() -> String:
	var MapFx = load("res://view/map_fx.gd")
	var styles := ["embers", "shards", "dust", "sparks", "motes", "smoke", "flash"]
	for sp in defs.ids("spells"):
		var v: Array = MapFx.variant(defs, sp)
		if v.size() != 3:
			return "%s: three looks" % sp
		for st in v:
			if not st in styles:
				return "%s: a look the map draws (%s)" % [sp, st]
	for sp in MapFx.VARIANTS:
		if not defs.has("spells", sp):
			return "the looks name a spell the data has: %s" % sp
	var seen := {}
	for sp in ["firebolt", "frost_shard", "stone_fist", "thunderbolt", "mend", "calm", "ward"]:
		seen[str(MapFx.variant(defs, sp))] = true
	if seen.size() < 5:
		return "the spells' looks differ (%d kinds among seven)" % seen.size()
	return ""



# --- 19. offering to teach, or improve, a skill ----------------------------------------------------

## A gated skill not yet unlocked shows the hours had; a skill they have is offered to improve while the
## player is better at it (and not once they are as good); below level 20 the row stays, greyed, with
## why; an improving lesson raises their level.
func offering_to_teach_or_improve_a_skill() -> String:
	var Tutor = load("res://sim/systems/tutor.gd")
	var w := _world(true)
	var pc = w.pc_entity()
	var folk := Priorities.members(w, Places.home_id(w, pc)).filter(func(o): return o.id != w.pc)
	if folk.is_empty():
		return "a housemate"
	var mate = folk[0]
	var rows := func() -> Dictionary:
		var out := {}
		for o in Tutor.options(w, defs, pc, mate):
			out[String(o[0])] = o
		return out
	var magic: Dictionary = defs.get_def("skills", "magic")
	pc.skills["magic"] = 25.0
	mate.skills.erase("magic")
	mate.learning["magic"] = 10.6
	var r: Dictionary = rows.call()
	var want := "Teach %s the craft of magic (10 of %d hours)" % [mate.name, int(magic.teaching_hours_to_unlock)]   # 0.91: the row's words (0.92.1: magic's own, with their name)
	if not r.has("skill:magic") or String(r["skill:magic"][1]) != want:
		return "the magic row shows the hours had: '%s'" % [r.get("skill:magic", [])]
	if r.has(Tutor.IMPROVE + "magic"):
		return "magic not unlocked is taught, not improved"
	mate.skills["magic"] = 1.0
	r = rows.call()
	if r.has("skill:magic") or not r.has(Tutor.IMPROVE + "magic") or String(r[Tutor.IMPROVE + "magic"][1]) != "Deepen %s's craft of magic" % mate.name:   # (0.92.1: the skill's own words)
		return "magic unlocked is improved: %s" % [r.keys()]
	pc.skills["crafting"] = 25.0
	mate.skills["crafting"] = 5.0
	r = rows.call()
	var key: String = Tutor.IMPROVE + "crafting"
	if not r.has(key) or String(r[key][2]).begins_with("You need level"):
		return "crafting 25 against 5: improving offered (%s)" % [r.get(key, [])]
	mate.skills["crafting"] = 25.0
	if rows.call().has(key):
		return "not offered once they are as good"
	pc.skills["crafting"] = 19.7
	mate.skills["crafting"] = 5.0
	r = rows.call()
	if not r.has(key) or String(r[key][2]) != "You need level 20 in crafting to teach it.":
		return "below level 20 the row stays, greyed, with why: %s" % [r.get(key, [])]
	pc.skills["magic"] = 12.0
	mate.skills.erase("magic")
	r = rows.call()
	if not r.has("skill:magic") or String(r["skill:magic"][2]) != "You need level 20 in magic to teach it.":
		return "teaching magic needs level 20 too: %s" % [r.get("skill:magic", [])]
	# an improving lesson raises their level
	pc.skills["crafting"] = 25.0
	mate.pos = pc.pos + Vector2i(1, 0) if w.map.walkable(pc.pos + Vector2i(1, 0)) else pc.pos + Vector2i(0, 1)
	for k in mate.needs.keys():
		mate.needs[k] = 100.0
	Tutor._begin(w, defs, pc, mate, key)
	var hrs: float = Tutor.lesson_hours(w, defs, mate, key)
	for i in int(hrs * 12.0):
		Sim.run(w, defs, 5 * Clock.MINUTE)
	print("  crafting 5.0 -> %.2f in an improving lesson of %.0f h; action %s" % [float(mate.skills.crafting), hrs, pc.action])
	if float(mate.skills.crafting) <= 5.5:
		return "the lesson raises their crafting (%.2f)" % float(mate.skills.crafting)
	return _problems(w)
