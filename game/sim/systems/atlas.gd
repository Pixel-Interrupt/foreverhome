extends RefCounted
## 0.79 Here Be Dragons (docs/ROADMAP.md "## 0.79 Here Be Dragons"): the world is many maps.
##
## **The cylinder.** COLS maps around by ROWS: it wraps east-west (going east long enough brings you
## back), and the north and south edges of the top and bottom rows are the world's end. A map is a
## cell, its key "c,r". `world.atlas` (the live World's; saved on its own as atlas.json by
## sim/save/store.gd, never in the map's file) holds the cylinder: every map's **summary** (its name,
## its seed, and its villages in the far places' whole-number form: name, kind, people, food in
## hundredths of a person-day), which map is live, the player's home map and the ids handed out.
##
## **One live map at a time.** The live map is a World as every world before 0.79 was; `world.cell`
## says where it lies. A map left is **frozen**: written once to its own file (Store.freeze_map) and
## never simulated while you play elsewhere. Coming back, it is **caught up** with the skip-ahead
## engine (Chronicle's day step, the skip's own begin without the player stepping back:
## `catch_up_begin`), a day at a time for the whole days it stood (at most CATCH_UP_MOST); the hours
## left over pass untold. The away card says what happened (`caught_up` on the map's log).
##
## **A summarised map** is built in full the first time anyone arrives (`build`): its map made from
## its seed by mapgen, the summary's villages as `wishes` (each its name and kind, its people within
## FOLK_LEAST..FOLK_MOST, its food), founded `BUILD_DAYS` ago with nobody of the player's there, and
## caught up to now like any frozen map, so it has fields, graves and history. Once per map.
##
## **Crossing an edge** (`depart` on the map left, `arrive` on the next): the player, the people of
## their band within PARTY_REACH tiles (following them, or of a band they lead), the band's own group,
## and the animals the player's party keeps at heel or leads go across, with their packs. On the map
## left they stay as **stubs**: the same entity, `alive` false, `ai.away` {to, t}, `cause` "away",
## no pack (it left the ledger), so their bonds and regard there wait for them and nothing simulates
## them (the day step and every system read the living). The bonds and regard among the party cross
## with them; their bonds with those left behind stay where they were made. Arriving, a stub of theirs
## on the next map is replaced by them (its bonds there wake), and they stand at the matching edge.
## Ids never clash: `next_id` is handed on across the cylinder (`atlas.next_id`).
##
## **Moving for good.** The player's home is the map where they have a home bond (`home_key`). A home
## bond on any other map is let go when they next arrive there (`moved_on`). `leave_home` lets go of
## home where it is (the player wanders). **Leave band** (`send_home`): a band led onto another map
## goes back to its own frozen map without the player: taken off this map and queued in
## `atlas.arrivals`; their home map takes them back, at home, before its catch-up.
##
## **The far places stay** (far.gd, per map), now tied to the summaries: a far place may name the
## map and village it stands for (`map`, `v`). Whenever a map is loaded (`sync_far`), a far place
## whose map has been built takes that village's people and food, and one gone (razed, salted or
## empty) is `gone`: no traders, bands or migrants come from it and it is never resettled.
## A summary changes only when its map is frozen (`summarise`) or built.
##
## Everything here is whole numbers and words; nothing draws on `world.rng` (the summaries and seeds
## come from a hash of the world's seed and the cell).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Entity := preload("res://sim/state/entity.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")

const V := 1
const COLS := 10
const ROWS := 5               # 1.0 (climate_rows): a new world is five deep (cold, temperate, equatorial, temperate, cold: systems/climate.gd); a world made before keeps the four it was made with (`atlas.rows`: read it, never this)
const VILLAGES := 10           # a summary's villages (mapgen's `villages`)
const BUILD_DAYS := 30         # a summarised map built on first arrival has lived this long (two seasons: a day of a new map is ~1.1 s on a quiet dev PC, its first ~11 s, so a year was over a minute there and more on the phone)
const CATCH_UP_MOST := 60      # a frozen map is caught up at most a year a day at a time; longer away, the rest passes untold (the designer's home map is ~3 s a day)
const PARTY_REACH := 8         # tiles: the band this near the player crosses with them
const FOLK_LEAST := 2
const FOLK_MOST := 12          # a far place's people carried into its village, at most (0.80: was 8; 12 is also mapgen's most for a wished village. Measured: a village of 20 cost its tier-1 hour 2.2x a village of 8's, the crossing +27 s on the dev PC, and lost half its people to exodus within a month)
const FAR_DIV := 2.0           # 0.80: a far place from before 0.79 counts this many of its country for each who lives in its village (was 3: Oxley's 24 were 8, now 12); `sync_far` multiplies back by it
const LEAN_SPARE := 8          # 0.80: days into spring a village founded in autumn or winter is provisioned for (`provision`)
const FOUND_FOOD := "dried_berries"
const FOUND_FUEL := "firewood"
const FOOD_LEAST := 0.5        # 0.80: a built village's founding food, at least this share of a usual village's (`food_each` a head)
const HOME_KEY := "0,1"        # where a world from before 0.79 takes its place
const GOODS_MOST := 10         # 0.85: a summary keeps this many of a village's goods to spare (its traders carry them)
const GOODS_KEEP_DAYS := 20.0  # 0.85: ...food beyond this many days a head (Trip.FOOD_KEEP_DAYS)
const FAR_EACH := 3            # far places beyond each gate of a new world's map (its neighbour's villages)
static var build_days := BUILD_DAYS        # (the checks set these smaller: a build's year is a minute or more on the dev PC)
static var catch_up_most := CATCH_UP_MOST
static var folk_most := FOLK_MOST          # (0.80: the measuring tool tries others)
static var far_div := FAR_DIV              # (0.80: likewise)
static var watch := Callable()             # (0.80: tools only: (world, stage, day) as a map is built and caught up)
const LAND_TAILS := ["moor", "wold", "dale", "fen", "mark", "weald", "holm", "march", "downs", "vale"]

const NIGHT := "res://sim/systems/night.gd"
const TRIP := "res://sim/systems/trip.gd"
const TIER3 := "res://sim/systems/tier3.gd"
const TIERS := "res://sim/systems/tiers.gd"
const RAFTS := "res://sim/systems/rafts.gd"
const ANIMALS := "res://sim/systems/animals.gd"
const CHRONICLE := "res://sim/systems/chronicle.gd"
const PRIORITIES := "res://sim/systems/priorities.gd"
const ORDERS := "res://sim/systems/orders.gd"
const INVENTORY := "res://sim/systems/inventory.gd"
const WEATHER := "res://sim/systems/weather.gd"
const GROUPS := "res://sim/systems/groups.gd"
const SALLY := "res://sim/systems/sally.gd"
const COMBAT := "res://sim/systems/combat.gd"
const SALT := "res://sim/systems/salt.gd"
const MAPGEN := "res://sim/systems/mapgen.gd"
const WORLD := "res://sim/state/world.gd"
const LANDS := "res://sim/systems/lands.gd"
const VILLAGES_SCRIPT := "res://sim/systems/villages.gd"

## far.json kinds <-> mapgen's village kinds (a far place becomes a village of the nearest kind).
const FAR_TO_MADE := {"grainland": "farmers", "weavers": "weavers", "ironworks": "smiths", "hunters": "hunters", "market": "traders"}
const MADE_TO_FAR := {"farmers": "grainland", "weavers": "weavers", "smiths": "ironworks", "hunters": "hunters", "traders": "market",
		"guards": "ironworks", "healers": "grainland", "fishers": "hunters", "herders": "weavers", "wisefolk": "market"}

## Directions across an edge, and their words.
const EAST := Vector2i(1, 0)
const WEST := Vector2i(-1, 0)
const NORTH := Vector2i(0, -1)
const SOUTH := Vector2i(0, 1)

## ai keys a person sheds when they cross: what they were about on the map they left.
const SHED := ["goal", "next_think", "idle_until", "farm_field", "claim", "visit", "wandering", "commit", "calling", "summon",
		"raid", "promise", "come", "haul", "muster", "homeward", "trail", "t3", "work_for", "fetch", "lay",
		"boat", "convoy"]   # 0.84 (boats): a boat to take, a convoy kept: the map left's


# --- the cylinder ----------------------------------------------------------------------------------

static func key(c: int, r: int) -> String:
	return "%d,%d" % [posmod(c, COLS), r]


static func cell_of(k: String) -> Vector2i:
	var bits := k.split(",")
	if bits.size() != 2:
		return Vector2i(-1, -1)
	return Vector2i(bits[0].to_int(), bits[1].to_int())


## The map beyond `k`'s edge going `dir` ("" past the north or south end: the world's end).
static func neighbour(atlas: Dictionary, k: String, dir: Vector2i) -> String:
	var at := cell_of(k)
	var cols := int(atlas.get("cols", COLS))
	var rows := int(atlas.get("rows", ROWS))
	var r := at.y + dir.y
	if r < 0 or r >= rows:
		return ""
	return "%d,%d" % [posmod(at.x + dir.x, cols), r]


static func cell_seed(world_seed: int, k: String) -> int:
	return absi(hash("foreverhome cell %d %s" % [world_seed, k])) % 2147483647


static func dir_words(dir: Vector2i) -> String:
	match dir:
		EAST:
			return "east"
		WEST:
			return "west"
		NORTH:
			return "north"
		SOUTH:
			return "south"
	return ""


static func on(world) -> bool:
	return world != null and String(world.cell) != "" and not world.atlas.is_empty()


static func map_name(atlas: Dictionary, k: String) -> String:
	return String(atlas.get("maps", {}).get(k, {}).get("name", ""))


static func entry(world, k := "") -> Dictionary:
	if k == "":
		k = String(world.cell)
	return world.atlas.get("maps", {}).get(k, {})


static func built(atlas: Dictionary, k: String) -> bool:
	return String(atlas.get("maps", {}).get(k, {}).get("state", "")) == "built"


# --- names and summaries ------------------------------------------------------------------------------

static func _rng(world_seed: int, what: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("foreverhome atlas %d %s" % [world_seed, what])
	return r


## Every village name a head and tail from the data can make, in order.
static func _all_names(defs) -> Array:
	var cfg: Dictionary = defs.config.start.get("village_names", {})
	var out := []
	for h in cfg.get("heads", []):
		for t in cfg.get("tails", []):
			var hs := String(h)
			var ts := String(t)
			if hs != "" and ts != "" and hs.substr(hs.length() - 1).to_lower() != ts.substr(0, 1).to_lower():
				out.append(hs + ts)
	return out


static func _land_name(defs, r: RandomNumberGenerator, taken: Dictionary) -> String:
	var heads: Array = defs.config.start.get("village_names", {}).get("heads", ["Ash"])
	for _try in 60:
		var n := String(heads[r.randi_range(0, heads.size() - 1)]) + String(LAND_TAILS[r.randi_range(0, LAND_TAILS.size() - 1)])
		if not taken.has(n.to_lower()):
			taken[n.to_lower()] = true
			return n
	return "The %s land" % str(taken.size())


## A summary village of a made kind, drawn: its name from `names` (taken out), its people and food.
## 0.84 (folk): `pools` {style: names} (Villages' styles): the style is the kind's people's
## (`Villages.pick_style` by a hash of `key`: no draw), the name one draw among that style's, so
## a seed's kinds, people and food are as they were; only the names are new.
static func _village(defs, r: RandomNumberGenerator, names: Array, kind_id: String, pools := {}, key := 0) -> Dictionary:
	var kd := _kind(defs, kind_id)
	var folk: Array = kd.get("folk", [3, 3])
	var people := r.randi_range(int(folk[0]), int(folk[1]))
	var pool := names
	if not pools.is_empty():
		var Villages = Lazy.l(VILLAGES_SCRIPT)
		var Tongues = Lazy.l("res://sim/systems/tongues.gd")   # 0.93: the village's culture by its kind (a hash: no draw), and its name in that style
		var style: String = Tongues.place_style(defs, Tongues.for_kind(defs, kind_id, key)) if Tongues.has(defs, Tongues.default_id(defs)) else Villages.pick_style(defs, kd.get("peoples", {}), key)
		pool = pools.get(style, names)
		if pool.is_empty():
			pool = names
	var nm := String(pool.pop_at(r.randi_range(0, pool.size() - 1))) if not pool.is_empty() else "Hamlet"
	return {"name": nm, "kind": kind_id, "people": people, "food": people * r.randi_range(10, 20) * 100}


static func _kind(defs, kind_id: String) -> Dictionary:
	for k in defs.config.mapgen.kinds:
		if String(k.id) == kind_id:
			return k
	return {}


## 0.84 (folk): every style's names (Villages.style_names), less those taken (lower case keys).
static func _pools(defs, taken: Dictionary) -> Dictionary:
	var Villages = Lazy.l(VILLAGES_SCRIPT)
	var out := {}
	for style in Villages.styles(defs):
		out[style] = Villages.style_names(defs, style).filter(func(n): return not taken.has(String(n).to_lower()))
	return out


## 0.84 (folk; the designer: "The villages on this map are all very English sounding... Let's do
## more fantasy names"): once an atlas (stamp `names`), the summary villages of lands not yet built
## that nobody can have heard of are named again in their kind's style (Villages.pick_style, by a
## hash of the world's seed, the land and the village: no draw). Kept as they are: villages of a
## built land, any tied to a far place (`far`), and the first FAR_EACH villages of a land east or
## south of a built one (`far_for` makes far places of them, whose traders and news name them).
static func restyle(world, defs) -> void:
	var atlas: Dictionary = world.atlas
	if atlas.is_empty() or int(atlas.get("names", 0)) >= 1:
		return
	atlas["names"] = 1
	var known := {}
	for k in atlas.maps:
		if String(atlas.maps[k].get("state", "")) != "built" and String(k) != String(world.cell):
			continue
		for dir in [EAST, SOUTH]:
			var nk := neighbour(atlas, String(k), dir)
			if nk != "":
				known[nk] = true
	var taken := {}
	var Villages = Lazy.l(VILLAGES_SCRIPT)
	for p in world.map.places:
		taken[Villages.name_of(world, String(p.id)).to_lower()] = true
	for fp in world.far.get("places", []):
		taken[String(fp.get("name", "")).to_lower()] = true
	for k in atlas.maps:
		for v in atlas.maps[k].get("villages", []):
			taken[String(v.get("name", "")).to_lower()] = true
	var pools := _pools(defs, taken)
	var keys: Array = atlas.maps.keys()
	keys.sort()
	for k in keys:
		var m: Dictionary = atlas.maps[k]
		if String(m.get("state", "")) == "built" or String(k) == String(world.cell):
			continue
		var vs: Array = m.get("villages", [])
		for i in vs.size():
			var v: Dictionary = vs[i]
			if v.has("far") or v.has("id") or (known.has(k) and i < FAR_EACH):
				continue
			var key := absi(hash([String(atlas.get("seed", "")), String(k), i, "restyle"]))
			var style: String = Villages.pick_style(defs, _kind(defs, String(v.get("kind", ""))).get("peoples", {}), key)
			var pool: Array = pools.get(style, [])
			if pool.is_empty():
				continue
			v["name"] = String(pool.pop_at(posmod(key / 13, pool.size())))


## The made kinds by their weight (mapgen's `kinds`), drawn the way a map leans: varied.
## 0.94 (designer): far lands may repeat a kind now and then, by weight (a drawn kind counts
## against itself `REPEAT_PENALTY` a time, not mapgen's 3: a heavy kind may come twice before a
## light one comes once), so not every land has the same ten. The live first map keeps one of each.
const REPEAT_PENALTY := 1.5

static func _kinds(defs, r: RandomNumberGenerator, n: int) -> Array:
	var kinds: Array = defs.config.mapgen.kinds
	var out := []
	var counts := {}
	for _i in n:
		var best := ""
		var best_s := -1.0
		for k in kinds:
			var s: float = sqrt(float(k.weight)) / (1.0 + REPEAT_PENALTY * int(counts.get(k.id, 0))) * r.randf_range(0.6, 1.4)
			if s > best_s:
				best_s = s
				best = String(k.id)
		counts[best] = int(counts.get(best, 0)) + 1
		out.append(best)
	return out


## A new cylinder for a world of seed `world_seed` whose first map is `start` (built live: its
## summary is made from it later, `summarise`). `taken` names no summary may use (the live map's).
static func new_atlas(defs, world_seed: int, start: String, taken := {}) -> Dictionary:
	var names := _all_names(defs)
	names = names.filter(func(n): return not taken.has(String(n).to_lower()))
	var pools := _pools(defs, taken)   # 0.84 (folk): names in the kinds' own styles
	pools[Lazy.l(VILLAGES_SCRIPT).PLAIN] = names
	var land_taken := {}
	var maps := {}
	for r in ROWS:
		for c in COLS:
			var k := key(c, r)
			var rr := _rng(world_seed, k)
			var m := {"name": _land_name(defs, rr, land_taken), "seed": str(cell_seed(world_seed, k)), "state": "summary", "at": -1, "villages": []}
			if k != start:
				for kind in _kinds(defs, rr, VILLAGES):
					m.villages.append(_village(defs, rr, names, kind, pools, absi(hash([world_seed, k, m.villages.size(), "style"]))))
			maps[k] = m
	return {"v": V, "seed": str(world_seed), "cols": COLS, "rows": ROWS, "live": start, "home": start, "next_id": 0, "maps": maps, "arrivals": {}, "names": 1}


## 0.94: a land's guard villages closed into a ring with one gate, once (systems/rings.gd).
static func ring_old(w, defs) -> void:
	var rung: Array = Lazy.l("res://sim/systems/rings.gd").ensure(w, defs)
	if not rung.is_empty():
		print("rings %s: %s" % [w.cell, Lazy.l("res://sim/systems/work.gd").list_words(rung.map(func(r): return "%s %d stretches" % [r[1], r[2]]))])


## A new world founded on map `k` of its cylinder (World.found with `map_seed` = `cell_seed(seed, k)`,
## the new-world flow's): its atlas made, its far places those beyond its gates (its neighbours'
## first villages), its own summary made from it.
static func begin_world(world, defs, k: String) -> void:
	world.cell = k
	var taken := {}
	for p in world.map.places:
		taken[Lazy.l("res://sim/systems/villages.gd").name_of(world, String(p.id)).to_lower()] = true
	world.atlas = new_atlas(defs, world.world_seed, k, taken)
	world.atlas.maps[k]["kinds"] = world.made_kinds.duplicate()
	world.atlas.maps[k]["state"] = "built"
	world.far = far_for(defs, world.atlas, k, world.time)
	Lazy.l("res://sim/systems/rings.gd").stamp(world)   # 0.94: its guard villages are rung by Mapgen
	summarise(world, defs)
	hand_on_ids(world)


## The far places of map `k` drawn from its neighbours' villages (a new world's maps): up to FAR_EACH
## beyond the east gate (the map to the east) and as many beyond the south gate (to the south; none
## on the bottom row). The far form far.gd keeps, each tied to its village (`map`, `v`).
static func far_for(defs, atlas: Dictionary, k: String, now: int) -> Dictionary:
	var places := []
	var r := _rng(int(String(atlas.seed)), "far " + k)
	for gate_dir in [["east", EAST], ["south", SOUTH]]:
		var nk := neighbour(atlas, k, gate_dir[1])
		if nk == "" or nk == k:
			continue
		var vs: Array = atlas.maps[nk].villages
		for i in mini(FAR_EACH, vs.size()):
			places.append(_far_place(defs, r, places.size() + 1, vs[i], String(gate_dir[0]), nk, i))
	return {"v": 1, "founded": now, "places": places, "trader": {}, "due": {}}


static func _far_place(defs, r: RandomNumberGenerator, id: int, v: Dictionary, gate: String, nk: String, i: int) -> Dictionary:
	var cfg: Dictionary = defs.config.far
	var people := maxi(1, int(v.get("people", 3)) * 3)   # (a far place counts its country round the village)
	var harsh := int(round(r.randf_range(float(cfg.harshness[0]), float(cfg.harshness[1])) * 1000.0))
	return {"id": id, "name": String(v.name), "kind": String(MADE_TO_FAR.get(String(v.kind), "grainland")), "gate": gate,
			"days": r.randi_range(int(cfg.distance_days[0]), int(cfg.distance_days[1])), "size": people, "people": people, "food": maxi(0, int(v.get("food", 0))) * 3, "harsh": harsh,
			"season": -1, "cond": "", "cond_at": 0, "hungry": 0, "hungry_at": 0, "empty_at": -1, "traveller": -1, "told": "",
			"told_at": -2 * Clock.DAY, "map": nk, "v": i}.merged({"goods": (v.goods as Dictionary).duplicate(), "coin": int(v.get("coin", 0))} if v.has("goods") else {})


## A world from before 0.79 (or a map file read on its own) given its cylinder: its map takes its
## place at HOME_KEY (or the cell it names), every other map is a summary, and its far places become
## the first villages of the maps beyond their gates: the east gate's on the map to the east, the
## south gate's on the map to the south, their people (FOLK_LEAST..FOLK_MOST of them), kind and food
## carried over. The far places are tied to them (`map`, `v`: Migrate set these on a format-16 world).
static func ensure(world, defs) -> void:
	if not world.atlas.is_empty():
		return
	if String(world.cell) == "":
		world.cell = HOME_KEY
	var taken := {}
	for p in world.map.places:
		taken[Lazy.l("res://sim/systems/villages.gd").name_of(world, String(p.id)).to_lower()] = true
	for fp in world.far.get("places", []):
		taken[String(fp.name).to_lower()] = true
	var atlas := new_atlas(defs, world.world_seed, String(world.cell), taken)
	_link_far(world, atlas)
	atlas.next_id = int(world.next_id)
	world.atlas = atlas
	summarise(world, defs)


## The live map's far places, those not yet tied, to the villages beyond their gates (Far.ensure,
## founding them late). With no cylinder yet (a world read but not loaded) only `map` and `v` are
## set; Atlas.ensure links them when it makes one.
static func tie_far(world) -> void:
	_link_far(world, world.atlas)


## Each far place to the first villages of the map beyond its gate, in id order: those maps' first
## summaries become them. Far places tied already (Migrate) keep their `v`.
static func _link_far(world, atlas: Dictionary) -> void:
	var by_map := {}
	var places: Array = world.far.get("places", []).duplicate()
	places.sort_custom(func(a, b): return int(a.id) < int(b.id))
	for fp in places:
		if fp.has("map"):
			by_map[String(fp.map)] = maxi(int(by_map.get(String(fp.map), 0)), int(fp.v) + 1)
	for fp in places:
		var nk := String(fp.get("map", ""))
		var n := int(fp.get("v", -1))
		if nk == "":
			var dir := EAST if String(fp.get("gate", "east")) == "east" else SOUTH
			nk = neighbour(atlas, String(world.cell), dir)
			if nk == "":
				continue
			n = int(by_map.get(nk, 0))
			by_map[nk] = n + 1
			fp["map"] = nk
			fp["v"] = n
		if not atlas.get("maps", {}).has(nk) or built(atlas, nk):
			continue   # (no cylinder yet; or a real map there, which sync_far follows)
		var vs: Array = atlas.maps[nk].villages
		var kind := String(FAR_TO_MADE.get(String(fp.kind), "farmers"))
		var v := {"name": String(fp.name), "kind": kind, "people": int(fp.people), "food": int(fp.food), "far": int(fp.id)}
		if n < vs.size():
			vs[n] = v
		else:
			vs.append(v)


## The live map's summary from the map as it stands (when it is frozen, built or made the start):
## each map place lived in (or promised) its name, kind, people, food; `gone` if razed, salted or
## empty. Villages keep their order (far places name them by index); new ones go on the end.
static func summarise(world, defs) -> void:
	var m: Dictionary = entry(world)
	if m.is_empty():
		return
	var per_day: float = Lazy.l(CHRONICLE)._per_person_day(defs)
	var Salt = Lazy.l(SALT)
	var vs: Array = m.get("villages", [])
	var by_id := {}
	for i in vs.size():
		if String(vs[i].get("id", "")) != "":
			by_id[String(vs[i].id)] = i
	var kinds: Dictionary = m.get("kinds", {})
	for p in world.map.places:
		var pid := String(p.id)
		if pid == "hermitage" or not world.place_ids.has(pid):
			continue
		var fd: Dictionary = Places.food_days(world, defs, pid, per_day)
		var nm: String = Lazy.l("res://sim/systems/villages.gd").name_of(world, pid)
		var gone := int(Salt.struck(world, pid) or Salt.barred(world, pid) or int(fd.people) == 0)
		var v := {"name": nm, "kind": String(kinds.get(pid, "")), "people": int(fd.people), "food": roundi(float(fd.days) * int(fd.people) * 100.0), "id": pid, "gone": gone}
		if gone == 0:   # 0.85: what it has to spare and its coin: what its traders carry to the next land (far.gd)
			v["goods"] = spare_goods(world, defs, pid, int(fd.people))
			v["coin"] = Places.count_at(world, defs, Places.area(world, pid), Lazy.l("res://sim/systems/far.gd")._coin(defs))
		if pid == "homestead" and int(fd.people) == 0 and not by_id.has(pid):
			continue   # (an empty clearing is nobody's village yet)
		if v.kind == "" and pid == "homestead":
			v.kind = "farmers"   # (the homestead is no made kind: a clearing to farm)
		if by_id.has(pid):
			var old: Dictionary = vs[by_id[pid]]
			if v.kind == "":
				v.kind = String(old.get("kind", ""))
			if old.has("far"):
				v["far"] = old.far
			vs[by_id[pid]] = v
		else:
			# a promised village of that name (a summary built just now) takes it, else it is new
			var at := -1
			for i in vs.size():
				if String(vs[i].get("id", "")) == "" and String(vs[i].name).to_lower() == nm.to_lower():
					at = i
			if at >= 0:
				if v.kind == "":
					v.kind = String(vs[at].get("kind", ""))
				if vs[at].has("far"):
					v["far"] = vs[at].far
				vs[at] = v
			else:
				vs.append(v)
			by_id[pid] = vs.find(v)
	m["villages"] = vs


## 0.85: a village's goods to spare, {item: qty}, the GOODS_MOST of most worth: half of a material,
## gear beyond one a head, food beyond GOODS_KEEP_DAYS a head (half of it at most); never seed, fuel,
## coin, plans or scrolls. What its traders carry (far.gd `_pack`), not taken from its stores: the
## map is frozen, and its summary is what the next land knows of it.
static func spare_goods(world, defs, pid: String, heads: int) -> Dictionary:
	var Far = Lazy.l("res://sim/systems/far.gd")
	var Trade = Lazy.l("res://sim/systems/trade.gd")
	var area: Rect2i = Places.area(world, pid)
	var per: float = Lazy.l(CHRONICLE)._per_person_day(defs)
	var food_spare: float = Places.food_at(world, defs, area) - maxi(1, heads) * per * GOODS_KEEP_DAYS
	var have := {}
	for st in Places.stock_from(world, defs, area):
		have[String(st.item)] = int(have.get(String(st.item), 0)) + int(st.qty)
	var rows := []
	for item in have:
		var d: Dictionary = defs.get_def("items", item)
		var props: Dictionary = d.get("properties", {})
		var tags: Array = d.get("tags", [])
		if item in [Far._coin(defs), Far.PLAN, Far.SCROLL] or float(d.get("carry_mult", 1.0)) > 1.0 or "seed" in tags or item.ends_with("_seed") or float(props.get("fuel", 0.0)) > 0.0:
			continue
		var n := 0
		var nut := float(props.get("nutrition", 0.0))
		if nut > 0.0:
			n = mini(int(have[item]) / 2, int(maxf(0.0, food_spare) / nut))
		elif Trade.is_kept_thing(defs, item):
			n = int(have[item]) - maxi(1, heads)
		else:
			n = int(have[item]) / 2
		if n > 0:
			rows.append([Trade.base_worth(defs, item) * n, item, n])
	rows.sort_custom(func(x, y): return x[0] > y[0] or (x[0] == y[0] and x[1] < y[1]))
	var out := {}
	for r in rows.slice(0, GOODS_MOST):
		out[String(r[1])] = int(r[2])
	return out


## Far places tied to a built map's village take its people and food; one gone is `gone` (far.gd
## neither sends nor resettles from it). Called whenever a map is made live.
static func sync_far(world) -> void:
	for fp in world.far.get("places", []):
		var nk := String(fp.get("map", ""))
		if nk == "" or not built(world.atlas, nk):
			continue
		var vs: Array = world.atlas.maps[nk].get("villages", [])
		var i := int(fp.get("v", -1))
		if i < 0 or i >= vs.size():
			continue
		var v: Dictionary = vs[i]
		if int(v.get("gone", 0)) > 0:
			fp["gone"] = 1
			if int(fp.people) > 0:
				fp["empty_at"] = world.time
			fp["people"] = 0
			fp["food"] = 0
			fp["hungry"] = 0
			fp["cond"] = ""
		else:
			fp.erase("gone")
			var x := far_div if v.has("far") else 3.0   # (0.80: as its village was built from it: a far place from before 0.79 by FAR_DIV, a summary's by 3, as `_far_place` counts)
			fp["people"] = maxi(1, roundi(int(v.get("people", 1)) * x))
			fp["food"] = roundi(maxi(0, int(v.get("food", 0))) * x)
			fp["hungry"] = 0 if int(fp.food) > 0 else int(fp.get("hungry", 0))
			if v.has("goods"):   # 0.85: and what it had to spare and its coin (its traders carry these)
				fp["goods"] = (v.goods as Dictionary).duplicate()
				fp["coin"] = maxi(int(fp.get("coin", 0)), int(v.get("coin", 0)))


## The summary's villages as mapgen's wishes for building map `k`.
## 0.84 (folk; the designer's 9,1: villages of 2-4 founded into huts for twice that, "villages need
## to be prosperous to be a threat. they don't ALL need to be prosperous"): each village has a
## fortune (`fortune`, a hash of the world's seed, the land and the village: no draw) and is sized
## to its kind's beds by it, FILL_LEAST to FILL_MOST of them (a summary's own larger number
## stands), and fed by it, FOOD_FORTUNE x(lerp) of the summary's food: some poor and small, some
## many and rich.
static func wishes(defs, atlas: Dictionary, k: String) -> Array:
	var out := []
	var per_day := 12.5
	var beds_each := int(defs.get_def("structures", "hut").get("capacity", 4)) if defs.has("structures", "hut") else 4
	var vs: Array = atlas.maps[k].get("villages", [])
	for i in vs.size():
		var v: Dictionary = vs[i]
		var f := fortune(atlas, k, i)
		var beds := int(_kind(defs, String(v.get("kind", "farmers"))).get("huts", 2)) * beds_each
		var sized := roundi(float(beds) * lerpf(FILL_LEAST, FILL_MOST, f))
		var folk := clampi(maxi(roundi(int(v.get("people", 3)) / (far_div if v.has("far") else 1.0)), sized), FOLK_LEAST, folk_most)
		var days := float(v.get("food", 0)) / (100.0 * maxi(1, int(v.get("people", 1))))
		var food := clampf(days / 12.0, FOOD_LEAST, 2.0) * lerpf(FOOD_FORTUNE[0], FOOD_FORTUNE[1], f)
		out.append({"name": String(v.name), "kind": String(v.get("kind", "farmers")), "folk": folk, "food": food, "fortune": f})   # (0.80: never founded with nothing: a far place gone hungry built a village that emptied in its first winter)
	return out


const FILL_LEAST := 0.4       # 0.84 (folk): of a kind's beds (huts x a hut's beds) its poorest village fills...
const FILL_MOST := 0.85       # ...and its most fortunate
const FOOD_FORTUNE := [0.8, 1.6]   # 0.84 (folk): the summary's food, x this by fortune


## 0.84 (folk): a village's fortune on a land, 0..1, from the world's seed, the land and its place
## in the summary (no draw: the same every time it is asked).
static func fortune(atlas: Dictionary, k: String, i: int) -> float:
	return float(posmod(hash([String(atlas.get("seed", "")), k, i, "fortune"]), 10007)) / 10006.0


# --- the player's home, and the ids -------------------------------------------------------------------

## The map the player's home is on: the live map while they have a home bond on it, else the one
## they had when they last left a map, "" wandering.
static func home_key(world) -> String:
	if not on(world):
		return ""
	var pc = world.entities.get(world.pc)
	if pc != null and Places.home_id(world, pc) != "":
		return String(world.cell)
	return String(world.atlas.get("home", ""))


## The player lets go of home: the home bond on this map, or the one waiting on another (let go when
## they next arrive there). "" if done, else why not.
static func leave_home(world, defs) -> String:
	var pc = world.pc_entity()
	var mine := Social.bonds_of(world, pc.id, "home")
	if mine.is_empty() and String(world.atlas.get("home", "")) == "":
		return "You have no home to leave."
	var was := Places.home_id(world, pc)
	for b in mine:
		Social.end(world, b, "left_home")
	pc.bed = null
	world._home_cache = {}
	world.atlas["home"] = ""
	world.record("left_home", [pc.id], {"place": was, "map": String(world.cell)}, true)
	return ""


## Ids are never reused across the cylinder: the live map's `next_id` is the high-water mark.
static func hand_on_ids(world) -> void:
	world.atlas["next_id"] = maxi(int(world.atlas.get("next_id", 0)), int(world.next_id))


static func take_ids(world, atlas: Dictionary) -> void:
	world.next_id = maxi(int(world.next_id), int(atlas.get("next_id", 0)))


# --- crossing ---------------------------------------------------------------------------------------

## The way off the map a step from `pos` going `dir` takes, or ZERO if it stays on it.
static func off_edge(world, pos: Vector2i, dir: Vector2i) -> Vector2i:
	var to := pos + dir
	if to.x < 0:
		return WEST
	if to.x >= int(world.map.width):
		return EAST
	if to.y < 0:
		return NORTH
	if to.y >= int(world.map.height):
		return SOUTH
	return Vector2i.ZERO


## Why the player can't go on past the edge `dir` now ("" if they can).
static func crossing_refusal(world, defs, dir: Vector2i) -> String:
	if not on(world):
		return "The land goes no further."
	if neighbour(world.atlas, String(world.cell), dir) == "":
		return "This is the world's end: nothing lies %s of here." % dir_words(dir)
	var pc = world.pc_entity()
	if not pc.alive:
		return "Nobody to go."
	if not pc.combat.is_empty():
		return "Not in the middle of a fight."
	if pc.ai.has("crew") and not pc.ai.has("raft"):
		return "The helm steers."
	if pc.ai.has("raft") and (pc.pos == null or not Lazy.l(RAFTS).water(world, pc.pos)):   # 0.84 (boats): afloat, the boat goes on with you
		if String(pc.ai.raft.get("type", "")) == "oxcart":   # 1.5
			return "The cart can't go on from here. Step off it first."
		return "Step ashore first, or take the %s out onto the water." % Lazy.l(RAFTS).word(defs, pc.ai.raft)
	if pc.action != null and String(pc.action.get("type", "")) == "sleep":
		return "Asleep."
	return ""


## Who goes across with the player: the living people within PARTY_REACH following them or of a band
## they lead (not in a fight), and the animals at the heel of any of them or led by them, with the
## group of a band the player leads. Ids, in id order.
static func party(world, defs, pc) -> Array:
	var Groups = Lazy.l(GROUPS)
	var C = Lazy.l(COMBAT)
	var out := [int(pc.id)]
	var led := {}
	for id in world.entity_ids():
		var g = world.entities[id]
		if g.kind == "group" and g.alive:
			var l = Groups.leader(world, g)
			if l != null and int(l.id) == int(pc.id):
				led[int(g.id)] = true
	for e in world.living_people():
		if e.id == pc.id or e.pos == null or not e.combat.is_empty():
			continue
		if C.dist(e.pos, pc.pos) > PARTY_REACH:
			continue
		var follows: bool = e.ai.get("follow") is Dictionary and int(e.ai.follow.get("l", -1)) == int(pc.id)
		var gb: Dictionary = Groups.bond_of(world, e.id)
		var of_band: bool = not gb.is_empty() and led.has(int(gb.get("b", -1)))
		var crew: bool = int(e.ai.get("crew", -1)) == int(pc.id)   # 0.84 (boats): aboard with the player, whoever they are
		if follows or of_band or crew:
			out.append(int(e.id))
	for e in world.living_people():   # 0.84 (boats): a boat crossing takes its crew with it (they ride: nobody is left on the water)
		if e.ai.has("crew") and not out.has(int(e.id)) and out.has(int(e.ai.crew)):
			out.append(int(e.id))
	for g in led:
		out.append(int(g))
	var people := {}
	for id in out:
		people[id] = true
	for id in world.entity_ids():
		var a = world.entities[id]
		if a.kind != "animal" or not a.alive or a.pos == null or a.hostile:
			continue
		var by := int(a.ai.get("led_by", a.ai.get("led", -1)))
		if by < 0:
			var k = Lazy.l("res://sim/systems/companion.gd").keeper(world, a)
			if k != null:
				by = int(k.id)
		if people.has(by) and C.dist(a.pos, world.entities[by].pos if world.entities[by].pos != null else a.pos) <= PARTY_REACH:
			out.append(int(id))
	out.sort()
	return out


## The party leaves this map going `dir`: everything that crosses is taken out (`bundle`), and each of
## them stays behind as a stub. The caller then summarises and freezes this map.
## Returns {from, to, dir, frac, t, ents: [entity dicts], bonds, opinions, lineage, homes: {id: key}}.
static func depart(world, defs, dir: Vector2i) -> Dictionary:
	var pc = world.pc_entity()
	var to := neighbour(world.atlas, String(world.cell), dir)
	Lazy.l(LANDS).leave(world)   # 0.84: the player's book and explored map go with them (systems/lands.gd)
	# a band of the player's: those not coming are let go of it first
	_end_sally(world, defs, pc)
	var ids := party(world, defs, pc)
	_leave_behind(world, defs, pc, ids)
	var inset := {}
	for id in ids:
		inset[id] = true
	var frac := 0.5
	if dir.x != 0:
		frac = float(pc.pos.y) / maxf(1.0, float(world.map.height - 1))
	else:
		frac = float(pc.pos.x) / maxf(1.0, float(world.map.width - 1))
	var homes := {}
	var ents := []
	for id in ids:
		var e = world.entities[id]
		Lazy.l(COMBAT).leave_combat(world, e)
		if e.kind == "person" and Social.bonds_of(world, e.id, "home").size() > 0 and String(e.ai.get("homemap", "")) == "":
			homes[id] = String(world.cell)   # (their home is here: Leave band sends them back to it)
		ents.append(e.to_dict())
	var bonds := []
	for b in world.bonds:
		if inset.has(int(b.a)) and inset.has(int(b.b)):
			bonds.append(b.duplicate(true))
	var ops := []
	for k in world.opinions:
		if inset.has(k.x) and inset.has(k.y):
			ops.append([k.x, k.y, world.opinions[k]])
	ops.sort()
	# 0.67: a band of the player's crossing keeps its trip, waiting on its own map
	for id in ids:
		var g = world.entities[id]
		if g.kind == "group" and g.ai.get("trip") is Dictionary:
			if String(g.ai.trip.get("map", "")) == "":
				g.ai.trip["map"] = String(world.cell)
			Lazy.l(TRIP)._index(world, g, false)
	# the stubs left behind
	for id in ids:
		_stub(world, world.entities[id], to)
	if Places.home_id(world, pc) != "":
		world.atlas["home"] = String(world.cell)
	world._home_cache = {}
	world._ids_cache = []
	world.touch_bonds()
	world.record("crossed", [pc.id], {"to": to, "dir": dir_words(dir), "n": ids.size()}, true)
	hand_on_ids(world)
	return {"from": String(world.cell), "to": to, "dir": [dir.x, dir.y], "frac": frac, "t": world.time, "ents": ents,
			"bonds": bonds, "opinions": ops, "lineage": world.lineage.duplicate(true), "homes": homes, "pc": int(pc.id)}


## A sally (0.66) is about this map: it ends here. A trip goes on (its band crosses, `party`).
static func _end_sally(world, defs, pc) -> void:
	var s = pc.ai.get("sally")
	if s is Dictionary and String(s.get("k", "")) != "trip":
		Lazy.l(SALLY).end(world, defs, pc, "gone")


## Members of the player's band who aren't crossing are let go of it here.
static func _leave_behind(world, defs, pc, ids: Array) -> void:
	var Groups = Lazy.l(GROUPS)
	for id in ids:
		var g = world.entities[id]
		if g.kind != "group":
			continue
		for m in Groups.members(world, g):
			if not ids.has(int(m.id)):
				if Lazy.l(TRIP).is_trip(g):
					Lazy.l(TRIP)._leave_band(world, defs, g, m, "left_behind")
				else:
					for b in Social.bonds_of(world, m.id):
						if int(b.b) == int(g.id) or int(b.a) == int(g.id):
							Social.end(world, b, "left_behind")
				if m.ai.get("follow") is Dictionary:
					m.ai.erase("follow")
	for e in world.living_people():   # those following the player too far behind stay, and follow nobody now
		if e.ai.get("follow") is Dictionary and int(e.ai.follow.get("l", -1)) == int(pc.id) and not ids.has(int(e.id)):
			e.ai.erase("follow")
	var s = pc.ai.get("sally")
	if s is Dictionary and s.get("f") is Array:
		s["f"] = (s.f as Array).filter(func(f): return ids.has(int(f)))


## `e` stays on the map it left as a stub: not living, no pack (out of the ledger), its bonds kept.
static func _stub(world, e, to: String) -> void:
	for s in e.inventory:
		world.ledger_change(String(s.item), -int(s.qty))
	e.inventory = []
	if e.ai.get("raft") is Dictionary:
		for s in e.ai.raft.get("storage", []):   # 0.84 (boats): its hold goes with the boat
			world.ledger_change(String(s.item), -int(s.qty))
		e.ai.erase("raft")
	e.action = null
	e.combat = {}
	e.t2 = {}
	var keep_bed = e.bed
	e.ai = {"away": {"to": to, "t": world.time, "was": [e.pos.x, e.pos.y] if e.pos != null else null}}
	if e.kind == "person":
		e.ai["looks"] = {}   # (kept: nothing)
		e.ai.erase("looks")
	e.bed = keep_bed
	e.pos = null if int(e.id) != int(world.pc) else e.pos   # (the player's stub keeps a place on the map: the screens and checks ask where the player is)
	e.tier = 2
	e.died = world.time
	e.cause = "away"
	e.alive = false
	world._stubs = null   # 1.2: looked for again


static func is_stub(e) -> bool:
	return e != null and not e.alive and e.ai.get("away") is Dictionary


## 1.2 (head_kept_away, chest_kept_away; the designer: "the catch-up on coming back handed Isolation to
## Mabel"; "counted the player as dead (not on the map), so Isolation's chest passed to Brida"): the
## stubs on this map, the people away on another land, who are not dead. Found once a load (a pass
## over the entities) and again only when someone leaves or comes back (`_stub`, `_take_in`). Read by
## what would otherwise pass on as at a death: the headship (Trouble.decider), a chest (Chest.day),
## and a bed (Places.roster keeps it theirs).
static func stubs(world) -> Array:
	if world._stubs == null:
		var out := []
		if String(world.cell) != "":
			for id in world.entity_ids():
				var e = world.entities[id]
				if e.kind == "person" and is_stub(e):
					out.append(e)
		world._stubs = out
	return world._stubs


## The party arrives on this (just made live) map: each entity takes its stub's place (or is new),
## the party's bonds and regard among themselves are theirs again, they stand at the edge they came
## in by, and each gets its pack back into this map's ledger. The player's home bonds on a map that
## is no longer their home are let go (`moved_on`).
static func arrive(world, defs, bundle: Dictionary, first := false) -> void:
	var dir := Vector2i(int(bundle.dir[0]), int(bundle.dir[1]))
	var got := _take_in(world, defs, bundle)
	world.pc = int(bundle.get("pc", world.pc))   # 0.94: a land frozen under another character (one who died there, or before an heir) is the arriving player's now
	Lazy.l(LANDS).enter(world, defs, first)   # 0.84: the player's book laid down, and their own explored map of this land (blank the first time)
	_place_party(world, defs, got.arrived, dir, float(bundle.get("frac", 0.5)), int(bundle.get("pc", world.pc)))
	moved_on(world)
	_own_animals(world, got.strays)
	world.atlas["live"] = String(world.cell)
	# The household's book of this map's villages begun (empty, if it had none): the load's beginning
	# of one from the player's news (Known.populate, for worlds from before 0.72) would otherwise pour
	# in news of the map they came from, whose place ids ("homestead") this map may share, and a
	# reload would change the world.
	Lazy.l("res://sim/systems/known.gd").begin(world)
	world.record("arrived_from", [int(bundle.get("pc", world.pc))], {"from": String(bundle.from), "dir": dir_words(dir), "n": got.arrived.size()}, true)


## The entities of `bundle` taken into this map, each in its stub's place (or new), with the
## bonds and regard among them; their packs into the ledger. {arrived: [Entity], strays: [animals
## whose keeper's place is elsewhere]}. Positions are the caller's to set.
static func _take_in(world, defs, bundle: Dictionary) -> Dictionary:
	take_ids(world, world.atlas)
	world._stubs = null   # 1.2: a stub here comes back to life
	var inset := {}
	for d in bundle.ents:
		inset[int(d.id)] = true
	# stale bonds among them (this map's old copies), then theirs
	for b in world.bonds.duplicate():
		if inset.has(int(b.a)) and inset.has(int(b.b)):
			world.bonds.erase(b)
	for k in world.opinions.keys():
		if inset.has(k.x) and inset.has(k.y):
			world.opinions.erase(k)
	var homes: Dictionary = bundle.get("homes", {})
	var probs := []
	var arrived := []
	var strays := []
	for d in bundle.ents:
		var e := Entity.new()
		e.load_dict(d, defs, probs)
		var stub = world.entities.get(e.id)
		var was_stub: bool = stub != null and is_stub(stub)
		e.bed = stub.bed if was_stub and stub.bed != null and Places.home_id(world, stub) != "" else null
		if e.kind == "person":
			if String(e.ai.get("homemap", "")) == String(world.cell):
				e.ai.erase("homemap")
			elif homes.has(e.id) or homes.has(str(e.id)):
				e.ai["homemap"] = String(bundle.from)
		for k in SHED:
			e.ai.erase(k)
		if e.ai.get("news") is Array:   # 0.83.3: a watchtower's word is for the map it was seen on (its place ids are that map's: "homestead" is another village here)
			e.ai["news"] = e.ai.news.filter(func(it): return not (it is Dictionary and String(it.get("k", "")) == "sighted"))
		e.ai.erase("away")
		e.action = null
		e.t2 = {}
		e.tier = 1
		e.alive = true
		e.died = 0
		e.cause = ""
		world.entities[e.id] = e
		for st in e.inventory:
			world.ledger_change(String(st.item), int(st.qty))
		if e.ai.get("raft") is Dictionary:   # 0.84 (boats): a boat's hold came with it
			for st in e.ai.raft.get("storage", []):
				world.ledger_change(String(st.item), int(st.qty))
		if e.kind == "animal" and int(e.owner) >= 0 and not world.entities.has(int(e.owner)):
			strays.append(e)   # (its keeper's place is on the map it left: `_own_animals`)
		arrived.append(e)
	for b in bundle.bonds:
		var bond: Dictionary = b.duplicate(true)
		for k in ["id", "a", "b", "since"]:
			bond[k] = int(bond[k])
		world.bonds.append(bond)
	for o in bundle.opinions:
		world.opinions[Vector2i(int(o[0]), int(o[1]))] = float(o[2])
	if bundle.has("lineage"):
		world.lineage = Entity._whole(bundle.lineage)
	world._ids_cache = []
	world._home_cache = {}
	world.touch_bonds()
	for e in arrived:
		if e.kind == "group" and e.ai.get("trip") is Dictionary and e.alive:
			Lazy.l(TRIP)._index(world, e, true)
	return {"arrived": arrived, "strays": strays}


## Kept animals brought across (their keeper's place is on the map they left) belong to the
## player's home here, if they have one; else the map's homestead clearing's (keeperless while
## nobody lives there: Livestock.keeperless), still following whoever leads them.
static func _own_animals(world, strays: Array) -> void:
	var pc = world.entities.get(world.pc)
	var home := Places.home_id(world, pc) if pc != null else ""
	for e in strays:
		e.owner = int(world.place_ids[home]) if home != "" and world.place_ids.has(home) else int(world.homestead)


## The player's home bonds on this map let go if their home is now elsewhere (or nowhere).
static func moved_on(world) -> void:
	var pc = world.entities.get(world.pc)
	if pc == null:
		return
	var home := String(world.atlas.get("home", ""))
	if home == String(world.cell):
		return
	for b in Social.bonds_of(world, pc.id, "home"):
		Social.end(world, b, "moved_on")
		pc.bed = null


## Sets the party down at the edge they came in by (the matching edge of the map they left): the
## nearest open ground to the point as far along the edge as they left the other, the player first,
## the others about them.
static func _place_party(world, defs, arrived: Array, dir: Vector2i, frac: float, pc_id: int) -> void:
	var w := int(world.map.width)
	var h := int(world.map.height)
	var at := Vector2i.ZERO
	match dir:
		EAST:
			at = Vector2i(0, roundi(frac * (h - 1)))
		WEST:
			at = Vector2i(w - 1, roundi(frac * (h - 1)))
		SOUTH:
			at = Vector2i(roundi(frac * (w - 1)), 0)
		NORTH:
			at = Vector2i(roundi(frac * (w - 1)), h - 1)
	var taken := {}
	var order := arrived.duplicate()
	order.sort_custom(func(a, b): return (0 if int(a.id) == pc_id else 1) < (0 if int(b.id) == pc_id else 1) or ((int(a.id) == pc_id) == (int(b.id) == pc_id) and int(a.id) < int(b.id)))
	var first := Vector2i(-1, -1)
	var Rafts = Lazy.l(RAFTS)
	var helms := {}   # 0.84 (boats): id -> where their boat came in
	for e in order:
		if e.kind == "group" or e.ai.has("crew") and not e.ai.has("raft"):
			continue   # (the crew are set down with their helm, below)
		var from := at if first.x < 0 else first
		var spot := Vector2i(-1, -1)
		if Rafts.at_helm(e):   # 0.84 (boats): a boat comes in on the water, as near as it can be
			spot = water_near(world, from, dir, taken)
			if spot.x >= 0:
				helms[int(e.id)] = spot
		if spot.x < 0:
			spot = open_near(world, from, taken)
		if first.x < 0:
			first = spot
		e.pos = spot
		taken[spot] = true
	for e in order:
		if e.kind == "group" or not e.ai.has("crew") or e.ai.has("raft"):
			continue
		var hm = world.entities.get(int(e.ai.crew))
		if hm != null and arrived.has(hm) and hm.ai.has("raft") and int(e.id) in Rafts.crew_ids(hm.ai.raft).map(func(i): return int(i)):
			e.pos = hm.pos   # aboard, on the helm's tile
			continue
		e.ai.erase("crew")   # (their boat didn't come: ashore beside the rest)
		var spot := open_near(world, first if first.x >= 0 else at, taken)
		e.pos = spot
		taken[spot] = true
	for e in order:   # 1.0.2: a companion that rode across in a lap aboard is in it still
		if e.kind == "animal" and e.ai.has(Rafts.LAP):
			var k = world.entities.get(int(e.ai[Rafts.LAP]))
			if k != null and arrived.has(k) and Rafts.aboard(k):
				e.pos = k.pos
			else:
				e.ai.erase(Rafts.LAP)
	for e in order:   # a boat that found no water at this edge comes in beached: everyone ashore
		if e.kind != "group" and Rafts.at_helm(e) and not helms.has(int(e.id)):
			Rafts.land(world, defs, e)


## 0.84 (boats): where a boat comes in at the edge it crossed (`dir`, the way it went): the open
## water (nothing on it, not under a bridge) nearest `from` within EDGE_WATER tiles in from that edge,
## searched along the edge out from `from`, the edge's own row or column first; (-1, -1) if the land
## has no water there (the boat comes in beached).
const EDGE_WATER := 3
static func water_near(world, from: Vector2i, dir: Vector2i, taken := {}) -> Vector2i:
	var w := int(world.map.width)
	var h := int(world.map.height)
	var Rafts = Lazy.l(RAFTS)
	var span := h if dir.x != 0 else w
	for off in span:
		for sgn in ([1] if off == 0 else [-1, 1]):
			for depth in EDGE_WATER:
				var p := from
				if dir.x != 0:
					p = Vector2i(depth if dir == EAST else w - 1 - depth, from.y + off * sgn)
				else:
					p = Vector2i(from.x + off * sgn, depth if dir == SOUTH else h - 1 - depth)
				if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h or taken.has(p):
					continue
				if Rafts.water(world, p) and world.structure_at(p) == null:
					return p
	return Vector2i(-1, -1)


## The open, walkable tile nearest `from` not in `taken` (rings outward), else `from`.
static func open_near(world, from: Vector2i, taken := {}) -> Vector2i:
	for r in 60:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if p.x < 0 or p.y < 0 or p.x >= int(world.map.width) or p.y >= int(world.map.height):
					continue
				if taken.has(p) or not world.map.walkable(p) or world.structure_at(p) != null:
					continue
				return p
	return from


# --- catching up a frozen map --------------------------------------------------------------------------

## The day step takes over the map (as the skip's begin, with nobody stepping back: the player is
## not here). Then `catch_up_day` for each of `catch_up_days`, then `catch_up_end`.
static func catch_up_begin(world, defs) -> void:
	world._defs = defs
	Lazy.l(NIGHT).finish(world, defs)
	Lazy.l(ORDERS).settle_all(world, defs)   # (0.80: as Skip.begin since orders079: bands' camps struck, their orders gone)
	Lazy.l(TRIP).settle_all(world, defs)
	Lazy.l(TIER3).lift_all(world, defs)
	Lazy.l(RAFTS).land_all(world, defs)
	Lazy.l(ANIMALS).clear(world)
	world.skipping = true
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "person" and e.alive and e.tier == 1:
			if Places.home_id(world, e) == "":
				continue
			Lazy.l(TIERS).demote(world, defs, e)


## Whole days between the map's clock and `now` to live by the day step (at most CATCH_UP_MOST).
static func catch_up_days(world, now: int) -> int:
	return clampi((now - int(world.time)) / Clock.DAY, 0, catch_up_most)


static func catch_up_day(world, defs) -> void:
	Lazy.l(CHRONICLE).day(world, defs)


## The map's clock is the world's again; what was lived is on its log (`caught_up`).
static func catch_up_end(world, defs, now: int, from: int, days: int) -> void:
	world.skipping = false
	if int(world.time) < now:
		_untold(world, now - int(world.time))
		world.time = now
	Lazy.l(WEATHER).update(world, defs)
	world.record("caught_up", [], {"from": from, "days": days}, false)


## 1.1 (playtest: Hale and Tamsin's Stonehurst vanished, hut, camp, and all, the first midnight after
## the designer came home: their home map, frozen 382 days, was lived 60 of them; the founding began on
## the 57th, and the clock's jump over the untold rest made it 326 days old, so the give-up rule took it
## at once). Clocks that count lived days jump with the world's over the untold ones: a founding's
## give-up clock (Exodus FOUNDING `t`). When it was founded (`founded_on`) is the story's and stays.
static func _untold(world, gap: int) -> void:
	for pid in world.place_ids.keys():
		var pe = world.entities.get(int(world.place_ids[pid]))
		if pe != null and pe.ai.get("founding") is Dictionary and pe.ai.founding.has("t"):
			pe.ai.founding["t"] = int(pe.ai.founding.t) + gap


# --- building a summarised map --------------------------------------------------------------------------

## "last two seasons" / "last year": how long a new land has lived before you arrive, in words.
static func lived_words(defs) -> String:
	var season := int(defs.config.calendar.season_days)
	var n := ["", "", "two", "three", "four", "five", "six", "seven", "eight"]
	if BUILD_DAYS < season * 4:
		var s := maxi(1, roundi(float(BUILD_DAYS) / season))
		return "last season" if s == 1 else "last %s seasons" % n[mini(s, 8)]
	var y := roundi(float(BUILD_DAYS) / (season * 4))
	return "last year" if y == 1 else "last %s years" % n[mini(y, 8)]


## Map `k` made in full from its summary (its seed, its villages as wishes), founded BUILD_DAYS
## (`days`) before `now` (or when the world began, if that is later) with nobody of the player's there (the player a stub), its far places those
## beyond its gates. Not yet caught up: the caller runs catch_up_* from its clock to `now`.
static func build(defs, atlas: Dictionary, k: String, now: int, pc_id: int, days := -1):
	if days < 0:
		days = build_days
	var m: Dictionary = atlas.maps[k]
	var World = Lazy.l(WORLD)
	var w = World.new()
	# never before the world began (World.found's first moment): a young world's land is as young as
	# it, not founded at a negative clock, where every stamp kept as 0 for "never" (a dose's `until`,
	# a cooldown) reads as still to come and day numbers truncate toward the wrong day
	var begun := mini(int(defs.config.start.hour) * Clock.HOUR, now)
	var start: int = maxi(now - days * Clock.DAY, begun)
	w.found(defs, int(String(m.seed)), "", true, {"map": "made", "map_seed": int(String(m.seed)), "wishes": wishes(defs, atlas, k),
			"time": start, "next_id": int(atlas.get("next_id", 1)), "pc_id": pc_id, "visit": true})
	w.cell = k
	w.atlas = atlas
	Lazy.l("res://sim/systems/rings.gd").stamp(w)   # 0.94: its guard villages are rung by Mapgen
	provision(w, defs)
	_stub(w, w.pc_entity(), "")
	w.pc_entity().ai.away["to"] = ""
	w.far = far_for(defs, atlas, k, start)
	var made: Dictionary = w.made_kinds
	m["kinds"] = made.duplicate()
	m["state"] = "built"
	m["built_at"] = now
	summarise(w, defs)
	return w


## 0.84 (folk): the days of eating and burning a village founded at `t` holds, as a settled one
## would by that day of the year: through autumn and winter `lean_days` (to the end of winter and
## LEAN_SPARE into spring); through spring LEAN_SPARE rising to Priorities' summer share of a
## winter (0.6 a season), through summer rising to autumn's whole lean (so no edge: the designer's
## 9,1 was founded on the last day of summer with a week's food a head, `lean_days` 0, and its
## founding days ran straight into autumn and winter). Continuous through the year; FOUND_STAND
## more days of eating are added to it always.
static func found_days(t: int, cal: Dictionary) -> float:
	var sd := float(cal.season_days)
	var at := float(Clock.day_of_season(t, cal) - 1) / sd
	match Clock.season(t, cal):
		"spring":
			return lerpf(float(LEAN_SPARE), SUMMER_SHARE * sd, at)
		"summer":
			return lerpf(SUMMER_SHARE * sd, 2.0 * sd + LEAN_SPARE, at)
	return float(lean_days(t, cal))


const SUMMER_SHARE := 0.6     # 0.84 (folk): of a winter's food a village founded in summer is given
const FOUND_STAND := 8        # 0.84 (folk): days of eating a household keeps whatever the season


## 0.80: the days of eating and burning a village founded at `t` is given beyond its usual stores:
## founded in autumn or winter, what a settled village would have laid by, to the end of winter and
## LEAN_SPARE days into spring; otherwise none (the land feeds them, as the founding days show).
static func lean_days(t: int, cal: Dictionary) -> int:
	var sd := int(cal.season_days)
	var left := sd - Clock.day_of_season(t, cal) + 1
	match Clock.season(t, cal):
		"autumn":
			return left + sd + LEAN_SPARE
		"winter":
			return left + LEAN_SPARE
	return 0


## A built map's villages, just founded, given food and firewood for `lean_days` (through the ledger,
## into their own stores; no draws). The far place's own food is in the founding as before; this is
## only the floor a season asks. (0.80: founded in winter with a week's food, 17 of 50 died and half
## the rest left within the founding days: check (b) in CLAUDE.md "0.80: Here Be Dragons on 0.79.1".)
static func provision(w, defs) -> void:
	var days: float = found_days(int(w.time), defs.config.calendar)   # 0.84 (folk): every season, not only autumn and winter
	var eat_days: float = days + FOUND_STAND
	var Priorities = Lazy.l(PRIORITIES)
	var per_day: float = Lazy.l(CHRONICLE)._per_person_day(defs)
	var nutr := float(defs.get_def("items", FOUND_FOOD).get("properties", {}).get("nutrition", 0.0))
	var heat := float(defs.get_def("items", FOUND_FUEL).get("properties", {}).get("fuel", 0.0))
	var ids: Array = w.made_kinds.keys()
	ids.sort()
	for pid in ids:
		var members: Array = Places.members(w, String(pid))
		if members.is_empty():
			continue
		var home: Rect2i = Places.area(w, String(pid))
		if nutr > 0.0:
			var short := per_day * members.size() * eat_days - Places.food_at(w, defs, home)
			_lay_by(w, defs, members[0], home, FOUND_FOOD, ceili(short / nutr))
		if heat > 0.0:
			var want: float = Priorities.burn_per_day(w, defs, home) * days
			_lay_by(w, defs, members[0], home, FOUND_FUEL, ceili(want - float(Priorities.fuel_in(defs, Places.stock(w, defs, home)))))


static func _lay_by(w, defs, e, home: Rect2i, item: String, n: int) -> void:
	if n <= 0:
		return
	var st = Places.store_for(w, defs, e, home, item)
	if st == null:
		return
	Lazy.l(INVENTORY).add(st.storage, item, n)
	w.ledger_change(item, n)


# --- Leave band: a band led onto another map goes home without the player -----------------------------

## The people with the player (of their band, following them, within reach or not) whose home is on
## another map: they came across with the player. In id order.
static func band_from_away(world) -> Array:
	if not on(world):
		return []
	var pc = world.pc_entity()
	var Groups = Lazy.l(GROUPS)
	var g = Groups.group_of(world, pc)
	var out := []
	for e in world.living_people():
		if e.id == pc.id:
			continue
		if away_home(world, e) == "":   # (0.83.3: one who has made a home here since is home)
			continue
		var follows: bool = e.ai.get("follow") is Dictionary and int(e.ai.follow.get("l", -1)) == int(pc.id)
		var of_band: bool = g != null and Groups.group_of(world, e) == g
		if follows or of_band:
			out.append(e)
	return out


## Leave band: they go back to the homestead without the player, each to the map their home is on
## (frozen: they are queued in `atlas.arrivals` and step in at home when that map next wakes). A
## trip of the player's ends ("sent_home"). On this map they stay as stubs. "" or why not.
static func send_home(world, defs) -> String:
	var going := band_from_away(world)
	if going.is_empty():
		return "Nobody here has a home on another map."
	var pc = world.pc_entity()
	var Groups = Lazy.l(GROUPS)
	var g = Groups.group_of(world, pc)
	if g != null and Lazy.l(TRIP).is_trip(g) and Groups.leader_id(g) == int(pc.id):
		Lazy.l(TRIP).finish(world, defs, g, "sent_home")
	var by_map := {}
	for e in going:
		Lazy.l(COMBAT).leave_combat(world, e)
		e.ai.erase("follow")
		var gb: Dictionary = Groups.bond_of(world, e.id)
		if not gb.is_empty() and g != null and int(gb.b) == int(g.id):
			Social.end(world, gb, "sent_home")
		var k := String(e.ai.homemap)
		if not by_map.has(k):
			by_map[k] = []
		by_map[k].append(e)
	var arr: Dictionary = world.atlas.get("arrivals", {})
	world.atlas["arrivals"] = arr
	for k in by_map:
		var inset := {}
		for e in by_map[k]:
			inset[int(e.id)] = true
		var ents := []
		for e in by_map[k]:
			ents.append(e.to_dict())
		var bonds := []
		for b in world.bonds:
			if inset.has(int(b.a)) and inset.has(int(b.b)):
				bonds.append(b.duplicate(true))
		var ops := []
		for o in world.opinions:
			if inset.has(o.x) and inset.has(o.y):
				ops.append([o.x, o.y, world.opinions[o]])
		ops.sort()
		for e in by_map[k]:
			_stub(world, e, k)
		if not arr.has(k):
			arr[k] = []
		arr[k].append({"from": String(world.cell), "t": world.time, "ents": ents, "bonds": bonds, "opinions": ops})
		world.record("sent_home", [pc.id], {"to": k, "n": by_map[k].size(), "ids": inset.keys()}, true)
	world._ids_cache = []
	world._home_cache = {}
	world.touch_bonds()
	hand_on_ids(world)
	return ""


## 0.83.3: the map `e`'s home is on when it isn't this one: their `homemap` (set as they crossed with
## the player), "" when they have none, it is this map, or they have made a home here since (a
## home bond on this map is where they live: an older save kept the stale key).
static func away_home(world, e) -> String:
	if not on(world) or e == null or e.kind != "person":
		return ""
	var hm := String(e.ai.get("homemap", ""))
	if hm == "" or hm == String(world.cell):
		return ""
	var h := Places.home_id(world, e)
	return hm if h == "" or Places.is_group_home(h) else ""


## 0.83.3 (playtest: "After I disbanded my original band, Brida had a 'going home' notification and
## then didn't move. Probably because she was on another map and didn't have a path home."): one let
## go with their home on another map (Sally.release, a trip's end: `homeward`) walks to this map's
## edge on the way to it (`edge_toward`) and crosses there, as the player does, into `atlas.arrivals`
## like Leave band's: they step in at home when that map next wakes. Away from the bubble, or with
## no way to the edge, they go at once. Sally.act_home and Tiers ("go_home") call it.
## The tile at this map's edge toward map `k` nearest `from` (walkable), or (-1, -1).
static func edge_toward(world, k: String, from: Vector2i) -> Vector2i:
	var here := cell_of(String(world.cell))
	var there := cell_of(k)
	if here.x < 0 or there.x < 0 or world.map == null:
		return Vector2i(-1, -1)
	var cols := int(world.atlas.get("cols", COLS))
	var dx := posmod(there.x - here.x, cols)
	if dx > cols / 2:
		dx -= cols
	var w := int(world.map.width)
	var h := int(world.map.height)
	var at := Vector2i(-1, -1)
	if dx > 0:
		at = Vector2i(w - 1, from.y)
	elif dx < 0:
		at = Vector2i(0, from.y)
	elif there.y < here.y:
		at = Vector2i(from.x, 0)
	elif there.y > here.y:
		at = Vector2i(from.x, h - 1)
	else:
		return Vector2i(-1, -1)
	var p := open_near(world, at)
	return p if world.map.walkable(p) else Vector2i(-1, -1)


## They cross to their home's map: out of this one (a stub here, as Leave band leaves them), queued
## to step in at home there. Recorded `went_home_away` [e] {to}.
static func cross_home(world, defs, e) -> void:
	var k := away_home(world, e)
	if k == "":
		return
	Lazy.l(COMBAT).leave_combat(world, e)
	e.ai.erase("follow")
	e.ai.erase("homeward")
	var Groups = Lazy.l(GROUPS)
	var gb: Dictionary = Groups.bond_of(world, e.id)
	if not gb.is_empty():
		Social.end(world, gb, "went_home")
	var arr: Dictionary = world.atlas.get("arrivals", {})
	world.atlas["arrivals"] = arr
	if not arr.has(k):
		arr[k] = []
	arr[k].append({"from": String(world.cell), "t": world.time, "ents": [e.to_dict()], "bonds": [], "opinions": []})
	world.record("went_home_away", [e.id], {"to": k}, Social.opinion(world, world.pc, e.id) >= 30.0 or not Social.bonds_between(world, world.pc, e.id).is_empty())
	_stub(world, e, k)
	world._ids_cache = []
	world._home_cache = {}
	world.touch_bonds()
	hand_on_ids(world)


## Those sent home to this map (Leave band) step in at home: in their beds' huts, or about their
## home; their band's stub here (a group that went with them) is no band of theirs now.
static func apply_arrivals(world, defs) -> void:
	var arr: Dictionary = world.atlas.get("arrivals", {})
	var k := String(world.cell)
	if not arr.has(k):
		return
	for bundle in arr[k]:
		var got := _take_in(world, defs, bundle)
		var ids := []
		for e in got.arrived:
			ids.append(int(e.id))
			for b in Social.bonds_of(world, e.id).duplicate():
				var o = world.entities.get(Social.other(b, e.id))
				if o != null and o.kind == "group" and not o.alive:
					Social.end(world, b, "sent_home")
			var home := Places.home_id(world, e)
			var at: Vector2i = e.bed if e.bed != null else Vector2i(-1, -1)
			if at.x < 0:
				var r: Rect2i = Places.area(world, home) if home != "" else Rect2i()
				at = open_near(world, r.get_center() if r.size.x > 0 else world.map.spawn)
			e.pos = at
		world.record("came_home", ids, {"from": String(bundle.get("from", "")), "n": ids.size()}, true)
	arr.erase(k)


# --- going to another map: the whole of it, for the screen ----------------------------------------------

## The map `k` made live for arrival: its frozen file read, or (never yet built) built from its
## summary; those sent home to it taken in; then caught up to `now` a day at a time (`progress`
## (done, total) after each day; the worker's to call). {world, since (when it was frozen, -1
## new), built (true when made now), error}. `progress` is called (stage, done, total): "build"
## (0, 1) before a map is made, "catch_up" (day, days) after each day, "arrive" (0, 1).
static func thaw(store, defs, atlas: Dictionary, k: String, now: int, pc_id: int, progress := Callable()) -> Dictionary:
	var w = null
	var since := -1
	var made := false
	if built(atlas, k) and store != null and store.has_map(k):
		var r: Dictionary = store.load_map(k, defs)
		if r.world == null:
			return {"world": null, "error": "the map %s can't be read: %s" % [k, r.error]}
		w = r.world
		since = int(w.frozen_at) if int(w.frozen_at) >= 0 else int(w.time)
		w.frozen_at = -1
	else:
		if progress.is_valid():
			progress.call("build", 0, 1)
		w = build(defs, atlas, k, now, pc_id)
		made = true
	w.atlas = atlas
	w.cell = k
	take_ids(w, atlas)
	ring_old(w, defs)   # 0.94: a land made before is given its guard villages' rings, once
	apply_arrivals(w, defs)
	var from := int(w.time)
	var days := catch_up_days(w, now)
	catch_up_begin(w, defs)
	if watch.is_valid():
		watch.call(w, "begin", 0)
	for i in days:
		catch_up_day(w, defs)
		if progress.is_valid():
			progress.call("catch_up", i + 1, days)
		if watch.is_valid():
			watch.call(w, "catch_up", i + 1)
	catch_up_end(w, defs, now, from, days)
	if made:
		summarise(w, defs)   # (the summary as its year has left it)
	sync_far(w)
	return {"world": w, "since": since, "built": made, "error": "", "days": days}


## The player crosses the edge going `dir`: the party leaves this map (`depart`), the map is
## summarised and frozen (its file written), the next map is made live (`thaw`) and the party
## arrives on it. The caller saves the new live map (Store.save writes the atlas, then world.json:
## the commit point) and makes it the screen's. On a freezing error the party is put back and
## nothing has changed. {world, since, built, error}.
## 0.84: `digest` is the screen's (view/lands_digest.gd): (world, defs) -> its words for the land being
## left, kept on the player's line (systems/lands.gd) for the reading screens elsewhere.
static func cross(store, world, defs, dir: Vector2i, game_version: String, progress := Callable(), digest := Callable()) -> Dictionary:
	var why := crossing_refusal(world, defs, dir)
	if why != "":
		return {"world": null, "error": why}
	if progress.is_valid():
		progress.call("freeze", 0, 1)
	var now := int(world.time)
	if digest.is_valid():   # 0.84: what the screens will show of this land while the player is elsewhere
		Lazy.l(LANDS).keep_digest(world, digest.call(world, defs))
	var bundle := depart(world, defs, dir)
	summarise(world, defs)
	hand_on_ids(world)
	var err: Error = store.freeze_map(world, defs, game_version) if store != null else OK
	if err != OK:
		_undo(world, defs, bundle)
		return {"world": null, "error": "the map couldn't be written (%s): you stay where you are" % error_string(err)}
	world.frozen_at = -1   # (the World in memory is done with; its file is frozen)
	var r := thaw(store, defs, world.atlas, String(bundle.to), now, int(world.pc), progress)
	if r.world == null:
		return r
	if progress.is_valid():
		progress.call("arrive", 0, 1)
	arrive(r.world, defs, bundle, bool(r.get("built", false)))
	world.atlas["live"] = String(bundle.to)
	return r


## A crossing that can't be written: the party back where they stood on this map.
static func _undo(world, defs, bundle: Dictionary) -> void:
	var back := bundle.duplicate()
	back["from"] = String(world.cell)
	back["homes"] = {}
	_take_in(world, defs, back)   # (each where they stood: the bundle has their places)
	world.frozen_at = -1
	world.atlas["live"] = String(world.cell)
