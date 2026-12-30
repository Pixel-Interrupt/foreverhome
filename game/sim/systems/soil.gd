extends RefCounted
## 0.70 (crops; the designer's decisions: "crop rotation / soil: fields lose fertility under one
## crop; rotate or rest", and "make sure villagers do crop rotation"; 0.79: manure is gone, so rest
## and rotation are the only ways back). A field's
## heart, per mille, kept on the field structure as `soil` (absent: full, 1000; whole numbers, no
## format bump). Rates in data/config/soil.json (section `soil`); each crop's `soil_draw` and
## `soil_hunger` in data/crops.
##
##  - **Worn** (`harvested`, from Farming._harvest): a harvest takes the crop's `soil_draw`, and
##    more for the same crop again: x(1 + `same_mult` x the crops of it running before this one,
##    to `same_most`). A crop that dies takes nothing.
##  - **Rested** (`day`, from Farming.day: live at the day's turn in every tier, and the day step):
##    every field gets back a share of what it lacks of full heart, `recover_bare` while bare (or
##    its crop dead), `recover_growing` under a crop. So a field's heart settles where what it
##    gives back meets what is taken: rotated, about nine tenths; one crop year on year, about half.
##  - **Felt** (`factor`): a harvest's food is x(1 - `soil_hunger` x what the ground lacks). Rye
##    minds tired ground little, cabbage a lot. The seed back is the tending's, not the soil's.
##  - **A paddy** (`paddy`): a field with water (a stream, a mere, reeds, a ford) touching it. A
##    crop marked `paddy` (rice) is sown only there (Farming._why).
##
## Villagers (parity: the same rules, the player's choice is the player's own) choose what to sow
## by `pick`: each crop in season with seed to hand, weighed by the food it gives x how this
## ground would feel to it x the field's last crops (the crop grown last at `same_weight` a run,
## the one before at `before_weight`) x `lack_weight` for a food the household has none of at
## home (the needs' variety) x `spread_weight` for each field at home already under it. They leave a field to rest below `rest_below` when the household has
## another. All of it goes through
## Farming.next_job, so the bubble, the hourly tier, tier 3 and the day step choose alike.

const HEARD := 0.75     # 1.5: a villager's wish for a crop they have heard blight took nearby, x this
const Lazy := preload("res://sim/core/lazy.gd")

const FULL := 1000
const NONE := {}
const MARK := "crops070"       # homestead entity ai key: the new crops' seed given out, once a world


static func cfg(defs) -> Dictionary:
	return defs.config.get("soil", NONE)


static func level(f: Dictionary) -> int:
	return int(f.get("soil", FULL))


static func _put(f: Dictionary, v: int) -> void:
	if v >= FULL:
		f.erase("soil")
	else:
		f["soil"] = v


## What a crop's harvest feels of the ground: 1 on full heart, less as it tires.
static func factor(defs, f: Dictionary, crop_id: String) -> float:
	var h := float(defs.get_def("crops", crop_id).get("soil_hunger", 0.0))
	return 1.0 - h * (1.0 - float(level(f)) / float(FULL))


## What a harvest of `crop_id` takes, the `run`th of it running on this ground (1: after another crop).
static func draw(defs, crop_id: String, run: int) -> int:
	var c := cfg(defs)
	var d := float(defs.get_def("crops", crop_id).get("soil_draw", 0))
	var again := mini(maxi(0, run - 1), int(c.get("same_most", 0)))
	return roundi(d * (1.0 + float(c.get("same_mult", 0.0)) * float(again)))


## The crop's harvest has come in: the ground gives what it took.
static func harvested(defs, f: Dictionary, crop: Dictionary) -> void:
	var id := String(crop.get("id", ""))
	_put(f, maxi(int(cfg(defs).get("least", 0)), level(f) - draw(defs, id, maxi(1, int(crop.get("run", 1))))))


## Once a day (Farming.day): every field gets back a share of what it lacks.
static func day(world, defs) -> void:
	var c := cfg(defs)
	if c.is_empty():
		return
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own fields only)
	var part: String = Night.part
	var skey: Dictionary = Night.structure_keys(world) if part != "" else NONE
	var bare := float(c.recover_bare)
	var growing := float(c.recover_growing)
	for s in world.structures:
		var lvl: int = int(s.get("soil", FULL))
		if lvl >= FULL or not Farming.is_field(defs, s) or (part != "" and String(skey.get(int(s.id), Night.REST)) != part):
			continue
		var crop: Dictionary = s.get("crop", NONE)
		var rate := growing if not crop.is_empty() and String(crop.get("failed", "")) == "" else bare
		_put(s, mini(FULL, lvl + maxi(1, ceili(float(FULL - lvl) * rate))))


# --- paddies ---------------------------------------------------------------------------------

## Whether water (a stream, a mere, reeds, a ford) touches the field: its ring of tiles, corners too.
static func paddy(world, defs, f: Dictionary) -> bool:
	var fp: Array = defs.get_def("structures", String(f.type)).get("footprint", [1, 1])
	var x0 := int(f.pos[0])
	var y0 := int(f.pos[1])
	var w := int(fp[0])
	var h := int(fp[1])
	for y in range(y0 - 1, y0 + h + 1):
		for x in range(x0 - 1, x0 + w + 1):
			if x >= x0 and x < x0 + w and y >= y0 and y < y0 + h:
				continue
			var p := Vector2i(x, y)
			if world.map.in_bounds(p) and world.map.has_tag(p, "water"):
				return true
	return false


## Why this crop can't be sown in this field ("" if it can): a paddy crop off a paddy.
static func sow_refusal(world, defs, f: Dictionary, crop_id: String) -> String:
	if bool(defs.get_def("crops", crop_id).get("paddy", false)) and not paddy(world, defs, f):
		return "%s wants a paddy: a field with water touching it." % String(defs.get_def("crops", crop_id).get("label", crop_id))
	return Lazy.l("res://sim/systems/hollow.gd").sow_refusal(world, defs, f, crop_id)   # 0.86: an ash crop takes only in hollowed ground


## Whether a household would dig its next field as a paddy: it holds a paddy crop's seed at
## home and none of its fields is one (Priorities.site_for).
static func wants_paddy(world, defs, home: Rect2i) -> bool:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var any := false
	for cid in defs.ids("crops"):
		var cd: Dictionary = defs.get_def("crops", cid)
		if bool(cd.get("paddy", false)) and Places.count_at(world, defs, home, String(cd.seed)) > 0:
			any = true
			break
	if not any:
		return false
	for f in Lazy.l("res://sim/systems/farming.gd").fields_in(world, defs, home):
		if paddy(world, defs, f):
			return false
	return true


# --- choosing what to sow ----------------------------------------------------------------------

static var _food_of := [null, {}]   # [defs, crop -> the food a harvest gives at full heart, and its main yield]

static func _food(defs, crop_id: String) -> Array:
	if not is_same(_food_of[0], defs):
		_food_of = [defs, {}]
	var got = _food_of[1].get(crop_id)
	if got != null:
		return got
	var cd: Dictionary = defs.get_def("crops", crop_id)
	var food := 0.0
	var main := ""
	for y in cd.get("yields", []):
		if String(y.item) == String(cd.get("seed", "")):
			continue
		if main == "":
			main = String(y.item)
		food += float(y.qty) * float(defs.get_def("items", String(y.item)).get("properties", NONE).get("nutrition", 0.0))
	got = [maxf(food, 1.0), main]
	_food_of[1][crop_id] = got
	return got


## How a villager weighs sowing `crop_id` on this field (see the file's head).
static func weigh(world, defs, f: Dictionary, crop_id: String, home: Rect2i, lacks: Dictionary) -> float:
	var c := cfg(defs)
	var fd: Array = _food(defs, crop_id)
	var w: float = float(fd[0]) * factor(defs, f, crop_id)
	if String(f.get("grew", "")) == crop_id:
		w *= pow(float(c.get("same_weight", 1.0)), float(maxi(1, int(f.get("grew_run", 1)))))
	elif String(f.get("before", "")) == crop_id:
		w *= float(c.get("before_weight", 1.0))
	if home.size != Vector2i.ZERO:   # fields at home already under it: spread the crops (blight finds a crop among its like)
		var under = lacks.get("_under")
		if under == null:
			under = {}
			for o in Lazy.l("res://sim/systems/farming.gd").fields_in(world, defs, home):
				var oc: Dictionary = o.get("crop", NONE)
				if not oc.is_empty() and String(oc.get("failed", "")) == "":
					under[String(oc.id)] = int(under.get(String(oc.id), 0)) + 1
			lacks["_under"] = under
		w *= pow(float(c.get("spread_weight", 1.0)), float(int(under.get(crop_id, 0))))
	if f.has("strain_of"):   # 1.5: a blight in this ground that knows the crop
		w *= Lazy.l("res://sim/systems/blight.gd").shy(f, crop_id)
	if lacks.get("_heard", NONE).has(crop_id):   # 1.5: word of blight in it near home
		w *= HEARD
	var item := String(fd[1])
	if item != "" and home.size != Vector2i.ZERO:
		var lack = lacks.get(item)
		if lack == null:
			lack = Lazy.l("res://sim/systems/places.gd").count_at(world, defs, home, item) <= 0
			lacks[item] = lack
		if lack:
			w *= float(c.get("lack_weight", 1.0))
	return w


## Of the sowings `pids` (in season, seed to hand: the caller's list, in the data's order), the one
## a villager would choose for this field, or "". A paddy crop only on a paddy. Ties: the data's order.
static func pick(world, defs, f: Dictionary, pids: Array, home: Rect2i, lacks: Dictionary) -> String:
	var best := ""
	var bw := -1.0
	for pid in pids:
		var crop := String(defs.get_def("processes", pid).get("plants", ""))
		if sow_refusal(world, defs, f, crop) != "":
			continue
		var w := weigh(world, defs, f, crop, home, lacks)
		if w > bw + 1e-9:
			bw = w
			best = pid
	return best


## Whether villagers leave this field to rest this season: tired past `rest_below`, and the
## household has another field at home.
static func resting(defs, f: Dictionary, fields_at_home: int) -> bool:
	return fields_at_home >= 2 and level(f) < int(cfg(defs).get("rest_below", 0))


# --- words -------------------------------------------------------------------------------------

## The ground in a word or two and its heart as a %: "good heart (100%)", "tired (62%)".
static func words(f: Dictionary) -> String:
	var l := level(f)
	var w := "good heart" if l >= 900 else ("fair" if l >= 700 else ("tired" if l >= 450 else "worn out"))
	return "%s (%d%%)" % [w, roundi(l / 10.0)]


# --- the seed for the new crops (once a world) -------------------------------------------------

## Every map place with a store gets the config's seeds it has none of, once a world (stamped
## `crops070` on the homestead entity): at founding (World.found) and on an older world's first
## load (Codec.from_dict). A paddy crop's seed only where water is within reach of the place's
## fields (its area, 4 tiles out). Through the ledger; no draw on the world's rng. Returns
## [[place, item, qty]...] given.
static func populate(world, defs, _founding := false) -> Array:
	var given := []
	var hs = world.entities.get(world.homestead)
	if hs == null or hs.ai.has(MARK) or cfg(defs).is_empty():
		return given
	hs.ai[MARK] = 1
	var Places = Lazy.l("res://sim/systems/places.gd")
	var Inventory = Lazy.l("res://sim/systems/inventory.gd")
	var ids: Array = world.place_ids.keys()
	ids.sort()
	for pid in ids:
		var area: Rect2i = Places.area(world, String(pid))
		if area.size == Vector2i.ZERO:
			continue
		var store = Places.store(world, defs, null, area)
		if store == null:
			continue
		var wet := -1
		for st in cfg(defs).get("seed", []):
			var item := String(st.item)
			if not defs.has("items", item) or Places.count_at(world, defs, area, item) > 0:
				continue
			if _paddy_seed(defs, item):
				if wet < 0:
					wet = 1 if _water_near(world, area.grow(4)) else 0
				if wet == 0:
					continue
			var into = Places.store_for(world, defs, null, area, item)
			if into == null:
				into = store
			Inventory.add(into.storage, item, int(st.qty))
			world.ledger_change(item, int(st.qty))
			given.append([String(pid), item, int(st.qty)])
	return given


static func _paddy_seed(defs, item: String) -> bool:
	for cid in defs.ids("crops"):
		var cd: Dictionary = defs.get_def("crops", cid)
		if String(cd.get("seed", "")) == item:
			return bool(cd.get("paddy", false))
	return false


static func _water_near(world, r: Rect2i) -> bool:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			if world.map.in_bounds(p) and world.map.has_tag(p, "water"):
				return true
	return false
