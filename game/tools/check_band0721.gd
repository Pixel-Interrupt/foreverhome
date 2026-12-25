extends SceneTree
## Two band notes from the designer's playtest of 0.72:
##  1. "'Help me with what I'm doing' should let me ask people to join my band - I had to send my band
##     home, wake people up, and re-band just to get the people who were sleeping during a raid to come
##     out and fight." Leading a band (a sally, or a trip's band), the help asked is joining it
##     (Sally.take_on): taken on at once, following and in the formation, without breaking the band
##     up; a sleeping housemate asked while a fight is on wakes and comes in one step; Rouse the house
##     from a band's leader does the same. The band's own refusals still hold, and an NPC leader takes
##     one on the same way.
##  2. "Make sure bands camp a ways away from a village border - currently they park right on the
##     doorstep and there's like four tiles between them and my palisades. I guess it could vary if the
##     leader is aggressive or timid?" A camp keeps its leader's berth (Groups.BERTH: bold 16, timid 35,
##     anyone else 25) from every village's settled footprint, palisades and fields included; a camp
##     left too near moves off once, between the player's visits; a raid from the farther camp still
##     arrives in its night; a band still has ground to gather on.
## tests/test_band0721.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n";
## `-- --only <name>` runs one; `--playtest <world file>` for the player's world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Story := preload("res://sim/systems/story.gd")
const Sally := preload("res://sim/systems/sally.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Rouse := preload("res://sim/systems/rouse.gd")
const Formations := preload("res://sim/systems/formations.gd")
const Social := preload("res://sim/systems/social.gd")
const Strike := preload("res://sim/systems/strike.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Codec := preload("res://sim/save/codec.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-05T00:00:00Z"
const BOLD := ["bold", "curious"]
const PLAIN := ["steady", "curious"]
const TIMID := ["timid", "curious"]

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	var names := ["the_ask_takes_one_more_on", "a_sleeper_wakes_and_joins_in_one_step", "rousing_the_house_brings_them_in",
			"refusals_still_apply", "a_trip_band_out_takes_one_more", "an_npc_leader_takes_one_on_the_same_way",
			"new_camps_keep_their_berth", "the_berth_counts_palisades_and_fields", "a_camp_too_near_moves_off_once",
			"a_raid_from_the_farther_camp_still_arrives", "a_band_is_invited_in_without_a_company", "help_says_so", "on_the_playtest_world"]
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


# --- helpers --------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {"founds": true})
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers to answer while we watch)
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _keep_well(people: Array) -> void:
	for e in people:
		if e == null or not e.alive:
			continue
		for id in defs.ids("needs"):
			e.needs[id] = 100.0
		e.health = 100.0


func _run_min(w: World, minutes: int, also := []) -> void:
	for i in minutes:
		Sim.run(w, defs, 60)
		_keep_well([w.pc_entity()] + also)


func _problems(w: World, known := {}) -> String:
	var p := []
	for x in Invariants.check(w, defs):
		if not known.has(String(x)):
			p.append(x)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			for x in ev.data.problems:
				if not known.has(String(x)):
					p.append(x)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _band(w: World, place := "homestead") -> Dictionary:
	for on in Story.state(w, place).get("on", []):
		if on.has("g") or on.has("told"):
			return on
	return {}


func _arm(w: World, e, item := "spear") -> void:
	if Inventory.count(e.inventory, item) == 0:
		Inventory.add(e.inventory, item, 1)
		w.ledger_change(item, 1)


## The homestead made worth a band, a band of `n` camped and its demand come; refused by the player.
## The strike kept to the night (these are sallies by day, before it comes). [on] or [why].
func _refused(w: World, n := 2) -> Array:
	var st = Places.stores(w, defs, Places.area(w, "homestead"))[0]
	Inventory.add(st.storage, "coin", 300)
	w.ledger_change("coin", 300)
	Inventory.add(st.storage, "dried_meat", 90)
	w.ledger_change("dried_meat", 90)
	Prosperity._memo = {}
	if not Story._fire_greedy(w, defs, "homestead", "greedy", {"n": n}):
		return ["the greedy band should have come"]
	var came := false
	for i in 40:
		Sim.run(w, defs, Clock.HOUR)
		_keep_well([w.pc_entity()])
		if w.pc_entity().ai.has("petition"):
			came = true
			break
	if not came:
		return ["the band's demand should come"]
	if _go(w, {"type": "petition", "choice": "refuse"}) != "":
		return ["refusing should work"]
	var on := _band(w)
	on["by"] = "night"
	on["strike"] = Strike.next_night(defs, w.time)
	return [on]


## Someone of the homestead, grown, armed, Defensive, awake and beside `by` (or `at` tiles off).
func _housemate(w: World, name: String, by, at := 0):
	var born: int = w.time - 30 * Clock.year_seconds(defs.config.calendar)
	var e = Chronicle._new_adult(w, defs, name, born, "homestead")
	var spot: Vector2i = by.pos + Vector2i(at, 0) if at > 0 else Places.free_beside(w, Rect2i(by.pos, Vector2i.ONE), by.pos)
	if at > 0:
		spot = Places.free_beside(w, Rect2i(spot, Vector2i.ONE), spot)
	e.pos = spot
	e.tier = 1
	e.action = null
	e.combat = {}
	e.stance = {"intent": "defensive", "method": "melee"}
	e.hp = e.hp_max
	e.ai["traits"] = PLAIN.duplicate()
	e.ai["offered_at"] = 1 << 40
	_arm(w, e)
	w._home_cache = {}
	w.touch_bonds()
	return e


func _asleep(w: World, e) -> void:
	e.action = {"type": "sleep", "since": w.time - Clock.HOUR, "forced": false}


func _row(w: World, asker, who, req: String) -> Array:
	for o in Requests.options(w, defs, asker, who):
		if String(o[0]) == req:
			return o
	return []


func _reply(w: World) -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if w.events[i].kind == "reply":
			return w.events[i]
	return {}


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _reload(w: World) -> World:
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null:
		return null
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


# --- 1. one more for the band --------------------------------------------------------------------

func the_ask_takes_one_more_on() -> String:
	var w := _world()
	var r := _refused(w)
	if r.size() == 1 and r[0] is String:
		return r[0]
	var pc := w.pc_entity()
	_arm(w, pc)
	var ann = _housemate(w, "Ann", pc)
	var late = _housemate(w, "Late", pc, Sally.CALL_REACH + 10)   # (out of call when the band set out)
	var before_row := _row(w, pc, ann, "help")
	if String(before_row[1]) != "Help me with what I'm doing":
		return "with no band, the help row is as it was (%s)" % [before_row]
	if _go(w, {"type": "lead_out"}) != "":
		return "lead out should work"
	var s: Dictionary = pc.ai.sally
	if s.f.has(late.id) or not s.f.has(ann.id):
		return "Ann out with the player, Late too far off to come (%s)" % [s.f]
	late.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	var row := _row(w, pc, late, "help")
	if row.is_empty() or String(row[1]) != "Help me: join my band" or String(row[2]) != "":
		return "the help row asks Late to join the band, open (%s)" % [row]
	var n0 := int(s.n)
	if _go(w, {"type": "ask", "of": late.id, "request": "help"}) != "":
		return "the ask should be put"
	var rep := _reply(w)
	if String(rep.get("data", {}).get("kind", "")) != "agreed":
		return "Late should agree (%s)" % [rep]
	if not pc.ai.has("sally") or not pc.ai.sally.f.has(late.id) or int(late.ai.get("follow", {}).get("l", -1)) != pc.id:
		return "Late is one of the band at once, following the player (%s, %s)" % [pc.ai.get("sally", {}).get("f"), late.ai.get("follow")]
	if int(pc.ai.sally.n) != n0 + 1 or not pc.ai.sally.f.has(ann.id):
		return "the band goes on (not broken up), one more (%d, was %d)" % [int(pc.ai.sally.n), n0]
	if Formations.leader_of(w, defs, late) != pc:
		return "Late's side is led by the player (the formation's leader)"
	pc.ai["formation"] = "shield_wall"
	Formations.forget()
	var foes := Story._alive_members(w, _band(w))
	if not Formations.side_of(w, defs, pc, false).has(late):
		return "Late stands in the player's formation"
	var w2 := _reload(w)
	if w2 == null or _json(w2) != _json(w):
		return "a save with the newcomer loads as it was"
	_run_min(w, 20, [ann, late])
	if Combat.dist(late.pos, pc.pos) > Sally.FOLLOW_NEAR + 2 or String(late.ai.get("goal", "")) != "follow":
		return "Late keeps by the player (%d tiles, goal %s)" % [Combat.dist(late.pos, pc.pos), late.ai.get("goal", "")]
	var again := _row(w, pc, late, "help")
	if String(again[2]) == "":
		return "asked again, Late is with you already (%s)" % [again]
	print("  (Late in %s's band: %s; %d foes about)" % [pc.name, pc.ai.sally.f, foes.size()])
	return _problems(w)


func a_sleeper_wakes_and_joins_in_one_step() -> String:
	var w := _world()
	var r := _refused(w)
	if r.size() == 1 and r[0] is String:
		return r[0]
	var pc := w.pc_entity()
	var ann = _housemate(w, "Ann", pc)
	var bree = _housemate(w, "Bree", pc)
	_asleep(w, bree)
	if Sally.why_not(w, defs, bree, pc) != "asleep":
		return "Bree asleep doesn't come at the call (%s)" % Sally.why_not(w, defs, bree, pc)
	if _go(w, {"type": "lead_out"}) != "":
		return "lead out should work"
	if pc.ai.sally.f.has(bree.id):
		return "asleep, Bree stayed behind at setting out"
	var row := _row(w, pc, bree, "help")
	if row.is_empty() or String(row[1]) != "Help me: wake and join my band" or String(row[2]) != "":
		return "a sleeping housemate's row wakes and asks her, open (%s)" % [row]
	var regard := Social.opinion(w, bree.id, pc.id)
	if _go(w, {"type": "ask", "of": bree.id, "request": "help"}) != "":
		return "one ask: %s" % _go(w, {"type": "ask", "of": bree.id, "request": "help"})
	if Rouse.asleep(bree):
		return "the asking wakes Bree"
	if not pc.ai.sally.f.has(bree.id) or int(bree.ai.get("follow", {}).get("l", -1)) != pc.id:
		return "woken, Bree is of the band in the same step"
	if Social.opinion(w, bree.id, pc.id) < regard:
		return "woken to fight with the band, she doesn't take it amiss (%.1f, was %.1f)" % [Social.opinion(w, bree.id, pc.id), regard]
	var text := String(_reply(w).get("data", {}).get("text", ""))
	if not "wakes and comes" in text:
		return "the reply says she woke and came (%s)" % text
	if w.events.filter(func(ev): return ev.kind == "woke" and ev.who.has(bree.id)).is_empty():
		return "her waking is in the log"
	_run_min(w, 10, [ann, bree])
	if Rouse.asleep(bree) or Combat.dist(bree.pos, pc.pos) > Sally.FOLLOW_NEAR + 2:
		return "Bree is up and by the player (%d tiles)" % Combat.dist(bree.pos, pc.pos)
	return _problems(w)


func rousing_the_house_brings_them_in() -> String:
	var w := _world()
	var r := _refused(w)
	if r.size() == 1 and r[0] is String:
		return r[0]
	var pc := w.pc_entity()
	var ann = _housemate(w, "Ann", pc)
	var cub = _housemate(w, "Cub", pc, 3)
	var dora = _housemate(w, "Dora", pc, 4)
	cub.born = w.time - 8 * Clock.year_seconds(defs.config.calendar)   # (a child: woken, not taken)
	_asleep(w, cub)
	_asleep(w, dora)
	if _go(w, {"type": "lead_out"}) != "":
		return "lead out should work"
	if _go(w, {"type": "rouse"}) != "":
		return "rouse the house should work"
	if Rouse.asleep(cub) or Rouse.asleep(dora):
		return "the shout wakes them both"
	if not pc.ai.sally.f.has(dora.id) or int(dora.ai.get("follow", {}).get("l", -1)) != pc.id:
		return "Dora, grown and able, falls in with the band"
	if pc.ai.sally.f.has(cub.id) or cub.ai.has("follow"):
		return "the child is woken, not taken"
	# without a band, the shout only wakes (as it always did)
	var w2 := _world()
	var pc2 := w2.pc_entity()
	var eve = _housemate(w2, "Eve", pc2, 3)
	_asleep(w2, eve)
	_go(w2, {"type": "rouse"})
	if Rouse.asleep(eve) or eve.ai.has("follow"):
		return "with no band out, a shout wakes and nothing more"
	return _problems(w)


func refusals_still_apply() -> String:
	var w := _world()
	var r := _refused(w)
	if r.size() == 1 and r[0] is String:
		return r[0]
	var pc := w.pc_entity()
	var ann = _housemate(w, "Ann", pc)
	if _go(w, {"type": "lead_out"}) != "":
		return "lead out should work"
	var runner = _housemate(w, "Runner", pc)
	runner.stance = {"intent": "flee", "method": "melee"}
	var hurt = _housemate(w, "Hurt", pc)
	hurt.hp = 1
	var child = _housemate(w, "Child", pc)
	child.born = w.time - 8 * Clock.year_seconds(defs.config.calendar)
	var sour = _housemate(w, "Sour", pc)
	Social.shift(w, sour.id, pc.id, -60.0)
	var far_home: String = ""
	for p in w.map.places:
		if String(p.id) != "homestead" and Places.members(w, String(p.id)).size() > 0:
			far_home = String(p.id)
			break
	var stranger = Places.members(w, far_home)[0]
	stranger.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	stranger.tier = 1
	stranger.action = null
	var want := {runner: "would run", hurt: "badly hurt", child: "a child", sour: "won't follow", stranger: "not of the household"}
	for e in want:
		var row := _row(w, pc, e, "help")
		if row.is_empty() or not String(want[e]).to_lower() in String(row[2]).to_lower():
			return "%s's row says %s (%s)" % [e.name, want[e], row]
		if _go(w, {"type": "ask", "of": e.id, "request": "help"}) == "" and e.ai.has("follow"):
			return "%s isn't taken on" % e.name
	# a sleeper with no fight on isn't woken for a band that isn't about one: a hunting party, gathering
	_go(w, {"type": "recall"})
	for m in [ann, runner, hurt, child, sour]:
		m.ai.erase("homeward")
	Story.state(w, "homestead")["on"] = []   # (the band gone: nothing expected at home)
	for m in Places.members(w, "homestead"):
		m.ai.erase("follow")
	if _go(w, {"type": "trip_set", "k": "hunt", "to": String(Trip.targets(w, defs, pc, "hunt")[0].to)}) != "":
		return "a hunt can be set"
	var dozy = _housemate(w, "Dozy", pc)
	_asleep(w, dozy)
	var row := _row(w, pc, dozy, "help")
	if row.is_empty() or String(row[2]) == "" or not "no fight on" in String(row[2]):
		return "a sleeper isn't woken for a hunt (%s)" % [row]
	if _go(w, {"type": "ask", "of": dozy.id, "request": "help"}) == "" or not Rouse.asleep(dozy):
		return "asked anyway, Dozy sleeps on"
	# a trip's answer: a timid housemate won't come on a raid, and says so
	_go(w, {"type": "trip_cancel"})
	var target := ""
	for t in Trip.targets(w, defs, pc, "raid"):
		target = String(t.to)
		break
	if target == "" or _go(w, {"type": "trip_set", "k": "raid", "to": target}) != "":
		return "a raid can be set (%s)" % target
	var meek = _housemate(w, "Meek", pc)
	meek.ai["traits"] = TIMID.duplicate()
	if _go(w, {"type": "ask", "of": meek.id, "request": "help"}) != "":
		return "Meek can be asked"
	var rep := _reply(w)
	if String(rep.get("data", {}).get("kind", "")) != "declined" or not "timid" in String(rep.data.text) or Trip.band_of(w, meek) != null:
		return "Meek won't raid: too timid (%s)" % [rep]
	return _problems(w)


func a_trip_band_out_takes_one_more() -> String:
	var w := _world()
	var pc := w.pc_entity()
	w.time = (int(w.time / Clock.DAY) + 1) * Clock.DAY + 10 * Clock.HOUR
	var ann = _housemate(w, "Ann", pc)
	ann.ai["traits"] = BOLD.duplicate()
	if _go(w, {"type": "trip_set", "k": "patrol", "to": "home"}) != "":
		return "a patrol can be set"
	# gathering: the same ask takes them in (Trip's own answer), when not at a building or a gathering
	var row := _row(w, pc, ann, "help")
	if String(row[1]) != "Help me: join my band":
		return "a gathering band's help row asks to join (%s)" % [row]
	if _go(w, {"type": "ask", "of": ann.id, "request": "help"}) != "" or Trip.band_of(w, ann) == null:
		return "Ann joins the gathering band"
	if _go(w, {"type": "set_out"}) != "":
		return "the band sets out"
	var g = Trip.band_of(w, pc)
	var bo = _housemate(w, "Bo", pc)
	bo.ai["traits"] = BOLD.duplicate()
	if _go(w, {"type": "ask", "of": bo.id, "request": "help"}) != "":
		return "Bo can be asked once out"
	if Trip.band_of(w, bo) != g or int(bo.ai.get("follow", {}).get("l", -1)) != pc.id or not pc.ai.sally.f.has(bo.id):
		return "out, Bo is of the band and follows (%s, %s)" % [Trip.band_of(w, bo), bo.ai.get("follow")]
	if Formations.leader_of(w, defs, bo) != pc:
		return "Bo's leader is the player"
	_run_min(w, 15, [ann, bo])
	if Combat.dist(bo.pos, pc.pos) > Sally.FOLLOW_NEAR + 2:
		return "Bo keeps with the band (%d)" % Combat.dist(bo.pos, pc.pos)
	_go(w, {"type": "trip_cancel"})
	_run_min(w, 5, [ann, bo])
	if bo.ai.has("follow") or Trip.band_of(w, pc) != null:
		return "the band's end lets Bo go with the rest (%s)" % [bo.ai.get("follow")]
	return _problems(w)


func an_npc_leader_takes_one_on_the_same_way() -> String:
	var w := _world()
	var r := _refused(w)
	if r.size() == 1 and r[0] is String:
		return r[0]
	var pc := w.pc_entity()
	var hale = _housemate(w, "Halla", pc)
	var cole = _housemate(w, "Colm", hale, 3)
	var drew = _housemate(w, "Drew", hale, Sally.CALL_REACH + 10)
	pc.pos = Places.free_beside(w, Rect2i(hale.pos + Vector2i(0, 6), Vector2i.ONE), hale.pos)
	_asleep(w, cole)
	if _go(w, {"type": "lead_out", "who": hale.id}) != "":
		return "an NPC leads out by the same command"
	if hale.ai.sally.f.has(cole.id) or hale.ai.sally.f.has(drew.id):
		return "Colm asleep and Drew too far off stay at setting out (%s)" % [hale.ai.sally.f]
	cole.pos = Places.free_beside(w, Rect2i(hale.pos, Vector2i.ONE), hale.pos)
	if _go(w, {"type": "ask", "who": hale.id, "of": cole.id, "request": "help"}) != "":
		return "Halla can ask Colm"
	if Rouse.asleep(cole) or not hale.ai.sally.f.has(cole.id) or int(cole.ai.get("follow", {}).get("l", -1)) != hale.id:
		return "asked by Halla, Colm wakes and comes, as for the player"
	drew.pos = Places.free_beside(w, Rect2i(hale.pos + Vector2i(4, 0), Vector2i.ONE), hale.pos)
	Sally.take_on_late(w, defs, hale)
	if not hale.ai.sally.f.has(drew.id) or int(drew.ai.get("follow", {}).get("l", -1)) != hale.id:
		return "Drew, come within call, falls in by Halla's own look (%s)" % [Sally.why_not(w, defs, drew, hale)]
	return _problems(w)



## 0.72.1 (playtest: a band's leader at 52, "no button to invite him"): anyone with a home can ask
## a band's leader to bring the band in to settle; no company of their own is needed.
func a_band_is_invited_in_without_a_company() -> String:
	var w := _world()
	var pc = w.entities[w.pc]
	var g = _found(w, "brackenford", PLAIN, 3)
	if g == null:
		return "no band founded"
	var lead = Groups.leader(w, g)
	var people := Groups.members(w, g)
	if Groups.group_of(w, pc) != null:
		return "the player starts in a group"
	lead.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	Social.shift(w, lead.id, pc.id, 52.0 - Social.opinion(w, lead.id, pc.id))
	var row := _row(w, pc, lead, "join_us")
	if row.is_empty() or not String(row[1]).begins_with("Invite ") or String(row[2]) != "":
		return "the invite row, without a company: %s" % [row]
	if _go(w, {"type": "ask", "of": lead.id, "request": "join_us"}) != "":
		return "ask: %s" % _go(w, {"type": "ask", "of": lead.id, "request": "join_us"})
	if g.alive:
		return "the band still stands"
	for m in people:
		if Places.home_id(w, m) != "homestead":
			return "%s's home is %s" % [m.name, Places.home_id(w, m)]
		if Groups.group_of(w, m) != null:
			return "%s is in a group" % m.name
	if Groups.group_of(w, pc) != null:
		return "the player was put in a group"
	# A follower is still pointed to the leader, and a cold leader still says no.
	var w2 := _world()
	var pc2 = w2.entities[w2.pc]
	var g2 = _found(w2, "brackenford", PLAIN, 3)
	var lead2 = Groups.leader(w2, g2)
	lead2.pos = Places.free_beside(w2, Rect2i(pc2.pos, Vector2i.ONE), pc2.pos)
	Social.shift(w2, lead2.id, pc2.id, -10.0 - Social.opinion(w2, lead2.id, pc2.id))
	_go(w2, {"type": "ask", "of": lead2.id, "request": "join_us"})
	if not g2.alive:
		return "a leader who thinks -10 of you brought the band in"
	return _problems(w) + _problems(w2)

# --- 2. camps keep their berth -----------------------------------------------------------------------

## A band of `n` whose leader has `traits`, come from `place` (wanderers from there): its group, or null.
func _found(w: World, place: String, traits: Array, n := 3):
	var at: Vector2i = Places.area(w, place).get_center()
	var party := []
	for i in n:
		var e = Duel.person(w, defs, "%s%d" % [String(traits[0]).capitalize(), i], at, ["club"], "aggressive", "melee",
				{"strength": 14 if i == 0 else 10})
		e.ai["traits"] = traits.duplicate()
		e.ai["wandering"] = {"since": w.time, "from": place}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return null
	return Groups.group_of(w, party[0])


func _gather_ground(w: World, g) -> bool:
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if d.kind == "gather" and Groups.AI._makes_food(defs, d) and not Groups._spots(w, defs, g.pos, pid, 1).is_empty():
			return true
	return false


func new_camps_keep_their_berth() -> String:
	var got := {}
	for traits in [BOLD, PLAIN, TIMID]:
		var w := _world()
		var g = _found(w, "homestead", traits)
		if g == null:
			return "a %s band should find somewhere to camp" % traits[0]
		var lead = Groups.leader(w, g)
		var keep: int = Groups.berth(defs, lead)
		var gap: float = Groups.camp_gap(w, defs, g)
		var home_gap: float = Groups.gap(Groups.footprints(w, defs)[0], g.pos)
		for p in w.map.places:
			if String(p.id) == "homestead":
				home_gap = Groups.gap(Places.area(w, "homestead").merge(load("res://sim/systems/graves.gd").village(w, defs, "homestead")), g.pos)
		if gap < float(keep):
			return "a %s leader's camp is %.1f tiles from a village, short of its %d" % [traits[0], gap, keep]
		if home_gap > float(keep) + 20.0:
			return "a %s leader's camp is still near the place they came from (%.1f, berth %d)" % [traits[0], home_gap, keep]
		if not _gather_ground(w, g):
			return "a %s band's camp has ground to gather on" % traits[0]
		got[traits[0]] = [keep, snappedf(home_gap, 0.1)]
		var p := _problems(w)
		if p != "":
			return p
	if not (got.bold[0] < got.steady[0] and got.steady[0] < got.timid[0]) or not (got.bold[0] >= 15 and got.timid[0] >= 35):
		return "bold nearer (15+), timid further (35+), steady between: %s" % [got]
	print("  (berth and gap from home: %s)" % [got])
	return ""


func the_berth_counts_palisades_and_fields() -> String:
	var w := _world()
	var home := Places.area(w, "homestead")
	# a field and a palisade built out south of the area: the village's footprint reaches them
	var field_at := Vector2i(home.get_center().x, home.end.y + 4)
	var wall_at := Vector2i(home.get_center().x, home.end.y + 10)
	for at in [field_at, wall_at]:
		for x in range(-3, 4):
			var q: Vector2i = at + Vector2i(x, 0)
			if w.map.walkable(q) and w.structure_at(q) == null:
				w.add_structure(defs, "field" if at == field_at else "palisade", q, 0.0)
	Places.grow_areas(w, defs)
	var foot: Rect2i = Groups.footprints(w, defs)[0]
	for p in w.map.places:
		if String(p.id) == "homestead":
			foot = Places.area(w, "homestead").merge(load("res://sim/systems/graves.gd").village(w, defs, "homestead"))
	if not foot.has_point(wall_at):
		return "the homestead's footprint takes in the palisade beyond the fields (%s, %s)" % [foot, wall_at]
	var g = _found(w, "homestead", BOLD)
	if g == null:
		return "the band camps"
	var dy: int = g.pos.y - wall_at.y
	var from_wall: float = Groups.gap(Rect2i(wall_at, Vector2i.ONE), g.pos)
	if from_wall < float(Groups.berth(defs, Groups.leader(w, g))):
		return "the camp keeps its berth from the palisade (%.1f, camp %s, wall %s, dy %d)" % [from_wall, g.pos, wall_at, dy]
	return _problems(w)


func a_camp_too_near_moves_off_once() -> String:
	var w := _world()
	var g = _found(w, "homestead", PLAIN)
	if g == null:
		return "the band camps"
	var home := Places.area(w, "homestead")
	var door := _doorstep(w, home)
	if door.x < 0:
		return "a doorstep spot to put the camp on"
	_put_camp(w, g, door)
	if not Groups.too_near(Groups.footprints(w, defs), g.pos, Groups.berth(defs, Groups.leader(w, g))):
		return "the camp at %s is too near" % [door]
	# under the player's eyes it stays (as any camp's move waits for the player to be away)
	var people: Array = Groups.members(w, g)
	for e in people:
		e.tier = 1
	Groups._camp_day(w, defs, g)
	if g.pos != door:
		return "watched, the camp doesn't move"
	for e in people:
		e.tier = 2
	var moves := w.events.filter(func(ev): return ev.kind == "camp_moved").size()
	Groups._camp_day(w, defs, g)
	if g.pos == door or Groups.camp_gap(w, defs, g) < float(Groups.berth(defs, Groups.leader(w, g))):
		return "the band's day moves it off to its berth (%s, %.1f)" % [g.pos, Groups.camp_gap(w, defs, g)]
	var to: Vector2i = g.pos
	Groups._camp_day(w, defs, g)
	Groups._camp_day(w, defs, g)
	if g.pos != to or w.events.filter(func(ev): return ev.kind == "camp_moved").size() != moves + 1:
		return "it moves once (%s, then %s)" % [to, g.pos]
	for e in Groups.members(w, g):
		if not Groups.camp_rect(g).grow(1).has_point(e.pos):
			return "%s went with the camp" % e.name
	return _problems(w)


## A walkable spot a few tiles south of `home` (on the doorstep).
func _doorstep(w: World, home: Rect2i) -> Vector2i:
	for d in [5, 6, 4, 7, 3]:
		for x in range(home.position.x, home.end.x):
			var c := Vector2i(x, home.end.y + d)
			if w.map.walkable(c) and Groups._clear(w, defs, c):
				return c
	return Vector2i(-1, -1)


func _put_camp(w: World, g, at: Vector2i) -> void:
	var s = Groups.camp_fire(w, g)
	if s != null:
		w.structures.erase(s)
	Groups._place_camp(w, defs, g, at)
	for e in Groups.members(w, g):
		e.pos = at
		e.bed = null
	for e in Groups.members(w, g):
		var bed := Places.free_bed(w, defs, Groups.camp_rect(g))
		e.bed = bed if bed.x >= 0 else null


func a_raid_from_the_farther_camp_still_arrives() -> String:
	var w := _world()
	var r := _refused(w, 3)
	if r.size() == 1 and r[0] is String:
		return r[0]
	var on: Dictionary = r[0]
	var g = w.entities.get(int(on.g))
	var lead = Groups.leader(w, g)
	lead.ai["traits"] = TIMID.duplicate()   # (a cautious leader: the furthest camp, and the night)
	if not Groups.move_camp(w, defs, g, true):
		return "the camp can be sited at a timid leader's berth"
	var gap: float = Groups.camp_gap(w, defs, g)
	if gap < 35.0:
		return "the timid band's camp is 35+ tiles off (%.1f)" % gap
	on.erase("strike")
	on.erase("by")
	on.erase("nature")
	Strike.plan(w, defs, on)
	if Strike.by(on) != "night":
		return "a cautious leader strikes by night (%s)" % Strike.by(on)
	var store = Places.fullest_store(w, defs, Places.area(w, "homestead"))
	var sp := Vector2i(int(store.pos[0]), int(store.pos[1]))
	var t0 := w.time
	var set_out := -1
	var there := -1
	var closest := 1 << 20
	for m in 60 * 40:
		Sim.run(w, defs, 60)
		_keep_well([w.pc_entity()])
		if set_out < 0 and not w.events.filter(func(ev): return ev.kind == "raid_set_out" and int(ev.t) >= t0).is_empty():
			set_out = w.time
		if set_out >= 0:
			for x in Story._alive_members(w, on):
				if x.pos != null:
					closest = mini(closest, Combat.dist(x.pos, sp))
			var hit := w.events.filter(func(ev): return int(ev.t) >= set_out and ((ev.kind == "clash" and String(ev.data.get("place", "")) == "homestead")
					or (ev.kind == "raided" and String(ev.data.get("from", "")) == "homestead")))
			if closest <= Raids.HOSTILE_WITHIN or not hit.is_empty():
				there = w.time
				break
	if set_out < 0:
		return "the band sets out (%s)" % [on.get("stage")]
	if not Clock.hour(set_out) in Raids.SET_OUT_HOURS:
		return "it sets out in the night's hours (%02d:00)" % Clock.hour(set_out)
	if there < 0:
		return "the raid reaches the homestead's stores (closest %d tiles)" % closest
	print("  (camp %.0f tiles out; set out %02d:%02d, at the stores %02d:%02d, %.1f h)" % [gap, Clock.hour(set_out), Clock.minute(set_out), Clock.hour(there), Clock.minute(there), float(there - set_out) / Clock.HOUR])
	if there - set_out > 4 * Clock.HOUR or Clock.daylight(there, defs.config.calendar) > 0.0:
		return "they reach it within the night (%.1f h)" % [float(there - set_out) / Clock.HOUR]
	return _problems(w)


func help_says_so() -> String:
	var all := ""
	for k in ["bands", "groups", "pacts", "do", "raids"]:
		all += Help.text(k, defs) + "\n"
	for want in ["Help me: join my band", "wake and join my band", "camps well clear", "never inside a village's border", "the same row asks them to join it"]:
		if not want in all:
			return "Help says \"%s\"" % want
	return ""


# --- the player's world --------------------------------------------------------------------------------

func on_the_playtest_world() -> String:
	if playtest == "":
		return ""   # (no world given)
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read %s" % playtest
	var d := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if d.world == null:
		return str(d.error)
	var w: World = d.world
	w._defs = defs
	Places.grow_areas(w, defs)
	var known := {}
	for p in Invariants.check(w, defs):
		known[String(p)] = true
	var feet := Groups.footprints(w, defs)
	# where the bands sat: the storyteller's camp south of the homestead, on its doorstep
	var door := Vector2i(44, 160)
	var home_foot: Rect2i = Places.area(w, "homestead").merge(load("res://sim/systems/graves.gd").village(w, defs, "homestead"))
	var door_gap: float = Groups.gap(home_foot, door)
	if door_gap >= 16.0:
		return "the old doorstep camp at %s was %.1f tiles from the homestead (%s): too near for any band" % [door, door_gap, home_foot]
	var live := []
	for g in Groups.groups(w):
		if Groups.kind_of(defs, g).camp and g.pos != null:
			live.append("%s %s %.0f (berth %d)" % [g.name, g.pos, Groups.camp_gap(w, defs, g), Groups.berth(defs, Groups.leader(w, g))])
	print("  (homestead footprint %s; the old camp at %s was %.1f tiles off; camps now: %s)" % [home_foot, door, door_gap, live])
	# a camp on the doorstep (as the bands' was) moves off at its day, once
	var osric = null
	for g in Groups.groups(w):
		if Groups.kind_of(defs, g).camp and g.pos != null:
			osric = g
	if osric != null:
		if Groups.too_near(feet, osric.pos, Groups.berth(defs, Groups.leader(w, osric))):
			return "%s's camp is already too near (%.1f)" % [osric.name, Groups.camp_gap(w, defs, osric)]
		_put_camp(w, osric, door)
		for e in Groups.members(w, osric):
			e.tier = 2
		Groups._camp_day(w, defs, osric)
		var keep: int = Groups.berth(defs, Groups.leader(w, osric))
		if osric.pos == door or Groups.camp_gap(w, defs, osric) < float(keep):
			return "the doorstep camp moves off to its berth (%s, %.1f of %d)" % [osric.pos, Groups.camp_gap(w, defs, osric), keep]
		print("  (%s, put on the doorstep, moved to %s: %.1f tiles off, berth %d)" % [osric.name, osric.pos, Groups.camp_gap(w, defs, osric), keep])
	# a new band against Hearthfold camps at its berth
	Prosperity._memo = {}
	if Story._fire_greedy(w, defs, "homestead", "greedy", {"n": 4}):
		var on := {}
		for o in Story.state(w, "homestead").get("on", []):
			if o.has("g"):
				on = o
		var g = w.entities.get(int(on.get("g", -1)))
		if g != null and g.pos != null:
			var keep: int = Groups.berth(defs, Groups.leader(w, g))
			if Groups.camp_gap(w, defs, g) < float(keep):
				return "a new band's camp keeps its berth (%.1f of %d)" % [Groups.camp_gap(w, defs, g), keep]
			print("  (a new band against Hearthfold camps at %s, %.1f tiles off, berth %d)" % [g.pos, Groups.gap(home_foot, g.pos), keep])
	for i in 3:
		Sim.run(w, defs, Clock.HOUR)
	return _problems(w, known)
