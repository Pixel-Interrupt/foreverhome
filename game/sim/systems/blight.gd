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
##   same crop within `radius`, field to field, halved every `reach` tiles between the two.
## * **Strains** (1.5, blight_strains; the designer: farm your land too hard and "you get blight that adapts to the conditions... So maybe the blight evolves if it keeps landing on the
##   same crop type, and if it lands on a new crop type it resets"): the blight in a field is of a strain
##   that knows its crop (`strain_of`, and `strain`, the steps it has adapted, on the field itself). Every
##   field of that crop it takes it is a step further on (to `most_steps`), and each step carries it
##   `reach_step` further and `pace_step` faster. It can take a field of another crop only by a sliver
##   (`cross`), and begins there afresh. It stays in the ground when the crop is off: the same crop sown
##   there again may wake it (`wake_per_day`) at the step it had reached; another crop costs it `fade_crop`
##   steps, and each season the ground lies bare (winter apart) one; past nothing it is gone. Seed of one
##   good line on both sides carries it better (`line`, systems/seeds.gd). So wide gaps between fields help
##   only until it has adapted; mixed and rotated crops always do.
## * **Its course**: blight (`blight` on the crop, per mille, carried by load_crop) grows `grows` a
##   day; a tending pulls `tend` out (and a blighted crop wants tending every day: Farming.
##   tending_due, so villagers see to it as to any tending); at 1000 the crop fails ("blight");
##   a harvest yields x(1 - blight/1000).
##
## A homestead's few fields of this and that hardly notice; a village that plants only barley
## year on year eventually gets bitten. What to do: mix the crops, rotate them (villagers sow a
## crop other than the field's last when they have the seed: Farming._unclaimed_job), tend.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const NONE := {}
const ONE := [1, 1]
const SHY := 0.85       # a villager's wish for a crop, x this for the blight of it in the ground and again a step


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
	_rest(world, defs)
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
		var b: int = int(crop.blight) + roundi(float(cfg.grows) * pace(cfg, int(s.get("strain", 0))))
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
		var most := 0.0   # the field it would most likely have come from (1.5: its strain comes with it)
		var from = null
		for o in growing:
			if o == s or absi(int(o.pos[0]) - int(s.pos[0])) > r or absi(int(o.pos[1]) - int(s.pos[1])) > r:
				continue
			about += 1
			var alike: bool = String(o.crop.id) == String(crop.id)
			if alike:
				same += 1
			var sick: int = int(o.crop.get("blight", 0))
			if sick <= 0 or String(o.crop.get("failed", "")) != "":
				continue
			var steps: int = int(o.get("strain", 0))
			var x: float = sick / 1000.0 * pow(0.5, gap(defs, s, o) / reach(cfg, steps)) * pace(cfg, steps)
			x *= 1.0 + float(cfg.line) * mini(int(crop.get("sq", 0)), int(o.crop.get("sq", 0))) / 1000.0 if alike else float(cfg.cross)
			carried += x
			if x > most:
				most = x
				from = o
		var share: float = float(same) / float(about) if about > 0 else 0.0
		var run: int = int(crop.get("run", 1))
		var chance: float = float(cfg.spark_per_day) * share * (1.0 + float(cfg.run_mult) * float(run - 1)) * wet \
				+ float(cfg.spread_per_day) * carried * wet
		var known: bool = String(s.get("strain_of", "")) == String(crop.id)
		if known:   # 1.5: what this ground still holds
			chance += float(cfg.wake_per_day) * pace(cfg, int(s.get("strain", 0))) * wet
		if hollow_on:
			if Hollow.is_ash(defs, String(crop.id)):
				continue   # 0.86: an ash crop takes no blight
			chance += Hollow.blight_add(world, defs, s)   # 0.86: hollowed land blights more
		if chance <= 0.0 or world.rng.randf() >= chance:
			continue
		crop["blight"] = int(cfg.grows)
		var at: int = int(s.get("strain", 0)) if known else 0
		if from != null and String(from.crop.id) == String(crop.id):
			at = maxi(at, mini(int(cfg.most_steps), int(from.get("strain", 0)) + 1))
		s["strain_of"] = String(crop.id)
		s["strain"] = at
		world.record("blighted", [s.id], {"crop": crop.id, "field": s.id, "spread": carried > 0.0, "strain": at})


# --- strains (1.5) ----------------------------------------------------------------------------

## The tiles over which a strain's hold on a field halves.
static func reach(cfg: Dictionary, steps: int) -> float:
	return float(cfg.reach) + float(cfg.reach_step) * steps


## How much faster than a new one a strain grows and carries.
static func pace(cfg: Dictionary, steps: int) -> float:
	return 1.0 + float(cfg.pace_step) * steps


## The tiles between two fields: 0 when they touch.
static func gap(defs, a: Dictionary, b: Dictionary) -> int:
	var fa: Array = defs.get_def("structures", String(a.type)).get("footprint", ONE)
	var fb: Array = defs.get_def("structures", String(b.type)).get("footprint", ONE)
	var dx: int = maxi(int(b.pos[0]) - int(a.pos[0]) - int(fa[0]), int(a.pos[0]) - int(b.pos[0]) - int(fb[0]))
	var dy: int = maxi(int(b.pos[1]) - int(a.pos[1]) - int(fa[1]), int(a.pos[1]) - int(b.pos[1]) - int(fb[1]))
	return maxi(0, maxi(dx, dy))


## A crop has come off a field: a strain that knows another is the weaker for it.
static func grew(defs, f: Dictionary, crop_id: String) -> void:
	if f.has("strain_of") and String(f.strain_of) != crop_id:
		_fade(f, int(defs.config.blight.fade_crop))


static func _fade(f: Dictionary, steps: int) -> void:
	var left: int = int(f.get("strain", 0)) - steps
	if left < 0:
		f.erase("strain_of")
		f.erase("strain")
	else:
		f["strain"] = left


## The first day of a season: what lies in bare ground fades a step (not in winter, when all ground is bare).
static func _rest(world, defs) -> void:
	var cal: Dictionary = defs.config.calendar
	if Clock.day_of_season(world.time, cal) != 1 or Clock.season(world.time, cal) == "winter":
		return
	var Night = Lazy.l("res://sim/systems/night.gd")
	var part: String = Night.part
	var skey: Dictionary = Night.structure_keys(world) if part != "" else NONE
	for s in world.structures:
		if s.has("strain_of") and not s.has("crop") and (part == "" or String(skey.get(int(s.id), Night.REST)) == part):
			_fade(s, 1)


## How little a villager who knows of it wants to sow `crop_id` on `f`: x this (systems/soil.gd, `weigh`).
static func shy(f: Dictionary, crop_id: String) -> float:
	return pow(SHY, 1.0 + int(f.get("strain", 0))) if String(f.get("strain_of", "")) == crop_id else 1.0


## What the ground holds, for the screen: "" for nothing.
static func ground_words(defs, f: Dictionary) -> String:
	if not f.has("strain_of"):
		return ""
	var name: String = String(defs.get_def("crops", String(f.strain_of)).get("label", f.strain_of)).to_lower()
	return "The ground holds %s blight%s. Sow something else here until it dies out." % [name, jumps(int(f.get("strain", 0)))]


## How far it gets across bare ground, in words.
static func jumps(steps: int) -> String:
	return "" if steps <= 0 else (" that can jump %d tile%s" % [steps, "" if steps == 1 else "s"])


## Words for the screen: "" when the crop is clean.
static func words(crop: Dictionary) -> String:
	var b: int = int(crop.get("blight", 0))
	if b <= 0:
		return ""
	var how := "a touch of blight" if b < 250 else ("blight spreading through it" if b < 600 else "badly blighted")
	return "%s (about %d%% of it lost): tend it daily to pull the sick plants" % [how, roundi(b / 10.0)]
