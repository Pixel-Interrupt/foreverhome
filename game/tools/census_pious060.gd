extends SceneTree
## 0.60: does every bent hold its own? A fresh world (or an export) skipped by the day step, as a
## century skip runs it. Each day every village's leading theme (its strongest share) is noted; the
## people's lives are counted against the theme their village had that day: person-years lived,
## deaths (by cause), births, people who left (moved, exodus) and came (moved in, joined). Each
## year: the villages each theme leads, the people in them, food days a head, belonging, the
## smiths' gear in store. A line every `--every` years (each village: people, the two strongest
## themes, food days, belonging); at the end a table by theme. Runs on older builds too (any
## theme list), for a before and after on the same seed.
##   godot --headless --path game --script res://tools/census_pious060.gd -- [--seed 7] [--years 60] [--every 10] [--world /abs/export.json]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Args := preload("res://tools/args.gd")
const Store := preload("res://sim/save/store.gd")

var _per := {}        # theme -> tallies
var _lead := {}       # place id -> its leading theme today
var _home := {}       # person id -> home place id (yesterday's)
var _seen := 0        # the last day's time whose events were counted (a member: a lambda captures locals by value)


func _t(th: String) -> Dictionary:
	if not _per.has(th):
		_per[th] = {"vy": 0.0, "py": 0.0, "deaths": 0, "hunger": 0, "cold": 0, "sick": 0, "old": 0, "violent": 0, "other": 0,
				"born": 0, "left": 0, "came": 0, "food": 0.0, "food_n": 0, "bel": 0.0, "bel_n": 0, "gear": 0, "gear_q": 0.0, "fit": 0.0,
				"lost": 0, "emptied": 0, "exo": 0}
	return _per[th]


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var p_seed := int(args.get("seed", "7"))
	var years := int(args.get("years", "60"))
	var every := int(args.get("every", "10"))
	var w = null
	if args.has("world"):
		w = Store.read_world_file(String(args.world), defs).world
		w._defs = defs
		w.pc_entity().action = null
		print("census_pious060 %s, %d years" % [String(args.world).get_file(), years])
	else:
		w = World.new()
		w.found(defs, p_seed, "2026-01-01T00:00:00Z")
		print("census_pious060 seed %d, %d years (%d themes)" % [p_seed, years, Bent.ids(defs).size()])
	Skip.begin(w, defs)
	var yd := Clock.year_days(defs.config.calendar)
	var t0 := Time.get_ticks_msec()
	_seen = w.time
	var had_people := {}
	_note_day(w, defs)
	var start_mix := {}
	_line(w, defs, 0, t0)
	Chronicle.run_days(w, defs, years * yd, func(d):
		# the day's events against yesterday's homes and leads
		var from: int = w.events.size()
		while from > 0 and int(w.events[from - 1].t) > _seen:
			from -= 1
		for j in range(from, w.events.size()):
			var ev: Dictionary = w.events[j]
			var who: Array = ev.get("who", [])
			var k := String(ev.kind)
			if k == "died" and not who.is_empty():
				var th := String(_lead.get(String(_home.get(int(who[0]), "")), ""))
				if th != "":
					var t := _t(th)
					t.deaths += 1
					var c := String(ev.data.get("cause", ""))
					var key := "other"
					if c in ["hunger", "food", "starvation"] or c.begins_with("food"):
						key = "hunger"
					elif c in ["warmth", "cold"]:
						key = "cold"
					elif c == "old_age":
						key = "old"
					elif c in ["wounds", "restless_dead"]:
						key = "violent"
					elif defs.has("diseases", c):
						key = "sick"
					t[key] = int(t[key]) + 1
			elif k == "born":
				var th := String(_lead.get(String(ev.data.get("place", "")), ""))
				if th != "":
					_t(th).born += 1
			elif k == "moved":
				var a := String(_lead.get(String(ev.data.get("from", "")), ""))
				var b := String(_lead.get(String(ev.data.get("to", "")), ""))
				if a != "":
					_t(a).left += 1
				if b != "":
					_t(b).came += 1
			elif k == "exodus":
				var src := String(_lead.get(String(_home.get(int(who[0]), "")) if not who.is_empty() else "", ""))
				if src != "":
					_t(src).left += who.size()
					_t(src).exo += who.size()
			elif k == "joined":
				var th := String(_lead.get(String(ev.data.get("place", "")), ""))
				if th != "":
					_t(th).came += 1
		_seen = w.time
		_note_day(w, defs)
		for pid in _lead:
			var n := Places.members(w, pid).filter(func(m): return m.kind == "person" and m.alive).size()
			if n > 0:
				had_people[pid] = String(_lead[pid])
		if d == 0:
			start_mix.merge(_world_mix(w, defs))
		if (d + 1) % yd == 0:
			_year(w, defs, had_people)
		if (d + 1) % (every * yd) == 0:
			_line(w, defs, (d + 1) / yd, t0))
	print("theme   village-yrs person-yrs  deaths/100py (hunger cold sick violent old)  born/100py  left/100py came/100py  food-days  belonging  fit  gear(q)  emptied  exodus/100py")
	var ths: Array = Bent.ids(defs).duplicate()
	for th in _per:
		if not th in ths:
			ths.append(th)
	for th in ths:
		if not _per.has(th):
			print("%-10s never led a village" % th)
			continue
		var t: Dictionary = _per[th]
		var py: float = maxf(0.01, float(t.py))
		print("%-10s %6.0f %9.0f   %5.2f (%4.2f %4.2f %4.2f %4.2f %4.2f)   %5.2f   %5.2f %5.2f   %6.1f   %5.1f  %+.2f  %5.1f(%.2f)  %d  %5.2f" % [th, t.vy, t.py,
				100.0 * t.deaths / py, 100.0 * t.hunger / py, 100.0 * t.cold / py, 100.0 * t.sick / py, 100.0 * t.violent / py, 100.0 * t.old / py,
				100.0 * t.born / py, 100.0 * t.left / py, 100.0 * t.came / py,
				t.food / maxf(1.0, t.food_n), t.bel / maxf(1.0, t.bel_n), t.fit / maxf(1.0, t.bel_n),
				float(t.gear) / maxf(1.0, t.vy), t.gear_q / maxf(1.0, t.gear), t.emptied, 100.0 * t.exo / py])
	print("the world's people by theme, day 1: %s" % _mix_words(start_mix))
	print("the world's people by theme, end:   %s" % _mix_words(_world_mix(w, defs)))
	print("%d s" % ((Time.get_ticks_msec() - t0) / 1000))
	quit(0)


## Each village's leading theme today, and everyone's home.
func _note_day(w, defs) -> void:
	for p in w.map.places:
		var pid := String(p.id)
		var sh := Bent.shares(w, pid)
		var best := ""
		var bv := -1.0
		for th in Bent.ids(defs):
			if float(sh.get(th, 0.0)) > bv:
				bv = float(sh.get(th, 0.0))
				best = th
		if not sh.is_empty():
			_lead[pid] = best
	_home = {}
	for e in w.living_people():
		if e.kind == "person" and e.alive:
			_home[e.id] = Places.home_id(w, e)
	for e in w.living_people():
		if e.kind != "person" or not e.alive:
			continue
		var th := String(_lead.get(String(_home.get(e.id, "")), ""))
		if th != "":
			_t(th).py += 1.0 / float(Clock.year_days(defs.config.calendar))


func _year(w, defs, had_people: Dictionary) -> void:
	for p in w.map.places:
		var pid := String(p.id)
		var people := Bent._people(w, pid)
		if people.is_empty():
			if had_people.has(pid):
				_t(String(had_people[pid])).emptied += 1
				had_people.erase(pid)
			continue
		var th := String(_lead.get(pid, ""))
		if th == "":
			continue
		var t := _t(th)
		t.vy += 1.0
		t.food += float(Places.food_days(w, defs, pid, 12.5).days)
		t.food_n += 1
		for e in people:
			t.bel += float(e.needs.get("belonging", 0.0))
			t.fit += Bent.fit_home(e)
			t.bel_n += 1
		for st in Places.stock(w, defs, Places.area(w, pid)):
			var d: Dictionary = defs.get_def("items", String(st.item))
			var tags: Array = d.get("tags", [])
			if "weapon" in tags or "tool" in tags or d.has("slot") and String(d.slot) == "body" and "armour" in tags:
				t.gear += int(st.qty)
				t.gear_q += float(st.get("q", 0)) * int(st.qty)


func _line(w, defs, year: int, t0: int) -> void:
	var lines := PackedStringArray()
	var alive := 0
	for p in w.map.places:
		var pid := String(p.id)
		var people := Bent._people(w, pid)
		alive += people.size()
		if people.is_empty():
			continue
		var sh := Bent.shares(w, pid)
		var rows := []
		for th in sh:
			rows.append([float(sh[th]), th])
		rows.sort_custom(func(a, b): return a[0] > b[0])
		var top := PackedStringArray()
		for r in rows.slice(0, 2):
			top.append("%s %.2f" % [r[1], r[0]])
		var bel := 0.0
		for e in people:
			bel += float(e.needs.get("belonging", 0.0))
		lines.append("%s %d [%s] food %.0f bel %.0f" % [Places.label(w, pid), people.size(), ", ".join(top),
				float(Places.food_days(w, defs, pid, 12.5).days), bel / float(people.size())])
	print("year %3d: %3d alive (%d s); %s" % [year, alive, (Time.get_ticks_msec() - t0) / 1000, "; ".join(lines)])


## The living by theme: each village's people x its shares, summed, as shares of everyone.
func _world_mix(w, defs) -> Dictionary:
	var out := {}
	var n := 0.0
	for p in w.map.places:
		var pid := String(p.id)
		var k := float(Bent._people(w, pid).size())
		if k <= 0.0:
			continue
		var sh := Bent.shares(w, pid)
		for th in sh:
			out[th] = float(out.get(th, 0.0)) + k * float(sh[th])
		n += k
	for th in out:
		out[th] = float(out[th]) / maxf(1.0, n)
	return out


func _mix_words(m: Dictionary) -> String:
	var rows := []
	for th in m:
		rows.append([float(m[th]), th])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	return ", ".join(PackedStringArray(rows.map(func(r): return "%s %.3f" % [r[1], r[0]])))
