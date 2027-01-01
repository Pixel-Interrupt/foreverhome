extends SceneTree
## 1.6 (dead_game, dead_as_they_were, dead_unfinished): made worlds left alone over skipped years, and what the
## dead did there: nights they walked and of what kind, who was hurt and killed, how much game each village
## took and what is left of it, how sour each land got, villages emptied, and hungry village-days. It asks only what
## 1.5 already had (and the tally where there is one), so the same script measures an older build: give an older
## checkout's --path and this file's absolute path as --script.
##   godot-4.8 --headless --path game --script res://tools/census_dead160.gd -- SEED YEARS [LABEL] [SOUR] [HUNT]
## SOUR (0..1): every village's land held at least so sour from the second year on, and HUNT: so many rabbits a day, and a
## tenth of that in deer, taken from the five stretches nearest each village by someone of it: what the nights do where the causes are handed over.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Land := preload("res://sim/systems/land.gd")
const Wildlife := preload("res://sim/systems/wildlife.gd")
const Graves := preload("res://sim/systems/graves.gd")

var defs: Defs


func _bump(d: Dictionary, k, n = 1) -> void:
	d[k] = d.get(k, 0) + n


## The causes handed over, for a day: the land's sourness, and a hunter's bag off the wood nearest each village.
func _hand(w: World, sour: float, hunt: float) -> void:
	var c: Dictionary = defs.config.balance
	var args := 0
	var wild: GDScript = load("res://sim/systems/wildlife.gd")   # (by name: an older build's takes fewer arguments)
	for m in wild.get_script_method_list():
		if String(m.name) == "take":
			args = m.args.size()
	for p in w.map.places:
		var folk: Array = Places.members(w, String(p.id)).filter(func(o): return o.kind == "person")
		if folk.is_empty():
			continue
		if sour > 0.0:
			var pe = w.entities[int(w.place_ids[String(p.id)])]
			pe.ai["strain"] = maxi(int(pe.ai.get("strain", 0)), roundi((float(c.felt_from) + sour * (float(c.full_at) - float(c.felt_from))) * 1000.0))
		if hunt > 0.0 and args > 5:
			for k in [["rabbit", hunt], ["deer", hunt / 10.0]]:
				var near := []
				for dy in range(-32, 33, 16):
					for dx in range(-32, 33, 16):
						var q: Vector2i = p.area.get_center() + Vector2i(dx, dy)
						if near.size() < 5 and w.map.in_bounds(q) and Wildlife.carry(w, defs, k[0], Land.cell_of(w, defs, q)) >= 2.0:
							near.append(Land.cell_of(w, defs, q))
				for cell in near:
					wild.callv("take", [w, defs, k[0], cell, k[1] / near.size(), String(p.id), int(folk[0].id)])


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	defs = Defs.new()
	if a.size() < 2 or not defs.load_dir("res://data"):
		print("give SEED YEARS [LABEL]\n" + "\n".join(defs.errors))
		quit(1)
		return
	var w := World.new()
	w.found(defs, int(a[0]), "2026-12-30T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	Skip.begin(w, defs)
	var label: String = a[2] if a.size() > 2 else ""
	var from := float(defs.config.balance.restless_from)
	var sour: float = float(a[3]) if a.size() > 3 else 0.0
	var hunt: float = float(a[4]) if a.size() > 4 else 0.0
	var by := {}          # place -> its counts
	var causes := {}
	var hungry_days := 0
	var village_days := 0
	var people_hungry := 0
	var emptied := []
	var kinds := {}
	var whys := {}        # whom they came for: hated, loved, near, hunter, folk
	var t0 := Time.get_ticks_msec()
	for y in int(a[1]):
		for day in Clock.year_days(defs.config.calendar):
			var last: int = w.events_purged + w.events.size()
			if y > 0 and (sour > 0.0 or hunt > 0.0):
				_hand(w, sour, hunt)
			Chronicle.day(w, defs)
			for p in w.map.places:
				var id := String(p.id)
				if not by.has(id):
					by[id] = {"peak": 0.0, "sour_days": 0, "nights": 0, "hurt": 0, "killed": 0, "scared": 0, "rounds": 0, "tally_most": 0, "most_n": 0, "strain": 0.0, "tally_days": 0, "kinds": {}, "hunter": 0}
				var b: Dictionary = by[id]
				var pe = w.entities.get(int(w.place_ids.get(id, -1)))
				var folk: Array = Places.members(w, id)
				var sev := Strain.severity(w, defs, id)
				b.peak = maxf(b.peak, sev)
				if sev >= from:
					b.sour_days += 1
				if pe != null:
					b.rounds += int(pe.ai.get(Land.DAY_KEY, {}).get("last", {}).get("hunt_small_game", 0))
					var tl := 0
					var tk: Dictionary = pe.ai.get("game", {}).get("n", {})
					for k in tk:
						tl += int(tk[k])
						b.kinds[k] = maxi(int(b.kinds.get(k, 0)), int(tk[k]))
					b.tally_most = maxi(b.tally_most, tl)
					b.tally_days += 1 if tl >= 100 else 0
					for h in pe.ai.get("game", {}).get("by", {}).values():
						b.hunter = maxi(b.hunter, int(h))
					b.strain = maxf(b.strain, Strain.strain_of(w, id))
				if folk.is_empty():
					if b.most_n > 0 and not id in emptied:
						emptied.append(id)
					continue
				b.most_n = maxi(b.most_n, folk.size())
				village_days += 1
				var low := 0
				for e in folk:
					if e.kind == "person" and float(e.needs.get("food", 100.0)) < 35.0:
						low += 1
				people_hungry += low
				if low > 0:
					hungry_days += 1
			for ev in w.events.slice(maxi(0, last - w.events_purged)):
				match String(ev.kind):
					"died":
						_bump(causes, String(ev.data.get("cause", "?")))
					"restless_dead":
						var b: Dictionary = by[String(ev.data.place)]
						b.nights += 1
						b.hurt += ev.data.get("hurt", []).size()
						b.killed += ev.data.get("killed", []).size()
						b.scared += ev.data.get("scared", []).size()
						if ev.data.has("game"):
							for k in ev.data.game:
								_bump(kinds, String(k), int(ev.data.game[k]))
						for k in ev.data.get("why", {}):
							_bump(whys, String(k), int(ev.data.why[k]))
						_bump(kinds, "people", int(ev.data.get("dead", ev.data.get("n", 0))))
		var heads := 0
		for e in w.living_people():
			if e.kind == "person":
				heads += 1
		print("YEAR %d %s seed %s: %d people; deaths %s; rose %s for %s; hungry village-days %d of %d (%d people-days); emptied %s; %.0f s" % [y + 1, label, a[0], heads, causes, kinds, whys,
				hungry_days, village_days, people_hungry, emptied, (Time.get_ticks_msec() - t0) / 1000.0])
	var graves := {}
	for s in w.structures:
		if s.has("of") and Graves.is_grave(defs, s):
			_bump(graves, Strain.place_at(w, defs, Vector2i(int(s.pos[0]), int(s.pos[1]))))
	for p in w.map.places:
		var id := String(p.id)
		if not by.has(id):
			continue
		var b: Dictionary = by[id]
		var least := 1.0
		var c: Vector2i = p.area.get_center()
		for dy in range(-48, 49, 16):
			for dx in range(-48, 49, 16):
				var q: Vector2i = c + Vector2i(dx, dy)
				if w.map.in_bounds(q) and Wildlife.carry(w, defs, "rabbit", Land.cell_of(w, defs, q)) >= 2.0:
					least = minf(least, Wildlife.share(w, defs, "rabbit", Land.cell_of(w, defs, q)))
		print("  %s: %d of at most %d people; sour at worst %.2f, %d days past %.2f; %d graves; %d nights, %d hurt, %d killed, %d scared; %.0f rounds hunted; rabbits at the emptiest wood %.2f; tally at most %.1f %s, %d days past 1, most by one %.1f; strain at most %.1f" % [id,
				Places.members(w, id).size(), b.most_n, b.peak, b.sour_days, from, int(graves.get(id, 0)), b.nights, b.hurt, b.killed, b.scared, b.rounds / 100.0, least, b.tally_most / 100.0, b.kinds, b.tally_days, b.hunter / 100.0, b.strain])
	quit()
