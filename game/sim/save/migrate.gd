extends RefCounted
## Brings an older world file up to the current format, one version at a time.
##
## The Foreverhome rule: the homestead is forever, so a world file is never thrown away
## because the format changed. Every bump of LATEST ships with a step here and a fixture
## save in fixtures/saves/ that tests/test_save.py loads (docs/SAVE_FORMAT.md).

## The world format this build writes.
const LATEST := 17


## Upgrades `d` in place. "" when it is ready to load, else why it can't be.
static func run(d: Dictionary) -> String:
	var v = d.get("format_version")
	if not (v is float or v is int) or int(v) < 1:
		return "not a Foreverhome world (no format_version)"
	if int(v) > LATEST:
		return newer_message(int(v))
	var at := int(v)
	while at < LATEST:
		match at:
			1:
				_v1_to_v2(d)
			2:
				_v2_to_v3(d)
			3:
				_v3_to_v4(d)
			4:
				_v4_to_v5(d)
			5:
				_v5_to_v6(d)
			6:
				_v6_to_v7(d)
			7:
				_v7_to_v8(d)
			8:
				_v8_to_v9(d)
			9:
				_v9_to_v10(d)
			10:
				_v10_to_v11(d)
			11:
				_v11_to_v12(d)
			12:
				_v12_to_v13(d)
			13:
				_v13_to_v14(d)
			14:
				_v14_to_v15(d)
			15:
				_v15_to_v16(d)
			16:
				_v16_to_v17(d)
			_:
				return "no migration from world format %d" % at
		at += 1
		d.format_version = at
	return ""


static func is_newer(d: Dictionary) -> bool:
	var v = d.get("format_version")
	return (v is float or v is int) and int(v) > LATEST


static func newer_message(v: int) -> String:
	return "This world was saved by a newer version of the game (world format %d; this version reads up to %d). Update the game. The world has not been touched." % [v, LATEST]


## v1 (M0) had no map. v2 (M1) puts the world on the slice map: the structures the map
## starts with are laid out on load ("structures": null), and people with no position
## arrive at the map's spawn point.
static func _v1_to_v2(d: Dictionary) -> void:
	d["map"] = {"id": "slice_region", "tile_changes": []}
	d["structures"] = null
	for e in d.entities:
		e["action"] = null
		if e.kind == "person":
			e.pos = null


## v3 (M2) adds health and death to people, and the day's weather. Everyone starts well;
## the weather of the day the world was saved on is the season's average.
static func _v2_to_v3(d: Dictionary) -> void:
	d["weather"] = {"day": int(d.clock.game_seconds) / 86400, "offset": 0.0}
	for e in d.entities:
		e["health"] = 100.0
		e["alive"] = true
		e["died"] = 0
		e["cause"] = ""


## v4 (M3) gives items freshness ("spoil" hours replaces "made"), fires fuel and stores
## storage (filled in on load from the data: a fire starts with the config's starting fuel),
## and adds building plans and picked-clean spots.
static func _v3_to_v4(d: Dictionary) -> void:
	d["plans"] = []
	d["depleted"] = []
	for e in d.entities:
		for s in e.inventory:
			s.erase("made")
			s["spoil"] = 0.0


## v5 (M4) adds people's breaks, temporary moods, learning, AI memory, beds, colours and
## work they offer, and the map's places as entities. The map's people are placed when the
## world loads (people_placed false), so an older world gains its neighbours.
static func _v4_to_v5(d: Dictionary) -> void:
	d["place_ids"] = {"homestead": d.homestead}
	d["people_placed"] = false
	for e in d.entities:
		e["in_break"] = false
		e["break_state"] = {}
		e["moodlets"] = []
		e["learning"] = {}
		e["ai"] = {}
		e["bed"] = null
		e["colour"] = ""
		e["offers_work"] = {}


## v6 (M5): people have a tier (everyone starts in the bubble) and settlement-tier memory;
## the world gains the item ledger (counted from what exists, on load) and the passer-by.
static func _v5_to_v6(d: Dictionary) -> void:
	d["ledger"] = null
	d["passer"] = {}
	for e in d.entities:
		e["tier"] = 1
		e["t2"] = {}


## v7 (Slice 2): the player's lineage. The one character so far has been played from the start.
static func _v6_to_v7(d: Dictionary) -> void:
	d["lineage"] = [{"id": d.pc, "from": 0, "until": -1}]


## v8 (Slice 2): offspring raised off-screen, waiting to arrive.
static func _v7_to_v8(d: Dictionary) -> void:
	d["pending"] = []


## v9 (Slice 3, combat): Cairn HP, wounds, injuries, a stance, and the fields animals use.
## Everyone starts whole at the base HP of the day (6: combat.base_hp when this was written;
## a migration is a snapshot and can't read the config), unhurt, defensive and hand to hand.
static func _v8_to_v9(d: Dictionary) -> void:
	for e in d.entities:
		e["hp"] = 6
		e["hp_max"] = 6
		e["wounds"] = 0
		e["injuries"] = []
		e["stance"] = {"intent": "defensive", "method": "melee"}
		e["animal"] = ""
		e["hostile"] = false
		e["combat"] = {}


## v10 (Slice 4, magic): the spells each entity knows, a keep spell's end, a warmth spell's
## glow. Nobody knew any (the hermit who teaches them is a place the map gained; a world
## saved without her gains her on load: World.populate_new_places).
static func _v9_to_v10(d: Dictionary) -> void:
	for e in d.entities:
		e["spells"] = []
		e["keep_until"] = 0
		e["glow"] = {}


## v11 (Slice 5): sicknesses (`conditions`) and who keeps an animal (`owner`, a place entity
## id, -1 for wild). Nobody was sick and every animal was wild.
static func _v10_to_v11(d: Dictionary) -> void:
	for e in d.get("entities", []):
		e["conditions"] = []
		e["owner"] = -1


## v12 (Slice 7): `far`, the wider world beyond the map (far settlements, the road's
## travellers). An older world starts with none; systems/far.gd founds them on its first day.
static func _v11_to_v12(d: Dictionary) -> void:
	d["far"] = {}


## v13 (0.30): a stack of made gear may carry a grade, `q` (1 good, 2 fine; absent = plain),
## in packs and stores; a kept animal's `ai.cared` is when it was last cared for. An older
## world has neither: everything made before is plain and no animal has been cared for,
## which is what their absence already means. Nothing to rewrite; the version says that a
## build older than this one would not know to keep the grades.
static func _v12_to_v13(_d: Dictionary) -> void:
	pass


## v14 (the peoples, design 3): every person is of a people (`people`, an id in
## data/peoples). Everyone in an older world was human, and so are the children still being
## raised off-screen (`pending[].people`); a far place's own people (`folk`) is drawn on its
## next day by systems/peoples.gd, from the world's RNG, as the far world itself was.
static func _v13_to_v14(d: Dictionary) -> void:
	for e in d.get("entities", []):
		e["people"] = "human" if e.get("kind", "") == "person" else ""
	for child in d.get("pending", []):
		child["people"] = "human"


## v15 (0.56, the bigger map): a world's map may be made from its seed and kept in the save
## (`map.made`: systems/mapgen.gd, the terrain and the map's places, cast and layout). Every older
## world was on the hand-made map (`slice_region`, 384 x 320): it moves to `grown_region`, that
## map grown east and south to 768 x 640 round it (its every tile, place and id as they were; the
## new land's villages arrive on load). `slice_region` itself stays as it was: the tools and
## checks found their worlds there, and a world saved on it at 15 stays. The land's book of worked ground (the
## homestead entity's `ai.land`, systems/land.gd) keyed its squares by row x the map's columns:
## 24 for every world saved before (384 tiles in squares of 16), now row x Land.STRIDE (4096),
## so the keys stay right on a map of any width.
const LAND_STRIDE_14 := 24
const LAND_STRIDE_15 := 4096

const GROWN_FROM := "slice_region"
const GROWN_TO := "grown_region"

static func _v14_to_v15(d: Dictionary) -> void:
	if d.get("map") is Dictionary and String(d.map.get("id", "")) == GROWN_FROM:
		d.map["id"] = GROWN_TO
	var home_id = d.get("homestead")
	for e in d.get("entities", []):
		if e.get("id") != home_id or not e.get("ai") is Dictionary:
			continue
		var book = e.ai.get("land")
		if not book is Dictionary:
			continue
		for pid in book:
			var per = book[pid]
			if not per is Dictionary:
				continue
			var out := {}
			for k in per:
				var i := String(k).to_int()
				out[str((i / LAND_STRIDE_14) * LAND_STRIDE_15 + i % LAND_STRIDE_14)] = per[k]
			book[pid] = out


## v16 (0.64, enchantments: systems/enchant.gd): a stack may carry `en` {id, until}, the spell laid
## on it and the midnight it fades, beside its grade `q`. The codec's storage stacks now keep it
## (they kept only `q` before; a pack's stack kept any key), so a world from before has none and
## nothing to change: the step is the bump, so a build from before refuses a world that may hold
## enchantments rather than dropping them from its stores.
static func _v15_to_v16(_d: Dictionary) -> void:
	pass


## v17 (0.79 Here Be Dragons, systems/atlas.gd): the world is many maps on a cylinder, and a world
## file is one map of it: `cell` ("c,r") says which, and a frozen map's file has `frozen_at`. A
## world from before is the map at "0,1" (the second row: there is a row of the world north of it);
## its far places stand for the first villages of the maps beyond their gates, the east gate's on
## the map to the east ("1,1"), the south gate's on the map to the south ("0,2"), in id order
## (`map`, `v` on each far place). The cylinder itself (atlas.json) is made from the world's seed
## by Atlas.ensure when it is loaded without one.
const HOME_CELL_17 := "0,1"
const EAST_CELL_17 := "1,1"
const SOUTH_CELL_17 := "0,2"

static func _v16_to_v17(d: Dictionary) -> void:
	if not d.has("cell"):
		d["cell"] = HOME_CELL_17
	var far = d.get("far")
	if not far is Dictionary or not far.get("places") is Array:
		return
	var places: Array = far.places.duplicate()
	places.sort_custom(func(a, b): return int(a.get("id", 0)) < int(b.get("id", 0)))
	var n := {EAST_CELL_17: 0, SOUTH_CELL_17: 0}
	for fp in places:
		if not fp is Dictionary or fp.has("map"):
			continue
		var k := EAST_CELL_17 if String(fp.get("gate", "east")) == "east" else SOUTH_CELL_17
		fp["map"] = k
		fp["v"] = n[k]
		n[k] = int(n[k]) + 1
