extends RefCounted
## World <-> its saved form (docs/SAVE_FORMAT.md). The same document is the save file
## and, with the definitions added, the export.
##
## Rules that keep it exact and deterministic:
##  - floats are rounded to 9 decimals in the live world and again on load (World.quantize),
##    since Godot's float parsing isn't exact; so a loaded world continues bit for bit;
##  - the RNG seed and state are strings (64-bit ints don't survive JSON's doubles);
##  - collections are arrays sorted by id, never objects whose key order could drive play.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Migrate := preload("res://sim/save/migrate.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Inventory_ := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Livestock := preload("res://sim/systems/livestock.gd")   # slice 5: a world from before the map's pens gains them on load

const FORMAT := "foreverhome-world"


static func utc_now() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"


## The save form. Rounds the world's floats in place first (World.quantize) so that what
## is written and what stays in memory are the same numbers.
## `shared_log`: the event log is copied as a list of the world's own event records, not
## record by record. They are never changed once written (World.record owns them), so a
## reader on another thread is safe, and it is four-fifths of a snapshot's cost: the
## autosave asks for it; exports and everything else get a full copy.
static func to_dict(w: World, defs, game_version: String, shared_log := false) -> Dictionary:
	w.quantize()
	Lazy.l("res://sim/systems/priorities.gd").forget(w)   # 0.99: as a world loaded from this save will (Priorities.forget)
	var ents := []
	for id in w.entity_ids():
		ents.append(w.entities[id].to_dict())
	# 0.47 (speed): the autosave hands the opinions over as a copy of the table (one engine
	# call) and the save's worker lists them (`opinion_rows`, a fifth of a snapshot's time
	# with the player's 3900 opinions); everything else gets the list here.
	var ops = w.opinions.duplicate() if shared_log else opinion_rows(w.opinions)
	var bonds := w.bonds.duplicate(true)
	bonds.sort_custom(func(a, b): return a.id < b.id)
	var out := {
		"format": FORMAT,
		"format_version": Migrate.LATEST,
		"game_version": game_version,
		"keep088": 1,   # 0.88: written by a build with the new keeping times (see `_keeping088`)
		"snare091": 1,   # 0.91: written by a build with snares (see Tools.give_snares)
		"grass093": 1,   # 0.93: written by a build that grassed the empty villages (see Regrass)
		"temple094": 1,   # 0.94: written by a build with 3x3 temples (see Upgrades.grow_old_temples)
		"cairn095": 1,   # 0.95: written by a build whose hidden caches stand as cairns (see Maps.raise_cairns)
		"oak095": 1,   # 0.95: written by a build that gave every map someone who knows Oaksinging (see Oaksong.populate)
		"skills160": 1,   # 1.6: written by a build where everyone has the gathering skills (see SkillSplit.lift)
		"mark096": 1,   # 0.96: written by a build whose burial grounds carry their marker (see Graves.mark_all)
		"sapling110": 1,   # 1.1: written by a build that put forest floor under young trees sung onto forest (see Oaksong.floor_under_saplings)
		"dyed160": 1,   # 1.6: written by a build where clothes are dyed and cloth isn't (see Dyes.retire_cloth)
		"hide160": 1,   # 1.6: written by a build where a cow gives three hides (see Cattle.retire_cowhide)
		"save_seq": w.save_seq,
		"saved_at_utc": utc_now(),
		"data_fingerprint": defs.fingerprint,
		"founded_utc": w.founded_utc,
		"seed": str(w.world_seed),
		"rng_state": str(w.rng.state),
		"clock": {"game_seconds": w.time},
		"next_id": w.next_id,
		"pc": w.pc,
		"homestead": w.homestead,
		"map": map_form(w),
		"structures": w.structures.map(_in_order),
		"weather": w.weather.duplicate(),
		"plans": w.plans.duplicate(true),
		"place_ids": w.place_ids.duplicate(),
		"people_placed": w.people_placed,
		"ledger": w.ledger.duplicate(),
		"passer": w.passer.duplicate(),
		"lineage": w.lineage.duplicate(true),
		"pending": w.pending.duplicate(true),
		"far": w.far.duplicate(true),
		"depleted": _depleted_list(w),
		"entities": ents,
		"opinions": ops,
		"bonds": bonds,
		"events": w.events.duplicate(not shared_log),
		"homestead_history": w.homestead_history.duplicate(not shared_log),
		"obituaries": _obituaries(w, shared_log),
	}
	var paths: Dictionary = Lazy.l("res://sim/systems/paths.gd").save_form(w)   # 0.53: paths laid and worn, and footfall (left out with none)
	if not paths.is_empty():
		out["paths"] = paths
	place_form(w, out)
	return out


## 0.79 (format 17, systems/atlas.gd): where the map lies on the cylinder, and when it was frozen
## (a frozen map's own file). A world of one map (the tools' and checks') writes neither.
static func place_form(w: World, out: Dictionary) -> void:
	if w.cell != "":
		out["cell"] = w.cell
	if w.frozen_at >= 0:
		out["frozen_at"] = w.frozen_at


## 0.47 (speed: with the player's 5000 history records and 77 obituaries after the century these two
## copies were over half an autosave's 110-150 ms on the dev PC, a stall every time the d-pad was
## let go): the autosave shares the homestead's history records as it does the event log's
## (World.record makes each one, and nothing changes it after: a rename puts a new record in
## its place), and every obituary but the last (Combat._note_slayer adds the slayer to the
## newest one, straight after the death that wrote it; nothing else touches one).
static func _obituaries(w: World, shared_log: bool) -> Array:
	if not shared_log or w.obituaries.is_empty():
		return w.obituaries.duplicate(true)
	var out: Array = w.obituaries.duplicate(false)
	out[-1] = out[-1].duplicate(true)
	return out


## The opinions as the save form lists them: [from, to, regard], in key order.
static func opinion_rows(opinions: Dictionary) -> Array:
	var ops := []
	var pairs := opinions.keys()
	pairs.sort()
	for k: Vector2i in pairs:
		ops.append([k.x, k.y, opinions[k]])
	return ops


## 0.47: the order `from_dict` builds a structure's keys in. A structure is written in it, so a
## world and its reload write the same form whatever order its keys were set in live (a key
## set later, `condition` or `kept`, would otherwise land after the others).
const STRUCTURE_KEYS := ["id", "type", "pos", "fuel", "storage", "crop", "seeded", "kept", "missing", "alms_at",
		"keep_until", "searched", "brood", "hen", "cold", "rumoured", "axis", "span", "guests", "share_food",
		"share_water", "of", "raised", "poisoned", "condition", "left", "was", "mice", "grew", "grew_run", "before", "soil", "planted", "by", "tended", "watered", "neglect", "pitched_by", "pitched", "laid", "fire", "burned", "god", "face", "owner", "taken_from", "stoked", "wild", "bare", "opened", "sprung", "snared", "place", "hung", "maps", "char", "ox", "strain_of", "strain", "salv", "heat", "soot"]

static func _in_order(s: Dictionary) -> Dictionary:
	var out := {}
	for k in STRUCTURE_KEYS:
		if s.has(k):
			out[k] = s[k].duplicate(true) if (s[k] is Dictionary or s[k] is Array) else s[k]
	if out.size() != s.size():
		for k in s:
			if not out.has(k):
				out[k] = s[k].duplicate(true) if (s[k] is Dictionary or s[k] is Array) else s[k]
	return out


## The map as the save names it: the data's map by id; 0.56 (format 15): a map made for this
## world from its seed carries itself (`made`: systems/mapgen.gd's save form, made once and
## never changed after, so it is shared, not copied).
static func map_form(w: World) -> Dictionary:
	var out := {"id": w.map_id, "tile_changes": []}
	if not w.map_made.is_empty():
		out["made"] = w.map_made
	return out


static func to_json(d: Dictionary, indent := "") -> String:
	return JSON.stringify(d, indent, false, true)  # keep our key order; full float precision


## {"world": World or null, "error": "", "problems": [...]}. Expects a migrated document.
static func from_dict(d: Dictionary, defs) -> Dictionary:
	var out := {"world": null, "error": "", "problems": []}
	for key in ["save_seq", "seed", "rng_state", "clock", "next_id", "pc", "homestead", "map", "weather", "plans", "depleted", "place_ids", "people_placed", "ledger", "passer", "lineage", "pending", "far",
			"structures", "entities", "opinions", "bonds", "events", "homestead_history", "obituaries"]:
		if not d.has(key):
			out.error = "the world file is missing \"%s\"" % key
			return out
	if not d.has("hide160"):   # 1.6 (cowhide_gone): a cowhide in a world from before is three hides, before anything is read
		Lazy.l("res://sim/systems/cattle.gd").retire_cowhide(d)
	if not d.has("dyed160"):   # 1.6 (dye_the_garment): dyed cloth in a world from before is plain cloth and its dye
		Lazy.l("res://sim/systems/dyes.gd").retire_cloth(d)
	var retired: Dictionary = Livestock.retire079(d)   # 0.79: manure, mucking out and care taken out of an older world first
	var unbuilt: Dictionary = Lazy.l("res://sim/systems/worship.gd").retire_chapels(d)   # 0.87: the chapel is gone: every one, and every plan for one
	for item in unbuilt:
		retired[item] = int(retired.get(item, 0)) + int(unbuilt[item])
	var w := World.new()
	w.save_seq = int(d.save_seq)
	w.founded_utc = d.get("founded_utc", "")
	w.world_seed = String(d.seed).to_int()
	w.rng.seed = w.world_seed
	w.rng.state = String(d.rng_state).to_int()
	w.time = int(d.clock.game_seconds)
	w.weather = {"day": int(d.weather.day), "offset": float(d.weather.offset)}
	if d.weather.has("sky"):   # 0.31: the day's sky and the dry spell (older saves: a fair day)
		w.weather["sky"] = String(d.weather.sky)
		w.weather["dry"] = int(d.weather.get("dry", 0))
	w.next_id = int(d.next_id)
	w.pc = int(d.pc)
	w.homestead = int(d.homestead)
	if d.map.has("made") and d.map.made is Dictionary:   # 0.56: a map made from the world's seed, kept in the save
		var got: Dictionary = Lazy.l("res://sim/systems/mapgen.gd").from_save(defs, d.map.made)
		if got.has("error"):
			out.error = "the world's own map can't be read: %s" % got.error
			return out
		if not got.src.meta.has("silver"):   # 0.97: an older made map gets its silver veins once, by the rule a map made today follows (systems/mint.gd)
			Lazy.l("res://sim/systems/mint.gd").stamp_made(defs, got)
		w.attach(defs, String(d.map.id), got.src)
		w.map_made = got.made
	elif not defs.maps.has(d.map.id):
		out.error = "the world is on a map (\"%s\") this version of the game doesn't have" % d.map.id
		return out
	else:
		w.attach(defs, d.map.id)
	w._defs = defs  # newcomers arriving later get their HP from the config (World.add)
	if d.structures == null:
		w.lay_out_structures(defs)
	else:
		for s in d.structures:
			var t: String = defs.resolve("structures", s.type)
			if t == "":
				out.problems.append("a %s no longer exists in the data" % s.type)
				continue
			var st := {"id": int(s.id), "type": t, "pos": [int(s.pos[0]), int(s.pos[1])]}
			var sd: Dictionary = defs.get_def("structures", t)
			if sd.has("burns"):
				st["fuel"] = float(s.get("fuel", defs.config.start.fire_fuel_hours))
			if sd.has("storage"):
				st["storage"] = _stacks(s.get("storage", []), defs, out.problems)
			if s.has("crop"):  # slice 4: a field's crop rides on the structure (no format bump)
				var crop := Farming.load_crop(s.crop, defs, out.problems)
				if not crop.is_empty():
					st["crop"] = crop
			if s.has("seeded"):  # 0.21: this store has had the seed the map gives it (no format bump)
				st["seeded"] = bool(s.seeded)
			if s.has("kept"):  # 0.22: what outsiders have left in this store ("<id>:<item>" -> qty)
				var kept := {}
				for k in s.kept:
					kept[String(k)] = int(s.kept[k])
				st["kept"] = kept
			if s.has("missing"):  # 0.22: stolen unseen, to be found at the day's turn
				st["missing"] = Entity._whole(s.missing)
			if s.has("alms_at"):  # 0.24: when this store was last sent food by another village
				st["alms_at"] = int(s.alms_at)
			if s.has("keep_until"):  # 0.31+: a keep spell cast over this store
				st["keep_until"] = int(s.keep_until)
			if s.has("searched"):  # 0.34: how many times a ruin has been searched
				st["searched"] = int(s.searched)
			for k in ["brood", "hen", "cold"]:  # 0.38 playtest: a nest's clutch (hours sat), the hen sitting, hours left cold
				if s.has(k):
					st[k] = int(s[k])
			if s.has("rumoured"):  # slices 4/5: when word of this store last reached the player (once a day)
				st["rumoured"] = int(s.rumoured)
			if s.has("axis"):  # 0.44: which way a bridge section runs ("x" east-west, "y" north-south), and its span
				st["axis"] = String(s.axis)
			if s.has("span"):
				st["span"] = int(s.span)
			for k in ["guests", "share_food", "share_water"]:   # 0.45: hospitality (systems/hospitality.gd), last
				if s.has(k):
					st[k] = int(s[k])
			if s.has("of"):  # 0.45: who lies under a grave marker (systems/graves.gd)
				st["of"] = int(s.of)
			if s.has("raised"):  # 0.46: when it was raised in place to its better kind (systems/upgrades.gd)
				st["raised"] = int(s.raised)
			if s.has("poisoned"):  # 0.46: a store or well poisoned (systems/poison.gd)
				st["poisoned"] = Entity._whole(s.poisoned)
			if s.has("condition"):  # 0.47: per mille, how it stands (systems/wear.gd; none: sound)
				st["condition"] = int(s.condition)
			if s.has("left"):  # 0.47: what a fallen building still holds under its rubble
				st["left"] = _stacks(s.left, defs, out.problems)
			if s.has("was"):  # 0.47: what a ruin was before it fell
				st["was"] = String(s.was)
			if s.has("salv"):  # 1.5: the stone already picked out of a ruin (systems/stone.gd)
				st["salv"] = int(s.salv)
			if s.has("mice"):  # 0.50: per mille, the mice in a store (systems/vermin.gd)
				st["mice"] = int(s.mice)
			if s.has("grew"):  # 0.50: what a field grew last, and how many of it running (systems/blight.gd)
				st["grew"] = String(s.grew)
				st["grew_run"] = int(s.get("grew_run", 1))
			if s.has("before"):  # 0.70: the crop before the last (systems/soil.gd: rotation)
				st["before"] = String(s.before)
			if s.has("soil"):  # 0.70: the field's heart, per mille (absent: full)
				st["soil"] = int(s.soil)
			for k in ["pitched_by", "pitched"]:   # 0.62: who pitched a tent, and when (systems/tents.gd)
				if s.has(k):
					st[k] = int(s[k])
			for k in ["planted", "by", "tended", "watered", "neglect"]:   # 0.54: a young tree or bush: when it went in, and who planted it (systems/saplings.gd); 0.54.1: when it was last tended, rained on, and its days of neglect
				if s.has(k):
					st[k] = int(s[k])
			if s.has("laid"):   # 0.68: when hemp was laid in the water to ret (systems/hemp.gd; `by`: whose it is)
				st["laid"] = int(s.laid)
			if s.has("fire"):   # 0.77: on fire (systems/burning.gd): heat, how far burnt, who set it, when, caught
				var fd: Dictionary = s.fire
				st["fire"] = {"h": float(fd.get("h", 0.0)), "b": float(fd.get("b", 0.0)), "by": int(fd.get("by", -1)), "t": int(fd.get("t", 0)), "c": int(fd.get("c", 0))}
			if s.has("burned"):   # 0.77: a ruin a fire left (raised again by a rebuild)
				st["burned"] = int(s.burned)
			if s.has("god"):   # 0.81: a shrine's god (systems/gods.gd)
				st["god"] = String(s.god)
			if s.has("face") and s.face is Array and s.face.size() == 2:   # 0.82: the way a moored longship lies (systems/rafts.gd)
				st["face"] = [int(s.face[0]), int(s.face[1])]
			for k in ["owner", "taken_from"]:   # 0.88: whose a boat is, and whose it was before it was taken (systems/rafts.gd)
				if s.has(k):
					st[k] = int(s[k]) if k == "owner" and bool(sd.get("chest", false)) else String(s[k])   # (0.99: a chest's owner is a person's id, systems/chest.gd)
			if s.has("ox"):   # 1.5: the cow an oxcart is hitched to (systems/oxcarts.gd)
				st["ox"] = int(s.ox)
			if s.has("strain_of"):   # 1.5: the crop a blight in this ground knows, and how far it has adapted (systems/blight.gd)
				st["strain_of"] = String(s.strain_of)
				st["strain"] = int(s.get("strain", 0))
			if s.has("stoked"):   # 0.91.1: a forge at full burn until then (systems/fire.gd: banked after)
				st["stoked"] = int(s.stoked)
			if s.has("sprung"):   # 0.96 (systems/snares.gd): a snare sprung ("rabbit", "fox", "spoiled", "broke"), and when it caught
				st["sprung"] = String(s.sprung)
			if s.has("snared"):
				st["snared"] = int(s.snared)
			for k in ["wild", "bare", "opened"]:   # 0.95 (systems/wilding.gd): a young planting come up by itself; the day a field nobody's went bare; (maps.gd) a cairn opened
				if s.has(k):
					st[k] = int(s[k])
			if s.has("place"):   # 0.96 (systems/graves.gd): whose burial ground a marker marks
				st["place"] = String(s.place)
			if s.has("hung"):   # 1.3 (systems/dyes.gd): wall hangings on a dwelling's wall
				st["hung"] = int(s.hung)
			if s.has("maps"):   # 1.3 (systems/cartography.gd): the maps posted on a watchtower (one map key)
				st["maps"] = String(s.maps)
			if int(s.get("heat", 0)) > 0:   # 1.5 (systems/smelter_heat.gd): how long a smelter has warmed, seconds
				st["heat"] = int(s.heat)
			if s.get("soot") is Array and s.soot.size() == 2:   # 1.6 (systems/imprint.gd): how sooty the ground about a smelter is, and its burning since the day's turn
				st["soot"] = [int(s.soot[0]), int(s.soot[1])]
			if s.has("char") and s.char is Dictionary:   # 1.3 (systems/charring.gd): a smelter charring: seconds into its round, made so far, who set it going
				st["char"] = {"t": int(s.char.get("t", 0)), "n": int(s.char.get("n", 0)), "by": int(s.char.get("by", -1))}
				if s.char.has("on") or int(s.char.get("by", -1)) == int(d.get("pc", -2)):   # 1.3.2: the player's switch, which stays on (one they set going before then too)
					st["char"]["on"] = 1
				if s.char.has("idle"):   # 1.3.2: on, and waiting for wood
					st["char"]["idle"] = 1
			w.structures.append(st)
		w.index_structures(defs)
	for pl in d.plans:
		var t: String = defs.resolve("structures", pl.type)
		if t == "":
			out.problems.append("a plan for a %s no longer exists in the data" % pl.type)
			continue
		var delivered := {}
		for item in pl.delivered:
			delivered[item] = int(pl.delivered[item])
		var plan := {"id": int(pl.id), "type": t, "pos": [int(pl.pos[0]), int(pl.pos[1])], "delivered": delivered, "labour": float(pl.labour)}
		if pl.has("axis"):  # 0.44: a bridge section: its way, its span (the first section's id), the home it was laid for
			plan["axis"] = String(pl.axis)
		if pl.has("span"):
			plan["span"] = int(pl.span)
		if pl.has("home"):
			plan["home"] = String(pl.home)
		if pl.has("of"):  # 0.45: a grave being raised over someone (systems/graves.gd)
			plan["of"] = int(pl.of)
		if pl.has("on"):  # 0.46: an upgrade: the structure it is raised over, and what that was (systems/upgrades.gd)
			plan["on"] = int(pl.on)
		if pl.has("from"):
			plan["from"] = String(pl.from)
		if pl.has("god"):   # 0.81: a shrine's god (systems/gods.gd)
			plan["god"] = String(pl.god)
		if pl.has("regrave"):   # 0.97: a burial ground's move: the place, the block it will take (systems/graves.gd)
			plan["regrave"] = String(pl.regrave)
			if pl.get("gat") is Array and pl.gat.size() == 2:
				plan["gat"] = [int(pl.gat[0]), int(pl.gat[1])]
		if pl.get("hands") is Dictionary:   # 0.84: who put what into it, whole numbers (Building.hand; Kindness.built_for)
			var hands := {}
			for k in pl.hands:
				var h = pl.hands[k]
				if h is Array and h.size() == 2:
					hands[str(int(k))] = [int(h[0]), int(h[1])]
			if not hands.is_empty():
				plan["hands"] = hands
		for k in ["by", "waits", "offer_by"]:  # 0.86: who laid it, the day it was first found waiting on what can't be had (systems/supply.gd), who came to offer a hand with it (systems/offers.gd)
			if pl.has(k):
				plan[k] = int(pl[k])
		for k in ["mend", "clear", "hours", "rebuild", "trees", "g_cols", "g_rows", "proj"]:  # (1.0: proj, a village project's plan: systems/projects.gd)  # (0.97: g_cols, g_rows, a burial ground's move's block)  # (0.91.1: trees, the minutes of clearing the ground under it: systems/building.gd)  # (0.77: rebuild, a burned building raised again) 0.47: a mend or a clearing laid over a structure (systems/wear.gd)
			if pl.has(k):
				plan[k] = int(pl[k])
		# 0.86: the keys in the order they were saved in (the order they were set in play: `by` when it was
		# laid, `hands`, `waits` and `offer_by` as they came), so a world saved and loaded saves the same
		var ordered := {}
		for k in pl:
			if plan.has(k):
				ordered[k] = plan[k]
		for k in plan:
			if not ordered.has(k):
				ordered[k] = plan[k]
		w.plans.append(ordered)
	for dp in d.depleted:
		if not w.depleted.has(dp[2]):
			w.depleted[dp[2]] = {}
		w.depleted[dp[2]][Vector2i(int(dp[0]), int(dp[1]))] = int(dp[3])
	for ed in d.entities:
		var e := Entity.new()
		e.load_dict(ed, defs, out.problems)
		w.entities[e.id] = e
	for o in d.opinions:
		w.opinions[Vector2i(int(o[0]), int(o[1]))] = float(o[2])
	for b in d.bonds:
		var t: String = defs.resolve("bonds", b.type)
		if t == "":
			out.problems.append("a %s bond no longer exists in the data" % b.type)
			continue
		var bond: Dictionary = b.duplicate(true)
		bond.type = t
		for k in ["id", "a", "b", "since"]:
			bond[k] = int(bond[k])
		bond.state = whole_numbers(bond.state)
		w.bonds.append(bond)
		w.touch_bonds()
	Lazy.l("res://sim/systems/paths.gd").load_form(w, defs, d.get("paths", {}), out.problems)   # 0.53: optional (older worlds: no paths, no footfall)
	w.events = _events(d.events)
	w.homestead_history = _events(d.homestead_history)
	w.obituaries = whole_numbers(d.obituaries)   # 0.45: ids and times come back whole (a reload wrote "41.0")
	if not w.entities.has(w.pc) or not w.entities.has(w.homestead):
		out.error = "the world file has no player character or first place"
		return out
	var dissolved: int = Lazy.l("res://sim/systems/groups.gd").dissolve_companies(w)  # 0.79: companies are gone (before anything reads a group's kind): one saved is dissolved, quietly (members keep their homes)
	if dissolved > 0:
		print("groups: %d company(ies) dissolved" % dissolved)
	for k in d.place_ids:
		w.place_ids[k] = int(d.place_ids[k])
	Lazy.l("res://sim/systems/exodus.gd").restore_places(w)   # 0.52: the villages this world founded go back on its map
	if _older_than(String(d.get("game_version", "")), 0, 87):
		Lazy.l("res://sim/systems/strikeout.gd").populate_herds(w)   # 0.87: a founded village's herd from its old home (a world saved before it: a reload since changes nothing)
	var gv := String(d.get("game_version", ""))
	if not d.has("keep088") and gv.get_slice(".", 0).is_valid_int() and _older_than(gv, 0, 88):   # (a save from a build before 0.88: one a newer build wrote, the checks' round trips too, has `keep088`)
		_keeping088(w, defs)   # 0.88: preserved food keeps its share of the time it had left
	Lazy.l("res://sim/systems/places.gd").grow_areas(w, defs)   # 0.72: every place's area grown over what is built about it (an old world's too)
	Lazy.l("res://sim/systems/known.gd").populate(w)   # 0.72: the household's book of the villages, begun from what the player has heard
	var book_was: int = Lazy.l("res://sim/systems/known.gd").retrofit(w)   # 0.94: a character who came before this had the one before's book: their own now, once
	if book_was >= 0:
		print("known: the book of villages is the player's own now (the one before's kept aside)")
	w.people_placed = d.people_placed
	if d.ledger == null:  # a world from before the ledger: it starts from what exists
		w.ledger = Invariants.count_items(w)
	else:
		for k in d.ledger:
			w.ledger[k] = int(d.ledger[k])
	for item in retired:   # 0.79: what was taken out above leaves the ledger as discarded
		w.ledger_change(String(item), -int(retired[item]))
	w.passer = Entity._whole(d.passer)
	w.lineage = Entity._whole(d.lineage)
	w.pending = Entity._whole(d.pending)
	w.far = Entity._whole(d.far)
	w.cell = String(d.get("cell", ""))   # 0.79: format 17 (an older world is given its cell by Migrate, and its atlas by Store)
	w.frozen_at = int(d.get("frozen_at", -1))
	if not w.people_placed:
		w.populate(defs)  # a world from before people: they arrive now
	w.populate_new_places(defs)  # a place the map gained since the save (the hermitage) arrives too
	Livestock.populate_map(w, defs, false)  # and the pen (with its animals) a place gained since the save (slice 5), once
	var roamed: int = Livestock.free_roamers(w, defs)  # 0.68: a cat held in a pen is let out about the home (none to do once done)
	if roamed > 0:
		print("livestock: %d kept animal(s) that roam let out of a pen" % roamed)
	Lazy.l("res://sim/systems/farming.gd").populate_map(w, defs, false)  # and the fields and the seed the map gives a place (0.21), once
	Lazy.l("res://sim/systems/preserve.gd").populate_map(w, defs)  # and the drying racks (0.28), once
	Lazy.l("res://sim/systems/ruins.gd").populate_map(w, defs)  # and the ruins in the wilds (0.34), once
	Lazy.l("res://sim/systems/feral.gd").populate(w, defs)  # and the feral herds out on the land (0.48), once
	Lazy.l("res://sim/systems/work.gd").reapply_worked(w, defs)  # 0.35: quarried rock is rubble
	Lazy.l("res://sim/systems/paths.gd").clear_under(w, defs)  # 0.57: a laid path over trees has the ground under it cleared (none to do once done)
	if not d.has("sapling110"):   # 1.1 (after the worked ground is put back): young trees sung onto forest before 0.97 get forest floor under them, once a land
		var floored: int = Lazy.l("res://sim/systems/oaksong.gd").floor_under_saplings(w, defs)
		if floored > 0:
			print("saplings %s: forest floor under %d young tree(s)" % [String(d.get("cell", "")), floored])
	if not d.has("grass093") and gv.get_slice(".", 0).is_valid_int() and _older_than(gv, 0, 93):   # (as keep088: a land's world saved before 0.93, once)
		var grassed: Array = Lazy.l("res://sim/systems/regrass.gd").grass_empty(w, defs)   # 0.93: the empty villages' brown ground to grass
		if not grassed.is_empty():
			print("regrass %s: %s" % [String(d.get("cell", "")), Lazy.l("res://sim/systems/work.gd").list_words(grassed.map(func(g): return "%s %d tiles" % [g[1], g[2]]))])
	for cow in Lazy.l("res://sim/systems/oxcarts.gd").give_back(w, defs):   # 1.5 (harnessed_strays): a cow lost out of a cart's shafts comes back to them, once
		print("oxcarts: a cow of %s's back in the shafts (%d)" % cow)
	if not d.has("temple094"):   # (a save from a build with 2x2 temples: one this build wrote has `temple094`)
		var grown: int = Lazy.l("res://sim/systems/upgrades.gd").grow_old_temples(w, defs)   # 0.94: a 2x2 temple grows to 3x3 in place, once
		if grown > 0:
			print("temples: %d grown to 3x3" % grown)
	if not d.has("cairn095"):   # (a save from before the cairns: one this build wrote has `cairn095`)
		var raised: int = Lazy.l("res://sim/systems/maps.gd").raise_cairns(w, defs)   # 0.95: the hidden caches stand as cairns, once
		if raised > 0:
			print("cairns: %d raised over the hidden caches" % raised)
	var gated: int = Lazy.l("res://sim/systems/gates.gd").on_load(w, defs)   # 0.95: walls block walking: gates where they cross roads and paths and in their gaps, once
	if gated > 0:
		print("gates %s: %d set where walls cross roads and paths, and in their gaps" % [String(d.get("cell", "")), gated])
	var shed: int = Lazy.l("res://sim/systems/far.gd").shed_on_load(w, defs)   # 0.95: a far trader loaded past their carry limit leaves the rest behind (none to do once done)
	if shed > 0:
		print("traders: %d unit(s) over the carry limit left behind" % shed)
	var claimed: int = Lazy.l("res://sim/systems/flags.gd").claim(w)   # 0.94: a flag from before is the character's who placed it, once
	if claimed > 0:
		print("flags: %d flag(s) given to the characters who placed them" % claimed)
	Lazy.l("res://sim/systems/plans.gd").populate_map(w, defs)  # and the plans the map's people know, and the planned buildings it gives a place (0.35), once
	Lazy.l("res://sim/systems/magic.gd").populate_map(w, defs)  # and the spells the map's people have learned since (magic2: knit, ward)
	Lazy.l("res://sim/systems/knowledge.gd").on_load(w, defs)  # 0.68: a world from before knows what its people have been doing (defaults, history, roles), once
	var hued: int = Lazy.l("res://sim/systems/knowledge.gd").by_colour(w, defs)   # 1.6 (dyes_by_colour): whoever knew a dye recipe knows its colour, once
	if hued > 0:
		print("recipes: %d who knew a dye recipe know its colour" % hued)
	Lazy.l("res://sim/systems/remedies.gd").on_load(w, defs)  # 0.89: an older world's salve-makers know the healing draught, once
	Lazy.l("res://sim/systems/tools.gd").populate(w, defs, false)  # 0.54.2: a smith's household from before tool tiers gets a stone pickaxe, once (after the map's skills)
	if not d.has("oak095"):   # 0.95 (after the map's people are given the skills the map lists): every map someone who knows Oaksinging, once a map (each land's world is loaded through here)
		var taught: int = Lazy.l("res://sim/systems/oaksong.gd").populate(w, defs)
		if taught >= 0:
			print("oaksinging %s: taught to %s" % [String(d.get("cell", "")), w.entities[taught].name])
	if not d.has("snare091") and gv.get_slice(".", 0).is_valid_int() and _older_than(gv, 0, 91):   # (as keep088: a save from a build before 0.91)
		Lazy.l("res://sim/systems/tools.gd").give_snares(w, defs)   # 0.91: who has hunted small game keeps on with a snare
	Lazy.l("res://sim/systems/calligraphy.gd").convert_old(w, defs)  # 0.68: the old per-building writings are plans in ink (used up when read)
	Lazy.l("res://sim/systems/calligraphy.gd").populate(w, defs, false)  # 0.68: a few villages leaning to trade, magic or faith have a scribe, once
	Lazy.l("res://sim/systems/dyes.gd").populate(w, defs, false)  # 1.3: the weaving villages learn the dye vat and the dyeing, and get dye seed, once
	if gv.get_slice(".", 0).is_valid_int() and (_older_than(gv, 1, 3) or gv == "1.3.0"):   # (as snare091: a land's world saved before 1.3.1, once)
		for got in Lazy.l("res://sim/systems/knowledge.gd").give_handaxe(w, defs):   # 1.3.1: a smith in each village knows the handaxe, new in 1.3
			print("recipes: %s of %s knows how to forge a handaxe" % got)
	Lazy.l("res://sim/systems/mercantile.gd").populate(w, defs, false)  # 1.3 (warehouse_upgrade): the traders learn the warehouse's plan, once
	var sown: Array = Lazy.l("res://sim/systems/soil.gd").populate(w, defs, false)  # 0.70: every village's store gets the new crops' seed, once
	if not sown.is_empty():
		print("soil: the new crops' seed given out (%d stacks)" % sown.size())
	Lazy.l("res://sim/systems/graves.gd").populate_map(w, defs)  # 0.48: a burial ground that ran into its village is moved out of it, the dead with it, once
	if not d.has("skills160"):   # 1.6 (after the map's people are given the skills the map lists): the gathering skills, split out, once
		var split: int = Lazy.l("res://sim/systems/skill_split.gd").lift(w, defs)
		if split > 0:
			print("skills %s: %d people given the gathering skills" % [String(d.get("cell", "")), split])
	if not d.has("mark096"):   # 0.96 (a save from before the markers: one this build wrote has `mark096`): every burial ground's marker on its middle, once
		var marked: int = Lazy.l("res://sim/systems/graves.gd").mark_all(w, defs)
		if marked > 0:
			print("graves %s: %d burial ground marker(s) set" % [String(d.get("cell", "")), marked])
	Lazy.l("res://sim/systems/groups.gd").end_empty(w, defs)  # guard0832: a band with nobody living left ends (it waited for midnight before)
	Lazy.l("res://sim/systems/settling.gd").recover(w, defs)  # 0.56: a trader partner who went home before 0.56 (and was forgotten) is put back beyond the map, once
	Lazy.l("res://sim/systems/fights.gd").recover(w)  # 0.57: fights in the log not written down (nobody landed a blow on a person: the player's wolves), once
	Lazy.l("res://sim/systems/repute.gd").recover(w, defs)  # 0.59: what people are known for, read once from the deeds the log still holds
	Lazy.l("res://sim/systems/legacy.gd").recover(w, defs)  # 0.98: life's marks (systems/legacy.gd), read once from the deeds the log still holds
	Lazy.l("res://sim/systems/repute.gd").rescale_teachers(w, defs)  # 0.68: teaching names earned under the old, low bar are halved, once
	Lazy.l("res://sim/systems/nature.gd").on_load(w, defs)  # 0.54.2: a player whose traits were only drawn has them cleared, once (they are earned now)
	for c in Lazy.l("res://sim/systems/couples.gd").populate(w, defs, false):  # 0.70: a village with no couple is given one, once
		print("couples: %s %s %s" % [c.place, c.how, c.who])
	Lazy.l("res://sim/systems/peoples.gd").sync_all(w, defs)  # format 14: each person's people's need rates are what the data says now
	Lazy.l("res://sim/systems/aims.gd").sync_all(w, defs)  # 0.76: the boons of what each has reached, as the data says now
	var faiths: int = Lazy.l("res://sim/systems/gods.gd").populate(w, defs)  # 0.81: everyone of an older world takes up a faith (or none), once, by the same rules as anyone new
	if faiths > 0:
		print("gods: %d took up a faith (or none)" % faiths)
	var casters: int = Lazy.l("res://sim/systems/magic.gd").seed_xp(w, defs)  # 0.82: an older world's casters start with XP from their magic level, once
	if casters > 0:
		print("spellcraft: %d caster(s) given their spells' XP" % casters)
	Lazy.l("res://sim/systems/magic.gd").wear_old_failures(w, defs)  # 0.94: a failed experiment's price wears off a season from load
	var home_kids: int = Lazy.l("res://sim/systems/children.gd").retrofit(w, defs)  # 0.84: the children raised away come home to grow up there
	if home_kids > 0:
		print("children: %d raised away now at home" % home_kids)
	var renamed: Array = Lazy.l("res://sim/systems/names.gd").make_unique(w, defs)  # 0.46: the living each their own name, once
	if not renamed.is_empty():
		print("names: %d of the living renamed (%s)" % [renamed.size(), ", ".join(renamed.map(func(r): return "%s -> %s" % [r[0], r[1]]))])
	# 0.51: every place is a village with a name: an older world's unnamed one is given one, once
	# (0.97: in its culture's style, by a hash: no draw; a placeholder name, "the homestead", too),
	# and every place's name is put on the map's labels.
	for nm in Lazy.l("res://sim/systems/villages.gd").name_places(w, defs):
		w.record("place_named", [int(w.place_ids[nm[0]])], {"place": nm[0], "from": nm[1], "to": nm[2]}, true)
	Lazy.l("res://sim/systems/tongues.gd").assign(w, defs)  # 0.93: each village the culture its name fits best, once (nobody renamed)
	var bands_ended: int = Lazy.l("res://sim/systems/groups.gd").repair_bonds(w, defs)   # 1.1 (band_orphan_lookup): bands of one left by orders that seemed to do nothing, and bonds to bands left on another map
	if bands_ended > 0:
		print("groups: %d stray band(s) ended" % bands_ended)
	var trimmed: int = Lazy.l("res://sim/systems/history.gd").trim(w)  # 0.82: the history keeps only the main points; an older world's rest goes, once (after every migration that reads it)
	if trimmed > 0:
		print("history: %d entries that are no longer kept taken out" % trimmed)
	w.quantize()
	for id in w.entity_ids():  # anyone off the map, or stranded somewhere unwalkable, goes to the spawn
		var e = w.entities[id]
		var afloat: bool = e.pos != null and (e.ai.has("raft") or e.ai.has("crew")) and w.map.has_tag(e.pos, "water")   # 0.62: aboard a raft on the water (systems/rafts.gd; 0.77: or one of its crew)
		if e.ai.get("raft") is Dictionary and e.ai.raft.has("storage"):   # 0.77: a longship's hold, its stacks as a store's
			e.ai.raft["storage"] = _stacks(e.ai.raft.storage, defs, out.problems)
		if (e.kind == "person" or (e.kind == "child" and e.alive)) and (e.pos == null or not (w.map.walkable(e.pos) or afloat)) and (e.alive or not e.ai.has("grave")) and not e.ai.has("left"):   # (0.45: the buried stay in their graves; 0.52: and those gone to the city stay gone)
			e.pos = w.map.spawn
			e.action = null
		# 0.58: work on a process the data no longer has (keep_rite, the rite that is a spell now)
		# is dropped, as is an hour of it kept away from the player
		# (0.79: and feeding, which is no work any more: Livestock.is_feed)
		if e.action is Dictionary and String(e.action.get("type", "")) == "work" and (not defs.has("processes", String(e.action.get("process", ""))) \
				or Livestock.is_feed(defs.get_def("processes", String(e.action.get("process", ""))))):
			e.action = null
		if e.t2 is Dictionary and e.t2.get("work") is Dictionary and (not defs.has("processes", String(e.t2.work.get("process", ""))) \
				or Livestock.is_feed(defs.get_def("processes", String(e.t2.work.get("process", ""))))):
			e.t2.erase("work")
	w.ways_live = true   # 1.5 (systems/ways.gd)
	out.world = w
	return out


## JSON reads every number as a float. In free-form data (event data, bond state) the
## convention is that whole numbers are ints, so they come back as ints.
static func whole_numbers(v):
	if v is float and v == floorf(v) and absf(v) < 9.0e15:
		return int(v)
	if v is Array:
		return v.map(whole_numbers)
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = whole_numbers(v[k])
		return out
	return v


static func _events(list: Array) -> Array:
	var out := []
	for ev in list:
		var e: Dictionary = ev.duplicate(true)
		e.t = int(e.t)
		var who := []
		for id in e.who:
			who.append(int(id))
		e.who = who
		e.data = whole_numbers(e.data)
		out.append(e)
	return out


static func _depleted_list(w) -> Array:
	var out := []
	var pids: Array = w.depleted.keys()
	pids.sort()
	for pid in pids:
		var tiles: Array = w.depleted[pid].keys()
		tiles.sort()
		for p: Vector2i in tiles:
			out.append([p.x, p.y, pid, w.depleted[pid][p]])
	return out


static func _stacks(list: Array, defs, problems: Array) -> Array:
	var out := []
	for s in list:
		var item: String = defs.resolve("items", s.item)
		if item == "":
			problems.append("%d %s in storage no longer exist" % [int(s.qty), s.item])
			continue
		var stack := {"item": item, "qty": int(s.qty), "spoil": float(s.spoil) if defs.get_def("items", item).has("spoilage") or float(defs.get_def("items", item).get("breaks_in_use", 0.0)) > 0.0 else 0.0}   # 0.89: what keeps (remedies, since) carries no spoil: an older stack's is set to 0 (1.3 wear_on_card: a tool's is its wear)
		if int(s.get("q", 0)) > 0:  # format 13: a grade on made gear (absent = plain)
			stack["q"] = int(s.q)
		var en: Dictionary = Inventory_.en_form(s.get("en"), defs)   # format 16: an enchantment on it (systems/enchant.gd)
		if not en.is_empty():
			stack["en"] = en
		if s.get("plan") is String and String(s.plan) != "":   # 0.68: what a written plan teaches (systems/calligraphy.gd; a word, no format change)
			stack["plan"] = String(s.plan)
		out.append(stack)
	return out


## 0.88 (playtest: "6 years in game is way too long"): salted and smoked food keep as long as they really
## would, so a stack laid by under the old times would rot at its first tick (5 of 8 smoked fish stacks
## on a frozen map of the designer's world). A world (or frozen map) saved before 0.88 has each such
## stack moved to the same share of its new keeping time as it had used of the old: half-way through
## stays half-way through. Once (every save since carries `keep088`). Ties and cost: spoilage's own stacks; one
## pass over the packs and stores at load, on an old save only.
const KEEPING_WAS_088 := {"salted_meat": 8640.0, "salted_fish": 8640.0, "smoked_meat": 3600.0, "smoked_fish": 2880.0}

static func _keeping088(w: World, defs) -> void:
	var lists := []
	for id in w.entities:
		lists.append(w.entities[id].inventory)
	for s in w.structures:
		if s.has("storage"):
			lists.append(s.storage)
	for stacks in lists:
		for st in stacks:
			var was: float = float(KEEPING_WAS_088.get(String(st.item), 0.0))
			if was <= 0.0 or not defs.has("items", String(st.item)):
				continue
			var now := float(defs.get_def("items", String(st.item)).get("spoilage", {}).get("fresh_for_hours", was))
			if now < was:
				st.spoil = float(st.get("spoil", 0.0)) * now / was


## 0.87: whether a save's game version ("0.86.0") is older than major.minor ("" is older).
static func _older_than(v: String, major: int, minor: int) -> bool:
	var bits := v.split(".")
	if bits.size() < 2 or not bits[0].is_valid_int() or not bits[1].is_valid_int():
		return true
	return int(bits[0]) < major or (int(bits[0]) == major and int(bits[1]) < minor)
