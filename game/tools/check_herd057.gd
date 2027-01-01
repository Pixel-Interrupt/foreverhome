extends SceneTree
## 0.57: animals, pens and storage (the player's playtest of 0.56). tests/test_herd057.py.
##   godot --headless --path game --script res://tools/check_herd057.gd -- [--playtest /abs/world4.json] [--only name ...]
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const AI := preload("res://sim/systems/ai.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Pens := preload("res://sim/systems/pens.gd")
const Building := preload("res://sim/systems/building.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Work := preload("res://sim/systems/work.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Args := preload("res://tools/args.gd")
const Wildlife := preload("res://sim/systems/wildlife.gd")
const Land := preload("res://sim/systems/land.gd")
const Farming := preload("res://sim/systems/farming.gd")

const PEN_AT := Vector2i(52, 133)

var defs: Defs
var playtest := ""

const DEFAULT := [
	"lead_out_of_joined_pens_into_a_new_one", "a_new_pen_on_the_outskirts_keeps_them",
	"a_pen_has_room_and_joined_pens_add_up", "a_crowded_pen_goes_hungry_in_summer_and_breeds_none",
	"a_loose_animal_at_home_walks_to_its_pen", "a_villager_leads_a_bought_animal_to_the_pen",
	"brackenford_wants_a_pen_of_its_own_for_the_hens", "a_villager_sorts_the_kinds_into_their_pens",
	"the_day_step_sorts_the_kinds_too", "a_crowded_pen_is_built_onto",
	"a_cat_feeds_itself_on_fish_from_the_store", "a_cat_with_nothing_to_eat_goes_hungry", "a_fed_cat_does_not_stray",
	"a_cat_sleeps_in_a_hut_at_night", "a_dog_sleeps_in_its_keepers_hut", "name_your_cat_and_it_keeps_the_name",
	"the_quarry_works_says_what_it_does", "the_workshop_pace_is_a_pace",
	"playtest_goats_go_to_the_new_pen", "playtest_crowded_pen_says_so",
	"snare_the_rabbits_out_and_there_is_no_meat", "hunted_out_land_forages_better", "left_alone_they_eat_the_crops",
	"young_plantings_are_browsed", "the_rabbits_you_meet_follow_the_numbers", "a_kill_takes_one_off_the_land",
	"the_wilds_cost_nothing_untouched", "new_clothes_are_warmer_and_made_of_both",
]


func _initialize() -> void:
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names: Array = DEFAULT.duplicate()
	var raw: Array = Array(OS.get_cmdline_user_args())
	var at := raw.find("--only")
	if at >= 0:
		names = raw.slice(at + 1).filter(func(x): return not String(x).begins_with("--"))
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers -----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## `index` 0 spring .. 3 winter, `day_in` days into it, at `hour`.
func _season(w: World, index: int, day_in := 4, hour := 10) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _give(w: World, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


## Runs time on a minute at a time, keeping the player fed, watered and rested.
func _run(w: World, seconds: int, step := Clock.MINUTE) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(step, seconds)
		for n in ["food", "water", "warmth", "rest"]:
			pc.needs[n] = 100.0
		Sim.run(w, defs, s)
		seconds -= s


func _walk_to(w: World, to: Vector2i, most := 600) -> void:
	var pc := w.pc_entity()
	_go(w, {"type": "walk_to", "x": to.x, "y": to.y})
	var t := 0
	while pc.action != null and t < most:
		_run(w, Clock.MINUTE)
		t += 1


func _beside(w: World, pen: Dictionary, from: Vector2i) -> Vector2i:
	return Places.free_beside(w, Rect2i(int(pen.pos[0]), int(pen.pos[1]), 3, 3), from)


func _pen_named(w: World, at: Vector2i):
	for s in w.structures:
		if Livestock.is_pen(defs, s) and Vector2i(int(s.pos[0]), int(s.pos[1])) == at:
			return s
	return null


func _place(w: World, id: String) -> Dictionary:
	for pl in w.map.places:
		if pl.id == id:
			return pl
	return {}


func _brack_pen(w: World):
	return _pen_named(w, Vector2i(201, 115))


func _in_group(w: World, a, pen: Dictionary) -> bool:
	var here = Livestock.pen_at(w, defs, a.pos)
	return here != null and Livestock.group_id(w, defs, here) == Livestock.group_id(w, defs, pen)


# --- 1. leading into a new pen -----------------------------------------------------------------

## Playtest: "I can't lead goats to a new pen. The pens have finished construction but the goats
## won't settle there. I can settle them back in their original pen." His goats stood in two
## pens side by side (one pen to them); led out of the second, they stepped through the first
## on the way and were let go there, as if in a new pen (`pen_group(pen)[0]` was the pen asked
## about, not the joined pen's own id). Fails on 0.56.
func lead_out_of_joined_pens_into_a_new_one() -> String:
	var w := _world()
	_season(w, 1, 4, 9)
	var a := w.add_structure(defs, "pen", PEN_AT)
	var a2 := w.add_structure(defs, "pen", PEN_AT + Vector2i(0, -3))   # joined, north of it
	var b := w.add_structure(defs, "pen", PEN_AT + Vector2i(-8, -1))   # apart, to the west
	if Livestock.pen_group(w, defs, a).size() != 2:
		return "the first two pens are one"
	var hens := []
	for i in 3:
		hens.append(Livestock.keep(w, defs, "hen", "homestead", PEN_AT + Vector2i(i, 2)))   # in the southern pen
	var pc := w.pc_entity()
	pc.pos = Places.free_beside(w, Rect2i(PEN_AT + Vector2i(0, -3), Vector2i(3, 3)), PEN_AT + Vector2i(1, -4))   # by the northern one
	pc.pos = _beside(w, a, PEN_AT + Vector2i(4, 1))
	if _go(w, {"type": "lead_animal", "animal": hens[0].id, "all": true}) != "":
		return "lead all"
	# The way to pen B goes through the joined pen's other half: walk round by its north side.
	_walk_to(w, PEN_AT + Vector2i(1, -4))
	for h in hens:
		if not h.ai.has("led_by"):
			return "still on the rope after crossing the joined pen (let go in the pen they came from): %s" % [hens.map(func(x): return [x.pos, x.ai.has("led_by")])]
	_walk_to(w, _beside(w, b, pc.pos))
	_run(w, 10 * Clock.MINUTE)
	for h in hens:
		if not _in_group(w, h, b) or h.ai.has("led_by"):
			return "every hen in pen B, off the rope: %s" % [hens.map(func(x): return [x.pos, x.ai.has("led_by")])]
	pc.pos = _beside(w, a, PEN_AT)
	_run(w, 3 * Clock.HOUR, 10 * Clock.MINUTE)
	for h in hens:
		if not _in_group(w, h, b):
			return "three hours on, still in pen B"
	return _problems(w)


## A pen built just past home's area (on its outskirts, as the player's new pens are) is home's.
func a_new_pen_on_the_outskirts_keeps_them() -> String:
	var w := _world()
	_season(w, 1, 4, 9)
	var area := Places.area(w, "homestead")
	var a := w.add_structure(defs, "pen", PEN_AT)
	var out_at := Vector2i(PEN_AT.x - 2, area.end.y + 1)
	while Building.placement_problem(w, defs, "pen", out_at) != "" and out_at.x > area.position.x - 6:
		out_at.x -= 1
	if Building.placement_problem(w, defs, "pen", out_at) != "":
		return "no ground for a pen past the area"
	var b := w.add_structure(defs, "pen", out_at)
	var goat := Livestock.keep(w, defs, "goat", "homestead", PEN_AT + Vector2i(1, 1))
	var pc := w.pc_entity()
	pc.pos = _beside(w, a, PEN_AT)
	_go(w, {"type": "lead_animal", "animal": goat.id})
	_walk_to(w, _beside(w, b, pc.pos))
	_run(w, 10 * Clock.MINUTE)
	if not _in_group(w, goat, b) or goat.ai.has("led_by"):
		return "in the outskirts pen and let go there: %s %s" % [goat.pos, goat.ai]
	pc.pos = _beside(w, a, PEN_AT)
	_run(w, 2 * Clock.HOUR, 10 * Clock.MINUTE)
	return "" if _in_group(w, goat, b) else "stays in it"


# --- 2. room in a pen --------------------------------------------------------------------------

func a_pen_has_room_and_joined_pens_add_up() -> String:
	var w := _world()
	_season(w, 1, 4, 9)
	var a := w.add_structure(defs, "pen", PEN_AT)
	for i in 3:
		Livestock.keep(w, defs, "goat", "homestead", PEN_AT + Vector2i(i % 3, i / 3))
	for i in 4:
		Livestock.keep(w, defs, "hen", "homestead", PEN_AT + Vector2i(i % 3, 2))
	var g := Pens.group_of(w, defs, a)
	if int(g.room) != 16 or int(g.used) != 16:   # (1.5: whole numbers, 16 to a pen)
		return "one pen: pasture 16, 3 goats and 4 hens take 16: %s" % [g]
	var words := Pens.words(w, defs, a)
	if not "16 of 16 pasture used" in words or not "Full" in words:
		return "the words: %s" % words
	Livestock.keep(w, defs, "goat", "homestead", PEN_AT + Vector2i(1, 1))
	w._pen_plan.clear()
	words = Pens.words(w, defs, a)
	if not "20 of 16 pasture used" in words or not "Over its pasture" in words:
		return "over: %s" % words
	var a2 := w.add_structure(defs, "pen", PEN_AT + Vector2i(3, 0))
	g = Pens.group_of(w, defs, a2)
	if int(g.room) != 32 or g.pens.size() != 2:
		return "side by side they are one pen of pasture 32: %s" % [g]
	if "Over" in Pens.words(w, defs, a):
		return "with the pen beside it, not over: %s" % Pens.words(w, defs, a)
	return ""


func a_crowded_pen_goes_hungry_in_summer_and_breeds_none() -> String:
	var w := _world()
	_season(w, 0, 2, 9)   # spring: grazing, and goats breed
	var area := Places.area(w, "homestead")
	var pen := w.add_structure(defs, "pen", PEN_AT)
	var goats := []
	for i in 6:
		goats.append(Livestock.keep(w, defs, "goat", "homestead", PEN_AT + Vector2i(i % 3, i / 3)))
	Pens.crowd(w, defs, "homestead")
	if int(goats[0].ai.get("crowd", 1000)) != 667:
		return "6 goats on pasture for 4 each find 2/3 of their grass: %s" % [goats[0].ai]
	if Pens.breed_room(w, defs, "homestead", "goat") > 0.0:
		return "no room to breed"
	var born := 0
	for d in 4:
		_run(w, Clock.DAY, Clock.HOUR)
		for ev in w.events:
			if ev.kind == "born_animal" and String(ev.data.get("place", "")) == "homestead":
				born += 1
	if born > 0:
		return "no kids born in a full pen (%d)" % born
	var hungry := goats.filter(func(a): return a.alive and Livestock.hungry(a)).size()
	if hungry == 0:
		return "a crowded pen goes hungry in a grazing season: food %s" % [goats.map(func(a): return roundi(float(a.needs.food)))]
	# Room again: they graze full.
	var w2 := _world()
	_season(w2, 0, 2, 9)
	w2.add_structure(defs, "pen", PEN_AT)
	var few := []
	for i in 4:
		few.append(Livestock.keep(w2, defs, "goat", "homestead", PEN_AT + Vector2i(i % 3, i / 3)))
	Pens.crowd(w2, defs, "homestead")
	_run(w2, 2 * Clock.DAY, Clock.HOUR)
	if few.any(func(a): return float(a.needs.food) < 99.0 or a.ai.has("crowd")):
		return "four goats graze full: %s" % [few.map(func(a): return a.needs.food)]
	return _problems(w)


# --- 3. into a pen first ------------------------------------------------------------------------

## A kept animal loose anywhere at home (not only within PEN_PULL tiles of a pen) makes for it.
func a_loose_animal_at_home_walks_to_its_pen() -> String:
	var w := _world()
	_season(w, 1, 4, 9)
	var pen = _brack_pen(w)
	var area := Places.area(w, "brackenford")
	var far_at := Vector2i(area.end.x - 2, area.end.y - 2)
	while not w.map.walkable(far_at) or w.structure_at(far_at) != null:
		far_at += Vector2i(-1, 0)
	if Combat.dist(far_at, Vector2i(201, 115)) <= Livestock.PEN_PULL:
		return "the test spot is far from the pen (%s)" % far_at
	var goat := Livestock.keep(w, defs, "goat", "brackenford", far_at)
	w.pc_entity().pos = Vector2i(204, 119)   # (Brackenford in the bubble)
	Tiers.update(w, defs)
	_run(w, 2 * Clock.HOUR)
	return "" if Livestock.pen_at(w, defs, goat.pos) != null else "loose at %s, two hours on" % goat.pos


## Playtest: "I traded a sheep to a villager in Eastmere and he didn't lead it to a pen."
func a_villager_leads_a_bought_animal_to_the_pen() -> String:
	var w := _world()
	_season(w, 1, 4, 9)
	var orrin = _who(w, "Orrin")
	var pc := w.pc_entity()
	var area := Places.area(w, "brackenford")
	pc.pos = Vector2i(area.end.x - 3, area.end.y - 3)
	while not w.map.walkable(pc.pos):
		pc.pos += Vector2i(-1, 0)
	orrin.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	orrin.action = null
	Tiers.update(w, defs)
	var sheep := Livestock.keep(w, defs, "sheep", "homestead", Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos + Vector2i(0, 1)))
	var got = Livestock.hand_over(w, defs, pc, orrin, "sheep", {}, sheep)
	if got == null or int(sheep.ai.get("led_by", -1)) != orrin.id:
		return "handed to a villager, it's on his rope: %s" % [sheep.ai]
	var job := Livestock.next_job(w, defs, orrin, area, Places.store(w, defs, orrin, area))
	if String(job.get("kind", "")) != "pen":
		return "his first job is to see it into the pen: %s" % [job]
	var t := 0
	while t < 180 and Livestock.pen_at(w, defs, sheep.pos) == null:
		_run(w, Clock.MINUTE)
		t += 1
	if Livestock.pen_at(w, defs, sheep.pos) == null:
		return "in a pen within three hours: at %s, Orrin at %s doing %s" % [sheep.pos, orrin.pos, orrin.ai.get("goal", "")]
	print("  (penned in %d minutes)" % t)
	return _problems(w)


# --- 4. a pen for each kind ---------------------------------------------------------------------

## Brackenford keeps goats and hens in one pen and has no other: it wants one, apart.
func brackenford_wants_a_pen_of_its_own_for_the_hens() -> String:
	var w := _world()
	_season(w, 1, 4, 9)
	var area := Places.area(w, "brackenford")
	var want := Pens.want(w, defs, "brackenford", area)
	if String(want.get("why", "")) != "kinds":
		return "two kinds in its one pen: it wants another: %s" % [want]
	var at := Vector2i(int(want.at[0]), int(want.at[1]))
	var r := Rect2i(at, Vector2i(3, 3))
	if Building.placement_problem(w, defs, "pen", at) != "" or Livestock._share_edge(r, Rect2i(201, 115, 3, 3)):
		return "the site is open and apart from the old pen: %s" % at
	var pri := Priorities.of(w, defs, _who(w, "Orrin"))
	if not pri.has("pen"):
		return "the household's wants list it: %s" % [pri.keys()]
	if not Pens.want(w, defs, "homestead", Places.area(w, "homestead")).is_empty():
		return "never at the player's home"
	return ""


func _two_pens_at_brackenford(w: World) -> Dictionary:
	var want := Pens.want(w, defs, "brackenford", Places.area(w, "brackenford"))
	return w.add_structure(defs, "pen", Vector2i(int(want.at[0]), int(want.at[1])))


## With a second pen standing, a villager leads the hens (the smaller kind) into it.
func a_villager_sorts_the_kinds_into_their_pens() -> String:
	var w := _world()
	_season(w, 1, 4, 9)
	var newpen := _two_pens_at_brackenford(w)
	w.pc_entity().pos = Vector2i(204, 119)
	Tiers.update(w, defs)
	var hens := Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "hen")
	var goats := Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "goat")
	if Pens.kind_pen(w, defs, "brackenford", "hen", Vector2i(201, 115)) != newpen:
		return "the hens' pen is the new one"
	var t := 0
	while t < 8 * 60 and not hens.all(func(h): return _in_group(w, h, newpen)):
		_run(w, Clock.MINUTE)
		t += 1
	if not hens.all(func(h): return _in_group(w, h, newpen)):
		return "the hens are led to their pen within 8 hours: %s" % [hens.map(func(h): return h.pos)]
	if goats.any(func(g): return _in_group(w, g, newpen)):
		return "the goats stay in theirs"
	print("  (sorted in %d minutes)" % t)
	return _problems(w)


func the_day_step_sorts_the_kinds_too() -> String:
	var w := _world()
	_season(w, 1, 4, 9)
	var newpen := _two_pens_at_brackenford(w)
	Livestock.day(w, defs, _place(w, "brackenford"), Places.members(w, "brackenford"), null)
	var hens := Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "hen")
	if not hens.all(func(h): return _in_group(w, h, newpen)):
		return "the day step sets the hens down in their own pen: %s" % [hens.map(func(h): return h.pos)]
	return ""


## A household whose pen is full builds onto it: the new pen shares an edge, one pen with it.
func a_crowded_pen_is_built_onto() -> String:
	var w := _world()
	_season(w, 1, 4, 9)
	for i in 5:
		Livestock.keep(w, defs, "goat", "brackenford", Vector2i(201 + i % 3, 116 + i / 3))
	w._pen_plan.clear()
	var want := Pens.want(w, defs, "brackenford", Places.area(w, "brackenford"))
	if String(want.get("why", "")) != "crowded":
		return "7 goats and 4 hens in a pen of 6: it wants more room: %s" % [want]
	var at := Vector2i(int(want.at[0]), int(want.at[1]))
	if not Livestock._share_edge(Rect2i(at, Vector2i(3, 3)), Rect2i(201, 115, 3, 3)):
		return "built onto the old pen: %s" % at
	# The day step's laying out puts the plan down.
	var members := Places.members(w, "brackenford")
	members.map(func(m): return m)
	var plan = Chronicle._hut_plan(w, defs, _place(w, "brackenford"), members)
	if plan == null or String(plan.type) != "pen":
		return "the day step plans the pen: %s" % [plan]
	return ""


# --- 6. cats ---------------------------------------------------------------------------------------

func _cat_at_home(w: World):
	var area := Places.area(w, "homestead")
	var cat := Livestock.keep(w, defs, "cat", "homestead", area.get_center() + Vector2i(0, 2))
	while not w.map.walkable(cat.pos) or w.structure_at(cat.pos) != null:
		cat.pos += Vector2i(1, 0)
	return cat


func _home_store(w: World):
	return Places.store(w, defs, w.pc_entity(), Places.area(w, "homestead"))


const CAT_FOOD := ["raw_fish", "raw_meat", "cooked_fish", "cooked_meat", "dried_fish", "dried_meat", "smoked_fish", "smoked_meat"]   # (0.64: cooked and smoked too)

func _cat_food_at_home(w: World) -> int:
	var n := 0
	for st in Places.stores(w, defs, Places.area(w, "homestead")):
		for id in CAT_FOOD:
			n += Inventory.count(st.storage, id)
	return n


func a_cat_feeds_itself_on_fish_from_the_store() -> String:
	var w := _world()
	_season(w, 1, 4, 12)
	var cat = _cat_at_home(w)
	for st in Places.stores(w, defs, Places.area(w, "homestead")):
		for id in CAT_FOOD:
			w.ledger_change(id, -Inventory.take(st.storage, id, 9999).qty)
	cat.needs["food"] = 30.0
	var store = _home_store(w)
	_give(w, store.storage, "raw_fish", 1)
	_give(w, store.storage, "dried_fish", 1)
	_run(w, 2 * Clock.MINUTE)
	if float(cat.needs.food) < 99.0 or Inventory.count(store.storage, "raw_fish") != 0 or Inventory.count(store.storage, "dried_fish") != 1:
		return "hungry, it takes the raw fish from the store first: food %s, %s" % [cat.needs.food, store.storage]
	# Grazing nothing, its food runs down; hungry again, it takes the dried fish.
	_run(w, Clock.DAY, 10 * Clock.MINUTE)
	if float(cat.needs.food) >= 99.0:
		return "it grazes nothing: its food runs down"
	var had := _cat_food_at_home(w)   # (the household may have put fish by meanwhile)
	cat.needs["food"] = 40.0
	cat.ai.erase("sought")
	_run(w, 2 * Clock.MINUTE)
	if _cat_food_at_home(w) != had - 1 or float(cat.needs.food) < 99.0:
		return "hungry again, it eats one more: %d -> %d, food %s" % [had, _cat_food_at_home(w), cat.needs.food]
	# It never eats bread or roots.
	for st in Places.stores(w, defs, Places.area(w, "homestead")):
		for id in CAT_FOOD:
			w.ledger_change(id, -Inventory.take(st.storage, id, 9999).qty)
	for st in Places.stores(w, defs, Places.area(w, "homestead")):
		w.ledger_change("roots", -Inventory.take(st.storage, "roots", 9999).qty)
	_give(w, store.storage, "roots", 10)
	cat.needs["food"] = 30.0
	cat.ai.erase("sought")
	_run(w, 2 * Clock.MINUTE)
	if Inventory.count(store.storage, "roots") != 10 or not Livestock.hungry(cat):
		return "only fish and meat"
	return _problems(w)


func a_cat_with_nothing_to_eat_goes_hungry() -> String:
	var w := _world()
	_season(w, 1, 4, 12)
	var cat = _cat_at_home(w)
	cat.needs["food"] = 30.0
	var hale = _who(w, "Hale")
	var area := Places.area(w, "homestead")
	_run(w, 2 * Clock.MINUTE)
	if not Livestock.hungry(cat):
		return "with no fish or meat at home it stays hungry"
	_give(w, hale.inventory, "raw_meat", 1)
	var job := Livestock.next_job(w, defs, hale, area, Places.store(w, defs, hale, area))
	if String(job.get("kind", "")) == "feed":
		return "0.79: nobody carries food to an animal; it eats from the stores: %s" % [job]
	_give(w, Places.store(w, defs, hale, area).storage, "raw_meat", 3)
	_run(w, Clock.HOUR + Clock.MINUTE)
	if Livestock.hungry(cat):
		return "meat in the store, and the cat eats it by itself"
	return _problems(w)


func a_fed_cat_does_not_stray() -> String:
	var w := _world()
	_season(w, 1, 4, 12)
	var area := Places.area(w, "homestead")
	var cat = _cat_at_home(w)
	var lost := 0
	for d in 20:
		cat.pos = Vector2i(area.end.x + 1, area.get_center().y)   # a tile past home at midnight
		while not w.map.walkable(cat.pos):
			cat.pos += Vector2i(0, 1)
		cat.needs["food"] = 100.0
		Livestock.day_change(w, defs)
		if not w.entities.has(cat.id) or cat.owner < 0:
			lost += 1
			cat = _cat_at_home(w)
	return "" if lost == 0 else "a fed cat strayed %d times in 20" % lost


func a_cat_sleeps_in_a_hut_at_night() -> String:
	var w := _world()
	_season(w, 1, 4, 20)
	var cat = _cat_at_home(w)
	_run(w, 2 * Clock.HOUR)   # to 22:00
	if not w._dwelling_at.has(cat.pos):
		return "at night it is in a hut: at %s" % cat.pos
	var was: Vector2i = cat.pos
	_run(w, 2 * Clock.HOUR)
	if cat.pos != was:
		return "and lies still there"
	_run(w, 9 * Clock.HOUR)   # to 09:00
	return ""


func a_dog_sleeps_in_its_keepers_hut() -> String:
	var w := _world()
	_season(w, 1, 4, 21)
	var pc := w.pc_entity()
	var dog = load("res://sim/systems/animals.gd").spawn_at(w, defs, "dog", Vector2i(44, 129))
	_give(w, pc.inventory, "dried_meat", 10)
	pc.pos = Vector2i(45, 129)
	for k in 5:
		_go(w, {"type": "toss_food", "target": dog.id})
		w.time += Companion.FEED_REST
	if Companion.keeper(w, dog) != pc:
		return "the dog follows Wren"
	_season(w, 1, 4, 22)
	var hut = w.structure_at(Vector2i(46, 124))
	var bed := Vector2i(47, 125)
	pc.pos = bed
	pc.bed = bed
	pc.needs["rest"] = 20.0
	if _go(w, {"type": "sleep"}) != "":
		return "sleep: %s" % _go(w, {"type": "sleep"})
	for i in 30:
		Sim.run(w, defs, Clock.MINUTE)
		if pc.action == null:
			break
	if w._dwelling_at.get(dog.pos) != hut:
		return "with Wren asleep in the hut, the dog lies inside it too: at %s (hut at %s)" % [dog.pos, hut.pos]
	return ""


func name_your_cat_and_it_keeps_the_name() -> String:
	var w := _world()
	_season(w, 1, 4, 12)
	var cat = _cat_at_home(w)
	cat.ai["grown_at"] = w.time + Clock.HOUR   # a kitten, growing up within the hour
	var pc := w.pc_entity()
	if _go(w, {"type": "name_animal", "animal": cat.id, "name": "whiskers"}) != "":
		return "name it: %s" % _go(w, {"type": "name_animal", "animal": cat.id, "name": "whiskers"})
	if cat.name != "Whiskers":
		return "it's called Whiskers: %s" % cat.name
	_run(w, 2 * Clock.HOUR)
	if cat.name != "Whiskers":
		return "growing up keeps the name: %s" % cat.name
	var goat := Livestock.keep(w, defs, "goat", "homestead", PEN_AT)
	if _go(w, {"type": "name_animal", "animal": goat.id, "name": "Bess"}) == "":
		return "a goat is not a pet"
	var bree_cat := Livestock.keep(w, defs, "cat", "brackenford", Vector2i(204, 119))
	if _go(w, {"type": "name_animal", "animal": bree_cat.id, "name": "Tom"}) == "":
		return "not someone else's cat"
	return _problems(w)


# --- 7. buildings ---------------------------------------------------------------------------------

func the_quarry_works_says_what_it_does() -> String:
	var words := Buildings.purpose(defs, "quarry")
	if not "quarry stone" in words or not "mine ore" in words or not "50%" in words:
		return "the quarry works' purpose: %s" % words
	return ""


## 0.57 (playtest: the workshop's "25% faster" "cuts the time off the end"): the round's time with
## a workshop beside is the plain time / 1.25 in the simulation; the screen now reads the same.
func the_workshop_pace_is_a_pace() -> String:
	var w := _world()
	_season(w, 1, 4, 9)
	var pc := w.pc_entity()
	var shop := w.add_structure(defs, "workshop", PEN_AT)
	pc.pos = Places.free_beside(w, Rect2i(PEN_AT, Vector2i(2, 2)), PEN_AT)
	var pid := "make_spindle"
	var plain := Work.labour_seconds(defs, pc, pid)
	var there := Work.labour_seconds(defs, pc, pid, w)
	if absf(float(plain) / float(there) - 1.25) > 0.02:
		return "1.25 times the pace beside the workshop: %d against %d" % [plain, there]
	if absf(Work.workshop_pace(w, defs, pc, defs.get_def("processes", pid)) - 1.25) > 0.001:
		return "the pace the screen reads"
	return ""


# --- 8. The player's world (world4.json, 0.56, day 138) -------------------------------------------

func _playtest() -> World:
	if playtest == "" or not FileAccess.file_exists(playtest):
		return null
	var r := Store.read_world_file(playtest, defs)
	return r.world


func playtest_goats_go_to_the_new_pen() -> String:
	var w := _playtest()
	if w == null:
		print("  (no world given: --playtest)")
		return ""
	var pc := w.pc_entity()
	var goat = w.entities[112]   # in the west pair of joined pens (49,128)+(49,131)
	pc.pos = goat.pos + Vector2i(-2, 0)
	pc.action = null
	if _go(w, {"type": "lead_animal", "animal": 112, "all": true}) != "":
		return "lead"
	var led := Livestock.owned(w, "homestead").filter(func(a): return a.ai.has("led_by"))
	var newpen = _pen_named(w, Vector2i(51, 140))
	_walk_to(w, _beside(w, newpen, pc.pos))
	_run(w, 10 * Clock.MINUTE)
	for g in led:
		if not _in_group(w, g, newpen):
			return "every goat in the new pen: %s" % [led.map(func(x): return [x.pos, x.ai.has("led_by")])]
	pc.pos = Vector2i(46, 126)
	_run(w, 3 * Clock.HOUR, 10 * Clock.MINUTE)
	for g in led:
		if not _in_group(w, g, newpen):
			return "and they stay there"
	return ""


## The hermitage's 19 goats, hens and sheep in one pen (the player's "absolute mess of goats and
## chickens in one tiny pen"; nobody lives at Brackenford in their world now).
func playtest_crowded_pen_says_so() -> String:
	var w := _playtest()
	if w == null:
		return ""
	var pen = _pen_named(w, Vector2i(73, 69))
	var words := Pens.words(w, defs, pen)
	print("  " + words)
	if not "Over its pasture" in words:
		return "the hermitage's pen is over its pasture"
	var want := Pens.want(w, defs, "hermitage", Places.area(w, "hermitage"))
	print("  want: %s" % [want])
	if want.is_empty():
		return "the hermitage wants another pen"
	return ""


# --- 9. rabbits and deer on the land ------------------------------------------------------------

## A square of meadow and wood a way from any village.
func _wild_cell(w: World) -> Array:
	for y in range(8, 300, 16):
		for x in range(8, 380, 16):
			var p := Vector2i(x, y)
			var cell := Land.cell_of(w, defs, p)
			if w.map.place_at(p).is_empty() and Wildlife.carry(w, defs, "rabbit", cell) >= 6.0 and Wildlife.carry(w, defs, "deer", cell) >= 1.0 \
					and Land.tiles(w, defs, "forest", cell) > 40:
				return [cell, p]
	return []


func snare_the_rabbits_out_and_there_is_no_meat() -> String:
	var w := _world()
	_season(w, 1, 2, 9)
	var c := _wild_cell(w)
	if c.is_empty():
		return "no wild square"
	var cell: int = c[0]
	var kk := Wildlife.carry(w, defs, "rabbit", cell)
	if absf(Wildlife.number(w, defs, "rabbit", cell) - kk) > 0.01:
		return "untouched, a square is at what it carries"
	var full := Land.mult_cell(w, defs, "hunt_small_game", cell)
	var pr: float = float(defs.config.wildlife.kinds.rabbit.per_round)   # what a round takes (0.57: 0.3)
	Land.draw(w, defs, "hunt_small_game", cell, kk * 0.5 / pr)   # snared hard: half of them
	var half := Land.mult_cell(w, defs, "hunt_small_game", cell)
	var left := Wildlife.share(w, defs, "rabbit", cell)
	if absf(left - 0.5) > 0.02:
		return "half snared: %.2f left" % left
	Land.draw(w, defs, "hunt_small_game", cell, kk * 2.0 / pr)
	if Wildlife.number(w, defs, "rabbit", cell) > 0.001 or Land.mult_cell(w, defs, "hunt_small_game", cell) > 0.0001:
		return "snared out: none left (%.2f), no meat (%.3f)" % [Wildlife.number(w, defs, "rabbit", cell), Land.mult_cell(w, defs, "hunt_small_game", cell)]
	if half >= full:
		return "fewer rabbits, less meat: %.3f against %.3f" % [half, full]
	# They come back: from round about first, then breeding (0.57, playtest: "recover faster":
	# about half in ten days, whole in a month).
	w.time += 10 * Clock.DAY
	var back := Wildlife.share(w, defs, "rabbit", cell)
	w.time += 20 * Clock.DAY
	var later := Wildlife.share(w, defs, "rabbit", cell)
	print("  rabbits back to %.0f%% in 10 days, %.0f%% in 30" % [back * 100.0, later * 100.0])
	if back < 0.2 or back > 0.9 or later < 0.9:
		return "they come back in weeks: %.2f in 10 days, %.2f in 30" % [back, later]
	return ""


func hunted_out_land_forages_better() -> String:
	var w := _world()
	_season(w, 1, 2, 9)
	var c := _wild_cell(w)
	var cell: int = c[0]
	var at_k := Wildlife.yield_mult(w, defs, "forage_berries", cell)
	for kind in Wildlife.kinds(defs):
		Wildlife.take(w, defs, kind, cell, 1000.0)
	var none := Wildlife.yield_mult(w, defs, "forage_berries", cell)
	if absf(at_k - 1.0) > 0.001 or absf(none - 1.25) > 0.001:
		return "berries x1 at full numbers, x1.25 with none: %.3f, %.3f" % [at_k, none]
	return ""


func _field_at(w: World, p: Vector2i) -> Dictionary:
	var at := p
	for i in 200:
		if Building.placement_problem(w, defs, "field", at) == "":
			break
		at += Vector2i(1, 0) if i % 20 != 19 else Vector2i(-19, 1)
	var f := w.add_structure(defs, "field", at)
	f["crop"] = {"id": "barley", "sown": w.time, "progress": 0.0, "tended": w.time, "neglect": 0, "failed": ""}
	return f


func left_alone_they_eat_the_crops() -> String:
	var w := _world()
	_season(w, 0, 2, 9)
	var c := _wild_cell(w)
	var f := _field_at(w, c[1])
	var cell := Land.cell_of(w, defs, Vector2i(int(f.pos[0]), int(f.pos[1])))
	var w2 := _world()
	_season(w2, 0, 2, 9)
	var f2 := _field_at(w2, c[1])
	for kind in Wildlife.kinds(defs):
		Wildlife.take(w2, defs, kind, cell, 1000.0)
	for d in 15:
		Wildlife.day(w, defs)
		Wildlife.day(w2, defs)
		w.time += Clock.DAY
		w2.time += Clock.DAY
	var g := int(f.crop.get("grazed", 0))
	var g2 := int(f2.crop.get("grazed", 0))
	print("  15 days at full numbers: %.0f%% of the crop eaten (hunted out: %.0f%%)" % [g / 10.0, g2 / 10.0])
	if g < 100 or g2 > g / 5:
		return "left alone they eat a good share (%d permille); hunted out, little (%d)" % [g, g2]
	# The harvest is what they left.
	var hale = _who(w, "Hale")
	f.crop["progress"] = 99.0
	f2.crop["progress"] = 99.0
	var bag := []
	var bag2 := []
	var d: Dictionary = defs.get_def("processes", "harvest")
	var n := 0
	var n2 := 0
	for i in 20:
		var a := Farming._harvest(w, defs, hale, d, f.duplicate(true), bag, 99)
		var b := Farming._harvest(w2, defs, hale, d, f2.duplicate(true), bag2, 99)
		n += int(a.get("barley", 0))
		n2 += int(b.get("barley", 0))
	if n >= n2:
		return "a grazed crop yields less: %d against %d" % [n, n2]
	return ""


func young_plantings_are_browsed() -> String:
	var w := _world()
	_season(w, 0, 2, 9)
	var c := _wild_cell(w)
	var made := 0
	var at: Vector2i = c[1]
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var p: Vector2i = at + Vector2i(dx, dy)
			if made < 30 and Building.placement_problem(w, defs, "young_bush", p) == "" and w.map.terrain_at(p) in ["grass", "meadow"]:
				var s := w.add_structure(defs, "young_bush", p)
				s["planted"] = w.time
				s["tended"] = w.time
				made += 1
	if made < 10:
		return "room for bushes (%d)" % made
	var lost := 0
	for d in 30:
		var before := w.events.size()
		Wildlife.day(w, defs)
		for ev in w.events.slice(before):
			if ev.kind == "planting_died" and String(ev.data.why) == "browsed":
				lost += 1
		w.time += Clock.DAY
	print("  %d of %d young bushes eaten in 30 days at full numbers" % [lost, made])
	if lost == 0 or lost == made:
		return "some, not all: %d of %d" % [lost, made]
	return _problems(w)


func the_rabbits_you_meet_follow_the_numbers() -> String:
	var w := _world()
	var c := _wild_cell(w)
	var cell: int = c[0]
	if Wildlife.thin(w, defs, "rabbit", c[1], 3) != 3:
		return "at full numbers, the pack as it was"
	Wildlife.take(w, defs, "rabbit", cell, 1000.0)
	for i in 20:
		if Wildlife.thin(w, defs, "rabbit", c[1], 3) != 0:
			return "none where none are left"
	if Wildlife.thin(w, defs, "wolf", c[1], 3) != 3:
		return "wolves aren't counted"
	return ""


func a_kill_takes_one_off_the_land() -> String:
	var w := _world()
	_season(w, 1, 2, 9)
	var c := _wild_cell(w)
	var cell: int = c[0]
	var deer = load("res://sim/systems/animals.gd").spawn_at(w, defs, "deer", c[1])
	var before := Wildlife.number(w, defs, "deer", cell)
	var pc := w.pc_entity()
	Combat.drops(w, defs, deer, pc)
	var after := Wildlife.number(w, defs, "deer", cell)
	if absf(before - after - 1.0) > 0.01:
		return "one fewer: %.2f -> %.2f" % [before, after]
	return ""


## Nothing is kept for land nobody has touched (the book is sparse), and a day with nothing
## growing near the wilds costs one pass over the structures.
func the_wilds_cost_nothing_untouched() -> String:
	var w := _world()
	_season(w, 1, 2, 9)
	var home = w.entities[w.homestead]
	for i in 20:
		Wildlife.day(w, defs)
	if not home.ai.get("wild", {}).values().all(func(v): return v.is_empty()):
		return "nothing stored for untouched land: %s" % [home.ai.get("wild")]
	var t := Time.get_ticks_usec()
	for i in 20:
		Wildlife.day(w, defs)
	print("  a day's crops and plantings: %.2f ms" % ((Time.get_ticks_usec() - t) / 20000.0))
	return ""


# --- 10. clothes ------------------------------------------------------------------------------

func new_clothes_are_warmer_and_made_of_both() -> String:
	var ins := func(id): return float(defs.get_def("items", id).properties.insulation)
	if ins.call("wool_tunic") <= ins.call("peasant_clothes") or ins.call("quilted_jerkin") <= ins.call("wool_tunic"):
		return "body: peasant < tunic < jerkin"
	if ins.call("lined_cloak") <= ins.call("wool_cloak"):
		return "the lined cloak is the warmest"
	var mixed := 0
	for pid in ["sew_quilted_jerkin", "line_a_cloak", "sew_wool_cape", "make_felt_boots"]:
		var items := {}
		for i in defs.get_def("processes", pid).inputs:
			items[String(i.item)] = true
		if items.size() >= 2:
			mixed += 1
	if mixed < 4:
		return "the advanced ones want more than one material"
	# Worn together: one a slot, the new slots count.
	var w := _world()
	var pc := w.pc_entity()
	pc.inventory.clear()
	for id in ["quilted_jerkin", "lined_cloak", "felt_boots", "wool_mittens", "peasant_clothes", "wool_cloak"]:
		_give(w, pc.inventory, id, 1)
	var Needs = load("res://sim/systems/needs.gd")
	var got: float = Needs.carried_property(defs, pc, "insulation")
	if absf(got - (10.0 + 12.0 + 2.0 + 1.0)) > 0.01:   # 0.62 (items by what goes in): the jerkin is 10
		return "the best a slot, four slots: %.1f" % got
	return ""
