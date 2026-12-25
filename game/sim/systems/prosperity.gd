extends RefCounted
## Prosperity (0.39, the storyteller and expectations; docs/STORY_PLAN.md): how well off a
## place is, as one figure the rest of the game reads. RimWorld's lesson: pressure should
## grow with what you have, not only with what you lack. The storyteller (`story.gd`) sizes
## its threats by it; expectations (`needs` driver `from_comfort`) rise with it.
##
## Wealth is everything the place holds at the plentiful price (`Trade.base_worth`): what is
## in its stores, what its buildings cost to build, its animals (at their price), and what
## its people carry. Worked out at most once a game hour per place (it walks every store).
##
## `of(world, defs, place_id)` -> {wealth, goods, people, per_head, band, label}
##   goods (0.50): the part of the wealth that could be carried off (stores and packs)
##   band 0..4: 0 scraping by, 1 getting by, 2 comfortable, 3 prosperous, 4 rich
##   (by wealth per head: BANDS).

const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Trade := preload("res://sim/systems/trade.gd")

## Wealth per head at which each band begins (band 0 below the first).
const BANDS := [150.0, 400.0, 900.0, 1800.0]
const LABELS := ["scraping by", "getting by", "comfortable", "prosperous", "rich"]
const NONE := {}

static var _memo := {}
static var _memo_world := -1
static var _memo_hour := -1
static var _worth := {}   # item -> plentiful worth (fixed by the data)
static var _worth_defs = null


static func of(world, defs, place_id: String) -> Dictionary:
	var hour: int = world.time / Clock.HOUR
	if hour != _memo_hour or world.get_instance_id() != _memo_world:
		_memo = {}
		_memo_hour = hour
		_memo_world = world.get_instance_id()
	if not _memo.has(place_id):
		_memo[place_id] = _work_out(world, defs, place_id)
	return _memo[place_id]


static func worth(defs, item: String) -> float:
	if _worth_defs != defs:
		_worth = {}
		_worth_defs = defs
	if not _worth.has(item):
		_worth[item] = Trade.base_worth(defs, item)
	return _worth[item]


## A structure's part of a place's wealth: [what it holds and what it was built of, what it holds].
## 0.83: shared with a spot in the wilds (sim/systems/strikeout.gd), so both are reckoned alike.
static func structure_worth(defs, s: Dictionary) -> Array:
	var wealth := 0.0
	var goods := 0.0
	for st in s.get("storage", []):
		wealth += worth(defs, String(st.item)) * int(st.qty)
		goods += worth(defs, String(st.item)) * int(st.qty)
	for inp in defs.get_def("structures", s.type).get("build", NONE).get("inputs", []):
		wealth += worth(defs, String(inp.item)) * int(inp.qty)
	return [wealth, goods]


## What a person carries, in worth.
static func pack_worth(defs, e) -> float:
	var w := 0.0
	for st in e.inventory:
		w += worth(defs, String(st.item)) * int(st.qty)
	return w


static func _work_out(world, defs, place_id: String) -> Dictionary:
	var area := Places.area(world, place_id)
	var wealth := 0.0
	var goods := 0.0   # 0.50: what could be carried off (stores and packs), the rest being buildings and herds
	var people := 0
	if area.size != Vector2i.ZERO:
		for s in world.structures:
			if not area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
				continue
			var sw := structure_worth(defs, s)
			wealth += sw[0]
			goods += sw[1]
		for id in world.entity_ids():
			var e = world.entities[id]
			if not e.alive:
				continue
			if e.kind == "person" and Places.home_id(world, e) == place_id and not e.ai.has("trader"):
				people += 1
				for st in e.inventory:
					wealth += worth(defs, String(st.item)) * int(st.qty)
					goods += worth(defs, String(st.item)) * int(st.qty)
			elif e.kind == "animal" and int(e.owner) == int(world.place_ids.get(place_id, -2)):
				wealth += worth(defs, Trade.ANIMAL + String(e.animal))   # 0.50.3: its plentiful worth in trade (the fixed price is gone)
	var per_head := wealth / float(maxi(1, people))
	var band := 0
	for i in BANDS.size():
		if per_head >= float(BANDS[i]):
			band = i + 1
	return {"wealth": wealth, "goods": goods, "people": people, "per_head": per_head, "band": band, "label": LABELS[band]}
