extends SceneTree
## 0.83.2 playtest fix (guard0832; sim/systems/services.gd's `_done_since`/`_guarded`, combat.gd's
## `_deed`, groups.gd's `end_if_empty`/`end_empty`, needs.gd's `die`, codec.gd's load): a hunter's
## guard pledge for a village is kept by killing or subduing one hostile, or one of a band, near it,
## read by where the deed was done (the dead have no `pos`); killing a band's last people at their
## camp keeps it; killing a raider near the place keeps it; killing one far off doesn't; a band with
## nobody living left ends at once (live, and on load: an older world heals), not at midnight. With
## the designer's pull (pull-1, skipped cleanly when absent): the Redbank band, both
## killed at their camp, is gone on load and Southdale's guard is kept within the hour, and paid.
## tests/test_guard0832.py runs it.
##   godot --headless --path game --script res://tools/check_guard0832.gd -- [--only name] [--pulls <dir>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Sight := preload("res://sim/systems/sight.gd")
const Services := preload("res://sim/systems/services.gd")
const Social := preload("res://sim/systems/social.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

const PULL := "pull-1"

var defs: Defs
var pulls := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	pulls = String(args.get("pulls", ""))
	var failed := 0
	var names := ["kept_by_the_band_at_its_camp", "kept_by_a_raider_near", "not_kept_far_off", "an_empty_band_ends", "the_playtest_guard"]
	if args.has("only"):
		names = [String(args.only)]
	for name in names:
		var t0 := Time.get_ticks_msec()
		var got = call(name)
		var msg: String = got if got is String else "a script error (see above)"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg) + "  (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	Sim.run(w, defs, 60)
	return w


## A village other than the player's home with people in it.
func _village(w: World) -> String:
	var out := []
	for p in w.place_ids:
		if String(p) != "homestead" and not Places.members(w, String(p)).is_empty():
			out.append(String(p))
	out.sort()
	return out[0] if not out.is_empty() else ""


## A wild tile with room about it, `margin` from every place's area, near `pid`'s west edge.
func _wild_near(w: World, pid: String, margin: int) -> Vector2i:
	var area: Rect2i = Places.area(w, pid)
	return Duel.wild_tile(w, Vector2i(area.position.x - margin, area.get_center().y), margin)


## A band of `n` (not hostile: at home in their camp, as the Redbank band was) camped at `at`.
func _band(w: World, at: Vector2i, n: int):
	var party := []
	for i in n:
		var e = Duel.person(w, defs, "Camper%d" % i, at, ["spear"], "defensive", "melee")
		e.ai["wandering"] = {"since": w.time, "from": ""}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return null
	var g = Groups.group_of(w, party[0])
	g.pos = at   # (the camp where the check wants it: Places.camp_rect reads the group's pos)
	for e in party:
		e.pos = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at)
		e.tier = 1
		e.action = null
	w._home_cache = {}
	w.touch_bonds()
	return g


func _pledge(w: World, pid: String, what: String, at: Vector2i) -> Dictionary:
	var asker = Places.members(w, pid)[0]
	var pl := {"svc": "hunter", "task": "guard", "kind": "service", "for": asker.id, "who": -1, "place": pid, "t": w.time,
			"until": w.time + 2 * Clock.DAY, "u": 700, "want": 0, "done": 0, "what": what, "x": at.x, "y": at.y}
	w.pc_entity().ai["pledge"] = pl
	return pl


func _beside(w: World, pc, e) -> void:
	pc.pos = Places.free_beside(w, Rect2i(e.pos, Vector2i.ONE), e.pos)


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind and int(ev.t) >= since)


func _kept(w: World, pc, pl: Dictionary, since: int) -> String:
	Services.pledge_hour(w, defs, pc, pl)
	var kept := _events(w, "pledge_kept", since).filter(func(ev): return int(ev.who[0]) == pc.id and String(ev.data.task) == "guard")
	if kept.size() != 1:
		return "no pledge_kept (released %d, broken %d)" % [_events(w, "pledge_released", since).size(), _events(w, "pledge_broken", since).size()]
	if pc.ai.has("pledge"):
		return "the pledge stayed"
	return ""


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


# --- scenarios -------------------------------------------------------------------------------------

## A band camped near a village, not hostile (at home in its camp); the player pledges to guard the
## village and kills both of the band at their camp: the band ends at the last death, Sight no longer
## sees it, and the pledge is kept. The deed's place is on the event; with it taken out (an older
## save's events) the band the dead were of, by its camp, still counts.
func kept_by_the_band_at_its_camp() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var pid := _village(w)
	if pid == "":
		return "no village"
	var at := _wild_near(w, pid, 12)
	if at.x < 0:
		return "no wild ground near %s" % pid
	var g = _band(w, at, 2)
	if g == null:
		return "no band"
	var area: Rect2i = Places.area(w, pid)
	if not area.grow(Sight.THREAT_NEAR).intersects(Places.camp_rect(g)):
		return "the camp at %s isn't near %s" % [at, pid]
	if Sight._threat(area, Sight._dangers(w)).is_empty():
		return "%s sees no band camped near" % pid
	var t0 := w.time
	var pl := _pledge(w, pid, "band", at)
	var folk: Array = Groups.members(w, g)
	_beside(w, pc, folk[0])
	Combat._kill(w, defs, pc, folk[0])
	if not g.alive:
		return "the band ended with one of it left"
	_beside(w, pc, folk[1])
	Combat._kill(w, defs, pc, folk[1])
	if g.alive or _events(w, "disbanded", t0).filter(func(ev): return int(ev.who[0]) == g.id).size() != 1:
		return "the band lives on with nobody in it"
	var k: Array = _events(w, "killed", t0)
	if k.size() != 2 or not k[0].data.has("x") or int(k[0].data.get("band", -1)) != g.id:
		return "the killings don't say where or whose: %s" % [k]
	# an older save's events (no place, no band): the band they died of, by its camp
	for ev in k:
		for key in ["x", "y", "band", "foe"]:
			ev.data.erase(key)
	if not Services._done_since(w, pc, pid, "guard", int(pl.t)):
		return "the older events didn't count"
	var reach: Dictionary = Sight._threat(area, Sight._dangers(w))
	if not reach.is_empty() and String(reach.what) == "band" and Vector2i(int(reach.x), int(reach.y)) == Places.camp_rect(g).get_center():
		return "%s still sees the band camped near" % pid
	var asker = w.entities[int(pl["for"])]
	var r0 := Social.opinion(w, asker.id, pc.id)
	var msg := _kept(w, pc, pl, t0)
	if msg != "":
		return msg
	if Social.opinion(w, asker.id, pc.id) <= r0:
		return "%s thinks no better of the player" % asker.name
	return _problems(w)


## A raider (hostile, of another village) killed just outside the village: kept.
func kept_by_a_raider_near() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var pid := _village(w)
	if pid == "":
		return "no village"
	var at := _wild_near(w, pid, 6)
	if at.x < 0:
		return "no ground near %s" % pid
	var r = Duel.person(w, defs, "Rook", at, ["club"], "aggressive", "melee")
	r.hostile = true
	r.tier = 1
	var t0 := w.time
	var pl := _pledge(w, pid, "hostile", at)
	_beside(w, pc, r)
	Combat._kill(w, defs, pc, r)
	if r.alive:
		return "the raider lives"
	var msg := _kept(w, pc, pl, t0)
	return msg if msg != "" else _problems(w)


## A hostile killed sixty-odd tiles from the village: not the guard (nothing kept).
func not_kept_far_off() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var pid := _village(w)
	if pid == "":
		return "no village"
	var area: Rect2i = Places.area(w, pid)
	var at := Duel.wild_tile(w, Vector2i(area.position.x - 70, area.get_center().y), 50)
	if at.x < 0:
		at = Duel.wild_tile(w, Vector2i(area.end.x + 70, area.get_center().y), 50)
	if at.x < 0 or area.grow(Sight.THREAT_NEAR + 5).has_point(at):
		return "no ground far from %s" % pid
	var r = Duel.person(w, defs, "Far Rook", at, ["club"], "aggressive", "melee")
	r.hostile = true
	r.tier = 1
	var t0 := w.time
	var pl := _pledge(w, pid, "hostile", Places.area(w, pid).get_center())
	_beside(w, pc, r)
	Combat._kill(w, defs, pc, r)
	if Services._done_since(w, pc, pid, "guard", int(pl.t)):
		return "a killing far off counted"
	Services.pledge_hour(w, defs, pc, pl)
	if not _events(w, "pledge_kept", t0).is_empty():
		return "kept by a killing far off"
	# and a villager (not hostile, of no band) killed at the village: no guard either
	var w2 := _world()
	var pc2 := w2.pc_entity()
	var v = Places.members(w2, pid)[0]
	var pl2 := _pledge(w2, pid, "hostile", Places.area(w2, pid).get_center())
	_beside(w2, pc2, v)
	Combat._kill(w2, defs, pc2, v)
	if Services._done_since(w2, pc2, pid, "guard", int(pl2.t)):
		return "killing a villager kept the guard"
	return ""


## A band ends when its last one dies (any death, live), not before; in a skip the day's membership
## pass still does it; and on load a band with nobody living left ends (an older save heals).
func an_empty_band_ends() -> String:
	var w := _world()
	var pid := _village(w)
	var at := _wild_near(w, pid, 14)
	if at.x < 0:
		return "no wild ground"
	var g = _band(w, at, 3)
	if g == null:
		return "no band"
	var folk: Array = Groups.members(w, g)
	Needs.die(w, defs, folk[0], "wounds")
	Needs.die(w, defs, folk[1], "wounds")
	if not g.alive:
		return "the band ended with one left"
	Needs.die(w, defs, folk[2], "wounds")
	if g.alive:
		return "the band lives on with nobody in it"
	# an older save: a band whose people all died (and nobody ended it) ends on load
	var w2 := _world(11)
	var at2 := _wild_near(w2, _village(w2), 14)
	var g2 = _band(w2, at2, 2)
	if g2 == null:
		return "no second band"
	w2.skipping = true   # (the deaths as a skip's: the day's pass would end it, not the death)
	for e in Groups.members(w2, g2):
		Needs.die(w2, defs, e, "wounds")
	w2.skipping = false
	if not g2.alive:
		return "a skip's death ended the band (that's the day's pass)"
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w2, defs, "t"))), defs)
	if r.world == null:
		return "reload: %s" % r.error
	var g3 = r.world.entities.get(int(g2.id))
	if g3 == null or g3.alive:
		return "the empty band lives on after a load"
	# a band with people living is left alone on load
	var w3 := _world(5)
	var g4 = _band(w3, _wild_near(w3, _village(w3), 14), 2)
	if g4 == null:
		return "no third band"
	var r3 := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w3, defs, "t"))), defs)
	if r3.world == null or not r3.world.entities[int(g4.id)].alive:
		return "a living band ended on load"
	return ""


## The designer's world: the Redbank band (5227), its two killed at their camp at (696, 432) for
## Southdale's guard. On load the band has ended; within the hour the pledge is kept and paid.
func the_playtest_guard() -> String:
	var w = _pull(PULL)
	if w == null:
		print("  (no %s: skipped)" % PULL)
		return ""
	var pc = w.pc_entity()
	var g = w.entities.get(5227)
	if g == null or not pc.ai.has("pledge") or String(pc.ai.pledge.get("task", "")) != "guard":
		return "the pull isn't the one expected"
	if g.alive:
		return "the Redbank band lives on with nobody in it"
	var pl: Dictionary = pc.ai.pledge
	var pid := String(pl.place)
	var reach: Dictionary = Sight._threat(Places.area(w, pid), Sight._dangers(w))
	if not reach.is_empty() and String(reach.what) == "band":
		return "%s still sees a band camped near: %s" % [pid, reach]
	if not Services._done_since(w, pc, pid, "guard", int(pl.t)):
		return "the killings at the camp don't count"
	var asker := int(pl["for"])
	var r0 := Social.opinion(w, asker, pc.id)
	var t0: int = w.time
	Sim.run(w, defs, Clock.HOUR - w.time % Clock.HOUR + 60)   # (Asks.hour keeps the pledge on the hour)
	var kept := _events(w, "pledge_kept", t0)
	if kept.size() != 1 or int(kept[0].who[0]) != pc.id or String(kept[0].data.place) != pid:
		return "no pledge_kept within the hour: kept %s, released %d, broken %d" % [kept, _events(w, "pledge_released", t0).size(), _events(w, "pledge_broken", t0).size()]
	if pc.ai.has("pledge"):
		return "the flag stays"
	var up: float = Social.opinion(w, asker, pc.id) - r0
	if up <= 0.0:
		return "%s thinks no better of the player (%.1f)" % [w.entities[asker].name, up]
	print("  kept: %s; %s +%.1f" % [kept[0].data, w.entities[asker].name, up])
	return ""


func _pull(name: String):
	var dirs := []
	if pulls != "":
		dirs.append(pulls.path_join(name))
	var here := ProjectSettings.globalize_path("res://").path_join("..")
	for up in ["", "..", "../..", "../../..", "../../../.."]:
		dirs.append(here.path_join(up).path_join("build/logs/phone").path_join(name))
	for d in dirs:
		if FileAccess.file_exists(String(d).path_join("world.json")):
			# (a copy in user://, so nothing is ever written beside the designer's files)
			var to := "user://guard0832/" + name
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(to).path_join("maps"))
			for f in ["world.json", "atlas.json"]:
				if FileAccess.file_exists(String(d).path_join(f)):
					DirAccess.copy_absolute(String(d).path_join(f), ProjectSettings.globalize_path(to).path_join(f))
			var md := DirAccess.open(String(d).path_join("maps"))
			if md != null:
				for f in md.get_files():
					DirAccess.copy_absolute(String(d).path_join("maps").path_join(f), ProjectSettings.globalize_path(to).path_join("maps").path_join(f))
			var r: Dictionary = Store.new(to).load_world(defs)
			if r.world == null:
				push_error("can't load %s: %s" % [name, r.fatal])
				return null
			r.world._defs = defs
			return r.world
	return null
