extends SceneTree
## 0.84: children at home (sim/systems/children.gd). A couple's chance by age and spacing; a birth
## (the child an entity at home, bound to its parents, the news of it, the player's naming); a baby
## staying at home, a child at play about it; a child fed from the household's stores, and dying unfed; a
## youth's lessons; coming of age into a person (a bed, a kit, a people's build, home bonds kept);
## a save and load that keeps them exactly; an orphan taken in; a child never asked, petitioned,
## counted as a worker or led out alone, and going with their parents when they move; what a child
## costs a minute and a day against a grown villager. With --playtest <world file>: the children
## raised away come home on load, and the world goes on.
## `--only census` (not in the default run): births and population over a skipped decade.
## tests/test_babies084.py runs it.
##   godot --headless --path game --script res://tools/check_babies084.gd -- [--playtest /abs/world.json] [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Children := preload("res://sim/systems/children.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Exodus := preload("res://sim/systems/exodus.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Sight := preload("res://sim/systems/sight.gd")
const Asks := preload("res://sim/systems/asks.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Far := preload("res://sim/systems/far.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-11T00:00:00Z"

var defs: Defs
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	var failed := 0
	var names := ["a_couples_chance", "a_birth_at_home", "the_player_names_their_child", "a_baby_stays_home", "a_child_goes_to_bed_with_the_house",
			"cosmetic_and_immortal", "a_bed_for_a_child", "coming_of_age", "it_saves_and_loads",
			"an_emptied_village_with_room", "an_emptied_village_asks_the_player", "an_emptied_village_the_player_turns_down", "an_emptied_village_with_no_room", "the_players_household_emptied", "never_asked_or_led_alone", "they_go_with_their_parents", "the_cost",
			"births_live", "an_old_world"]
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


# --- helpers ------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers to answer while we watch)
	Sim.run(w, defs, 60)
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _year() -> int:
	return Clock.year_seconds(defs.config.calendar)


## Two grown people of the player's home other than the player, made partners. [a, b] or [].
func _couple(w: World, with_pc := false) -> Array:
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var ms: Array = Places.members(w, home).filter(func(m): return m.id != pc.id)
	if with_pc:
		ms = [pc] + ms
	if ms.size() < 2:
		return []
	var a = ms[0]
	var b = ms[1]
	for e in [a, b]:
		e.born = w.time - 25 * _year()
		e.ai.erase("last_child")
	if Fellowship.partner_of(w, a) == null:
		Social.form(w, "partner", a.id, b.id, {}, true)
	return [a, b]


## A child of the couple born `years` ago at their home.
func _child(w: World, pair: Array, years: float):
	var home := Places.home_id(w, pair[0])
	var e = Children.bear(w, defs, pair[0], pair[1], home)
	if e != null:
		e.born = w.time - int(years * float(_year()))
		for p in pair:
			p.ai.erase("last_child")
		w.pc_entity().ai.erase("newborn")
	return e


func _json(w) -> String:
	var re := RegEx.create_from_string("\"saved_at_utc\":\"[^\"]*\"")   # (the wall clock at writing: a second may tick between two)
	return re.sub(JSON.stringify(Codec.to_dict(w, defs, "t")), "\"saved_at_utc\":\"\"", true)


## Where two saved forms first differ ("" if they don't).
func _diff(a, b, path := "") -> String:
	if typeof(a) != typeof(b):
		return "%s: %s against %s" % [path, str(a).left(120), str(b).left(120)]
	if a is Dictionary:
		for k in a:
			if k == "saved_at_utc":
				continue   # (when it was written)
			if not b.has(k):
				return "%s.%s only before" % [path, k]
			var d := _diff(a[k], b[k], "%s.%s" % [path, k])
			if d != "":
				return d
		for k in b:
			if not a.has(k):
				return "%s.%s only after" % [path, k]
		return ""
	if a is Array:
		if a.size() != b.size():
			return "%s: %d items against %d" % [path, a.size(), b.size()]
		for i in a.size():
			var d := _diff(a[i], b[i], "%s[%d]" % [path, i])
			if d != "":
				return d
		return ""
	return "" if a == b else "%s: %s against %s" % [path, str(a).left(120), str(b).left(120)]


func _round_trip(w) -> String:
	var j := _json(w)
	var d := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if d.world == null:
		return "loads"
	var k := _json(d.world)
	if k == j:
		return ""
	var at := 0
	while at < mini(j.length(), k.length()) and j[at] == k[at]:
		at += 1
	return "the same again: %s (text at %d: ...%s... against ...%s...)" % [_diff(JSON.parse_string(j), JSON.parse_string(k)), at, j.substr(maxi(0, at - 160), 220), k.substr(maxi(0, at - 160), 220)]


# --- 1. a couple's chance ------------------------------------------------------------------------

func a_couples_chance() -> String:
	var w := _world()
	var pair := _couple(w)
	if pair.is_empty():
		return "no couple at home"
	var a = pair[0]
	var b = pair[1]
	var full: float = Children.chance_per_day(w, defs, a, b, 1.0)
	# 0.87: x Children.roof_mult (partners whose beds are under one roof have children sooner)
	var per_year := float(defs.config.chronicle.offspring_chance_per_year) * Children.roof_mult(w, defs, a, b)
	if absf(full * Clock.year_days(defs.config.calendar) - per_year) > 1e-6:
		return "at 25 a couple's yearly chance is offspring_chance_per_year x the roof's (%f, want %f)" % [full * Clock.year_days(defs.config.calendar), per_year]
	a.born = w.time - 50 * _year()
	var older: float = Children.chance_per_day(w, defs, a, b, 1.0)
	if not (older > 0.0 and older < full * 0.7):
		return "at 50 fewer (%f against %f)" % [older, full]
	a.born = w.time - 70 * _year()
	if Children.chance_per_day(w, defs, a, b, 1.0) != 0.0:
		return "none past parent_age_years"
	a.born = w.time - 25 * _year()
	a.ai["last_child"] = w.time - _year() / 2
	if Children.chance_per_day(w, defs, a, b, 1.0) != 0.0:
		return "none within spacing_years of their last"
	a.ai.erase("last_child")
	if Children.chance_per_day(w, defs, a, b, 0.5) >= full:
		return "slowed near the ceiling"
	print("  a couple a year: %.2f at 25, %.2f at 50" % [full * 60.0, older * 60.0])
	return ""


# --- 2. a birth --------------------------------------------------------------------------------

func a_birth_at_home() -> String:
	var w := _world()
	var pair := _couple(w)
	if pair.is_empty():
		return "no couple"
	var home := Places.home_id(w, pair[0])
	var beds_before := 0
	for m in Places.members(w, home):
		if m.bed != null:
			beds_before += 1
	var e = Children.bear(w, defs, pair[0], pair[1], home)
	if e == null or not Children.is_child(e):
		return "the child is an entity of kind child"
	if Places.home_id(w, e) != home:
		return "born at home (%s)" % Places.home_id(w, e)
	if Children.stage(w, defs, e) != "baby" or Children.years(w, defs, e) != 0.0:
		return "a newborn is a baby"
	for p in pair:
		if not Children.parents_of(e).has(int(p.id)):
			return "parents kept"
		var bonded := false
		for b in Social.bonds_of(w, e.id, "parent"):
			if int(b.a) == p.id and int(b.b) == e.id:
				bonded = true
		if not bonded:
			return "a parent bond from %s" % p.name
	if beds_before >= 0 and e.bed == null:
		return "a bed of their own, from birth"
	if w.living_people().has(e) or Places.members(w, home).has(e):
		return "a child is not one of the grown living (living_people, members)"
	if not Children.of_home(w, home).has(e) or Children.count(w) != 1:
		return "Children.of_home / count"
	var born := w.events.filter(func(ev): return ev.kind == "born")
	if born.is_empty() or int(born[-1].data.get("child", -1)) != e.id:
		return "the born event names the child"
	var said := EventText.told(born[-1], w, defs)
	if "raised away" in said:
		return "the words: %s" % said
	if w.pc_entity().ai.has("newborn"):
		return "not the player's child: no card"
	Sim.run(w, defs, 3600)
	return _problems(w)


func the_player_names_their_child() -> String:
	var w := _world()
	var pair := _couple(w, true)
	if pair.is_empty():
		return "no partner for the player"
	var pc = w.pc_entity()
	var e = Children.bear(w, defs, pair[0], pair[1], Places.home_id(w, pc))
	if e == null:
		return "no child"
	if int(pc.ai.get("newborn", -1)) != e.id:
		return "the player's newborn marked for the card"
	var rng_before: int = w.rng.state
	var s1: String = Children.suggest(w, defs, e, 1)
	var s2: String = Children.suggest(w, defs, e, 2)
	if w.rng.state != rng_before:
		return "suggesting draws on world.rng"
	if s1 == "" or s1 == String(e.name):
		return "a suggestion differs from the given name (%s)" % s1
	print("  given %s; suggested %s, %s" % [e.name, s1, s2])
	if Commands.apply(w, defs, {"type": "name_child", "child": e.id, "name": "x"}) == "":
		return "a one-letter name refused"
	var why := Commands.apply(w, defs, {"type": "name_child", "child": e.id, "name": "  Brannoc  "})
	if why != "":
		return "naming: %s" % why
	if String(e.name) != "Brannoc" or pc.ai.has("newborn"):
		return "named Brannoc, the card done (%s)" % e.name
	var born := w.events.filter(func(ev): return ev.kind == "born")
	if String(born[-1].data.get("name", "")) != "Brannoc":
		return "the birth takes the name"
	return ""


# --- 3. a baby stays at home ----------------------------------------------------------------------

## (playtest: "babies stay in homes, they don't walk around. children walk around.")
func a_baby_stays_home() -> String:
	var w := _world()
	var pair := _couple(w)
	if pair.is_empty():
		return "no couple"
	var e = _child(w, pair, 0.5)
	var at = null
	var near := 0
	for i in 150:   # two and a half hours by day, then into the night
		Sim.run(w, defs, 60 if i < 140 else 60 * 60)
		if e.tier != 1:
			continue
		near += 1
		if e.ai.has("carried") or e.ai.has("step_from"):
			return "a baby is not carried and doesn't walk"
		if at == null:
			at = e.pos
		elif e.pos != at:
			return "a baby stays put, day and night (%s, then %s)" % [at, e.pos]
	if near == 0:
		return "the baby is in the bubble with the player at home"
	if e.bed == null or e.pos != e.bed:
		return "at their own bed (%s, bed %s)" % [e.pos, e.bed]
	if w.dwelling_at(e.pos) == null:
		return "in the home's dwelling"
	# A child plays near home by day.
	var k = _child(w, pair, 6.0)
	var t := Clock.day(w.time) * Clock.DAY + 10 * Clock.HOUR + Clock.DAY
	Sim.run(w, defs, t - w.time)
	var moved := {}
	var spot: Vector2i = Children._rest_spot(w, k, Places.home_id(w, k), Places.area(w, Places.home_id(w, k)))
	for i in 90:
		Sim.run(w, defs, 60)
		moved[k.pos] = true
		if maxi(absi(k.pos.x - spot.x), absi(k.pos.y - spot.y)) > Children.ROAM + 4:
			return "plays within reach of home"
		if not w.map.walkable(k.pos):
			return "on walkable ground"
	if moved.size() < 3:
		return "a child at play moves about (%d spots)" % moved.size()
	print("  a baby at their bed %d minutes near; a child played over %d tiles" % [near, moved.size()])
	return _problems(w)


## 0.97 (playtest: "a 5 year old wandering round Sedgeham while everyone else is asleep"): of an
## evening a child is in bed once its whole household is, before the children's own bedtime.
func a_child_goes_to_bed_with_the_house() -> String:
	var w := _world()
	var pair := _couple(w)
	if pair.is_empty():
		return "no couple"
	var k = _child(w, pair, 5.0)
	var home := Places.home_id(w, k)
	var t := Clock.day(w.time) * Clock.DAY + 19 * Clock.HOUR + Clock.DAY
	Sim.run(w, defs, t - w.time)
	if k.tier != 1:
		return "the child is in the bubble with the player at home"
	var spot: Vector2i = k.bed if k.bed != null else Children._rest_spot(w, k, home, Places.area(w, home))
	# (by day, at play: away from the bed now and then)
	for m in Places.members(w, home):
		m.action = {"type": "sleep", "since": w.time, "until": w.time + 10 * Clock.HOUR}
	Sim.run(w, defs, 2 * Clock.MINUTE)
	for m in Places.members(w, home):
		if m.action == null or String(m.action.get("type", "")) != "sleep":
			m.action = {"type": "sleep", "since": w.time, "until": w.time + 10 * Clock.HOUR}
	Sim.run(w, defs, Clock.MINUTE)
	if Clock.hour(w.time) >= Children.DAY_TO:
		return "the check ran past the children's own bedtime"
	if k.pos != spot:
		return "at 19:00 with the household asleep the child is at %s, not abed at %s" % [k.pos, spot]
	return _problems(w)


# --- 4. cosmetic: no needs, no food, no death -----------------------------------------------------

func _food_at(w: World, home: String) -> float:
	return Places.food_at(w, defs, Places.area(w, home))


func cosmetic_and_immortal() -> String:
	var w := _world()
	var pair := _couple(w)
	if pair.is_empty():
		return "no couple"
	var home := Places.home_id(w, pair[0])
	var target0: float = Chronicle._food_target(w, defs, Places.area(w, home), home)
	var e = _child(w, pair, 3.0)
	if Chronicle._food_target(w, defs, Places.area(w, home), home) != target0:
		return "a child is no mouth in the household's food target"
	if not e.needs.is_empty():
		return "a child has no needs (%s)" % [e.needs]
	if Social.opinion(w, pair[0].id, e.id) != 0.0 or Social.opinion(w, e.id, pair[0].id) != 0.0:
		return "no opinions while a child"
	var before := _food_at(w, home)
	for i in 30:
		Children.day(w, defs)
	if absf(_food_at(w, home) - before) > 0.001:
		return "a child eats nothing (%f -> %f)" % [before, _food_at(w, home)]
	preload("res://sim/systems/needs.gd").die(w, defs, e, "wounds")
	if not e.alive or e.kind != Children.KIND:
		return "Needs.die refuses a child"
	# The stores emptied, a hard winter's month in the day step: still there.
	for st in Places.stores(w, defs, Places.area(w, home)):
		for it in st.storage.duplicate():
			w.ledger_change(it.item, -int(it.qty))
		st.storage.clear()
	Skip.begin(w, defs)
	Skip.run(w, defs, 30)
	w.skipping = false
	if not e.alive:
		return "alive after a hungry month (%s)" % e.cause
	if e.action != null or e.ai.has("goal"):
		return "no AI: no action, no goal"
	print("  %s: %d days unfed, alive; no needs, no opinions" % [e.name, 60])
	return ""


func Lazy_undead():
	return preload("res://sim/systems/undead.gd")


# --- 5. a bed for a child ------------------------------------------------------------------------

func a_bed_for_a_child() -> String:
	var w := _world()
	var pair := _couple(w)
	if pair.is_empty():
		return "no couple"
	var home := Places.home_id(w, pair[0])
	var area := Places.area(w, home)
	# Fill every bed at home with children: then no room for another, and the household wants one.
	var made := 0
	while Places.free_bed(w, defs, area).x >= 0 and made < 40:
		var c = _child(w, pair, 4.0)
		if c.bed == null:
			return "a child born with a bed free takes it"
		made += 1
	if made == 0:
		return "a bed free at home to begin with"
	var beds := {}
	for c in Children.of_home(w, home):
		if beds.has(c.bed):
			return "two children in one bed"
		beds[c.bed] = true
		if Places.roster(w).taken.get(c.bed, false) != true:
			return "a child's bed is taken (Places.roster)"
	for m in Places.members(w, home):
		if m.bed != null and beds.has(m.bed):
			return "a child's bed isn't someone else's"
	if Children.room_at(w, defs, home):
		return "no room once every bed is taken"
	var old := float(defs.config.chronicle.offspring_chance_per_year)
	defs.config.chronicle.offspring_chance_per_year = 3600.0
	var n0 := Children.count(w)
	Fellowship.births(w, defs)
	defs.config.chronicle.offspring_chance_per_year = old
	if Children.count(w) != n0:
		return "no birth without a bed free"
	if not Children.wants_room(w, defs, home, Places.members(w, home)):
		return "a couple with no room wants it"
	var want: Dictionary = preload("res://sim/systems/priorities.gd")._bed_want(w, defs, area, Places.members(w, home), home)
	if want.is_empty():
		return "Priorities: the beds want counts the children"
	var plans0: int = w.plans.size()
	var plan = Chronicle._hut_plan(w, defs, {"id": home, "area": area}, Places.members(w, home))
	if plan == null or w.plans.size() == plans0 or int(defs.get_def("structures", String(plan.type)).get("capacity", 0)) <= 0:
		return "the day step plans a dwelling for the room (%s)" % [plan.type if plan != null else null]
	print("  %d children filled the beds; the household wants %s (u %.2f) and planned a %s" % [made, want.type, float(want.u), plan.type])
	return ""


# --- 6. coming of age ----------------------------------------------------------------------------

func coming_of_age() -> String:
	var w := _world()
	var pair := _couple(w)
	if pair.is_empty():
		return "no couple"
	var e = _child(w, pair, 17.999)
	var bed0 = e.bed
	var id: int = e.id
	var nm := String(e.name)
	var home := Places.home_id(w, e)
	Sim.run(w, defs, (Clock.day(w.time) + 1) * Clock.DAY + 15 * Clock.MINUTE - w.time)   # (past the night's births job at 00:07)
	var g = w.entities.get(id)
	if g == null or g.kind != "person" or not g.alive:
		return "grown into a person (%s)" % (g.kind if g != null else "gone")
	if String(g.name) != nm or Places.home_id(w, g) != home:
		return "the same one, at the same home"
	if not w.living_people().has(g) or not Places.members(w, home).has(g):
		return "one of the living now"
	if g.inventory.is_empty() or g.hp_max <= 0:
		return "a kit and a build (Peoples.become)"
	if g.ai.has("parents"):
		return "the child's state is gone"
	if bed0 != null and g.bed != bed0:
		return "keeps their bed (%s, was %s)" % [g.bed, bed0]
	if Social.opinion(w, id, pair[0].id) < 30.0 or Social.opinion(w, pair[0].id, id) < 30.0:
		return "parent and child think well of each other once grown"
	if not Social.bonds_of(w, id, "parent").size() >= 2:
		return "still their parents' child"
	if not w.events.any(func(ev): return ev.kind == "came_of_age" and int(ev.who[0]) == id):
		return "came_of_age"
	if Children.count(w) != 0:
		return "no longer a child"
	Sim.run(w, defs, 8 * Clock.HOUR)
	print("  %s at %s: bed %s, traits %s, aim %s" % [g.name, home, g.bed, g.ai.get("traits", []), g.ai.get("aim", "")])
	return _problems(w)


# --- 7. save and load ---------------------------------------------------------------------------

func it_saves_and_loads() -> String:
	var w := _world()
	var pair := _couple(w)
	if pair.is_empty():
		return "no couple"
	_child(w, pair, 0.5)
	_child(w, pair, 6.0)
	_child(w, pair, 15.0)
	Sim.run(w, defs, 600)
	var rt := _round_trip(w)
	if rt != "":
		return rt
	var d := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if Children.count(d.world) != 3:
		return "three children after loading"
	Sim.run(w, defs, 3600)
	Sim.run(d.world, defs, 3600)
	var rt2 := _round_trip(w)   # (the same text, key for key, as the world that went on)
	if _json(d.world) != _json(w):
		var j1 := _json(w)
		var k1 := _json(d.world)
		var at := 0
		while at < mini(j1.length(), k1.length()) and j1[at] == k1[at]:
			at += 1
		return "goes on the same: %s ...%s... against ...%s..." % [_diff(JSON.parse_string(j1), JSON.parse_string(k1)), j1.substr(maxi(0, at - 160), 220), k1.substr(maxi(0, at - 160), 220)]
	return ""


# --- 8. an emptied village's children ------------------------------------------------------------
# (playtest: "handle situations where villages are depopulated but the kids are immortal. maybe they
# migrate to the nearest village. maybe they disappear. maybe both.")

## A village other than the player's with a couple, two children of theirs (siblings), and then
## nobody grown left: [w, village, children].
func _emptied(p_seed := 7) -> Array:
	var w := _world(p_seed)
	var pc = w.pc_entity()
	var bh := ""
	for p in w.map.places:
		if String(p.id) != Places.home_id(w, pc) and Places.members(w, String(p.id)).size() >= 2:
			bh = String(p.id)
			break
	if bh == "":
		return []
	var ms: Array = Places.members(w, bh)
	var pair := [ms[0], ms[1]]
	for e in pair:
		e.born = w.time - 25 * _year()
	if Fellowship.partner_of(w, pair[0]) == null:
		Social.form(w, "partner", pair[0].id, pair[1].id, {}, true)
	var kids := [_child(w, pair, 5.0), _child(w, pair, 0.5)]
	if kids.has(null):
		return []
	for m in Places.members(w, bh).duplicate():
		preload("res://sim/systems/needs.gd").die(w, defs, m, "food")
	return [w, bh, kids]


## Every village but `but` made full: lodgers in every free bed. How many were added.
func _fill_all(w: World, but: String) -> int:
	var n := 0
	for p in w.map.places:
		var pid := String(p.id)
		if pid == but:
			continue
		var area := Places.area(w, pid)
		var k := 0
		while Places.free_beds(w, defs, area) > 0 and k < 40:
			Chronicle._new_adult(w, defs, "Lodger %d" % n, w.time - 30 * _year(), pid)
			n += 1
			k += 1
	return n


func _orphans_news(w: World, at: String) -> bool:
	preload("res://sim/systems/news.gd").hour(w, defs)
	for m in Places.members(w, at):
		for it in m.ai.get("news", []):
			if String(it.k) == "orphans":
				return true
	return false


func an_emptied_village_with_room() -> String:
	var got := _emptied()
	if got.is_empty():
		return "no village with a couple"
	var w: World = got[0]
	var bh: String = got[1]
	var kids: Array = got[2]
	var room := false
	for p in w.map.places:
		if String(p.id) != bh and not Places.members(w, String(p.id)).is_empty() and Places.free_beds(w, defs, Places.area(w, String(p.id))) >= 2:
			room = true
	if not room:
		return "a village with two beds free to start from"
	for i in Children.ALONE_DAYS - 1:
		Children.day(w, defs)
		for c in kids:
			if Places.home_id(w, c) != bh or not c.alive:
				return "left alone %d days before they're taken in (asked about meanwhile, live)" % Children.ALONE_DAYS
	Children.day(w, defs)
	var to := Places.home_id(w, kids[0])
	if to == bh or to == "":
		return "taken in after %d days (%s)" % [Children.ALONE_DAYS, to]
	if Places.home_id(w, kids[1]) != to:
		return "siblings stay together: %s and %s" % [to, Places.home_id(w, kids[1])]
	if Places.members(w, to).is_empty():
		return "by a village with people"
	for c in kids:
		if not c.alive or c.kind != "child" or c.bed == null or not Places.area(w, to).has_point(c.bed):
			return "each in a bed of their own there (%s)" % [c.bed]
		if Children.foster_of(c).is_empty():
			return "fostered"
	var ev: Array = w.events.filter(func(x): return x.kind == "orphans")
	if ev.size() != 1 or String(ev[0].data.place) != to or ev[0].data.children.size() != 2:
		return "one event for both: %s" % [ev]
	var words := EventText.sentence(ev[0], w, defs)
	if not words.contains("taken in at"):
		return "the words: %s" % words
	if not _orphans_news(w, to):
		return "the news is known where they went"
	print("  %s taken in at %s, together, a bed each" % [", ".join(PackedStringArray(kids.map(func(c): return String(c.name)))), to])
	return _problems(w)


## 0.99 (playtest: "the two broadham kids are now living in isolation but as head I didn't get asked
## if I wanted to take them in"): when the player's household is the one with room, the player is
## asked about the children together, and they wait for the answer; a yes takes in both, a no sends
## them on elsewhere (or away with kin).
## An emptied village whose children only the player's household has room for (two beds freed there).
func _emptied_but_home() -> Array:
	var got := _emptied()
	if got.is_empty():
		return []
	var w: World = got[0]
	var bh: String = got[1]
	var kids: Array = got[2]
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var area := Places.area(w, home)
	var spot := Vector2i(-1, -1)
	for y in range(area.position.y - 4, area.end.y + 4):
		for x in range(area.position.x - 4, area.end.x + 4):
			if spot.x < 0 and load("res://sim/systems/building.gd").placement_problem(w, defs, "hut", Vector2i(x, y)) == "":
				spot = Vector2i(x, y)
	if spot.x >= 0 and Places.free_beds(w, defs, area) < 2:
		w.add_structure(defs, "hut", spot)
	if Places.free_beds(w, defs, Places.area(w, home)) < 2:
		return []
	_fill_all(w, bh)
	# (_fill_all filled the player's home too: free two beds there again)
	for m in Places.members(w, home).duplicate():
		if m.id != pc.id and String(m.name).begins_with("Lodger") and Places.free_beds(w, defs, Places.area(w, home)) < 2:
			m.alive = false
			m.bed = null
	w.touch_bonds()
	if Places.free_beds(w, defs, Places.area(w, home)) < 2:
		return []
	return [w, bh, kids]


func an_emptied_village_asks_the_player() -> String:
	var got := _emptied_but_home()
	if got.is_empty():
		return "an emptied village, and room only at the player's home"
	var w: World = got[0]
	var bh: String = got[1]
	var kids: Array = got[2]
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var Asks = load("res://sim/systems/asks.gd")
	var st: Dictionary = Asks.state(w)
	st.b = 200
	st.at = -100 * Clock.HOUR
	for i in Children.ALONE_DAYS + 2:
		Children.day(w, defs)
		for c in kids:
			if Places.home_id(w, c) == home:
				return "taken into the player's household without asking (day %d)" % i
	var p = pc.ai.get("petition")
	if not p is Dictionary or String(p.get("need", "")) != "orphan" or int(p.get("n", 0)) != 2:
		return "the player asked about both together: %s" % [p]
	for c in kids:
		if Places.home_id(w, c) != bh:
			return "they wait at home for the answer (%s)" % Places.home_id(w, c)
	load("res://sim/systems/petitions.gd").answer(w, defs, "take")
	for c in kids:
		if Places.home_id(w, c) != home:
			return "a yes takes them both in (%s)" % Places.home_id(w, c)
	print("  asked about %s together; a yes took both in" % String(p.child))
	return _problems(w)


func an_emptied_village_the_player_turns_down() -> String:
	var got := _emptied_but_home()
	if got.is_empty():
		return "an emptied village, and room only at the player's home"
	var w: World = got[0]
	var bh: String = got[1]
	var kids: Array = got[2]
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var Asks = load("res://sim/systems/asks.gd")
	var st: Dictionary = Asks.state(w)
	st.b = 200
	st.at = -100 * Clock.HOUR
	var asked := false
	for i in 12:
		Children.day(w, defs)
		var p = pc.ai.get("petition")
		if p is Dictionary and String(p.get("need", "")) == "orphan":
			asked = true
			load("res://sim/systems/petitions.gd").answer(w, defs, "no")
		var gone := true
		for c in kids:
			if Places.home_id(w, c) == bh and c.alive:
				gone = false
		if gone:
			break
	if not asked:
		return "the player was asked first"
	for c in kids:
		if Places.home_id(w, c) == home:
			return "a no is kept: not taken in at home"
		if c.alive and Places.home_id(w, c) == bh:
			return "after a no they're taken in elsewhere or by kin (asked %s)" % asked
	if kids[0].alive and kids[1].alive and Places.home_id(w, kids[0]) != Places.home_id(w, kids[1]):
		return "siblings together"
	print("  asked %s; turned down, they went to %s" % [asked, Places.home_id(w, kids[0]) if kids[0].alive else "kin"])
	return _problems(w)


func an_emptied_village_with_no_room() -> String:
	var got := _emptied()
	if got.is_empty():
		return "no village with a couple"
	var w: World = got[0]
	var bh: String = got[1]
	var kids: Array = got[2]
	_fill_all(w, bh)
	var n0 := Children.count(w)
	w.skipping = true   # (in a skip: at once)
	Children.day(w, defs)
	w.skipping = false
	for c in kids:
		if c.alive or c.cause != "left" or c.pos != null or c.bed != null or String(c.ai.get("left", {}).get("to", "")) != "kin":
			return "taken away beyond the map by kin (%s %s)" % [c.alive, c.cause]
		if Places.home_id(w, c) != "":
			return "no home left in the world"
	if Children.count(w) != n0 - 2:
		return "no longer counted (%d -> %d)" % [n0, Children.count(w)]
	var ev: Array = w.events.filter(func(x): return x.kind == "orphans")
	if ev.size() != 1 or int(ev[0].data.get("far", 0)) != 1:
		return "an event: %s" % [ev]
	var near := String(ev[0].data.get("near", ""))
	if near == "" or not _orphans_news(w, near):
		return "the nearest village hears of it (%s)" % near
	print("  no bed free anywhere: %d taken away by kin beyond the hills: %s" % [kids.size(), EventText.sentence(ev[0], w, defs)])
	return _problems(w)


## The player's own household emptied (the player dead, a new character elsewhere): the same.
func the_players_household_emptied() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var pair := _couple(w)
	if pair.is_empty():
		return "no couple"
	var c = _child(w, pair, 3.0)
	for m in Places.members(w, home).duplicate():
		if m.id != pc.id:
			preload("res://sim/systems/needs.gd").die(w, defs, m, "food")
	pc.alive = false   # (the player's death as the screen leaves it: the world goes on with an heir)
	w._home_cache = {}
	if not Places.members(w, home).is_empty():
		return "nobody grown left at the player's home"
	for i in Children.ALONE_DAYS:
		Children.day(w, defs)
	var to := Places.home_id(w, c)
	if c.alive and (to == home or to == "" or Places.members(w, to).is_empty()):
		return "never left alone at the player's emptied home (%s)" % to
	if not c.alive and c.cause != "left":
		return "taken in, or away by kin"
	print("  the player's household emptied: %s %s" % [c.name, ("taken in at " + to) if c.alive else "taken away by kin"])
	return ""


# --- 9. never asked or led alone ----------------------------------------------------------------

func never_asked_or_led_alone() -> String:
	var w := _world()
	var pair := _couple(w)
	if pair.is_empty():
		return "no couple"
	var e = _child(w, pair, 8.0)
	e.needs["food"] = 10.0
	e.ai["hungry"] = 2
	for c in Sight.cases(w, defs, null):
		if int(c.get("who", -1)) == e.id or int(c.get("id", -1)) == e.id:
			return "a child is no case of need of their own (their household's)"
	var cs: Array = Sight.cases(w, defs, null)
	if not cs.is_empty():
		for c in Asks.candidates(w, defs, pair[0], cs[0]):
			var who = c[0] if c is Array else c
			if who is Object and who.id == e.id:
				return "a child is never asked"
	for i in 1:
		Sim.run(w, defs, Clock.DAY)
		for ev in w.events:
			if ev.kind in ["asked_help", "hired", "petition", "joined_band", "drafted"] and ev.get("who", []).has(e.id):
				return "a child in %s" % ev.kind
	if e.action != null:
		return "a child takes no action"
	return _problems(w)


func they_go_with_their_parents() -> String:
	var w := _world()
	var pair := _couple(w)
	if pair.is_empty():
		return "no couple"
	var e = _child(w, pair, 4.0)
	var home := Places.home_id(w, pair[0])
	var people: Array = Places.members(w, home)
	var group: Dictionary = Exodus.form_group(w, defs, pair[0], people)
	if group.is_empty():
		# (the household too small to leave anyone: then the rule is checked by hand)
		Exodus.rehome(w, defs, pair[0], "brackenford")
		Exodus.rehome(w, defs, pair[1], "brackenford")
		Children.day(w, defs)
		if Places.home_id(w, e) != "brackenford":
			return "a child follows their parents who moved (%s)" % Places.home_id(w, e)
		return _problems(w)
	if not group.children.has(e):
		return "the child goes with the group"
	return ""


# --- 10. the cost --------------------------------------------------------------------------------

func the_cost() -> String:
	var w := _world()
	var pair := _couple(w)
	if pair.is_empty():
		return "no couple"
	for i in 20:
		_child(w, pair, float(i % 17) + 0.3)
	Sim.run(w, defs, 60)
	var n := Children.count(w)
	# Live: the step's own lap for them (Sim.PROF "children"), over two game hours at home by day.
	var t := Clock.day(w.time) * Clock.DAY + 10 * Clock.HOUR + Clock.DAY
	Sim.run(w, defs, t - w.time)
	Sim.profiling = true
	Sim.PROF = {}
	var t0 := Time.get_ticks_usec()
	Sim.run(w, defs, 2 * Clock.HOUR)
	var all_us := Time.get_ticks_usec() - t0
	Sim.profiling = false
	var near := Children.all(w).filter(func(c): return c.tier == 1).size()
	var per_minute := float(Sim.PROF.get("children", 0)) / 120.0 / float(n)
	var bubble := w.bubble().filter(func(e): return e.kind == "person").size()
	var person_minute := float(all_us - int(Sim.PROF.get("children", 0))) / 120.0 / maxf(1.0, float(bubble))
	t0 = Time.get_ticks_usec()
	for i in 20:
		Children.day(w, defs)
	var per_day := float(Time.get_ticks_usec() - t0) / 20.0 / float(n)
	print("  %d children (%d in sight): %.1f µs a child a game minute; the rest of the step %.0f µs a grown person in the bubble a minute; %.1f µs a child a day" % [n, near, per_minute, person_minute, per_day])
	if per_minute > 25.0:
		return "a child's minute under 25 µs (%.1f)" % per_minute
	if per_day > 400.0:
		return "a child's day under 0.4 ms (%.1f)" % per_day
	return ""


# --- 11. births live ----------------------------------------------------------------------------

func births_live() -> String:
	var w := _world()
	var pair := _couple(w)
	if pair.is_empty():
		return "no couple"
	var old := float(defs.config.chronicle.offspring_chance_per_year)
	defs.config.chronicle.offspring_chance_per_year = 60.0 * 60.0   # (every day, for the check)
	Fellowship.births(w, defs)
	defs.config.chronicle.offspring_chance_per_year = old
	if Children.count(w) < 1:
		return "a couple at home has a child with no free bed asked"
	var got = Children.all(w)[0]
	if Places.home_id(w, got) != Places.home_id(w, pair[0]):
		return "at their home"
	Fellowship.births(w, defs)
	if Children.of_home(w, Places.home_id(w, pair[0])).filter(func(c): return Children.parents_of(c).has(int(pair[0].id))).size() != 1:
		return "spacing: not two in a year"
	return _problems(w)


# --- 12. an old world --------------------------------------------------------------------------

func an_old_world() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no world given: --playtest)")
		return ""
	var doc = JSON.parse_string(FileAccess.get_file_as_string(playtest))
	var pending_then := 0
	if doc is Dictionary:
		var wd = doc.get("world", doc)
		pending_then = (wd.get("pending", []) as Array).size() if wd is Dictionary else 0
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return "can't read " + playtest
	var w: World = r.world
	w._defs = defs
	var n := Children.count(w)
	print("  %s, day %d: %d raised away, now %d children at home, %d still pending" % [playtest.get_file(), w.time / 86400, pending_then, n, w.pending.size()])
	if pending_then > 0 and n == 0:
		return "the children raised away come home"
	if n + w.pending.size() != pending_then:
		return "every child accounted for (%d + %d against %d)" % [n, w.pending.size(), pending_then]
	for c in Children.all(w):
		if Children.parents_of(c).is_empty() or Social.bonds_of(w, c.id, "home").is_empty():
			return "%s has parents and a home" % c.name
		if Children.years(w, defs, c) < 0.0 or Children.years(w, defs, c) >= 18.0:
			return "%s aged from their birth" % c.name
	var stages := {}
	for c in Children.all(w):
		var st := Children.stage(w, defs, c)
		stages[st] = int(stages.get(st, 0)) + 1
	print("  stages: %s" % [stages])
	var had := Array(Invariants.check(w, defs))
	if not had.is_empty():
		print("  the world as it came: %s" % [had])
	var rt := _round_trip(w)
	if rt != "":
		return "the old world round-trips: " + rt
	Sim.run(w, defs, Clock.DAY)
	var now := Array(Invariants.check(w, defs)).filter(func(p): return not had.has(p))
	if not now.is_empty():
		return "a day on: %s" % [now]
	return ""


# --- census (only with --only census) ------------------------------------------------------------

func census() -> String:
	var runs := []
	runs.append(["fresh seed 7", _world(7)])
	if playtest != "" and FileAccess.file_exists(playtest):
		var r := Store.read_world_file(playtest, defs)
		if r.world != null:
			r.world._defs = defs
			runs.append(["playtest", r.world])
	for run in runs:
		var w: World = run[1]
		Skip.begin(w, defs)
		var line := "  %s: alive %d, children %d" % [run[0], w.living_people().size(), Children.count(w)]
		var t0 := Time.get_ticks_msec()
		for y in 10:
			var couples := 0
			for b in w.bonds:
				if b.type == "partner" and w.entities.has(int(b.a)) and w.entities[int(b.a)].alive and w.entities.has(int(b.b)) and w.entities[int(b.b)].alive:
					couples += 1
			var seen := {}
			var ystart := w.time
			var why := {"eligible": 0, "no_room": 0, "age_or_spacing": 0, "apart": 0}
			Skip.run(w, defs, Clock.year_days(defs.config.calendar), func(_d = 0):
				for c in Children.all(w):
					if int(c.born) >= ystart:
						seen[c.id] = true
				for b in w.bonds:   # (couple-days: what holds each back)
					if b.type != "partner":
						continue
					var pa = w.entities.get(int(b.a))
					var pb = w.entities.get(int(b.b))
					if pa == null or pb == null or not pa.alive or not pb.alive:
						continue
					var h := Places.home_id(w, pa)
					if h != Places.home_id(w, pb) or not Children.can_raise_at(w, h):
						why.apart += 1
					elif Children.chance_per_day(w, defs, pa, pb, 1.0) <= 0.0:
						why.age_or_spacing += 1
					elif not Children.room_at(w, defs, h):
						why.no_room += 1
					else:
						why.eligible += 1)
			var born := seen.size()
			print("  %s year %d: alive %d, children %d, couples %d, born %d (%.2f a couple); couple-days %s" % [run[0], y + 1, w.living_people().size(), Children.count(w), couples, born,
					float(born) / maxf(1.0, float(couples)), why])
		print(line + " -> alive %d, children %d after ten years (%.0f s)" % [w.living_people().size(), Children.count(w), (Time.get_ticks_msec() - t0) / 1000.0])
	return ""
