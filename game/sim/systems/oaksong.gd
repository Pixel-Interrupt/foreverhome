## 0.95: Oaksinging (designer, 2026-12-12; details 2026-12-19): the forest people's art of singing
## wood. A taught-gated skill (`data/skills/oaksinging.json`, like magic and smithing: a day of
## teaching unlocks it, from someone who knows it; lessons, offered teaching and villagers'
## fellowship all teach it by the skill's own rules). Its works are process data
## (`data/processes/sung.json`):
##  - **The basic song** (`sing_stump`, `sings_stump`): anyone who knows it sings a felled tree's
##    stump beside them (a fell_timber mark, the stump the map draws) back into a young tree, the
##    same planting a sapling makes (systems/saplings.gd: it grows, frosts and wants tending as one).
##    Not in winter. Grubbed ground shows no stump and can't be sung.
##  - **Sung works** (`sings_tree`): a living tree sung into a heartwood mace, an ironwood spear, bark
##    armour, the Oaksung longbow (Oaksinging 4, learned like the longbow), and the Oaksung Glaive
##    (Oaksinging 6, learned like a smith's greatsword: a long shaft with a curved blade at its head).
##    Graded like any gear (Quality), each a level of the skill; no iron, so what a village under a
##    "no iron" covenant arms itself with (Covenant forbids smithing; sung work isn't smithing).
##    0.95 (the designer, 2026-12-20: "rather than making oaksung stuff require poles, could we make
##    it turn living mature trees into saplings that then need to be tended?"): no poles. Each is
##    sung beside a standing tree (`tree_ok`: woods, not felled, cut over, or chopped, nothing on
##    it: Take a sapling's `standing` rule), and the song takes it (`take_tree`): the tile is
##    forest floor from then on (Work.work_out, saved on the homestead's `worked`) with a young
##    tree on it, the singer's planting (Saplings: it grows into woods in 120 days, frosts in its
##    first winter, wants tending, withers if neglected). So the woods come back only if someone
##    tends them. Hide stays for the longbow and the Glaive (string, grip). Spring to autumn, as the
##    stump song: a young tree can't be set in frozen ground.
## Every round of a sung process (`sung` {rest}) costs that much rest (x the land's strain, as a
## spell's price is) and strains the land of where it is sung by the rest x the balance's
## `per_drain` (Strain.on_song): a song is a spell's cousin. A song that would take rest to its
## weak stage is refused, for everyone (Magic.affordable's line).
## Villagers: the stump song when their household wants woods (Saplings' want) and a stump lies
## about home (the bubble's planting chore, the hourly tier and the day step: Saplings calls
## `sing_choice`/`sing_away`); sung arms through the arming (Arms.make_process finds the sung
## recipes like any other they know) and bark armour through winter clothes (AI.clothing_process).
## A sung work wants a tree: the bubble walks to the standing tree nearest home first (`tree_spot`),
## the hourly tier works the hour there, and the day step takes that same tree at once. The young
## tree stands about home, so the household tends it as it tends its other plantings (Saplings.owner).
extends RefCounted

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")

const SKILL := "oaksinging"
const STUMP := "sing_stump"
const NONE := {}
const NO_LIST := []
const SANG := "sang_stump"
const FELLING := ["fell_timber", "cut_poles", "chop_firewood"]   # what leaves woods cut over (Saplings.FELLING: Take a sapling's `standing`)
const FLOOR := "forest_floor"   # what a sung tree's tile is under its young tree (grass on data without it)
const TREE_WHY := "Needs a living tree beside you: standing woods, not felled or cut over."
const NO_TILE := Vector2i(-1, -1)


static func knows(e) -> bool:
	return e != null and e.skills.has(SKILL)


## What a round of `d` costs in rest for `e` here (the land's strain raises it, as a spell's).
static func rest_cost(world, defs, e, d: Dictionary) -> float:
	var sung: Dictionary = d.get("sung", NONE)
	if sung.is_empty():
		return 0.0
	return float(sung.get("rest", 0.0)) * Lazy.l("res://sim/systems/strain.gd").cost_mult(world, defs, e)


## 0.99 (oaksong_cost; the designer: "Oak singing should have a small secondary cost, like warmth for
## glowlights and water for singing trees, so I can't just spam oaksinging and rest"; 2026-12-22: "about
## a tenth of the rest price, on a need that fits the song"): a song's `sung.need` (data: water for
## growing, warmth for light, food for heavy work) pays SECOND_SHARE of its rest price as well, raised
## by the land's strain alike, and is refused at that need's weak stage as rest is. Ties and cost: the
## one price path every song takes (Work, the day step, paths, the lanterns), two reads a round.
const SECOND_SHARE := 0.1

## The song's second need and what a round takes of it for `e` now: [need, amount], or [] if none.
static func second_cost(world, defs, e, d: Dictionary) -> Array:
	var need := String(d.get("sung", NONE).get("need", ""))
	if need == "" or not defs.has("needs", need):
		return []
	return [need, rest_cost(world, defs, e, d) * SECOND_SHARE]


const TOO := {"rest": "Too worn to sing: it takes %d rest. Rest first.", "water": "Too thirsty to sing: it takes %d water. Drink first.",
		"food": "Too hungry to sing: it takes %d food. Eat first.", "warmth": "Too cold to sing: it takes %d warmth. Get warm first."}

## Why `e` can't sing a round of `d` now ("" if they can): too worn, or too low on the song's second need.
static func refusal(world, defs, e, d: Dictionary) -> String:
	var cost := rest_cost(world, defs, e, d)
	if cost <= 0.0:
		return ""
	var prices := [["rest", cost]]
	var sc := second_cost(world, defs, e, d)
	if not sc.is_empty():
		prices.append(sc)
	for pr in prices:
		var nd: Dictionary = defs.get_def("needs", String(pr[0]))
		if nd.is_empty():
			continue
		var floor: float = Lazy.l("res://sim/systems/magic.gd").weak_floor(nd)
		if float(e.needs.get(String(pr[0]), 100.0)) - float(pr[1]) <= floor:
			return String(TOO.get(String(pr[0]), "Too low on %s to sing: it takes %%d. Rest first." % String(pr[0]))) % maxi(1, int(round(float(pr[1]))))
	return ""


## After a round (Work._complete): the rest and the second need paid, and the land strained.
static func paid(world, defs, e, d: Dictionary) -> void:
	var cost := rest_cost(world, defs, e, d)
	if cost <= 0.0:
		return
	var prices := [["rest", cost]]
	var sc := second_cost(world, defs, e, d)
	if not sc.is_empty():
		prices.append(sc)
	for pr in prices:
		var need := String(pr[0])
		var nd: Dictionary = defs.get_def("needs", need)
		if nd.is_empty():
			continue
		var before: float = float(e.needs.get(need, 100.0))
		var level := clampf(before - float(pr[1]), 0.0, 100.0)
		e.needs[need] = level
		var was := Needs.stage(nd, before)
		var now := Needs.stage(nd, level)
		if now.get("id", "") != was.get("id", ""):
			Needs._record_stage(world, e, need, was, now, nd)
	Lazy.l("res://sim/systems/strain.gd").on_song(world, defs, e, float(d.get("sung", NONE).get("rest", 0.0)))
	Lazy.l("res://sim/systems/imprint.gd").on_song(world, defs, e, float(d.get("sung", NONE).get("rest", 0.0)))   # 1.6 (land_shows_kind): the woods hear it


## 1.5 (scarred_land_costs, systems/spoil.gd): whether a song sung where `e` stands fails for the dug-out
## ground about it (up to Spoil.SCAR_FAILS of them): then its price is paid and it is told (`song_failed`).
## A draw only where there is such ground near.
static func falters(world, defs, e, d: Dictionary, pid: String) -> bool:
	var f: float = Lazy.l("res://sim/systems/spoil.gd").fails(world, e.pos)
	if f <= 0.0 or world.rng.randf() >= f:
		return false
	paid(world, defs, e, d)
	world.record("song_failed", [e.id], {"process": pid}, e.id == world.pc)
	return true


## The tile of the stump beside `e` Work.check found: refused if something stands on it. (0.97: the
## stump of a tree in the woods only: `requires.terrain`; a berry thicket's cut canes aren't one.)
static func stump_refusal(world, source) -> String:
	if source == null:
		return "Needs a felled tree's stump beside you."
	if world.structure_at(source) != null:
		return "Something stands on the stump."
	return ""


## The stump at `p` sung into a young tree: the felling's mark gone (the stump the map draws),
## a planting standing there, planted by `e`. Event `sang_stump`.
static func sing(world, defs, e, p: Vector2i) -> Dictionary:
	var c: Dictionary = Lazy.l("res://sim/systems/saplings.gd").cfg(defs)
	var type := String(c.get("kinds", NONE).get("woods", NONE).get("type", "young_tree"))
	if not defs.has("structures", type) or world.structure_at(p) != null or world.map.terrain_at(p) != woods_terrain(defs):   # (0.97: only woods' stumps)
		return NONE
	for pid in ["fell_timber", "chop_firewood", "cut_poles"]:
		if world.depleted.has(pid):
			world.depleted[pid].erase(p)
	# 0.97 (the designer: "it looks like there are saplings on top of some other tiles"): with the
	# stump gone the map drew the whole grown wood again under the young tree. Forest floor under it,
	# as a sung work leaves (take_tree), till it grows back into woods.
	Lazy.l("res://sim/systems/work.gd").work_out(world, defs, p, FLOOR if defs.has("terrain", FLOOR) else "grass")
	var s: Dictionary = world.add_structure(defs, type, p)
	s["planted"] = world.time
	s["by"] = e.id
	s["tended"] = world.time
	world.record(SANG, [e.id], {"x": p.x, "y": p.y, "structure": int(s.id)})
	return s


## 1.1 (sapling_forest_repair; the designer, 2026-12-23: "saplings over full grown trees", "repair them
## in 1.1"): stumps sung before 0.97 left the woods' terrain under the young tree, so the map drew grown
## forest beneath it. On load, once a land (Codec.from_dict, stamp `sapling110` in the save: a land
## frozen by an older build is repaired when it is next loaded), every planting (Saplings.is_planting:
## `grows` in its def) standing on the woods' terrain gets forest floor under it, as `sing` leaves now
## (Work.work_out, so the homestead's `ai.worked` keeps it and the view repaints it). When the tree is
## grown, Saplings turns the tile back to woods as for any planting. Returns how many.
## Ties and cost: Saplings' plantings, Work.work_out and the worked list, the codec's load passes; one
## pass over the structures on the first load of an older save, nothing after.
static func floor_under_saplings(world, defs) -> int:
	var Saplings = Lazy.l("res://sim/systems/saplings.gd")
	var woods := woods_terrain(defs)
	var to := FLOOR if defs.has("terrain", FLOOR) else "grass"
	var n := 0
	for s in world.structures:
		if not defs.has("structures", String(s.type)) or not Saplings.is_planting(defs, String(s.type)):
			continue
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if world.map.in_bounds(p) and world.map.terrain_at(p) == woods:
			Lazy.l("res://sim/systems/work.gd").work_out(world, defs, p, to)
			n += 1
	return n


# --- a living tree (the sung works) --------------------------------------------------------------

## The ground a living tree stands on: what the woods' planting grows into (the young tree's
## `grows.into`: forest), from the data.
static func woods_terrain(defs) -> String:
	var type := String(Lazy.l("res://sim/systems/saplings.gd").cfg(defs).get("kinds", NONE).get("woods", NONE).get("type", ""))
	if type == "" or not defs.has("structures", type):
		return "forest"
	return String(defs.get_def("structures", type).grows.get("into", "forest"))


## Whether a living tree stands at `p` for a song to take: woods (not a berry thicket), not felled,
## cut over, or chopped, and nothing standing on it.
static func tree_ok(world, defs, p: Vector2i) -> bool:
	if not world.map.in_bounds(p) or world.map.terrain_at(p) != woods_terrain(defs):
		return false
	if world.structure_at(p) != null or world.built_over(p):
		return false
	var W = Lazy.l("res://sim/systems/work.gd")
	for pid in FELLING:
		if W.depleted(world, p, pid):
			return false
	return true


## The living tree beside `pos` (Work.check's source for a sung work): the tiles round first, then
## the one underfoot; null if none.
static func tree_beside(world, defs, pos):
	if pos == null:
		return null
	var around: Array = Lazy.l("res://sim/systems/work.gd").AROUND
	for i in around.size():
		var p: Vector2i = pos + around[(i + 1) % around.size()]
		if tree_ok(world, defs, p):
			return p
	return null


## After a sung work's round (Work._complete; the day step's clothes): the tree at `p` taken, its
## tile forest floor with a young tree on it, planted by `e` (the stump song's planting: it grows,
## frosts, and wants tending as a sapling put in by hand). The young tree, or {}.
static func take_tree(world, defs, e, p: Vector2i) -> Dictionary:
	var type := String(Lazy.l("res://sim/systems/saplings.gd").cfg(defs).get("kinds", NONE).get("woods", NONE).get("type", "young_tree"))
	if not defs.has("structures", type) or world.structure_at(p) != null:
		return NONE
	Lazy.l("res://sim/systems/work.gd").work_out(world, defs, p, FLOOR if defs.has("terrain", FLOOR) else "grass")
	var s: Dictionary = world.add_structure(defs, type, p)
	s["planted"] = world.time
	s["by"] = e.id
	s["tended"] = world.time
	# 0.96 (the designer: a sung sapling "joins the singer's household's tending only if it lies within
	# their usual reach; a far one grows wild (slower, may die)"): reckoned to the singer's own home
	# (Saplings.owner, within its REACH) it is that household's planting, as before; anywhere else it is
	# wild (WILD_SUNG): nobody's, never tended, growing a half again as slowly (Saplings.grown_days),
	# and the frost of its first winter and the browsers may still take it
	var Saplings = Lazy.l("res://sim/systems/saplings.gd")
	var home: String = Lazy.l("res://sim/systems/places.gd").home_id(world, e)
	if home == "" or Saplings.owner(world, s) != home:
		s["wild"] = Saplings.WILD_SUNG
		s.erase("tended")
	return s


## Where a villager reckons from for a tree: the middle of their home's area, else where they are.
static func home_from(world, e) -> Vector2i:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: String = Places.home_id(world, e)
	if home != "":
		var a: Rect2i = Places.area(world, home)
		if a.size != Vector2i.ZERO:
			return a.position + a.size / 2
	return e.pos if e.pos != null else NO_TILE


## A tile to stand on beside a living tree, nearest `from` (the AI's gathering spot lists, held as
## the woods first were, checked against the ground now), or (-1, -1). Everyone's rule: the bubble
## walks there, the hourly tier works there, the day step takes the tree beside it.
static func tree_spot(world, defs, from: Vector2i) -> Vector2i:
	if from.x < 0:
		return NO_TILE
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var tag := "forest"
	for radius in [AI.NEAR, AI.FAR_NEAR]:
		var key := "%s|%s|%d,%d|%d" % [world.map_id, tag, from.x / 8, from.y / 8, radius]
		if not AI._candidates.has(key):
			AI._candidates[key] = AI._list_tag_spots(world, Vector2i(from.x / 8 * 8 + 4, from.y / 8 * 8 + 4), tag, radius)
		for cand in AI._candidates[key]:
			var p: Vector2i = cand[0]
			if world.structure_at(p) != null or not world.map.walkable(p):
				continue
			for q in cand[1]:
				if tree_ok(world, defs, q):
					return p
	return NO_TILE


## Whether `e` could sing work `pid` now as far as the tree goes: not a tree song, or in its season
## with a living tree about home (`tree_spot`). For the wants that pick it (AI.clothing_process).
static func tree_to_hand(world, defs, e, pid: String) -> bool:
	var d: Dictionary = defs.get_def("processes", pid)
	if not d.get("sings_tree", false):
		return true
	var seasons: Array = d.get("requires", NONE).get("season", NO_LIST)
	if not seasons.is_empty() and not Clock.season(world.time, defs.config.calendar) in seasons:
		return false
	return tree_spot(world, defs, home_from(world, e)).x >= 0


# --- villagers ---------------------------------------------------------------------------------

## A stump about `place`'s home (within Saplings.REACH of its area) that can be sung now, nearest
## `from` first; (-1, -1) if none. Not in winter.
static func stump_about(world, defs, place: String, from: Vector2i) -> Vector2i:
	var none := Vector2i(-1, -1)
	if Clock.season(world.time, defs.config.calendar) == "winter":
		return none
	var Places = Lazy.l("res://sim/systems/places.gd")
	var area: Rect2i = Places.area(world, place)
	if area.size == Vector2i.ZERO:
		return none
	var inner: Rect2i = area.grow(Lazy.l("res://sim/systems/saplings.gd").REACH)
	var best := none
	var bd := 1 << 30
	var marks: Dictionary = world.depleted.get("fell_timber", NONE)
	for p in marks:
		if int(marks[p]) <= world.time or not inner.has_point(p):
			continue
		if world.map.terrain_at(p) != woods_terrain(defs) or world.structure_at(p) != null or world.built_over(p):   # (0.97: woods, not a felled berry thicket)
			continue
		var dd: int = absi(p.x - from.x) + absi(p.y - from.y)
		if dd < bd or (dd == bd and (p.y < best.y or (p.y == best.y and p.x < best.x))):
			bd = dd
			best = p
	return best


## Whether `e` (a villager who knows it) would sing a stump for their household now: it wants
## woods (Saplings' want) and a stump lies about home. The stump's tile, else (-1, -1).
static func sing_choice(world, defs, e) -> Vector2i:
	var none := Vector2i(-1, -1)
	if not knows(e) or e.id == world.pc:
		return none
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: String = Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return none
	var from: Vector2i
	if e.pos != null:
		from = e.pos
	else:
		var a: Rect2i = Places.area(world, home)
		from = a.position + a.size / 2
	var Saplings = Lazy.l("res://sim/systems/saplings.gd")
	if not Saplings.cfg(defs).get("kinds", NONE).has("woods"):
		return none
	var counts: Dictionary = Saplings.count_about(world, defs, home)
	var short: int = Saplings.target(world, defs, home, "woods") - int(counts.standing) - int(counts.young_woods)
	if short <= 0:
		return none
	var d: Dictionary = defs.get_def("processes", STUMP)
	if d.is_empty() or refusal(world, defs, e, d) != "":
		return none
	return stump_about(world, defs, home, from)


## Away (the hourly tier, the day step, tier 3): a stump about home sung at once, its price paid.
## The hours it took (0 if none).
static func sing_away(world, defs, e) -> float:
	var p := sing_choice(world, defs, e)
	if p.x < 0:
		return 0.0
	var d: Dictionary = defs.get_def("processes", STUMP)
	if refusal(world, defs, e, d) != "":
		return 0.0
	if sing(world, defs, e, p).is_empty():
		return 0.0
	paid(world, defs, e, d)
	var W = Lazy.l("res://sim/systems/work.gd")
	W.grow_skill(defs, e, SKILL, float(d.labour_minutes) / 60.0)
	return float(d.labour_minutes) / 60.0


# --- arming (Arms.want) --------------------------------------------------------------------------

const SUNG_ARMS := ["oaksung_glaive", "ironwood_spear", "heartwood_mace"]
const SUNG_ARMOUR := "bark_armour"


## For an oaksinger, the sung weapon they'd make to arm with: the one worth most to their grip they
## can make now (Arms.can_make: the skill's level, the recipe known, the hide to hand or to have,
## its season), and only when worth `over` more than what's in hand. {item, pid, lesser} or {}.
static func arm_want(defs, e, avail: Array, season: String, over: float, lesser: bool) -> Dictionary:
	if not knows(e):
		return NONE
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	var g: Dictionary = Arms.grip_of(defs, e)
	var block := int(Arms.shield(defs, e).get("block", 0))
	var best := NONE
	var bv := over
	for item in SUNG_ARMS:
		if not defs.has("items", item):
			continue
		var pid: String = Arms.can_make(defs, e, item, avail, season)
		if pid == "":
			continue
		var w: Dictionary = defs.get_def("items", item).weapon
		var v: float = Arms.value(w, 0, g, 0 if int(w.get("hands", 1)) == 2 else block)
		if v > bv:
			bv = v
			best = {"item": item, "pid": pid, "lesser": lesser}
	return best


## Bark armour for an oaksinger with nothing on the body that turns a blow: {item, pid, lesser} or {}.
static func armour_want(defs, e, avail: Array, season: String) -> Dictionary:
	if not knows(e) or not defs.has("items", SUNG_ARMOUR):
		return NONE
	var worn: Dictionary = Needs.worn(defs, e)
	if worn.has("body") and int(defs.get_def("items", String(worn.body)).get("armour", 0)) > 0:
		return NONE
	var pid: String = Lazy.l("res://sim/systems/arms.gd").can_make(defs, e, SUNG_ARMOUR, avail, season)
	return {"item": SUNG_ARMOUR, "pid": pid, "lesser": true} if pid != "" else NONE


# --- a teacher on every map (0.95, designer 2026-12-19) ----------------------------------------

const TEACH_LEVEL := 4.0   # a teacher's level (Mapgen's CORE_LEVEL)
const FOREST_KINDS := ["hunters", "wisefolk", "hermitage"]   # the map places' kinds (mapgen) whose folk it fits first


## On a map where nobody living knows Oaksinging, one fitting grown villager is taught it to a
## teaching level: one of a hunters' or wise folk's village, or the hermit, first; else anyone
## settled in a village. Highest Willpower, then the most foraging, then the lowest id. The one
## taught (their id), or -1 when someone knows it already or there's nobody. Once a world: from
## World.found and from Codec.from_dict behind the save's `oak095` stamp (every save writes it).
static func populate(world, defs) -> int:
	if not defs.has("skills", SKILL):
		return -1
	var Places = Lazy.l("res://sim/systems/places.gd")
	var Children = Lazy.l("res://sim/systems/children.gd")
	var come := float(defs.config.chronicle.get("come_of_age_years", 18))
	var kinds := {}
	for pl in world.map.places:
		kinds[String(pl.id)] = String(pl.get("kind", ""))
	var best = null
	var bkey := []
	for e in world.living_people():
		if knows(e):
			return -1
		if e.id == world.pc or e.ai.has("trader") or e.ai.has("undead") or Children.years(world, defs, e) < come:
			continue
		var home: String = Places.home_id(world, e)
		if home == "" or Places.is_group_home(home) or not kinds.has(home):
			continue
		var key := [0 if kinds[home] in FOREST_KINDS else 1, -int(e.attributes.get("willpower", 10)), -float(e.skills.get("foraging", 0.0)), int(e.id)]
		if best == null or key < bkey:
			best = e
			bkey = key
	if best == null:
		return -1
	best.skills[SKILL] = TEACH_LEVEL
	world.record("learned", [best.id], {"skill": SKILL, "how": "map"})
	return int(best.id)


# --- 0.98 (oak_lantern): the lantern-staff and the waking song ------------------------------------
# The designer's choice (option B): an oaksinger sings a glow-lantern's staff from a living tree, and
# the tree stands (`sing_lantern_staff`: `sings_tree` with `tree_stands`, so Work's round never takes
# it); the staff is set in the ground as a sung glow-lantern (structure `sung_lantern`, a glow-lantern
# in every way). Any glow-lantern (a burns.magic lamp: the caster's or the sung one) is woken by song
# (`wake_lantern`, `wakes_lantern` {hours}) instead of Glimmer: about three days' light, paid for from
# the singer's rest as every song is (`sung`, Work's refusal and `paid`: the land strained likewise),
# in any season. Villagers (parity): an oaksinger of a household wakes its glow-lanterns at dusk when
# one would go dark before dawn, as the household keeps its torches (`lantern_to_wake`: the bubble's
# lamp chore, `AI`'s "wake_lantern"; the hourly tier and tier 3 at once, `wake_away`).
# Ties and cost: Work's check and round (the sung price, the skill grown, the Cast tab's rows), the
# glow-lantern's own fuel (Fire.lit, Burning's `lantern_charged` event), Places' lamp hours (to_dawn,
# in_area), the lamp chore's place in the AI and tiers. No new state. Cost: an `e.skills.has` per
# think for everyone; for an oaksinger at lamp time, the home's structures listed once per change.

const WAKE := "wake_lantern"
const NOT_BESIDE := "Stand beside a glow-lantern."


## Whether `s` is a glow-lantern (a lamp that burns on magic, never fed).
static func is_glow(defs, s) -> bool:
	if s == null:
		return false
	var d: Dictionary = defs.get_def("structures", String(s.type))
	return bool(d.get("lamp", false)) and bool(d.get("burns", NONE).get("magic", false))


## The glow-lantern touching `pos` with the least light left, or null.
static func lantern_beside(world, defs, pos):
	if pos == null:
		return null
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var best = null
	for off in Lazy.l("res://sim/systems/work.gd").AROUND:
		var s = world.structure_at(pos + off)
		if is_glow(defs, s) and Fire.touches(defs, s, pos) and (best == null or float(s.get("fuel", 0.0)) < float(best.get("fuel", 0.0))):
			best = s
	return best


## Hours a glow-lantern `s` has left.
static func hours_left(defs, s) -> float:
	return float(s.get("fuel", 0.0)) / maxf(0.0001, float(defs.get_def("structures", String(s.type)).burns.fuel_per_hour))


## Why `e` can't wake a glow-lantern with `d` now ("" if they can): none beside them, or the one
## beside them still has more than half a waking's light left.
static func wake_refusal(world, defs, e, d: Dictionary) -> String:
	var s = lantern_beside(world, defs, e.pos)
	if s == null:
		return NOT_BESIDE
	var hours := float(d.get("wakes_lantern", NONE).get("hours", 0.0))
	var left := hours_left(defs, s)
	if left > hours * 0.5:
		return "It has about %d nights of light left." % maxi(1, int(Lazy.l("res://sim/systems/fire.gd").nights_left(world, defs, s)))
	return ""


## The glow-lantern beside `e` woken (Work's round; the tiers' wake_away): `d.wakes_lantern.hours`
## more light. Event `lantern_charged {structure, song, hours}`. The lantern, or null.
static func wake(world, defs, e, d: Dictionary, s = null):
	if s == null:
		s = lantern_beside(world, defs, e.pos)
	if s == null:
		return null
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var was_lit: bool = Fire.lit(s)
	var per := float(defs.get_def("structures", String(s.type)).burns.fuel_per_hour)
	s["fuel"] = float(s.get("fuel", 0.0)) + float(d.get("wakes_lantern", NONE).get("hours", 0.0)) * per
	world.record("lantern_charged", [e.id], {"structure": int(s.id), "song": 1, "hours": int(round(hours_left(defs, s)))})
	if not was_lit:
		world.index_structures(defs)
	return s


## For a villager who knows the waking song: a glow-lantern of their home (`home`, its area) that
## would go dark before dawn, at lamp time (Places.to_dawn: from two hours before sunset), that they
## can afford to wake; the darkest first. null if none (never the player: theirs to do).
static func lantern_to_wake(world, defs, e, home: Rect2i):
	if not knows(e) or e.id == world.pc or home.size == Vector2i.ZERO:
		return null
	var d: Dictionary = defs.get_def("processes", WAKE)
	if d.is_empty() or float(e.skills.get(SKILL, 0.0)) < float(d.get("requires", NONE).get("skill_level", 0)) or not Lazy.l("res://sim/systems/work.gd").knows_skill(defs, e, SKILL):
		return null
	var Places = Lazy.l("res://sim/systems/places.gd")
	var dawn: Array = Places.to_dawn(world, defs)
	if not bool(dawn[1]):
		return null
	var best = null
	for s in Places.in_area(world, home):
		if is_glow(defs, s) and hours_left(defs, s) < float(dawn[0]) and (best == null or float(s.get("fuel", 0.0)) < float(best.get("fuel", 0.0))):
			best = s
	if best == null or refusal(world, defs, e, d) != "":
		return null
	return best


## Away (the hourly tier, tier 3): the lantern to wake woken at once, beside it, its price paid and the
## skill grown. The hours it took (0 if none).
static func wake_away(world, defs, e, home: Rect2i) -> float:
	var s = lantern_to_wake(world, defs, e, home)
	if s == null:
		return 0.0
	var d: Dictionary = defs.get_def("processes", WAKE)
	e.pos = Lazy.l("res://sim/systems/places.gd").beside(world, defs, s, e.pos if e.pos != null else Vector2i(int(s.pos[0]), int(s.pos[1])))
	if not falters(world, defs, e, d, WAKE):   # (1.5: scarred ground)
		wake(world, defs, e, d, s)
		paid(world, defs, e, d)
	Lazy.l("res://sim/systems/work.gd").grow_skill(defs, e, SKILL, float(d.labour_minutes) / 60.0)
	return float(d.labour_minutes) / 60.0


# --- 1.1 (thornwall): standing trees sung into a barrier, and gates in it ----------------------------
# The designer, 2026-12-21 (the hunting major): "Oaksingers sing standing mature trees into a barrier
# that works as a palisade, and sing gates in it; only on existing mature trees, never empty tiles;
# sung as you walk (like a sung path) or a tile at a time".
#  - **A tile at a time** (`sing_thornwall`, `sings_wall` "thornwall" in data/processes/sung.json): the
#    standing tree underfoot (`tree_ok`: woods, not felled, cut over, or chopped, nothing on it) sung
#    into a `thornwall` structure (data/structures/thorn.json): a wall in every way a palisade is
#    (`cover`, `climb_rounds`, World.index_structures' walled tiles, Doors.wall_refusal, the clash's
#    `defence` and `deter` at a third of a palisade's three tiles), 1 x 1. The tile is forest floor
#    under it (Work.work_out, as a sung work leaves), so nothing fells the tree from beside it. The
#    singer is left standing on the wall and steps off it as anyone on a wall does (Pathing.find).
#    Work's check (`wall_source`) refuses anything that isn't a standing tree: open ground, a stump, a
#    young tree, a thicket, a built tile. Its price is a song's (`sung`: rest and water, the land strained).
#  - **A gate** (`sing_thorn_gate`, "thorn_gate"): the tree underfoot, or a thornwall touching the
#    singer (that wall turned into the gate): opens like a wooden gate (`gate` in the data).
#  - **As you walk** (`sing_walk {wall}`, the walk's `thorn` / `thorn_left`, as a path's `lay` /
#    `lay_left`): every standing tree stepped onto is sung into a thornwall before the next step, the
#    walk waiting on the song (Movement.tick: `walk_arrive`, `walk_pay`; the round itself is Work's,
#    `Work._complete`, so the price, the skill, and the household's credit are the one path). Too worn,
#    out of season, or the song unknown: it stops with a reason (event `singing_stopped`), as paving does.
#  - **Villagers** (parity): an oaksinger of a village (never the player's home: theirs to wall) closes a
#    gap in its wall where standing trees stand in the wall's line, up to GAP_MOST of them between a
#    stretch's end and another wall or gate or ground nobody walks (`thorn_gap`): the planting chore's
#    option in the bubble (Saplings.chore / act: walk to the tree and sing it), at once in the hourly
#    tier and the day step (`thorn_away`). That is the use the designer named; villagers don't raise new
#    walls of thorn (their walls are Layout's palisades across the roads), keeping it cheap.
# Ties and cost: Work's check and round, the sung price (Strain), Saplings' chore, walls and gates as
# World indexes them, Cover's stretches (a 1 x 1 stretch reads its line from its neighbours). Nothing a
# tick: a few tile reads a step while singing as you walk, and for an oaksinger a scan of the home's
# walls when the planting chore is weighed. Saved state: structures, the walk's two whole numbers, and
# `ai.thorn_walk` (a word).

const WALL := "sing_thornwall"
const GATE := "sing_thorn_gate"
const WALL_TYPE := "thornwall"
const GATE_TYPE := "thorn_gate"
const WALKING := "thorn_walk"
const GAP_MOST := 3
const WALL_WHY := "Stand under a standing tree or in a bush: a thornwall is sung only from one that grows there already."
const GATE_WHY := "Stand under a standing tree or in a bush, or beside a thornwall."
const BUSH := "berry_thicket"   # 1.3 (thornwall_bushes): the bushes a thornwall is sung from as well as trees
const LINE := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


static func is_thornwall(s) -> bool:
	return s != null and String(s.type) == WALL_TYPE


## 1.3 (thornwall_bushes; the designer: "Thornwall needs to work on bushes and trees, not just trees"):
## what a thornwall is sung from: a standing tree (`tree_ok`), or a bush (a berry thicket with nothing
## built on it and not cut back). The other songs still want a tree.
static func wall_ok(world, defs, p: Vector2i) -> bool:
	if tree_ok(world, defs, p):
		return true
	if not world.map.in_bounds(p) or world.map.terrain_at(p) != BUSH or not defs.has("terrain", BUSH):
		return false
	if world.structure_at(p) != null or world.built_over(p):
		return false
	var W = Lazy.l("res://sim/systems/work.gd")
	for pid in FELLING:
		if W.depleted(world, p, pid):
			return false
	return true


## Work.check for a `sings_wall` process: {why, source}: the standing tree underfoot, or, for a gate,
## a thornwall touching `e` (the four sides first).
static func wall_source(world, defs, e, d: Dictionary) -> Dictionary:
	if e.pos == null:
		return {"why": WALL_WHY, "source": null}
	if wall_ok(world, defs, e.pos):   # (1.3: a bush too)
		return {"why": "", "source": e.pos}
	if bool(defs.get_def("structures", String(d.get("sings_wall", ""))).get("gate", false)):
		for off in LINE + [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			if is_thornwall(world.structure_at(e.pos + off)):
				return {"why": "", "source": e.pos + off}
		return {"why": GATE_WHY, "source": null}
	return {"why": WALL_WHY, "source": null}


## The tree (or, for a gate, the thornwall) at `p` sung into `to`: forest floor under it, a structure
## of `to` there, `by` the singer. Event `sang_wall {structure, x, y, gate}`. The structure, or {}.
static func raise_wall(world, defs, e, p: Vector2i, to: String) -> Dictionary:
	if not defs.has("structures", to):
		return NONE
	var old = world.structure_at(p)
	if old != null:
		if not (is_thornwall(old) and bool(defs.get_def("structures", to).get("gate", false))):
			return NONE
		world.structures.erase(old)
	elif not wall_ok(world, defs, p):
		return NONE
	else:
		var bush: bool = world.map.terrain_at(p) == BUSH   # 1.3: a bush sung into thorn leaves grass under it, not forest floor
		for pid in FELLING:
			if world.depleted.has(pid):
				world.depleted[pid].erase(p)
		Lazy.l("res://sim/systems/work.gd").work_out(world, defs, p, "grass" if bush or not defs.has("terrain", FLOOR) else FLOOR)
	var s: Dictionary = world.add_structure(defs, to, p)
	s["by"] = int(e.id)
	var data := {"structure": int(s.id), "x": p.x, "y": p.y}
	if bool(defs.get_def("structures", to).get("gate", false)):
		data["gate"] = 1
	world.record("sang_wall", [e.id], data)
	return s


## Whether `e` could sing the thornwall song now, as far as knowing it and the season go ("" if so).
static func walk_refusal(world, defs, e) -> String:
	var d: Dictionary = defs.get_def("processes", WALL)
	if d.is_empty():
		return "Nobody can sing a thornwall."
	var W = Lazy.l("res://sim/systems/work.gd")
	if not W.knows_skill(defs, e, SKILL) or not e.skills.has(SKILL):
		return "Needs to be taught Oaksinging first."
	var req: Dictionary = d.get("requires", NONE)
	if float(e.skills.get(SKILL, 0.0)) < float(req.get("skill_level", 0)):
		return "Needs Oaksinging %d." % int(req.skill_level)
	var seasons: Array = req.get("season", NO_LIST)
	if not seasons.is_empty() and not Clock.season(world.time, defs.config.calendar) in seasons:
		return "Only in %s." % W.list_words(seasons)
	return refusal(world, defs, e, d)


## `sing_walk {wall}`: a thornwall sung on every standing tree stepped onto ("" stops; laying or
## planning a path as you walk stops too, one or the other).
static func sing_walk(world, defs, e, kind: String) -> String:
	if kind == "":
		e.ai.erase(WALKING)
		_drop_owed(e)
		return ""
	if kind != WALL_TYPE:
		return "That can't be sung as you walk."
	var why := walk_refusal(world, defs, e)
	if why != "":
		return why
	e.ai[WALKING] = kind
	e.ai.erase("pave")
	e.ai.erase("plan_pave")
	return ""


static func _drop_owed(e) -> void:
	var a = e.action
	if a != null and String(a.get("type", "")) == "walk":
		a.erase("thorn")
		a.erase("thorn_left")


## From Movement.tick, a walker singing as they go has stepped onto `e.pos`: on a standing tree the
## song is owed before the next step (`thorn`, `thorn_left`); anything else is walked on. Can't sing it
## now (too worn, out of season): singing as you walk stops (event `singing_stopped`).
static func walk_arrive(world, defs, e, a: Dictionary) -> void:
	if not wall_ok(world, defs, e.pos):   # (1.3: a bush too)
		return
	var why := walk_refusal(world, defs, e)
	if why != "":
		e.ai.erase(WALKING)
		world.record("singing_stopped", [e.id], {"why": why})
		return
	a["thorn"] = [e.pos.x, e.pos.y]
	a["thorn_left"] = Lazy.l("res://sim/systems/work.gd").labour_seconds(defs, e, WALL, world)


## The song owed on the tile stepped onto, paid from the walk's progress. True once it is paid (the
## tree sung) and the walk may go on.
static func walk_pay(world, defs, e, a: Dictionary) -> bool:
	var paid: int = mini(maxi(0, int(a.progress)), int(a.thorn_left))
	a.thorn_left = int(a.thorn_left) - paid
	a.progress = int(a.progress) - paid
	if int(a.thorn_left) > 0:
		return false
	var p := Vector2i(int(a.thorn[0]), int(a.thorn[1]))
	a.erase("thorn")
	a.erase("thorn_left")
	if not e.ai.has(WALKING) or e.pos != p:
		return true
	var W = Lazy.l("res://sim/systems/work.gd")
	var c: Dictionary = W.check(world, defs, e, WALL)
	if String(c.why) == "" and c.source == p:
		W._complete(world, defs, e, WALL, p)
	elif String(c.why) != "":
		e.ai.erase(WALKING)
		world.record("singing_stopped", [e.id], {"why": String(c.why)})
	return true


## Seconds of song still owed on a walk's tile (Movement.seconds_left).
static func owed(a: Dictionary) -> int:
	return int(a.get("thorn_left", 0))


# --- villagers: a gap in the home's wall closed with thorn ---------------------------------------

## A wall or a gate at `p` (standing), or ground nobody walks: what closes a gap.
static func _closes(world, defs, p: Vector2i) -> bool:
	if not world.map.in_bounds(p):
		return false
	if world.map.walled(p) or world.gate_at(p) != null or not world.map.walkable(p):
		return true
	var s = world.structure_at(p)
	return s != null and defs.get_def("structures", String(s.type)).has("cover")


## A standing tree in the line of one of `home`'s walls, in a run of 1..GAP_MOST standing trees from a
## stretch's end to another wall, a gate, or ground nobody walks: the nearest such run's first tree to
## the stretch, the stretches in the area's own order; (-1, -1) if none.
static func thorn_gap(world, defs, home: String) -> Vector2i:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var area: Rect2i = Places.area(world, home)
	if area.size == Vector2i.ZERO:
		return NO_TILE
	for s in Places.in_area(world, area):
		var d: Dictionary = defs.get_def("structures", String(s.type))
		if not d.has("cover"):
			continue
		var fp: Array = d.footprint
		var x0 := int(s.pos[0])
		var y0 := int(s.pos[1])
		var ends := []   # [the last tile, the way on]
		if int(fp[0]) > int(fp[1]):
			ends = [[Vector2i(x0 + int(fp[0]) - 1, y0), Vector2i(1, 0)], [Vector2i(x0, y0), Vector2i(-1, 0)]]
		elif int(fp[1]) > int(fp[0]):
			ends = [[Vector2i(x0, y0 + int(fp[1]) - 1), Vector2i(0, 1)], [Vector2i(x0, y0), Vector2i(0, -1)]]
		else:   # a tile of thornwall: its line from the wall beside it
			var at := Vector2i(x0, y0)
			for off in LINE:
				if _closes(world, defs, at - off) and world.map.walkable(at - off):
					ends.append([at, off])
		for en in ends:
			var run := []
			var closed := false
			for k in range(1, GAP_MOST + 2):
				var p: Vector2i = en[0] + en[1] * k
				if _closes(world, defs, p):
					closed = true
					break
				if not wall_ok(world, defs, p):   # (1.3: a bush too)
					break
				run.append(p)
			if closed and not run.is_empty() and run.size() <= GAP_MOST:
				return run[0]
	return NO_TILE


## Whether `e` (a villager) would close a gap in their home's wall with thorn now: knows the song and
## can pay it, in season, a village home that isn't the player's. The tree's tile, else (-1, -1).
static func thorn_choice(world, defs, e) -> Vector2i:
	if not knows(e) or e.id == world.pc or e.in_break:
		return NO_TILE
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: String = Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return NO_TILE
	var pc = world.entities.get(int(world.pc))
	if pc != null and Places.home_id(world, pc) == home:
		return NO_TILE
	if walk_refusal(world, defs, e) != "":
		return NO_TILE
	return thorn_gap(world, defs, home)


## Away (the hourly tier, the day step, tier 3): the gap's tree sung at once, its price paid, the skill
## grown, the work credited. The hours it took (0 if none).
static func thorn_away(world, defs, e) -> float:
	var p := thorn_choice(world, defs, e)
	if p.x < 0:
		return 0.0
	var d: Dictionary = defs.get_def("processes", WALL)
	if raise_wall(world, defs, e, p, WALL_TYPE).is_empty():
		return 0.0
	paid(world, defs, e, d)
	var W = Lazy.l("res://sim/systems/work.gd")
	var hours := float(d.labour_minutes) / 60.0
	W.grow_skill(defs, e, SKILL, hours)
	W.Share.credit(world, defs, e, hours)
	return hours
