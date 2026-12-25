extends SceneTree
## 0.85: founding together, stepping down, bands' ground (sim/systems/strikeout.gd, trouble.gd,
## places.gd `band_ground`, view/borders.gd `bands_shown`).
##  - fair founding: a wildling band camped beside the player's Strike Out spot is one village with
##    it: its camp's buildings and its people are in the reckoning (the draw counts them all); while
##    the player would head it they found it by the card, the band ended, everyone a founder at home
##    there; while one of the band would head it (by standing), the card isn't raised, the band's
##    own founder decides on a night's chance and the player is asked to join or stay (0.90: a
##    petition; these scenarios join, check_witch090 stays and lapses); the band then doesn't settle on its own;
##  - the offer passes on: the player who'd head it says "Not yet", and the next founder by standing
##    founds it and heads it, the player among its people;
##  - stepping down: the player as head steps down (command `step_down`); the village's next by
##    standing heads it and stays head; refused for one who doesn't head; an NPC head steps down
##    only with a reason (old, frail, the draw falling, a better-regarded housemate) and rarely;
##  - a band's ground: its camp grown by the outskirts (`Places.band_ground`), drawn once its camp
##    is seen, and never grows.
## tests/test_found085.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_found085.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Strike := preload("res://sim/systems/strikeout.gd")
const Places := preload("res://sim/systems/places.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Bands := preload("res://sim/systems/bands.gd")
const Social := preload("res://sim/systems/social.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Far := preload("res://sim/systems/far.gd")
const History := preload("res://sim/systems/history.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Borders := preload("res://view/borders.gd")
const EventText := preload("res://view/event_text.gd")
const Duel := preload("res://tools/duel_lib.gd")
const UTC := "2026-12-12T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["a_band_beside_is_one_village_with_the_spot", "the_player_heads_it_and_founds_it_with_the_band",
			"a_band_member_heads_it_and_founds_it", "not_yet_passes_the_offer_on", "the_player_steps_down",
			"npc_heads_step_down_rarely_with_a_reason", "a_bands_ground_is_drawn_and_never_grows",
			"the_band_founds_it_with_the_player_away"]:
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

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	Sim.run(w, defs, 60)
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _room(w: World, p: Vector2i, size: Vector2i) -> bool:
	for dy in size.y:
		for dx in size.x:
			var q := p + Vector2i(dx, dy)
			if not w.map.in_bounds(q) or not w.map.walkable(q) or w.structure_at(q) != null or w.map.has_tag(q, "water"):
				return false
	return true


func _go(w: World, at: Vector2i) -> void:
	var pc = w.pc_entity()
	pc.action = null
	pc.pos = at
	preload("res://sim/systems/tiers.gd").update(w, defs)


## A founder's lot (hut, fire, field, ten days' food) at a site past every village, with room for a
## band's camp beside it (`camp` the camp's centre) and the whole lot clear of every village. [lot, camp].
func _site(w: World) -> Array:
	var pc = w.pc_entity()
	var home := Places.area(w, Places.home_id(w, pc)).get_center()
	var cands := []
	for y in range(6, int(w.map.height) - 24, 3):
		for x in range(6, int(w.map.width) - 16, 3):
			var p := Vector2i(x, y)
			if Strike.place_refusal(w, defs, pc, p + Vector2i(2, 2), Rect2i(p, Vector2i(10, 18)).grow(16)) != "":   # (clear of a village's ground as it grows over what its household builds)
				continue
			cands.append([(Vector2(p) - Vector2(home)).length(), p])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	var tries := 0
	for c in cands:
		var p: Vector2i = c[1]
		if not _room(w, p, Vector2i(10, 8)) or not _room(w, p + Vector2i(2, 10), Vector2i(6, 6)):
			continue
		tries += 1
		if tries > 40:
			break
		if not Pathing.find(w.map, pc.pos, p + Vector2i(1, 4)).is_empty():
			return [p, p + Vector2i(5, 13)]
	return [Vector2i(-1, -1), Vector2i(-1, -1)]


func _lot(w: World, p: Vector2i) -> Vector2i:
	var hut := w.add_structure(defs, "hut", p, 8.0)
	w.add_structure(defs, "campfire", p + Vector2i(4, 1), 8.0)
	w.add_structure(defs, "field", p + Vector2i(0, 4))
	var q := ceili(10.0 * Raids.per_day_food(defs) / float(defs.get_def("items", "dried_meat").properties.nutrition))
	Inventory.add(hut.storage, "dried_meat", q)
	w.ledger_change("dried_meat", q)
	_go(w, p + Vector2i(1, 1))
	return p + Vector2i(1, 1)


## A band of `n` camped at `at` (its lean-to and fire), fed.
func _band(w: World, at: Vector2i, n: int):
	var from := "eastmere"
	var party := []
	var start: Vector2i = Places.area(w, from).get_center()
	for i in n:
		var e = Duel.person(w, defs, "Rover%d" % (w.new_id() % 1000), start, [], "defensive", "melee", {"strength": 12})
		e.ai["wandering"] = {"since": w.time, "from": from}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return null
	var g = Groups.group_of(w, party[0])
	Groups.relocate(w, defs, g, at)
	for e in party:
		e.t2["fed"] = true
		Inventory.add(e.inventory, "dried_meat", 10)
		w.ledger_change("dried_meat", 10)
	return g


func _sleep(w: World) -> void:
	var pc = w.pc_entity()
	pc.needs["rest"] = 30.0
	Commands.apply(w, defs, {"type": "sleep"})


## Who among `people` others think of: `like` how the band thinks of the player, `close` of each other.
func _regard(w: World, people: Array, like: float, close: float) -> void:
	var pc = w.pc_entity()
	for a in people:
		Social.shift(w, a.id, pc.id, like - Social.opinion(w, a.id, pc.id))
		Social.shift(w, pc.id, a.id, 10.0 - Social.opinion(w, pc.id, a.id))
		for b in people:
			if a != b:
				Social.shift(w, a.id, b.id, close - Social.opinion(w, a.id, b.id))


## A world with the lot slept at and a band of three camped beside it. [w, g, people, at] or [w, null...].
func _beside(like: float, close: float) -> Array:
	var w := _world()
	var s := _site(w)
	if (s[0] as Vector2i).x < 0:
		return [w, null, [], Vector2i(-1, -1)]
	var at := _lot(w, s[0])
	var g = _band(w, s[1], 3)
	if g == null:
		return [w, null, [], at]
	var people: Array = Groups.members(w, g)
	_regard(w, people, like, close)
	var yr := Clock.year_seconds(defs.config.calendar)
	w.pc_entity().born = w.time - 25 * yr   # (grown: the head is chosen among the grown)
	_go(w, at)
	var st: Dictionary = Strike._st(w.pc_entity())   # (the night slept there: the spot; each test wakes the player itself)
	st["x"] = at.x
	st["y"] = at.y
	return [w, g, people, at]


func _standings(w: World, r: Dictionary) -> String:
	var out := PackedStringArray()
	for e in r.folk:
		out.append("%s(%d) %.1f" % [e.name, e.id, Groups.standing(w, e.id, r.folk)])
	return ", ".join(out)


## A day on, the player waking at the spot again.
func _next_morning(w: World) -> void:
	var pc = w.pc_entity()
	pc.action = null
	w.time += 86400
	Strike.woke(w, defs, pc)


# --- fair founding --------------------------------------------------------------------------------

func a_band_beside_is_one_village_with_the_spot() -> String:
	var b := _beside(40.0, 20.0)
	var w: World = b[0]
	var g = b[1]
	if g == null:
		return "no site and band"
	var pc = w.pc_entity()
	var r: Dictionary = Strike.reckon(w, defs, pc)
	if int(r.band) != g.id:
		return "the band camped beside isn't in the reckoning (band %d, camp %s, spot %s, rect %s)" % [int(r.band), g.pos, r.at, r.rect]
	for e in b[2]:
		if not r.folk.has(e):
			return "%s of the band isn't among the founders" % e.name
	var camp: Array = Strike.camp_structures(w, defs, g)
	if camp.is_empty():
		return "the band's camp has no buildings"
	for st in camp:
		if not r.ground.has(st):
			return "the camp's %s isn't in the ground" % st.type
		if not (r.rect as Rect2i).has_point(Vector2i(int(st.pos[0]), int(st.pos[1]))):
			return "the camp's %s is outside the new village's ground" % st.type
	# the draw counts the whole: more than the spot alone (the band moved far off)
	var alone_folk := Strike.folk(w, defs, pc, Strike.ground(w, defs, r.at))
	if alone_folk.size() != 1 or r.folk.size() != 4:
		return "folk: %d alone, %d together" % [alone_folk.size(), r.folk.size()]
	if float(r.parts[0]) < 4.0 * Culture.PER_HEAD:   # (moving the band off would leave its lean-to in the spot's ground: its sleepers counted that way)
		return "the draw's people count %s, not all four founders" % r.parts[0]
	# the band doesn't settle on its own beside the player's ground
	var bs: Dictionary = Bands.state(g)
	bs["c"] = [int(g.pos.x), int(g.pos.y), Clock.day(w.time) - Strike.BAND_CAMPED_DAYS - 1]
	var why: String = Strike.band_refusal(w, defs, g, b[2])
	if why != "beside the player's ground":
		return "the band would settle apart: %s" % why
	return ""


func the_player_heads_it_and_founds_it_with_the_band() -> String:
	var b := _beside(60.0, 0.0)
	var w: World = b[0]
	var g = b[1]
	if g == null:
		return "no site and band"
	var pc = w.pc_entity()
	var r: Dictionary = Strike.reckon(w, defs, pc)
	if int(r.head) != pc.id:
		return "the band thinks well of the player and not of each other, but %d would head it: %s" % [int(r.head), _standings(w, r)]
	var why := Strike.refusal(w, defs, pc, r)
	if why != "":
		return "refused: %s (draw %d)" % [why, int(r.draw)]
	Strike.woke(w, defs, pc)
	if not Strike.asking(pc):
		return "the card wasn't raised on waking"
	var before := w.map.places.size()
	why = Commands.apply(w, defs, {"type": "found_village", "name": "Fairholm"})
	if why != "":
		return "found_village: %s" % why
	if w.map.places.size() != before + 1:
		return "no new place"
	var pid := Places.home_id(w, pc)
	if Trouble.decider(w, defs, pid) != pc:
		return "the player doesn't head it"
	if g.alive:
		return "the band is still a band"
	for e in b[2]:
		if Places.home_id(w, e) != pid:
			return "%s doesn't live there (%s)" % [e.name, Places.home_id(w, e)]
		if e.ai.has("wandering"):
			return "%s still wanders" % e.name
	for st in r.ground:
		if not Places.area(w, pid).has_point(Vector2i(int(st.pos[0]), int(st.pos[1]))):
			return "the %s at %s isn't the village's" % [st.type, st.pos]
	var ev: Array = w.events.filter(func(x): return x.kind == "founded_village")
	if ev.is_empty() or int(ev[-1].who[0]) != pc.id or ev[-1].who.size() != 4 or String(ev[-1].data.get("band", "")) == "":
		return "founded_village: %s" % [ev[-1] if not ev.is_empty() else "none"]
	if not w.events.any(func(x): return x.kind == "disbanded" and String(x.data.get("why", "")) == "settled"):
		return "the band didn't end settled"
	if not EventText.told(ev[-1], w, defs).contains("together with"):
		return "the words: %s" % EventText.told(ev[-1], w, defs)
	Sim.run(w, defs, 6 * 60)
	return _problems(w)


## 0.90: a village someone else founds asks the player to join or stay (a petition); this joins.
func _join(w: World) -> String:
	var p := Petitions.pending(w)
	if String(p.get("kind", "")) != "join":
		return "no join-or-stay petition after the band founded it: %s" % [p]
	var why := Commands.apply(w, defs, {"type": "petition", "choice": "join"})
	return "" if why == "" else "joining refused: %s" % why


func a_band_member_heads_it_and_founds_it() -> String:
	var b := _beside(-10.0, 60.0)
	var w: World = b[0]
	var g = b[1]
	if g == null:
		return "no site and band"
	var pc = w.pc_entity()
	var r: Dictionary = Strike.reckon(w, defs, pc)
	if int(r.head) == pc.id or int(r.head) < 0:
		return "the band holds the player low and each other high, but the player would head it"
	var head = w.entities[int(r.head)]
	if Strike.refusal(w, defs, pc, r) == "" or not Strike.refusal(w, defs, pc, r).contains(head.name):
		return "the player's card isn't refused for %s: %s" % [head.name, Strike.refusal(w, defs, pc, r)]
	if Strike.asking(pc):
		return "the card was raised for the player"
	var pid := ""
	for i in 30:
		if g.alive:
			_next_morning(w)
		else:
			break
	if g.alive:
		return "the band's founder never decided in 30 mornings"
	var ev: Array = w.events.filter(func(x): return x.kind == "founded_village")
	if ev.is_empty() or int(ev[-1].who[0]) != head.id or ev[-1].who.has(pc.id):
		return "founded_village (the player not yet among them): %s" % [ev[-1] if not ev.is_empty() else "none"]
	var joined := _join(w)   # 0.90: asked to join or stay; joining makes it home
	if joined != "":
		return joined
	pid = Places.home_id(w, pc)
	if not w.place_ids.has(pid) or Places.is_group_home(pid):
		return "the player has no village home: %s" % pid
	if Trouble.decider(w, defs, pid) != head:
		return "%s doesn't head it" % head.name
	if Strike.asking(pc):
		return "the card is up after someone else founded it"
	Sim.run(w, defs, 6 * 60)
	return _problems(w)


func not_yet_passes_the_offer_on() -> String:
	var b := _beside(60.0, 30.0)
	var w: World = b[0]
	var g = b[1]
	if g == null:
		return "no site and band"
	var pc = w.pc_entity()
	var r: Dictionary = Strike.reckon(w, defs, pc)
	if int(r.head) != pc.id or int(r.next) < 0:
		return "head %d next %d: %s" % [int(r.head), int(r.next), _standings(w, r)]
	if Strike.offered(w, pc, r) != pc.id:
		return "offered to %d before the player declined" % Strike.offered(w, pc, r)
	Commands.apply(w, defs, {"type": "found_village", "not_yet": true})
	r = Strike.reckon(w, defs, pc)
	var nxt := int(r.next)
	if Strike.offered(w, pc, r) != nxt:
		return "after Not yet, offered to %d, not the next (%d)" % [Strike.offered(w, pc, r), nxt]
	for i in 30:
		if g.alive:
			_next_morning(w)
			if g.alive and Strike.offered(w, pc, Strike.reckon(w, defs, pc)) == pc.id:   # (a week of the band's nights all missed: the card comes back; the player says Not yet again)
				Commands.apply(w, defs, {"type": "found_village", "not_yet": true})
	if g.alive:
		return "nobody founded it in 30 mornings after the player's Not yet"
	var joined := _join(w)   # 0.90
	if joined != "":
		return joined
	var pid := Places.home_id(w, pc)
	var head = Trouble.decider(w, defs, pid)
	if head == null or head.id != nxt:
		return "the next by standing (%d) doesn't head it: %s" % [nxt, head.id if head != null else -1]
	if Strike.asking(pc):
		return "the card came back"
	return _problems(w)


## 0.87 (playtest: "let the band found it without me sleeping there"): after the player's Not yet,
## the player gone off (not sleeping there), the band's own day founds it, the player a founder.
func the_band_founds_it_with_the_player_away() -> String:
	var b := _beside(60.0, 30.0)
	var w: World = b[0]
	var g = b[1]
	if g == null:
		return "no site and band"
	var pc = w.pc_entity()
	Commands.apply(w, defs, {"type": "found_village", "not_yet": true})
	var r: Dictionary = Strike.reckon(w, defs, pc)
	var nxt := Strike.offered(w, pc, r)
	if nxt < 0 or nxt == pc.id:
		return "the offer didn't pass on (%d)" % nxt
	# 0.87 (playtest: pigs led from the old home to the band's pen "should convert"): an animal of the
	# player's old home on the new ground goes with the village; one left at the old home stays
	var old_home := Places.home_id(w, pc)
	var led = Livestock.keep(w, defs, "goat", old_home, Vector2i(b[3]) + Vector2i(1, 1), 2)
	var stayed = Livestock.keep(w, defs, "goat", old_home, Places.area(w, old_home).get_center(), 2)
	pc.pos = Vector2i(b[3]) + Vector2i(60, 0) if w.map.walkable(Vector2i(b[3]) + Vector2i(60, 0)) else pc.pos   # (away: never waking there)
	for i in 30:
		if not g.alive:
			break
		w.time += 86400
		Strike.joint_day(w, defs, g)
		if g.alive and Strike.offered(w, pc, Strike.reckon(w, defs, pc, Vector2i(b[3]))) == pc.id:   # (as above: the offer back after a week's missed nights, passed on again)
			Commands.apply(w, defs, {"type": "found_village", "not_yet": true})
	if g.alive:
		return "the band didn't found it in 30 days with the player away"
	var joined := _join(w)   # 0.90: asked to join or stay; joining brings what was led onto the ground
	if joined != "":
		return joined
	var pid := Places.home_id(w, pc)
	var head = Trouble.decider(w, defs, pid)
	if head == null or head.id != nxt:
		return "the next by standing (%d) doesn't head it: %s" % [nxt, head.id if head != null else -1]
	if not w.place_ids.has(pid) or pid == "":
		return "the player isn't among its founders (home '%s')" % pid
	if Livestock.place_of(w, led) != pid:
		return "the goat led onto the new ground stayed %s's (%s)" % [old_home, Livestock.place_of(w, led)]
	if Livestock.place_of(w, stayed) != old_home:
		return "the goat at the old home went too (%s)" % Livestock.place_of(w, stayed)
	# and a band far from the player's spot never founds it through this
	var b2 := _beside(60.0, 30.0)
	var g2 = b2[1]
	var st2: Dictionary = Strike._st(b2[0].pc_entity())
	st2["x"] = 5
	st2["y"] = 5
	for i in 30:
		b2[0].time += 86400
		if Strike.joint_day(b2[0], defs, g2):
			return "a band founded with a spot it isn't beside"
	return _problems(w)


# --- stepping down --------------------------------------------------------------------------------

func the_player_steps_down() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var people: Array = Places.members(w, home).filter(func(m): return m.kind == "person" and m.alive)
	if people.size() < 2:
		return "no one else at home"
	w.entities[int(w.place_ids[home])].ai["head"] = pc.id
	if Trouble.decider(w, defs, home) != pc:
		return "the player doesn't head home"
	var nxt = Trouble.successor(w, defs, home, pc)
	if nxt == null or nxt == pc:
		return "no successor"
	var why: String = Commands.apply(w, defs, {"type": "step_down"})
	if why != "":
		return "step_down: %s" % why
	if Trouble.decider(w, defs, home) != nxt:
		return "%s doesn't head it after" % nxt.name
	Sim.run(w, defs, 26 * 60)   # (a day's turn: the head stays chosen)
	if Trouble.decider(w, defs, home) == pc:
		return "the player heads it again a day on"
	var ev: Array = w.events.filter(func(x): return x.kind == "stepped_down")
	if ev.is_empty() or int(ev[0].who[0]) != pc.id:
		return "no stepped_down event"
	if not History.keeps(w, ev[0]):
		return "not in the history"
	if Commands.apply(w, defs, {"type": "step_down"}) == "":
		return "stepped down again, not heading it"
	return _problems(w)


func npc_heads_step_down_rarely_with_a_reason() -> String:
	var w := _world()
	var pid := ""
	var head = null
	for pl in w.map.places:
		var id := String(pl.id)
		if id == Places.home_id(w, w.pc_entity()):
			continue
		var h = Trouble.decider(w, defs, id)
		if h != null and h.id == w.pc:
			continue
		if h != null and Places.members(w, id).size() >= 2:
			pid = id
			head = h
			break
	if head == null:
		return "no NPC-headed village"
	var pe = w.entities[int(w.place_ids[pid])]
	var yr := Clock.year_seconds(defs.config.calendar)
	var born: int = head.born
	var t0: int = w.time
	# young and well, nobody better thought of, the draw steady: never
	head.born = w.time - 30 * yr
	var pe_c: Dictionary = pe.ai.get(Culture.KEY, {})
	if not pe_c.is_empty():
		pe_c["w"] = int(pe_c.get("d", 0))
	var why := Trouble.step_down_why(w, defs, pid, head)
	var calm := 0
	if why == "":
		for d in 400:
			w.time = t0 + d * 86400
			pe.ai["head"] = head.id
			if Trouble.maybe_step_down(w, defs, pid, head):
				calm += 1
		if calm > 0:
			return "a young, well head with no reason stood down %d times in 400 days" % calm
	# old: rarely
	head.born = t0 - 70 * yr
	if Trouble.step_down_why(w, defs, pid, head) != "old":
		return "a head of 70 has no reason: %s" % Trouble.step_down_why(w, defs, pid, head)
	var n := 0
	for d in 1000:
		w.time = t0 + d * 86400
		pe.ai["head"] = head.id
		if Trouble.maybe_step_down(w, defs, pid, head):
			n += 1
	w.time = t0
	head.born = born
	pe.ai["head"] = head.id
	if n < 2 or n > 30:
		return "an old head stood down %d times in 1000 days (want a rare few)" % n
	var ev: Array = w.events.filter(func(x): return x.kind == "stepped_down")
	if ev.is_empty() or String(ev[-1].data.get("why", "")) != "old" or not EventText.told(ev[-1], w, defs).contains("stood down"):   # (0.99's text review: the line no longer gives the reason)
		return "the event: %s" % [ev[-1] if not ev.is_empty() else "none"]
	return ""


# --- a band's ground ------------------------------------------------------------------------------

func a_bands_ground_is_drawn_and_never_grows() -> String:
	var w := _world()
	var s := _site(w)
	if (s[1] as Vector2i).x < 0:
		return "no site"
	var g = _band(w, s[1], 3)
	if g == null:
		return "no band"
	var want := Places.camp_rect(g).grow(Places.OUTSKIRTS)
	if Places.band_ground(g) != want:
		return "band_ground %s, want %s" % [Places.band_ground(g), want]
	var shown := Borders.bands_shown(w, defs)
	if shown.any(func(p): return p.id == Places.GROUP_HOME + str(g.id)) and not Explore.seen(w, defs, g.pos):
		return "drawn before its camp was seen"
	Explore.reveal(w, defs, g.pos, 4)
	shown = Borders.bands_shown(w, defs)
	var mine: Array = shown.filter(func(p): return p.id == Places.GROUP_HOME + str(g.id))
	if mine.size() != 1 or mine[0].border != want or not bool(mine[0].band):
		return "bands_shown: %s" % [shown]
	# a hut built in its ground: the ground stays as it was
	for m in Groups.members(w, g):
		w.add_structure(defs, "lean_to", g.pos + Vector2i(-6, 0), 8.0)
		break
	if Places.band_ground(g) != want:
		return "the band's ground grew"
	return ""
