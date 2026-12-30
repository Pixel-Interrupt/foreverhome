extends RefCounted
## Fires burn fuel (a structure with `burns`): `fuel` is how much is left, used at
## `fuel_per_hour`. A fire is lit while it has fuel: only then does it warm the tiles
## around it or work as a "fire" station. Fuel comes from items with the `fuel` property
## (a firewood's fuel 1 lasts four hours at a campfire's 0.25 an hour).

const Nature := preload("res://sim/core/nature.gd")   # 0.99 (nature_jitter)
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Lazy := preload("res://sim/core/lazy.gd")


static func tick(world, defs, seconds: int) -> void:
	var hours := float(seconds) / Clock.HOUR
	var changed := []
	for s in world.burners(defs):   # 0.57 (perf057): the burning kinds, in the structures' order, kept while they stand
		if s.has("char"):
			Lazy.l("res://sim/systems/charring.gd").step(world, defs, s, seconds)   # 1.3 (charcoal_unattended): a loaded smelter chars by itself, lit or not
		if s.has("heat") or (s.get("fuel", 0.0) > 0.0 and defs.get_def("structures", s.type).burns.has("heat")):
			warm(world, defs, s, seconds)   # 1.5 (smelter_heat)
		if s.get("fuel", 0.0) <= 0.0:
			continue
		s.fuel = maxf(0.0, s.fuel - burn_for(world, defs, s, hours))
		if s.fuel <= 0.0:
			changed.append(s)
			world.record("fire_out", [s.id], {"type": s.type})
			Lazy.l("res://sim/systems/work.gd").fire_out(world, defs, s)   # 0.69.1: the work at it stops now, its round kept
	if not changed.is_empty():
		world.rewarm(defs, changed)   # 0.79: only the warmth about them (World.rewarm)


static func lit(s: Dictionary) -> bool:
	return s.get("fuel", 0.0) > 0.0


## Hours until a fire goes out, at its full rate. 0.91.1: given the `world`, at the rate it burns
## now (a forge banked down: `rate`).
static func hours_left(defs, s: Dictionary, world = null) -> float:
	var per: float = float(defs.get_def("structures", s.type).burns.fuel_per_hour) if world == null else rate(world, defs, s)
	return s.get("fuel", 0.0) / maxf(0.0001, per)


# --- 0.91.1: a forge banks down ------------------------------------------------------------------
# The designer: "I fed the forge with like a week's worth of firewood and it went out in a matter of
# hours" (their save: ten firewood, 40 hours of fuel, out 40 hours later with nobody at it). A
# burner whose `burns` has `banked_per_hour` (the forge) burns that while nobody works at it, and
# its full `fuel_per_hour` only while work at it runs: every tick of a round at a station it serves
# (Work.tick) and a round made there away (Tiers' forge hour) stoke it (`stoked`, the game second
# its full burn runs to, a whole number on the structure). Banked it is still lit: it warms, and
# cooks, as before (only the fuel it takes changes).
const STOKED := "stoked"
const HEAT := "res://sim/systems/smelter_heat.gd"
const STOKE_SECONDS := 120   # a tick's stoking keeps it at full burn this long (Fire.tick reads once a minute)

## Fuel an hour `s` takes now: its `banked_per_hour` while unstoked, else its `fuel_per_hour`.
static func rate(world, defs, s: Dictionary) -> float:
	var b: Dictionary = defs.get_def("structures", s.type).burns
	if b.has("banked_per_hour") and world.time >= int(s.get(STOKED, 0)):
		return banked_rate(defs, s, b)
	return float(b.fuel_per_hour)


## 1.5 (smelter_heat): what it burns with nobody at it: `banked_per_hour`, more the hotter a smelter is.
static func banked_rate(defs, s: Dictionary, b: Dictionary) -> float:
	return float(b.banked_per_hour) if not b.has("heat") else float(Lazy.l(HEAT).banked(defs, s, float(b.banked_per_hour)))


## 1.5 (smelter_heat): `seconds` of a smelter's warming while its fire lasts, and cooling after.
static func warm(world, defs, s: Dictionary, seconds: int) -> void:
	var fuel := float(s.get("fuel", 0.0))
	Lazy.l(HEAT).step(defs, s, seconds, mini(seconds, roundi(hours_left(defs, s, world) * Clock.HOUR)) if fuel > 0.0 else 0)


## The fuel `s` takes over the next `hours`: at full burn while stoked, banked after (a burner that
## never banks: `fuel_per_hour` throughout, as it always was).
static func burn_for(world, defs, s: Dictionary, hours: float) -> float:
	var b: Dictionary = defs.get_def("structures", s.type).burns
	var own: float = Nature.mult(int(s.get("id", 0)), 1, Nature.BURN)   # 0.99 (nature_jitter): each fire at its own pace
	if bool(b.get("night_only", false)):
		hours = dark_of(world, defs, hours)
	if not b.has("banked_per_hour"):
		return float(b.fuel_per_hour) * hours * own
	var full := clampf(float(int(s.get(STOKED, 0)) - int(world.time)) / Clock.HOUR, 0.0, hours)
	return (float(b.fuel_per_hour) * full + banked_rate(defs, s, b) * (hours - full)) * own


## 1.5 (lanterns_out_by_day; the designer: "lanterns should go out at sunrise, just make that magically
## automatic... Only lanterns though, not torches", and the glow-lanterns, sung or cast: "then only need
## re-spelling/re-singing half as often"): a burner with `night_only` keeps its fuel from sunrise to
## sunset, and shines again by itself. It still has fuel, so nothing that asks whether a fire is lit changes.
static func by_day(world, defs) -> bool:
	var hrs: Array = Clock.daylight_hours(world.time, defs.config.calendar)
	var h := float(world.time % Clock.DAY) / Clock.HOUR
	return h >= float(hrs[0]) and h < float(hrs[1])


## Whether `s` shines now: it has fuel, and it isn't a lantern by day.
static func shining(world, defs, s: Dictionary) -> bool:
	return lit(s) and not (bool(defs.get_def("structures", s.type).get("burns", {}).get("night_only", false)) and by_day(world, defs))


## Of the next `hours`, those that are dark: a day's share of a long step, else all or none by the clock.
static func dark_of(world, defs, hours: float) -> float:
	if hours < 12.0:
		return 0.0 if by_day(world, defs) else hours
	var hrs: Array = Clock.daylight_hours(world.time, defs.config.calendar)
	return hours * (24.0 - float(hrs[1]) + float(hrs[0])) / 24.0


## `hours` of a lantern's light as nights, for words not about one lantern now ("about 6 nights").
static func as_nights(hours: float) -> int:
	return maxi(1, roundi(hours / 12.0))


## The nights a lantern's fuel lasts, at this season's night.
static func nights_left(world, defs, s: Dictionary) -> int:
	return roundi(hours_left(defs, s) / maxf(1.0, dark_of(world, defs, 24.0)))


## 0.91.1: `hours` of work at `s` made at once (the day step's forge round): what its full burn
## takes over the banked one it was reckoned at. True when that put it out.
static func burn_working(world, defs, s: Dictionary, hours: float) -> bool:
	var b: Dictionary = defs.get_def("structures", s.type).get("burns", {})
	if not b.has("banked_per_hour") or float(s.get("fuel", 0.0)) <= 0.0:
		return false
	s.fuel = maxf(0.0, float(s.fuel) - (float(b.fuel_per_hour) - banked_rate(defs, s, b)) * hours)
	if s.fuel <= 0.0:
		world.rewarm(defs, [s])
		return true
	return false


## 1.3 (forge_fuel_words; the designer: "14 logs lasted four days of smelting"): how long the fuel in a
## burner that banks lasts at each burn, hours: [banked, at work] ([] for one that never banks). The
## words say both ("about 21 days banked, or about 2 days of work at it"), as the forge burns either.
static func lasts(defs, s: Dictionary) -> Array:
	var b: Dictionary = defs.get_def("structures", s.type).get("burns", {})
	if not b.has("banked_per_hour"):
		return []
	var fuel := float(s.get("fuel", 0.0))
	return [fuel / maxf(0.0001, banked_rate(defs, s, b)), fuel / maxf(0.0001, float(b.fuel_per_hour))]


## Work at a burner that banks keeps it at full burn for `seconds` more from now.
static func stoke(world, defs, s, seconds: int) -> void:
	if s == null or not defs.get_def("structures", s.type).get("burns", {}).has("banked_per_hour"):
		return
	s[STOKED] = maxi(int(s.get(STOKED, 0)), int(world.time) + seconds)


## The fire under a tile, else (1.5, underfoot_first) the first beside it; null for none.
static func fire_near(world, defs, pos: Vector2i):
	var beside = null
	for s in world.structures:
		if defs.get_def("structures", s.type).has("burns") and touches(defs, s, pos):
			if Lazy.l("res://sim/systems/places.gd").on(defs, s, pos):
				return s
			if beside == null:
				beside = s
	return beside


## 0.57: writing burns: what teaches a plan or a lore (a written plan, a poisoner's notes), which
## nobody else should come by. Anything else is fuel (feed) or isn't for the fire.
## 0.86 (playtest: "The infirmary has gone out"): what goes out, in words: a building with a hearth
## or a forge's fire in it is "the fire in the infirmary"; a fire that is the whole of the thing (a
## campfire, a torch on its stake: one tile) is itself, "the campfire". No stop; `cap`: "The ...".
static func out_words(defs, type: String, cap := false) -> String:
	var d: Dictionary = defs.get_def("structures", type)
	var label := String(d.get("label", "fire")).to_lower()
	var fp: Array = d.get("footprint", [1, 1])
	var w := ("the " + label) if int(fp[0]) * int(fp[1]) <= 1 else ("the fire in the " + label)
	return ("T" + w.substr(1)) if cap else w


static func burnable(defs, item: String) -> bool:
	var d: Dictionary = defs.get_def("items", item)
	return String(d.get("teaches_plan", "")) != "" or String(d.get("teaches_lore", "")) != "" or item == "written_plan" or item == "spell_scroll" or item == "written_map"   # (0.68: a plan in ink; 0.69.1: a spell; 0.76: a map)


## The lit fire beside `pos` (a hearth, a campfire, a forge), or null.
static func lit_near(world, defs, pos: Vector2i):
	for s in world.structures:
		if defs.get_def("structures", s.type).has("burns") and lit(s) and touches(defs, s, pos):
			return s
	return null


## 0.57: up to `qty` of a writing from the pack into a lit fire beside them: gone (the ledger
## enters it), whatever is known from it still known. "" or why not.
static func burn(world, defs, e, item: String, qty: int, plan = null) -> String:
	if not defs.has("items", item) or not burnable(defs, item):
		return "Only writing goes in the fire this way: a plan, notes."
	var f = lit_near(world, defs, e.pos)
	if f == null:
		return "There's no lit fire within reach."
	var got: int = Inventory.take(e.inventory, item, qty, Inventory.LOWEST, null, plan).qty   # (0.68: `plan`, one written plan's kind)
	for s in Lazy.l("res://sim/systems/work.gd").at_hand(world, defs, e) if got < qty else []:   # 0.99.1: the rest from a pile or store at hand
		if got >= qty:
			break
		got += int(Inventory.take(s.storage, item, qty - got, Inventory.LOWEST, null, plan).qty)
	if got <= 0:
		return "%s has none of that to hand." % e.name
	world.ledger_change(item, -got)
	world.record("burned", [e.id], {"item": item, "qty": got, "fire": int(f.id)})
	return ""


## Whether a tile is on or next to a structure's footprint.
static func touches(defs, s: Dictionary, pos: Vector2i) -> bool:
	var fp: Array = defs.get_def("structures", s.type).footprint
	return Rect2i(s.pos[0] - 1, s.pos[1] - 1, fp[0] + 2, fp[1] + 2).has_point(pos)


## Feeds a fire next to the person with up to qty fuel items from their pack: the one
## given (`into`, a structure; it must be within reach), else the nearest. A forge beside
## a hut is the case for naming it (Slice 6): "nearest" would feed the hearth.
## 0.68: the fuel `feed` burns first from `e`'s pack (the first fuel item by id carried: charcoal
## before firewood), or "" with none. The screen's row names it.
static func next_fuel(defs, e, f = null) -> String:
	var only := ""
	if f != null:
		var burns: Dictionary = defs.get_def("structures", f.type).get("burns", {})
		if bool(burns.get("magic", false)):
			return ""
		only = String(burns.get("fuel", ""))
	for id in defs.ids("items"):
		if only != "" and id != only:
			continue
		if _places().fuel_per(defs, String(id), only) > 0.0 and Inventory.count(e.inventory, id) > 0:   # (1.3: charcoal for a lantern only)
			return String(id)
	return ""


## 0.94 (the designer: "let me add firewood to a hut fire using firewood in the hut storage, without
## making me take it out of storage and put it in my pack first"): the store of `e`'s home within
## their reach (touching them, as the `feed_fire` command's `from` asks) that holds `item` (any fuel
## when ""), for the fire `f`: the fire's own building first (a hut's store is its hearth's woodpile),
## then the home's stores in their order. null when none. The screen's Add firewood and Add charcoal
## rows pass it as `from` (villagers' `_tend_fire` passes theirs the same way: one rule).
static func store_for(world, defs, e, f, item := ""):
	var home: Rect2i = Lazy.l("res://sim/systems/places.gd").home_area(world, e)
	if home.size == Vector2i.ZERO or e.pos == null:
		return null
	var best = null
	var only := _only(defs, f)
	for s in Lazy.l("res://sim/systems/places.gd").stores(world, defs, home):
		if not touches(defs, s, e.pos) or not home.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))) or not _holds_fuel(defs, s, item, only):
			continue
		if f != null and s == f:
			return s
		if best == null:
			best = s
	return best


## 0.99.1 (the designer: firewood on the ground beside you and the fire goes straight on): for the
## player's feeding, the home store store_for finds, else any pile or store at hand (Work.at_hand)
## holding the fuel. The villagers' own feeding keeps store_for.
static func store_at_hand(world, defs, e, f, item := ""):
	var s = store_for(world, defs, e, f, item)
	if s != null:
		return s
	for o in Lazy.l("res://sim/systems/work.gd").at_hand(world, defs, e):
		if o != f and _holds_fuel(defs, o, item, _only(defs, f)):
			return o
	return null


## 1.3 (fuel_store): the `feed_fire` command that feeds a fire with `qty` from its own building's
## store (a forge's, a smelter's), the plainest fuel there first (firewood before charcoal: the charcoal
## is kept for smelting), or {} when its store holds none. A smith with nothing in the pack lights the
## forge this way, as the player's Add firewood does from the same store.
static func own_feed(defs, f, qty: int) -> Dictionary:
	if f == null or not f.has("storage"):
		return {}
	var only := String(defs.get_def("structures", f.type).get("burns", {}).get("fuel", ""))
	var best := ""
	var best_per := INF
	for st in f.storage:
		var per: float = _places().fuel_per(defs, String(st.item), only)
		if f.has("char") and _for_charring(defs, f, String(st.item)):
			continue   # 1.3.2 (smelter_sheet)
		if per > 0.0 and int(st.qty) > 0 and (per < best_per or (per == best_per and String(st.item) < best)):
			best = String(st.item)
			best_per = per
	if best == "":
		return {}
	return {"type": "feed_fire", "qty": qty, "fire": int(f.id), "from": int(f.id), "item": best}


static func _holds_fuel(defs, s: Dictionary, item: String, only := "") -> bool:
	for st in s.storage:
		if (item == "" or String(st.item) == item) and _places().fuel_per(defs, String(st.item), only) > 0.0 and int(st.qty) > 0:
			if s.has("char") and _for_charring(defs, s, String(st.item)):
				continue
			return true
	return false


## 1.3.2 (smelter_sheet; the designer put wood in a smelter to char and fed it to the fire): while a
## smelter's charring is on, the wood in it is kept for that: no fire is fed from it, by anyone.
static func _for_charring(defs, s: Dictionary, item: String) -> bool:
	return s.has("char") and Lazy.l("res://sim/systems/charring.gd").holds_wood(defs, s, item)


## 1.3 (charcoal_unattended): why `item` won't go on a fire whose one fuel is `only` ("" any).
static func refusal_words(defs, item: String, only: String) -> String:
	var d: Dictionary = defs.get_def("items", item)
	if only != "":
		return "It burns %s and nothing else." % String(defs.get_def("items", only).get("label", only)).to_lower()
	if float(d.get("properties", {}).get("lamp_fuel", 0.0)) > 0.0:
		return "%s doesn't go on a fire: it's for smelting and lanterns." % String(d.get("label", item))
	return "That doesn't burn."


## 1.3: the one fuel burner `f` takes ("" any, or no burner given).
static func _only(defs, f) -> String:
	return "" if f == null else String(defs.get_def("structures", f.type).get("burns", {}).get("fuel", ""))


static func _places():
	return Lazy.l("res://sim/systems/places.gd")


## 0.79 (cheaper warmth; the designer: "fires last longer"): `from`, a store (a structure with
## storage), gives what the pack lacks of `qty`, straight onto the fire: a hut's woodpile is beside
## its hearth, so a top-up of a few days' wood (AI.FIRE_TOP_UP) is not a pack's worth carried. The
## caller says the store is within reach (the command: touching them, and of their home).
## 0.85 (the designer: "keep charcoal for smelting"): `item`, one fuel only (the screen's firewood
## and charcoal rows); "" any, in the old order (charcoal first).
static func feed(world, defs, e, qty: int, into = null, from = null, item := "") -> String:
	var f = into if into != null else fire_near(world, defs, e.pos)
	if f == null or (into != null and not touches(defs, f, e.pos)):
		return "There's no fire within reach."
	var burns: Dictionary = defs.get_def("structures", f.type).burns
	if bool(burns.get("magic", false)):   # 0.77: a glow-lantern is charged by a cast, never fed
		return "It burns on magic, not fuel: cast Hearthglow or Glimmer into it."
	var only := String(burns.get("fuel", ""))   # 0.77: a standing lantern takes charcoal only
	if item != "" and _places().fuel_per(defs, item, only) <= 0.0:
		return refusal_words(defs, item, only)
	var fed := 0
	var hours := 0.0
	for id in defs.ids("items"):
		var per: float = _places().fuel_per(defs, String(id), only)   # (1.3: charcoal on a lantern only)
		if per <= 0.0 or fed >= qty or (item != "" and id != item):
			continue
		var got: int = Inventory.take(e.inventory, id, qty - fed).qty
		if from != null and fed + got < qty and not _for_charring(defs, from, String(id)):   # (1.3.2: not the wood put in to be charred)
			got += int(Inventory.take(from.storage, id, qty - fed - got).qty)   # (0.79: the rest from the woodpile beside)
		world.ledger_change(id, -got)
		fed += got
		hours += got * per
	if fed == 0:
		if item != "" and (only == "" or only == item):
			return "%s has no %s to put on." % [e.name, String(defs.get_def("items", item).get("label", item)).to_lower()]
		if only != "":
			return "%s has no %s: it burns nothing else." % [e.name, String(defs.get_def("items", only).label).to_lower()]
		return "%s has nothing to burn." % e.name
	var was_lit := lit(f)
	f.fuel = f.get("fuel", 0.0) + hours
	preload("res://sim/systems/share.gd").fed_fire(world, defs, e, fed)   # 0.50: keeping the fire counts a little (systems/share.gd)
	Lazy.l("res://sim/systems/kindness.gd").fed_their_fire(world, e, f, fed)   # 0.99 (chores_regard): another household's fire, a hand lent
	world.record("fed_fire", [e.id], {"fire": f.id, "hours": hours_left(defs, f), "lit": not was_lit})
	if not was_lit:
		world.rewarm(defs, [f])   # 0.79: only the warmth about it (World.rewarm)
	return ""
