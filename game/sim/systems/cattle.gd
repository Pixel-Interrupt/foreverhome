extends RefCounted
## 0.70 "Farming": cows and pigs (playtest: "more animals, especially cows"; the designer's
## decisions: cows for milk, butter, cheese, beef and leather, heavy hay eaters and dear; pigs
## that eat scraps, forage in the woods, breed fast and give a lot of meat; feral pigs like the
## feral goats). 0.79: manure and mucking out are gone (the designer: "remove mucking out stalls,
## remove manure as an item"). Cows and pigs are livestock kinds
## like the goat (data/animals/livestock.json) and go through Livestock for everything a kept
## animal does; this file holds what is new, each piece a word in their livestock block:
##
## - `forages` {tag, within}: it grazes in its grazing seasons only within `within` tiles of that
##   ground (a pig, the woods); anywhere else it wants its feed (Livestock._live).
## - `eats_scraps`: food rotting in a store at home goes to the hungry of that kind there instead
##   of nowhere (Spoilage._spoil -> `scraps`), at SCRAP_WORTH of its food.
## - `breeds.litter` [least, most]: young at a birth (Livestock._births, Feral._young).
## - `cull` {keep, seasons}: villagers slaughter grown ones past `keep` in those seasons, and one
##   whenever the herd is full, one a kind a day (`ai.culled` on the place entity), the newest
##   grown first (the old breeders stay). Never at the player's home: theirs to decide.
##
## Parity (the same rules in every tier): culling is a Livestock.next_job kind "cull" in the
## bubble (walk to the beast, work the slaughter) and the hourly tier (Livestock.tier2_tend: at
## once, into the store), and the day step and tier 3 do it at once for the household
## (Livestock.day). Butter, cheese and leather
## are data: cheese and tanning are laying-by recipes at the drying rack, so Preserve has
## villagers make them from the milk and the hides in their stores, as they dry meat.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const SCORE_CULL := 0.31       # the autumn's killing: under the day's milk and eggs (0.35)
const SCRAP_WORTH := 4.0       # food points a point of rotting nutrition gives a pig (fed is 50 points from 6: half, gone off)
const FORAGE_CELL := 4         # the woods are looked for from the middle of a 4-tile square
const NONE := {}
const NO_LIST := []


static func _L():
	return Lazy.l("res://sim/systems/livestock.gd")


# --- foraging -------------------------------------------------------------------------------

static var _forage := {}
static var _forage_key := ""

## Whether one of a kind that `forages` finds its ground within reach where it stands (a kind
## without it: always). Kept per 4-tile square while the map's land is the same.
static func forage_ok(world, defs, e, ld: Dictionary) -> bool:
	var fo: Dictionary = ld.get("forages", NONE)
	if fo.is_empty():
		return true
	var pos = e.pos
	if pos == null:
		pos = _L().place_area(world, e).get_center()
	var mk := "%s|%d" % [world.map.id, world.map.worked_sig.length()]
	if mk != _forage_key:
		_forage_key = mk
		_forage = {}
	var cx: int = int(pos.x) / FORAGE_CELL
	var cy: int = int(pos.y) / FORAGE_CELL
	var key := "%s|%d|%d|%d" % [String(fo.tag), cx, cy, int(fo.within)]
	var got = _forage.get(key)
	if got != null:
		return got
	var c := Vector2i(cx * FORAGE_CELL + FORAGE_CELL / 2, cy * FORAGE_CELL + FORAGE_CELL / 2)
	var r := int(fo.within)
	var found := false
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if world.map.has_tag(c + Vector2i(dx, dy), String(fo.tag)):
				found = true
				break
		if found:
			break
	_forage[key] = found
	return found


## The screen's words for a forager out of reach of its ground ("" otherwise).
static func forage_words(world, defs, e) -> String:
	var ld: Dictionary = _L().block(defs, e)
	var fo: Dictionary = ld.get("forages", NONE)
	if fo.is_empty() or forage_ok(world, defs, e, ld):
		return ""
	var t: Dictionary = {}
	for tid in defs.ids("terrain"):
		if String(fo.tag) in defs.get_def("terrain", tid).get("tags", NO_LIST):
			t = defs.get_def("terrain", tid)
			break
	return "No %s within %d tiles to forage in: it wants feeding." % [String(t.get("label", fo.tag)).to_lower(), int(fo.within)]


# --- litters --------------------------------------------------------------------------------

## How many young at a birth (one unless the kind has a litter), by world.rng only for a litter.
static func litter(world, ld: Dictionary) -> int:
	var l: Array = ld.get("breeds", NONE).get("litter", NO_LIST)
	if l.size() < 2:
		return 1
	return world.rng.randi_range(int(l[0]), int(l[1]))


# --- scraps ---------------------------------------------------------------------------------

static var _scrap_defs = null
static var _scrap_kinds := []

static func scrap_kinds(defs) -> Array:
	if not is_same(_scrap_defs, defs):
		_scrap_defs = defs
		_scrap_kinds = []
		for k in defs.ids("animals"):
			if bool(defs.get_def("animals", k).get("livestock", NONE).get("eats_scraps", false)):
				_scrap_kinds.append(k)
	return _scrap_kinds


## A stack of food rotted in a store (Spoilage): the hungry of a kind that eats scraps, kept by
## the place the store stands in, have it, hungriest first. Nothing is drawn.
static func scraps(world, defs, store: Dictionary, item: String, qty: int) -> void:
	if scrap_kinds(defs).is_empty():
		return
	var food: float = float(defs.get_def("items", item).get("properties", NONE).get("nutrition", 0.0)) * qty * SCRAP_WORTH
	if food <= 0.0 or not store.has("pos"):
		return
	var pl: Dictionary = world.map.place_at(Vector2i(int(store.pos[0]), int(store.pos[1])))
	if pl.is_empty():
		return
	var L = _L()
	var hungry := []
	for a in L.owned(world, String(pl.id)):
		if a.alive and String(a.animal) in _scrap_kinds and L.hungry(a):
			hungry.append(a)
	if hungry.is_empty():
		return
	hungry.sort_custom(func(x, y): return float(x.needs.food) < float(y.needs.food) or (float(x.needs.food) == float(y.needs.food) and x.id < y.id))
	var fed := 0
	for a in hungry:
		if food <= 0.0:
			break
		var want: float = 100.0 - float(a.needs.food)
		var got: float = minf(want, food)
		a.needs["food"] = float(a.needs.food) + got
		a.ai.erase("starving_since")
		food -= got
		fed += 1
	world.record("ate_scraps", [], {"place": String(pl.id), "item": item, "qty": qty, "fed": fed})


# --- culling --------------------------------------------------------------------------------

## The one of a place's herd its household would slaughter today, or null: of a kind with a
## `cull`, grown, not led or sitting, past `keep` grown in a cull season (or the herd full),
## and none of that kind culled today. The newest grown goes first. Never the player's home.
static func cull_target(world, defs, place_id: String, herd: Array) -> Variant:
	if place_id == "" or place_id == Places.home_id(world, world.pc_entity()):
		return null
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	if pe == null:
		return null
	var L = _L()
	var season := Clock.season(world.time, defs.config.calendar)
	var today := Clock.day(world.time)
	var culled: Dictionary = pe.ai.get("culled", NONE)
	var by_kind := {}
	for a in herd:
		if a.alive and not L.block(defs, a).get("cull", NONE).is_empty():
			if not by_kind.has(a.animal):
				by_kind[a.animal] = []
			by_kind[a.animal].append(a)
	var kinds: Array = by_kind.keys()
	kinds.sort()
	for kind in kinds:
		if int(culled.get(kind, -1)) == today:
			continue
		var ld: Dictionary = defs.get_def("animals", kind).livestock
		var all: Array = L.owned(world, place_id).filter(func(x): return x.alive and x.animal == kind)
		var grown: Array = all.filter(func(x): return not L.young(world, x))
		var full: bool = all.size() >= int(ld.get("breeds", NONE).get("max_herd", 1 << 30))
		if grown.size() <= int(ld.cull.keep) or not (season in ld.cull.seasons or full):
			continue
		var pick = null
		for a in by_kind[kind]:
			if L.young(world, a) or a.ai.has("led_by") or a.ai.has("sitting") or a.ai.has("hitched"):
				continue
			if pick == null or a.id > pick.id:
				pick = a
		if pick != null:
			return pick
	return null


## The day's cull of a kind is done (stamped on the place entity, whole numbers).
static func culled(world, place_id: String, kind: String) -> void:
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	if pe == null:
		return
	var c: Dictionary = pe.ai.get("culled", {}).duplicate()
	c[kind] = Clock.day(world.time)
	pe.ai["culled"] = c


## Away from the player: `by` slaughters `a` at once, the meat and hide into the stores at home
## (what they have no room for stays in the pack). Returns what was made.
static func cull_away(world, defs, by, a, home: Rect2i) -> Dictionary:
	var L = _L()
	var got: Dictionary = L.slaughter(world, defs, by, a)
	for item in got:
		Places.put_away_from(world, defs, by, home, by.inventory, String(item), int(got[item]))
	culled(world, L.place_of(world, a), String(a.animal))
	return got


# --- the AI's jobs (Livestock.next_job asks these) ------------------------------------------

## A cull job for `e` among `herd` (their tier's), or {}.
static func cull_job(world, defs, e, herd: Array, place: String) -> Dictionary:
	var a = cull_target(world, defs, place, herd)
	if a == null:
		return {}
	var pid: String = _L().process_for(defs, String(a.animal), "slaughter")
	if pid == "":
		return {}
	if e.tier == 1:   # in the bubble the meat and hide go into the pack first: room for them, or not now
		var kg := 0.0
		for d in defs.get_def("animals", String(a.animal)).get("drops", NO_LIST):
			kg += float(defs.get_def("items", String(d.item)).get("weight", 0.0)) * int(d.qty)
		if Inventory.weight(defs, e.inventory) + kg > Inventory.carry_limit(defs, e):
			return {}
	return {"kind": "cull", "pid": pid, "animal": a.id, "score": SCORE_CULL}


## Whether an item is one this file's work leaves in a villager's pack to be put away at home
## (AI._to_put_away): a green hide, leather.
static func goes_home(_defs, item: String) -> bool:
	return item == "cowhide" or item == "leather"


static func carrying(e) -> bool:
	for st in e.inventory:
		if String(st.item) == "cowhide" or String(st.item) == "leather":
			return true
	return false
