extends SceneTree
## 0.55 (speed for a bigger world, the simulation's half: branch perf055a). The exact changes
## give what the scans they replaced gave (friendships from the opinions table, the news by
## home, the claims board and the farming lists kept a tick), and the night's work spread over
## the small hours runs every place's part once, at its own minute, the same after a reload
## mid-night. tests/test_perf055.py runs it.
##   godot --headless --path game --script res://tools/check_perf055.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Codec := preload("res://sim/save/codec.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const News := preload("res://sim/systems/news.gd")
const Sim := preload("res://sim/sim.gd")
const Claims := preload("res://sim/systems/claims.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Night := preload("res://sim/systems/night.gd")
const Clock := preload("res://sim/core/clock.gd")
const Skip := preload("res://sim/systems/skip.gd")

var defs: Defs

const CHECKS := ["friendships_are_the_scan", "news_members_are_the_scan", "the_board_is_the_scan",
		"the_night_spreads_the_day", "a_reload_mid_night_goes_on_the_same", "a_skip_mid_night_finishes_it"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var failed := 0
	for name in CHECKS:
		if args.has("--only") and not name in args:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _worlds() -> Array:
	return ["playtest", "fresh"] if Walk.has_export() else ["fresh"]


## Two worlds alike to the byte: the saved form of `w`, loaded twice.
func _twins(w) -> Array:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	var out := []
	for k in 2:
		var x = Codec.from_dict(d.duplicate(true), defs).world
		x._defs = defs
		out.append(x)
	return out


## What a world's bonds and dice have come to, for comparing two.
func _mark(w) -> String:
	var rows := PackedStringArray()
	for b in w.bonds:
		rows.append("%s %d %d %d" % [b.type, int(b.a), int(b.b), int(b.since)])
	return "%d|%d|%s" % [w.rng.state, w.events.size(), ",".join(rows)]


# --- A: friendships from the opinions table ---------------------------------------------------

## The 0.54 scan of every pair, kept here to compare with (Fellowship._friendships before 0.55).
static func _friendships_scan(world, defs, people: Array) -> void:
	world._defs = defs
	var has_friend: bool = defs.has("bonds", "friend")
	var has_partner: bool = defs.has("bonds", "partner")
	var ops: Dictionary = world.opinions
	var friend_pairs := {}
	for bd in world.bonds:
		if bd.type == "friend":
			friend_pairs[Vector2i(bd.a, bd.b)] = true
			friend_pairs[Vector2i(bd.b, bd.a)] = true
	var n_friends := {}
	var partnered := {}
	for i in people.size():
		var a = people[i]
		for j in range(i + 1, people.size()):
			var b = people[j]
			var ab: float = ops.get(Vector2i(a.id, b.id), 0.0)
			var ba: float = ops.get(Vector2i(b.id, a.id), 0.0)
			if minf(ab, ba) < Fellowship.FRIEND_AT:
				continue
			if not friend_pairs.has(Vector2i(a.id, b.id)):
				if not has_friend or Fellowship._count_friends(world, a, n_friends) >= Fellowship.MAX_FRIENDS or Fellowship._count_friends(world, b, n_friends) >= Fellowship.MAX_FRIENDS:
					continue
				if world.rng.randf() < minf(0.95, Fellowship.FRIEND_CHANCE * Fellowship._scale):
					Social.form(world, "friend", a.id, b.id)
					friend_pairs[Vector2i(a.id, b.id)] = true
					friend_pairs[Vector2i(b.id, a.id)] = true
					n_friends[a.id] = int(n_friends[a.id]) + 1
					n_friends[b.id] = int(n_friends[b.id]) + 1
				continue
			if has_partner and minf(ab, ba) >= Fellowship.PARTNER_AT and not Fellowship._has_partner(world, a, partnered) and not Fellowship._has_partner(world, b, partnered) \
					and Fellowship.of_an_age(world, defs, a, b) and world.rng.randf() < minf(0.95, Fellowship.PARTNER_CHANCE * Fellowship._scale):
				Social.form(world, "partner", a.id, b.id)
				partnered[a.id] = true
				partnered[b.id] = true


func _settled(w) -> Array:
	var people := []
	for id in w.entity_ids():
		if Fellowship._settled(w, w.entities[id]):
			people.append(w.entities[id])
	return people


## The world as it is, and with its opinions stirred (a dice of the check's own, never the
## world's): a third of the pairs of the settled warm to each other, some to partners' regard,
## some only one way, so friendships and partnerships form and the caps are met.
func friendships_are_the_scan() -> String:
	for which in _worlds():
		var w = Walk.world(defs, which)
		for stir in [false, true]:
			if stir:
				var dice := RandomNumberGenerator.new()
				dice.seed = 55
				var people := _settled(w)
				w.bonds = w.bonds.filter(func(b): return not String(b.type) in ["friend", "partner"])   # (so that the caps are reached afresh)
				w.touch_bonds()
				w._home_cache = {}
				for i in people.size():
					for j in people.size():
						if i != j and dice.randf() < 0.35:
							w.opinions[Vector2i(people[i].id, people[j].id)] = dice.randf_range(20.0, 100.0)
			for day in 3:   # three days running, each on twins of the world as it then is
				var tw := _twins(w)
				var a = tw[0]
				var b = tw[1]
				Fellowship._scale = 1.0
				var t0 := Time.get_ticks_usec()
				_friendships_scan(a, defs, _settled(a))
				var us0 := Time.get_ticks_usec() - t0
				var t := Time.get_ticks_usec()
				Fellowship._friendships(b, defs, _settled(b))
				var us := Time.get_ticks_usec() - t
				if _mark(a) != _mark(b):
					return "%s%s, day %d: the friendships differ from the scan's (%d and %d bonds)" % [which, " stirred" if stir else "", day, a.bonds.size(), b.bonds.size()]
				if day == 0 or day == 2:
					print("  %s%s: %d settled, %d opinions, %d bonds after (%.1f ms; the scan %.1f ms)" % [which, " stirred" if stir else "", _settled(b).size(), b.opinions.size(), b.bonds.size(), us / 1000.0, us0 / 1000.0])
				w = b
	return ""


# --- A: the news by home ----------------------------------------------------------------------

## News._members before 0.55: everyone alive, asked their home.
static func _members_scan(world, place_id: String) -> Array:
	var out := []
	if place_id == "":
		return out
	for e in world.living_people():
		if e.kind == "person" and e.alive and not e.ai.has("trader") and Places.home_id(world, e) == place_id:
			out.append(e)
	return out


func news_members_are_the_scan() -> String:
	for which in _worlds():
		var w = Walk.world(defs, which)
		Walk.walk(w, defs, Walk.route(w, "loop"), 720)
		var ids := [""]
		for p in w.map.places:
			ids.append(String(p.id))
		for h in Places.roster(w).by_home:
			if not h in ids:
				ids.append(h)
		for id in ids:
			var got: Array = News._members(w, id).map(func(o): return o.id)
			var scan: Array = _members_scan(w, id).map(func(o): return o.id)
			if got != scan:
				return "%s: the members of \"%s\" %s, the scan %s" % [which, id, got, scan]
	return ""


# --- C: the claims board and who farms where, from those who may be on a job -----------------

## Claims.board before 0.55: everyone alive looked at.
static func _board_scan(world, defs, e) -> Dictionary:
	if world.skipping:
		return Claims.EMPTY
	var keys := {}
	var targets := {}
	var now: int = world.time
	for o in world.living_people():
		if o == e or o.kind != "person" or not o.alive:
			continue
		if o.in_break or not o.combat.is_empty():
			continue
		var act = o.action
		if act != null and String(act.type) == "sleep":
			continue
		var k := ""
		var cl = o.ai.get("claim")
		if cl is Dictionary and now < int(cl.get("until", 0)):
			k = String(cl.get("k", ""))
		elif act != null or o.ai.has("commit"):
			k = Claims.action_job(world, defs, o)
		if k == "":
			continue
		keys[k] = int(keys.get(k, 0)) + 1
		var c = o.ai.get("claim")
		if c is Dictionary and String(c.get("k", "")) == k and c.has("a"):
			targets[int(c.a)] = true
		if o.action != null and String(o.action.type) == "work" and o.action.has("target"):
			targets[int(o.action.target)] = true
	return {"keys": keys, "targets": targets}


static func _farming_scan(world) -> Dictionary:
	var out := {}
	for o in world.living_people():
		if o.id != world.pc and String(o.ai.get("goal", "")) == "farm":
			var fid := int(o.ai.get("farm_field", -1))
			if not out.has(fid):
				out[fid] = []
			out[fid].append(o.id)
	return out


## Through a walk of every world (the player's at home has two villages in tier 3, lifted and
## lowered on the way out to Brackenford), at every few game minutes, between the turns of a
## step too: the board for everyone alive and who farms where are the scan's, to the key and
## its order.
func the_board_is_the_scan() -> String:
	var seen := [0, 0, 0]
	for which in _worlds():
		var w = Walk.world(defs, which)
		var route: Array = Walk.route(w, "brackenford" if Walk.ROUTES.has("brackenford") else "loop")
		var at := 0
		for k in 240:   # 20 game hours, a look every 5 game minutes
			var r: Dictionary = Walk.walk(w, defs, route.slice(at) + route.slice(0, at), 59)
			at = (at + int(r.at)) % maxi(1, route.size())
			var st = Sim.step_begin(w, defs)   # ...and half-way through a step's turns
			Sim.step_some(w, defs, st, 0)
			var msg := _same_boards(w, which)
			if msg != "":
				return msg
			Sim.step_some(w, defs, st)
			msg = _same_boards(w, which)
			if msg != "":
				return msg
			for o in w.living_people():
				seen[o.tier - 1] += 1
	print("  looked at %d, %d, %d people in tiers 1, 2, 3" % seen)
	return ""


func _same_boards(w, which: String) -> String:
	for e in w.living_people():
		var a: Dictionary = Claims.board(w, defs, e)
		var b: Dictionary = _board_scan(w, defs, e)
		if a.keys != b.keys or a.keys.keys() != b.keys.keys() or a.targets != b.targets or a.targets.keys() != b.targets.keys():
			return "%s at %d: %s's board %s, the scan's %s" % [which, w.time, e.name, a, b]
	var f: Dictionary = Farming._farming(w)
	var g: Dictionary = _farming_scan(w)
	if f != g or f.keys() != g.keys():
		return "%s at %d: who farms where %s, the scan %s" % [which, w.time, f, g]
	return ""


# --- B: the night spreads the day's turn -----------------------------------------------------

## The world run on to `hh:mm` of the day after its next midnight if `next`, else of today (or
## tomorrow, when that is past).
func _run_to(w, hh: int, mm: int) -> void:
	var at: int = hh * 3600 + mm * 60
	var tod: int = w.time % Clock.DAY
	var secs: int = (at - tod + Clock.DAY) % Clock.DAY
	if secs > 0:
		Sim.run(w, defs, secs)


## Through a night: one part for those of no village and one for each lived-in place (each at its
## own minute, one a minute), every person in exactly one, no part with more than the biggest
## home's people; the world-wide jobs at their minutes; the 00:00 step does none of the people's
## day. Then two nights more, the same minutes.
func the_night_spreads_the_day() -> String:
	for which in _worlds():
		var w = Walk.world(defs, which)
		_run_to(w, 23, 55)
		for night in 3:
			Night.LOG.clear()
			Night.logging = true
			var alive: int = w.living_people().size()
			var biggest := 0
			var homes := {}
			for o in w.living_people():
				var k := Night.key_of(w, o)
				homes[k] = int(homes.get(k, 0)) + 1
				biggest = maxi(biggest, int(homes[k]))
			Sim.PROF.clear()
			Sim.profiling = true
			_run_to(w, 0, 0)
			var at_turn := 0
			for k in Sim.PROF:
				if String(k).begins_with("night "):
					at_turn += 1
			_run_to(w, 3, 0)
			Sim.profiling = false
			Night.logging = false
			if at_turn != 0:
				return "%s: the people's day ran at the stroke of midnight" % which
			var seen := {}
			var n := 0
			for row in Night.LOG:
				var key: String = row[2]
				var g: int = int(row[4])
				if seen.has([key, g]):
					return "%s, night %d: %s's part (group %d) ran twice" % [which, night, key, g]
				seen[[key, g]] = true
				if int(row[1]) != Night.group_minute(w, key, g):   # (0.58: the rest's first group at 00:59)
					return "%s: %s's part (group %d) at minute %d, not its own %d" % [which, key, g, int(row[1]), Night.group_minute(w, key, g)]
				if int(row[3]) > biggest:
					return "%s: %s's part had %d people (the biggest home %d)" % [which, key, int(row[3]), biggest]
				if g == 0:
					n += int(row[3])
			var minutes := {}
			for row in Night.LOG:
				if minutes.has(int(row[1])) and w.map.places.size() < Night.SLOTS:
					return "%s: two parts at minute %d" % [which, int(row[1])]
				minutes[int(row[1])] = true
			if Night.LOG.size() != (w.map.places.size() + 1) * Night.GROUPS:
				return "%s, night %d: %d parts, for %d places and the rest, %d groups each" % [which, night, Night.LOG.size(), w.map.places.size(), Night.GROUPS]
			if absi(n - alive) > 3:   # (a birth or a death between midnight and the parts)
				return "%s, night %d: %d people in the parts, %d alive" % [which, night, n, alive]
			if night == 0:
				print("  %s: %d alive, parts %s" % [which, alive, Night.LOG.filter(func(r): return int(r[4]) == 0).map(func(r): return "%02d:%02d %s %d" % [int(r[1]) / 60, int(r[1]) % 60, r[2], int(r[3])])])
			_run_to(w, 23, 55)
	return ""


## Saved and loaded in the middle of the night (between two world-wide jobs, and between two
## places' parts), the world goes on as the one never saved, to the byte.
func a_reload_mid_night_goes_on_the_same() -> String:
	for which in _worlds():
		for at in [[0, 12], [1, 6]]:
			var w = Walk.world(defs, which)
			_run_to(w, 23, 50)
			_run_to(w, int(at[0]), int(at[1]))
			var tw := _twins(w)
			for x in tw:
				_run_to(x, 3, 0)
			if Walk.digest(tw[0], defs) != Walk.digest(tw[1], defs):
				return "%s: twins at %02d:%02d differ by 03:00" % [which, int(at[0]), int(at[1])]
			_run_to(w, 3, 0)
			# (each through a save and a load first: a plan's keys come back from a load in the
			# codec's order, not the order they were made in, so only that is set aside)
			if Walk.digest(_twins(w)[0], defs) != Walk.digest(_twins(tw[0])[0], defs):
				return "%s: reloaded at %02d:%02d, it went on otherwise than the world never saved" % [which, int(at[0]), int(at[1])]
	return ""


## A skip begun at 01:09 first runs the rest of the night (every place's part not yet run, once),
## then the day step has the days; the night's mark is gone, and a skip ending in the small hours
## runs nothing of a night the day step lived.
func a_skip_mid_night_finishes_it() -> String:
	var w = Walk.world(defs, "fresh")
	_run_to(w, 23, 50)
	Night.LOG.clear()
	Night.logging = true
	_run_to(w, 1, 9)
	var before: int = Night.LOG.size()
	Skip.begin(w, defs)
	var after: int = Night.LOG.size()
	if after != (w.map.places.size() + 1) * Night.GROUPS or before >= after:
		return "%d parts before the skip, %d after (%d places and the rest)" % [before, after, w.map.places.size()]
	if Night.live(w):
		return "the night is still marked after the skip began"
	Chronicle_days(w, 2)
	Skip.finish(w, defs, 0)
	Night.LOG.clear()
	_run_to(w, 3, 0)
	Night.logging = false
	if not Night.LOG.is_empty():
		return "after the skip, %d parts of a night the day step lived" % Night.LOG.size()
	return ""


func Chronicle_days(w, n: int) -> void:
	load("res://sim/systems/chronicle.gd").run_days(w, defs, n)
