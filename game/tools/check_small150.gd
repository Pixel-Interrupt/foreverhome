extends SceneTree
## 1.5: the small approved changes, the simulation's half. Check names (`small150::<name>`) are the
## asks ledger's proof:
##  - a_post_on_its_own_wall (wall_end_caps): a wooden lookout goes on a palisade, either way it runs, and
##    on open ground; a stone turret on a stone wall; neither on the other's wall, on a gate, nor twice on
##    one tile, nor a gate through a post;
##  - a_post_is_part_of_the_wall (wall_end_caps): it shuts its tile as the wall does, gives cover no more
##    than the wall (one on a wall adds nothing), a wall under one can still be raised to stone, taking it
##    down leaves the wall, and no village lays a gate for it;
##  - underfoot_comes_first (underfoot_first): of two chests, fires, watchtowers, shrines, and plans,
##    the one you stand on is found before the one beside you, whichever was made first, and
##    with none underfoot the order is as it was;
##  - title_grows_with_the_skill (appr_title_grows): every apprenticeship, the hollow art too, goes from
##    "apprentice smith" to "smith" to "master smith" at the levels the roads' titles come at, the
##    player's and a villager's the same, another skill's level moving nothing;
##  - a_bad_spot_ends_the_game (bad_spot_ends): in every practice game with a spot to leave, and at every tier
##    that has one, hitting it ends the game there and then, scored by what was done before it out of the
##    whole game (more done, more kept), the words say so, and another game can be begun;
##  - a_miss_does_not (bad_spot_ends): a plain miss costs what it did, and the game goes on;
##  - a_skips_day_is_its_own_mean: a midwinter day in a skip chills everyone as much whether the skip began
##    before dawn or mid-afternoon (it was felt, all of it, at the hour the skip began).
##  - a_full_pack_leaves_nothing_where_it_isnt_kept (1.5.3): what a craft makes past a full pack goes into a store
##    beside them that takes it, never an infirmary's shelf, and with none by onto the ground;
##   godot --headless --path game --script res://tools/check_small150.gd [-- --only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Building := preload("res://sim/systems/building.gd")
const Upgrades := preload("res://sim/systems/upgrades.gd")
const Legacy := preload("res://sim/systems/legacy.gd")
const Gates := preload("res://sim/systems/gates.gd")
const Cover := preload("res://sim/systems/cover.gd")
const Codec := preload("res://sim/save/codec.gd")
const Args := preload("res://tools/args.gd")
const Places := preload("res://sim/systems/places.gd")
const Chest := preload("res://sim/systems/chest.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Apprentice := preload("res://sim/systems/apprentice.gd")
const Minigames := preload("res://view/minigames.gd")
const Cartography := preload("res://sim/systems/cartography.gd")

const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Clock := preload("res://sim/core/clock.gd")

const UTC := "2026-12-29T00:00:00Z"
const NAMES := ["a_post_on_its_own_wall", "a_post_is_part_of_the_wall", "underfoot_comes_first", "title_grows_with_the_skill",
		"a_bad_spot_ends_the_game", "a_miss_does_not", "a_skips_day_is_its_own_mean", "a_full_pack_leaves_nothing_where_it_isnt_kept"]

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


func fresh():
	var w := World.new()
	w.found(defs, 5, UTC)
	return w


## A free rectangle of open ground near the player: its top-left, or (-1, -1).
func _open_box(w, size: Vector2i) -> Vector2i:
	var pc = w.pc_entity()
	for r in range(4, 80):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var o: Vector2i = pc.pos + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and _clear(w, Rect2i(o, size)):
					return o
	return Vector2i(-1, -1)


func _clear(w, r: Rect2i) -> bool:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			if not w.map.walkable(p) or w.structure_at(p) != null or Building.plan_at(w, defs, p) != null or w.map.terrain_at(p) in ["path", "ford"]:
				return false
	return true


func _why(w, type: String, at: Vector2i) -> String:
	return Building.placement_problem(w, defs, type, at)


func a_post_on_its_own_wall() -> String:
	var w = fresh()
	var o := _open_box(w, Vector2i(14, 7))
	if o.x < 0:
		return "no open ground"
	w.add_structure(defs, "palisade", o + Vector2i(1, 1), 0.0)
	w.add_structure(defs, "palisade_ns", o + Vector2i(1, 2), 0.0)
	w.add_structure(defs, "stone_wall", o + Vector2i(6, 1), 0.0)
	w.add_structure(defs, "wooden_gate", o + Vector2i(4, 1), 0.0)
	for row in [["palisade_post", Vector2i(1, 1), true], ["palisade_post", Vector2i(1, 4), true], ["palisade_post", Vector2i(5, 1), true],
			["palisade_post", Vector2i(12, 5), true], ["stone_turret", Vector2i(7, 1), true], ["stone_turret", Vector2i(12, 5), true],
			["palisade_post", Vector2i(7, 1), false], ["stone_turret", Vector2i(2, 1), false], ["palisade_post", Vector2i(4, 1), false]]:
		var why := _why(w, String(row[0]), o + row[1])
		if (why == "") != bool(row[2]):
			return "%s at %s: %s" % [row[0], row[1], "allowed" if why == "" else why]
	if Building.place(w, defs, "palisade_post", o + Vector2i(1, 1), w.pc) != "":
		return "its plan wouldn't lie on the wall"
	if _why(w, "palisade_post", o + Vector2i(1, 1)) == "" or _why(w, "wooden_gate", o + Vector2i(1, 1)) == "":
		return "something else planned over its plan"
	w.add_structure(defs, "palisade_post", o + Vector2i(3, 1), 0.0)
	if _why(w, "palisade_post", o + Vector2i(3, 1)) == "":
		return "two posts on one tile"
	if _why(w, "wooden_gate", o + Vector2i(3, 1)) == "":
		return "a gate through a post"
	return ""


func a_post_is_part_of_the_wall() -> String:
	var w = fresh()
	var o := _open_box(w, Vector2i(12, 6))
	if o.x < 0:
		return "no open ground"
	var wall: Dictionary = w.add_structure(defs, "palisade", o + Vector2i(1, 2), 0.0)
	var n: int = Cover.stretches(w, defs).size()
	var on: Dictionary = w.add_structure(defs, "palisade_post", o + Vector2i(1, 2), 0.0)
	if Cover.stretches(w, defs).size() != n or not w.map.walled(o + Vector2i(1, 2)):
		return "a post on a wall counts beside it: %d stretches, were %d" % [Cover.stretches(w, defs).size(), n]
	w.add_structure(defs, "palisade_post", o + Vector2i(4, 2), 0.0)   # the run's end, on open ground
	if not w.map.walled(o + Vector2i(4, 2)) or Cover.stretches(w, defs).size() != n + 1:
		return "a post on open ground isn't wall: %d stretches" % Cover.stretches(w, defs).size()
	for type in ["palisade_post", "stone_turret"]:
		var d: Dictionary = defs.get_def("structures", type)
		if d.has("effects") or Legacy.counts_as_building(defs, type):
			return "%s gives more than a look" % type
	if Upgrades.spot(w, defs, wall, "stone_wall") != o + Vector2i(1, 2):
		return "the wall under a post can't be raised to stone"
	if String(w.structure_at(o + Vector2i(1, 2)).type) != "palisade_post":
		return "a tap finds the wall, not the post on it"
	var plans: int = w.plans.size()
	w.add_structure(defs, "palisade_post", o + Vector2i(7, 2), 0.0)
	Gates.after_wall(w, defs, w.structures[-1])
	if w.plans.size() != plans:
		return "a gate was planned beside a post"
	var back = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "check"))), defs).world
	if back == null or String(back.structure_at(o + Vector2i(1, 2)).type) != "palisade_post" or Cover.stretches(back, defs).size() != Cover.stretches(w, defs).size():
		return "not the same after a save"
	w.structures.erase(on)
	w.index_structures(defs)
	if String(w.structure_at(o + Vector2i(1, 2)).type) != "palisade" or not w.map.walled(o + Vector2i(1, 2)):
		return "the wall went with its post"
	return ""


func underfoot_comes_first() -> String:
	var w = fresh()
	var pc = w.pc_entity()
	var o := _open_box(w, Vector2i(10, 6))
	if o.x < 0:
		return "no open ground"
	pc.pos = o + Vector2i(2, 2)
	var shrine := ""
	var tower := ""
	for id in defs.ids("structures"):
		var d: Dictionary = defs.get_def("structures", id)
		if shrine == "" and int(d.get("god_shrine", 0)) == 1:
			shrine = id
		if tower == "" and Cartography.is_tower(defs, {"type": id}):
			tower = id
	for row in [["chest", func(): return Chest.beside(w, defs, pc.pos)[0]], ["campfire", func(): return Fire.fire_near(w, defs, pc.pos)],
			[shrine, func(): return Gods.shrine_near(w, defs, pc.pos)], [tower, func(): return Cartography.tower_beside(w, defs, pc)]]:
		var type := String(row[0])
		var fp: Array = defs.get_def("structures", type).footprint
		var beside: Dictionary = w.add_structure(defs, type, pc.pos + Vector2i(1, 0), 0.0)   # (made first: it was the one found)
		if type == shrine:
			beside["god"] = "green"
		w.index_structures(defs)
		if row[1].call() == null or int(row[1].call().id) != int(beside.id):
			return "%s: the only one, beside, isn't found" % type
		var under: Dictionary = w.add_structure(defs, type, pc.pos - Vector2i(int(fp[0]) - 1, 0), 0.0)
		if type == shrine:
			under["god"] = "green"
		w.index_structures(defs)
		if not Places.on(defs, under, pc.pos) or Places.on(defs, beside, pc.pos):
			return "%s: laid wrong" % type
		if int(row[1].call().id) != int(under.id):
			return "%s: standing on one, the one beside is taken" % type
		w.structures.erase(beside)
		w.structures.erase(under)
		w.index_structures(defs)
	var first: String = Building.place(w, defs, "campfire", pc.pos, w.pc)
	var then: String = Building.place(w, defs, "campfire", pc.pos + Vector2i(1, 0), w.pc)
	if first != "" or then != "":
		return "no plans to lay: %s %s" % [first, then]
	if not Places.on(defs, Building.plans_near(w, defs, pc)[0], pc.pos):
		return "a plan beside comes before the one underfoot"
	pc.pos += Vector2i(0, 1)
	if int(Building.plans_near(w, defs, pc)[0].id) != int(w.plans[-1].id):
		return "none underfoot, and the newest plan doesn't lead"
	return ""


func title_grows_with_the_skill() -> String:
	var w = fresh()
	var pc = w.pc_entity()
	var other = null
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and id != pc.id and other == null:
			other = o
	if int(defs.get_def("goals", "master_craft").level) != int(Apprentice.SKILLED) or int(defs.get_def("goals", "master_craft_2").level) != int(Apprentice.MASTERED):
		return "the levels aren't the roads' (a journeyman's, a master's)"
	for id in defs.listed("skills") + [Apprentice.ART]:
		var sk: String = Apprentice.MAGIC if Apprentice.is_art(id) else String(id)
		for e in [pc, other]:
			e.ai[Apprentice.KEY] = id
			e.skills = {("cooking" if sk != "cooking" else "farming"): 99.0, sk: 1.0}
			var first: String = Apprentice.title(defs, e)
			e.skills[sk] = Apprentice.SKILLED - 0.1
			if first != Apprentice.title_for(defs, id) or not first.begins_with("apprentice ") or Apprentice.title(defs, e) != first:
				return "%s begins as %s, then %s" % [id, first, Apprentice.title(defs, e)]
			e.skills[sk] = Apprentice.SKILLED
			var mid: String = Apprentice.title(defs, e)
			e.skills[sk] = Apprentice.MASTERED
			var top: String = Apprentice.title(defs, e)
			if mid == "" or mid.contains("apprentice") or top != "master " + mid:
				return "%s grows to %s, then %s" % [id, mid, top]
			if not Apprentice.is_art(id) and first != "apprentice " + mid:
				return "%s: %s isn't %s grown" % [id, mid, first]
	pc.ai[Apprentice.KEY] = "smithing"
	pc.skills = {"smithing": 80.0}
	if Apprentice.title(defs, pc) != "master smith":
		return "a master smith is called %s" % Apprentice.title(defs, pc)
	pc.ai.erase(Apprentice.KEY)
	if Apprentice.title(defs, pc) != "":
		return "a title with no apprenticeship"
	return ""


# --- bad_spot_ends ------------------------------------------------------------------------------------

var _ended: Array = []

func _board(sk: String, t: int, sd: int) -> Minigames.Board:
	var b := Minigames.Board.new()
	root.add_child(b)
	b.size = Vector2(360, 420)
	b.rng.seed = sd
	_ended = []
	b.finished.connect(func(s): _ended.append(s))
	b.start(String(Minigames.GAMES[sk].game), Minigames.GAMES[sk], t)
	return b


## One thing done right.
func _right(b) -> void:
	match b.game:
		"strike":
			b._mark = float(b._open_zones()[0][0])
			b._strike()
			while b.playing and b._pause > 0.0:
				b.step(0.1)
		"beat", "grow":
			for i in b._marks.size():
				if not bool(b._rests[i]) and float(b._hit[i]) < 0.0:
					b._mark = float(b._marks[i])
					b._beat()
					return
		"pick":
			for i in b._cells.size():
				if bool(b._cells[i][0]) and not bool(b._cells[i][1]) and not b._green(b._cells[i]):
					b._pick(i)
					return
		"follow":
			b._showing = false
			b._step(int(b._trail[b._stepped]))
		"guard":
			b._feint_left = 0.0
			var no: int = b._blow
			while b.playing and b._blow == no:
				if b._pause > 0.0:
					b.step(0.1)
				else:
					b._guard(b._side2 if b._side in b._got else b._side)


## The spot to leave hit; false if this turn of the game has none.
func _wrong(b) -> bool:
	match b.game:
		"strike":
			b._mark = b._decoy
			b._strike()
		"beat", "grow":
			b._mark = float(b._marks[b._rests.find(true)])
			b._beat()
		"pick":
			for i in b._cells.size():
				if not bool(b._cells[i][0]):
					b._pick(i)
					return true
			return false
		"follow":
			b._showing = false
			if b._deer.is_empty():
				return false
			b._step(int(b._deer[0]))
		"guard":
			if b._feint < 0 or b._feint_left <= 0.0:
				return false
			b._guard(b._feint)
	return true


func a_bad_spot_ends_the_game() -> String:
	var games := 0
	for sk in Minigames.GAMES:
		var bad: Array = Minigames.GAMES[sk].get("bad", [])
		if bad.is_empty():
			if String(Minigames.GAMES[sk].game) in ["strike", "beat", "grow", "pick", "follow", "guard"]:
				return "%s says nothing of its spot to leave" % sk
			continue
		for t in 4:
			var says: bool = Minigames.hint_for(sk, t).ends_with(String(bad[1]))
			if says != (t >= int(bad[0])):
				return "%s, tier %d: the words are wrong: %s" % [sk, t, Minigames.hint_for(sk, t)]
			if not says:
				continue
			var kept := []
			for done in [0, 3]:
				var hit := false
				for sd in range(1, 60):
					var b := _board(sk, t, sd)
					for k in done:
						_right(b)
					if not b.playing or not _wrong(b):
						b.free()
						continue
					hit = true
					if b.playing or not b.bad_spot or _ended.size() != 1:
						return "%s, tier %d: the game goes on after its bad spot" % [sk, t]
					kept.append(float(_ended[0]))
					b.start(b.game, b.opts, t)
					if not b.playing or b.bad_spot:
						return "%s: no other game after it" % sk
					b.free()
					break
				if not hit:
					return "%s, tier %d: no spot to leave in sixty games" % [sk, t]
			if kept[0] != 0.0 or kept[1] <= 0.0 or kept[1] >= 0.95:
				return "%s, tier %d: kept %s after nothing done, and after three" % [sk, t, kept]
			games += 1
	var b := _board("smithing", 1, 3)   # (three blows of six, each dead on)
	for k in 3:
		_right(b)
	_wrong(b)
	if absf(float(_ended[0]) - 0.5) > 0.001:
		return "three true blows of six are half the game, scored %.2f" % float(_ended[0])
	b.free()
	print("  %d games ended by their bad spot" % games)
	return ""


func a_miss_does_not() -> String:
	var b := _board("crafting", 1, 5)
	b._mark = 0.0 if b._zone > 0.5 and (b._decoy > 0.25) else 1.0
	if absf(b._mark - b._decoy) <= b._zone_w * 0.5:
		b._mark = 1.0 - b._mark
	b._strike()
	if not b.playing or b.bad_spot or b._scores.size() != 1:
		return "a cut in the open ended the game"
	b.free()
	b = _board("hunting", 3, 5)
	b._showing = false
	for i in b._fgrid * b._fgrid:
		if not i in b._trail and not i in b._deer:
			b._step(i)
			break
	if not b.playing or b.bad_spot or b._trail_no != 1:
		return "losing the trail ended the game"
	b.free()
	return ""


func a_skips_day_is_its_own_mean() -> String:
	var got := []
	for hour in [5, 15]:
		var w := World.new()
		w.found(defs, 5, UTC, true, {"time": 50 * Clock.DAY + int(hour) * Clock.HOUR})
		w._defs = defs
		Skip.begin(w, defs)
		w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}
		var range: Array = defs.config.climate.temperature.winter
		defs.config.climate.temperature.winter = [-22, -13]   # (bitter enough to be felt by a hearth)
		Chronicle.day(w, defs)
		defs.config.climate.temperature.winter = range
		var warm := {}
		for e in w.living_people():
			warm[e.id] = snappedf(float(e.needs.warmth), 0.01)
		got.append(warm)
	print("  coldest after the day, from 05:00 and from 15:00: %s, %s" % [got[0].values().min(), got[1].values().min()])
	return "" if got[0] == got[1] and float(got[0].values().min()) < 100.0 else "the same day, the same cold: %s, %s" % [got[0], got[1]]


# --- 1.5.3: what won't fit in the pack ------------------------------------------------------------------

## Found by check_forest095: a weaver stood by the infirmary with a full pack, and cloth and a cloak went on
## its shelf, which takes remedies and herbs.
func a_full_pack_leaves_nothing_where_it_isnt_kept() -> String:
	var w := World.new()
	w.found(defs, 5, UTC, true)
	w._defs = defs
	w.structures.clear()
	w.index_structures(defs)
	var pc = w.pc_entity()
	var home: Rect2i = Places.home_area(w, pc)
	var at := home.position + Vector2i(3, 3)
	var inf = w.add_structure(defs, "infirmary", at)
	w.index_structures(defs)
	pc.pos = at + Vector2i(3, 1)
	var sew := func() -> void:
		pc.inventory.clear()
		Inventory.add(pc.inventory, "wool_cloth", 12)
		Inventory.add(pc.inventory, "stone", 60)
		Work._complete(w, defs, pc, "sew_wool_cloak", null)
	if Work.home_store_beside(w, defs, pc) == null:
		return "setup: the infirmary isn't beside them"
	sew.call()
	if Inventory.count(pc.inventory, "wool_cloak") != 1 or Inventory.count(inf.storage, "wool_cloak") != 0:
		return "with only an infirmary by: %s in it, %s in the pack" % [inf.storage, pc.inventory]
	var hut = w.add_structure(defs, "hut", at + Vector2i(4, 0))
	w.index_structures(defs)
	sew.call()
	if Inventory.count(hut.storage, "wool_cloak") != 1 or Inventory.count(inf.storage, "wool_cloak") != 0:
		return "with a hut by too: %s in the infirmary, %s in the hut, %s in the pack" % [inf.storage, hut.storage, pc.inventory]
	return ""
