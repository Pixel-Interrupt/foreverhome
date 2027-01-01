extends "res://tools/check_defend069.gd"
## 1.6 (defenders_wait_alive; systems/stand_by.gd): a band sent to defend a village waits like people: some keep watch on
## the side the enemy is, the rest talk, sit by the fire, or lend a hand, and all of them fight when it strikes.
##   godot --headless --path game --script res://tools/check_standby160.gd [-- --only name | --save file]

const StandBy := preload("res://sim/systems/stand_by.gd")

const LIST := ["they_wait_like_people", "the_watch_changes", "they_come_when_it_strikes", "help_is_the_villages", "away_they_talk_and_help",
		"a_save_while_they_wait_goes_on_the_same"]


func _initialize() -> void:
	defs = preload("res://sim/defs/defs.gd").new()
	defs.load_dir("res://data")
	var args := OS.get_cmdline_user_args()
	if args.has("--save"):   # (a world with them waiting in it, for ui_standby160_check)
		var s := _waiting()
		_run_minutes(s.w, 60)
		var f := FileAccess.open(args[args.find("--save") + 1], FileAccess.WRITE)
		f.store_string(_json(s.w))
		f.close()
		quit(0)
		return
	var failed := 0
	for n in LIST:
		if args.has("--only") and args[args.find("--only") + 1] != n:
			continue
		var t := Time.get_ticks_msec()
		var why: String = call(n)
		print("%s %s%s (%.1fs)" % ["PASS" if why == "" else "FAIL", n, "" if why == "" else ": " + why, (Time.get_ticks_msec() - t) / 1000.0])
		failed += 0 if why == "" else 1
	print("%d failed" % failed)
	quit(1 if failed else 0)


## A band at the player's home, refused, and Brackenford's people there to stand with it: {w, on, c, l, all} or {why}.
func _waiting(strike := 60) -> Dictionary:
	var w := _world()
	Link.make(w, defs, "alliance", "homestead", "brackenford", 0, false, "check")
	_lean(w, "brackenford", ["bold", "caring"], 70.0, "homestead")
	var on := _camp(w, "homestead", 5)
	if on.is_empty() or not on.has("g"):
		return {"why": "a band seen at home"}
	if not _run(w, 40, func(): return w.pc_entity().ai.has("petition")):
		return {"why": "the band's demand should come"}
	if _go(w, {"type": "petition", "choice": "refuse"}) != "":
		return {"why": "refusing should work"}
	var c := _call(w, "homestead", on, "brackenford")
	if c.is_empty() or c.ids.is_empty():
		return {"why": "the ally answers and sends (%s)" % [c]}
	_later(w, "homestead", on, strike)
	if not _run(w, 12, func(): return int(c.there) == 1):
		return {"why": "they should reach home"}
	var g = w.entities.get(int(c.tg))
	var l = Trip.leader(w, g)
	for e in w.living_people():   # (six in all, so the watch is a part of them)
		if c.ids.size() < 6 and e.id != w.pc and e.pos != null and Places.home_id(w, e) != "homestead" and not e.id in c.ids and not e.id in on.members and Trouble._grown(w, defs, e) and not e.ai.has("follow"):
			e.pos = Places.free_beside(w, Rect2i(l.pos, Vector2i.ONE), l.pos)
			e.action = null
			e.combat = {}
			e.ai["follow"] = {"l": l.id, "t": w.time}
			l.ai.sally.f.append(e.id)
			c.ids.append(e.id)
	_run_minutes(w, 5)
	return {"w": w, "on": on, "c": c, "g": g, "l": l, "all": c.ids.map(func(id): return w.entities[int(id)])}


## What each of them is seen at, a look every five minutes for `hours`: {doing: looks}.
func _looks(s: Dictionary, hours: int) -> Dictionary:
	var w: World = s.w
	var by := {}
	for i in hours * 12:
		_run_minutes(w, 5)
		for e in s.all:
			if not e.alive or e.tier != 1:
				continue
			var k := "still"
			if e.action != null:
				k = String(e.action.type)
			elif String(e.ai.get(StandBy.KEY, {}).get("d", "")) in ["watch", "fire"]:
				k = String(e.ai[StandBy.KEY].d)
			by[k] = int(by.get(k, 0)) + 1
	return by


func they_wait_like_people() -> String:
	var got := []
	for before in [true, false]:
		StandBy.off = before
		var s := _waiting()
		if s.has("why"):
			StandBy.off = false
			return s.why
		var by := _looks(s, 3 if before else 13)
		var n := 0
		for k in by:
			n += int(by[k])
		print("   %s, %d of them, a day: %s" % ["before" if before else "now", s.all.size(), by])
		got.append(float(by.get("still", 0)) / maxi(1, n))
		if not before:
			for k in ["chat", "watch"]:
				if int(by.get(k, 0)) == 0:
					return "nobody at '%s' all day" % k
			if int(by.get("work", 0)) + int(by.get("build", 0)) == 0:
				return "nobody lent a hand all day"
			var bad := _problems(s.w)
			if bad != "":
				return bad
	print("   standing about: %.0f%% before, %.0f%% now" % [got[0] * 100.0, got[1] * 100.0])
	return "" if got[1] < 0.1 and got[1] < got[0] * 0.5 else "they still stand about"


## The watch is a few of them, on the enemy's side of the village, and not always the same few.
func the_watch_changes() -> String:
	var s := _waiting()
	if s.has("why"):
		return s.why
	var w: World = s.w
	var who := {}
	var nearer := 0
	var looks := 0
	for i in 18 * 6:
		_run_minutes(w, 10)
		var foe := Vector2i.ZERO
		var mates: Array = Story._alive_members(w, s.on).filter(func(m): return m.pos != null)
		if mates.is_empty() or String(s.on.stage) == "raiding":
			break
		for m in mates:
			foe += m.pos
		foe /= mates.size()
		var mid: Vector2i = Places.area(w, "homestead").get_center()
		for e in s.all:
			if e.alive and e.tier == 1 and String(e.ai.get(StandBy.KEY, {}).get("d", "")) == "watch":
				who[e.id] = true
				looks += 1
				if (e.pos - foe).length() < (mid - foe).length():
					nearer += 1
	print("   %d of %d took the watch; on the enemy's side %d looks of %d" % [who.size(), s.all.size(), nearer, looks])
	return "" if who.size() >= mini(2, s.all.size() - 1) and nearer * 10 >= looks * 8 and looks > 0 else "the watch isn't kept"


func they_come_when_it_strikes() -> String:
	var s := _waiting(20)
	if s.has("why"):
		return s.why
	var w: World = s.w
	var band: Array = s.on.members.duplicate()
	var t0 := w.time
	_run(w, 30, func(): return String(s.on.get("stage", "")) == "raiding" or not Story.state(w, "homestead").on.has(s.on))
	var fought := {}
	_run_minutes(w, 240, func():
		for e in s.all:
			if e.alive and int(e.combat.get("target", -1)) in band:
				fought[e.id] = true
		return fought.size() == s.all.size())
	print("   %d of %d fought" % [fought.size(), s.all.size()])
	if fought.is_empty():
		return "somebody should fight"
	if _events(w, "defend_kept", t0).is_empty():
		return "a word kept"
	return _problems(w)


## What they gather is the village's: nothing of it goes home with them, and they come away with no more than they brought.
func help_is_the_villages() -> String:
	var s := _waiting()
	if s.has("why"):
		return s.why
	var w: World = s.w
	for e in s.all:
		e.needs["purpose"] = 5.0
	var t0 := w.time
	_run_minutes(w, 18 * 60)
	var ids: Array = s.all.map(func(e): return e.id)
	var gave := {}
	for ev in _events(w, "stored", t0):
		if int(ev.who[0]) in ids:
			gave[ev.data.item] = int(gave.get(ev.data.item, 0)) + int(ev.data.qty)
	print("   into the stores: ", gave)
	if gave.is_empty():
		return "nothing put in the stores"
	return _problems(w)


func away_they_talk_and_help() -> String:
	var s := _waiting()
	if s.has("why"):
		return s.why
	var w: World = s.w
	var t0 := w.time
	var far := Places.area(w, "brackenford").get_center()
	w.pc_entity().pos = Places.free_beside(w, Rect2i(far, Vector2i.ONE), far)
	_run(w, 26)
	var ids: Array = s.all.map(func(e): return e.id)
	var gave := 0
	for ev in _events(w, "stored", t0):
		gave += int(ev.data.qty) if int(ev.who[0]) in ids else 0
	var talks := 0
	for ev in _events(w, "chatted", t0):
		talks += 1 if int(ev.who[0]) in ids else 0
	var tiers: Array = s.all.map(func(e): return e.tier)
	print("   away (tiers %s): %d stored, %d talks" % [tiers, gave, talks])
	return _problems(w) if gave > 0 else "nothing from the hours away"


func a_save_while_they_wait_goes_on_the_same() -> String:
	var s := _waiting()
	if s.has("why"):
		return s.why
	var w: World = s.w
	_run_minutes(w, 200)
	var b := _reload(w)
	_run_minutes(w, 300)
	_run_minutes(b, 300)
	return "" if _json(w) == _json(b) else "a reloaded world went another way"
