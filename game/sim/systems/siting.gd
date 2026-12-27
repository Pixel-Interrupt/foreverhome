extends RefCounted
## 0.93 (cute villages; the designer: "village kind picks its site and layout style; NPC founders
## pick fitting sites"): what each village kind wants of the land about it, shared by the map
## maker (Mapgen: a kind first, then the best site for it), NPC founders (Exodus's site search, a
## wildling band's camp and its day to settle, a founder deciding beside the player's spot) and
## the player's Strike Out card ("Good for a hunting village: deep forest, game").
##
## A kind's `site` (data/config/mapgen.json `kinds`):
##  - `wants` {land: weight}: how much it looks for each land within `within` tiles (a share of
##    the ground, against what is `TYPICAL` of a map, at most x3 counted), a negative weight one it
##    shuns. Lands: grass, meadow, open (grass or meadow), forest (trees and thickets), berries,
##    reeds, water (streams, meres, fords), ford, rock, ore.
##  - `near` {land: tiles}: some of that land within so many tiles (smiths: ore and rock; traders:
##    a bank; weavers: reeds). A need, not a leaning: a spot without it doesn't suit the kind.
##  - `least` {land: share}: at least this share of the ground within `within` (hunters: deep
##    forest; farmers: open country).
##  - `look`: how the village is laid out on a made map (Mapgen `_lay_village`): `yard` (the big
##    bare yard), `paths` (a small green, lanes out to the buildings, fields on open ground),
##    `woods` (a small green and clearings among the trees, linked by lanes) or `bank` (strung
##    along the water with a landing, fields across it where there is room).
##  - `words`, `why`: the hint's ("a hunting village", "deep forest, game").
## No draws anywhere: a spot's score is the land's.

const Lazy := preload("res://sim/core/lazy.gd")

const LANDS := ["grass", "meadow", "open", "forest", "berries", "reeds", "water", "ford", "rock", "ore"]
const BIT := {"grass": 1, "meadow": 2, "open": 4, "forest": 8, "berries": 16, "reeds": 32, "water": 64, "ford": 128, "rock": 256, "ore": 512}
## A land's share of the ground about a typical spot (Mapgen's `TYPICAL`, with the new lands).
const TYPICAL := {"grass": 0.4, "meadow": 0.12, "open": 0.52, "forest": 0.36, "berries": 0.004, "reeds": 0.012, "water": 0.03,
		"ford": 0.002, "rock": 0.02, "ore": 0.003}
const MOST := 3.0          # a land counted at most this many times its typical share
const WITHIN := 20         # tiles about a spot its wants are read over, unless the kind says
const FIT_SHARE := 0.6     # a score this share of the way to a kind's top is a perfect fit (`fit`: 0..1)
const PICKY_BONUS := 0.1   # the hint: a kind whose needs a spot meets counts this much more a need (Siting.picky)
## 0.97 (the designer: "farming first on meadow"): the hint names the other kind instead where it fits
## the spot at least this well: meadow suits herders fully before it suits farmers, so a farming
## village's own ground read as herding. Rougher, rockier grazing still says herding.
const HINT_YIELDS := {"herders": [["farmers", 0.85]]}
const RARE_TIE := 0.01     # the hint: a tie-break toward the rarer kind (over its mapgen weight), far under any real difference in fit
const NEED_SHORT := 0.4    # a spot short of a need (`near`, `least`) fits only this share of what its wants make it
## A founder's bent toward a kind (Bent's themes): what they'd make of a village of their own.
const THEME_KIND := {"farming": "farmers", "mercantile": "traders", "warlike": "guards", "magic": "wisefolk",
		"hearth": "healers", "mining": "smiths", "hunting": "hunters",
		"fishing": "fishers", "herding": "herders", "weaving": "weavers"}   # 1.2 (kind_themes): their own ways
const THEME_WEIGHT := 6.0  # a whole view on one theme counts as this many skill levels toward its kind
const NONE := {}


static func kinds(defs) -> Array:
	return defs.config.get("mapgen", NONE).get("kinds", [])


static func kind(defs, id: String) -> Dictionary:
	for k in kinds(defs):
		if String(k.id) == id:
			return k
	return NONE


static func site(k: Dictionary) -> Dictionary:
	return k.get("site", NONE)


static func look(k: Dictionary) -> String:
	return String(site(k).get("look", "paths"))


static func within(k: Dictionary) -> int:
	return int(site(k).get("within", WITHIN))


## How well a spot suits kind `k` from its shares ({land: 0..1} within `within`): 0.5 and each want's
## weight x its share against the typical (at most MOST times). Needs are `met`'s (the caller's).
static func score(k: Dictionary, shares: Dictionary) -> float:
	var s := 0.5
	var wants: Dictionary = site(k).get("wants", NONE)
	for land in wants:
		s += float(wants[land]) * minf(MOST, float(shares.get(land, 0.0)) / float(TYPICAL.get(land, 0.1)))
	return s


## Whether the shares meet the kind's `least`.
static func least_met(k: Dictionary, shares: Dictionary) -> bool:
	var least: Dictionary = site(k).get("least", NONE)
	for land in least:
		if float(shares.get(land, 0.0)) < float(least[land]):
			return false
	return true


## How picky a kind is (sited first on a made map: needs before leanings).
static func picky(k: Dictionary) -> int:
	return 2 * site(k).get("near", NONE).size() + site(k).get("least", NONE).size()


## The most a kind's wants can score (every wanted land at MOST times its typical share).
static func top(k: Dictionary) -> float:
	var s := 0.5
	var wants: Dictionary = site(k).get("wants", NONE)
	for land in wants:
		s += maxf(0.0, float(wants[land])) * MOST
	return s


## 0..1: a score as a share of a fit as good as a kind finds (FIT_SHARE of its top), so kinds
## that want rare land (reeds, ore) and kinds that want common land weigh alike.
static func fit01(k: Dictionary, sc: float) -> float:
	return clampf((sc - 0.5) / maxf(0.01, FIT_SHARE * (top(k) - 0.5)), 0.0, 1.0)


# --- the live map ------------------------------------------------------------------------------

static var _bits := {}   # map terrain ids (joined) -> PackedInt32Array of BIT masks a terrain index


## Each terrain's lands as a mask (by its id and tags).
static func _bits_of(world, defs) -> PackedInt32Array:
	var ids: Array = world.map.terrain_ids
	var key := ",".join(PackedStringArray(ids))
	if _bits.has(key):
		return _bits[key]
	var out := PackedInt32Array()
	for tid in ids:
		var d: Dictionary = defs.get_def("terrain", String(tid))
		var tags: Array = d.get("tags", [])
		var m := 0
		if tags.has("forest"):
			m |= BIT.forest
		if tags.has("berries"):
			m |= BIT.berries
		if tags.has("reeds"):
			m |= BIT.reeds
		elif tags.has("water"):
			m |= BIT.water
			if tags.has("ford"):
				m |= BIT.ford
		if tags.has("ore"):
			m |= BIT.ore
		elif tags.has("rock"):
			m |= BIT.rock
		if tags.has("meadow"):
			m |= BIT.meadow | BIT.open
		elif m == 0 and bool(d.get("walkable", true)) and not tags.has("rubble"):
			m |= BIT.grass | BIT.open   # (grass, a road, village ground, sown fescue)
		out.append(m)
	_bits[key] = out
	return out


## The lands' shares within `r` tiles of `at` on the live map (every other tile read).
static func live_shares(world, defs, at: Vector2i, r: int) -> Dictionary:
	var bits := _bits_of(world, defs)
	var m = world.map
	var n := {}
	for land in LANDS:
		n[land] = 0
	var all := 0
	var cells: PackedByteArray = m.cells
	for y in range(maxi(0, at.y - r), mini(m.height, at.y + r + 1), 2):
		var row: int = y * m.width
		for x in range(maxi(0, at.x - r), mini(m.width, at.x + r + 1), 2):
			all += 1
			var b: int = bits[cells[row + x]]
			if b == 0:
				continue
			for land in LANDS:
				if b & int(BIT[land]):
					n[land] += 1
	var out := {}
	for land in LANDS:
		out[land] = float(n[land]) / maxi(1, all)
	return out


## Whether some of `land` lies within `d` tiles of `at` on the live map.
static func live_near(world, defs, at: Vector2i, land: String, d: int) -> bool:
	var bits := _bits_of(world, defs)
	var m = world.map
	var bit: int = int(BIT.get(land, 0))
	var cells: PackedByteArray = m.cells
	for y in range(maxi(0, at.y - d), mini(m.height, at.y + d + 1)):
		var row: int = y * m.width
		for x in range(maxi(0, at.x - d), mini(m.width, at.x + d + 1)):
			if bits[cells[row + x]] & bit:
				return true
	return false


## How well the live map at `at` suits kind `kid`: {s: its score, met: its needs met}.
static func live_score(world, defs, kid: String, at: Vector2i, shares := {}) -> Dictionary:
	var k := kind(defs, kid)
	if k.is_empty() or world.map == null or not world.map.in_bounds(at):
		return {"s": 0.0, "met": false}
	if shares.is_empty():
		shares = live_shares(world, defs, at, within(k))
	var met := least_met(k, shares)
	if met:
		var near: Dictionary = site(k).get("near", NONE)
		for land in near:
			if not live_near(world, defs, at, String(land), int(near[land])):
				met = false
				break
	return {"s": score(k, shares), "met": met}


## 0..1: how well `at` suits kind `kid` (a need unmet: NEED_SHORT of it).
static func fit(world, defs, kid: String, at: Vector2i, shares := {}) -> float:
	var got := live_score(world, defs, kid, at, shares)
	var f := fit01(kind(defs, kid), float(got.s))
	return f if bool(got.met) else f * NEED_SHORT


## The kind the live map at `at` suits best (its needs met, the best fit): {kind, fit}, or {}.
static func best_kind(world, defs, at: Vector2i) -> Dictionary:
	if world.map == null or not world.map.in_bounds(at):
		return NONE
	var by_d := {}
	var best := ""
	var best_f := 0.0
	var fits := {}
	for k in kinds(defs):
		if String(site(k).get("words", "")) == "":
			continue
		var d := within(k)
		if not by_d.has(d):
			by_d[d] = live_shares(world, defs, at, d)
		var got := live_score(world, defs, String(k.id), at, by_d[d])
		if not bool(got.met):
			continue
		fits[String(k.id)] = fit01(k, float(got.s))
		var f := fit01(k, float(got.s)) + PICKY_BONUS * picky(k)   # (a spot that meets a picky kind's needs is rarer: named first)
		# 0.97: kinds a spot fits as fully as each other went to the first listed, so a trading village's
		# bank always read as a weaver's reed beds: the rarer kind (its mapgen weight) is named first
		f += RARE_TIE / maxf(1.0, float(k.get("weight", 1)))
		if f > best_f + 0.0001:
			best_f = f
			best = String(k.id)
	for pair in HINT_YIELDS.get(best, []):   # 0.97: open meadow that suits farming says farming
		if float(fits.get(String(pair[0]), -1.0)) >= float(pair[1]):
			best = String(pair[0])
			break
	return {} if best == "" else {"kind": best, "fit": best_f}


## The player's Strike Out hint: "Good for a hunting village: deep forest, game." ("" where nothing fits).
static func hint(world, defs, at: Vector2i) -> String:
	var b := best_kind(world, defs, at)
	if b.is_empty():
		return ""
	var st := site(kind(defs, String(b.kind)))
	return "Good for %s: %s." % [String(st.words), String(st.why)]


## The kind of village `people` would make (their skills, and their bent: Bent's view): a mapgen kind
## id. Their skills weigh each kind by its own (`skills`, as a share), a view on a theme its kind.
static func intended(world, defs, people: Array) -> String:
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var best := "farmers"
	var best_s := -1.0
	var views := []
	for e in people:
		views.append(Bent.view_of(world, defs, e) if e != null else NONE)
	for k in kinds(defs):
		var sk: Dictionary = k.get("skills", NONE)
		var tot := 0.0
		for s in sk:
			tot += float(sk[s])
		var v := 0.0
		for i in people.size():
			var e = people[i]
			if e == null:
				continue
			for s in sk:
				v += minf(10.0, float(e.skills.get(s, 0.0))) * float(sk[s]) / maxf(1.0, tot)
			for th in views[i]:
				if String(THEME_KIND.get(String(th), "")) == String(k.id):
					v += float(views[i][th]) * THEME_WEIGHT
		if v > best_s + 0.0001:
			best_s = v
			best = String(k.id)
	return best
