extends RefCounted
## 0.50: fields planted all to one crop are open to blight. Once a day (Farming.day: live, every
## tier, and the day step), for every growing crop, as a continuous function of the land (config
## `blight`, data/config/plague.json):
##
## * **A first case**: a field's daily chance `spark_per_day` x the share of the growing fields
##   within `radius` that grow the same crop (a lone field, or one among others' crops, hardly
##   ever) x (1 + `run_mult` x the crops of it this ground has run: rotation resists) x `wet` on a
##   rainy day.
## * **Spread**: `spread_per_day` x the blight (per mille / 1000) of each blighted field of the
##   same crop within `radius`, field to field.
## * **Its course**: blight (`blight` on the crop, per mille, carried by load_crop) grows `grows` a
##   day; a tending pulls `tend` out (and a blighted crop wants tending every day: Farming.
##   tending_due, so villagers see to it as to any tending); at 1000 the crop fails ("blight");
##   a harvest yields x(1 - blight/1000).
##
## A homestead's few fields of this and that hardly notice; a village that plants only barley
## year on year eventually gets bitten. What to do: mix the crops, rotate them (villagers sow a
## crop other than the field's last when they have the seed: Farming._unclaimed_job), tend.

const Lazy := preload("res://sim/core/lazy.gd")
const NONE := {}


static func tended(world, crop: Dictionary) -> void:
	if int(crop.get("blight", 0)) <= 0 or world._defs == null:
		return
	var b: int = int(crop.blight) - int(world._defs.config.blight.tend)
	if b <= 0:
		crop.erase("blight")
	else:
		crop["blight"] = b


static func day(world, defs) -> void:
	var cfg: Dictionary = defs.config.blight
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var growing := []
	for s in world.structures:
		var crop: Dictionary = s.get("crop", NONE)
		if crop.is_empty() or String(crop.get("failed", "")) != "":
			continue
		var cd: Dictionary = defs.get_def("crops", String(crop.get("id", "")))
		if cd.is_empty() or Farming.is_ripe(defs, crop):
			continue
		growing.append(s)
	if growing.is_empty():
		return
	var r: int = int(cfg.radius)
	var Hollow = Lazy.l("res://sim/systems/hollow.gd")
	var hollow_on: bool = Hollow.any(world)
	var wet: float = float(cfg.wet) if Farming.rains(world, defs) else 1.0
	# the course first (so a field blighted today starts tomorrow), then who catches it
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own fields; their neighbours read as they stand)
	var part: String = Night.part
	var skey: Dictionary = Night.structure_keys(world) if part != "" else NONE
	for s in growing:
		var crop: Dictionary = s.crop
		if int(crop.get("blight", 0)) <= 0 or (part != "" and String(skey.get(int(s.id), Night.REST)) != part):
			continue
		var b: int = int(crop.blight) + int(cfg.grows)
		if b >= 1000:
			crop.erase("blight")
			crop.failed = "blight"
			world.record("crop_failed", [s.id], {"crop": crop.id, "field": s.id, "why": "blight"})
		else:
			crop["blight"] = b
	for s in growing:
		var crop: Dictionary = s.crop
		if String(crop.get("failed", "")) != "" or int(crop.get("blight", 0)) > 0 or (part != "" and String(skey.get(int(s.id), Night.REST)) != part):
			continue
		var same := 0
		var about := 0
		var carried := 0.0
		for o in growing:
			if o == s or absi(int(o.pos[0]) - int(s.pos[0])) > r or absi(int(o.pos[1]) - int(s.pos[1])) > r:
				continue
			about += 1
			if String(o.crop.id) == String(crop.id):
				same += 1
				carried += float(o.crop.get("blight", 0)) / 1000.0 if String(o.crop.get("failed", "")) == "" else 0.0
		var share: float = float(same) / float(about) if about > 0 else 0.0
		var run: int = int(crop.get("run", 1))
		var chance: float = float(cfg.spark_per_day) * share * (1.0 + float(cfg.run_mult) * float(run - 1)) * wet \
				+ float(cfg.spread_per_day) * carried * wet
		if hollow_on:
			if Hollow.is_ash(defs, String(crop.id)):
				continue   # 0.86: an ash crop takes no blight
			chance += Hollow.blight_add(world, defs, s)   # 0.86: hollowed land blights more
		if chance <= 0.0 or world.rng.randf() >= chance:
			continue
		crop["blight"] = int(cfg.grows)
		world.record("blighted", [s.id], {"crop": crop.id, "field": s.id, "spread": carried > 0.0})


## Words for the screen: "" when the crop is clean.
static func words(crop: Dictionary) -> String:
	var b: int = int(crop.get("blight", 0))
	if b <= 0:
		return ""
	var how := "a touch of blight" if b < 250 else ("blight spreading through it" if b < 600 else "badly blighted")
	return "%s (about %d%% of it lost): tend it daily to pull the sick plants" % [how, roundi(b / 10.0)]
