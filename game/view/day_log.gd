extends RefCounted
## 1.3 (world_report; the designer, 2026-12-27: "consider some debug reporting on game mechanic
## performance ... just for debugging, not as a game feature"): a line a game day for every map
## village, and one for the player, appended to user://logs/days.jsonl (debug builds only: the
## screen sets `enabled` from testing_build(); the public build isn't one and writes
## nothing). Read by game/tools/world_report.gd and scripts/world_report.py; pulled by
## scripts/deploy.sh with the game's own logs.
##
## Everything here is a read of the world (the simulation does no file IO and never calls this):
## once a game hour `sample` tallies who is in need and what their AI is doing about it, and at the
## day's turn `lines` reads the day's events and the villages as they stand. The tools run the same
## object over simulated days, so a phone's lines and a fresh world's are the same lines.
##
## A line (all small whole numbers, tenths, or short words; keys kept short, it is a log):
##   v 1, w world seed, c the map's cell ("" a world of one map), d the game day ended, s days it
##   covers (more after a jump), p place id ("pc" the player's line), n people,
##   fd food days a head (Places.food_days), fu fuel days (Priorities' fuel reckoning: the woodpile
##   and the hearths against the hearths' and lamps' burn), st {staple: count} in the stores,
##   bl buildings standing, pl plans begun, bu buildings finished, cr craft rounds, mk {item: n}
##   most made, ro rounds set out, ri rounds dealt here, fx far traders' deals here, ti / to {item: n}
##   goods in and out by trade, ra raids made by its people, rw war raids, rv raids suffered,
##   bo born, di {cause: n} deaths, ns / nc {need: hours} the household's hours in a stage of a body
##   need / in one that saps capacity, gn {need: {goal: samples}} what someone whose worst need sapped
##   capacity was doing (sampled hourly; only
##   people near the player or in the hourly tier: a far village's day step has no goals), sv the land's strain (severity, %), sk strain (whole).
##   The player's line: p "pc", home, alive, ns, nc.
##   1.3 (report_reasons), the reasons behind what villagers do, sampled hourly from the AI's own note
##   of each choice (AI.why: tier 1 and 2 people, not the player): rk {kind: hours} (n need, w want,
##   a aim, b a call or bond, c chore, i idle, ? none known, met: the need or want behind it already
##   met), rs {reason: hours} (the most common, "kind:what", a need with its stage), rm {goal: hours}
##   on a goal with no reason or a met one, gs {goal: hours} on a goal held STUCK_HOURS or more with
##   nothing to show for it (no event of theirs, nothing in or out of their pack, their work or plan
##   no further on), wp {goal: hours} with more than two of a household on one goal and one target;
##   fw {want: hours} a far (tier 3, or skipped) village's day by the want each piece of work served.
##   1.5 (report_loops; the designer: "take spear/put spear/take spear/put spear/etc"): lp {"name: thing": n}, the
##   times someone undid what they had just done and nothing came of it between: a thing taken into the pack and
##   put back (`watch`, looked at each game minute, tier 1 and 2 people, never the player), or a
##   pair of doings that undo each other (OPPOSITES), from the third undoing within LOOP_HOURS on.
##   1.3 (report_parity): a line p "parity" when villagers (anyone not the player) did something new
##   that day: pr processes worked, bu structures built, sp spells cast (ids; the first time this log
##   saw each).
##   1.6 (links_happen; systems/longing.gd): a line p "seek", the whole map's day: sk {need: [people short
##   of it, those of them who went after it, those of these better off for it than SEEK_BACK days
##   before]}, sw {"need.source": people} what they went after, live 1 when the day was lived (a
##   skipped day has no word of who drank, slept, or talked: only what `far_seeks` can tell).

const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Raids := preload("res://sim/systems/raids.gd")

const FILE := "days.jsonl"
const PREV := "days.prev.jsonl"
const DIR := "user://logs"
const MOST := 512 * 1024          # rotate past this (the two files hold about twice it)
const WEIGHT_MOST := 6            # a sample after a jump counts for at most this many hours (weight_most)
const TOP := 6                    # items listed in mk, ti, and to
const BODY := ["food", "water", "warmth", "rest"]   # the body's needs (hunger, thirst, cold, tiredness)
const AI := preload("res://sim/systems/ai.gd")
const Why := preload("res://sim/core/why.gd")
const Longing := preload("res://sim/systems/longing.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const HAD_KEYS := ["it", "sk", "kn", "spl", "st", "an", "fe", "lo", "se"]
const HAD_CHUNK := 40   # entries a "had" line at most (lines stay short)
const HAD_BYTES := 800  # and bytes: recipe and plan keys run ~30 bytes, so 40 of them passed 900 (check_report130)
const Building := preload("res://sim/systems/building.gd")
const STUCK_HOURS := 3            # a goal held this long with nothing to show for it is stuck (gs)
const LOOP_HOURS := 4             # an undoing longer after the doing than this is a change of mind, not a loop
const LOOP_LEAST := 3             # undoings in a row before they count (take, put, take, put)
## Pairs of events that undo each other, by the same person.
const OPPOSITES := {"hitched": "unhitched", "planned": "plan_cancelled", "pitched_tent": "struck_tent", "joined_group": "left_group",
		"lit": "doused", "boarded_raft": "left_raft", "chore_taken": "chore_dropped"}
## Events that are no use made of a thing in hand: its own moving about, and talk.
const NO_USE := ["took", "stored", "picked_up", "set_down", "took_back", "dropped_where", "chore_taken", "chore_dropped", "goal_set", "eat_chosen",
		"chatted", "heard", "stance_changed", "came_home", "need_stage", "need_met", "satisfied", "grumbled"]
const CROWD := 3                  # this many of a household on one goal and one target is a pile-up (wp)
const TOP_R := 8                  # reasons listed in rs (and wants in fw)
## Events that say someone did a process ("pr"), built ("bu"), or cast ("sp"): `did_ids` reads them.
const PARITY_DID := {"made": "pr", "made_nothing": "pr", "fed_animal": "pr", "fed_itself": "pr", "built": "bu", "cast": "sp",
		"enchanted": "sp", "lantern_charged": "sp", "sowed": "pr", "tended": "pr", "harvested": "pr", "field_cleared": "pr",
		"slaughtered": "pr", "tamed_animal": "pr", "snare_set": "pr", "snare_collected": "pr", "snare_reset": "pr",
		"searched_ruin": "pr", "tracks_found": "pr", "tracks_none": "pr", "buried_animal": "pr", "buried": "pr",
		"coin_struck": "pr", "ford_begun": "pr", "tended_planting": "pr", "sowed_sward": "pr", "sang_stump": "pr", "sang_wall": "pr", "song_failed": "pr"}
static var _by_defs = null
static var _proc_by := {}   # "<kind>:<detail>" -> process id, from the data (crop sown, animal work, snare work...)

const BUILD_KIND_SETTING := "foreverhome/build/kind"   # (MenuPanel's too: the build's kind on Settings)

## Whether this is a build that may keep the log: the designer's own ("Playtesting", project.godot as
## committed) or any debug engine. The phone's build runs the release engine (scripts/build_apk.sh), where
## OS.is_debug_build() is false, so that alone left the log off there. The public build says "Public Release".
static func testing_build() -> bool:
	return testing(OS.is_debug_build(), String(ProjectSettings.get_setting(BUILD_KIND_SETTING, "")))


static func testing(debug_engine: bool, kind: String) -> bool:
	return debug_engine or kind == "Playtesting"


var enabled := false              # write the file (main: testing_build())
var dir := DIR
var weight_most := WEIGHT_MOST   # (the tools' day step: 24, a sample a day standing for the day)
var most := MOST
var world_id := 0                 # the world these marks belong to (a new world starts afresh)
var _hour := -1
var _day := -1
var _mark := -1
var _homes := {}                  # person id -> home id when last sampled alive (deaths are told by it; kept)
var tally := {}                   # place -> {ns, nc, gn}
var last_usec := 0                # the last day's turn: lines made and written
var last_bytes := 0
var written := 0
var reasons := true               # note the AI's reasons (report_reasons): only ever in a testing build
var _from := -1                   # when this log began watching (a goal taken up before isn't judged)
var _ev_t := -1                   # events read up to (their time)
var _acted := {}                  # person id -> the last time they had something to show for it
var _marks := {}                  # person id -> [pack, work done, plan] at the last sample
var _seen := {}                   # "pr:id" -> true: what villagers were seen doing (the parity line)
var _packs := {}                  # person id -> [the pack's hash, {item: count}] at the last look (watch)
var _loops := {}                  # person id -> {thing: [the last turn's sign, its time, undoings in a row]}
var _loop_ev := -1                # how many events have been read (watch)
var _minute := -1
var _short := {}                  # need -> {person id: true}: short of it at some sample today (seek_line)
var _went := {}                   # need -> {person id: {source: true}}
var _levels := {}                 # person id -> [{need: level} at the end of each of the last SEEK_BACK days, oldest first]
var _had := {}       # "<key>:<id>" -> what the "had" lines have said already (a skill: its whole level)


func reset() -> void:
	_hour = -1
	_day = -1
	_mark = -1
	_homes = {}
	tally = {}
	_from = -1
	_ev_t = -1
	_acted = {}
	_marks = {}
	_seen = {}
	_had = {}
	_packs = {}
	_loops = {}
	_loop_ev = -1
	_minute = -1
	AI.why = {}
	AI.why_far = {}
	AI.why_who = {}
	_short = {}
	_went = {}
	_levels = {}
	_job = {}
	Why.did = {}


## Called by the screen whenever time may have run. Samples once a game hour and makes the day's
## lines at the first hour of a new day. Returns the lines made (written only when `enabled`).
func tick(world, defs) -> Array:
	if world.get_instance_id() != world_id:
		world_id = world.get_instance_id()
		reset()
	AI.why_on = reasons and testing_build()
	Why.on = AI.why_on
	if AI.why_on:
		watch(world, defs)
	var h: int = world.time / Clock.HOUR
	if h == _hour:
		return _step(world, defs) if not _job.is_empty() else []
	if _hour < 0:   # (the first look after a load: the day's count starts here)
		_hour = h
		_day = Clock.day(world.time)
		_mark = world.time
		_from = world.time
		_ev_t = world.time
		sample(world, defs, 0)
		return []
	var weight := mini(h - _hour, weight_most)
	_hour = h
	sample(world, defs, weight)
	var d := Clock.day(world.time)
	if d == _day:
		return []
	_finish(world, defs)   # (a day's lines still being made as the next one turned)
	_job = {"at": 0, "from": _mark, "to": world.time, "day": d - 1, "span": d - _day, "tally": tally, "far": AI.why_far, "out": []}
	AI.why_far = {}
	_day = d
	_mark = world.time
	tally = {}
	return [] if spread else _finish(world, defs)


## 1.7 (village_stutter): the day's lines made a piece a look (`spread`, the phone's: the whole of them at midnight
## was a pause of 50 ms and more): what happened first, a village at a time as it stands, the rest, and the file.
var spread := false
var _job := {}

func _step(world, defs) -> Array:
	var t0 := Time.get_ticks_usec()
	var j: Dictionary = _job
	var vs: Array = villages(world)
	var at: int = j.at
	j.at = at + 1
	var n: int = vs.size()
	if at == 0:
		j["parts"] = day_events(world, defs, j.from, j.to, _homes)
	elif at <= n:
		j.out.append(village_line(world, defs, String(vs[at - 1]), j))
	elif at == n + 1:
		j.out.append_array(last_lines(world, j))
		var par := parity_line(world, defs, j.from, j.to, j.day, j.span)
		if not par.is_empty():
			j.out.append(par)
	elif at == n + 2:
		if AI.why_on:
			j.out.append_array(had_lines(world, defs, j.day))
			j.out.append(seek_line(world, defs, j.day, j.span))
		AI.why_who = {}
		_prune(world)
	else:
		_job = {}
		if enabled:
			write(j.out)
		last_usec = Time.get_ticks_usec() - t0
		return j.out
	return []


func _finish(world, defs) -> Array:
	var t0 := Time.get_ticks_usec()
	var out := []
	while not _job.is_empty():
		out = _step(world, defs)
	last_usec = Time.get_ticks_usec() - t0
	return out


func _bucket(place: String) -> Dictionary:
	var b = tally.get(place)
	if b == null:
		b = {"ns": {}, "nc": {}, "gn": {}, "rk": {}, "rs": {}, "rm": {}, "gs": {}, "wp": {}, "lp": {}}
		tally[place] = b
	return b


## Once a game hour: each person's body needs in a stage (and in one that saps capacity), by home;
## and, for anyone not the player whose worst need saps capacity, the AI's goal of the moment.
func sample(world, defs, weight: int) -> void:
	var why: bool = reasons and AI.why_on and weight > 0 and not world.skipping
	if reasons and AI.why_on and weight > 0:
		_seeks(world, defs)
	if why:
		_read_events(world)
	var crowds := {}
	for e in world.living_people():
		if e.kind != "person" or not e.alive or e.ai.has("trader") or e.ai.has("undead"):
			continue
		var home: String = Places.home_id(world, e)
		_homes[e.id] = home
		if weight <= 0:
			continue
		var key := "pc" if e.id == world.pc else home
		if key == "" or Places.is_group_home(key):
			key = "band" if key != "" else "none"
		if why and e.id != world.pc and int(e.tier) < 3:
			_reason(world, defs, e, key, weight, crowds)
		var b = null
		var sapped := false
		for n in BODY:
			if not e.needs.has(n):
				continue
			var st: Dictionary = Needs.stage_of(defs, e, n)
			if st.is_empty():
				continue
			if b == null:
				b = _bucket(key)
			b.ns[n] = int(b.ns.get(n, 0)) + weight
			if _saps(st):
				b.nc[n] = int(b.nc.get(n, 0)) + weight
				sapped = true
		if not sapped or e.id == world.pc or int(e.tier) >= 3 or world.skipping:
			continue   # (worst is asked only of someone a body need saps)
		var worst: Array = Needs.worst(defs, e)
		if worst.is_empty() or not String(worst[0]) in BODY or not _saps(worst[1]):
			continue
		var goal := String(e.ai.get("goal", ""))
		if e.in_break:
			goal = "break:" + goal
		var g: Dictionary = b.gn.get(worst[0], {})
		g[goal] = int(g.get(goal, 0)) + 1
		b.gn[worst[0]] = g
	for ck in crowds:
		var c: Array = crowds[ck]
		if int(c[2]) >= CROWD:
			_inc(_bucket(String(c[0])).wp, String(c[1]), weight)


## 1.3 (report_reasons): the events since the last sample: each one's first party had something to
## show for that moment (a round made, a fire fed, a store filled...).
func _read_events(world) -> void:
	var i: int = world.events.size() - 1
	while i >= 0 and int(world.events[i].t) > _ev_t:
		i -= 1
	for j in range(i + 1, world.events.size()):
		var ev: Dictionary = world.events[j]
		if not ev.who.is_empty():
			_acted[int(ev.who[0])] = int(ev.t)
	_ev_t = world.time


## 1.5 (report_loops): once a game minute, who took up or put down what since the last look, and who did what an
## earlier doing of theirs undoes. A turn back (the sign changed) within LOOP_HOURS, with no event of theirs
## between that says the thing was put to use, is an undoing; LOOP_LEAST of them in a row and each counts.
func watch(world, defs) -> void:
	var m: int = world.time / 60
	if m == _minute or world.skipping:
		return
	_minute = m
	var used := {}   # person id -> true: they did something since the last look
	var acts := []   # [person id, thing, sign]
	var upto: int = world.events_purged + world.events.size()
	if _loop_ev < 0:
		_loop_ev = upto
	for j in range(maxi(0, _loop_ev - int(world.events_purged)), world.events.size()):
		var ev: Dictionary = world.events[j]
		if ev.who.is_empty():
			continue
		var k := String(ev.kind)
		var undoes := false
		for a: String in OPPOSITES:
			if k == a or k == OPPOSITES[a]:
				acts.append([int(ev.who[0]), a + "/" + OPPOSITES[a], 1 if k == a else -1])
				undoes = true
		if not undoes and not k in NO_USE:
			used[int(ev.who[0])] = true
	_loop_ev = upto
	for id in used:
		_loops.erase(id)
	for e in world.living_people():
		if e.kind != "person" or not e.alive or int(e.tier) >= 3 or e.ai.has("trader") or e.ai.has("undead"):
			continue
		var h := 0
		for st in e.inventory:
			h = h * 31 + hash(st.item) + int(st.qty) * 7919
		var was = _packs.get(e.id)
		if was != null and was[0] == h:
			continue
		var now := {}
		for st in e.inventory:
			now[String(st.item)] = int(now.get(String(st.item), 0)) + int(st.qty)
		_packs[e.id] = [h, now]
		if was == null or used.has(e.id):
			continue
		for item in now:
			if int(now[item]) != int(was[1].get(item, 0)):
				acts.append([e.id, item, 1 if int(now[item]) > int(was[1].get(item, 0)) else -1])
		for item in was[1]:
			if not now.has(item):
				acts.append([e.id, item, -1])
	for a in acts:
		_turn(world, defs, int(a[0]), String(a[1]), int(a[2]))


func _turn(world, _defs, id: int, thing: String, sign: int) -> void:
	var mine: Dictionary = _loops.get(id, {})
	_loops[id] = mine
	var was = mine.get(thing)
	if was == null or world.time - int(was[1]) > LOOP_HOURS * Clock.HOUR:
		mine[thing] = [sign, world.time, 0]
		return
	if int(was[0]) == sign:
		was[1] = world.time   # (more of the same: a second armful)
		return
	mine[thing] = [sign, world.time, int(was[2]) + 1]
	var n: int = mine[thing][2]
	var e = world.entities.get(id)
	if n < LOOP_LEAST or e == null or id == world.pc:
		return
	var home: String = Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return
	_inc(_bucket(home).lp, "%s: %s" % [e.name, thing], LOOP_LEAST if n == LOOP_LEAST else 1)


## 1.6 (links_happen): what a household want or a chore is for: the need behind it, by the reason's own
## name (AI.WHY_WANT, WHY_CHORE) or the day step's (Chronicle._served).
const SEEK_FOR := {"food": "food", "sell": "food", "fields": "food", "lay_by": "food", "meals": "food", "farm": "food", "share": "food", "water": "water",
		"fuel": "warmth", "fire": "warmth", "clothes": "warmth", "cold": "warmth", "garments": "warmth"}
const SEEK_BACK := 3

## Who is short of what now (a stage of a body need; below content for one Longing knows), and what
## they are after (the AI's note of their choice; the day step's by person, AI.why_who).
func _seeks(world, defs) -> void:
	for e in world.living_people():
		if e.kind != "person" or not e.alive or e.id == world.pc or e.ai.has("trader") or e.ai.has("undead"):
			continue
		var home: String = Places.home_id(world, e)
		if home == "" or Places.is_group_home(home):
			continue
		for n in e.needs:
			if Longing.short_of(defs, e, n) > 0.0 if n in Longing.NEEDS else not Needs.stage_of(defs, e, n).is_empty():
				_mark_seek(_short, n, e.id, "")
		var r = AI.why.get(e.id)
		if r != null and int(e.tier) < 3 and String(r[0]) == String(e.ai.get("goal", "")):
			var goal := String(r[0])
			var p := String(r[1]).split(":")
			if p[0] == "o":
				_mark_seek(_went, p[1], e.id, p[2])
			elif p[0] == "n" and p.size() > 2 and p[2] != "-":
				_mark_seek(_went, p[1], e.id, goal)
			elif p.size() > 1 and SEEK_FOR.has(p[1]):
				_mark_seek(_went, SEEK_FOR[p[1]], e.id, p[1])
			for s in Longing.SOURCES:   # (what answers a need by its own scoring: arms, the watch)
				if String(s.get("by", "")) == goal and p[0] != "n":
					_mark_seek(_went, String(s.need), e.id, String(s.id))
	for id in AI.why_who:
		for want in AI.why_who[id]:
			var p := String(want).split(":")
			if p[0] == "own":
				_mark_seek(_went, p[1], id, p[2])
			elif SEEK_FOR.has(want):
				_mark_seek(_went, SEEK_FOR[want], id, want)
	AI.why_who = {}


static func _mark_seek(d: Dictionary, need: String, id: int, src: String) -> void:
	if not d.has(need):
		d[need] = {}
	if not d[need].has(id):
		d[need][id] = {}
	if src != "":
		d[need][id][src] = true


## The day's "seek" line, and the day's levels kept for the next ones.
func seek_line(world, defs, day: int, span: int) -> Dictionary:
	var sk := {}
	var sw := {}
	for n in _short:
		var went := 0
		var eased := 0
		for id in _short[n]:
			var srcs: Dictionary = _went.get(n, {}).get(id, {})
			if srcs.is_empty():
				continue
			went += 1
			for s in srcs:
				_inc(sw, "%s.%s" % [n, s], 1)
			var e = world.entities.get(id)
			var was: Array = _levels.get(id, [])
			if e != null and e.alive and not was.is_empty() and (float(e.needs.get(n, 0.0)) > float(was[0].get(n, 100.0)) or (n in Longing.NEEDS and Longing.short_of(defs, e, n) <= 0.0)):
				eased += 1
		sk[n] = [_short[n].size(), went, eased]
	var levels := {}
	for e in world.living_people():
		if e.kind == "person" and e.id != world.pc:
			var was: Array = _levels.get(e.id, [])
			was.append(e.needs.duplicate())
			levels[e.id] = was.slice(-SEEK_BACK)
	_levels = levels
	_short = {}
	_went = {}
	return {"v": 1, "w": int(world.world_seed), "c": String(world.cell), "d": day, "s": span, "p": "seek", "live": 0 if world.skipping else 1, "sk": sk, "sw": sw}


## 1.3 (report_reasons): one person's goal of the moment, by the reason the AI noted when it chose it.
func _reason(world, defs, e, key: String, weight: int, crowds: Dictionary) -> void:
	var r = AI.why.get(e.id)
	var goal := String(e.ai.get("goal", ""))
	if r == null or String(r[0]) != goal:
		return   # (not chosen since the log began, or chosen in a way the think didn't make: a fight, a raft)
	var b := _bucket(key)
	var reason := String(r[1])
	var parts := reason.split(":")
	var kind := parts[0]
	var label := ":".join(parts.slice(0, 3 if kind == "n" else 2))
	if met(world, defs, e, parts):
		kind = "met"
	_inc(b.rk, kind, weight)
	_inc(b.rs, label, weight)
	if kind == "?" or kind == "met":
		_inc(b.rm, goal, weight)
	var mark := [_pack(e), _done(e), _plan_mark(world, defs, String(r[3]))]
	var was = _marks.get(e.id)
	_marks[e.id] = mark
	if was != null and was != mark:
		_acted[e.id] = world.time
	var since := int(r[2])
	if since >= _from and world.time - since >= STUCK_HOURS * Clock.HOUR and int(_acted.get(e.id, -1)) <= since:
		_inc(b.gs, goal, weight)
	if key != "band" and key != "none":
		var ck := "%s|%s|%s" % [key, goal, String(r[3])]
		var c: Array = crowds.get(ck, [key, goal, 0])
		c[2] = int(c[2]) + 1
		crowds[ck] = c


## Whether the need or want behind a reason is already met (reads only: the need's stage now, the
## household's wants as already worked out this hour).
static func met(world, defs, e, parts: PackedStringArray) -> bool:
	if parts.size() < 3:
		return false
	if parts[0] == "n":
		if parts[2] == "night" or not e.needs.has(parts[1]):
			return false
		var d: Dictionary = defs.get_def("needs", parts[1])
		return AI.urgency(d, Needs.stage_of(defs, e, parts[1]), float(e.needs[parts[1]])) <= 0.0
	if parts[0] == "w" and parts[2].is_valid_float():
		var pri = Priorities.peek(world, Places.home_id(world, e))
		return pri != null and not (pri as Dictionary).has(parts[1])
	return false


static func _pack(e) -> int:
	var n := 0
	for st in e.inventory:
		n += int(st.qty)
	return n


static func _done(e) -> float:
	if e.action == null or not e.action is Dictionary:
		return -1.0
	return float(e.action.get("done", -1.0))


static func _plan_mark(world, defs, target: String) -> float:
	if not target.begins_with("plan:") and not target.begins_with("claim:plan:") and not target.begins_with("claim:supply:"):
		return -1.0
	var bits := target.split(":")
	var id := int(bits[2]) if bits.size() > 2 and bits[0] == "claim" else int(bits[1])
	var pl = Building.get_plan(world, id)
	if pl == null:
		return -2.0
	var short := 0
	var miss: Dictionary = Building.missing(defs, pl)
	for k in miss:
		short += int(miss[k])
	return float(pl.get("labour", 0.0)) + 100000.0 * short


## The day's parity line: what villagers did that this log hadn't seen them do before ({} if nothing).
func parity_line(world, defs, from: int, to: int, day: int, span := 1) -> Dictionary:
	var got := {}
	var i: int = world.events.size() - 1
	while i >= 0 and int(world.events[i].t) > from:
		i -= 1
	for j in range(i + 1, world.events.size()):
		var ev: Dictionary = world.events[j]
		if int(ev.t) > to:
			break
		if ev.who.is_empty() or int(ev.who[0]) == world.pc or not PARITY_DID.has(String(ev.kind)):
			continue
		if String(ev.kind) == "fed_itself" and not _not_pcs(world, ev):
			continue
		var key := did_key(ev, defs)
		if key != "":
			_saw(got, key)
	for key in Why.did:
		_saw(got, String(key))
	Why.did = {}
	if got.is_empty():
		return {}
	var out := {"v": 1, "w": int(world.world_seed), "c": String(world.cell), "d": day, "s": span, "p": "parity"}
	out.merge(got)
	return out


func _saw(got: Dictionary, key: String) -> void:
	if _seen.has(key):
		return
	_seen[key] = true
	var cat := key.get_slice(":", 0)
	var l: Array = got.get(cat, [])
	l.append(key.substr(cat.length() + 1))
	got[cat] = l


## A cat feeding itself counts for its village, not the player's home.
static func _not_pcs(world, ev: Dictionary) -> bool:
	var a = world.entities.get(int(ev.who[0]))
	if a == null:
		return true
	var pc = world.pc_entity()
	var home: String = Places.home_id(world, pc) if pc != null else ""
	return home == "" or int(world.place_ids.get(home, -1)) != int(a.owner)


## What an event says was done, as "pr:<process>", "bu:<structure>", or "sp:<spell>" ("" for nothing
## known). The first party did it (a burial with no one but the body: nobody).
static func did_key(ev: Dictionary, defs) -> String:
	var data: Dictionary = ev.data
	var k := String(ev.kind)
	match k:
		"made", "made_nothing", "fed_animal", "fed_itself":
			return _k("pr", String(data.get("process", "")))
		"built":
			return _k("bu", String(data.get("type", "")))
		"cast", "enchanted":
			return _k("sp", String(data.get("spell", "")))
		"lantern_charged":
			return _k("sp", String(data.get("spell", ""))) if data.has("spell") else "pr:wake_lantern"
		"buried":
			if (ev.who as Array).size() < 2:
				return ""
		"sang_wall":
			return "pr:sing_thorn_gate" if data.has("gate") else "pr:sing_thornwall"
	var procs := _procs(defs)
	match k:
		"sowed":
			return _k("pr", String(procs.get("plants:" + String(data.get("crop", "")), "")))
		"slaughtered", "tamed_animal":
			return _k("pr", String(procs.get(("slaughter:" if k == "slaughtered" else "tame:") + String(data.get("animal", "")), "")))
		"snare_set", "snare_collected", "snare_reset":
			return _k("pr", String(procs.get("snare:%s:%s" % [k.get_slice("_", 1).trim_suffix("ed"), String(data.get("trap", ""))], "")))
	return _k("pr", String(procs.get(k, "")))


static func _k(cat: String, id: String) -> String:
	return "" if id == "" else cat + ":" + id


## Event kind (or "<work>:<detail>") -> the process it stands for, from the data, kept per defs.
static func _procs(defs) -> Dictionary:
	if _by_defs == defs:
		return _proc_by
	_by_defs = defs
	_proc_by = {}
	var flag := {"crop_work": {"tend": "tended", "harvest": "harvested", "clear": "field_cleared"}, "searches": "searched_ruin",
			"tracks": "tracks_found", "buries": "buried_animal", "buries_body": "buried", "mints": "coin_struck", "breaks_ford": "ford_begun"}
	for id in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", id)
		if d.has("plants"):
			_proc_by["plants:" + String(d.plants)] = id
		var aw = d.get("animal_work")
		if aw is Dictionary and String(aw.get("work", "")) in ["slaughter", "tame"]:
			_proc_by["%s:%s" % [aw.work, aw.get("animal", "")]] = id
		if d.has("snare"):
			_proc_by["snare:%s:%s" % [d.snare, d.get("trap", "")]] = id
		for f in flag:
			if d.has(f):
				if flag[f] is Dictionary:
					var ev = flag[f].get(String(d[f]))
					if ev != null:
						_proc_by[ev] = id
				else:
					_proc_by[flag[f]] = id
	_proc_by["tracks_none"] = _proc_by.get("tracks_found", "")
	_proc_by["tended_planting"] = "tend_planting" if defs.get_def("processes", "tend_planting") != null else ""
	_proc_by["sowed_sward"] = "sow_fescue" if defs.get_def("processes", "sow_fescue") != null else ""
	_proc_by["sang_stump"] = "sing_stump" if defs.get_def("processes", "sing_stump") != null else ""
	return _proc_by


## At the day's turn: the dead and the gone let go of.
func _prune(world) -> void:
	for d in [AI.why, _acted, _marks]:
		for id in d.keys():
			var e = world.entities.get(id)
			if e == null or not e.alive:
				d.erase(id)


static func _saps(st: Dictionary) -> bool:
	var fx: Dictionary = st.get("effects", {})
	return fx.has("capacity") or fx.has("kills_after_hours") or fx.has("forced_sleep")


static func _item(k) -> String:
	return String(k).get_slice("+", 0)


static func _add_items(into: Dictionary, items) -> void:
	if not items is Dictionary:
		return
	for k in items:
		var it := _item(k)
		into[it] = int(into.get(it, 0)) + int(items[k])


static func _top(d: Dictionary, most := TOP) -> Dictionary:
	var ks := d.keys()
	ks.sort_custom(func(a, b): return int(d[a]) > int(d[b]) or (int(d[a]) == int(d[b]) and String(a) < String(b)))
	var out := {}
	for i in mini(most, ks.size()):
		out[ks[i]] = int(d[ks[i]])
	return out


static func _top_f(d: Dictionary, most: int) -> Dictionary:
	var ks := d.keys()
	ks.sort_custom(func(a, b): return float(d[a]) > float(d[b]) or (float(d[a]) == float(d[b]) and String(a) < String(b)))
	var out := {}
	for i in mini(most, ks.size()):
		out[ks[i]] = d[ks[i]]
	return out


static func _r1(x: float) -> float:
	return snappedf(minf(x, 9999.0), 0.1) if x < 100.0 else float(roundi(minf(x, 9999.0)))


## The villages this world's lines are for: every map place with a place entity.
## 1.3 (report_parity): what villagers had to work with today, for "never had the chance": the
## items in their packs and every village's stores (`it`), each skill's best level (`sk`), the
## recipes and plans known (`kn`), spells (`spl`), lore (`lo`), the stations standing in villages
## (`st`), the animals kept (`an`) and roaming keeperless (`fe`), and the season (`se`). Anyone with a
## home but the player. Read only; once a day, debug builds only.
static func had_now(world, defs) -> Dictionary:
	var out := {}
	for k in HAD_KEYS:
		out[k] = {}
	out.se[Clock.season(world.time, defs.config.calendar)] = 1
	for e in world.living_people():
		if e.id == world.pc or Places.home_id(world, e) == "":
			continue
		for st in e.inventory:
			out.it[String(st.item)] = 1
		for sk in e.skills:
			out.sk[String(sk)] = maxi(int(out.sk.get(String(sk), 0)), int(floor(float(e.skills[sk]))))
		for key in Knowledge.known(defs, e):
			out.kn[String(key)] = 1
		for sp in e.spells:
			out.spl[String(sp)] = 1
		for lo in e.ai.get("lore", []):
			out.lo[String(lo)] = 1
	for pid in villages(world):
		for s in Places.in_area(world, Places.area(world, pid)):
			var sd: Dictionary = defs.get_def("structures", String(s.type))
			for tag in sd.get("station_tags", []):
				out.st[String(tag)] = 1
			if s.get("storage") is Array:
				for st in s.storage:
					out.it[String(st.item)] = 1
	for id in world.entity_ids():
		var a = world.entities[id]
		if a.kind != "animal" or not a.alive or not defs.get_def("animals", String(a.animal)).has("livestock"):
			continue
		if int(a.owner) >= 0:
			out.an[String(a.animal)] = 1
		else:
			out.fe[String(a.animal)] = 1
	return out


## The day's "had" lines: only what is new since the last (a skill when its best whole level rises).
func had_lines(world, defs, day: int) -> Array:
	var now := had_now(world, defs)
	var fresh := []
	for k in HAD_KEYS:
		for id in now[k]:
			var key := "%s:%s" % [k, id]
			var v: int = int(now[k][id])
			if not _had.has(key) or (k == "sk" and v > int(_had[key])):
				_had[key] = v
				fresh.append([k, String(id), v])
	var out := []
	var l := {}
	for f in fresh:
		if l.is_empty():
			l = {"v": 1, "w": int(world.world_seed), "c": String(world.cell), "d": day, "p": "had"}
		if f[0] == "sk":
			var m: Dictionary = l.get("sk", {})
			m[f[1]] = f[2]
			l["sk"] = m
		else:
			var a: Array = l.get(f[0], [])
			a.append(f[1])
			l[f[0]] = a
		if _entries(l) >= HAD_CHUNK or JSON.stringify(l).length() >= HAD_BYTES:
			out.append(l)
			l = {}
	if not l.is_empty():
		out.append(l)
	return out


static func _entries(l: Dictionary) -> int:
	var n := 0
	for k in HAD_KEYS:
		if l.has(k):
			n += (l[k] as Dictionary).size() if l[k] is Dictionary else (l[k] as Array).size()
	return n


static func villages(world) -> Array:
	var out := []
	for pl in world.map.places:
		if world.place_ids.has(String(pl.id)):
			out.append(String(pl.id))
	return out


## The day's lines: events with t in (from, to], the villages as they stand now, the hourly tally.
func lines(world, defs, from: int, to: int, day: int, span := 1) -> Array:
	var job := {"day": day, "span": span, "tally": tally, "far": AI.why_far, "parts": day_events(world, defs, from, to, _homes)}
	var out := []
	for pid in villages(world):
		out.append(village_line(world, defs, String(pid), job))
	out.append_array(last_lines(world, job))
	return out


## One village's line of the day `job` tells of.
static func village_line(world, defs, pid: String, job: Dictionary) -> Dictionary:
	var staples: Array = defs.config.get("news", {}).get("price_items", []).duplicate()
	staples.append("coin")
	var line := {"v": 1, "w": int(world.world_seed), "c": String(world.cell), "d": job.day, "s": job.span, "p": pid}
	line.merge(snapshot(world, defs, pid, Raids.per_day_food(defs), staples))
	line.merge(job.parts.get(pid, {}))
	var b: Dictionary = job.tally.get(pid, {})
	for k in ["ns", "nc", "gn", "rk"]:
		if not b.get(k, {}).is_empty():
			line[k] = b[k]
	for k in ["rs", "rm", "gs", "wp", "lp"]:
		if not b.get(k, {}).is_empty():
			line[k] = _top(b[k], TOP_R if k == "rs" else TOP)
	var fw: Dictionary = job.far.get(pid, {})
	if not fw.is_empty():
		var fr := {}
		for k in fw:
			fr[k] = _r1(float(fw[k]))
		line["fw"] = _top_f(fr, TOP_R)
	return line


## The bands' line, if they did anything, and the player's.
static func last_lines(world, job: Dictionary) -> Array:
	var out := []
	if job.parts.has("band"):
		var bl := {"v": 1, "w": int(world.world_seed), "c": String(world.cell), "d": job.day, "s": job.span, "p": "bands"}
		bl.merge(job.parts.band)
		out.append(bl)
	var pc = world.pc_entity()
	var pl := {"v": 1, "w": int(world.world_seed), "c": String(world.cell), "d": job.day, "s": job.span, "p": "pc",
			"home": Places.home_id(world, pc) if pc != null else "", "alive": 1 if pc != null and pc.alive else 0}
	var pb: Dictionary = job.tally.get("pc", {})
	for k in ["ns", "nc"]:
		if not pb.get(k, {}).is_empty():
			pl[k] = pb[k]
	out.append(pl)
	return out


## A village as it stands: people, food and fuel days, staples in its stores, buildings, plans, strain.
static func snapshot(world, defs, pid: String, per: float, staples: Array) -> Dictionary:
	var area: Rect2i = Places.area(world, pid)
	var fd: Dictionary = Places.food_days(world, defs, pid, per)
	var stacks: Array = Places.stock(world, defs, area)
	var st := {}
	for it in staples:
		st[it] = 0
	for s in stacks:
		var it := _item(s.item)
		if st.has(it):
			st[it] = int(st[it]) + int(s.qty)
	var burn: float = Priorities.burn_per_day(world, defs, area) + Places.lamps_burn_per_day(world, defs, area)
	var fuel: float = float(Priorities.fuel_in(defs, stacks)) + Priorities.held_in_hearths(world, defs, area)
	var bl := 0
	for s in Places.in_area(world, area):
		var d: Dictionary = defs.get_def("structures", s.type)
		if not bool(d.get("loose", false)) and not bool(d.get("grave", false)) and not d.has("grows"):
			bl += 1
	var pl := 0
	for p in world.plans:
		if area.grow(8).has_point(Vector2i(int(p.pos[0]), int(p.pos[1]))):
			pl += 1
	var sev: float = Strain.severity(world, defs, pid)
	return {"n": int(fd.people), "fd": _r1(float(fd.days)), "fu": _r1(fuel / burn) if burn > 0.0 else -1, "st": st,
			"bl": bl, "pl": pl, "sv": roundi(sev * 100.0), "sk": roundi(Strain.strain_of(world, pid)),
			"sp": roundi(load("res://sim/systems/spoil.gd").coming(world, defs, pid))}   # 1.7: the strain its dug ground alone will hold it at


static func _part(parts: Dictionary, pid: String) -> Dictionary:
	var p = parts.get(pid)
	if p == null:
		p = {}
		parts[pid] = p
	return p


static func _inc(p: Dictionary, k: String, n := 1) -> void:
	p[k] = int(p.get(k, 0)) + n


static func _sub(p: Dictionary, k: String) -> Dictionary:
	var d = p.get(k)
	if d == null:
		d = {}
		p[k] = d
	return d


## What the counts of `day_events` are called where they are drawn over time (the report's `metric_words`).
const METRIC_WORDS := {"il": "Fell ill", "ij": "Injured", "aa": "Set upon by animals", "pa": "Set upon by people",
		"mi": "People who came", "mo": "People who left", "fc": "Fires caught", "bd": "Buildings burned down", "th": "Thefts",
		"rj": "Raids for a grudge", "rg": "Raids for greed, by bands", "wl": "Robberies on the road"}


## The village someone belongs to, the dead too ("" for none, or a band).
static func _home_of(world, homes: Dictionary, who: int) -> String:
	var home := String(homes.get(who, ""))
	if home == "" and not homes.has(who):
		var e = world.entities.get(who)
		if e == null or not e.kind in ["person", "child"]:
			return ""
		home = Places.home_id(world, e)
	return home if world.place_ids.has(home) else ""


## The day's events (t in (from, to]: the day step records a day's at its first second), by village:
## made, built, traded, raided, born, died; 1.7 (report_metrics) also fell ill (`il`), were hurt (`ij`), were set
## upon by animals (`an`) or people (`pa`), came (`mi`) and went (`mo`), and fires caught (`fc`), buildings burned
## down (`bd`), and thefts (`th`). `homes` (person id -> home
## id) tells who belonged where, for the dead too; anyone else is looked up.
static func day_events(world, defs, from: int, to: int, homes := {}) -> Dictionary:
	var parts := {}
	var struck := {}   # who was last struck by whom ("animal" or "person"): what wounds somebody died of
	var set_on := {}   # "who|kind" already counted today
	var i: int = world.events.size() - 1
	while i >= 0 and int(world.events[i].t) > from:
		i -= 1
	for j in range(i + 1, world.events.size()):
		var ev: Dictionary = world.events[j]
		if int(ev.t) > to:
			break
		var k := String(ev.kind)
		var data: Dictionary = ev.data
		match k:
			"made", "built", "died":
				if ev.who.is_empty():
					continue
				var who := int(ev.who[0])
				var home := String(homes.get(who, ""))
				if home == "" and not homes.has(who):
					var e = world.entities.get(who)
					home = Places.home_id(world, e) if e != null else ""
				if home == "" or Places.is_group_home(home) or not world.place_ids.has(home):
					continue
				var p := _part(parts, home)
				if k == "made":
					var pd: Dictionary = defs.get_def("processes", String(data.get("process", "")))
					if String(pd.get("kind", "")) == "craft":
						_inc(p, "cr")
						_add_items(_sub(p, "mk"), data.get("made", {}))
				elif k == "built":
					var sd: Dictionary = defs.get_def("structures", String(data.get("type", "")))
					if not bool(sd.get("grave", false)) and not sd.has("grows") and not bool(sd.get("loose", false)):
						_inc(p, "bu")   # (a grave or a planting isn't a building)
				else:
					var cause := String(data.get("cause", "?"))
					_inc(_sub(p, "di"), "animals" if cause == "wounds" and String(struck.get(who, "")) == "animal" else cause)
			"attacked":
				if ev.who.size() < 2:
					continue
				var by = world.entities.get(int(ev.who[0]))
				var what := "animal" if by != null and by.kind == "animal" else "person"
				struck[int(ev.who[1])] = what
				var hurt := _home_of(world, homes, int(ev.who[1]))
				var once := "%d|%s" % [int(ev.who[1]), what]
				if hurt != "" and not set_on.has(once):
					set_on[once] = true
					_inc(_part(parts, hurt), "aa" if what == "animal" else "pa")   # (not "an": the animals a village had, HAD_KEYS)
			"fell_ill", "injured":
				var ill := "" if ev.who.is_empty() else _home_of(world, homes, int(ev.who[0]))
				if ill != "":
					_inc(_sub(_part(parts, ill), "il" if k == "fell_ill" else "ij"), String(data.get("disease" if k == "fell_ill" else "injury", "?")))
			"moved", "exodus":
				var many: int = 1 if k == "moved" else ev.who.size()
				var left := String(data.get("from" if k == "moved" else "place", ""))
				if world.place_ids.has(left):
					_inc(_part(parts, left), "mo", many)
				if world.place_ids.has(String(data.get("to", ""))):
					_inc(_part(parts, String(data.to)), "mi", many)
			"joined", "left":
				if world.place_ids.has(String(data.get("place", ""))):
					_inc(_part(parts, String(data.place)), "mi" if k == "joined" else "mo")
			"fire_caught", "burned_down", "theft":
				if world.place_ids.has(String(data.get("place", ""))):
					_inc(_part(parts, String(data.place)), {"fire_caught": "fc", "burned_down": "bd", "theft": "th"}[k])
			"round_set":
				_inc(_part(parts, String(data.get("from", ""))), "ro")
			"round_dealt":
				var a := _part(parts, String(data.get("from", "")))
				var b := _part(parts, String(data.get("to", "")))
				_inc(b, "ri")
				_add_items(_sub(a, "ti"), data.get("bought", {}))
				_add_items(_sub(a, "to"), data.get("sold", {}))
				_add_items(_sub(b, "ti"), data.get("sold", {}))
				_add_items(_sub(b, "to"), data.get("bought", {}))
			"trader_dealt":
				var v := _part(parts, String(data.get("place", "")))
				_inc(v, "fx")
				_add_items(_sub(v, "ti"), data.get("sold", {}))
				_add_items(_sub(v, "to"), data.get("bought", {}))
			"raided":
				var raider := String(data.get("place", ""))
				if world.place_ids.has(raider):
					_inc(_part(parts, raider), "rw" if data.has("war") or data.has("led") else ("rj" if data.has("grudge") else "ra"))
				elif Places.is_group_home(raider) or raider == "":   # (or a band the news told of: Story._told_raid)
					_inc(_part(parts, "band"), "ra")   # (all of them; of those, `rg` for greed and `rj` for a grudge)
					if data.has("greed") or data.has("grudge"):
						_inc(_part(parts, "band"), "rg" if data.has("greed") else "rj")
				var victim := String(data.get("from", ""))
				if victim != "":
					_inc(_part(parts, victim), "rv")
			"waylaid":   # 1.7 (raids_by_kind): traders stopped on the road by a band
				_inc(_part(parts, "band"), "wl")
			"born":
				_inc(_part(parts, String(data.get("place", ""))), "bo")
	for pid in parts:
		var p: Dictionary = parts[pid]
		for kk in ["mk", "ti", "to"]:
			if p.has(kk):
				p[kk] = _top(p[kk])
	return parts


## Appends the lines, rotating first past `most` bytes (as the Arena's log does). False if it
## could not be written.
func write(out: Array) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(FILE)
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		var size := f.get_length() if f != null else 0
		f = null
		if size > most:
			var prev := dir.path_join(PREV)
			if FileAccess.file_exists(prev):
				DirAccess.remove_absolute(prev)
			DirAccess.rename_absolute(path, prev)
	var fo := FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
	if fo == null:
		return false
	fo.seek_end()
	last_bytes = 0
	for line in out:
		var s := JSON.stringify(line)
		fo.store_line(s)
		last_bytes += s.length() + 1
	fo.close()
	written += out.size()
	return true


## The lines in a days file, oldest first (tools and checks).
static func read(path: String) -> Array:
	var out := []
	if not FileAccess.file_exists(path):
		return out
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var v = JSON.parse_string(line)
		if v is Dictionary:
			out.append(v)
	return out
