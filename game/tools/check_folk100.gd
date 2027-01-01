extends SceneTree
## 1.0: villagers' help, company, and projects (asks `help_by_need`, `belonging_lonely`,
## `village_projects`; CLAUDE.md "1.0: villagers' help, company, and projects").
##   godot --headless --path game --script res://tools/check_folk100.gd [-- --only <scenario>]
## - a_starving_neighbour_comes_before_the_harvest: with a ripe field at home and food in the pack, a
##   villager hands food to a starving neighbour before the harvest and every other chore, a weak one
##   before the harvest too, and a peckish one only when nothing else is to be done; a dose for a
##   dying housemate comes before every chore.
## - company_only_once_lonely: a villager whose belonging is met never seeks company; once lonely
##   they do, over a life's aim; isolated, among the household's wants; with nobody near they get on
##   with the day; and, lonely beside a free neighbour, they go and talk.
## - belonging_from_life_together: living with others, pulling your weight at home, talk lately,
##   and a feast lately each lift what belonging settles toward (talk and the feast fading); living
##   alone, idle and unspoken to, gives none of them; the player as anyone.
## - a_head_picks_the_weakest_part: with a chore wanted, no project is set; with chores covered, the
##   head takes the weakest part of the draw (food: more days laid by; kinds: a building the village
##   lacks and can lay out, laid as the project's plan and not the household's one plan), holds it
##   against a small change, and changes it for a much weaker part once the hold is over.
## - a_food_project_gives_way_as_the_stores_fill: 1.6.2.
## - villagers_work_it_below_chores: a villager weighs the project's work at its score, below every
##   chore (the build project's plan supplied and raised at that score, a food project gathered at
##   it, and not let up by the surplus taper); the day step works it after the day's chores.
## - a_wealth_project_sends_a_band: a village whose wealth is weakest sends a band to a ruin or a
##   trading caravan, live and in a skip, and no more until its rest is over; never from the
##   player's village.
## - a_skill_lacking_project_seeks_a_teacher: a village that lacks a kind of building it can't lay out
##   (nobody knows the plan) sends a seeker for the plan; one lacking a craft nobody knows (an
##   ungated skill) sends one for that; settled by the numbers in a skip, the seeker brings it home.
## - the_player_sets_their_villages_project: heading their village, the player chooses its project
##   (and its villagers work it); not heading it, they can't; no band ever goes from it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const AI := preload("res://sim/systems/ai.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Sight := preload("res://sim/systems/sight.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Building := preload("res://sim/systems/building.gd")
const Longing := preload("res://sim/systems/longing.gd")
const Projects := preload("res://sim/systems/projects.gd")
const Undertakings := preload("res://sim/systems/undertakings.gd")
const Backing := preload("res://sim/systems/backing.gd")
const Claims := preload("res://sim/systems/claims.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Commands := preload("res://sim/core/commands.gd")
const Seek := preload("res://sim/systems/seek.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Surplus := preload("res://sim/systems/surplus.gd")
const Args := preload("res://tools/args.gd")

var defs
var failed := 0

const SCENARIOS := ["a_starving_neighbour_comes_before_the_harvest", "company_only_once_lonely", "belonging_from_life_together",
		"a_head_picks_the_weakest_part", "villagers_work_it_below_chores", "a_food_project_gives_way_as_the_stores_fill", "a_wealth_project_sends_a_band",
		"a_skill_lacking_project_seeks_a_teacher", "the_player_sets_their_villages_project"]
const UTC := "2026-01-01T00:00:00Z"


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	Backing.off = true   # (what each kind of project does; who gets behind one is check_village160.gd's: a day or two of asking first)
	var only := String(args.get("only", ""))
	for n in SCENARIOS:
		if only != "" and n != only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(n)
		if msg != "":
			failed += 1
		print(("PASS " if msg == "" else "FAIL ") + n + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers -----------------------------------------------------------------------------------

## A fresh world (seed 7) on a summer morning, offers held off, everyone's needs met.
func _world(s := 7) -> World:
	var w := World.new()
	w.found(defs, s, UTC, true)
	w._defs = defs
	w.time = int(defs.config.calendar.season_days) * Clock.DAY + 10 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	for id in w.entity_ids():
		var e = w.entities[id]
		e.ai["offered_at"] = 1 << 40
		if e.kind == "person":
			for n in defs.ids("needs"):
				e.needs[n] = 100.0
	return w


func _who(w: World, nm: String):
	for id in w.entity_ids():
		if w.entities[id].name == nm:
			return w.entities[id]
	return null


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _no_food(w: World, e) -> void:
	for st in e.inventory.duplicate():
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			w.ledger_change(String(st.item), -int(st.qty))
			e.inventory.erase(st)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariant problems: %s" % [p]


## The options `e` weighs now, and the choice: [options, best].
func _think(w: World, e) -> Array:
	Priorities.forget(w)
	var t := AI.think_of(e)
	while not AI.think_step(w, defs, t):
		pass
	return [t.options, t.best]


func _score(options: Array, name: String) -> float:
	var best := -1.0
	for o in options:
		if String(o.name) == name:
			best = maxf(best, float(o.score))
	return best


## A ripe field at `e`'s home (a crop at its full growth).
func _ripe_field(w: World, e) -> Dictionary:
	var home := Places.home_area(w, e)
	for y in range(home.position.y, home.end.y):
		for x in range(home.position.x, home.end.x):
			var p := Vector2i(x, y)
			if Building.placement_problem(w, defs, "field", p) == "":
				var f := w.add_structure(defs, "field", p)
				f["crop"] = {"id": "barley", "sown": w.time - 30 * Clock.DAY, "progress": float(defs.get_def("crops", "barley").grow_days), "tended": w.time, "neglect": 0, "failed": ""}
				return f
	return {}


# --- help_by_need ------------------------------------------------------------------------------

func a_starving_neighbour_comes_before_the_harvest() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	if hale == null:
		return "no Hale in seed 7"
	var f := _ripe_field(w, hale)
	if f.is_empty():
		return "no room for a field at home"
	hale.action = null
	hale.tier = 1
	_give(w, hale.inventory, "berries", 12)
	_no_food(w, pc)
	pc.pos = Places.free_beside(w, Rect2i(hale.pos, Vector2i.ONE), hale.pos + Vector2i(3, 0))
	var chores := ["farm", "gather_food", "stock_firewood", "stock_water", "supply_plan", "plan_build", "build", "tend_fire", "tend_lamp", "tend_animals", "preserve", "put_away", "cook_meal", "arm", "remedy"]
	# Starving (the need's deadly stage): before the harvest and every chore.
	pc.needs["food"] = 0.0
	var r := _think(w, hale)
	var ks := _score(r[0], "kindness")
	if _score(r[0], "farm") < Farming.SCORE_HARVEST - 0.001:
		return "the ripe field should be Hale's harvest to bring in: %s" % [r[0].map(func(o): return "%s %.2f" % [o.name, o.score])]
	if String(r[1].get("name", "")) != "kindness":
		return "Hale should feed the starving neighbour first, not %s (kindness %.2f)" % [r[1].get("name", ""), ks]
	for o in r[0]:
		if String(o.name) in chores and float(o.score) >= ks:
			return "a chore (%s %.2f) weighed against feeding the starving (%.2f)" % [o.name, o.score, ks]
	if ks >= 1.2 * float(defs.get_def("needs", "food").get("ai_weight", 1.0)):
		return "feeding a neighbour should still come after one's own deadly need (%.2f)" % ks
	print("   starving neighbour: kindness %.2f, harvest %.2f" % [ks, _score(r[0], "farm")])
	# Weak from hunger: still over the harvest.
	pc.needs["food"] = 40.0
	r = _think(w, hale)
	var kw := _score(r[0], "kindness")
	if kw <= Farming.SCORE_HARVEST or String(r[1].get("name", "")) != "kindness":
		return "a neighbour weak from hunger should come before the harvest (kindness %.2f, chose %s)" % [kw, r[1].get("name", "")]
	print("   weak neighbour: kindness %.2f" % kw)
	# Peckish: barely registers; the harvest first.
	pc.needs["food"] = 65.0
	r = _think(w, hale)
	var kp := _score(r[0], "kindness")
	if kp < 0.0:
		return "a peckish neighbour should still register, a little"
	if kp > 0.1 or String(r[1].get("name", "")) == "kindness":
		return "a peckish neighbour should barely register (kindness %.2f, chose %s)" % [kp, r[1].get("name", "")]
	if String(r[1].get("name", "")) != "farm":
		return "the harvest should come before a peckish neighbour, not %s" % r[1].get("name", "")
	print("   peckish neighbour: kindness %.2f; chose %s" % [kp, r[1].name])
	# Even so, a peckish neighbour is worth more than idling.
	if kp <= _score(r[0], "idle"):
		return "a peckish neighbour should still beat idling (%.2f)" % kp
	# A dose for a dying housemate: before every chore.
	var w2 := _world()
	var tam = _who(w2, "Tamsin")
	var h2 = _who(w2, "Hale")
	if tam == null or h2 == null:
		return "no Tamsin and Hale"
	var dying := 0.0
	tam.needs["water"] = 0.0
	dying = Sight.worst_of(w2, defs, tam)
	if dying < Sight.U_NEED_DEADLY:
		return "a dehydrating housemate should be a deadly case (%.2f)" % dying
	if Kindness.help_score(dying) <= 0.65:
		return "a dose for the dying should weigh over the hearth's 0.65 (%.2f)" % Kindness.help_score(dying)
	return _problems(w)


# --- belonging_lonely ------------------------------------------------------------------------------

func company_only_once_lonely() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tam = _who(w, "Tamsin")
	hale.action = null
	hale.tier = 1
	var c: Dictionary = defs.get_def("needs", "belonging").change
	# Met (above the first stage): no company sought.
	for lvl in [100.0, 60.0, 31.0]:
		hale.needs["belonging"] = lvl
		var r := _think(w, hale)
		if _score(r[0], "company") >= 0.0:
			return "belonging %d is met: no company should be sought (%.2f)" % [lvl, _score(r[0], "company")]
	# Lonely: sought in earnest, over a life's aim and the least chores.
	hale.needs["belonging"] = 25.0
	var rl := _think(w, hale)
	var cl := _score(rl[0], "company")
	if cl < AI.COMPANY_LONELY - 0.001 or cl <= 0.2:
		return "lonely, company should be sought over a life's aim (%.2f)" % cl
	# Isolated: among the household's wants.
	hale.needs["belonging"] = 5.0
	var ri := _think(w, hale)
	var ci := _score(ri[0], "company")
	if ci < AI.COMPANY_ISOLATED - 0.001 or ci <= cl:
		return "isolated, company should be sought harder (%.2f, lonely %.2f)" % [ci, cl]
	print("   company: met none, lonely %.2f, isolated %.2f" % [cl, ci])
	# Lonely beside a free housemate: they go and talk.
	hale.needs["belonging"] = 25.0
	tam.action = null
	tam.tier = 1
	tam.pos = Places.free_beside(w, Rect2i(hale.pos, Vector2i.ONE), hale.pos + Vector2i(4, 0))
	var since := w.time
	hale.ai.erase("idle_until")
	hale.ai.erase("next_think")
	hale.ai.erase("bench")
	AI.act(w, defs, hale, {"name": "company", "score": cl})
	var talked := false
	for i in 60:
		Sim.run(w, defs, 60)
		hale.needs["belonging"] = minf(float(hale.needs["belonging"]), 25.0)
		for ev in w.events:
			if int(ev.t) >= since and ev.kind == "chatted" and hale.id in ev.who:
				talked = true
		if talked:
			break
	if not talked:
		return "lonely Hale should have gone and talked (goal %s)" % hale.ai.get("goal", "")
	if Social.talk_lately(w, hale) <= 0.0:
		return "the talk should be remembered for belonging"
	# Nobody near: set aside for a while (on with the day).
	var w3 := _world()
	var h3 = _who(w3, "Hale")
	h3.action = null
	h3.tier = 1
	h3.needs["belonging"] = 25.0
	for id in w3.entity_ids():
		var o = w3.entities[id]
		if o != h3 and o.kind == "person" and o.alive and o.pos != null:
			o.tier = 2
	AI.act(w3, defs, h3, {"name": "company", "score": cl})
	if not AI.benched(w3, h3, "company"):
		return "with nobody to talk to, company should be set aside for a while"
	if _score(_think(w3, h3)[0], "company") >= 0.0 and String(_think(w3, h3)[1].get("name", "")) == "company":
		return "set aside, company shouldn't be chosen again at once"
	return _problems(w)


func belonging_from_life_together() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var c: Dictionary = defs.get_def("needs", "belonging").change
	var parts := func(e) -> Dictionary:
		var out := {}
		for p in Needs.together_parts(w, defs, e, c):
			out[String(p[0])] = float(p[1])
		return out
	var base := Needs.belonging_target(w, defs, hale, c)
	var p0: Dictionary = parts.call(hale)
	if float(p0.get("home", 0.0)) <= 0.0:
		return "Hale lives with others: that should give belonging (%s)" % [p0]
	if p0.has("work") or p0.has("talk") or p0.has("feast"):
		return "nothing done yet: only living together should count (%s)" % [p0]
	# Pulling their weight at home.
	hale.ai["share"] = {"w": 600, "t": 0}
	var p1: Dictionary = parts.call(hale)
	if absf(float(p1.get("work", 0.0)) - float(c.per_work)) > 0.01:
		return "a full day's work for the household should give per_work (%s)" % [p1]
	# A chat: talk lately, fading over the days.
	var tam = _who(w, "Tamsin")
	Social.chatted(w, defs, hale.id, tam.id)
	var t1: float = float(parts.call(hale).get("talk", 0.0))
	if t1 <= 0.0:
		return "a chat should lift belonging"
	w.time += 4 * Clock.DAY
	var t2: float = float(parts.call(hale).get("talk", 0.0))
	if t2 >= t1 or t2 <= 0.0:
		return "talk should fade over the days (%.2f then %.2f)" % [t1, t2]
	# A feast: fading to nothing over feast_days.
	hale.ai["feast"] = w.time
	var f1: float = float(parts.call(hale).get("feast", 0.0))
	if absf(f1 - float(c.per_feast)) > 0.01:
		return "a feast today should give per_feast (%.2f)" % f1
	w.time += int(float(c.feast_days) * Clock.DAY / 2.0)
	var f2: float = float(parts.call(hale).get("feast", 0.0))
	if absf(f2 - float(c.per_feast) / 2.0) > 0.5:
		return "half way through feast_days, half the feast (%.2f)" % f2
	var lifted := Needs.belonging_target(w, defs, hale, c)
	if lifted <= base:
		return "life together should lift what belonging settles toward (%.1f against %.1f)" % [lifted, base]
	print("   Hale's belonging target: %.1f at first, %.1f with work, talk, and a feast lately (%s)" % [base, lifted, parts.call(hale)])
	# Alone, idle, unspoken to: none of it.
	var pc = w.pc_entity()
	var alone := {}
	for p in Needs.together_parts(w, defs, pc, c):
		alone[String(p[0])] = p[1]
	for id in w.entity_ids():
		var o = w.entities[id]
		if o != pc and o.kind == "person" and Places.home_id(w, o) == Places.home_id(w, pc):
			o.alive = false
	w._roster = {}
	alone = {}
	pc.ai.erase(Social.TALK_KEY)
	pc.ai.erase("feast")
	pc.ai["share"] = {"w": 0, "t": 0}
	for p in Needs.together_parts(w, defs, pc, c):
		alone[String(p[0])] = p[1]
	if not alone.is_empty():
		return "living alone, idle, unspoken to: nothing from life together (%s)" % [alone]
	return ""


# --- village_projects ------------------------------------------------------------------------------

const BR := "brackenford"


func _pe(w: World, pid: String):
	return w.entities[int(w.place_ids[pid])]


## The village's draw parts set by hand ([people, kinds, wealth, food, plantings, roads] points).
func _draw(w: World, pid: String, f: Array) -> void:
	var st: Dictionary = _pe(w, pid).ai.get(Culture.KEY, {})
	st["f"] = f
	_pe(w, pid).ai[Culture.KEY] = st


## The household's wants for this hour, as the head sees them, set to none (chores covered).
func _covered(w: World, pid: String) -> void:
	var head = Trouble.decider(w, defs, pid)
	Priorities.of(w, defs, head)
	var key := "%d|%s|%d" % [w.get_instance_id(), pid, w.time / Clock.HOUR]
	Priorities._cache[key] = {}
	load("res://sim/systems/longing.gd").forget(w)   # (1.6: and how well fed it is, looked at afresh)
	Priorities.of(w, defs, head)
	Priorities._cache[key] = {}


func _full(w: World, pid: String) -> void:
	var st = Places.stores(w, defs, Places.area(w, pid))[0]
	_give(w, st.storage, "dried_berries", 400)


func a_head_picks_the_weakest_part() -> String:
	var w := _world()
	var head = Trouble.decider(w, defs, BR)
	if head == null:
		return "Brackenford has no head"
	# A chore wanted (the stores emptied of food): no project.
	for st in Places.stores(w, defs, Places.area(w, BR)):
		for x in st.storage.duplicate():
			if float(defs.get_def("items", x.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(String(x.item), -int(x.qty))
				st.storage.erase(x)
	Priorities.forget(w)
	if Projects.covered(w, defs, BR, head):
		return "with no food in store, Brackenford's chores aren't covered (%s)" % [Priorities.of(w, defs, head).keys()]
	_draw(w, BR, [12, 30, 25, 1, 20, 5])
	Projects.day(w, defs)
	if not Projects.of(w, BR).is_empty():
		return "a project set while a chore is wanted: %s" % [Projects.of(w, BR)]
	# Covered: food the weakest part.
	_full(w, BR)
	_covered(w, BR)
	Projects.day(w, defs)
	var p := Projects.of(w, BR)
	if String(p.get("k", "")) != "food":
		return "food weakest: the project should be more food laid by, not %s" % [p]
	var days := Projects._food_days(w, defs, BR)
	if absf(float(p.n) - minf(100.0, days + Projects.FOOD_STEP_DAYS)) > 1.0:
		return "the food project should lay by %d more days a head (%.1f now, %s)" % [Projects.FOOD_STEP_DAYS, days, p]
	print("   food weakest: %s (%.0f days a head now)" % [p, days])
	# Held against a small change, then changed for a much weaker part.
	_draw(w, BR, [12, 2, 25, 3, 20, 5])   # (kinds 2/30 against food 3/20: weaker, within the hold)
	w.time += Clock.DAY
	_covered(w, BR)
	Projects.day(w, defs)
	if String(Projects.of(w, BR).get("k", "")) != "food":
		return "inside its hold the project should stand: %s" % [Projects.of(w, BR)]
	_draw(w, BR, [12, 26, 25, 3, 20, 5])   # (kinds 26/30: not weaker)
	w.time += Projects.HOLD_DAYS * Clock.DAY
	_covered(w, BR)
	Projects.day(w, defs)
	if String(Projects.of(w, BR).get("k", "")) != "food":
		return "past the hold, with nothing weaker, the project should stand: %s" % [Projects.of(w, BR)]
	_draw(w, BR, [12, 0, 25, 6, 20, 5])   # (kinds 0 against food 6/20 = 0.3: weaker by more than SWITCH)
	for i in Undertakings.LOOK_DAYS:   # (1.6: what stands is weighed against the rest every few days)
		if String(Projects.of(w, BR).get("k", "")) == "food":
			w.time += Clock.DAY
			_covered(w, BR)
			Projects.day(w, defs)
	p = Projects.of(w, BR)
	if String(p.get("k", "")) != "build":
		return "kinds much weaker: the project should be a new kind of building, not %s" % [p]
	var type := String(p.x)
	if not type in Projects.lacking(w, defs, BR) and not Projects._has_kind(w, defs, BR, type):
		return "the building (%s) should be one the village lacked" % type
	var pl = Projects.plan_of(w, BR)
	if pl == null or String(pl.type) != type:
		return "the project's plan should be laid (%s)" % type
	if Priorities.home_plan(w, defs, Places.area(w, BR)) == pl:
		return "the project's plan shouldn't be the household's one plan"
	print("   kinds weakest: raising a %s (plan %d laid by %s)" % [type, int(pl.id), w.entities[int(pl.by)].name])
	# The cost (printed): the day's pass over the map, and a think's question.
	var t0 := Time.get_ticks_usec()
	for i in 20:
		Projects.day(w, defs)
	var day_us := (Time.get_ticks_usec() - t0) / 20.0
	var m = Places.members(w, BR)[0]
	t0 = Time.get_ticks_usec()
	for i in 200:
		Projects.option(w, defs, m, Places.area(w, BR), Claims.EMPTY)
	print("   cost: the day's pass %.2f ms (every place); a think's option %.1f us" % [day_us / 1000.0, (Time.get_ticks_usec() - t0) / 200.0])
	return _problems(w)


## 1.6.2 (food_project_gives_way): more food laid by pulls in full while the household is short of plenty, less as the
## stores fill, and at the full surplus no harder than the least of what anyone wants for themselves, in the
## bubble's option and the day step alike; what nobody wants for themselves still goes to it.
func a_food_project_gives_way_as_the_stores_fill() -> String:
	var w := _world()
	var store = Places.stores(w, defs, Places.area(w, BR))[0]
	_pe(w, BR).ai[Projects.KEY] = {"k": "food", "p": 3, "n": 400, "t": Clock.day(w.time)}
	var who = null
	for m in Places.members(w, BR):
		if m.kind == "person" and m.alive and m.id != w.pc:
			who = m
			break
	var was := INF
	var seen := []
	for step in 30:
		w.time += Clock.HOUR   # (the household's surplus is reckoned once an hour)
		var r: Dictionary = Surplus.reckon(w, defs, BR)
		var o: Dictionary = Projects.option(w, defs, who, Places.area(w, BR), Claims.EMPTY)
		if String(o.get("name", "")) != "gather_food":
			return "a food project is worked by gathering food: %s" % [o]
		seen.append([float(r.days), float(r.enough), float(o.score)])
		if float(r.days) < float(r.enough) and absf(float(o.score) - Projects.SCORE) > 0.0001:
			return "short of enough (%.0f days of %.0f), the project pulls in full, not %.3f" % [r.days, r.enough, o.score]
		if float(o.score) > was + 0.0001:
			return "the fuller the stores the less it pulls: %s" % [seen]
		was = float(o.score)
		if float(r.s) >= 1.0:
			break
		_give(w, store.storage, "dried_berries", 60)
	if not seen.any(func(x): return x[2] >= Projects.SCORE) or absf(was - Projects.LAID_BY) > 0.0001:
		return "from all its pull to the least of it: %s" % [seen]
	if was >= Longing.strength(0.3, 0.0, 1.0) or was <= 0.12:
		return "with plenty, whoever is a third short of what they want goes to that first, and nobody idles (%.3f)" % was
	# the day step: with plenty, none of the spare hours before people's own wants, and some after them
	var got := []
	for food in [false, true]:
		if not food:
			for x in store.storage.duplicate():
				if String(x.item) == "dried_berries":
					w.ledger_change("dried_berries", -int(x.qty))
					store.storage.erase(x)
		else:
			_give(w, store.storage, "dried_berries", 2400)
		w.time += Clock.HOUR
		got.append(Projects.pull(w, defs, BR, Projects.of(w, BR)))
	if got != [1.0, 0.0]:
		return "the day step gives it the same share: %s" % [got]
	print("   days of lasting food, and how hard it pulls: %s" % [seen.map(func(x): return "%.0f: %.3f" % [x[0], x[2]])])
	return ""


func villagers_work_it_below_chores() -> String:
	var w := _world()
	var head = Trouble.decider(w, defs, BR)
	_full(w, BR)
	_draw(w, BR, [12, 0, 25, 19, 20, 5])
	_covered(w, BR)
	Projects.day(w, defs)
	var p := Projects.of(w, BR)
	var pl = Projects.plan_of(w, BR)
	if String(p.get("k", "")) != "build" or pl == null:
		return "a build project with its plan: %s" % [p]
	var worked := 0
	var chose_it := 0
	for m in Places.members(w, BR):
		if m.kind != "person" or not m.alive or m.id == w.pc:
			continue
		m.action = null
		Priorities.forget(w)
		var po: Dictionary = Projects.option(w, defs, m, Places.area(w, BR), Claims.EMPTY)
		if not po.is_empty():
			worked += 1
			if absf(float(po.score) - Projects.SCORE) > 0.0001:
				return "the project's work should weigh %.3f (%s %.3f)" % [Projects.SCORE, po.name, po.score]
			if not String(po.name) in ["supply_plan", "build"] or int(po.get("plan", -1)) != int(pl.id):
				return "a build project is worked by supplying and raising its plan (%s)" % [po]
		var r := _think(w, m)
		var best: Dictionary = r[1]
		var above := (r[0] as Array).any(func(o): return int(o.get("project", 0)) == 0 and float(o.score) > Projects.SCORE and not AI.benched(w, m, String(o.name)))
		if int(best.get("project", 0)) == 1:
			chose_it += 1
			if above:
				return "%s chose the project over a weightier option" % m.name
		elif not po.is_empty() and not above:
			return "%s had nothing weightier and should work the project, not %s (%.2f)" % [m.name, best.get("name", ""), best.get("score", 0.0)]
		for o in r[0]:
			if String(o.name) in ["stock_firewood", "stock_water", "tend_fire", "tend_animals", "farm", "preserve", "arm", "remedy", "supply_plan", "build"] \
					and int(o.get("project", 0)) == 0 and float(o.score) <= Projects.SCORE:
				return "a chore (%s %.3f) should weigh more than the project" % [o.name, o.score]
	if worked == 0:
		return "nobody of Brackenford weighed the project's work"
	print("   %d of Brackenford could work the project (%.3f), %d chose it now (the rest had weightier work)" % [worked, Projects.SCORE, chose_it])
	# With nothing weightier: a villager whose chores are all done works it.
	var idle_one = null
	for m in Places.members(w, BR):
		if m.kind == "person" and m.alive and not Projects.option(w, defs, m, Places.area(w, BR), Claims.EMPTY).is_empty():
			idle_one = m
			break
	if idle_one != null:
		var opts: Array = [{"name": "idle", "score": 0.05}, {"name": "pursue_aim", "score": 0.2}]
		if AI._beaten(w, idle_one, opts, Projects.SCORE):
			return "an aim and idling shouldn't beat the project"
		opts.append({"name": "tend_lamp", "score": 0.21})
		if not AI._beaten(w, idle_one, opts, Projects.SCORE):
			return "the least chore (a lamp) should beat the project"
	var before_labour := float(pl.labour)
	# The day step: chores first, the project with the spare hours.
	# (1.1: a plan of the household's own comes first, as it should: Brackenford may lay a pen and
	# raise it over a few days before the spare hours reach the project, so up to a week; 1.3, skill_pace:
	# learning slows sooner, so the pen's gathering runs a day longer: day 8 on this world, so ten days; 1.3.2: and a stone house of their own
	# before it, so twenty)
	var pl2 = pl
	var moved := false
	var days := 0
	w.skipping = true
	while days < 20 and not moved:
		Chronicle.run_days(w, defs, 1)
		days += 1
		pl2 = Building.get_plan(w, int(pl.id))
		moved = pl2 == null or float(pl2.labour) > before_labour or not pl2.delivered.is_empty()
	w.skipping = false
	w.pc_entity().tier = 1   # (as a skip's end has it: the day step leaves the player out of the bubble)
	if not moved:
		return "twenty days of the day step should have worked the project's plan (%s)" % [pl2]
	print("   the day step, %d days: the %s %s" % [days, String(p.x), "is built" if pl2 == null else "has %s delivered, %.1f h of labour" % [pl2.delivered, float(pl2.labour) / 3600.0]])
	# A food project: gathering at the project's score.
	var w2 := _world()
	_full(w2, BR)
	_draw(w2, BR, [12, 30, 25, 1, 20, 5])
	_covered(w2, BR)
	Projects.day(w2, defs)
	if String(Projects.of(w2, BR).get("k", "")) != "food":
		return "a food project: %s" % [Projects.of(w2, BR)]
	var fm = null
	for m in Places.members(w2, BR):
		if m.kind == "person" and m.alive:
			fm = m
			break
	fm.action = null
	var fo: Dictionary = Projects.option(w2, defs, fm, Places.area(w2, BR), Claims.EMPTY)
	if String(fo.get("name", "")) != "gather_food" or absf(float(fo.get("score", 0.0)) - Projects.SCORE) > 0.0001:
		return "a food project should be weighed as gathering food at the project's score"
	if Surplus.taper(w2, defs, BR) < 1.0:
		return "while laying food by is the project, the household shouldn't let up on food"
	return _problems(w)


func a_wealth_project_sends_a_band() -> String:
	for skip in [false, true]:
		var w := _world()
		var head = Trouble.decider(w, defs, BR)
		_full(w, BR)
		_draw(w, BR, [12, 30, 0, 19, 20, 5])
		_covered(w, BR)
		w.skipping = skip
		var since: int = w.time
		Projects.day(w, defs)
		var p := Projects.of(w, BR)
		if String(p.get("k", "")) != "wealth":
			return "wealth weakest: %s" % [p]
		var band := ""
		for ev in w.events:
			if int(ev.t) < since:
				continue
			if ev.kind == "trip_set" and String(ev.data.get("k", "")) == "explore":
				band = "a band to a ruin (%s)" % ev.data.get("nm", "")
			elif ev.kind == "round_set" and String(ev.data.get("from", "")) == BR:
				band = "a caravan to %s" % ev.data.get("to", "")
		if band == "":
			return "a wealth project should send a band to a ruin or a caravan (%s)" % ("in a skip" if skip else "live")
		if int(p.get("b", -1)) != Clock.day(w.time):
			return "the band's day should be kept (%s)" % [p]
		print("   wealth weakest, %s: %s" % ["a skip" if skip else "live", band])
		var n := w.events.size()
		w.time += Clock.DAY
		_covered(w, BR)
		Projects.day(w, defs)
		for i in range(n, w.events.size()):
			var ev = w.events[i]
			if (ev.kind == "trip_set" and String(ev.data.get("k", "")) == "explore") or (ev.kind == "round_set" and String(ev.data.get("from", "")) == BR):
				return "another band the next day: a project's band rests %d days" % Projects.BAND_REST_DAYS
		w.skipping = false
		var pr := _problems(w)
		if pr != "":
			return pr
	# Never from the player's village.
	var w3 := _world()
	var home := Places.home_id(w3, w3.pc_entity())
	_draw(w3, home, [6, 30, 0, 19, 20, 5])
	var hp: Dictionary = Projects.make(w3, defs, home, Trouble.decider(w3, defs, home), 2)
	if not hp.is_empty():
		return "the player's village takes no wealth project (its bands are the player's): %s" % [hp]
	return ""


func a_skill_lacking_project_seeks_a_teacher() -> String:
	var w := _world()
	_full(w, BR)
	var folk: Array = Places.members(w, BR).filter(func(m): return m.kind == "person" and m.alive)
	for m in folk:
		m.ai["plans"] = []
	# Every kind it lacks that needs no plan, planned already (so only plan-gated kinds are lacking).
	for type in Projects.lacking(w, defs, BR):
		if not bool(defs.get_def("structures", type).get("build", {}).get("plan", false)):
			var at: Vector2i = Priorities.site_for(w, defs, Places.area(w, BR), type)
			if at.x < 0 or Building.place(w, defs, type, at, folk[0].id) != "":
				return "couldn't lay a %s at Brackenford for the check" % type
	var lack := Projects.lacking(w, defs, BR)
	if lack.is_empty():
		return "Brackenford should lack a kind of building"
	var want := String(lack[0])
	var maud = _who(w, "Maud")
	if maud == null:
		return "no Maud"
	Plans.learn(w, defs, maud, want, "taught")
	_draw(w, BR, [12, 0, 25, 19, 20, 5])
	_covered(w, BR)
	var since: int = w.time
	Projects.day(w, defs)
	var p := Projects.of(w, BR)
	if String(p.get("k", "")) != "seek" or String(p.get("x", "")) != Seek.PLAN_KEY + want:
		return "a kind it can't lay out (%s, nobody knows the plan): a seeker for the plan, not %s" % [want, p]
	var out = null
	for m in folk:
		if m.ai.has("sally"):
			out = m
	if out == null:
		return "the seeker should be out (live)"
	var tr: Dictionary = Trip.state(Trip.band_of(w, out))
	if String(tr.get("k", "")) != "seek" or String(tr.get("to", "")) != Seek.PLAN_KEY + want:
		return "the band should seek the plan (%s)" % [tr]
	print("   lacking a %s nobody can lay out: %s leads a band to %s" % [want, out.name, tr.get("nm", "")])
	# A craft nobody knows (an ungated skill), settled by the numbers in a skip: brought home.
	var w2 := _world()
	_full(w2, BR)
	var f2: Array = Places.members(w2, BR).filter(func(m): return m.kind == "person" and m.alive)
	var craft := ""
	for sk in Surplus.cfg(defs).get("useful_skills", []):
		if not bool(defs.get_def("skills", sk).get("taught_gated", false)):
			craft = String(sk)
			break
	for m in f2:
		m.skills[craft] = minf(float(m.skills.get(craft, 0.0)), 1.0)
	var t2 = _who(w2, "Maud")
	t2.skills[craft] = 9.0
	Social.shift(w2, t2.id, f2[0].id, 60.0)
	if Projects.craft_to_seek(w2, defs, BR) == "":
		return "a craft nobody of Brackenford knows, taught elsewhere, should be one to seek"
	var key := craft   # (an ungated one: learned to Seek.GOAL_LEVEL from a teacher well above it)
	if not Seek.teaches(w2, defs, t2, key) or Seek.knows(w2, defs, f2[0], key):
		return "Maud should teach %s and Brackenford not know it" % key
	w2.skipping = true
	var ok: bool = Projects._seeker(w2, defs, BR, key)
	w2.skipping = false
	if not ok:
		return "a seeker for %s should be sent" % key
	var brought := f2.any(func(m): return Seek.knows(w2, defs, m, key))
	var why := ""
	for ev in w2.events:
		if ev.kind == "trip_over" and String(ev.data.get("sk", "")) == key:
			why = String(ev.data.get("outcome", ""))
	print("   a craft nobody knows (%s): sought, %s" % [key, why])
	if not brought:
		return "settled in a skip, the seeker should bring %s home (%s)" % [key, why]
	return _problems(w2)


func the_player_sets_their_villages_project() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var pe = _pe(w, home)
	var other = null
	for m in Places.members(w, home):
		if m.kind == "person" and m.alive and m.id != w.pc:
			other = m
	pe.ai["head"] = other.id
	if Projects.heads(w, defs, pc, home):
		return "with another at the head, the player doesn't head the village"
	var why: String = Commands.apply(w, defs, {"type": "set_project", "k": "food"})
	if why == "":
		return "not heading it, the player shouldn't set its project"
	pe.ai["head"] = pc.id
	if not Projects.heads(w, defs, pc, home):
		return "the player should head the village now"
	why = Commands.apply(w, defs, {"type": "set_project", "k": "food"})
	if why != "":
		return "heading it, the player should set its project: %s" % why
	if String(Projects.of(w, home).get("k", "")) != "food":
		return "the village's project should be food: %s" % [Projects.of(w, home)]
	# Picked for them never; their villagers work it.
	_draw(w, home, [6, 0, 25, 19, 20, 5])
	_covered(w, home)
	Projects.day(w, defs)
	if String(Projects.of(w, home).get("k", "")) != "food":
		return "the player's choice should stand: %s" % [Projects.of(w, home)]
	other.action = null
	var r := _think(w, other)
	if _score(r[0], "gather_food") < Projects.SCORE - 0.0001:
		return "%s should work the player's project" % other.name
	why = Commands.apply(w, defs, {"type": "set_project", "k": "none"})
	if why != "" or not Projects.of(w, home).is_empty():
		return "the player should drop the project: %s" % why
	print("   heading it: set food, worked by %s, dropped" % other.name)
	return _problems(w)
