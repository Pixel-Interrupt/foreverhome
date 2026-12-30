extends RefCounted
## Farming (Slice 4; design 4.3 "crop failure", 4.5 Farming, 4.10a). A field is a structure
## with the "field" station tag; it holds at most one crop, kept on the field's own dict:
##   s.crop = {id, sown: t, progress: days (float, in halves), tended: t, neglect: days, failed: ""}
## Three kinds of work act on the field beside the worker, all ordinary processes (Work.gd)
## with one extra word each: `plants: <crop>` sows it (the seed is the input; refused while a
## live crop stands), `crop_work: "tend"` resets the tending clock, `crop_work: "clear"`
## (0.46) pulls up a dead crop, `crop_work: "harvest"` needs it ripe and brings in the crop's
## `yields` by farming skill, less for neglect. Work.check asks `check` for the why; Work._complete calls `complete`.
##
## Growth is a day at a time (`day`: Sim.step at the day change, Chronicle.day in a skip):
## +1 a day, or +0.5 (and a day of neglect) when it hasn't been tended within its interval;
## a day whose coldest hour is below `frost_below_c` kills it (failed "frost"); a ripe crop
## left `rots_after_days` rots in the field (failed "rotted"). A dead crop stays, black, until
## cleared or sown over.
##
## The AI farms through `next_job` (which field wants what, and how much it's worth): the
## bubble acts on it in `act`, the settlement tier works it an hour at a time at `tier2_spot`,
## the day step does whole jobs in `member_day`. All three change the world the same way.

const Nature := preload("res://sim/core/nature.gd")   # 0.99 (nature_jitter)
const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Why := preload("res://sim/core/why.gd")   # 1.3 (report_parity): the debug tally of work done
const Seeds := preload("res://sim/systems/seeds.gd")   # 1.5 (good_seed)
const SALT := "res://sim/systems/salt.gd"
const Clock := preload("res://sim/core/clock.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Places := preload("res://sim/systems/places.gd")
const Commands := preload("res://sim/core/commands.gd")

const STATION := "field"
const NONE := {}

## The AI's scores, on ai.gd's scale (gathering food 0.3, putting food away 0.32): a ripe
## crop is food waiting; sowing is a season's food for two hours' work and beats a day's
## picking; tending is an hour every few days and wins its ties with picking.
const SCORE_HARVEST := 0.4
const SCORE_SOW := 0.33
const SCORE_TEND := 0.31

## Yield left to a crop neglected every day of its growth: half.
const NEGLECT_PENALTY := 0.5

## 0.29 (the player, after Albion Online: "tended fields have a sustainable seed yield,
## un-tended fields don't; max-tended fields give you enough to sow new fields (only a
## little)"). The crop's seed yield in the data is what a field never neglected gives back
## (half as much again as was sown); it falls with neglect to SEED_NEGLECTED of that once
## half the growing days were neglected (less than was sown), and skill doesn't change it.
const SEED_NEGLECTED := 1.0 / 3.0
static func seed_mult(cd: Dictionary, neglect: int) -> float:
	return 1.0 - (1.0 - SEED_NEGLECTED) * minf(1.0, float(neglect) / (float(cd.get("grow_days", 1.0)) * 0.5))


## How many of a crop's yield `y` a harvest by `e` brings, before the dice: (x, is_seed).
## 0.70: `soil` is what the field's ground lets the crop give (Soil.factor; the seed back is the tending's).
static func _yield_x(defs, e, d: Dictionary, cd: Dictionary, y: Dictionary, neglect: int, soil := 1.0) -> float:
	if String(y.item) == String(cd.get("seed", "")):
		return float(y.qty) * seed_mult(cd, neglect)
	var cfg: Dictionary = defs.config.skills
	var mult := (1.0 - NEGLECT_PENALTY * minf(1.0, float(neglect) / float(cd.get("grow_days", 1.0)))) * soil
	return float(y.qty) * mult * (cfg.yield_at_zero + Work.effective_level(defs, float(e.skills.get(d.get("skill", "farming"), 0.0))) * cfg.yield_per_level)


# --- what is where --------------------------------------------------------------------------

static func is_crop_work(d: Dictionary) -> bool:
	return d.has("plants") or d.has("crop_work")


static func is_field(defs, s: Dictionary) -> bool:
	return _field_types(defs).has(String(s.type))


## 0.47 (speed): the structure types that are fields (STATION among their station tags), by the
## definitions: is_field was a definition lookup and a list search for every structure.
static var _ft_defs = null
static var _ft := {}

static func _field_types(defs) -> Dictionary:
	if _ft_defs != defs:
		_ft = {}
		for id in defs.ids("structures"):
			if STATION in defs.get_def("structures", id).get("station_tags", []):
				_ft[String(id)] = true
		_ft_defs = defs
	return _ft


## The fields on or next to a tile: the one underfoot first, then the rest in the world's order.
## 0.57 (playtest: "I was standing on top of a field and it sowed the adjacent field"): the work
## done from a field's own ground goes to that field when it fits (`field_for` takes the first
## that fits), and only to one beside it when the field underfoot can't take it.
static func fields_near(world, defs, pos: Vector2i) -> Array:
	var out := []
	var on := []
	var ft := _field_types(defs)
	for s in world.structures:
		if ft.has(String(s.type)) and Places.touches(defs, s, pos):
			if _under(defs, s, pos):
				on.append(s)
			else:
				out.append(s)
	return out if on.is_empty() else on + out


## 0.57: whether `pos` is on the field's own ground (not only beside it).
static func _under(defs, s: Dictionary, pos: Vector2i) -> bool:
	var fp: Array = defs.get_def("structures", String(s.type)).footprint
	return Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1])).has_point(pos)


## 0.57: the Do sheet says which field a job goes to when it isn't the one you stand on:
## " (the field to the east)", or "".
static func which_words(world, defs, e, f) -> String:
	if f == null or e.pos == null or _under(defs, f, e.pos):
		return ""
	var on := false
	for s in fields_near(world, defs, e.pos):
		if _under(defs, s, e.pos):
			on = true
			break
	var fp: Array = defs.get_def("structures", String(f.type)).footprint
	var mid := Vector2(float(f.pos[0]) + float(fp[0]) * 0.5, float(f.pos[1]) + float(fp[1]) * 0.5) - (Vector2(e.pos) + Vector2(0.5, 0.5))
	var dir := ""
	if absf(mid.y) >= 0.5:
		dir = "north" if mid.y < 0.0 else "south"
	if absf(mid.x) >= 0.5:
		dir += ("-" if dir != "" else "") + ("west" if mid.x < 0.0 else "east")
	if dir == "":
		return ""
	return " The field to the %s%s." % [dir, ", not the one you stand on" if on else ""]


static func field_by_id(world, id: int):
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


## The fields whose top-left tile lies in an area (a settlement's).
static func fields_in(world, defs, area: Rect2i) -> Array:
	# 0.49 (speed): kept with in_area's very list (a new one whenever the structures change), a
	# copy handed out (callers may keep or change theirs).
	var here: Array = Places.in_area(world, area)   # 0.45 (speed): the home's structures, kept (its outskirts too: the fields just outside home)
	var memo = _fields_memo.get(area)
	if memo != null and is_same(memo[0], here):
		return memo[1].duplicate()
	var out := []
	for s in here:
		if is_field(defs, s):
			out.append(s)
	_fields_memo[area] = [here, out]
	return out.duplicate()

static var _fields_memo := {}


static func crop_of(s: Dictionary) -> Dictionary:
	return s.get("crop", NONE)


## Whether a field is one this person would hear about: at their home, or within sight.
static func concerns(world, e, f: Dictionary, sight := 12.0) -> bool:
	var at := Vector2i(f.pos[0], f.pos[1])
	return Places.home_area(world, e).has_point(at) or (e.pos != null and (Vector2(at) - Vector2(e.pos)).length() <= sight)


## 0.73 (playtest: "The oats is ripe": the oats ARE ripe): "are" for a crop named in the plural
## (a label ending in s: oats), else "is".
static func is_are(p_defs, crop_id: String) -> String:
	return "are" if label(p_defs, crop_id).ends_with("s") else "is"


static func label(defs, crop_id: String) -> String:
	return String(defs.get_def("crops", crop_id).get("label", crop_id.replace("_", " "))).to_lower()


static func is_ripe(defs, crop: Dictionary) -> bool:
	return float(crop.get("progress", 0.0)) >= float(defs.get_def("crops", String(crop.get("id", ""))).get("grow_days", INF))


## Days of full growth still to go (0 when ripe).
static func days_to_ripe(defs, crop: Dictionary) -> float:
	return maxf(0.0, float(defs.get_def("crops", String(crop.get("id", ""))).get("grow_days", 0.0)) - float(crop.get("progress", 0.0)))


## Whether the crop wants tending now: a day before it would count as neglected, so someone
## who looks in on it then keeps it growing at full pace.
static func tending_due(world, defs, crop: Dictionary) -> bool:
	if int(crop.get("blight", 0)) > 0 and world.time - int(crop.get("tended", 0)) >= Clock.DAY:
		return true   # 0.50 (systems/blight.gd): a blighted crop wants the sick plants pulled every day
	return world.time >= due_at(world, defs, crop) - Clock.DAY


## 0.57: a field whose growing crop wants tending now (the Do sheet's row, the map's mark).
static func wants_tending_now(world, defs, f: Dictionary) -> bool:
	var crop := crop_of(f)
	if crop.is_empty() or String(crop.get("failed", "")) != "" or defs.get_def("crops", String(crop.get("id", ""))).is_empty() or is_ripe(defs, crop):
		return false
	return tending_due(world, defs, crop)


## 0.45 (playtest: "Rain should help tend fields. Rain good for plants"): a day of rain (or a
## storm; snow is no watering) waters every field under the sky: the crop goes without a
## hand's tending for RAIN_DAYS from that morning, so a wet spell spares the household the
## round, and the field's clock reads from the later of the two. `watered` on the crop is
## the rain's morning (whole seconds; absent until it first rains on it). Rain waters; it
## doesn't weed: however wet the spell, a crop wants a hand at least every RAIN_MOST times its
## interval (10 days for barley), so a field nobody tends still suffers. A drought shortens
## the interval (climate.weather.drought_tend_days), so a dry summer's fields want hands
## more often, and no rain comes to help.
const RAIN_DAYS := 3
const RAIN_MOST := 2.0

## When a growing crop starts to count days of neglect (game seconds).
static func due_at(world, defs, crop: Dictionary) -> int:
	var cd: Dictionary = defs.get_def("crops", String(crop.get("id", "")))
	var every: float = float(cd.get("needs_tending_every_days", 5.0))
	if Weather.drought(world, defs):
		every = minf(every, float(defs.config.climate.weather.drought_tend_days))
	every *= Nature.mult(int(crop.get("tended", 0)) + int(crop.get("sown", 0)), 3, Nature.TEND)   # 0.99 (nature_jitter): a little more or less, each time
	var by_hand: int = int(crop.get("tended", 0)) + int(every * Clock.DAY)
	var by_rain: int = mini(int(crop.get("watered", -(1 << 40))) + RAIN_DAYS * Clock.DAY, int(crop.get("tended", 0)) + int(RAIN_MOST * every * Clock.DAY))
	return maxi(by_hand, by_rain)


## 0.45: whether the rain watered the crop today (the board says so).
static func rained_on_today(world, crop: Dictionary) -> bool:
	return crop.has("watered") and Clock.day(int(crop.watered)) == Clock.day(world.time)


## 0.45: whether the rain, not a hand, is what holds off the crop's next tending.
static func watered_by_rain(world, defs, crop: Dictionary) -> bool:
	if not crop.has("watered"):
		return false
	var cd: Dictionary = defs.get_def("crops", String(crop.get("id", "")))
	var every := float(cd.get("needs_tending_every_days", 5.0))
	return mini(int(crop.watered) + RAIN_DAYS * Clock.DAY, int(crop.get("tended", 0)) + int(RAIN_MOST * every * Clock.DAY)) > int(crop.get("tended", 0)) + int(every * Clock.DAY)


## How the field looks: "" (bare), "sprouting", "growing", "ripe", "failed". The screen draws from this.
static func stage(defs, s: Dictionary) -> String:
	var crop := crop_of(s)
	if crop.is_empty():
		return ""
	if String(crop.get("failed", "")) != "":
		return "failed"
	var grow: float = defs.get_def("crops", String(crop.get("id", ""))).get("grow_days", 1.0)
	var p: float = crop.get("progress", 0.0)
	if p >= grow:
		return "ripe"
	return "growing" if p >= grow * 0.4 else "sprouting"


# --- the work, from the bubble (Work.check / Work._complete) ------------------------------

## Why this crop work can't be done at the fields beside the worker ("" if it can). Among
## several fields within reach, the one that fits the job (an empty one to sow, a ripe one
## to harvest) is the one it would act on, so adjacent fields never get in each other's way.
static func check(world, defs, e, d: Dictionary) -> String:
	if not is_crop_work(d):
		return ""
	var fields := fields_near(world, defs, e.pos)
	if fields.is_empty():
		return "Needs a field next to you."
	for f in fields:
		if _why(world, defs, e, d, f) == "":
			return ""
	return _why(world, defs, e, d, fields[0])


## The field beside the worker that a job acts on: the first that fits, else the first.
static func field_for(world, defs, e, d: Dictionary):
	var fields := fields_near(world, defs, e.pos)
	var tend: bool = String(d.get("crop_work", "")) == "tend"
	var best = null
	for f in fields:
		if _why(world, defs, e, d, f) != "":
			continue
		if not tend:
			return f
		# 0.50.1 (playtest: "I tended the field, tended all the fields, failed ask"): among fields
		# side by side, tending goes to the one that wants it most (the longest untended), not the
		# first listed: in a block of four, the first two took every tending and the others' crops
		# went untended for days, and a promise to tend one of them could never be kept (soonest due first)
		if best == null or due_at(world, defs, crop_of(f)) < due_at(world, defs, crop_of(best)):
			best = f
	if best != null:
		return best
	return null if fields.is_empty() else fields[0]


static func _why(world, defs, e, d: Dictionary, f: Dictionary) -> String:
	var crop := crop_of(f)
	var failed: String = String(crop.get("failed", ""))
	var name := label(defs, String(crop.get("id", "")))
	if d.has("plants"):
		if crop.is_empty() or failed != "":
			return Lazy.l("res://sim/systems/soil.gd").sow_refusal(world, defs, f, String(d.plants))   # 0.70: rice in a paddy only
		return "The field already has %s growing." % name
	var work := String(d.get("crop_work", ""))
	if crop.is_empty():
		return "Nothing is growing in the field."
	if work == "clear":   # 0.46: its own row, so a dead field has a button that says what it does
		return "" if failed != "" else "Nothing has died in the field: the %s %s growing." % [name, is_are(defs, String(crop.id))]
	if failed != "":
		return "The %s %s: clear the field to sow again." % [name, "was killed by frost" if failed == "frost" else "rotted in the field"]
	if work == "tend":
		# 0.57 (playtest: "Only show 'Tend the field' in Do when it's actually needed"): tending is
		# offered and done only while the crop wants it (`tending_due`: a day before it would count
		# as neglected, or daily while blighted), the same rule villagers farm by (`next_job`).
		if is_ripe(defs, crop):
			return "The %s %s ripe: it wants harvesting, not tending." % [name, is_are(defs, String(crop.id))]
		if tending_due(world, defs, crop):
			return ""
		return "No need to tend the %s yet: it will want it in %s." % [name, _days(float(due_at(world, defs, crop) - Clock.DAY - world.time) / Clock.DAY)]
	var left := days_to_ripe(defs, crop)
	if left > 0.0:
		return "%s isn't ripe: %s to go." % [_cap(name), _days(left)]
	var added := 0.0  # room in the pack for the harvest, as Work.check asks for outputs
	for y in defs.get_def("crops", String(crop.id)).yields:
		added += float(defs.get_def("items", y.item).get("weight", 0.0)) * ceili(int(y.qty) * Work.yield_mult_for(defs, e, String(d.get("skill", "farming"))))
	if Inventory.weight(defs, e.inventory) + added > Inventory.carry_limit(defs, e) + 1e-6 and not Work.spills(world, defs, e) and not Work.piles_anyway(world, defs, e, d):   # (0.72.1: under way, the rest goes on a pile; 0.96: a harvest starts on a full pack too, piling what won't fit)
		return "%s's pack is too full. Store or use something first." % e.name
	return ""


## Finishes crop work beside the worker (inputs already taken by Work._complete). Returns
## what the harvest brought in ({item: qty}; empty for sowing and tending).
static func complete(world, defs, e, d: Dictionary, sq := 0) -> Dictionary:   # (1.5: `sq`, the grade of the seed used: Seeds.best)
	var f = field_for(world, defs, e, d)
	if f == null:
		return {}
	# 0.20: someone else's field. The work is a hand lent, and the harvest is theirs: it goes
	# to their store (it used to walk off in the worker's pack, no questions asked).
	var Kindness = Lazy.l("res://sim/systems/kindness.gd")
	var theirs: String = Kindness.others_field(world, e, f)
	if d.has("plants"):
		_sow(world, e, f, String(d.plants), sq)
		if theirs != "":
			Kindness.lent_a_hand(world, e, theirs, false)
		return {}
	if String(d.get("crop_work", "")) in ["tend", "clear"]:
		var dead := String(crop_of(f).get("failed", "")) != ""
		_tend(world, e, f)   # (a dead crop is cleared)
		if dead:
			Lazy.l("res://sim/systems/hollow.gd").cleared(world, defs, e, f)   # 0.86: hollowed ground leaves ash seed in the turned earth
		if theirs != "":
			Kindness.lent_a_hand(world, e, theirs, false)
		return {}
	if theirs != "":
		var tarea: Rect2i = Places.area(world, theirs)
		var store = Places.store(world, defs, e, tarea)
		var ylds: Array = defs.get_def("crops", String(crop_of(f).get("id", ""))).get("yields", [])
		if store != null and not ylds.is_empty():   # 0.58: into the store their harvest belongs in (the granary), as their own
			var better = Places.store_for(world, defs, null, tarea, String(ylds[0].item))
			if better != null:
				store = better
		if store != null:
			var made := _harvest(world, defs, e, d, f, store.storage, int(defs.get_def("structures", store.type).storage.slots), store, tarea)
			Kindness.lent_a_hand(world, e, theirs, true)
			world.record("made", [e.id], {"process": String(d.get("id", "harvest")), "made": made, "for": theirs})
			return {}
	return _harvest(world, defs, e, d, f, e.inventory, 1 << 30)


static func _sow(world, e, f: Dictionary, crop_id: String, sq := 0) -> void:
	f["crop"] = {"id": crop_id, "sown": world.time, "progress": 0.0, "tended": world.time, "neglect": 0, "failed": ""}
	var run: int = int(f.get("grew_run", 0)) + 1 if String(f.get("grew", "")) == crop_id else 1   # 0.50: the same crop again on this ground
	if run > 1:
		f.crop["run"] = run
	if sq > 0:
		f.crop["sq"] = sq   # 1.5 (systems/seeds.gd): how good the seed was
	world.record("sowed", [e.id], {"crop": crop_id, "field": f.id, "of": Places.home_id(world, e)})   # (0.50.1 "of": whose home it was for, then)
	if world._defs != null:
		Lazy.l("res://sim/systems/hollow.gd").sown(world, world._defs, e, f, crop_id)   # 0.86: the first ash crop a place sows is history


static func _tend(world, e, f: Dictionary) -> void:
	var crop := crop_of(f)
	if crop.is_empty():
		return
	if String(crop.get("failed", "")) != "":
		world.record("field_cleared", [e.id], {"crop": crop.id, "field": f.id, "why": crop.failed})
		_grew(world._defs, f, crop)
		f.erase("crop")
		return
	crop.tended = world.time
	Lazy.l("res://sim/systems/blight.gd").tended(world, crop)   # 0.50: the sick plants pulled
	world.record("tended", [e.id], {"crop": crop.id, "field": f.id})


## Brings the crop in: each yield by skill (the process's, farming) and neglect, into `into`
## (a pack, or a store with `slots`; what the store has no slot for goes into the worker's
## pack), through the ledger. Clears the field.
## 0.68: `to` is the store `into` belongs to (null for a pack) and `area` its home: a yield the
## store doesn't take (the seed, when the grain went to a root cellar, which takes food only)
## goes to the store at that home that takes it (Places.store_for), else into the worker's pack.
static func _harvest(world, defs, e, d: Dictionary, f: Dictionary, into: Array, slots: int, to = null, area := Rect2i()) -> Dictionary:
	var crop := crop_of(f)
	var cd: Dictionary = defs.get_def("crops", String(crop.get("id", "")))
	if cd.is_empty():
		return {}
	var neglect: int = int(crop.get("neglect", 0))
	var made := {}
	var year: float = preload("res://sim/systems/years.gd").crop_mult(world, defs)   # 0.50: a lean year's harvest, or a good one's
	var Hollow = Lazy.l("res://sim/systems/hollow.gd")
	year *= Hollow.yield_mult_at(world, defs, Vector2i(int(f.pos[0]), int(f.pos[1])), Hollow.is_ash(defs, String(crop.get("id", ""))))   # 0.86: hollowed land gives less (an ash crop all it has)
	var spoilt: float = 1.0 - clampf(float(crop.get("blight", 0)) / 1000.0, 0.0, 1.0)   # 0.50: a blighted crop yields what the blight left
	spoilt *= 1.0 - clampf(float(crop.get("grazed", 0)) / 1000.0, 0.0, 1.0)   # 0.57 (systems/wildlife.gd): and what the rabbits and deer left
	var Soil = Lazy.l("res://sim/systems/soil.gd")
	var soil: float = Soil.factor(defs, f, String(crop.get("id", "")))   # 0.70: what the ground lets it give
	var heart: int = Soil.level(f)
	year *= Seeds.yield_mult(defs, crop)   # 1.5: good seed gives more
	for y in cd.yields:
		var x := _yield_x(defs, e, d, cd, y, neglect, soil) * spoilt
		if String(y.item) != String(cd.get("seed", "")):
			x *= year   # (seed back is what tending gives: the year doesn't take the next sowing)
		var n := int(floor(x))
		if world.rng.randf() < x - n:
			n += 1
		n = maxi(1, n)
		var dest: Array = into
		if to != null and not Places.accepts(defs, to, String(y.item)):
			var other = Places.store_for(world, defs, e, area, String(y.item)) if area.size != Vector2i.ZERO else null
			dest = other.storage if other != null else e.inventory
		elif Inventory.count(into, y.item) == 0 and into.size() >= slots:
			dest = e.inventory
		if String(y.item) == String(cd.get("seed", "")):
			Seeds.put(world, dest, y.item, n, Seeds.back(defs, e, cd, crop))
		else:
			Inventory.add(dest, y.item, n)
		world.ledger_change(y.item, n)
		made[y.item] = n
	Soil.harvested(defs, f, crop)   # 0.70: the ground gives what it took
	_grew(defs, f, crop)
	f.erase("crop")
	var hd := {"crop": crop.id, "field": f.id, "made": made, "neglect": neglect, "of": Places.home_id(world, e)}
	if heart < Soil.FULL:
		hd["soil"] = heart   # 0.70: the ground's heart it grew in (per mille)
	if int(crop.get("blight", 0)) > 0:
		hd["blight"] = int(crop.blight)
	world.record("harvested", [e.id], hd, true)
	return made


## Work._yield with a multiplier: qty x mult x (yield_at_zero + level x yield_per_level), the
## fraction rounded up or down by the world's RNG, never less than one.
static func yield_count(world, defs, e, d: Dictionary, qty: int, mult: float) -> int:
	var cfg: Dictionary = defs.config.skills
	var level: float = Work.effective_level(defs, e.skills.get(d.get("skill", ""), 0.0))
	var x: float = qty * mult * (cfg.yield_at_zero + level * cfg.yield_per_level)
	var n := int(floor(x))
	if world.rng.randf() < x - n:
		n += 1
	return maxi(1, n)


## The Do sheet's line under crop work that can start now.
static func describe(world, defs, pid: String, e) -> String:
	var d: Dictionary = defs.get_def("processes", pid)
	var f = field_for(world, defs, e, d)
	if f == null:
		return ""
	var crop := crop_of(f)
	if d.has("plants"):
		var cd: Dictionary = defs.get_def("crops", String(d.plants))
		var seeds := []
		for inp in d.inputs:
			seeds.append(defs.count_words(String(inp.item), int(inp.qty)))
		var over := (" The dead %s is turned under." % label(defs, String(crop.get("id", "")))) if not crop.is_empty() else ""
		var Soil = Lazy.l("res://sim/systems/soil.gd")   # 0.70: the ground, and what it would give of this crop
		var ground := " Ground: %s, so about %d%% of a full crop." % [Soil.words(f), roundi(Soil.factor(defs, f, String(d.plants)) * 100.0)] if Soil.level(f) < Soil.FULL else ""
		if String(f.get("grew", "")) == String(d.plants):
			ground += " It grew %s last: the same again takes more out of the ground." % label(defs, String(d.plants))
		var late := ripen_words(world, defs, pid)
		for inp in d.inputs:   # 1.5: how good the seed is, and the blight this ground holds
			var sq := Seeds.best(e.inventory, String(inp.item), int(inp.qty))
			if Seeds.words(sq) != "":
				ground += " Your best seed is %s: about %d%% more." % [Seeds.words(sq), roundi((Seeds.yield_mult(defs, {"sq": sq}) - 1.0) * 100.0)]
		var held: String = Lazy.l("res://sim/systems/blight.gd").ground_words(defs, f)
		if held != "":
			ground += " " + held
		return "Uses %s. Ripe in about %d days if tended every %d; frost below %d°C kills it.%s%s%s" % [
				Work.list_words(seeds), int(cd.grow_days), int(cd.needs_tending_every_days), int(cd.frost_below_c), over, ground, (" " + late) if late != "" else ""]
	var name := label(defs, String(crop.get("id", "")))
	var cd: Dictionary = defs.get_def("crops", String(crop.get("id", "")))
	if String(d.get("crop_work", "")) == "clear":
		return "Pulls up the dead %s (%s) so the field can be sown again." % [name, "killed by frost" if String(crop.get("failed", "")) == "frost" else "rotted in the field"]
	if String(d.get("crop_work", "")) == "tend":
		# 0.24 (playtest: "always says tended one day ago, even if I did it a minute ago"): how
		# long ago to the hour, and above all whether it wants it now or when it next will.
		var since: int = world.time - int(crop.get("tended", world.time))
		var left: float = float(due_at(world, defs, crop) - world.time) / Clock.DAY
		var ago := "just now" if since < Clock.HOUR else ("%d hours ago" % (since / Clock.HOUR)) if since < Clock.DAY else ("%s ago" % _days(float(since) / Clock.DAY))
		var state := "It needs tending now, or it grows slowly and yields less." if left <= 0.0 \
				else "It wants tending today." if left <= 1.0 \
				else "No need yet: it will want it in %s." % _days(left - 1.0)
		var rain := (" The rain watered it today." if rained_on_today(world, crop) else " The rain has watered it lately.") if watered_by_rain(world, defs, crop) else ""
		var bl: String = Lazy.l("res://sim/systems/blight.gd").words(crop)   # 0.50
		return "%s, tended %s.%s %s%s" % [_cap(name), ago, rain, state, (" " + _cap(bl) + ".") if bl != "" else ""]
	var bits := []
	var neglect: int = int(crop.get("neglect", 0))
	var seed_back := 0
	var soil: float = Lazy.l("res://sim/systems/soil.gd").factor(defs, f, String(crop.get("id", "")))   # 0.70
	for y in cd.get("yields", []):
		bits.append(defs.count_words(String(y.item), maxi(1, int(_yield_x(defs, e, d, cd, y, neglect, soil) * (Seeds.yield_mult(defs, crop) if String(y.item) != String(cd.get("seed", "")) else 1.0)))))
		if String(y.item) == String(cd.get("seed", "")):
			seed_back = maxi(1, int(_yield_x(defs, e, d, cd, y, neglect)))
	var sown := 0
	for sow_id in defs.ids("processes"):
		var pd: Dictionary = defs.get_def("processes", sow_id)
		if String(pd.get("plants", "")) == String(crop.get("id", "")):
			for inp in pd.get("inputs", []):
				if String(inp.item) == String(cd.get("seed", "")):
					sown = int(inp.qty)
	var seed_words := "" if sown <= 0 else (" Well tended: more seed than was sown." if seed_back > sown else " Enough seed to sow it again." if seed_back == sown else " Too neglected to give back the seed it took.")
	var tired := (" The ground is %s." % Lazy.l("res://sim/systems/soil.gd").words(f)) if soil < 0.999 else ""   # 0.70
	return "Brings in about %s%s.%s%s" % [Work.list_words(bits), (", less for %d days of neglect" % neglect) if neglect > 0 else "", seed_words, tired]


## 0.57 (a hook for wildlife that eats crops: herd057's rabbits and deer): a growing crop eaten
## down, `days` of its growth taken back (never below none; a ripe crop stands ripe no longer).
## No draw, no event (the caller tells of it). Returns the days taken.
static func eaten(defs, f: Dictionary, days: float) -> float:
	var crop := crop_of(f)
	if crop.is_empty() or String(crop.get("failed", "")) != "" or days <= 0.0:
		return 0.0
	var was := float(crop.get("progress", 0.0))
	crop.progress = maxf(0.0, was - days)
	return was - float(crop.progress)


# --- the day: growth, frost, rot ----------------------------------------------------------

## Once a day, at the day change (Sim.step) or in the day step (Chronicle.day): every field's
## crop grows, is killed by a frosty day, or rots when left standing ripe too long.
static func day(world, defs) -> void:
	var cold := INF
	var known := false
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own fields only)
	var part: String = Night.part
	var skey: Dictionary = Night.structure_keys(world) if part != "" else NONE
	for s in world.structures:
		var crop := crop_of(s)
		if crop.is_empty() or String(crop.get("failed", "")) != "" or (part != "" and String(skey.get(int(s.id), Night.REST)) != part):
			continue
		var cd: Dictionary = defs.get_def("crops", String(crop.get("id", "")))
		if cd.is_empty():
			continue  # the crop's definition is gone: the field keeps it until the data comes back
		if not known:
			cold = coldest_today(world, defs)
			known = true
		if Lazy.l(SALT).blights(world, Vector2i(int(s.pos[0]), int(s.pos[1]))):   # 0.77: salted ground grows nothing (systems/salt.gd)
			crop.failed = "salt"
			world.record("crop_failed", [s.id], {"crop": crop.id, "field": s.id, "why": "salt"})
			continue
		if cold < float(cd.frost_below_c):
			crop.failed = "frost"
			world.record("crop_failed", [s.id], {"crop": crop.id, "field": s.id, "why": "frost", "c": cold})
			continue
		if cd.has("hollow") and Lazy.l("res://sim/systems/hollow.gd").ash_stands(world, defs, s, String(crop.id)):
			continue   # 0.86: an ash crop grows only while its ground stays hollowed
		var grow: float = cd.grow_days
		var progress: float = crop.get("progress", 0.0)
		if progress >= grow:  # standing ripe: tending no longer matters, time does
			crop.progress = progress + 1.0
			if crop.progress >= grow + float(cd.rots_after_days):
				crop.failed = "rotted"
				world.record("crop_failed", [s.id], {"crop": crop.id, "field": s.id, "why": "rotted"})
			continue
		# 0.31: a wet day waters the field; in a summer drought a field wants tending far
		# oftener, or it counts a day of neglect. 0.45: the rain is a watering of its own
		# (`watered`, RAIN_DAYS without a hand: `due_at`), not a day's grace on the last tending.
		if rains(world, defs):
			crop["watered"] = world.time
		var pace: float = Nature.mult(int(crop.get("sown", 0)) + int(s.id), 4, Nature.GROW)   # 0.99 (nature_jitter): fields sown together ripen a day or two apart
		if world.time > due_at(world, defs, crop):
			crop.progress = roundf((progress + 0.5 * pace) * 1000.0) / 1000.0   # (a thousandth: the save's floats come back the same)
			crop.neglect = int(crop.get("neglect", 0)) + 1
		else:
			crop.progress = roundf((progress + 1.0 * pace) * 1000.0) / 1000.0
		if crop.progress >= grow:
			world.record("crop_ripe", [s.id], {"crop": crop.id, "field": s.id})
	Lazy.l("res://sim/systems/blight.gd").day(world, defs)   # 0.50: a field of one crop among its like is open to blight
	Lazy.l("res://sim/systems/soil.gd").day(world, defs)   # 0.70: every field's ground comes back a little


## 0.45: rain or a storm today (snow waters nothing: the ground is frozen).
## 0.61: what falls as the day turns (Farming.day, Saplings.day and Blight.day run then).
static func rains(world, defs) -> bool:
	return Weather.sky(world, defs) in ["rain", "storm"]


## Today's coldest air temperature: the daily curve's low (Weather.COLDEST_HOUR) with today's swing.
static func coldest_today(world, defs) -> float:
	return Weather.air_temp(world, defs, Clock.day(world.time) * Clock.DAY + int(Weather.COLDEST_HOUR * Clock.HOUR))


# --- the AI ---------------------------------------------------------------------------------

## The farm work most worth doing at home now: {pid, field, score}, or {} when none. A ripe
## crop first, then an empty (or dead) field to sow in season with seed to hand (the pack or
## the home store), then a dead crop to clear, then a crop due its tending.
static func next_job(world, defs, e, home: Rect2i, store, board = null, only := "") -> Dictionary:
	var best := {}
	var fields := fields_in(world, defs, home)
	if fields.is_empty():
		return best
	# 0.43 (systems/claims.gd): a round on a field is one pair of hands; the player's count.
	var b = null if world.skipping else Lazy.l("res://sim/systems/claims.gd").for_choice(world, defs, e, board)
	# 0.49 (speed: the player's homestead has ~30 fields, and the phone spent ~2 ms a think here): who
	# is at which field is worked out only for a field whose job would win (a claimed field's job
	# is none: the same answer), and whether a sowing is in season with seed to hand once for all
	# the fields (`sowable`: the same for each).
	var farming = null
	var sowable := {}
	for f in fields:
		if b != null and int(b.keys.get("field:%d" % int(f.id), 0)) > 0:
			continue
		var job := _unclaimed_job(world, defs, e, f, store, only == "clear", sowable)
		if job.is_empty():
			continue
		if only != "" and job_kind(defs, job, f) != only:   # 0.43: a chore asked for (sow, tend, harvest, clear)
			continue
		if float(job.score) > float(best.get("score", 0.0)):
			if farming == null:
				farming = _farming(world)   # 0.46 (speed): who is at which field, once for all the fields
			if _claimed_by_another(world, e, f, farming):
				continue
			best = job
	if not best.is_empty():
		best["claim"] = "field:%d" % int(best.field)
	return best


## 0.43: a field job as a chore: "sow", "harvest", "clear" (a dead crop pulled up) or "tend".
static func job_kind(defs, job: Dictionary, f: Dictionary) -> String:
	var d: Dictionary = defs.get_def("processes", String(job.get("pid", "")))
	if d.has("plants"):
		return "sow"
	if String(d.get("crop_work", "")) in ["harvest", "clear"]:
		return String(d.crop_work)
	return "clear" if String(crop_of(f).get("failed", "")) != "" else "tend"


## (`clearing`: a chore of clearing asked for, so a dead field is cleared, not sown over.)
static func _field_job(world, defs, e, f: Dictionary, store, clearing := false, farming = null) -> Dictionary:
	if _claimed_by_another(world, e, f, farming):
		return {}
	return _unclaimed_job(world, defs, e, f, store, clearing)


## _field_job without the claim (0.49). `sowable` (pid -> in season with seed to hand), filled
## as asked, is one caller's for several fields.
static func _unclaimed_job(world, defs, e, f: Dictionary, store, clearing := false, sowable = null) -> Dictionary:
	var crop := crop_of(f)
	var dead: bool = not crop.is_empty() and String(crop.get("failed", "")) != ""
	var Soil = Lazy.l("res://sim/systems/soil.gd")
	if sowable == null:
		sowable = {}
	if crop.is_empty() or dead:
		# 0.50 (systems/blight.gd): rotation. 0.70 (systems/soil.gd): the crop is chosen by the
		# field's ground and its last crops (Soil.pick); a tired field rests while the household
		# has another (0.79: manure is gone).
		var last := String(f.get("grew", ""))
		# 0.58: a crop kept to a few fields (flax: `max_fields`) that may be sown now
		# (Textiles.sow_ok: fed for the season, short of it) comes before the food crops. Until
		# 0.58 a sower saw only the seed in the store by their own bed, so flax was sown by
		# whoever slept by the flax seed; with every store at home read, barley's seed would
		# always have come first and no flax would ever be sown.
		if not clearing and Soil.resting(defs, f, _home_fields(world, defs, e, sowable)):
			return _clear_job(defs, f) if dead else {}
		var metas: Array = [] if clearing else _sow_meta(defs)   # 0.79 (speed): [pid, its crop, kept to a few], from the data once
		for m in metas:
			if not m[2]:
				continue
			if _sowable(world, defs, e, store, m[0], sowable) and (last == "" or m[1] != last):
				return {"pid": m[0], "field": int(f.id), "score": SCORE_SOW}
		var ok := []
		for m in metas:
			if m[2]:
				# (a kept-to-a-few crop: sown above when it may be; else only as the last resort, as before 0.70)
				if _sowable(world, defs, e, store, m[0], sowable) and m[1] == last:
					sowable["_last_resort"] = m[0]
				continue
			if _sowable(world, defs, e, store, m[0], sowable):
				ok.append(m[0])
		var lacks := _lacks(sowable)
		if not lacks.has("_heard"):
			lacks["_heard"] = Lazy.l("res://sim/systems/news.gd").blights(world, e)
		var chosen: String = Soil.pick(world, defs, f, ok, _home_of(world, e, sowable), lacks)
		if chosen != "":
			return {"pid": chosen, "field": int(f.id), "score": SCORE_SOW}
		var lr := String(sowable.get("_last_resort", ""))
		sowable.erase("_last_resort")
		if lr != "" and Soil.sow_refusal(world, defs, f, String(defs.get_def("processes", lr).plants)) == "":
			return {"pid": lr, "field": int(f.id), "score": SCORE_SOW}
		return _clear_job(defs, f) if dead else {}
	if defs.get_def("crops", String(crop.id)).is_empty():
		return {}
	if is_ripe(defs, crop):
		return _job(defs, "harvest", f, SCORE_HARVEST)
	if tending_due(world, defs, crop):
		return _job(defs, "tend", f, SCORE_TEND)
	return {}


## 0.70: one caller's answers for several fields (`sowable`, next_job's): a sowing in season with
## seed to hand; the home and its fields; what food the household has none of.
static func _sowable(world, defs, e, store, pid: String, sowable: Dictionary) -> bool:
	var ok = sowable.get(pid)
	if ok == null:
		ok = in_season(world, defs, pid) and ripens_in_time(world, defs, pid) and has_seed(defs, e, store, pid, world) and _sow_ok(world, defs, e, pid)
		sowable[pid] = ok
	return ok


static func _home_of(world, e, sowable: Dictionary) -> Rect2i:
	var h = sowable.get("_home")
	if h == null:
		h = Places.home_area(world, e)
		sowable["_home"] = h
	return h


static func _home_fields(world, defs, e, sowable: Dictionary) -> int:
	var n = sowable.get("_fields")
	if n == null:
		var h := _home_of(world, e, sowable)
		n = fields_in(world, defs, h).size() if h.size != Vector2i.ZERO else 1
		sowable["_fields"] = n
	return n


static func _lacks(sowable: Dictionary) -> Dictionary:
	var l = sowable.get("_lacks")
	if l == null:
		l = {}
		sowable["_lacks"] = l
	return l


## Whether someone else is already seeing to this field: their goal is farming and `act`
## or `tier2_spot` wrote the field into their memory (`ai.farm_field`, saved with them).
## Two housemates then take two fields rather than both fetching seed for one. The player's
## character never claims a field (a successor's old goal must not hold one).
static var _claims_at := [-1, -1]
static var _claims := {}   # field id -> [claimer ids], while skipping (nothing claims a field in the day step)

static func _claimed_by_another(world, e, f: Dictionary, farming = null) -> bool:
	if farming != null and not world.skipping:   # 0.46: the same answer, from _farming (worked out once a choice)
		for cid in farming.get(int(f.id), NO_IDS):
			if cid != e.id:
				return true
		return false
	if world.skipping:   # 0.32+: worked out once a day, not once a field a job a member
		if _claims_at[0] != world.get_instance_id() or _claims_at[1] != world.time:
			_claims = {}
			for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
				var id: int = o.id
				if id != world.pc and o.kind == "person" and o.alive and String(o.ai.get("goal", "")) == "farm":
					var fid := int(o.ai.get("farm_field", -1))
					if not _claims.has(fid):
						_claims[fid] = []
					_claims[fid].append(o.id)
			_claims_at = [world.get_instance_id(), world.time]
		for cid in _claims.get(int(f.id), []):
			if cid != e.id:
				return true
		return false
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		var id: int = o.id
		if o == e or id == world.pc or o.kind != "person" or not o.alive:
			continue
		if String(o.ai.get("goal", "")) == "farm" and int(o.ai.get("farm_field", -1)) == int(f.id):
			return true
	return false


## 0.46: pulling up a dead crop (the data's "clear" work; an older data set's tending did it).
static func _clear_job(defs, f: Dictionary) -> Dictionary:
	var j := _job(defs, "clear", f, SCORE_TEND)
	return j if not j.is_empty() else _job(defs, "tend", f, SCORE_TEND)


## 0.46 (speed: the player's homestead after the century had ~30 fields, and each was checked against
## everyone for a claim, ~20 ms a choice): field id -> the ids of the living (not the player)
## whose goal is farming at it, in id order. `_claimed_by_another` reads it as it would scan.
const NO_IDS := []

static func _farming(world) -> Dictionary:
	var out := {}
	for o in Lazy.l("res://sim/systems/claims.gd").contenders(world):   # 0.55: the living who may be on a job (the rest have no goal)
		if o.id != world.pc and String(o.ai.get("goal", "")) == "farm":
			var fid := int(o.ai.get("farm_field", -1))
			if not out.has(fid):
				out[fid] = []
			out[fid].append(o.id)
	return out


static func _job(defs, work: String, f: Dictionary, score: float) -> Dictionary:
	var pid := process_for(defs, work)
	return {} if pid == "" else {"pid": pid, "field": int(f.id), "score": score}


## The sowing processes, in the data's order.
static var _sow_of := [null, []]   # 0.46: [defs, the list] (the definitions never change under a run)

static func sow_processes(defs) -> Array:
	if is_same(_sow_of[0], defs):
		return _sow_of[1]
	var out := []
	for pid in defs.listed("processes"):
		if defs.get_def("processes", pid).has("plants"):
			out.append(pid)
	_sow_of = [defs, out]
	return out


## 0.79 (speed): each sowing (sow_processes' order) as [pid, the crop it plants, whether that crop
## is kept to a few fields (`max_fields`)], fixed by the data.
static var _sow_meta_of := [null, []]

static func _sow_meta(defs) -> Array:
	if is_same(_sow_meta_of[0], defs):
		return _sow_meta_of[1]
	var out := []
	var dyes := []   # 1.3: a dye crop (its harvest tagged "dye") comes after the other crops kept to a few fields: cloth before colour
	for pid in sow_processes(defs):
		var crop := String(defs.get_def("processes", pid).plants)
		var row := [pid, crop, int(defs.get_def("crops", crop).get("max_fields", 0)) > 0]
		var ys: Array = defs.get_def("crops", crop).get("yields", [])
		if not ys.is_empty() and "dye" in defs.get_def("items", String(ys[0].item)).get("tags", []):
			dyes.append(row)
		else:
			out.append(row)
	out.append_array(dyes)
	_sow_meta_of = [defs, out]
	return out


## The process that does a kind of crop work ("tend", "harvest"), or "".
static func process_for(defs, work: String) -> String:
	if not is_same(_work_of[0], defs):   # 0.49 (speed): by the definitions, once (a scan of every process per field)
		_work_of = [defs, {}]
	var got = _work_of[1].get(work)
	if got != null:
		return got
	var found := ""
	for pid in defs.listed("processes"):
		if String(defs.get_def("processes", pid).get("crop_work", "")) == work:
			found = pid
			break
	_work_of[1][work] = found
	return found

static var _work_of := [null, {}]


## 0.95 (playtest: "Mabel replanted all our fields in autumn and now they'll get killed by frost
## and we won't have any seeds for spring"): a sowing "in season" could still be too late: rye sown
## ten days into summer ripens as winter comes in. Villagers (every tier: next_job, member_day) sow
## only what is likely to ripen before frost: the days until the climate's coldest hour, less
## three-quarters of a day's swing (`day_to_day_c`) and a lean season's chill now (`Years.cold_c`), first falls
## below the crop's `frost_below_c` must be at least its growing days x `RIPEN_SLACK` (a missed
## tending or two). No draw, from the calendar and climate alone: the same answer all day, kept by
## the day and the crop. The player is told, not stopped (`ripen_words`).
const RIPEN_SLACK := 1.15
const SWING_SHARE := 0.75   # of the day-to-day swing: a night colder than this comes one day in eight (the whole swing ruled out rice in spring)
static var _ripen_memo := {}   # "<day>|<crop>|<band>" -> days to the likely first frost (999 none in a year)


static func frost_in_days(world, defs, crop_id: String) -> int:
	var day := Clock.day(world.time)
	var key := "%d|%s|%s" % [day, crop_id, Weather.Climate.band(world)]   # (1.0: and the map's band)
	var got = _ripen_memo.get(key)
	if got != null:
		return got
	if _ripen_memo.size() > 64:
		_ripen_memo.clear()
	var cd: Dictionary = defs.get_def("crops", crop_id)
	var limit := float(cd.get("frost_below_c", -100.0))
	var cal: Dictionary = defs.config.calendar
	var climate: Dictionary = defs.config.climate
	var swing := SWING_SHARE * float(climate.get("day_to_day_c", 0.0))
	var lean := minf(0.0, Lazy.l("res://sim/systems/years.gd").cold_c(world, defs))   # (a lean season's chill, as Weather adds it)
	var temps: Dictionary = Weather.Climate.temperature(world, defs)   # 1.0: the map's band (a cold land's frost comes sooner)
	var out := 999
	for i in range(0, Clock.year_days(cal) + 1):
		var t: int = (day + i) * Clock.DAY + Weather.COLDEST_HOUR_SECONDS
		if Weather.season_range(t, cal, temps).x - swing + lean < limit:
			out = i
			break
	_ripen_memo[key] = out
	return out


static func ripens_in_time(world, defs, pid: String) -> bool:
	var crop := String(defs.get_def("processes", pid).get("plants", ""))
	if crop == "":
		return true
	var cd: Dictionary = defs.get_def("crops", crop)
	return float(frost_in_days(world, defs, crop)) >= float(cd.get("grow_days", 0)) * RIPEN_SLACK


## The player's word on a sowing frost will likely take ("" when there's time).
static func ripen_words(world, defs, pid: String) -> String:
	if ripens_in_time(world, defs, pid):
		return ""
	var crop := String(defs.get_def("processes", pid).get("plants", ""))
	var n := frost_in_days(world, defs, crop)
	return "Too late in the year: frost is likely in about %d days, before it ripens." % n


static func in_season(world, defs, pid: String) -> bool:
	var req: Dictionary = defs.get_def("processes", pid).get("requires", {})
	return not req.has("season") or Clock.season(world.time, defs.config.calendar) in req.season


## 0.54 (systems/textiles.gd): a crop kept to so many fields and sown only while it's short
## (flax: not food); any other, always.
static func _sow_ok(world, defs, e, pid: String) -> bool:
	var crop := String(defs.get_def("processes", pid).get("plants", ""))
	if int(defs.get_def("crops", crop).get("max_fields", 0)) <= 0:
		return true
	return Lazy.l("res://sim/systems/textiles.gd").sow_ok(world, defs, e, crop)


## Enough of the sowing's seed between the pack and the store.
## 0.58: `world` given, every store at home (the seed is kept in the granary: since 0.40 the
## day's tidy moved it there, and sowing looked in the hut by the bed alone).
static func has_seed(defs, e, store, pid: String, world = null) -> bool:
	var home: Rect2i = Places.home_area(world, e) if world != null else Rect2i()
	for inp in defs.get_def("processes", pid).inputs:
		var have := Inventory.count(e.inventory, inp.item)
		if home.size != Vector2i.ZERO:
			have += Places.count_at(world, defs, home, inp.item)
		elif store != null:
			have += Inventory.count(store.storage, inp.item)
		if have < int(inp.qty):
			return false
	return true


static func pack_has_inputs(e, d: Dictionary) -> bool:
	for inp in d.inputs:
		if Inventory.count(e.inventory, inp.item) < int(inp.qty):
			return false
	return true


## The bubble: fetch the seed from the home store if sowing, then work at the field, walking
## to whichever comes first. One step per think; the AI thinks again when it's done.
static func act(world, defs, e, job: Dictionary) -> void:
	var f = field_by_id(world, int(job.get("field", -1)))
	if f == null:
		return
	var pid: String = String(job.get("pid", ""))
	var d: Dictionary = defs.get_def("processes", pid)
	if d.is_empty():
		return
	e.ai["farm_field"] = int(f.id)
	Lazy.l("res://sim/systems/claims.gd").touched(e)   # 0.55: Claims.contenders
	if not d.get("inputs", NO_IDS).is_empty() and not pack_has_inputs(e, d):   # 
		# 0.58: from the store at home holding the seed, the granary first, the nearest
		var shome: Rect2i = Places.home_area(world, e)
		for inp in d.inputs:
			var short: int = int(inp.qty) - Inventory.count(e.inventory, inp.item)
			if short <= 0:
				continue
			var store = Places.store_with(world, defs, shome, String(inp.item), e.pos, Places.store(world, defs, e, shome))
			if store == null:
				return  # the store ran out: next_job won't offer it again
			if not Places.touches(defs, store, e.pos):
				_walk(world, defs, e, Places.beside(world, defs, store, e.pos))
				return
			var cmd := {"type": "take", "item": inp.item, "qty": short, "at": int(store.id)}
			if d.has("plants"):
				cmd["best"] = true   # 1.5: the best seed is sown
			_do(world, defs, e, cmd)
		if not pack_has_inputs(e, d):
			return  # the store ran out: next_job won't offer it again
	if Work.check(world, defs, e, pid).why == "":
		_do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
		return
	var spot := Places.beside(world, defs, f, e.pos)
	if spot.x >= 0 and spot != e.pos:
		_walk(world, defs, e, spot)


## The settlement tier: the seed moves from the store to the pack if sowing; returns the
## tile beside the field to work the hour at (Tiers._work_hour), or (-1, -1).
static func tier2_spot(world, defs, e, job: Dictionary, home: Rect2i) -> Vector2i:
	var f = field_by_id(world, int(job.get("field", -1)))
	if f == null:
		return Vector2i(-1, -1)
	e.ai["farm_field"] = int(f.id)
	Lazy.l("res://sim/systems/claims.gd").touched(e)   # 0.55: Claims.contenders
	var d: Dictionary = defs.get_def("processes", String(job.get("pid", "")))
	if not d.get("inputs", NO_IDS).is_empty():   # the seed
		var store = Places.store(world, defs, e, home)
		for inp in d.inputs:
			var short: int = int(inp.qty) - Inventory.count(e.inventory, inp.item)
			if short > 0 and store != null:
				Places.fetch_at(world, defs, home, String(inp.item), short, e.inventory, store, Inventory.BEST if d.has("plants") else Inventory.LOWEST)   # 0.58: the granary's seed
	return Places.beside(world, defs, f, e.pos)


## The day step (Chronicle._member_day): whole jobs, each its labour in hours, while the
## hours last. Seed comes from the pack then the store; the harvest goes into the store.
## Returns the hours used.
static func member_day(world, defs, e, home: Rect2i, store, hours: float, board = null) -> float:   # (0.49: `board`, tier 3's empty one)
	if fields_in(world, defs, home).is_empty():
		return 0.0  # most homes have no field: nothing to weigh (speed)
	var used := 0.0
	for i in 8:  # each job changes its field, so this converges; a few a day at most
		var job := next_job(world, defs, e, home, store, board)
		if job.is_empty():
			break
		var pid: String = job.pid
		Work.Tools.fetch(world, defs, e, defs.get_def("processes", pid))   # 0.54.2: a hoe or a sickle from the store
		Work.Tools.take_up(defs, e, defs.get_def("processes", pid))
		var labour := labour_hours(defs, e, pid)
		if used + labour > hours:
			break
		var f = field_by_id(world, int(job.field))
		var d: Dictionary = defs.get_def("processes", pid)
		var parts := []   # 1.5: [grade, how many, ...] of the seed used, the best first
		if not d.get("inputs", NO_IDS).is_empty():   # the seed
			var which := Inventory.BEST if d.has("plants") else Inventory.LOWEST
			for inp in d.inputs:
				var want: int = int(inp.qty)
				var took := Inventory.take(e.inventory, inp.item, want, which)
				var got: int = took.qty
				parts.append_array(took.parts)
				if got < want and store != null:
					took = Places.take_at(world, defs, home, String(inp.item), want - got, store, which)   # 0.58: every store at home (the granary's seed)
					got += int(took.qty)
					parts.append_array(took.parts)
				world.ledger_change(inp.item, -got)
		if d.has("plants"):
			_sow(world, e, f, String(d.plants), Seeds.of_parts(parts))
		elif String(d.get("crop_work", "")) in ["tend", "clear"]:
			_tend(world, e, f)
		else:
			# 0.54.2 (found when the stores filled with tools and written plans): the harvest goes to a
			# store at home with room for it (Places.store_for), not only the first: a full first store
			# left a whole harvest in the reaper's pack for good.
			var to = store
			var crop_d: Dictionary = defs.get_def("crops", String(crop_of(f).get("id", "")))
			if store != null and not crop_d.get("yields", []).is_empty():
				var better = Places.store_for(world, defs, e, home, String(crop_d.yields[0].item))
				if better != null:
					to = better
			var into: Array = to.storage if to != null else e.inventory
			var slots: int = defs.get_def("structures", to.type).storage.slots if to != null else 1 << 30
			var made := _harvest(world, defs, e, d, f, into, slots, to, home)
			world.record("made", [e.id], {"process": pid, "made": made})
		Work.Tools.wear_out(world, defs, e, d, 1)   # 1.2 (tools_wear): the hoe or sickle wears with the job, as in the bubble (Work._complete); one draw
		Work.grow_skill(defs, e, d.get("skill", ""), labour)
		if Why.on:   # 1.3 (report_parity, debug builds only): the day step's sowing and tending record no event
			Why.by(world, e, d)
		used += labour
	return used


## Hours one round of a process takes this person now.
static func labour_hours(defs, e, pid: String) -> float:
	var d: Dictionary = defs.get_def("processes", pid)
	return float(d.labour_minutes) * Work.aided(defs, e, d, "labour_mult") / 60.0 / maxf(Needs.work_capacity(defs, e), 0.05)   # 0.54.2: x the tool's pace


# --- saving ---------------------------------------------------------------------------------

## A field's crop from its saved form (Codec): every number typed, so a loaded world is the
## live one bit for bit (progress is a float in halves; the rest whole). {} when the crop's
## definition is gone (reported), and the field comes back bare.
static func load_crop(c, defs, problems: Array) -> Dictionary:
	if not c is Dictionary:
		return {}
	var id: String = defs.resolve("crops", String(c.get("id", "")))
	if id == "":
		problems.append("a crop of %s no longer exists in the data; the field is bare" % c.get("id", "?"))
		return {}
	var out := {"id": id, "sown": int(c.get("sown", 0)), "progress": float(c.get("progress", 0.0)),
			"tended": int(c.get("tended", c.get("sown", 0))), "neglect": int(c.get("neglect", 0)), "failed": String(c.get("failed", ""))}
	if int(c.get("quickened", 0)) > 0:
		out["quickened"] = 1   # 0.42: hurried by a spell once (Magic.quicken_field)
	if c.has("watered"):
		out["watered"] = int(c.watered)   # 0.45: the morning the rain last watered it
	for k in ["blight", "run", "grazed", "sq"]:   # 0.50 (systems/blight.gd): per mille of blight; the crop's run on this ground; 0.57: what rabbits and deer ate (permille, systems/wildlife.gd)
		if int(c.get(k, 0)) > 0:
			out[k] = int(c[k])
	# 0.57: in the save's own order, so a reloaded world saves byte for byte as the one it came
	# from (the live crop gains `grazed` and `watered` in whichever order the days bring them)
	var ordered := {}
	for k in c.keys():
		if out.has(k):
			ordered[k] = out[k]
	for k in out:
		if not ordered.has(k):
			ordered[k] = out[k]
	return ordered


# --- words and commands ---------------------------------------------------------------------

static func _days(n: float) -> String:
	var d := ceili(n - 1e-9)
	return "1 day" if d <= 1 else "%d days" % d


static func _cap(s: String) -> String:
	return s if s.is_empty() else s.substr(0, 1).to_upper() + s.substr(1)


static func _do(world, defs, e, cmd: Dictionary) -> String:
	cmd["who"] = e.id
	cmd["ai"] = true
	return Commands.apply(world, defs, cmd)


static func _walk(world, defs, e, to: Vector2i) -> bool:
	return to.x >= 0 and _do(world, defs, e, {"type": "walk_to", "x": to.x, "y": to.y}) == ""


# --- what the map starts a place with (0.21) ---------------------------------------------------

## The map gives some places fields, and some stores seed. A new world has both from its
## founding (`founding`: only the stores are marked). A world saved before the map had them
## gains them on load, once, the way it gained the pens:
##  - a place with no field standing gets the map's fields for it, where the ground is free;
##  - a store the map stocks with seed, which has none of that seed and has never been
##    seeded (`seeded` on the store, carried by the codec), gets it, through the ledger.
## The player's world predated farming: day 24, a field dug at the homestead, and not a seed
## on the map to sow in it.
static func populate_map(world, defs, founding: bool) -> void:
	var meta: Dictionary = world.map_meta()
	var Livestock = Lazy.l("res://sim/systems/livestock.gd")
	var fields := 0
	if not founding:
		var has_field := {}
		for st in world.structures:
			if is_field(defs, st):
				has_field[String(world.map.place_at(Vector2i(st.pos[0], st.pos[1])).get("id", ""))] = true
		for ms in meta.structures:
			if not is_field(defs, {"type": ms.type}):
				continue
			var pos := Vector2i(ms.pos[0], ms.pos[1])
			var pl: Dictionary = world.map.place_at(pos)
			if pl.is_empty() or not world.place_ids.has(pl.id) or has_field.has(String(pl.id)):
				continue
			if not Livestock._footprint_free(world, defs, ms.type, pos) or Lazy.l("res://sim/systems/dismantle.gd").was_taken_down(world, ms.type, pos):
				continue
			world.add_structure(defs, ms.type, pos, 0.0, false)
			fields += 1
		if fields > 0:
			world.index_structures(defs)
	var seeded := {}
	for ms in meta.get("stores", []):
		var seeds: Array = ms.items.filter(func(it): return _is_seed(defs, String(it.item)))
		if seeds.is_empty():
			continue
		var store = world.structure_at(Vector2i(ms.at[0], ms.at[1]))
		if store == null or not store.has("storage") or bool(store.get("seeded", false)):
			continue
		store["seeded"] = true
		if founding:
			continue
		for it in seeds:
			if Inventory.count(store.storage, String(it.item)) == 0:
				Inventory.add(store.storage, String(it.item), int(it.qty))
				world.ledger_change(String(it.item), int(it.qty))
				seeded[String(it.item)] = int(seeded.get(String(it.item), 0)) + int(it.qty)
	if fields > 0 or not seeded.is_empty():
		world.record("farming_came", [], {"fields": fields, "seed": seeded}, true)


static var _seed_items := {}
static var _seed_defs = null

static func _is_seed(defs, item: String) -> bool:
	if _seed_defs != defs:
		_seed_defs = defs
		_seed_items = {}
		for id in defs.ids("crops"):
			_seed_items[String(defs.get_def("crops", id).get("seed", ""))] = true
	return _seed_items.has(item)


# --- the seed kept (0.46) ----------------------------------------------------------------

## 0.46 (the player, joining the world a century on: "there's a thousand barley seed in the hut
## store"). A tended harvest gives back half as much seed again as was sown, and nothing used
## the rest, so over the years it piled up in the stores. A household keeps a reserve of each
## seed, SEED_SOWINGS sowings of every field it has or would work (SEED_LEAST at least); beyond it,
## at the day's turn it isn't kept as seed: where the crop names `surplus_seed_as` (barley:
## seed corn is grain) it goes into the larder as that, in the same store, else it isn't saved.
## Live (Sim._life_day, a household with someone other than the player in it: a player alone
## keeps what they like) and in the day step. Returns the seed let go.
const SEED_SOWINGS := 2
const SEED_LEAST := 8

static var _seed_sow := {}      # seed item -> [the most a sowing takes, surplus_seed_as]; fixed by the data
static var _seed_sow_defs = null

static func _seed_table(defs) -> Dictionary:
	if _seed_sow_defs != defs:
		_seed_sow_defs = defs
		_seed_sow = {}
		for cid in defs.ids("crops"):
			var cd: Dictionary = defs.get_def("crops", cid)
			var per := 0
			for pid in defs.listed("processes"):
				var d: Dictionary = defs.get_def("processes", pid)
				if String(d.get("plants", "")) == cid:
					for inp in d.inputs:
						if String(inp.item) == String(cd.seed):
							per = maxi(per, int(inp.qty))
			_seed_sow[String(cd.seed)] = [maxi(1, per), String(cd.get("surplus_seed_as", ""))]
	return _seed_sow


## The seed a household keeps back of `item`, for `fields` fields (those at home, or as many
## as it would work, whichever is more: Priorities.fields_wanted), 0 for what isn't seed.
static func seed_reserve(defs, item: String, fields: int) -> int:
	var t: Dictionary = _seed_table(defs)
	if not t.has(item):
		return 0
	return maxi(SEED_LEAST, int(t[item][0]) * fields * SEED_SOWINGS)


static func keep_seed(world, defs, home: Rect2i, members: Array) -> int:
	var t: Dictionary = _seed_table(defs)
	if t.is_empty() or home.size == Vector2i.ZERO:
		return 0
	var stores: Array = Places.stores(world, defs, home)
	if stores.is_empty():
		return 0
	var held := {}
	for s in stores:
		for st in s.storage:
			if t.has(st.item):
				held[st.item] = int(held.get(st.item, 0)) + int(st.qty)
	if held.is_empty():
		return 0
	var fields: int = maxi(fields_in(world, defs, home).size(), Lazy.l("res://sim/systems/priorities.gd").fields_wanted(world, defs, members))
	var let_go := 0
	var items: Array = held.keys()
	items.sort()
	for item in items:
		var over: int = int(held[item]) - seed_reserve(defs, item, fields)
		if over <= 0:
			continue
		var as_item: String = t[item][1]
		var order := stores.duplicate()   # the fullest store gives first
		order.sort_custom(func(a, b):
			var ca := Inventory.count(a.storage, item)
			var cb := Inventory.count(b.storage, item)
			return ca > cb if ca != cb else int(a.id) < int(b.id))
		for s in order:
			if over <= 0:
				break
			var n := mini(over, Inventory.count(s.storage, item))
			if n <= 0:
				continue
			if as_item != "" and not Places.room_for(defs, s, as_item) and Inventory.count(s.storage, item) > n:
				continue   # (no slot for the grain here while the seed's stack stays: the next store)
			Inventory.take(s.storage, item, n)
			world.ledger_change(item, -n)
			if as_item != "":
				Inventory.add(s.storage, as_item, n)
				world.ledger_change(as_item, n)
			over -= n
			let_go += n
	return let_go


## 0.50: what a field grew last, and how many crops of it running (rotation: systems/blight.gd).
static func _grew(defs, f: Dictionary, crop: Dictionary) -> void:
	var was := String(f.get("grew", ""))
	if was != "" and was != String(crop.get("id", "")):
		f["before"] = was   # 0.70 (systems/soil.gd): the crop before the last, for rotation
	Lazy.l("res://sim/systems/blight.gd").grew(defs, f, String(crop.get("id", "")))   # 1.5: a strain fades under another crop
	f["grew"] = String(crop.get("id", ""))
	f["grew_run"] = maxi(1, int(crop.get("run", 1)))
