extends SceneTree
## 0.97: minting (sim/systems/mint.gd, sim/systems/silver.gd). Silver veins lie on made maps by the
## rule (one or two, none on some, deep in hills, far from villages), on maps made now and, once, on
## older made maps loaded; only a village's head strikes, at its own mint, with a die; an ingot is
## exactly ten coin; coin's worth falls with what is struck, so prices rise; neighbours with no pact
## take it ill; an NPC head mints too, rarely; the die cracks now and then; the plan is found and
## bought, and wanted by a village that could use it; a reload mid-way goes on the same; the
## designer's world gets its veins once. tests/test_mint097.py runs it. Prints PASS/FAIL per
## scenario, then "ALL PASS" or "FAILED n". `-- --only <name> ...` runs just those; `--playtest
## <world.json>` the designer's world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Social := preload("res://sim/systems/social.gd")
const Grudges := preload("res://sim/systems/grudges.gd")
const Pacts := preload("res://sim/systems/pacts.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Building := preload("res://sim/systems/building.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Mint := preload("res://sim/systems/mint.gd")
const Silver := preload("res://sim/systems/silver.gd")
const Mapgen := preload("res://sim/systems/mapgen.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const UTC := "2026-12-21T00:00:00Z"
const AWAY := Vector2i(318, 126)   # Eastmere: Brackenford is out of the bubble from here

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var i := only.find("--playtest")
	if i >= 0 and i + 1 < only.size():
		playtest = only[i + 1]
		only = only.slice(0, i) + only.slice(i + 2)
	for name in ["veins_by_the_rule", "a_made_map_has_its_silver", "an_older_made_map_gets_the_same_silver_once",
			"only_the_head_strikes_at_its_own_mint", "the_player_strikes_as_head", "coin_debases_and_prices_rise",
			"neighbours_without_a_pact_take_it_ill", "an_npc_head_mints_rarely", "the_die_cracks_now_and_then",
			"the_plan_is_found_bought_and_wanted", "a_mint_on_the_outskirts_counts", "a_reload_mid_way_goes_on_the_same", "the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	w.checks = true
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers)
	return w


func _give(w: World, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _count(w: World, kind: String, since: int) -> int:
	var n := 0
	for ev in w.events:
		if ev.kind == kind and int(ev.t) >= since:
			n += 1
	return n


## Sets `e` as the head of `pid` (as Formations keeps it: the place entity's `head`).
func _make_head(w: World, pid: String, e) -> void:
	w.entities[int(w.place_ids[pid])].ai["head"] = e.id


## A mint raised at `pid`, inside its area, on open ground: the structure.
func _raise_mint(w: World, pid: String):
	var a: Rect2i = Places.area(w, pid)
	var mid := a.get_center()
	for r in range(0, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := mid + Vector2i(dx, dy)
				if not a.has_point(p) or not a.has_point(p + Vector2i(1, 1)):
					continue
				if Building.placement_problem(w, defs, "mint", p) == "" and _beside(w, {"type": "mint", "pos": [p.x, p.y]}) != Vector2i(-1, -1):
					return w.add_structure(defs, "mint", p)
	return null


## An open tile touching `s` (where someone stands to work at it), or (-1, -1).
func _beside(w: World, s: Dictionary) -> Vector2i:
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	for dy in range(-1, 3):
		for dx in range(-1, 3):
			var q := at + Vector2i(dx, dy)
			if dx >= 0 and dx <= 1 and dy >= 0 and dy <= 1:
				continue
			if w.map.walkable(q) and w.structure_at(q) == null and Fire.touches(defs, s, q):
				return q
	return Vector2i(-1, -1)


## Brackenford set to mint: its head knows the plan, a mint, a die and `ingots` ingots in its store.
func _brackenford_mint(w: World, ingots: int, die := true) -> Dictionary:
	var folk: Array = Places.members(w, "brackenford")
	var head = Places.head_of(w, defs, "brackenford")
	if head == null:
		head = folk[0]
		_make_head(w, "brackenford", head)
	if not Plans.knows(head, "mint"):
		Plans.learn(w, defs, head, "mint", "taught")
	var m = _raise_mint(w, "brackenford")
	if die:
		_give(w, m.storage, Mint.DIE, 1)
	if ingots > 0:
		_give(w, m.storage, Mint.INGOT, ingots)
	return {"head": head, "folk": folk, "mint": m, "home": Places.area(w, "brackenford")}


# --- scenarios --------------------------------------------------------------------------------

## The veins' count by the seed (none, one, two in the data's weights), and on a made-up land: veins
## on a deep hill's face far from a village, never in a lone boulder or beside the village.
func veins_by_the_rule() -> String:
	var weights: Array = defs.config.mint.veins
	var total := 0
	for x in weights:
		total += int(x)
	var counts := [0, 0, 0, 0]
	for sd in 4000:
		counts[Silver.veins_for(defs, sd)] += 1
	print("  veins by seed over 4000 seeds: none %d, one %d, two %d" % [counts[0], counts[1], counts[2]])
	for k in weights.size():
		var want := 4000.0 * float(weights[k]) / total
		if absf(counts[k] - want) > 0.15 * want:
			return "%d veins on %d seeds, %d expected" % [k, counts[k], roundi(want)]
	if counts[0] == 0:
		return "some maps have none"
	# A made-up land: 200 x 120 of grass, a big hill at x 140..180, a boulder near the village at (30, 20).
	var W := 200
	var H := 120
	var g := PackedByteArray()
	g.resize(W * H)
	g.fill(46)   # "."
	for y in range(20, 100):
		for x in range(140, 181):
			g[y * W + x] = Silver.ROCK_CHAR
	for y in range(18, 21):
		for x in range(28, 31):
			g[y * W + x] = Silver.ROCK_CHAR
	var places := [{"area": [10, 10, 30, 20]}]
	var sd := 0
	while Silver.veins_for(defs, sd) != 2:
		sd += 1
	var got := Silver.sites(defs, g, W, H, places, sd)
	print("  made-up land, seed %d: %s" % [sd, got])
	if got.is_empty():
		return "a seed with veins found none on a deep hill far from the village"
	for t in got:
		var x := int(t[0])
		var y := int(t[1])
		if g[y * W + x] != Silver.ROCK_CHAR or not Silver._face(g, W, H, x, y):
			return "a vein tile not on the hill's face (%d, %d)" % [x, y]
		if x < 130:
			return "a vein in the boulder by the village (%d, %d)" % [x, y]
	var g2 := g.duplicate()
	Silver.lay(g2, W, got)
	if Silver.sites(defs, g, W, H, places, sd) != got:
		return "the same land and seed gave other veins"
	# A village beside the hill: none closer than `far`.
	var near := Silver.sites(defs, g, W, H, [{"area": [120, 30, 40, 50]}], sd)
	for t in near:
		if Vector2(int(t[0]) - 140, int(t[1]) - 55).length() < float(defs.config.mint.far):
			return "a vein %s within %d of the village" % [t, int(defs.config.mint.far)]
	return ""


## A map made now carries its veins: laid in its terrain and listed in its meta, each a face of rock
## with open ground beside it, `far` from every place.
func a_made_map_has_its_silver() -> String:
	var sd := 5
	while Silver.veins_for(defs, sd) == 0:
		sd += 1
	Mapgen._made = {}
	var src: Dictionary = Mapgen.make(defs, sd)
	var list: Array = src.meta.get("silver", [])
	print("  seed %d (%d veins by the seed): %s" % [sd, Silver.veins_for(defs, sd), list])
	if not src.meta.has("silver"):
		return "a made map lists its silver (even none)"
	if list.is_empty():
		return "no vein on a seed that asks for %d" % Silver.veins_for(defs, sd)
	var w := int(src.meta.size[0])
	for t in list:
		var x := int(t[0])
		var y := int(t[1])
		if src.rows[y].unicode_at(x) != Silver.VEIN_CHAR:
			return "a listed vein %s isn't silver on the map" % [t]
		var open := false
		for o in Silver.NEAR4:
			var c: int = src.rows[y + o.y].unicode_at(x + o.x)
			open = open or (c != Silver.ROCK_CHAR and c != Silver.VEIN_CHAR and c != Silver.STREAM_CHAR)
		if not open:
			return "a vein %s with nowhere to stand and dig" % [t]
		for p in src.meta.places:
			var a: Array = p.area
			var m := Vector2(int(a[0]) + int(a[2]) / 2, int(a[1]) + int(a[3]) / 2)
			if (m - Vector2(x, y)).length() < float(defs.config.mint.far) - 1.0:
				return "a vein %s near %s" % [t, p.id]
	var none := 0
	while Silver.veins_for(defs, none) != 0:
		none += 1
	print("  seed %d has none by the seed" % none)
	return ""


## An older made map (saved before silver: no `silver` in its meta, its terrain without veins) is given
## the veins a map made today from that seed gets, once: saved and loaded again, nothing changes.
func an_older_made_map_gets_the_same_silver_once() -> String:
	var sd := 5
	while Silver.veins_for(defs, sd) == 0:
		sd += 1
	Mapgen._made = {}
	var w := World.new()
	w.found(defs, sd, UTC, true, {"map": "made"})
	w._defs = defs
	var now: Array = w.map_meta().get("silver", [])
	var d: Dictionary = JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t")))   # (a copy: the world's own map form is left alone)
	var made_terrain := String(d.map.made.terrain)
	# make it as an older save had it: no list, rock where the veins are
	var made: Dictionary = d.map.made
	var got: Dictionary = Mapgen.from_save(defs, made)
	var rows: PackedStringArray = got.src.rows
	for t in now:
		var r := rows[int(t[1])]
		rows[int(t[1])] = r.substr(0, int(t[0])) + "^" + r.substr(int(t[0]) + 1)
	made["terrain"] = Mapgen.terrain_form(rows)
	made.meta.erase("silver")
	var old_json := Codec.to_json(d)
	var r1 := Codec.from_dict(JSON.parse_string(old_json), defs)
	if r1.world == null:
		return "the older form didn't load: %s" % [r1.error]
	var w1: World = r1.world
	var stamped: Array = w1.map_meta().get("silver", [])
	print("  made now: %s; the older map stamped: %s" % [now, stamped])
	if JSON.stringify(stamped) != JSON.stringify(now):
		return "the older map got other veins than the made one"
	for t in stamped:
		if w1.map.terrain_at(Vector2i(int(t[0]), int(t[1]))) != Mint.VEIN:
			return "a stamped vein %s isn't silver on the loaded map" % [t]
	var d1 := Codec.to_dict(w1, defs, "t")
	if not d1.map.made.meta.has("silver"):
		return "the stamp is saved"
	var r2 := Codec.from_dict(JSON.parse_string(Codec.to_json(d1)), defs)
	var d2 := Codec.to_dict(r2.world, defs, "t")
	d1.erase("saved_at_utc")
	d2.erase("saved_at_utc")
	if Codec.to_json(d1) != Codec.to_json(d2):
		return "loaded again, the world changed (stamped twice?)"
	if String(d2.map.made.terrain) != made_terrain:
		return "the stamped terrain isn't the made map's"
	return _problems(w1)


## Only a village's head strikes, at its own mint, with a die (pack or the mint's store); a strike
## spends one ingot for exactly ten coin, every time, whatever the smith's skill.
func only_the_head_strikes_at_its_own_mint() -> String:
	var w := _world()
	var b := _brackenford_mint(w, 3, false)
	var head = b.head
	var other = null
	for o in b.folk:
		if o != head and o.kind == "person":
			other = o
			break
	var at := _beside(w, b.mint)
	head.pos = at
	head.action = null
	var why: String = Work.check(w, defs, head, Mint.STRIKE).why
	print("  head %s, no die: '%s'" % [head.name, why])
	if not why.contains("die"):
		return "a head with no die strikes (%s)" % why
	_give(w, b.mint.storage, Mint.DIE, 1)
	if other != null:
		other.pos = at
		why = Work.check(w, defs, other, Mint.STRIKE).why
		print("  %s, not the head: '%s'" % [other.name, why])
		if not why.begins_with("Only the head"):
			return "someone not the head may strike (%s)" % why
	var pc := w.pc_entity()
	pc.pos = at
	why = Work.check(w, defs, pc, Mint.STRIKE).why
	print("  the player, at another village's mint: '%s'" % why)
	if why == "":
		return "the player strikes at another village's mint"
	head.pos = at + Vector2i(0, 30)
	why = Work.check(w, defs, head, Mint.STRIKE).why
	if why == "":
		return "a head strikes away from any mint"
	head.pos = at
	why = Work.check(w, defs, head, Mint.STRIKE).why
	if why != "":
		return "the head, at their mint with a die and an ingot, can't strike: %s" % why
	for sk in [0.0, 60.0]:
		head.skills["smithing"] = sk
		var coin0 := Inventory.count(head.inventory, "coin")
		var ing0 := Inventory.count(b.mint.storage, Mint.INGOT) + Inventory.count(head.inventory, Mint.INGOT)
		Work._complete(w, defs, head, Mint.STRIKE, null)
		var dc := Inventory.count(head.inventory, "coin") - coin0
		var di := ing0 - Inventory.count(b.mint.storage, Mint.INGOT) - Inventory.count(head.inventory, Mint.INGOT)
		print("  smithing %d: %d coin for %d ingot" % [int(sk), dc, di])
		if dc != 10 or di != 1:
			return "a strike at smithing %d gave %d coin for %d ingots (10 for 1)" % [int(sk), dc, di]
	if Mint.minted(w) != 20:
		return "the land's coin struck is %d, not 20" % Mint.minted(w)
	if _count(w, "coin_struck", 0) != 2:
		return "each strike is an event"
	return _problems(w)


## 0.97 (the designer, 2026-12-21: "Outskirts count"): a mint just outside the village's area, on its
## outskirts, is the village's own: found for it, and its head strikes there.
func a_mint_on_the_outskirts_counts() -> String:
	var w := _world()
	var a: Rect2i = Places.area(w, "brackenford")
	var m = null
	for r in range(1, 12):
		for p in [Vector2i(a.end.x + r, a.get_center().y), Vector2i(a.position.x - r - 1, a.get_center().y), Vector2i(a.get_center().x, a.end.y + r), Vector2i(a.get_center().x, a.position.y - r - 1)]:
			if m != null:
				break
			if a.has_point(p) or not Places.on_outskirts(w, a, p) or Building.placement_problem(w, defs, "mint", p) != "":
				continue
			if _beside(w, {"type": "mint", "pos": [p.x, p.y]}) == Vector2i(-1, -1):
				continue
			m = w.add_structure(defs, "mint", p)
	if m == null:
		return "no outskirts tile for a mint at Brackenford"
	if Mint.mint_at(w, defs, a, "brackenford") != m:
		return "the outskirts mint at %s isn't found as Brackenford's" % str(m.pos)
	var head = Places.head_of(w, defs, "brackenford")
	if head == null:
		head = Places.members(w, "brackenford")[0]
		_make_head(w, "brackenford", head)
	if not Plans.knows(head, "mint"):
		Plans.learn(w, defs, head, "mint", "taught")
	_give(w, m.storage, Mint.DIE, 1)
	_give(w, m.storage, Mint.INGOT, 1)
	head.pos = _beside(w, m)
	head.action = null
	var why: String = Work.check(w, defs, head, Mint.STRIKE).why
	print("  outskirts mint at %s; the head beside it: '%s'" % [str(m.pos), why])
	if why != "":
		return "the head can't strike at the outskirts mint: %s" % why
	return _problems(w)


## The player, head of their own home, strikes through Do like anyone (parity).
func the_player_strikes_as_head() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	_make_head(w, home, pc)
	Plans.learn(w, defs, pc, "mint", "taught")
	var m = _raise_mint(w, home)
	if m == null:
		return "no room at home for a mint"
	_give(w, pc.inventory, Mint.DIE, 1)
	_give(w, pc.inventory, Mint.INGOT, 2)
	pc.pos = _beside(w, m)
	var coin0 := Inventory.count(pc.inventory, "coin")
	var err := Commands.apply(w, defs, {"type": "work", "process": Mint.STRIKE, "repeat": false})
	if err != "":
		return "the player can't strike at home: %s" % err
	Sim.run(w, defs, Work.labour_seconds(defs, pc, Mint.STRIKE) + Clock.MINUTE)
	var got := Inventory.count(pc.inventory, "coin") - coin0
	print("  the player struck %d coin; land's coin struck %d; coin now worth %.2f" % [got, Mint.minted(w), Trade.coin_worth(w, defs)])
	if got != 10:
		return "the player's strike gave %d coin, not 10" % got
	var hist := false
	for ev in w.homestead_history:
		hist = hist or ev.kind == "coin_struck"
	if not hist:
		return "the player's strike is in the home's history"
	return _problems(w)


## Coin's worth is coin_value while none is struck, and falls as it is: prices in coin rise (a
## villager's worth of food in coin, a far trader's dealing).
func coin_debases_and_prices_rise() -> String:
	var w := _world()
	var cv := float(defs.config.trade.coin_value)
	if absf(Trade.coin_worth(w, defs) - cv) > 1e-9:
		return "with none struck, coin is worth %s, not %s" % [Trade.coin_worth(w, defs), cv]
	var orrin = null
	for o in Places.members(w, "brackenford"):
		orrin = o
		break
	var food := "dried_berries"
	var p0: float = Trade.value(w, defs, orrin, food) / Trade.value(w, defs, orrin, "coin")
	var hs = w.entities[w.homestead]
	var rows := []
	for m in [0, 100, 400, 1200]:
		hs.ai["minted"] = m
		var price: float = Trade.value(w, defs, orrin, food) / Trade.value(w, defs, orrin, "coin")
		rows.append("%d struck: coin %.2f, %s %.2f coin" % [m, Trade.coin_worth(w, defs), food, price])
	print("  " + "; ".join(rows))
	hs.ai["minted"] = 400
	var half: float = Trade.coin_worth(w, defs) / cv
	if absf(half - 0.5) > 0.01:
		return "at `supply` struck, coin is worth %.2f of what it was, not a half" % half
	var p1: float = Trade.value(w, defs, orrin, food) / Trade.value(w, defs, orrin, "coin")
	if p1 <= p0 * 1.9:
		return "with coin at half, %s should cost about twice as much coin (%.2f against %.2f)" % [food, p1, p0]
	if absf(Trade.base_worth(defs, "coin") - cv) > 1e-9:
		return "coin's plentiful worth stays the data's (%s)" % Trade.base_worth(defs, "coin")
	return ""


## A strike angers the heads of villages within a pact's reach that have no pact with the striker's
## village (regard down, a grudge), and not one that has a pact.
func neighbours_without_a_pact_take_it_ill() -> String:
	var w := _world()
	var b := _brackenford_mint(w, 4)
	var ns: Array = Mint.neighbours(w, defs, "brackenford")
	print("  Brackenford's neighbours in reach with no pact: %s" % [ns])
	if ns.is_empty():
		return "Brackenford has villages in reach with no pact (the slice map: the homestead, Eastmere...)"
	var heads := {}
	for pid in ns:
		var h = Places.head_of(w, defs, String(pid))
		if h != null and h.kind == "person" and h != b.head:
			heads[pid] = h
	var before := {}
	for pid in heads:
		before[pid] = Social.opinion(w, heads[pid].id, b.head.id)
	var pact_with := ""
	for pid in heads:
		if heads[pid].id != w.pc:
			pact_with = String(pid)
			break
	if pact_with != "":
		Pacts.make(w, defs, "alliance", "brackenford", pact_with, 0, false, "agreed")
	if not Pacts.between(w, "brackenford", pact_with).is_empty() and pact_with in Mint.neighbours(w, defs, "brackenford"):
		return "a village with a pact is still angered"
	var angered: Array = Mint.after_strike(w, defs, b.head, "brackenford", 10, [])
	for pid in heads:
		var after: float = Social.opinion(w, heads[pid].id, b.head.id)
		var g: Dictionary = Grudges.between(w, heads[pid].id, b.head.id)
		print("  %s (%s): regard %.1f -> %.1f, grudge %s%s" % [pid, heads[pid].name, before[pid], after, g.get("state", {}), " (pact)" if pid == pact_with else ""])
		if pid == pact_with:
			if after < before[pid] - 1e-6 or heads[pid].id in angered:
				return "%s has a pact and still took it ill" % pid
		elif heads[pid].id == w.pc:
			if after < before[pid] - 1e-6 or not g.is_empty():
				return "the player's own regard and grudges are theirs to hold, not a strike's to set"
		else:
			if after > before[pid] - float(defs.config.mint.regard) + 0.5 or g.is_empty():
				return "%s's head didn't take it ill (%.1f -> %.1f, grudge %s)" % [pid, before[pid], after, g]
	var g2: Dictionary = {}
	for pid in heads:
		if pid != pact_with and heads[pid].id != w.pc:
			var h0 := int(Grudges.between(w, heads[pid].id, b.head.id).get("state", {}).get("h", 0))
			Mint.after_strike(w, defs, b.head, "brackenford", 10, [])
			g2 = Grudges.between(w, heads[pid].id, b.head.id)
			if int(g2.get("state", {}).get("h", 0)) <= h0:
				return "a second strike heats the grudge"
			break
	return _problems(w)


## An NPC head who knows the plan, with a mint, a die, and an ingot at home, strikes on the days its
## hash passes (about `npc_chance` of them); without the plan, or with coin worth too little, none.
## With silver at home and no die, a smith of 25 with a forge and iron cuts one; with a vein near and a
## pickaxe at home, someone digs.
func an_npc_head_mints_rarely() -> String:
	var w := _world()
	var b := _brackenford_mint(w, 30)
	w.pc_entity().pos = AWAY
	Tiers.update(w, defs)
	var days := 0
	var strikes := 0
	for dd in 60:
		w.time += Clock.DAY
		var before := _count(w, "coin_struck", 0)
		Mint.day(w, defs)
		strikes += _count(w, "coin_struck", 0) - before
		days += 1
		if Inventory.count(b.mint.storage, Mint.DIE) <= 0:
			_give(w, b.mint.storage, Mint.DIE, 1)   # (a cracked die replaced: the count is of strikes)
	print("  60 days: Brackenford's head struck %d times (minted %d, coin now %.2f)" % [strikes, Mint.minted(w), Trade.coin_worth(w, defs)])
	var want := 60.0 * float(defs.config.mint.npc_chance)
	if strikes < want * 0.4 or strikes > want * 1.8:
		return "%d strikes in 60 days; about %d expected" % [strikes, roundi(want)]
	# Coin worth too little: no more.
	w.entities[w.homestead].ai["minted"] = 100000
	if Mint.npc_strike(w, defs, b.head, "brackenford", b.home):
		return "struck with coin worth %.3f" % Trade.coin_worth(w, defs)
	w.entities[w.homestead].ai["minted"] = 0
	# Without the plan: nothing.
	b.head.ai["plans"] = (b.head.ai.get("plans", []) as Array).filter(func(t): return String(t) != "mint")
	if Plans.knows(b.head, "mint"):
		return "(the test couldn't unlearn the plan)"
	if Mint.npc_turn(w, defs, "brackenford") != "":
		return "a head without the plan worked toward coin"
	Plans.learn(w, defs, b.head, "mint", "taught")
	# No die, silver at home, a smith of 25, a forge and iron: the die is cut.
	var n := Inventory.count(b.mint.storage, Mint.DIE)
	Inventory.take(b.mint.storage, Mint.DIE, n)
	w.ledger_change(Mint.DIE, -n)
	n = Inventory.count(b.mint.storage, Mint.INGOT)
	Inventory.take(b.mint.storage, Mint.INGOT, n)
	w.ledger_change(Mint.INGOT, -n)
	_give(w, b.mint.storage, Mint.ORE, 3)
	var smith = null
	for o in b.folk:
		if o.kind == "person" and o.alive:
			smith = o
	smith.skills["smithing"] = 26.0
	var forge = null
	for s in Places.in_area(w, b.home):
		if "forge" in defs.get_def("structures", String(s.type)).get("station_tags", []):
			forge = s
	if forge == null:
		return "(Brackenford has a forge on the slice map)"
	_give(w, Places.store(w, defs, b.head, b.home).storage, "iron", 2)
	var turn := Mint.npc_turn(w, defs, "brackenford")
	print("  no die, ore at home, %s a smith of 26: '%s'" % [smith.name, turn])
	if turn != "die" or Places.count_at(w, defs, b.home, Mint.DIE) + Inventory.count(smith.inventory, Mint.DIE) < 1:
		return "the die wasn't cut (%s)" % turn
	# No silver at all: a vein near and a pickaxe at home, someone digs.
	n = Places.count_at(w, defs, b.home, Mint.ORE)
	Places.take_at(w, defs, b.home, Mint.ORE, n)
	w.ledger_change(Mint.ORE, -n)
	var mid: Vector2i = b.home.get_center()
	w.map_meta()["silver"] = [[mid.x + 40, mid.y]]   # (the slice map has none: one set by hand for the test)
	_give(w, Places.store(w, defs, b.head, b.home).storage, "pickaxe", 1)
	turn = Mint.npc_turn(w, defs, "brackenford")
	var ore := Places.count_at(w, defs, b.home, Mint.ORE)
	for o in b.folk:
		ore += Inventory.count(o.inventory, Mint.ORE)
	print("  a vein 40 tiles off, a pickaxe at home: '%s', %d ore" % [turn, ore])
	w.map_meta().erase("silver")
	if turn != "dug" and turn != "struck" or ore < 1:
		return "nobody dug the vein (%s)" % turn
	return _problems(w)


## The die cracks on about `die_cracks` of strikes (the world's rng), and is gone when it does.
func the_die_cracks_now_and_then() -> String:
	var w := _world()
	var b := _brackenford_mint(w, 0, false)
	var cracks := 0
	var tries := 600
	for k in tries:
		_give(w, b.mint.storage, Mint.DIE, 1)
		Mint.after_strike(w, defs, b.head, "brackenford", 0, b.mint.storage)
		if Inventory.count(b.mint.storage, Mint.DIE) == 0:
			cracks += 1
		else:
			Inventory.take(b.mint.storage, Mint.DIE, 1)
			w.ledger_change(Mint.DIE, -1)
	var want := tries * float(defs.config.mint.die_cracks)
	print("  %d cracks in %d strikes (about %d expected)" % [cracks, tries, roundi(want)])
	if cracks < want * 0.4 or cracks > want * 2.0:
		return "%d cracks in %d strikes" % [cracks, tries]
	return _problems(w)


## The mint is plan-gated; its written plan teaches it; a market town's trader carries it; ruins may
## give it; a village whose head knows it, with silver and a die at home, wants one raised.
func the_plan_is_found_bought_and_wanted() -> String:
	if not Plans.needs_plan(defs, "mint"):
		return "the mint needs a plan"
	if String(defs.get_def("items", "written_plan_mint").get("teaches_plan", "")) != "mint":
		return "the written plan teaches the mint"
	var sold := false
	for g in defs.config.far.kinds.market.makes:
		sold = sold or String(g.item) == "written_plan_mint"
	if not sold:
		return "a market town's traders carry the plan"
	var w := _world()
	var pc := w.pc_entity()
	var seen := false
	for k in 400:
		var got := Plans.find(w, defs, pc)
		if Plans.found_key == "structure:mint":
			seen = true
			break
		Inventory.take(pc.inventory, got, 1)
		w.ledger_change(got, -1)
	if not seen:
		return "ruins never turned up the mint's plan in 400 finds"
	var folk: Array = Places.members(w, "brackenford")
	var head = Places.head_of(w, defs, "brackenford")
	if head == null:
		head = folk[0]
		_make_head(w, "brackenford", head)
	var home := Places.area(w, "brackenford")
	var want0 := Buildings.want(w, defs, "brackenford", home, folk, false)
	Plans.learn(w, defs, head, "mint", "taught")
	head.skills["construction"] = maxf(float(head.skills.get("construction", 0.0)), 10.0)   # (the mint's min_level)
	var store = Places.store(w, defs, head, home)
	_give(w, store.storage, Mint.INGOT, 2)
	_give(w, store.storage, Mint.DIE, 1)
	_give(w, store.storage, "stone", 40)
	var wants := Mint.wants_mint(w, defs, "brackenford", home, folk)
	var want1 := Buildings.want(w, defs, "brackenford", home, folk, false)
	print("  Brackenford's building want, before: %s; knowing the mint, silver and a die at home: %s (wants_mint %s)" % [want0.get("type", "none"), want1.get("type", "none"), wants])
	if not wants:
		return "a village with the plan, silver, and a die wants a mint"
	if Mint.wants_mint(w, defs, Places.home_id(w, pc), Places.area(w, Places.home_id(w, pc)), Places.members(w, Places.home_id(w, pc))):
		return "the player's home never wants one by itself"
	return ""


## Saved and loaded with a strike's worth on the land, a grudge held, and an NPC head minting, the
## world goes on the same.
func a_reload_mid_way_goes_on_the_same() -> String:
	var w := _world()
	var b := _brackenford_mint(w, 20)
	_give(w, b.mint.storage, Mint.DIE, 8)   # (one cracks on a few strikes in a hundred: spares, so luck isn't what is tested)
	w.pc_entity().pos = AWAY
	Tiers.update(w, defs)
	Mint.after_strike(w, defs, b.head, "brackenford", 10, b.mint.storage)
	var chance = defs.config.mint.npc_chance
	defs.config.mint["npc_chance"] = 1.0   # (every day a strike, so the reload is tested on them: put back below)
	Sim.run(w, defs, Clock.DAY)
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null:
		return "didn't load: %s" % [r.error]
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	if Mint.minted(w2) != Mint.minted(w):
		return "the coin struck didn't survive the reload (%d, %d)" % [Mint.minted(w), Mint.minted(w2)]
	var t0 := w.time
	Sim.run(w, defs, 3 * Clock.DAY)
	Sim.run(w2, defs, 3 * Clock.DAY)
	defs.config.mint["npc_chance"] = chance
	var a: Dictionary = Codec.to_dict(w, defs, "t")
	var c: Dictionary = Codec.to_dict(w2, defs, "t")
	a.erase("saved_at_utc")
	c.erase("saved_at_utc")
	print("  three days after the reload: %d and %d strikes; minted %d and %d" % [_count(w, "coin_struck", t0), _count(w2, "coin_struck", t0), Mint.minted(w), Mint.minted(w2)])
	if _count(w, "coin_struck", t0) < 2:
		return "the head should have struck on most of those days"
	if Codec.to_json(a) != Codec.to_json(c):
		return "the reloaded world went another way"
	return _problems(w)


## The designer's world: its made map gets its veins on load, once (said: where and how many); saved
## and loaded again it's the same; it runs a day.
func the_designers_world() -> String:
	if playtest == "":
		print("  (no --playtest world given: skipped)")
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read " + playtest
	var raw = JSON.parse_string(f.get_as_text())
	var had: bool = raw.map.has("made") and raw.map.made.meta.has("silver")
	var r := Codec.from_dict(raw, defs)
	if r.world == null:
		return "didn't load: %s" % [r.error]
	var w: World = r.world
	w._defs = defs
	var before: Array = Array(Invariants.check(w, defs))
	var list: Array = Mint.veins(w)
	var home := Places.home_id(w, w.pc_entity())
	var mid: Vector2i = Places.area(w, home).get_center() if home != "" else w.pc_entity().pos
	var near := []
	for t in list:
		var p := Vector2i(int(t[0]), int(t[1]))
		var closest := ""
		var cd := 1 << 20
		for pl in w.map.places:
			var d := roundi(Vector2(pl.area.get_center() - p).length())
			if d < cd:
				cd = d
				closest = Places.label(w, String(pl.id))
		near.append("%s (%s, %d tiles from home; nearest place %s at %d)" % [p, w.map.terrain_at(p), roundi(Vector2(p - mid).length()), closest, cd])
	print("  map %s, seed %s: had silver already %s; veins (%d by the seed): %s" % [w.map.id, w.map_made.get("seed", "?"), had, Silver.veins_for(defs, int(String(w.map_made.get("seed", "0")).to_int())), near])
	for t in list:
		if w.map.terrain_at(Vector2i(int(t[0]), int(t[1]))) != Mint.VEIN:
			return "a listed vein isn't silver on the map"
	var d1 := Codec.to_dict(w, defs, "t")
	var r2 := Codec.from_dict(JSON.parse_string(Codec.to_json(d1)), defs)
	var d2 := Codec.to_dict(r2.world, defs, "t")
	if String(d1.map.made.terrain) != String(d2.map.made.terrain) or JSON.stringify(d1.map.made.meta.get("silver")) != JSON.stringify(d2.map.made.meta.get("silver")):
		return "loaded again, the map changed"
	print("  coin worth %.2f (minted %d); heads who know the mint: %d" % [Trade.coin_worth(w, defs), Mint.minted(w), _knowers(w)])
	var t_run := Time.get_ticks_msec()
	Sim.run(w, defs, Clock.DAY)
	print("  a day run in %.1f s" % ((Time.get_ticks_msec() - t_run) / 1000.0))
	var after: Array = Array(Invariants.check(w, defs))
	var fresh := after.filter(func(p): return not p in before)
	return "" if fresh.is_empty() else "new invariant problems: %s" % [fresh]


func _knowers(w: World) -> int:
	var n := 0
	for p in w.map.places:
		var h = Places.head_of(w, defs, String(p.id))
		if h != null and Plans.knows(h, "mint"):
			n += 1
	return n
