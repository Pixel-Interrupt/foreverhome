extends SceneTree
## 1.3: coal seams, and trade errands asked of the village's head.
##  - charcoal_seams (the designer: "a chance of getting charcoal seams when you dig up the land, about
##    equal with iron ore"): digging the ground out (dig_out_ground) now and then strikes a seam of
##    coal, which is charcoal (what a smelt burns), about as often as it turns up ore; the player, a
##    mining village (Spoil.village_day), and the day step alike; a village's coal goes into its stores
##    and feeds its smelt.
##  - trade_errand_to_head (the designer: "Ottrek came asking me to go trade poles for food - I'm not
##    the village head, he should be asking them"): the player's village's ask to go and trade is put to
##    its head; the player is asked only when they head it (Rounds.ask_home, Rounds._head_answers).
## tests/test_seam130.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_seam130.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Spoil := preload("res://sim/systems/spoil.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const HomeCrafts := preload("res://sim/systems/home_crafts.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Pacts := preload("res://sim/systems/pacts.gd")
const Social := preload("res://sim/systems/social.gd")
const Raids := preload("res://sim/systems/raids.gd")
const EventText := preload("res://view/event_text.gd")
const Help := preload("res://view/help.gd")

const UTC := "2026-01-01T00:00:00Z"
const AWAY := Vector2i(2, 2)
const DIG := "dig_out_ground"
const COAL := "charcoal"
const ORE := "iron_ore"
const FOOD := "barley"

var defs: Defs

const SCENARIOS := [
	"digging_turns_up_coal_about_as_often_as_ore", "the_player_strikes_a_coal_seam",
	"a_mining_village_digs_coal_into_its_stores_and_smelts_it", "the_day_step_finds_coal_too",
	"a_trade_errand_goes_to_the_head_not_the_player", "the_player_who_heads_it_is_asked",
	"a_reload_carries_on_the_same",
]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in SCENARIOS:
		if only.size() > 0 and only[0] == "--only" and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------------

func _world(p_seed := 7, opts := {}) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, opts)
	w._defs = defs
	w.checks = true
	return w


func _reload(w: World) -> World:
	var r: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _take(w: World, stacks: Array, item: String) -> void:
	var n := Inventory.count(stacks, item)
	if n > 0:
		var got := Inventory.take(stacks, item, n)
		w.ledger_change(item, -int(got.qty))


## Every stack of `item` out of the village's stores and its people's packs.
func _clear(w: World, pid: String, item: String) -> void:
	for s in Places.stores(w, defs, Places.area(w, pid)):
		_take(w, s.storage, item)
	for o in Places.members(w, pid):
		_take(w, o.inventory, item)


## What the village holds of `item`: its stores and its people's packs.
func _held(w: World, pid: String, item: String) -> int:
	var n: int = Places.count_at(w, defs, Places.area(w, pid), item)
	for o in Places.members(w, pid):
		n += Inventory.count(o.inventory, item)
	return n


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _ledger(w: World) -> String:
	var bad := Array(Invariants.check(w, defs)).filter(func(p): return "ledger" in String(p))
	return "" if bad.is_empty() else "ledger: %s" % [bad]


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == kind and int(ev.t) >= since)


## Dig events (made, dig_out_ground) since `since` whose finds hold `item`.
func _digs_with(w: World, item: String, since := 0) -> Array:
	return _events(w, "made", since).filter(func(ev): return String(ev.data.get("process", "")) == DIG and int(ev.data.get("made", {}).get(item, 0)) > 0)


## Brackenford given to stone and iron (as check_industry120 turns Eastmere): keen to clear its land.
func _mining(w: World, pid: String) -> void:
	var mix := {}
	var others: Array = Bent.ids(defs).filter(func(t): return t != "mining")
	for th in Bent.ids(defs):
		mix[th] = 0.6 if th == "mining" else 0.4 / float(others.size())
	var pe = w.entities[int(w.place_ids[pid])]
	pe.ai[Bent.KEY] = Bent._thousandths(mix)
	Bent._rev += 1


# --- charcoal_seams -------------------------------------------------------------------------------

## Over the whole map's diggable ground, a seam of coal lies under as many spots as ore does (each by
## its own hash), and over two thousand digs by one digger (a fixed seed) coal turns up about as often
## as ore: the measured shares printed. Help and the notes say so; the toast's words name the seam.
func digging_turns_up_coal_about_as_often_as_ore() -> String:
	var w := _world()
	var d: Dictionary = defs.get_def("processes", DIG)
	var fo: Dictionary = {}
	var fc: Dictionary = {}
	for f in d.finds:
		if String(f.item) == ORE:
			fo = f
		elif String(f.item) == COAL:
			fc = f
	if fo.is_empty() or fc.is_empty():
		return "digging finds no ore or no coal: %s" % [d.finds]
	var spots := []
	var ore_spots := 0
	var coal_spots := 0
	for y in w.map.height:
		for x in w.map.width:
			var p := Vector2i(x, y)
			if not w.map.has_tag(p, "dig"):
				continue
			spots.append(p)
			if Work.bears(p, ORE, Work.find_share(w, fo, p)):
				ore_spots += 1
			if Work.bears(p, COAL, Work.find_share(w, fc, p)):
				coal_spots += 1
	var n := spots.size()
	print("   %d spots of diggable ground: ore under %.3f of them, coal under %.3f" % [n, float(ore_spots) / n, float(coal_spots) / n])
	if absf(float(coal_spots - ore_spots)) / float(n) > 0.02:
		return "coal lies under %d spots and ore under %d of %d" % [coal_spots, ore_spots, n]
	var e = w.pc_entity()
	e.skills["construction"] = 4.0
	w.rng.seed = 1301
	var digs := 2000
	var with_ore := 0
	var with_coal := 0
	var both := 0
	var stride: int = maxi(1, n / digs)
	for i in digs:
		var p: Vector2i = spots[(i * stride) % n]
		var into := []
		var made := {}
		Work.finds(w, defs, e, d, p, into, made)
		var o: bool = Inventory.count(into, ORE) > 0
		var c: bool = Inventory.count(into, COAL) > 0
		with_ore += 1 if o else 0
		with_coal += 1 if c else 0
		both += 1 if o and c else 0
		for st in into:
			w.ledger_change(String(st.item), -int(st.qty))   # (nothing kept: a count only)
	var so := float(with_ore) / digs
	var sc := float(with_coal) / digs
	print("   %d digs (seed 1301): ore in %.3f of them, coal in %.3f, both in %.3f" % [digs, so, sc, float(both) / digs])
	if so <= 0.05 or sc <= 0.05 or sc / so < 0.8 or sc / so > 1.25:
		return "coal in %.3f of digs against ore's %.3f: not about the same" % [sc, so]
	var notes := String(d.get("notes", ""))
	if not "seam of coal" in notes:
		return "the digging's notes don't say coal turns up: %s" % notes
	if not "seam" in String(defs.get_def("items", COAL).get("notes", "")):
		return "charcoal's notes don't say it comes from a seam"
	var page: String = Help.text("smithing", defs)
	if not "seam of coal" in page or not "dig for coal" in page:
		return "Help doesn't tell of coal seams, or of what digging for them costs"
	return _problems(w)


## The player digs out ground over a seam: the charcoal comes into the pack, and the toast and the
## event say it came from a seam of coal.
func the_player_strikes_a_coal_seam() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills["construction"] = 4.0
	_give(w, pc.inventory, "pickaxe", 1)
	var home: Rect2i = Places.area(w, Places.home_id(w, pc))
	var fc: Dictionary = defs.get_def("processes", DIG).finds[1]
	w.rng.seed = 77
	var tried := 0
	for r in range(2, 40):
		var ring := home.grow(r)
		for y in range(ring.position.y, ring.end.y):
			for x in range(ring.position.x, ring.end.x):
				var p := Vector2i(x, y)
				if not w.map.in_bounds(p) or not w.map.has_tag(p, "dig") or Spoil.refusal(w, defs, p) != "" or not Work.bears(p, COAL, float(fc.share)):
					continue
				var stand := Vector2i(-1, -1)
				for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if w.map.walkable(p + off) and w.structure_at(p + off) == null:
						stand = p + off
						break
				if stand.x < 0:
					continue
				pc.pos = stand
				tried += 1
				var t0 := w.time
				var had := Inventory.count(pc.inventory, COAL)
				Work._complete(w, defs, pc, DIG, p)
				w.time += 60
				var ev: Array = _digs_with(w, COAL, t0)
				if ev.is_empty():
					if tried > 20:
						return "twenty digs over seams and no coal"
					continue
				var got := Inventory.count(pc.inventory, COAL) - had
				var bits := ", ".join(Quality.made_bits(defs, ev[-1].data))
				var said: String = EventText.told(ev[-1], w, defs)
				print("   dig %d at %s: toast \"%s\"; \"%s\"" % [tried, p, bits, said])
				if got <= 0 or got != int(ev[-1].data.made[COAL]):
					return "the coal didn't come into the pack (%d)" % got
				if not "charcoal from a seam of coal" in bits or not "from a seam of coal" in said:
					return "the words don't name the seam: %s / %s" % [bits, said]
				if w.map.terrain_at(p) != Spoil.SPOIL:
					return "the ground dug for coal isn't spoil"
				return _problems(w)
	return "no seam of coal in reach of home (%d tried)" % tried


## A village given to mining, short of stone, digs out ground about it day by day; now and then a dig
## strikes coal, which goes into its stores, and its smith's household then smelts with it: the
## smelt is what it wants (not charcoal made from wood), and a day of it turns the ore and the coal
## into iron.
func a_mining_village_digs_coal_into_its_stores_and_smelts_it() -> String:
	var w := _world()
	var pid := "brackenford"
	_mining(w, pid)
	for it in [COAL, "iron", ORE, "firewood", "stone"]:
		_clear(w, pid, it)
	var smith = _who(w, "Orrin")
	var home: Rect2i = Places.area(w, pid)
	var store = Places.store(w, defs, smith, home)
	_give(w, store.storage, ORE, 8)
	_give(w, store.storage, "dried_berries", 300)
	w.pc_entity().pos = AWAY
	Tiers.update(w, defs)
	var digs := 0
	var days := 0
	while _held(w, pid, COAL) < 4 and days < 400:
		w.time += Clock.DAY
		days += 1
		_clear(w, pid, "stone")   # (always short: it keeps digging)
		_rest_land(w, pid)   # (1.3 century_strain: a land it knows worn holds it back; this counts finds)
		digs += Spoil.village_day(w, defs)
	var coal := _held(w, pid, COAL)
	var in_stores: int = Places.count_at(w, defs, home, COAL)
	var finds := _digs_with(w, COAL)
	print("   %d days, %d digs, %d striking coal: %d charcoal at home (%d in the stores)" % [days, digs, finds.size(), coal, in_stores])
	if coal < 4 or finds.is_empty():
		return "no coal from %d digs in %d days" % [digs, days]
	if in_stores <= 0:
		return "the coal didn't go into the stores"
	print("   \"%s\"" % EventText.told(finds[0], w, defs))
	if not "from a seam of coal" in EventText.told(finds[0], w, defs):
		return "the village's dig isn't told as a seam of coal"
	var pri := Priorities.of(w, defs, smith)
	var hc := String(pri.get("home_craft", {}).get("pid", ""))
	print("   %s's household wants: %s" % [smith.name, hc])
	if not hc.begins_with("smelt"):
		return "with ore and coal at home the smith's household wants %s, not a smelt" % hc
	var iron0 := _held(w, pid, "iron")
	HomeCrafts.member_day(w, defs, smith, home, 8.0)
	var iron := _held(w, pid, "iron")
	print("   a day's smelting: iron %d -> %d, charcoal %d -> %d" % [iron0, iron, coal, _held(w, pid, COAL)])
	if iron <= iron0 or _held(w, pid, COAL) >= coal:
		return "the coal wasn't smelted with (iron %d -> %d, charcoal %d -> %d)" % [iron0, iron, coal, _held(w, pid, COAL)]
	return _problems(w)


## The land kept at rest, its spoil out of mind (1.3 century_strain: a village eases off digging a
## land it knows worn, and these scenarios count what many digs find).
func _rest_land(w: World, pid: String) -> void:
	w.entities[int(w.place_ids[pid])].ai.erase("strain")
	w.entities[w.homestead].ai.erase(Spoil.KEY)


## The day step (Chronicle, the player away) runs the same digging: a mining village's dig strikes coal
## there too, and it reaches the village's stores.
func the_day_step_finds_coal_too() -> String:
	var why := ""
	for sd in [7, 8, 9]:   # (1.6: coal is under few tiles: one land's thirty digs can miss it)
		why = _coal_by_days(sd)
		if not why.contains("none striking coal"):
			return why
	return why


func _coal_by_days(p_seed: int) -> String:
	var w := _world(p_seed)
	var pids := []   # (1.5: every village given to mining: one has a handful of digs in it a season, and coal is in few of them)
	for p in w.map.places:
		if w.place_ids.has(String(p.id)) and not Places.members(w, String(p.id)).is_empty() and String(p.id) != "homestead":
			pids.append(String(p.id))
			_mining(w, String(p.id))
	w.pc_entity().pos = AWAY
	Tiers.update(w, defs)
	var days := 0
	while days < 160:
		for pid in pids:
			_clear(w, pid, "stone")
			_clear(w, pid, COAL)
		var t0 := w.time
		Chronicle.run_days(w, defs, 1)
		days += 1
		var ev := _digs_with(w, COAL, t0).filter(func(e): return Places.home_id(w, w.entities.get(int(e.who[0]))) in pids)
		if not ev.is_empty():
			var got := _held(w, Places.home_id(w, w.entities.get(int(ev[0].who[0]))), COAL)
			print("   day %d of the day step: %s; %d charcoal at home" % [days, EventText.told(ev[0], w, defs), got])
			if got <= 0:
				return "the day step's coal didn't reach the village"
			return _ledger(w)   # (the player stood off at AWAY through the days: only the ledger is asked)
	return "%d days of the day step, %d digs, none striking coal" % [days, _events(w, "made").filter(func(e): return String(e.data.get("process", "")) == DIG).size()]


# --- trade_errand_to_head -------------------------------------------------------------------------

## The player's village short of food with goods to trade, and a neighbour in reach with plenty
## (check_trade088's setup). Returns [home, neighbour], or [] with none.
func _home_short(w: World) -> Array:
	var hm: Dictionary = Rounds.home_market(w, defs)
	if hm.is_empty():
		return []
	var home := String(hm.id)
	var b := ""
	var best := INF
	for x in Rounds.markets(w, defs):
		var d: float = (x.mid as Vector2).distance_to(hm.mid)
		if d <= Rounds.REACH and d < best and not x.get("lone", false):
			best = d
			b = String(x.id)
	if b == "":
		return []
	for x in Rounds.markets(w, defs):
		if String(x.id) != b:
			_food_days(w, String(x.id), 0.0)
	_food_days(w, home, 0.5)
	var st = Raids.store_in(w, Places.area(w, home))
	_give(w, st.storage, "hide", 20)
	_give(w, st.storage, "poles", 30)
	_food_days(w, b, 40.0)
	return [home, b]


func _is_food(item: String) -> bool:
	return float(defs.get_def("items", item).get("properties", {}).get("nutrition", 0.0)) > 0.0


func _food_days(w: World, pid: String, days: float) -> void:
	for st in Places.stores(w, defs, Places.area(w, pid)):
		for sk in st.storage.duplicate():
			if _is_food(String(sk.item)):
				w.ledger_change(sk.item, -int(sk.qty))
				st.storage.erase(sk)
	var n: int = Places.food_days(w, defs, pid, Raids.per_day_food(defs)).people
	var nut := float(defs.get_def("items", FOOD).properties.nutrition)
	var units := ceili(days * maxi(1, n) * Raids.per_day_food(defs) / nut)
	var st = Raids.store_in(w, Places.area(w, pid))
	while units > 0:
		var k := mini(units, 200)
		_give(w, st.storage, FOOD, k)
		units -= k


## Days on until the player's home asks someone (at most 60). "" or why not.
func _ask(w: World, home: String, from := 0) -> String:
	var season_days := int(defs.config.calendar.season_days)
	for d in range(from, from + 60):
		w.time = (3 * season_days + 1 + d % 12) * Clock.DAY + (d / 12) * season_days * 4 * Clock.DAY + Rounds.SET_HOUR * Clock.HOUR   # (winter, another year; 1.6, ordinary_day_trade: in spring they'd gather more in the time)
		w.weather = {"day": Clock.day(w.time), "offset": 0.0}
		var pe = w.entities.get(int(w.place_ids[home]))
		pe.ai.erase("round_at")
		if Rounds.ask_home(w, defs, Rounds.markets(w, defs), Rounds.home_market(w, defs), Clock.day(w.time)):
			return ""
	return "the player's home never asked in 60 days (want %s)" % Rounds.reason(Rounds.home_market(w, defs))


## The new world's start village is headed by another (the player joined it): the villager who'd go
## and trade asks that head, never the player. A head who thinks well of them says yes and they set
## out with the goods; one who thinks little of them says not now and nothing leaves the stores.
func a_trade_errand_goes_to_the_head_not_the_player() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hb := _home_short(w)
	if hb.is_empty():
		return "the player's home isn't a market with a neighbour in reach"
	var home := String(hb[0])
	var head = Pacts.head_of(w, defs, home)
	if head == null or head.id == pc.id:
		return "setup: the start village should have a head other than the player"
	for m in Places.members(w, home):
		if m.id != head.id:
			Social.shift(w, head.id, m.id, 100.0)   # (the head thinks the world of them)
	var t0 := w.time
	var got := _ask(w, home)
	if got != "":
		return got
	if not Petitions.pending(w).is_empty() or not _events(w, "petitioned", t0).is_empty():
		return "the player was asked: %s" % [Petitions.pending(w)]
	var asked := _events(w, "round_asked_head", t0)
	if asked.is_empty():
		return "nobody asked the head"
	var ev: Dictionary = asked[-1]
	var c = w.entities.get(int(ev.who[0]))
	print("   \"%s\"" % EventText.told(ev, w, defs))
	if int(ev.who[1]) != head.id or c == null or c.id == pc.id or c.id == head.id:
		return "the wrong people: %s" % [ev.who]
	if int(ev.data.yes) != 1 or not c.ai.has("round") or int(c.ai.round.get("asked", 0)) != 1:
		return "the head who thinks the world of them didn't send them (%s)" % [c.ai.get("round")]
	if String(c.ai.round.to) != String(hb[1]):
		return "sent to %s, not %s" % [c.ai.round.to, hb[1]]
	# A head who thinks little of the one asking says not now.
	var w2 := _world()
	hb = _home_short(w2)
	var head2 = Pacts.head_of(w2, defs, home)
	for m in Places.members(w2, home):
		if m.id != head2.id:
			Social.shift(w2, head2.id, m.id, -200.0)
	var nos := 0
	var yeses := 0
	for i in 6:
		var before := _held(w2, home, "poles") + _held(w2, home, "hide")
		var since := w2.time
		got = _ask(w2, home, 61 * i)   # (each ask on days of its own)
		if got != "":
			return "cold head: " + got
		var ev2: Array = _events(w2, "round_asked_head", since)
		if ev2.is_empty():
			return "cold head: nobody asked them"
		if int(ev2[-1].data.yes) == 0:
			nos += 1
			if _held(w2, home, "poles") + _held(w2, home, "hide") != before or w2.living_people().any(func(o): return o.ai.has("round") and String(o.ai.round.get("from", "")) == home):
				return "goods left on a no"
			print("   \"%s\"" % EventText.told(ev2[-1], w2, defs))
			break
		yeses += 1
		for o in w2.living_people():
			if o.ai.has("round"):
				Rounds._finish(w2, defs, o)
	if nos == 0:
		return "a head who thinks nothing of them said yes %d times running" % yeses
	if not Petitions.pending(w2).is_empty():
		return "the player was asked"
	if not "asks its head first" in Help.text("trade", defs):
		return "Help doesn't say the head is asked"
	var p := _problems(w)
	return p if p != "" else _problems(w2)


## The same village with the player as its head: the villager asks the player (the petition), and
## nobody else is asked.
func the_player_who_heads_it_is_asked() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hb := _home_short(w)
	if hb.is_empty():
		return "the player's home isn't a market with a neighbour in reach"
	var home := String(hb[0])
	w.entities[int(w.place_ids[home])].ai["head"] = pc.id
	if not Pacts.player_heads(w, defs, home):
		return "setup: the player doesn't head %s" % home
	var t0 := w.time
	var got := _ask(w, home)
	if got != "":
		return got
	var p: Dictionary = Petitions.pending(w)
	if String(p.get("kind", "")) != Rounds.KIND:
		return "the player who heads it wasn't asked: %s" % [p]
	if not _events(w, "round_asked_head", t0).is_empty():
		return "someone else was asked too"
	print("   \"%s\"" % Petitions.words(w, defs, p))
	# A village founded by the player alone: theirs to head, and theirs to be asked.
	var w2 := _world(7, {"founds": true})
	hb = _home_short(w2)
	if not hb.is_empty() and Pacts.player_heads(w2, defs, String(hb[0])):
		got = _ask(w2, String(hb[0]))
		if got != "":
			return "founded: " + got
		if String(Petitions.pending(w2).get("kind", "")) != Rounds.KIND:
			return "the founder wasn't asked"
	return _problems(w)


## Saved and loaded: the village's digging (coal, stone, the spoil) and an errand sent by the head go
## on the same in both.
func a_reload_carries_on_the_same() -> String:
	var w := _world()
	var pid := "brackenford"
	_mining(w, pid)
	_clear(w, pid, "stone")
	w.pc_entity().pos = AWAY
	Tiers.update(w, defs)
	for i in 12:
		w.time += Clock.DAY
		_clear(w, pid, "stone")
		Spoil.village_day(w, defs)
	var w2 := _reload(w)
	for x in [w, w2]:
		for i in 40:
			x.time += Clock.DAY
			_clear(x, pid, "stone")
			Spoil.village_day(x, defs)
	print("   digging: %d spoil tiles and %d charcoal at home, and %d and %d after the reload" % [Spoil.tiles(w).size(), _held(w, pid, COAL), Spoil.tiles(w2).size(), _held(w2, pid, COAL)])
	if Spoil.tiles(w) != Spoil.tiles(w2) or _held(w, pid, COAL) != _held(w2, pid, COAL) or _held(w, pid, ORE) != _held(w2, pid, ORE):
		return "the digging went different ways after the reload"
	# the errand
	var t := _world()
	var hb := _home_short(t)
	if hb.is_empty():
		return "the player's home isn't a market"
	var home := String(hb[0])
	var head = Pacts.head_of(t, defs, home)
	for m in Places.members(t, home):
		if m.id != head.id:
			Social.shift(t, head.id, m.id, 100.0)
	var got := _ask(t, home)
	if got != "":
		return got
	var c = null
	for o in t.living_people():
		if o.ai.has("round") and String(o.ai.round.get("from", "")) == home:
			c = o
	if c == null:
		return "nobody set out"
	var t2 := _reload(t)
	var c2 = t2.entities.get(c.id)
	if c2 == null or not c2.ai.has("round") or c2.ai.round.hash() != c.ai.round.hash():
		return "the round didn't come back on load"
	Rounds._finish(t, defs, c)
	Rounds._finish(t2, defs, c2)
	var f1 := _held(t, home, FOOD)
	var f2 := _held(t2, home, FOOD)
	print("   errand: %s home with food at %d, and %d after the reload" % [c.name, f1, f2])
	if f1 != f2 or Petitions.pending(t2).size() != 0:
		return "the errand went different ways (%d v %d)" % [f1, f2]
	var p := _problems(w2)
	return p if p != "" else _problems(t2)
