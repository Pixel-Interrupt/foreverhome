extends SceneTree
## 0.76 Alchemist: life's paths (systems/aims.gd, purpose.gd), omens and dreams (omens.gd), the
## Explorer's road, hidden caches and written maps (maps.gd, calligraphy.gd).
## tests/test_alch076.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n";
## `-- --only <name>` runs one; `--playtest <world file>` for the player's world (old aims mapped,
## and what the day's parts cost there).

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const Codec := preload("res://sim/save/codec.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Aims := preload("res://sim/systems/aims.gd")
const Maps := preload("res://sim/systems/maps.gd")
const Omens := preload("res://sim/systems/omens.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Calligraphy := preload("res://sim/systems/calligraphy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Offers := preload("res://sim/systems/offers.gd")
const EventText := preload("res://view/event_text.gd")
const AimText := preload("res://view/aim_text.gd")
const Args := preload("res://tools/args.gd")

const PLACE := "brackenford"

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
	var names := ["the_data_makes_roads", "tiers_advance_and_fork", "old_saves_map_to_their_road", "rewards_are_applied",
			"an_omen_a_day_at_most", "omens_point_only_near", "dreams_now_and_then", "the_world_conspires", "explorers_see_squares",
			"hidden_caches", "a_map_written_and_read", "villagers_write_and_read_maps", "save_and_load",
			"on_the_playtest_world"]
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


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w.checks = true
	w._defs = defs
	return w


var _n := 0

func _person(w: World, place := PLACE) -> Entity:
	var e := Entity.new()
	e.id = w.new_id()
	e.kind = "person"
	e.persistent = true
	_n += 1
	e.name = "Walker%d" % _n
	e.born = w.time - 30 * Clock.year_seconds(defs.config.calendar)
	for n in defs.ids("needs"):
		e.needs[n] = 95.0
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = 10
	Peoples.become(defs, e, Peoples.default_id(defs))
	e.pos = Places.area(w, place).get_center()
	e.tier = 2
	w.add(e)
	Social.form(w, "home", e.id, w.place_ids[place])
	w._home_cache = {}
	w.touch_bonds()
	return e


func _reach(w: World, e, id: String, skill := "") -> void:
	if String(e.ai.get("aim", {}).get("id", "")) != id:
		e.ai["aim"] = {"id": id, "skill": skill, "since": w.time}
	Purpose._reached(w, defs, e, e.ai.aim)


## Every road's steps rise a tier a step and every step has a reward; at least one fork; the
## Explorer's road is there.
func the_data_makes_roads() -> String:
	var forks := 0
	var starts := 0
	for id in defs.ids("goals"):
		var nx: Array = Aims.next_of(defs, id)
		if nx.size() > 1:
			forks += 1
		if Aims.tier(defs, id) == 1:
			starts += 1
			if Aims.tiers_of(defs, id) < 2:
				return "%s: a road of one step" % id
		for n in nx:
			if Aims.tier(defs, String(n)) <= Aims.tier(defs, id):
				return "%s -> %s doesn't rise a tier" % [id, n]
		if String(Aims.reward_of(defs, id).get("title", "")) == "":
			return "%s has no title" % id
		if load("res://sim/systems/omens.gd").dream_words(defs, id) == "":
			return "%s has no dream" % id
	print("  %d roads, %d forks, %d steps" % [starts, forks, defs.ids("goals").size()])
	if forks < 4:
		return "only %d forks" % forks
	for id in ["explore", "almanac", "villages", "caches", "magic_2", "dark_arts", "healer"]:
		if not defs.has("goals", id):
			return "no %s" % id
	if not "dark_arts" in Aims.next_of(defs, "magic_2") or not "healer" in Aims.next_of(defs, "magic_2"):
		return "the old ways don't fork to the dark arts and the healer"
	return ""


## A villager goes straight on to the next step; at a fork a villager draws one, the player
## chooses (the fork's ways are their choices); a later step is never offered fresh.
func tiers_advance_and_fork() -> String:
	var w := _world()
	var e := _person(w)
	e.ai["aim"] = {"id": "build", "skill": "", "since": w.time}
	_reach(w, e, "build")
	if String(e.ai.get("aim", {}).get("id", "")) != "build_2":
		return "a villager reaching build didn't go on to build_2: %s" % [e.ai.get("aim")]
	_reach(w, e, "build_2")
	if String(e.ai.get("aim", {}).get("id", "")) != "build_3":
		return "build_2 didn't go on to build_3: %s" % [e.ai.get("aim")]
	_reach(w, e, "build_3")
	if e.ai.has("aim"):
		return "the road's end held an aim: %s" % [e.ai.aim]
	Purpose._draw(w, defs, e)
	if Aims.tier(defs, String(e.ai.get("aim", {}).get("id", ""))) != 1:
		return "after a road's end a villager drew %s, not a new road's start" % [e.ai.get("aim")]
	var v := _person(w)
	v.spells.append("firebolt")
	_reach(w, v, "magic")
	_reach(w, v, "magic_2")
	var vg := String(v.ai.get("aim", {}).get("id", ""))
	if not vg in ["dark_arts", "healer"]:
		return "a villager at the fork drew %s" % vg
	var pc = w.pc_entity()
	_reach(w, pc, "magic")
	_reach(w, pc, "magic_2")
	if pc.ai.has("aim"):
		return "the player was put on a fork's way without choosing: %s" % [pc.ai.aim]
	var on: Array = Aims.continuations(w, defs, pc)
	if on.size() != 2 or not "healer" in on or not "dark_arts" in on:
		return "the player's fork offered %s" % [on]
	var ch: Array = Purpose.choices(w, defs, pc)
	if ch.slice(0, 2) != on:
		return "the fork's ways aren't first among the choices: %s" % [ch.slice(0, 4)]
	if "magic_2" in ch or "build_2" in ch or "master_craft_2" in ch:
		return "a later step offered fresh: %s" % [ch]
	var why: String = Purpose.take_up(w, defs, pc, "healer")
	if why != "" or String(pc.ai.aim.id) != "healer":
		return "the player couldn't take the healer's way: %s" % why
	var other := _person(w)
	if Purpose.take_up(w, defs, other, "magic_2") == "":
		return "someone who never walked the old ways took up its second step"
	print("  villager: build -> build_2 -> build_3 -> %s; at the fork, %s; the player chose healer" % [e.ai.aim.id, vg])
	return ""


## An old world: an aim held is tier 1 of its road; one reached opens its next (a villager takes
## it up at the day's turn; the player sees it on the Character sheet); boons come on load.
func old_saves_map_to_their_road() -> String:
	var w := _world()
	var e := _person(w)
	e.skills["smithing"] = 40.0
	e.ai.erase("aim")
	e.ai["achieved"] = [{"id": "master_craft", "t": 0}]   # as 0.75 wrote it: no skill kept
	var pc = w.pc_entity()
	pc.ai["achieved"] = [{"id": "trade", "t": 0}]
	pc.ai["aim"] = {"id": "warrior", "skill": "", "since": 0}
	var d := Codec.to_dict(w, defs, "0.75.0")
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	w2._defs = defs
	var e2 = w2.entities[e.id]
	var pc2 = w2.pc_entity()
	if not pc2.ai.has("boons") or not e2.ai.has("boons"):
		return "boons not made on load: %s / %s" % [pc2.ai.get("boons"), e2.ai.get("boons")]
	if Aims.title(defs, pc2) != "Trader":
		return "the player's title from an old reached aim: %s" % Aims.title(defs, pc2)
	Purpose._draw(w2, defs, e2)
	if String(e2.ai.get("aim", {}).get("id", "")) != "master_craft_2":
		return "an old reached master_craft didn't go on: %s" % [e2.ai.get("aim")]
	if AimText.step_words(defs, String(pc2.ai.aim.id)) != "Be a fighter of note: Step 1 of 3":   # (1.5, step_says_what)
		return "an old held aim reads %s" % AimText.step_words(defs, String(pc2.ai.aim.id))
	if not "trade_2" in Aims.continuations(w2, defs, pc2):
		return "the player's old reached trade doesn't offer trade_2"
	print("  villager: master_craft (old) -> %s in %s; the player: Trader, holding warrior (step 1 of 3), trade_2 offered" % [e2.ai.aim.id, e2.ai.aim.skill])
	return ""


## Reaching a step: a title, regard from home, and boons on the existing hooks.
func rewards_are_applied() -> String:
	var w := _world()
	var e := _person(w)
	var mate := _person(w)
	e.skills["smithing"] = 50.0
	Social.shift(w, mate.id, e.id, -Social.opinion(w, mate.id, e.id))
	var s0 := float(e.skills.smithing)
	Work.grow_skill(defs, e, "smithing", 10.0)
	var plain := float(e.skills.smithing) - s0
	e.ai["aim"] = {"id": "master_craft", "skill": "smithing", "since": w.time - 10 * Clock.DAY}
	_reach(w, e, "master_craft", "smithing")
	if Aims.title(defs, e) != "Journeyman of smithing":
		return "title: %s" % Aims.title(defs, e)
	if absf(Social.opinion(w, mate.id, e.id) - 2.0) > 0.01:
		return "a housemate's regard after reaching it: %.2f (want 2)" % Social.opinion(w, mate.id, e.id)
	if absf(Aims.learn_mult(e, "smithing") - 1.05) > 0.001:
		return "learn mult %.3f" % Aims.learn_mult(e, "smithing")
	e.ai.erase("luck")
	s0 = float(e.skills.smithing)
	Work.grow_skill(defs, e, "smithing", 10.0)
	var boosted := float(e.skills.smithing) - s0
	if boosted <= plain * 1.03:
		return "grow_skill not quicker: %.4f vs %.4f" % [boosted, plain]
	var smith := ""
	for pid in defs.ids("processes"):
		if String(defs.get_def("processes", pid).get("skill", "")) == "smithing":
			smith = pid
			break
	var t0 := Work.labour_seconds(defs, e, smith) if smith != "" else 0
	_reach(w, e, "master_craft_2", "smithing")
	e.ai.erase("luck")
	if Aims.title(defs, e) != "Master of smithing":
		return "title at step 2: %s" % Aims.title(defs, e)
	if absf(Aims.yield_mult(e, "smithing") - 1.1) > 0.001 or absf(Aims.pace_mult(e, "smithing") - 1.05) > 0.001:
		return "step 2 boons: yield %.3f pace %.3f" % [Aims.yield_mult(e, "smithing"), Aims.pace_mult(e, "smithing")]
	if t0 > 0 and Work.labour_seconds(defs, e, smith) >= t0:
		return "%s took no less time: %d vs %d" % [smith, Work.labour_seconds(defs, e, smith), t0]
	var p := _person(w)
	_reach(w, p, "partner")
	var mods: Array = p.modifiers.filter(func(m): return String(m.get("source", "")) == "aim:partner")
	if mods.size() != 1 or String(mods[0].need) != "belonging" or absf(float(mods[0].rate_mult) - 0.95) > 0.001:
		return "the need boon: %s" % [mods]
	var pc = w.pc_entity()
	_reach(w, pc, "explore")
	if Aims.sight_bonus(pc) != 2:
		return "the Wanderer's sight: %d" % Aims.sight_bonus(pc)
	var d := _person(w)
	Social.shift(w, mate.id, d.id, -Social.opinion(w, mate.id, d.id))
	d.spells.append("dark_art")
	_reach(w, d, "dark_arts")
	if Social.opinion(w, mate.id, d.id) >= 0.0:
		return "the dark path brought regard: %.1f" % Social.opinion(w, mate.id, d.id)
	print("  Journeyman then Master of smithing (learn x1.05, yield x1.1, pace x1.05); Spoken for (belonging x0.95); Wanderer (+2 sight); Dark adept (regard %.0f)" % Social.opinion(w, mate.id, d.id))
	return ""


func _hours(w: World, n: int) -> int:
	var omens := 0
	var n0 := w.events.size()
	for i in n:
		w.time += Clock.HOUR
		Omens.hour(w, defs)
	for ev in w.events.slice(n0):
		if String(ev.kind) == "omen":
			omens += 1
	return omens


## At most one omen a day, only with an aim that something on the land could advance; it points
## at that something and doesn't stop play (no action, no card); none for an aim with no target.
func an_omen_a_day_at_most() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.action = null
	pc.ai.erase("aim")
	if _hours(w, 24 * 8) != 0:
		return "omens with no aim"
	pc.ai["aim"] = {"id": "explore", "skill": "", "since": w.time}
	var per_day := {}
	var n0 := w.events.size()
	var total := _hours(w, 24 * 30)   # (0.88 changed it: rarer, CHANCE 25, and the same thing not again within SAME_DAYS: a month, not 12 days)
	var last_at := {}
	for ev in w.events.slice(n0):
		if String(ev.kind) == "omen":
			var dd := Clock.day(int(ev.t))
			var k := "%s|%s" % [String(ev.data.what), String(ev.data.get("name", ""))]
			if last_at.has(k) and dd - int(last_at[k]) < Omens.SAME_DAYS:
				return "the same omen (%s) again after %d days" % [k, dd - int(last_at[k])]
			last_at[k] = dd
			per_day[dd] = int(per_day.get(dd, 0)) + 1
			if per_day[dd] > 1:
				return "two omens on day %d" % dd
			if not String(ev.data.what) in ["village", "land"]:
				return "an explorer's omen pointed at %s" % ev.data.what
			var far := maxi(absi(int(ev.data.x) - pc.pos.x), absi(int(ev.data.y) - pc.pos.y))
			if far > Omens.NEAR:
				return "an omen pointed %d tiles off (NEAR %d)" % [far, Omens.NEAR]
	if total < 2 or total > 12:
		return "%d omens in 30 days (want about 3)" % total
	if pc.action != null:
		return "an omen started something: %s" % [pc.action]
	if not pc.ai.has("omen") or not pc.ai.omen.has("until"):
		return "no sign kept for the view"
	pc.ai["aim"] = {"id": "no_magic", "skill": "", "since": w.time}
	pc.ai.erase("omen_day")
	if _hours(w, 24 * 6) != 0:
		return "an omen for an aim nothing points at"
	var ev2 := {"kind": "omen", "t": w.time, "who": [pc.id], "data": {"sign": "stag", "what": "village", "name": "X", "x": pc.pos.x + 30, "y": pc.pos.y}}
	print("  %d omens in 30 days; %s" % [total, AimText.omen(w, ev2)])
	return ""


## Omens point only within NEAR (150) tiles: a cache or a better smith beyond it brings no omen
## that day, however long; brought within it, the omens come.
func omens_point_only_near() -> String:
	if Omens.NEAR != 150:
		return "NEAR is %d, not 150" % Omens.NEAR
	var w := _world()
	var pc = w.pc_entity()
	pc.action = null
	var home = w.entities[w.homestead]
	var dx := 200 if pc.pos.x + 200 < w.map.width else -200
	home.ai["caches"] = [[pc.pos.x + dx, pc.pos.y, 0]]
	pc.ai["aim"] = {"id": "caches", "skill": "", "since": w.time}
	if not Omens.target(w, defs, pc, pc.ai.aim).is_empty():
		return "a cache 200 tiles off is a target"
	if _hours(w, 24 * 10) != 0:
		return "an omen for a cache 200 tiles off"
	home.ai["caches"] = [[pc.pos.x + (100 if dx > 0 else -100), pc.pos.y, 0]]
	var near_n := _hours(w, 24 * 10)
	if near_n == 0:
		return "no omen in 10 days for a cache 100 tiles off"
	# someone to learn from: a far smith is no target, a near one is
	for o in w.living_people():
		if o != pc:
			o.skills["smithing"] = 0.0
	pc.skills["smithing"] = 10.0
	pc.ai["aim"] = {"id": "master_craft", "skill": "smithing", "since": w.time}
	var smith := _person(w)
	smith.skills["smithing"] = 60.0
	smith.pos = pc.pos + Vector2i(dx, 0)
	var t := Omens.target(w, defs, pc, pc.ai.aim)
	if not t.is_empty():
		return "someone 200 tiles off is a target: %s" % [t]
	smith.pos = pc.pos + Vector2i(dx / 2, 0)
	t = Omens.target(w, defs, pc, pc.ai.aim)
	if String(t.get("name", "")) != smith.name:
		return "the smith 100 tiles off isn't the target: %s" % [t]
	print("  nothing within %d tiles, no omen in 10 days; a cache 100 tiles off, %d omens in 10" % [Omens.NEAR, near_n])
	return ""


## A dream on waking from a night now and then (never two within DREAM_EVERY days), of the next
## step or a place; none without an aim, none after a short sleep.
func dreams_now_and_then() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.ai.erase("aim")
	for i in 10:
		w.time += Clock.DAY
		Omens.dream(w, defs, pc, 8 * Clock.HOUR)
	if w.events.any(func(ev): return String(ev.kind) == "dream"):
		return "a dream with no aim"
	pc.ai["aim"] = {"id": "magic", "skill": "", "since": w.time}
	Omens.dream(w, defs, pc, 2 * Clock.HOUR)
	if w.events.any(func(ev): return String(ev.kind) == "dream"):
		return "a dream after a short sleep"
	var days := []
	var n0 := w.events.size()
	for i in 80:
		w.time += Clock.DAY
		Omens.dream(w, defs, pc, 8 * Clock.HOUR)
	var words := []
	var last := {}   # 0.86: the same dream not again within DREAM_SAME_DAYS
	for ev in w.events.slice(n0):
		if String(ev.kind) == "dream":
			var day := Clock.day(int(ev.t))
			days.append(day)
			var said: String = AimText.dream(w, defs, ev)
			words.append(said)
			var key := String(ev.data.get("goal", "")) if ev.data.has("goal") else "%s|%s" % [String(ev.data.get("what", "")), String(ev.data.get("name", ""))]
			if last.has(key) and day - int(last[key]) < Omens.DREAM_SAME_DAYS:
				return "the same dream %d days apart: %s" % [day - int(last[key]), said]
			last[key] = day
	if days.size() < 2 or days.size() > 11:   # (0.86: rarer: every DREAM_EVERY nights at least, on DREAM_CHANCE of them)
		return "%d dreams in 80 nights" % days.size()
	for i in range(1, days.size()):
		if int(days[i]) - int(days[i - 1]) < Omens.DREAM_EVERY:
			return "dreams %d days apart" % (int(days[i]) - int(days[i - 1]))
	print("  %d dreams in 80 nights: %s" % [days.size(), " / ".join(words.slice(0, 3))])
	return ""


## Beginner's luck on taking up an aim; afterwards a day that advanced it brings tomorrow's luck
## (and one that didn't, none), on the existing hooks. The luck makes no event (no bell, no toast):
## the player's shows on the Character sheet alone.
func the_world_conspires() -> String:
	var w := _world()
	var e := _person(w)
	e.skills["smithing"] = 10.0
	Purpose.take_up(w, defs, e, "master_craft", "smithing")
	var l: Dictionary = e.ai.get("luck", {})
	if String(l.get("k", "")) != "yield" or int(l.get("b", 0)) != 1:
		return "no beginner's luck: %s" % [l]
	if Aims.yield_mult(e, "smithing") < 1.19:
		return "beginner's luck yields x%.2f" % Aims.yield_mult(e, "smithing")
	w.time += Aims.BEGINNER_DAYS * Clock.DAY + 1
	Aims.daily(w, defs, e, e.ai.aim, 0.2)
	Aims.daily(w, defs, e, e.ai.aim, 0.2)
	if e.ai.has("luck"):
		return "luck on a day that didn't advance the aim: %s" % [e.ai.luck]
	var kinds := {}
	for i in 12:
		w.time += Clock.DAY
		Aims.daily(w, defs, e, e.ai.aim, 0.21 + 0.01 * i)
		if not e.ai.has("luck"):
			return "no luck after a day that advanced the aim"
		kinds[String(e.ai.luck.k)] = true
		if String(e.ai.luck.k) == "offer":
			return "a villager's luck was an offer (the player's alone)"
	e.ai["luck"] = {"k": "learn", "sk": "smithing"}
	if absf(Aims.learn_mult(e, "smithing") - Aims.LUCK_LEARN) > 0.001 or Aims.learn_mult(e, "cooking") != 1.0:
		return "learning luck: %.2f / %.2f" % [Aims.learn_mult(e, "smithing"), Aims.learn_mult(e, "cooking")]
	var pc = w.pc_entity()
	pc.ai["aim"] = {"id": "explore", "skill": "", "since": w.time - 10 * Clock.DAY, "p": 100}
	var nl := w.events.size()
	for i in 6:
		w.time += Clock.DAY
		Aims.daily(w, defs, pc, pc.ai.aim, 0.2 + 0.02 * i)
	if not pc.ai.has("luck"):
		return "no luck for the player after days that advanced the aim"
	var said := w.events.slice(nl).filter(func(ev): return String(ev.kind) == "luck")
	if not said.is_empty():
		return "the day's luck made an event: %s" % [said]
	pc.ai["luck"] = {"k": "offer", "sk": ""}
	if Aims.offer_ease(w) != Aims.LUCK_OFFER:
		return "offer luck eases the bar by %.1f" % Aims.offer_ease(w)
	print("  beginner's luck x%.2f yields; then luck of kinds %s" % [Aims.LUCK_YIELD, kinds.keys()])
	return ""


## The player's squares from the household's explored map; a villager on the Explorer's road keeps
## their own and roams a little each day; the road's progress follows.
func explorers_see_squares() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var n0 := Maps.count(Maps.pc_bits(w, defs))
	var far := Vector2i(mini(w.map.width - 40, pc.pos.x + 200), pc.pos.y)
	Explore.reveal(w, defs, far, 30)
	var n1 := Maps.count(Maps.pc_bits(w, defs))
	if n1 <= n0 or not Maps.seen(w, defs, pc, far):
		return "revealing land didn't add squares: %d -> %d" % [n0, n1]
	var e := _person(w)
	Purpose.take_up(w, defs, e, "explore")
	var p0: float = Purpose.progress(w, defs, e, e.ai.aim)
	var seen := []
	for i in 20:
		w.time += Clock.DAY
		Maps.day(w, defs, e)
		seen.append(Maps.count(Maps.own_bits(w, e)))
	var p1: float = Purpose.progress(w, defs, e, e.ai.aim)
	if int(seen[-1]) < 12 or p1 <= p0:
		return "a villager explorer's squares %s, progress %.3f -> %.3f" % [seen, p0, p1]
	var stay := _person(w)
	Maps.day(w, defs, stay)
	if stay.ai.has("seen16"):
		return "someone not on the Explorer's road roamed"
	print("  the player %d -> %d squares (%.1f%% of the land); a villager explorer %d squares in 20 days (progress %.0f%%)" % [n0, n1, Maps.share(w, defs, pc) * 100.0, int(seen[-1]), p1 * 100.0])
	return ""


## Caches: placed once by the seed, on open ground well away from every place; the same seed, the
## same caches; known by standing by one, opened by hand (coin and a fine thing; the next comer is told it's opened already).
func hidden_caches() -> String:
	var w := _world(11)
	var all: Array = Maps.caches(w, defs)
	if all.size() < Maps.CACHES_LEAST or all.size() > Maps.CACHES_MOST:
		return "%d caches" % all.size()
	for c in all:
		var p := Vector2i(int(c[0]), int(c[1]))
		if not w.map.ground_walkable(p):
			return "a cache on unwalkable ground at %s" % p
		for pl in w.map.places:
			if (pl.area as Rect2i).grow(Maps.CACHE_CLEAR - 1).has_point(p):
				return "a cache at %s in %s" % [p, pl.id]
	var w2 := _world(11)
	if JSON.stringify(Maps.caches(w2, defs)) != JSON.stringify(all):
		return "the same seed placed other caches"
	var pc = w.pc_entity()
	var coin0 := Inventory.count(pc.inventory, "coin")
	var at := Vector2i(int(all[0][0]), int(all[0][1]))
	pc.pos = at + Vector2i(1, 0)
	Maps.look(w, defs, pc)
	if not 0 in Maps.found_by(pc):
		return "standing by a cache didn't find it"
	if Inventory.count(pc.inventory, "coin") != coin0:   # (0.95: known by standing by it; opened only by hand, the cairn's Do row)
		return "standing by it opened it"
	Maps.open_beside(w, defs, pc)
	if Inventory.count(pc.inventory, "coin") < coin0 + int(Maps.CACHE_COIN[0]):
		return "no coin from it"
	var evs := w.events.filter(func(ev): return String(ev.kind) == "cache_found")
	if evs.size() != 1 or int(evs[0].data.get("empty", 0)) != 0:
		return "the find's event: %s" % [evs]
	var e := _person(w)
	e.pos = at + Vector2i(-1, 0)
	if Maps.open_refusal(w, defs, e).find("Opened already") < 0:
		return "a second comer could open it again"
	pc.pos = Vector2i(int(all[1][0]), int(all[1][1])) + Vector2i(3, 0)
	Maps.look(w, defs, pc)
	if 1 in Maps.found_by(pc):
		return "found from three tiles off"
	print("  %d caches on a %dx%d map; %s" % [all.size(), w.map.width, w.map.height, AimText.cache(defs, evs[0])])
	return ""


## The player writes a map (about here, or all), a villager reads it: their squares grow, the
## caches it marks are theirs; the player reads a villager's: their explored map grows (the minimap's).
func a_map_written_and_read() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.action = null
	if Calligraphy.refusal(w, defs, pc, Calligraphy.MAP_HERE) == "":
		return "a map with no paper or ink"
	Inventory.add(pc.inventory, "paper", 3)
	Inventory.add(pc.inventory, "ink", 3)
	w.ledger_change("paper", 3)
	w.ledger_change("ink", 3)
	var why := Calligraphy.begin(w, defs, pc, Calligraphy.MAP_ALL)
	if why != "":
		return "begin: %s" % why
	var key := String(pc.ai.write.plan)
	if not Maps.valid(key) or Maps.squares(key) != Maps.count(Maps.pc_bits(w, defs)):
		return "the map's key: %s" % key.left(60)
	var here := Maps.key_for(w, defs, pc, true)
	if Maps.squares(here) > (2 * Maps.AROUND + 1) * (2 * Maps.AROUND + 1) or Maps.squares(here) == 0:
		return "the land about here: %d squares" % Maps.squares(here)
	pc.action = null
	pc.ai.erase("write")
	var got := 0
	for i in 6:
		if Calligraphy.finish(w, defs, pc, key, [pc.inventory]) == 1:
			got += 1
			break
	if got == 0 or Inventory.count_plan(pc.inventory, Maps.ITEM, key) != 1:
		return "no map written in 3 tries"
	if Calligraphy.label(defs, key).left(4) != "Map:":
		return "its label: %s" % Calligraphy.label(defs, key)
	var e := _person(w)
	e.pos = Vector2i(10, 10)
	var f: Array = Maps.fresh(w, defs, e, key)
	Inventory.take(pc.inventory, Maps.ITEM, 1, Inventory.LOWEST, null, key)
	Inventory.add(e.inventory, Maps.ITEM, 1, 0.0, 0, Inventory.NO_EN, key)
	var r := Calligraphy.read(w, defs, e, key)
	if r != "":
		return "a villager reading it: %s" % r
	if Maps.count(Maps.own_bits(w, e)) < int(f[0]):
		return "read, the villager has %d squares (the map had %d new)" % [Maps.count(Maps.own_bits(w, e)), f[0]]
	if Inventory.count(e.inventory, Maps.ITEM) != 0:
		return "the map wasn't used up"
	# a villager's map, read by the player
	var v := _person(w)
	var bits := Maps.blank(Maps.sq_w(w.map) * Maps.sq_h(w.map))
	var far := Vector2i(Maps.sq_w(w.map) - 3, Maps.sq_h(w.map) - 3)
	for y in range(far.y - 1, far.y + 2):
		for x in range(far.x - 1, far.x + 2):
			Maps.set_bit(bits, y * Maps.sq_w(w.map) + x)
	v.ai["seen16"] = bits.hex_encode()
	var all: Array = Maps.caches(w, defs)
	v.ai["caches_found"] = [all.size() - 1]
	var vk := Maps.key_for(w, defs, v, false)
	var share0 := Explore.share(w, defs)
	var tile := Vector2i(far.x * Maps.SQ + 4, far.y * Maps.SQ + 4)
	if Explore.seen(w, defs, tile):
		return "(the far corner already seen)"
	Inventory.add(pc.inventory, Maps.ITEM, 1, 0.0, 0, Inventory.NO_EN, vk)
	w.ledger_change(Maps.ITEM, 1)
	if not vk in Calligraphy.readable(w, defs, pc):
		return "the player can't read the villager's map"
	r = Calligraphy.read(w, defs, pc, vk)
	if r != "" or not Explore.seen(w, defs, tile) or Explore.share(w, defs) <= share0:
		return "the player read it (%s): far corner seen %s, share %.4f -> %.4f" % [r, Explore.seen(w, defs, tile), share0, Explore.share(w, defs)]
	if not (all.size() - 1) in Maps.marked(w, defs, pc):
		return "the cache it marks isn't on the player's map"
	if not Calligraphy.knows(w, defs, pc, vk):
		return "a map read still shows something new"
	if Calligraphy.value_to(w, defs, pc, vk) >= Calligraphy.value_to(w, defs, e, vk):
		return "a map of land you've seen is worth as much as one of land you haven't"
	print("  wrote %s (%d squares, %d coin's worth); the player read a villager's: share %.2f%% -> %.2f%%, a cache marked" % [Maps.words(key), Maps.squares(key), roundi(Maps.worth(defs, key) / float(defs.config.trade.coin_value)), share0 * 100.0, Explore.share(w, defs) * 100.0])
	return ""


## An explorer villager writes a map into the store at home (paper and ink from it), keeps one, and
## another explorer of the household reads it.
func villagers_write_and_read_maps() -> String:
	var w := _world()
	var a := _person(w)
	var b := _person(w)
	Purpose.take_up(w, defs, a, "explore")
	Purpose.take_up(w, defs, b, "explore")
	var home := Places.area(w, PLACE)
	var stores: Array = Places.stores(w, defs, home)
	if stores.is_empty():
		return "(no store at %s)" % PLACE
	var st = stores[0]
	Inventory.add(st.storage, "paper", 4)
	Inventory.add(st.storage, "ink", 4)
	w.ledger_change("paper", 4)
	w.ledger_change("ink", 4)
	b.ai["roam"] = [0, 0]
	for i in 12:
		w.time += Clock.DAY
		Maps.day(w, defs, a)
	var held := 0
	for s in Places.stores(w, defs, home):
		held += Inventory.count(s.storage, Maps.ITEM)
	var tries := 0
	while held == 0 and tries < 6:
		a.ai.erase("mapped")
		Maps.day(w, defs, a)
		tries += 1
		for s in Places.stores(w, defs, home):
			held += Inventory.count(s.storage, Maps.ITEM)
	if held != 1:
		return "an explorer villager's household holds %d maps (want 1)" % held
	var b0 := Maps.count(Maps.own_bits(w, b))
	Maps.day(w, defs, b)
	var b1 := Maps.count(Maps.own_bits(w, b))
	var left := 0
	for s in Places.stores(w, defs, home):
		left += Inventory.count(s.storage, Maps.ITEM)
	if b1 <= b0 + 9 or left != 0:
		return "the other explorer didn't read it: %d -> %d squares, %d maps left" % [b0, b1, left]
	print("  a villager drew a map of %d squares; a housemate read it: %d -> %d" % [Maps.count(Maps.own_bits(w, a)), b0, b1])
	return ""


## A world with all of it in saves and loads the same.
func save_and_load() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var e := _person(w)
	e.skills["smithing"] = 50.0
	_reach(w, e, "master_craft", "smithing")
	Purpose.take_up(w, defs, pc, "explore")
	pc.ai["omen"] = {"x": 3, "y": 4, "sign": "hawk", "until": w.time + 100}
	pc.ai["omen_day"] = 2
	pc.ai["dreamt"] = 1
	var v := _person(w)
	Purpose.take_up(w, defs, v, "explore")
	Maps.day(w, defs, v)
	Maps.caches(w, defs)
	Maps.find(w, defs, v, 0)
	var d := Codec.to_dict(w, defs, "0.76.0")
	d.erase("saved_at_utc")   # stamped by the clock: two saves a second apart differ there
	var txt := JSON.stringify(d)
	var r := Codec.from_dict(JSON.parse_string(txt), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	w2._defs = defs
	var d2 := Codec.to_dict(w2, defs, "0.76.0")
	d2.erase("saved_at_utc")
	var txt2 := JSON.stringify(d2)
	if txt2 != txt:
		var i := 0
		while i < mini(txt.length(), txt2.length()) and txt[i] == txt2[i]:
			i += 1
		return "the second save differs at %d: ...%s... vs ...%s..." % [i, txt.substr(maxi(0, i - 80), 160), txt2.substr(maxi(0, i - 80), 160)]
	for k in ["boons", "achieved", "aim"]:
		if JSON.stringify(w2.entities[e.id].ai.get(k)) != JSON.stringify(e.ai.get(k)):
			return "%s changed: %s" % [k, w2.entities[e.id].ai.get(k)]
	if String(w2.entities[v.id].ai.get("seen16", "")) != String(v.ai.get("seen16", "")):
		return "seen16 changed"
	if JSON.stringify(Maps.caches(w2, defs)) != JSON.stringify(Maps.caches(w, defs)):
		return "the caches changed"
	return ""


func _person_at(w: World, near) -> Entity:
	var place: String = Places.home_id(w, near)
	if place == "" or not w.place_ids.has(place):
		place = String(w.map.places[0].id)
	return _person(w, place)


func _load():
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read %s" % playtest
	var d := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if d.world == null:
		return str(d.error)
	var w: World = d.world
	w._defs = defs
	Places.grow_areas(w, defs)
	return w


## The player's world: old aims map onto their roads (reached ones go on at the day's turn), the
## day's parts cost little.
func on_the_playtest_world() -> String:
	if playtest == "":
		return ""
	var w = _load()
	if w is String:
		return w
	var pc = w.pc_entity()
	var people: Array = w.living_people().filter(func(o): return o.kind == "person")
	var with_aim := people.filter(func(o): return o.ai.has("aim")).size()
	var reached := people.filter(func(o): return not o.ai.get("achieved", []).is_empty()).size()
	var titled := people.filter(func(o): return Aims.title(defs, o) != "").size()
	print("  %d people: %d with an aim, %d who reached one, %d with a title; the player: %s, %s" % [people.size(), with_aim, reached, titled,
			pc.ai.get("aim", {}).get("id", "no aim"), Aims.title(defs, pc) if Aims.title(defs, pc) != "" else "no title"])
	var t0 := Time.get_ticks_usec()
	var pb := Maps.pc_bits(w, defs)
	var t_bits := Time.get_ticks_usec() - t0
	t0 = Time.get_ticks_usec()
	var cs: Array = Maps.caches(w, defs)
	var t_caches := Time.get_ticks_usec() - t0
	print("  the player's squares %d of %d (%.1f%%; explored %.1f%%): %.1f ms; %d caches placed: %.1f ms" % [Maps.count(pb), Maps.sq_w(w.map) * Maps.sq_h(w.map),
			100.0 * Maps.count(pb) / float(Maps.sq_w(w.map) * Maps.sq_h(w.map)), Explore.share(w, defs) * 100.0, t_bits / 1000.0, cs.size(), t_caches / 1000.0])
	t0 = Time.get_ticks_usec()
	Maps.pc_bits(w, defs)
	print("  again (memo): %.3f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	var n0: int = w.events.size()
	var times := []
	for i in 3:
		t0 = Time.get_ticks_usec()
		Purpose.day(w, defs)
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
		w.time += Clock.DAY
	var set := 0
	for ev in w.events.slice(n0):
		if String(ev.kind) == "goal_set":
			set += 1
	t0 = Time.get_ticks_usec()   # the new parts alone, for everyone: tomorrow's luck and an explorer's roaming
	for o in people:
		if o.alive and o.ai.has("aim"):
			Aims.daily(w, defs, o, o.ai.aim, Purpose.progress(w, defs, o, o.ai.aim))
	var t_luck := (Time.get_ticks_usec() - t0) / 1000.0
	var ex := _person_at(w, pc)
	Purpose.take_up(w, defs, ex, "explore")
	t0 = Time.get_ticks_usec()
	for i in 10:
		Maps.day(w, defs, ex)
	var t_roam := (Time.get_ticks_usec() - t0) / 10000.0
	print("  everyone's luck (with their progress): %.1f ms; an explorer villager's day: %.2f ms" % [t_luck, t_roam])
	t0 = Time.get_ticks_usec()
	for i in 24:
		Omens.hour(w, defs)
	var t_omen := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	var tg := Omens.target(w, defs, pc, {"id": "explore"})
	var t_target := (Time.get_ticks_usec() - t0) / 1000.0
	for gid in ["almanac", "caches", "magic_2", "friends", "master_craft"]:
		Omens.target(w, defs, pc, {"id": gid, "skill": "hunting"})   # (the first asks compile and warm what it reads)
		t0 = Time.get_ticks_usec()
		var tt := Omens.target(w, defs, pc, {"id": gid, "skill": "hunting"})
		print("  an omen for %s: %.2f ms -> %s" % [gid, (Time.get_ticks_usec() - t0) / 1000.0, tt])
	print("  Purpose.day (everyone, with the luck and the explorers): %s ms; %d aims taken up on a road" % [", ".join(times.map(func(x): return "%.1f" % x)), set])
	print("  24 hours of Omens.hour: %.2f ms; an omen's target: %.2f ms (%s)" % [t_omen, t_target, tg])
	if titled < reached:
		return "%d reached an aim, only %d have a title" % [reached, titled]
	return ""
