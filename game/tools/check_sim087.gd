extends SceneTree
## 0.87, the simulation half: lit ground at night (wolves and raiders shun it, lamps about home
## make people feel safer), the revenge band (raids on the razer's village, set on them in sight,
## followed away from home; a grudge's raid that gets through razes and salts), salt that cures
## meat and fish (and NPCs that salt a village they razed), the chapel taken out (old saves lose
## every one; faith raises a shrine), the herd's grain kept back from the people, partners under
## one roof having children sooner, and stone paths that don't run to non-buildings.
## tests/test_sim087.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Children := preload("res://sim/systems/children.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Worship := preload("res://sim/systems/worship.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Preserve := preload("res://sim/systems/preserve.gd")
const Salt := preload("res://sim/systems/salt.gd")
const Bands := preload("res://sim/systems/bands.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Grudges := preload("res://sim/systems/grudges.gd")
const Burning := preload("res://sim/systems/burning.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Light := preload("res://sim/systems/light.gd")
const Standing := preload("res://sim/systems/standing.gd")
const Duel := preload("res://tools/duel_lib.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["stone_paths_skip_non_buildings", "a_shared_roof_brings_children_sooner", "old_chapels_are_taken_out",
			"faith_raises_a_shrine_and_prays_at_its_own", "the_herds_grain_is_kept_back", "salt_cures_meat_and_fish",
			"a_band_with_a_grudge_razes_and_salts", "a_head_with_a_grudge_razes_after_a_war_party", "the_revenge_band_comes_for_the_razer", "lit_ground_keeps_wolves_off",
			"raiders_go_for_a_store_in_the_dark", "lamps_about_home_feel_safer"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	return w


## Season (1-based day) at `hour`.
func _at(w: World, season: String, day: int, hour := 10) -> void:
	var i: int = defs.config.calendar.seasons.find(season)
	w.time = (i * int(defs.config.calendar.season_days) + day - 1) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _folk(w: World, place: String) -> Array:
	return Places.members(w, place).filter(func(e): return e.kind == "person" and e.alive and e.id != w.pc and not e.ai.has("trader"))


## Every store of a place emptied (through the ledger), and every pack of its people.
func _empty(w: World, place: String) -> Array:
	var stores := Places.stores(w, defs, Places.area(w, place))
	var packs := [] as Array
	for s in stores:
		packs.append(s.storage)
	for e in Places.members(w, place):
		packs.append(e.inventory)
	for stacks in packs:
		for st in stacks.duplicate():
			var n := Inventory.count(stacks, st.item)
			if n > 0:
				Inventory.take(stacks, st.item, n)
				w.ledger_change(st.item, -n)
	return stores


func _put(w: World, stacks: Array, items: Dictionary) -> void:
	for k in items:
		Inventory.add(stacks, String(k), int(items[k]))
		w.ledger_change(String(k), int(items[k]))


func _herd(w: World, place: String, heads: Dictionary) -> void:
	var area := Places.area(w, place)
	var seen := {}
	for a in Livestock.owned(w, place):
		seen[a.animal] = int(seen.get(a.animal, 0)) + 1
		if int(seen[a.animal]) > int(heads.get(a.animal, 0)):
			a.alive = false
			a.died = w.time
	for kind in heads:
		while Livestock.owned(w, place).filter(func(b): return b.animal == kind).size() < int(heads[kind]):
			Livestock.keep(w, defs, kind, place, Livestock.herd_spot(w, defs, place, area.get_center()), 2)


## A walkable tile in the wilds: 40 tiles or more from every place's area, nothing standing on it.
func _wild_tile(w: World) -> Vector2i:
	for y in range(8, w.map.height - 8, 5):
		for x in range(8, w.map.width - 8, 5):
			var p := Vector2i(x, y)
			if not w.map.walkable(p) or w.structure_at(p) != null:
				continue
			var far := true
			for pl in w.map.places:
				if Places.area(w, pl.id).grow(40).has_point(p):
					far = false
					break
			if far:
				return p
	return Vector2i(-1, -1)


func _band(w: World, at: Vector2i, n: int):
	var party := []
	for i in n:
		var e = Duel.person(w, defs, "Raider%d" % (w.new_id() % 1000), at, [], "aggressive", "melee", {"strength": 12})
		e.ai["wandering"] = {"since": w.time, "from": "far"}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return null
	return Groups.group_of(w, party[0])


# --- 7. stone paths -------------------------------------------------------------------------

func stone_paths_skip_non_buildings() -> String:
	for t in ["root_cellar", "shrine", "god_sticks", "god_shrine", "headstone", "stone_wall"]:
		if defs.has("structures", t) and Paths.paves_to(defs, t):
			return "villagers would pave to a %s" % t
	if not Paths.stone_built(defs, "shrine"):
		return "the standing stones stopped being stone-built (only paving skips them)"
	for t in ["stone_house", "god_temple"]:
		if defs.has("structures", t) and Paths.stone_built(defs, t) and not Paths.paves_to(defs, t):
			return "a %s is a stone building and should be paved to" % t
	return ""


# --- 6. partners under one roof ----------------------------------------------------------------

func a_shared_roof_brings_children_sooner() -> String:
	var w := _world()
	var huts := []
	for s in w.structures:
		if int(defs.get_def("structures", s.type).get("capacity", 0)) > 0 and w.dwelling_at(Vector2i(s.pos[0], s.pos[1])) != null:
			huts.append(s)
	if huts.size() < 2:
		return "fewer than two dwellings"
	var adults := []
	for e in w.living_people():
		if e.kind == "person" and e.id != w.pc and not e.ai.has("trader") and adults.size() < 3:
			adults.append(e)
	if adults.size() < 3:
		return "fewer than three people"
	for b in w.bonds.duplicate():
		if b.type == "partner":
			w.bonds.erase(b)
	w.touch_bonds()
	var a = adults[0]
	var b = adults[1]
	var c = adults[2]
	Social.form(w, "partner", a.id, b.id)
	var h0 := Vector2i(huts[0].pos[0], huts[0].pos[1])
	var h1 := Vector2i(huts[1].pos[0], huts[1].pos[1])
	a.bed = h0
	b.bed = h0
	c.bed = h1
	var one := float(Children.cfg(defs).get("roof_one", 0.0))
	var per := float(Children.cfg(defs).get("roof_per", 0.0))
	if per <= 0.0 or one <= 0.0:
		return "no roof_one / roof_per in the config"
	var m := Children.roof_mult(w, defs, a, b)
	if not is_equal_approx(m, 1.0 + one) or not is_equal_approx(m, 1.1):
		return "a couple under one roof: x%s (want x1.1)" % m
	b.bed = h1
	if not is_equal_approx(Children.roof_mult(w, defs, a, b), 1.0):
		return "a couple sleeping apart still had the roof's x%s" % Children.roof_mult(w, defs, a, b)
	b.bed = h0
	Social.form(w, "partner", a.id, c.id)   # a second partner of a's, under the same roof
	c.bed = h0
	m = Children.roof_mult(w, defs, a, b)
	if not is_equal_approx(m, 1.0 + one + per) or m <= 1.1:
		return "two couples under one roof: x%s (want x%s)" % [m, 1.0 + one + per]
	c.bed = h1
	var together := Children.chance_per_day(w, defs, a, b)
	b.bed = h1
	var apart := Children.chance_per_day(w, defs, a, b)
	if apart > 0.0 and not is_equal_approx(together / apart, 1.0 + one):
		return "the day's chance together %s against apart %s" % [together, apart]
	return ""


# --- 4. the chapel taken out -------------------------------------------------------------------

func old_chapels_are_taken_out() -> String:
	if defs.has("structures", "chapel"):
		return "the chapel is still in the data"
	var w := _world()
	var d := Codec.to_dict(w, defs, "0.86.0")
	d = JSON.parse_string(JSON.stringify(d))
	var like = null
	for s in d.structures:
		if not s.has("storage") and not s.has("fuel"):
			like = s
			break
	if like == null:
		return "no plain structure to copy"
	var ch: Dictionary = like.duplicate(true)
	var cid := int(d.next_id)
	ch["id"] = cid
	ch["type"] = "chapel"
	d.structures.append(ch)
	var pid := cid + 1
	d.next_id = cid + 2
	var plan := {"id": pid, "type": "chapel", "pos": ch.pos, "delivered": {"stone": 3}, "labour": 0.0}
	d.plans.append(plan)
	d.ledger["stone"] = int(d.ledger.get("stone", 0)) + 3
	var someone = null
	for e in d.entities:
		if e is Dictionary and String(e.get("kind", "")) == "person" and int(e.get("id", -1)) != int(d.pc):
			someone = e
			break
	if someone != null:
		someone["ai"]["claim"] = {"k": "plan:%d" % pid}
	var r := Codec.from_dict(d, defs)
	if r.world == null:
		return "the old save didn't load: %s" % r.error
	var w2: World = r.world
	w2._defs = defs
	for s in w2.structures:
		if String(s.type) == "chapel":
			return "a chapel survived the load"
	for p in w2.plans:
		if String(p.type) == "chapel":
			return "a chapel plan survived the load"
	if someone != null and w2.entities[int(someone.id)].ai.has("claim"):
		return "a claim on the chapel's plan survived"
	var probs := Invariants.check(w2, defs)
	if not probs.is_empty():
		return "invariants after the load: %s" % "; ".join(probs)
	var again := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w2, defs, "0.87.0"))), defs)
	if again.world == null or again.world.structures.size() != w2.structures.size():
		return "a second load differed"
	return ""


func faith_raises_a_shrine_and_prays_at_its_own() -> String:
	var pious := {}
	for t in defs.config.themes.get("list", []):
		if t is Dictionary and String(t.get("id", "")) == "pious":
			pious = t
	if pious.is_empty() or "chapel" in pious.get("buildings", []) or pious.get("buildings", []).is_empty():
		return "the pious theme's building: %s" % [pious.get("buildings")]
	var w := _world()
	var pc = w.pc_entity()
	var why := Worship.pray_refusal(w, defs, pc)
	if why == "":
		return "the player prayed with no god and no shrine"
	return ""


# --- 5. the herd's grain -----------------------------------------------------------------------

func the_herds_grain_is_kept_back() -> String:
	var w := _world()
	_at(w, "winter", 3)
	_herd(w, "homestead", {"hen": 4})
	var stores := _empty(w, "homestead")
	if stores.is_empty():
		return "no store at the homestead"
	_put(w, stores[0].storage, {"barley": 40})
	var keep := Livestock.herd_keep(w, defs, "homestead")
	var k := int(keep.get("barley", 0))
	if k <= 0 or k >= 40:
		return "the hens' barley kept back: %s" % keep
	var area := Places.area(w, "homestead")
	var first: Array = Places.food_first(w, defs, area, "nutrition", keep)
	if first.is_empty() or String(first[1].item) != "barley" or int(first[2]) != 40 - k:
		return "with only barley, the most free to eat is %s (want %d)" % [first, 40 - k]
	# the reserve only, and roots beside it: the roots go first
	_empty(w, "homestead")
	_put(w, stores[0].storage, {"barley": k, "roots": 30})
	w.time += Clock.HOUR
	keep = Livestock.herd_keep(w, defs, "homestead")
	first = Places.food_first(w, defs, area, "nutrition", keep)
	if first.is_empty() or String(first[1].item) == "barley":
		return "barley was eaten before roots: %s (keep %s)" % [first, keep]
	var e = _folk(w, "homestead")[0] if not _folk(w, "homestead").is_empty() else w.pc_entity()
	e.needs["food"] = 20.0
	Chronicle._eat(w, defs, e, "food", [stores[0].storage], Chronicle._food_order(defs))
	if Inventory.count(stores[0].storage, "barley") != k:
		return "a day's eating took the hens' barley with roots to hand: %d left of %d" % [Inventory.count(stores[0].storage, "barley"), k]
	# nothing else left: they eat into it rather than starve
	_empty(w, "homestead")
	_put(w, stores[0].storage, {"barley": k})
	e.needs["food"] = 20.0
	Chronicle._eat(w, defs, e, "food", [stores[0].storage], Chronicle._food_order(defs))
	if Inventory.count(stores[0].storage, "barley") >= k:
		return "with nothing else, nobody ate into the hens' barley"
	# no herd: nothing kept
	_herd(w, "homestead", {})
	w.time += Clock.HOUR
	if not Livestock.herd_keep(w, defs, "homestead").is_empty():
		return "barley kept back with no hens: %s" % Livestock.herd_keep(w, defs, "homestead")
	return ""


# --- 3. salt ------------------------------------------------------------------------------------

func salt_cures_meat_and_fish() -> String:
	for id in ["salted_meat", "salted_fish"]:
		if not defs.has("items", id):
			return "no %s" % id
		var keeps := float(defs.get_def("items", id).spoilage.fresh_for_hours)
		if keeps <= float(defs.get_def("items", "smoked_meat").spoilage.fresh_for_hours):
			return "%s keeps no longer than smoked meat" % id
	var found := false
	for r in Preserve.recipes(defs):
		if String(r.pid) == "salt_meat":
			found = String(r.station) == Preserve.ANYWHERE and r.extra.size() == 1 and String(r.extra[0].item) == "salt"
	if not found:
		return "villagers don't know to salt meat (Preserve.recipes)"
	var w := _world()
	_at(w, "spring", 4)   # nothing dries in spring
	var e = _folk(w, "homestead")[0] if not _folk(w, "homestead").is_empty() else null
	if e == null:
		return "nobody at the homestead"
	var stores := _empty(w, "homestead")
	var area := Places.area(w, "homestead")
	_put(w, stores[0].storage, {"raw_meat": 6, "salt": 1})
	var j: Dictionary = Preserve.job(w, defs, e, area, stores[0])
	if String(j.get("pid", "")) != "salt_meat":
		return "with meat and salt in spring: %s" % j
	# no salt: they boil some at a lit fire first
	_empty(w, "homestead")
	_put(w, stores[0].storage, {"raw_meat": 6, "water": 12, "firewood": 4})
	for s in w.structures:
		if area.has_point(Vector2i(s.pos[0], s.pos[1])) and defs.get_def("structures", s.type).has("burns"):
			s["fuel"] = 5.0
	j = Preserve.job(w, defs, e, area, stores[0])
	if String(j.get("pid", "")) != "boil_salt" or String(j.get("for", "")) != "raw_meat":
		return "with meat, water and firewood and no salt: %s" % j
	return ""


func a_band_with_a_grudge_razes_and_salts() -> String:
	var w := _world()
	var place := ""
	for pid in w.place_ids:
		if pid != "homestead" and pid != "hermitage" and not _folk(w, pid).is_empty():
			place = pid
			break
	if place == "":
		return "no other village"
	var g = _band(w, Places.area(w, place).get_center() + Vector2i(30, 0), 3)
	if g == null:
		return "no band"
	var lead = Groups.leader(w, g)
	var victim = _folk(w, place)[0]
	if Bands.razes(w, defs, g, place):
		return "a band with no grudge would raze %s" % place
	Grudges.hold(w, defs, lead, victim, "kin_killed", 30.0)
	if Bands.razes(w, defs, g, place):
		return "a mild grudge (30) razes"
	Grudges.hold(w, defs, lead, victim, "kin_killed", 95.0)
	if not Bands.razes(w, defs, g, place):
		return "a bitter grudge against someone there should raze it"
	# salting is the NPC's, only once it is razed, and (the designer: "salting needs real salt") with
	# salt the razer can draw on: their band's packs, the razed village's stores, their home's
	if Salt.salt_place(w, defs, lead, place, true) == "":
		return "salted a village still standing"
	var lists := [lead.inventory]
	for m in Groups.members(w, g):
		lists.append(m.inventory)
	for s in Places.stores(w, defs, Places.area(w, place)):
		lists.append(s.storage)
	for l in lists:
		var k := Inventory.count(l, "salt")
		if k > 0:
			Inventory.take(l, "salt", k)
			w.ledger_change("salt", -k)
	var poor = _band(w, Places.area(w, place).get_center() + Vector2i(-30, 0), 2)
	if poor != null and Salt._salt_from(w, defs, Groups.leader(w, poor), place, 1):
		return "salt found where there is none"
	var n := Salt.needed(w, place)
	Inventory.add(lead.inventory, "salt", n)
	w.ledger_change("salt", n)
	var rv: Dictionary = Bands.cfg(defs).revenge
	var chance = rv.get("raze_chance", 1.0)
	rv["raze_chance"] = 1.0   # (the draw made sure of: the grudge's raze is a chance)
	Bands._revenge_won(w, defs, g, place)
	rv["raze_chance"] = chance
	if String(lead.ai.get("razing", "")) != place:
		return "the won raid didn't put %s to the torch" % place
	Burning._razed(w, defs, lead, place)
	if not Salt.struck(w, place):
		return "not razed"
	var salted := false
	for ev in w.events:
		if String(ev.kind) == "salted" and String(ev.data.get("place", "")) == place:
			salted = true
	if not salted:
		return "the band that razed it for a grudge didn't salt it"
	if Inventory.count(lead.inventory, "salt") != 0:
		return "the salt wasn't used: %d left of %d" % [Inventory.count(lead.inventory, "salt"), n]
	if lead.ai.has("razing"):
		return "the razing mark stayed"
	return ""


func a_head_with_a_grudge_razes_after_a_war_party() -> String:
	var w := _world()
	var villages := []
	for pid in w.place_ids:
		if pid != "homestead" and pid != "hermitage" and not _folk(w, pid).is_empty() and Places.head_of(w, defs, pid) != null:
			villages.append(pid)
	if villages.size() < 2:
		return "fewer than two villages with heads"
	var from: String = villages[0]
	var to: String = villages[1]
	var head = Places.head_of(w, defs, from)
	var rv: Dictionary = Bands.cfg(defs).revenge
	var chance = rv.get("raze_chance", 1.0)
	rv["raze_chance"] = 1.0
	Bands.war_won(w, defs, from, to)
	var none: bool = not head.ai.has("razing")
	Grudges.hold(w, defs, head, _folk(w, to)[0], "kin_killed", 95.0)
	Bands.war_won(w, defs, from, to)
	rv["raze_chance"] = chance
	if not none:
		return "a head with no grudge razed %s" % to
	if String(head.ai.get("razing", "")) != to or Burning.to_burn(w, defs, to).size() > 0:
		return "a head's war party with a bitter grudge didn't put %s to the torch" % to
	return ""


# --- 2. the revenge band ------------------------------------------------------------------------

func the_revenge_band_comes_for_the_razer() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	if home == "":
		return "the player has no home"
	var harea := Places.area(w, home)
	var camp := harea.get_center() + Vector2i(40, 0)
	if not w.map.walkable(camp):
		camp = Places.free_beside(w, Rect2i(camp, Vector2i.ONE), camp)
	var g = _band(w, camp, 3)
	if g == null:
		return "no band"
	Bands.sworn(w, defs, g, pc)
	if int(g.ai.get("revenge_on", -1)) != pc.id:
		return "the band isn't sworn against the razer"
	var people := Groups.members(w, g)
	for e in people:
		var b := Grudges.between(w, e.id, pc.id)
		if b.is_empty() or Grudges.heat(b) < float(Bands.cfg(defs).revenge.grudge) - 0.5:
			return "%s holds no grudge against the razer" % e.name
	if Bands.revenge_home(w, g) != home:
		return "the razer's village: %s" % Bands.revenge_home(w, g)
	# its raid is turned on the razer's village on its day
	var rd := int(Bands.cfg(defs).revenge.raid_days)
	while (Clock.day(w.time) + int(g.id)) % rd != 0:
		w.time += Clock.DAY
	g.ai.erase("grudge_place")
	Bands._revenge_day(w, defs, g, people)
	if String(g.ai.get("grudge_place", "")) != home:
		return "on its day the band's raid isn't turned on the razer's village"
	var stores := Places.stores(w, defs, harea)
	if not stores.is_empty():
		_put(w, stores[0].storage, {"dried_meat": 40})
	var t := Raids.target_for(w, defs, Groups.leader(w, g))
	if String(t.get("place", "")) != home:
		return "the band's raid goes to %s, not the razer's village" % t.get("place", "nowhere")
	# no tribute asked of it
	if Bands.target(w, defs, g, people) == home:
		return "the revenge band asks the razer's village for tribute"
	# on sight
	_at(w, "summer", 3, 11)
	var m = people[1]
	pc.tier = 1
	m.tier = 1
	pc.pos = camp + Vector2i(3, 0) if w.map.walkable(camp + Vector2i(3, 0)) else camp
	m.pos = camp
	Bands._hunt_memo = []
	var o := Bands.revenge_option(w, defs, m)
	if String(o.get("name", "")) != "revenge" or float(o.score) < 1.0:
		return "one of the band beside the razer: %s" % o
	Bands.act_revenge(w, defs, m, o)
	if m.combat.is_empty():
		return "they didn't set on the razer in sight"
	Combat.leave_combat(w, m)
	Combat.leave_combat(w, pc)
	# away from home, out of sight but near the camp: followed
	var away := camp + Vector2i(0, int(Bands.cfg(defs).revenge.sight) + 6)
	if not w.map.walkable(away):
		away = Places.free_beside(w, Rect2i(away, Vector2i.ONE), away)
	pc.pos = away
	o = Bands.revenge_option(w, defs, m)
	if String(o.get("name", "")) != "revenge" or float(o.score) >= 1.0:
		return "the razer away from home near the camp isn't followed: %s" % o
	# at home, out of sight: let be
	pc.pos = harea.get_center()
	if not Bands.revenge_option(w, defs, m).is_empty() and Combat.dist(pc.pos, m.pos) > int(Bands.cfg(defs).revenge.sight):
		return "the razer at home is followed"
	# a raid of theirs that gets through razes it; razed, salted, and their revenge is had
	if not Bands.razes(w, defs, g, home):
		return "the revenge band's won raid wouldn't raze the razer's village"
	var lead = Groups.leader(w, g)
	Bands._revenge_won(w, defs, g, home)
	if String(lead.ai.get("razing", "")) != home:
		return "the won raid didn't put the razer's village to the torch"
	Burning._razed(w, defs, lead, home)
	if g.ai.has("revenge_on"):
		return "razed and salted, the band still hunts the razer"
	var b := Grudges.between(w, lead.id, pc.id)
	if not b.is_empty():
		return "the leader's grudge outlived the revenge"
	return ""


# --- 1. light -----------------------------------------------------------------------------------

func lit_ground_keeps_wolves_off() -> String:
	var w := _world()
	var p := _wild_tile(w)
	if p.x < 0:
		return "no tile in the wilds"
	var e = _folk(w, "homestead")[0]
	e.tier = 1
	e.pos = p
	_at(w, "winter", 3, 23)
	if Combat.safe_from_animals(w, defs, e):
		return "alone in the dark wilds and safe from wolves"
	var t := Vector2i(-1, -1)
	for dx in [3, -3, 0]:
		for dy in [0, 3, -3]:
			var q: Vector2i = p + Vector2i(dx, dy)
			if t.x < 0 and q != p and w.map.walkable(q) and w.structure_at(q) == null:
				t = q
	if t.x < 0:
		return "no tile for the torch"
	var torch := w.add_structure(defs, "standing_torch", t, 5.0)
	if not Light.lit_at(w, defs, p):
		return "three tiles from a lit standing torch isn't lit"
	if not Combat.safe_from_animals(w, defs, e):
		return "on lit ground at night and still prey"
	_at(w, "winter", 3, 12)
	if Combat.tile_is_refuge(w, defs, p) and w.warmth_at(p) <= 0.0:
		return "lit ground counts by day"
	_at(w, "winter", 3, 23)
	torch["fuel"] = 0.0
	if Light.lit_at(w, defs, p):
		return "a torch burned out still lights the ground"
	# a carried light
	e.ai["light"] = {"item": "torch", "spell": "", "radius": 4, "until": w.time + Clock.HOUR}
	w.time += 5
	if not Light.lit_at(w, defs, p + Vector2i(2, 0)) or not Combat.safe_from_animals(w, defs, e):
		return "a torch carried lights nothing"
	return ""


func raiders_go_for_a_store_in_the_dark() -> String:
	var w := _world()
	var place := ""
	for pid in w.place_ids:
		if Places.stores(w, defs, Places.area(w, pid)).size() >= 2:
			place = pid
			break
	if place == "":
		return "no village with two stores"
	var area := Places.area(w, place)
	var stores := Places.stores(w, defs, area)
	_put(w, stores[0].storage, {"dried_meat": 60})
	var fullest = Places.fullest_store(w, defs, area)
	var r: Array = Light.raid_store(w, defs, area)
	if r[0] != fullest or bool(r[1]):
		return "nothing lit: raiders should go for the fullest store"
	var lit := []
	for s in stores:
		var at := Vector2i(s.pos[0], s.pos[1])
		var t := Places.free_beside(w, Rect2i(at, Vector2i.ONE), at)
		if t.x >= 0:
			lit.append(w.add_structure(defs, "standing_torch", t, 5.0))
		if s == fullest:
			break
	r = Light.raid_store(w, defs, area)
	if not Light.lit_at(w, defs, Vector2i(fullest.pos[0], fullest.pos[1])):
		return "a torch beside the store didn't light it"
	var all_lit := true
	for s in stores:
		if not Light.lit_at(w, defs, Vector2i(s.pos[0], s.pos[1])):
			all_lit = false
	if not all_lit and (r[0] == fullest or bool(r[1])):
		return "raiders still go for the lit store with one in the dark"
	if all_lit and not bool(r[1]):
		return "every store lit and raiders don't mind"
	return ""


func lamps_about_home_feel_safer() -> String:
	var w := _world()
	var e = _folk(w, "homestead")[0]
	var c: Dictionary = defs.get_def("needs", "safety").change
	var area := Places.area(w, "homestead")
	var t := Vector2i(-1, -1)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if t.x < 0 and w.map.walkable(Vector2i(x, y)) and w.structure_at(Vector2i(x, y)) == null:
				t = Vector2i(x, y)
	if t.x < 0:
		return "no free tile at home"
	_at(w, "summer", 3, 23)
	var before: Dictionary = Standing.safety(w, defs, e, c)
	w.add_structure(defs, "standing_torch", t, 5.0)
	w.time += 60
	var after: Dictionary = Standing.safety(w, defs, e, c)
	var want := minf(float(c.light), float(before.get("light", 0.0)) + float(c.light) / float(c.light_full))
	if not is_equal_approx(float(after.get("light", 0.0)), want):
		return "a lamp lit at home at night: light %s (want %s; before %s)" % [after.get("light"), want, before.get("light")]
	_at(w, "summer", 4, 12)
	if Standing.safety(w, defs, e, c).has("light"):
		return "lamps count by day"
	return ""
