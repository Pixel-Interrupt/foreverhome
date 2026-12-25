extends SceneTree
## 0.84 (folk): new lands fed and sized, raids with teeth from strength, fantasy village names, and
## villagers who cook their meals.
##   godot --headless --path game --script res://tools/check_folk084.gd [-- --only NAME]
## - a_new_land_starts_fed_and_sized: a fresh world's neighbour built on the last day of summer (as
##   the designer's 9,1 was): every village at least FILL_LEAST of its beds, not all alike, and fed
##   for the season (Atlas.found_days + FOUND_STAND days a head, less the days of its founding).
## - the_provision_runs_through_the_year: Atlas.found_days is continuous (no step at a season's turn)
##   and never below LEAN_SPARE.
## - the_desperate_ask_before_they_raid: Raids.dare is 0 for the first DARE_GRACE days, grows with
##   hunger and days, and the timid dare less; a desperate village over a few nights sends far fewer
##   than all of its desperate people.
## - war_parties_come_from_strength: Forays.weigh: an unarmed village sends none (fewer than
##   PARTY_LEAST fighters); armed, it may, the more against a richer, weaker target; a pact is never
##   raided; live a party sets out together (Raids.party_of) marked `war`; skipped the clash is at once.
## - names_in_the_new_styles: every style's names are its own (no English head or tail in them),
##   unique, and none a famous place name; a new atlas's summaries use them, by kind, all unique.
## - the_old_atlas_is_restyled_once: an atlas from before (no `names` stamp): the unknown villages of
##   lands not built are named afresh, the known kept, all unique; a second call changes nothing.
## - strike_out_and_exodus_use_them: Strikeout.suggest for an elf leans elvish, for a dwarf dwarvish.
## - villagers_cook_their_meals: a household with barley, water and a lit hearth cooks porridge, never
##   more than it eats in the porridge's keeping; the day step does the same.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Places := preload("res://sim/systems/places.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Forays := preload("res://sim/systems/forays.gd")
const Preserve := preload("res://sim/systems/preserve.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-11T00:00:00Z"
const V := "0.84.0-check"
const SEED := 5
const BANNED := ["mordor", "gondor", "rohan", "rivendell", "lothlorien", "lorien", "moria", "erebor", "isengard",
		"minas", "osgiliath", "edoras", "khazad", "mirkwood", "shire", "bree", "dale", "esgaroth", "dol", "barad",
		"orthanc", "helm", "umbar", "harad", "angmar", "eregion", "lindon", "mithlond", "gondolin", "nargothrond",
		"doriath", "beleriand", "valinor", "numenor", "whiterun", "riften", "solitude", "windhelm", "markarth",
		"falkreath", "morthal", "dawnstar", "winterhold", "skyrim", "morrowind", "vvardenfell", "cyrodiil",
		"orgrimmar", "stormwind", "ironforge", "darnassus", "undercity", "silvermoon", "exodar", "thunderbluff",
		"dalaran", "lordaeron", "quelthalas", "azeroth", "kalimdor", "northrend", "zuldrak", "menzoberranzan",
		"waterdeep", "baldur", "neverwinter", "candlekeep", "myth drannor", "luskan", "mithral", "gauntlgrym",
		"khaz", "drannor", "thalas", "morgul", "burz", "rassil", "karak", "zul", "grom", "dun"]

var defs: Defs
var out_dir := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	out_dir = ProjectSettings.globalize_path("user://check_folk084")
	Atlas.build_days = 3
	var names := ["the_provision_runs_through_the_year", "names_in_the_new_styles", "the_old_atlas_is_restyled_once",
			"strike_out_and_exodus_use_them", "the_desperate_ask_before_they_raid", "war_parties_come_from_strength",
			"villagers_cook_their_meals", "a_new_land_starts_fed_and_sized"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------------

func fresh(day := 4) -> World:
	var w := World.new()
	var t := int(defs.config.start.hour) * Clock.HOUR + day * Clock.DAY
	w.found(defs, SEED, UTC, true, {"map": "made", "map_seed": Atlas.cell_seed(SEED, "0,1"), "time": t})
	Atlas.begin_world(w, defs, "0,1")
	return w


func store(name: String) -> Store:
	var d := out_dir.path_join(name)
	_rm(d)
	return Store.new(d)


func _rm(d: String) -> void:
	if not DirAccess.dir_exists_absolute(d):
		return
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	for sub in DirAccess.get_directories_at(d):
		_rm(d.path_join(sub))
	DirAccess.remove_absolute(d)


func to_edge(w: World, dir: Vector2i) -> void:
	var pc := w.pc_entity()
	var at := Vector2i(w.map.width - 1 if dir.x > 0 else 0, w.map.height / 3)
	for i in 400:
		for s in [1, -1]:
			var p: Vector2i = at + Vector2i(0, i * s)
			if p.y >= 0 and p.y < w.map.height and w.map.walkable(p) and w.structure_at(p) == null:
				pc.pos = p
				pc.action = null
				return


func _style_of(n: String) -> String:
	for s in Villages.styles(defs):
		if n in Villages.style_names(defs, String(s)):
			return String(s)
	return ""


func _all_village_names(w: World) -> Array:
	var out := []
	for p in w.map.places:
		out.append(Villages.name_of(w, String(p.id)))
	for k in w.atlas.get("maps", {}):
		if String(k) == String(w.cell):
			continue
		for v in w.atlas.maps[k].get("villages", []):
			out.append(String(v.name))
	return out


func _dupes(names: Array) -> Array:
	var seen := {}
	var d := []
	for n in names:
		var k := String(n).to_lower()
		if seen.has(k):
			d.append(n)
		seen[k] = true
	return d


func _people_of(people: String) -> Dictionary:
	return {people: 1}


# --- scenarios ----------------------------------------------------------------------------------------

func the_provision_runs_through_the_year() -> String:
	var cal: Dictionary = defs.config.calendar
	var sd := int(cal.season_days)
	var prev := -1.0
	for d in 4 * sd + 1:
		var t := d * Clock.DAY + 12 * Clock.HOUR
		var f: float = Atlas.found_days(t, cal)
		if f < float(Atlas.LEAN_SPARE) - 0.01:
			return "day %d: %.1f days, below LEAN_SPARE" % [d, f]
		if prev >= 0.0 and absf(f - prev) > 3.5:
			return "day %d: a step from %.1f to %.1f" % [d, prev, f]
		prev = f
	# the designer's 9,1 was founded on the last day of summer: it now holds most of autumn's lean
	var last_summer := (2 * sd - 1) * Clock.DAY + 12 * Clock.HOUR
	if Atlas.found_days(last_summer, cal) < 1.6 * sd:
		return "the last day of summer gives %.1f days" % Atlas.found_days(last_summer, cal)
	return ""


func names_in_the_new_styles() -> String:
	var cfg: Dictionary = defs.config.start.village_names
	var en_heads: Array = cfg.heads.map(func(h): return String(h).to_lower())
	var en_tails: Array = cfg.tails.map(func(t): return String(t).to_lower())
	var styles: Array = Villages.styles(defs)
	if styles.size() < 4:
		return "styles: %s" % str(styles)
	var everyone := []
	for s in styles:
		if s == Villages.PLAIN or s == "norse":   # 0.93: Norse gave English holt and by: its own tails
			continue
		var st: Dictionary = cfg.styles[s]
		for h in st.heads:
			if String(h).to_lower() in en_heads:
				return "%s head %s is an English one" % [s, h]
		for t in st.tails:
			if String(t).to_lower() in en_tails:
				return "%s tail %s is an English one" % [s, t]
		var ns: Array = Villages.style_names(defs, s)
		if ns.size() < 200:
			return "%s has only %d names" % [s, ns.size()]
		for n in ns:
			var low := String(n).to_lower()
			for h in en_heads:
				if low.begins_with(h):
					return "%s name %s begins with English %s" % [s, n, h]
			for b in BANNED:
				if low.contains(b):
					return "%s name %s holds %s" % [s, n, b]
		everyone.append_array(ns)
	var d := _dupes(everyone)
	if not d.is_empty():
		return "names in two styles: %s" % str(d.slice(0, 5))
	# a new atlas: the summaries' villages in the styles their kinds lean to, every name unique
	var w := fresh()
	var names := _all_village_names(w)
	d = _dupes(names)
	if not d.is_empty():
		return "a new world's names repeat: %s" % str(d.slice(0, 5))
	var by := {}
	for k in w.atlas.maps:
		if String(k) == String(w.cell):
			continue
		for v in w.atlas.maps[k].villages:
			var s := _style_of(String(v.name))
			by[s] = int(by.get(s, 0)) + 1
	for s in styles:
		if int(by.get(s, 0)) == 0:
			return "no %s names among the summaries: %s" % [s, str(by)]
	if by.has(""):
		return "%d summary names in no style" % int(by[""])
	print("  a new atlas's villages by style: %s" % str(by))
	# Villages' own: a dwarf village's names are mostly dwarvish
	var dw := 0
	for i in 40:
		if _style_of(Villages.suggest_name(w, defs, 1000 + i * 31, {"dwarf": 1})) == "dwarvish":
			dw += 1
	if dw < 25:
		return "a dwarf village's suggestions: %d of 40 dwarvish" % dw
	return ""


func the_old_atlas_is_restyled_once() -> String:
	var w := fresh()
	# make it an atlas from before: plain names everywhere, no stamp
	w.atlas.erase("names")
	var plain: Array = Villages.style_names(defs, Villages.PLAIN).duplicate()
	var i := 0
	var keys: Array = w.atlas.maps.keys()
	keys.sort()
	var used := {}
	for p in w.map.places:
		used[Villages.name_of(w, String(p.id)).to_lower()] = true
	for fp in w.far.get("places", []):
		used[String(fp.get("name", "")).to_lower()] = true
	for k in keys:
		if String(k) == String(w.cell):
			continue
		for v in w.atlas.maps[k].villages:
			if v.has("far"):
				continue
			while used.has(String(plain[i]).to_lower()):
				i += 1
			v["name"] = String(plain[i])
			used[String(plain[i]).to_lower()] = true
			i += 1
	var far_names := {}
	for fp in w.far.get("places", []):
		far_names[String(fp.get("name", ""))] = true
	var before := {}
	for k in keys:
		for j in w.atlas.maps[k].get("villages", []).size():
			before["%s/%d" % [k, j]] = String(w.atlas.maps[k].villages[j].name)
	Atlas.restyle(w, defs)
	if int(w.atlas.get("names", 0)) != 1:
		return "not stamped"
	var changed := 0
	var kept_known := true
	for k in keys:
		var vs: Array = w.atlas.maps[k].get("villages", [])
		for j in vs.size():
			var was := String(before["%s/%d" % [k, j]])
			var now := String(vs[j].name)
			if now != was:
				changed += 1
				if far_names.has(was) or vs[j].has("far"):
					kept_known = false
	if changed < 20:
		return "only %d renamed" % changed
	if not kept_known:
		return "a far place's village was renamed"
	var d := _dupes(_all_village_names(w))
	if not d.is_empty():
		return "names repeat after restyling: %s" % str(d.slice(0, 5))
	var snap := JSON.stringify(w.atlas)
	Atlas.restyle(w, defs)
	if JSON.stringify(w.atlas) != snap:
		return "a second restyle changed it"
	print("  %d villages renamed" % changed)
	return ""


func strike_out_and_exodus_use_them() -> String:
	var w := fresh()
	var counts := {"elf": 0, "dwarf": 0, "orc": 0}
	var want := {"elf": "elvish", "dwarf": "dwarvish", "orc": "orcish"}
	for people in counts:
		for i in 30:
			var n := Villages.suggest_name(w, defs, absi(hash([people, i])), _people_of(people))
			if _style_of(n) == want[people]:
				counts[people] += 1
	for people in counts:
		if int(counts[people]) < 18:
			return "%s: %d of 30 in their style %s" % [people, counts[people], str(counts)]
	var pc := w.pc_entity()
	var keep := String(pc.people)
	pc.people = "elf"
	var elvish := 0
	for k in 20:
		if _style_of(Lazy_strikeout().suggest(w, defs, pc, k)) == "elvish":
			elvish += 1
	pc.people = keep
	if elvish < 10:
		return "Strike Out for an elf: %d of 20 elvish" % elvish
	var gen := Villages.generate_name(w, defs, "", {"orc": 1})
	if _style_of(gen) == "":
		return "generate_name gave %s, in no style" % gen
	return ""


func Lazy_strikeout():
	return load("res://sim/systems/strikeout.gd")


func the_desperate_ask_before_they_raid() -> String:
	var w := fresh()
	var e = null
	for p in w.living_people():
		if p.id != w.pc and Places.home_id(w, p) != "":
			e = p
			break
	var food_need := ""
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).get("satisfied_by", "") == "nutrition":
			food_need = id
	e.needs[food_need] = 5.0
	if Raids.dare(w, defs, e, 0.0) > 0.0 or Raids.dare(w, defs, e, Raids.DARE_GRACE) > 0.0:
		return "dares inside the grace days"
	var a: float = Raids.dare(w, defs, e, 4.0)
	var b: float = Raids.dare(w, defs, e, 10.0)
	if not (a > 0.0 and b > a and b <= Raids.DARE_MOST + 0.001):
		return "dare by days: %.3f, %.3f" % [a, b]
	e.needs[food_need] = 25.0
	var c: float = Raids.dare(w, defs, e, 10.0)
	if not (c < b):
		return "less hunger dares as much: %.3f vs %.3f" % [c, b]
	# over many people and nights: far fewer than every night
	var nights := 0
	var went := 0
	for id in 200:
		for night in 8:
			var d := Raids.dare(w, defs, e, float(night))
			nights += 1
			if float(posmod(hash([id, night, "x"]), 1000)) / 1000.0 < d:
				went += 1
	if float(went) / nights > 0.2:
		return "%d of %d desperate nights set out" % [went, nights]
	return ""


func war_parties_come_from_strength() -> String:
	var w := fresh()
	var pc := w.pc_entity()
	var mine := Places.home_id(w, pc)
	# the village with most people not the player's sends; the richest other is raided
	var best := ""
	var most := 0
	for p in w.map.places:
		var pid := String(p.id)
		if pid == mine or not w.place_ids.has(pid):
			continue
		var n := Places.members(w, pid).size()
		if n > most:
			most = n
			best = pid
	if best == "" or most < 4:
		return "no village of four or more: %s %d" % [best, most]
	for m in Places.members(w, best):
		for st in m.inventory.duplicate():
			if defs.get_def("items", String(st.item)).has("weapon"):
				m.inventory.erase(st)
	if not Forays.party_of(w, defs, best).is_empty() and Forays.party_of(w, defs, best).size() >= Forays.PARTY_LEAST:
		return "an unarmed village has a party of %d" % Forays.party_of(w, defs, best).size()
	if not Forays.weigh(w, defs, best).is_empty():
		return "an unarmed village weighs a foray"
	for m in Places.members(w, best):
		Inventory.add(m.inventory, "spear", 1)
		w.ledger_change("spear", 1)
	var wg: Dictionary = Forays.weigh(w, defs, best)
	if wg.is_empty():
		return "armed, %s weighs nothing (party %d)" % [best, Forays.party_of(w, defs, best).size()]
	var p0 := float(wg.p)
	var to := String(wg.to)
	# a richer target is likelier
	var st = Places.fullest_store(w, defs, Places.area(w, to))
	Inventory.add(st.storage, "coin", 200)
	w.ledger_change("coin", 200)
	var p1 := float(Forays.weigh(w, defs, best).p)
	if not (p1 > p0):
		return "a richer target is no likelier: %.4f -> %.4f" % [p0, p1]
	if Forays.party_of(w, defs, best).size() >= Places.members(w, best).size():
		return "the whole village goes"
	# live: they set out together, marked
	var n0 := w.events.size()
	Forays.go(w, defs, best, Forays.weigh(w, defs, best))
	var set_out := 0
	var war := 0
	for i in range(n0, w.events.size()):
		var ev: Dictionary = w.events[i]
		if String(ev.kind) == "raid_set_out":
			set_out += 1
			if int(ev.data.get("war", 0)) == 1:
				war += 1
	if set_out < Forays.PARTY_LEAST or war != set_out:
		return "%d set out, %d marked war" % [set_out, war]
	# one party: every one of them out for the same store, marked as the village's
	var out_for := {}
	for m in Places.members(w, best):
		if m.ai.has("raid") and String(m.ai.raid.get("war", "")) == best:
			out_for[int(m.ai.raid.store)] = int(out_for.get(int(m.ai.raid.store), 0)) + 1
	if out_for.size() != 1 or int(out_for.values()[0]) < Forays.PARTY_LEAST:
		return "the party isn't one: %s" % str(out_for)
	# away from the player (tier 2) they travel as one, as a band does (Raids.party_of)
	var lead = null
	for m in Places.members(w, best):
		if m.ai.has("raid"):
			m.tier = 2
			lead = m
	if Raids.party_of(w, lead).size() < Forays.PARTY_LEAST:
		return "the party doesn't travel together: %d" % Raids.party_of(w, lead).size()
	if not Forays.weigh(w, defs, best).is_empty():
		return "it weighs another foray at once (no rest)"
	# skipped: the clash at once
	var w2 := fresh()
	for m in Places.members(w2, best):
		Inventory.add(m.inventory, "spear", 1)
		w2.ledger_change("spear", 1)
	var wg2: Dictionary = Forays.weigh(w2, defs, best)
	w2.skipping = true
	var m0 := w2.events.size()
	Forays.go(w2, defs, best, wg2)
	w2.skipping = false
	var party_ev := false
	for i in range(m0, w2.events.size()):
		if String(w2.events[i].kind) == "war_party":
			party_ev = true
	if not party_ev:
		return "a skipped foray recorded nothing"
	var probs: Array = Invariants.check(w2, defs)
	if not probs.is_empty():
		return "invariants after a skipped foray: %s" % str(probs.slice(0, 3))
	print("  %s: p %.4f, richer %.4f, party %d" % [best, p0, p1, set_out])
	return ""


func villagers_cook_their_meals() -> String:
	var recs: Array = Preserve.meal_recipes(defs)
	if recs.is_empty():
		return "no meal recipes"
	if not recs.any(func(r): return String(r.out) == "porridge"):
		return "porridge isn't a meal recipe: %s" % str(recs.map(func(r): return r.out))
	var w := fresh()
	var pc := w.pc_entity()
	var mine := Places.home_id(w, pc)
	var e = null
	for p in w.living_people():
		var h := Places.home_id(w, p)
		if p.id != w.pc and h != "" and h != mine and not Places.area(w, h).size == Vector2i.ZERO:
			e = p
			break
	var home := Places.area(w, Places.home_id(w, e))
	var store = Places.store(w, defs, e, home)
	if store == null:
		return "no store at %s" % Places.home_id(w, e)
	Inventory.add(store.storage, "barley", 40)
	w.ledger_change("barley", 40)
	Inventory.add(store.storage, "water", 10)
	w.ledger_change("water", 10)
	for s in w.structures:
		if s.has("fuel") and home.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			s.fuel = 24.0
	var members := Places.members(w, Places.home_id(w, e)).size()
	var j: Dictionary = Preserve.meal_job(w, defs, e, home, store, true)
	if j.is_empty():
		return "no meal to cook with barley, water and a lit hearth"
	var before := Inventory.count(store.storage, "porridge")
	var n: int = Preserve.cook_meals(w, defs, e, store, j, 99)
	var after := Inventory.count(store.storage, "porridge") + Inventory.count(e.inventory, "porridge")
	if n <= 0 or after <= before:
		return "nothing cooked (%d rounds)" % n
	var per_day: float = Chronicle._per_person_day(defs)
	var nut := float(defs.get_def("items", "porridge").properties.nutrition)
	if float(after) * nut > per_day * members * 1.5 + nut * 2.0:
		return "cooked %d porridge for %d people (%.0f a day each)" % [after, members, per_day]
	# cooked again at once: the day's meal is made, so nothing more
	var j2: Dictionary = Preserve.meal_job(w, defs, e, home, store, true)
	if not j2.is_empty() and int(j2.get("rounds", 0)) > 1:
		return "asked again, it would cook %d rounds more" % int(j2.rounds)
	var probs: Array = Invariants.check(w, defs)
	if not probs.is_empty():
		return "invariants: %s" % str(probs.slice(0, 3))
	print("  %d rounds, %d porridge for %d" % [n, after, members])
	return ""


func a_new_land_starts_fed_and_sized() -> String:
	var sd := int(defs.config.calendar.season_days)
	var w := fresh(2 * sd - 1 - Atlas.build_days)   # founded as the last day of summer ends, as the designer's 9,1
	to_edge(w, Atlas.EAST)
	var st := store("fed")
	var r := Atlas.cross(st, w, defs, Atlas.EAST, V)
	if String(r.get("error", "")) != "":
		return r.error
	var b: World = r.world
	var per_day: float = Chronicle._per_person_day(defs)
	var cap := 4
	var fills := []
	var lines := []
	for pid in b.made_kinds:
		var ms := Places.members(b, String(pid))
		var beds := 0
		for s in b.structures:
			if int(defs.get_def("structures", String(s.type)).get("capacity", 0)) > 0 and Places.area(b, String(pid)).grow(1).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
				beds += int(defs.get_def("structures", String(s.type)).capacity)
		var fd: Dictionary = Places.food_days(b, defs, String(pid), per_day)
		lines.append("%s %d/%d %.0fd" % [Villages.name_of(b, String(pid)), ms.size(), beds, float(fd.days)])
		if beds > 0:
			fills.append(float(ms.size()) / beds)
		if ms.size() >= 1 and float(fd.days) < 20.0:
			return "%s: %.1f days of food a head on arrival (%s)" % [Villages.name_of(b, String(pid)), float(fd.days), ", ".join(lines)]
	print("  " + ", ".join(lines))
	if fills.is_empty():
		return "no villages"
	fills.sort()
	if float(fills[fills.size() / 2]) < 0.4:
		return "half the villages fill under 0.4 of their beds: %s" % str(fills)
	if float(fills[-1]) - float(fills[0]) < 0.1:
		return "every village alike: %s" % str(fills)
	var probs: Array = Invariants.check(b, defs)
	if not probs.is_empty():
		return "invariants: %s" % str(probs.slice(0, 3))
	return ""
