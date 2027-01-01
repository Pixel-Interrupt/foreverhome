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
##
## 1.6 (cull_for_winter): what a herd's household slaughters (`cull_target`), of every kind but the
## pets, the player's household too. The `cull` counts of 0.70 are gone: it is reckoned from the feed.
## Driven by: hunger (meat before the winter, and hay and grain that won't stretch to it).
## Over-optimised: a herd cut to a pair breeds back slowly, and its milk, wool, and eggs go with it.
## Ties and cost: the feed figures the screen shows (Livestock.feed_pools), the trades' and covenants'
## own rules. Reckoned once a day a place, and only when the winter is as near as the herd is big.
##
## Parity (the same rules in every tier): culling is a Livestock.next_job kind "cull" in the
## bubble (walk to the beast, work the slaughter) and the hourly tier (Livestock.tier2_tend: at
## once, into the store), and the day step and tier 3 do it at once for the household
## (Livestock.day). Butter, cheese, and leather are data: cheese is a laying-by recipe at the drying
## rack (Preserve), and tanning a home craft (HomeCrafts), from the milk and the hides in the stores.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const SCORE_CULL := 0.31       # the winter's killing: under the day's milk and eggs (0.35)
const SCORE_STARVING := 0.4    # ...and a starving beast's over them: it is dead in days, for nothing
const BREEDERS := 2            # grown ones of a kind always left to breed (as a village sells none of its last pair)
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

## 1.6 (cull_for_winter; the designer: "Villagers should also slaughter goats, sheep, and chickens
## that won't survive the winter. They should also slaughter them if they're starving", and of their
## own village: "the same rules everywhere else"): the one of a place's herd its household would
## slaughter now, or null. Any kind there is a slaughter process for that is no pet (`butchered`):
## first one starving (`starving_since`: it leaves nothing once it has starved), one a kind a day and any
## that would be dead by the next; then, one a kind a day too, the newest grown first, of what the feed at home won't carry through the
## winter (`spare`). One led, hitched, driven, or sitting is left, and one with a name of its own goes
## last. `who`, the one to do it, keeps the village's covenant.
static func cull_target(world, defs, place_id: String, herd: Array, who = null) -> Variant:
	var pe = _place(world, place_id)
	if pe == null or herd.is_empty():
		return null
	var L = _L()
	var by_kind := {}
	for a in herd:
		if a.alive and butchered(defs, String(a.animal)):
			if not by_kind.has(a.animal):
				by_kind[a.animal] = []
			by_kind[a.animal].append(a)
	if by_kind.is_empty():
		return null
	var kinds: Array = by_kind.keys()
	kinds.sort()
	var culled: Dictionary = pe.ai.get("culled", NONE)
	var out = null
	for kind in kinds:
		var done: bool = int(culled.get(kind, -1)) == Clock.day(world.time)   # (one a kind a day: in a crowded pen the rest may have grass enough by tomorrow)
		for a in by_kind[kind]:
			if a.ai.has("starving_since") and (not done or _dying(world, defs, a)) and not _busy(a) and not _grass_first(world, defs, place_id, a) and (out == null or int(a.ai.starving_since) < int(out.ai.starving_since)):
				out = a
	if out == null:
		var over: Dictionary = spare(world, defs, place_id, pe)
		for kind in kinds:
			if int(over.get(kind, 0)) <= 0 or int(culled.get(kind, -1)) == Clock.day(world.time):
				continue
			for a in by_kind[kind]:
				if L.young(world, a) or _busy(a):
					continue
				if out == null or (a.ai.has("named") == out.ai.has("named") and a.id > out.id) or (out.ai.has("named") and not a.ai.has("named")):
					out = a
			if out != null:
				break
	if out != null and who != null and Lazy.l("res://sim/systems/covenant.gd").keeps(world, defs, who, "slaughter"):
		return null
	return out


static func _place(world, place_id: String) -> Variant:
	return world.entities.get(int(world.place_ids.get(place_id, -1))) if place_id != "" else null


## Whether a kind is ever slaughtered: there is a way to (a slaughter process) and it is no pet
## (pets_not_slaughtered: the data's own word, Pets.is_pet_kind, never a list of kinds).
static func butchered(defs, kind: String) -> bool:
	return _L().process_for(defs, kind, "slaughter") != "" and not Lazy.l("res://sim/systems/pets.gd").is_pet_kind(defs, kind)


## Starving, and dead of it before the next day's turn is done.
static func _dying(world, defs, a) -> bool:
	return int(a.ai.starving_since) + float(_L().block(defs, a).get("starves_after_days", 4.0)) * Clock.DAY <= world.time + 1.5 * Clock.DAY


static func _busy(a) -> bool:
	return a.ai.has("led_by") or a.ai.has("sitting") or a.ai.has("hitched") or a.ai.has("driven")


## One of the last BREEDERS of its kind there, starving, but with the grass back before it would die:
## it lives, and breeds. (Where it can graze now and still starves, a crowded pen, there is no wait.)
static func _grass_first(world, defs, place_id: String, a) -> bool:
	var L = _L()
	var st: Array = L.hungry_stretch(world, defs, String(a.animal))
	if int(st[1]) <= 0 or int(st[0]) > 0:
		return false
	var dies: float = int(a.ai.starving_since) + float(L.block(defs, a).get("starves_after_days", 4.0)) * Clock.DAY
	if (Clock.day(world.time) + int(st[1])) * Clock.DAY >= dies:
		return false
	return L.owned(world, place_id).filter(func(x): return x.alive and x.animal == a.animal).size() <= BREEDERS


## {kind: how many} of a place's herd that the feed in its stores won't carry through the winter
## and that must be begun on by now, at one a kind a day: nothing while there is still time for more
## hay to come in. Reckoned once a day from the feed there is (Livestock.feed_pools, what the screen's
## figures are made of): while the winter's rounds are more than the stores', one fewer of the kind in
## the pool with the most past a pair (then the bigger eater). Kept on the place (`ai.spare`: the
## day, then the counts); `pe` null only reads (the chore board).
static func spare(world, defs, place_id: String, pe = null) -> Dictionary:
	var today := Clock.day(world.time)
	var home = _place(world, place_id)
	var kept: Dictionary = home.ai.get("spare", NONE) if home != null else NONE
	if int(kept.get("d", -1)) == today:
		return kept.n
	var out := {}
	var L = _L()
	var grown := {}
	var head := {}
	for a in L.owned(world, place_id):
		if a.alive and butchered(defs, String(a.animal)):
			head[a.animal] = int(head.get(a.animal, 0)) + 1
			if not L.young(world, a):
				grown[a.animal] = int(grown.get(a.animal, 0)) + 1
	var near := false   # (most of the year no winter is near enough to ask)
	for kind in grown:
		if int(grown[kind]) > BREEDERS:
			var st: Array = L.hungry_stretch(world, defs, kind)
			near = near or (int(st[1]) > 0 and int(st[0]) <= int(grown[kind]) - BREEDERS)
	if near:
		for p in L.feed_pools(world, defs, place_id).pools:
			var over := {}
			var left: float = float(p.per_day) * float(p.cover) - float(p.have)
			while left > 0.0001:
				var pick := ""
				for kind in p.kinds:
					var n: int = int(grown.get(kind, 0)) - BREEDERS - int(over.get(kind, 0))
					if n <= 0:
						continue
					var m: int = int(grown.get(pick, 0)) - BREEDERS - int(over.get(pick, 0))
					if pick == "" or n > m or (n == m and L.feed_per_day(defs, kind) > L.feed_per_day(defs, pick)):
						pick = kind
				if pick == "":
					break
				over[pick] = int(over.get(pick, 0)) + 1
				left -= L.feed_per_day(defs, pick) * float(p.cover)
			for kind in over:
				if int(p.starts_in) <= int(over[kind]):
					out[kind] = int(over[kind])
	if pe != null:
		pe.ai["spare"] = {"d": today, "n": out}
	return out


## The day's cull of a kind is done (stamped on the place entity, whole numbers).
static func culled(world, place_id: String, kind: String) -> void:
	var pe = _place(world, place_id)
	if pe == null:
		return
	var c: Dictionary = pe.ai.get("culled", {}).duplicate()
	c[kind] = Clock.day(world.time)
	pe.ai["culled"] = c


## The day step's and tier 3's: every one the household would slaughter today, by `by`, at once.
static func cull_day(world, defs, by, place_id: String, herd: Array, home: Rect2i) -> void:
	while true:
		var a = cull_target(world, defs, place_id, herd.filter(func(x): return x.alive), by)
		if a == null:
			return
		cull_away(world, defs, by, a, home)


## Away from the player: `by` slaughters `a` at once, the meat and hide into the stores at home
## (what they have no room for stays in the pack). Returns what was made.
static func cull_away(world, defs, by, a, home: Rect2i) -> Dictionary:
	var L = _L()
	var got: Dictionary = L.slaughter(world, defs, by, a)
	for item in got:
		Places.put_away_from(world, defs, by, home, by.inventory, String(item), int(got[item]))
	return got


# --- the AI's jobs (Livestock.next_job asks these) ------------------------------------------

## A cull job for `e` among `herd` (their tier's), or {}.
static func cull_job(world, defs, e, herd: Array, place: String) -> Dictionary:
	if e.id == world.pc:
		return {}
	var a = cull_target(world, defs, place, herd, e)
	if a == null:
		return {}
	if e.tier == 1:   # in the bubble the meat and hide go into the pack first: room for them, or not now
		var kg := 0.0
		for d in defs.get_def("animals", String(a.animal)).get("drops", NO_LIST):
			kg += float(defs.get_def("items", String(d.item)).get("weight", 0.0)) * int(d.qty)
		if Inventory.weight(defs, e.inventory) + kg > Inventory.carry_limit(defs, e):
			return {}
	return {"kind": "cull", "pid": _L().process_for(defs, String(a.animal), "slaughter"), "animal": a.id,
			"score": SCORE_STARVING if a.ai.has("starving_since") else SCORE_CULL}


## Whether an item is one this file's work leaves in a villager's pack to be put away at home
## (AI._to_put_away): a hide, leather.
static func goes_home(_defs, item: String) -> bool:
	return item == "hide" or item == "leather"


static func carrying(e) -> bool:
	for st in e.inventory:
		if String(st.item) == "hide" or String(st.item) == "leather":
			return true
	return false


# --- 1.6: the cowhide is three hides ------------------------------------------------------------
## The designer: "Cows give three hides, remove the "Cowhide" item". On load, once (Codec.from_dict,
## before anything is read, behind the save's `hide160` stamp; and an atlas's people on their way
## between lands, Store.atlas_from): every cowhide in a document is three hides, wherever it lies (packs,
## stores, piles, a hold, what is kept in a store or left with a stall keeper, a plan's stock, the
## ledger, and what the record says of them), and its tanning is a hide's (work under way, a written
## plan). Counts are trebled only under a key that holds counts (HIDE_COUNTS); a worth in the news is
## one unit's, so the cowhide's is let go. Cost: one walk of the document, on an older save only.
const HIDES_A_COWHIDE := 3
const HIDE_COUNTS := ["ledger", "delivered", "items", "made", "used", "sold", "bought", "price", "drops", "goods",
	"kept", "consign", "missing", "given", "took", "taken", "lost", "stolen", "got", "paid", "gave", "q"]

static func retire_cowhide(v, under := "") -> void:
	if v is Dictionary:
		if v.get("item") is String and String(v.item) == "cowhide":
			v["item"] = "hide"
			for k in ["qty", "n"]:
				if v.has(k):
					v[k] = v[k] * HIDES_A_COWHIDE
			if v.has("spoil"):
				v["spoil"] = 0.0   # (a hide keeps)
		for k in v.keys():
			var x = v[k]
			if x is Dictionary or x is Array:
				retire_cowhide(x, String(k))
			elif x is String and x.contains("cowhide"):
				v[k] = _as_hide(x)
			if not k is String or not k.contains("cowhide"):
				continue
			x = v[k]
			v.erase(k)
			var to := _as_hide(k)
			if (x is int or x is float) and under in HIDE_COUNTS:
				v[to] = v.get(to, 0) + x * HIDES_A_COWHIDE
			elif not v.has(to) and not (x is int or x is float):
				v[to] = x
	elif v is Array:
		var had := false
		for i in range(v.size() - 1, -1, -1):
			var x = v[i]
			if x is Dictionary or x is Array:
				had = had or (x is Dictionary and x.get("item") is String and String(x.item) == "cowhide")
				retire_cowhide(x, under)
			elif x is String and x.contains("cowhide"):
				if _as_hide(x) in v:
					v.remove_at(i)
				else:
					v[i] = _as_hide(x)
		if had:
			_one_stack(v)


static func _as_hide(s: String) -> String:
	return s.replace("tan_cowhide", "tan_hide").replace("cowhide", "hide")


## A list's plain hides in one stack, as Inventory.add would have put them.
static func _one_stack(list: Array) -> void:
	var first = null
	for i in range(list.size() - 1, -1, -1):
		var s = list[i]
		if not s is Dictionary or String(s.get("item", "")) != "hide" or not s.has("qty") or s.has("q") or s.has("en") or s.has("plan"):
			continue
		if first != null:
			s["qty"] = s.qty + first.qty
			list.erase(first)
		first = s
