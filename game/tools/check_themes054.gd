extends SceneTree
## 0.54: themed villages (sim/systems/bent.gd). A village's bent is 40% its head and 60% its
## people (and a little its land), drifting over about a season; it shifts what the household
## wants (food, fields, arms), sets villages of opposed ways apart, drives a caster out of a
## village against magic, keeps a village from raising what is against its ways and has it raise
## what fits; new life aims are drawn by traits (and the village); belonging follows a shared
## view; misfits leave for like-minded villages; trade follows the bent; it all saves and loads.
## The village sheet's words: tools/ui_themes054_check.gd. tests/test_themes054.py runs both.
##   godot --headless --path game --script res://tools/check_themes054.gd -- --fixtures /abs/fixtures/saves [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Exodus := preload("res://sim/systems/exodus.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Leanings := preload("res://sim/systems/leanings.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-22T00:00:00Z"

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	fixtures = String(args.get("fixtures", ""))
	var failed := 0
	var names := ["the_bent_follows_its_head_and_its_people", "the_bent_drifts", "the_head_may_declare_it",
			"priorities_shift_with_the_bent", "a_village_against_magic_drives_a_caster_out", "the_banished_are_set_upon",
			"opposed_ways_lower_regard", "never_built_against_its_ways", "a_village_raises_what_fits",
			"new_aims_drawn_by_traits", "the_new_aims_measure_progress", "belonging_follows_a_shared_view",
			"misfits_leave_for_like_minded_villages", "children_lean_to_their_village", "trade_follows_the_bent",
			"a_quarry_works_at_home", "a_village_of_stone_clears_the_woods", "the_woods_think_ill_of_the_stripped",
			"the_land_about_home_counts", "grumbles_and_contentments", "the_village_leans_to_what_it_says",
			"an_unanswered_grumble_presses", "places_that_answer_draw_them", "the_player_eases_a_grumble", "news_carries_what_folk_say", "a_split_village_is_said_split",
			"magic_land_and_ward", "it_saves_and_loads", "old_worlds_load"]
	if args.has("only"):
		names = [String(args.only)]
	for name in names:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {"founds": true})
	w._defs = defs
	w.checks = true
	var cal: Dictionary = defs.config.calendar
	while Clock.season(w.time, cal) != "spring":
		w.time += Clock.DAY
	return w


func _place(w: World, pid: String) -> Dictionary:
	for p in w.map.places:
		if String(p.id) == pid:
			return p
	return {}


func _pe(w: World, pid: String):
	return w.entities[int(w.place_ids[pid])]


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].kind == "person" and w.entities[id].name == name:
			return w.entities[id]
	return null


## `n` grown strangers at `pid` with these traits (and aim, if any).
func _folk(w: World, pid: String, n: int, traits: Array, aim := "", tag := "Folk") -> Array:
	var out := []
	var y := Clock.year_seconds(defs.config.calendar)
	for i in n:
		var e = Chronicle._new_adult(w, defs, "%s %s %d" % [tag, pid, i], w.time - (30 + i % 7) * y, pid)
		e.ai["traits"] = traits.duplicate()
		if aim != "":
			e.ai["aim"] = {"id": aim, "skill": "", "since": w.time}
		out.append(e)
	return out


## A village's bent set outright: {theme: share} (the rest shared evenly).
func _set_bent(w: World, pid: String, mix: Dictionary) -> void:
	var out := {}
	var rest := 1.0
	for th in mix:
		rest -= float(mix[th])
	var others: Array = Bent.ids(defs).filter(func(t): return not mix.has(t))
	for th in Bent.ids(defs):
		out[th] = float(mix[th]) if mix.has(th) else rest / float(maxi(1, others.size()))
	_pe(w, pid).ai[Bent.KEY] = Bent._thousandths(out)
	Bent._rev += 1


func _even(w: World, pid: String) -> void:
	_set_bent(w, pid, {})


func _view(e, mix: Dictionary) -> void:
	var out := {}
	var rest := 1.0
	for th in mix:
		rest -= float(mix[th])
	var others: Array = Bent.ids(defs).filter(func(t): return not mix.has(t))
	for th in Bent.ids(defs):
		out[th] = float(mix[th]) if mix.has(th) else rest / float(maxi(1, others.size()))
	e.ai[Bent.VIEW] = Bent._thousandths(out)


## Food in a place's stores: `qty` dried berries in the first, after emptying every store of food.
func _food(w: World, pid: String, qty: int) -> void:
	var nut: Dictionary = Places.item_property(defs, "nutrition")
	for s in Places.stores(w, defs, Places.area(w, pid)):
		for st in s.storage.duplicate():
			if float(nut.get(String(st.item), 0.0)) > 0.0:
				w.ledger_change(st.item, -int(Inventory.take(s.storage, st.item, 99999).qty))
	if qty > 0:
		var s = Lazy.l("res://sim/systems/raids.gd").store_in(w, Places.area(w, pid))
		Inventory.add(s.storage, "dried_berries", qty)
		w.ledger_change("dried_berries", qty)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _skip(w: World) -> void:
	Lazy.l("res://sim/systems/tier3.gd").lift_all(w, defs)
	w.skipping = true
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.tier == 1 and id != w.pc and Places.home_id(w, e) != "":
			Lazy.l("res://sim/systems/tiers.gd").demote(w, defs, e)


# --- the checks -------------------------------------------------------------------------------

func the_bent_follows_its_head_and_its_people() -> String:
	var w := _world()
	var folk := _folk(w, "brackenford", 6, ["steady", "caring"], "land")
	var lead = _folk(w, "brackenford", 1, ["bold", "ambitious"], "warrior", "Head")[0]
	_pe(w, "brackenford").ai["head"] = lead.id
	var dice: int = w.rng.state
	Bent.day(w, defs)
	if w.rng.state != dice:
		return "working out the bents should draw nothing"
	_pe(w, "brackenford").ai.erase(Bent.SAID)   # (what its folk say also turns it a little: the_village_leans_to_what_it_says)
	Bent._rev += 1
	var people := Bent._people(w, "brackenford")
	var t := Bent.target(w, defs, "brackenford", people)
	if int(t.lead) != lead.id:
		return "the head should lead it: %s" % t.lead
	# the target is 0.4 the head's view and 0.6 the mean of the grown, plus the land
	var lv := Bent.view(w, defs, lead)
	var mean := {}
	var n := 0
	for e in people:
		if Lazy.l("res://sim/systems/trouble.gd")._grown(w, defs, e):
			n += 1
			var v := Bent.view(w, defs, e)
			for th in v:
				mean[th] = float(mean.get(th, 0.0)) + float(v[th])
	var land := Bent.land_of(w, defs, "brackenford")
	var want := {}
	var s := 0.0
	for th in Bent.ids(defs):
		want[th] = 0.4 * float(lv.get(th, 0.0)) + 0.6 * float(mean.get(th, 0.0)) / float(n) + 0.15 * float(land.get(th, 0.0))
		s += float(want[th])
	for th in Bent.ids(defs):
		if absf(float(t.mix[th]) - float(want[th]) / s) > 0.002:
			return "%s: %.3f, want %.3f (0.4 head, 0.6 folk)" % [th, float(t.mix[th]), float(want[th]) / s]
	var war_led: float = float(t.mix.warlike)
	if float(lv.warlike) < 0.25:
		return "a bold, ambitious would-be fighter should lean to war: %s" % [lv]
	# a new head from the folk: the war share falls by 0.4 of the difference in their views
	_pe(w, "brackenford").ai["head"] = folk[0].id
	var t2 := Bent.target(w, defs, "brackenford", people)
	var drop := war_led - float(t2.mix.warlike)
	var fv := Bent.view(w, defs, folk[0])
	if drop < 0.3 * (float(lv.warlike) - float(fv.warlike)):
		return "a new head should turn it: war %.3f -> %.3f" % [war_led, float(t2.mix.warlike)]
	if float(t2.mix.farming) <= float(t.mix.farming):
		return "with a steady farmer at its head it should lean more to farming"
	print("  head bold/ambitious: war %.3f; head steady/caring: war %.3f, farming %.3f -> %.3f" % [war_led, float(t2.mix.warlike), float(t.mix.farming), float(t2.mix.farming)])
	return _problems(w)


func the_bent_drifts() -> String:
	var w := _world()
	_folk(w, "brackenford", 6, ["bold", "ambitious"], "warrior")
	_set_bent(w, "brackenford", {"farming": 0.6})
	var t := Bent.target(w, defs, "brackenford", Bent._people(w, "brackenford"))
	var was: float = Bent.shares(w, "brackenford").farming
	var goal: float = float(t.mix.farming)
	Bent.day(w, defs)
	var k: float = 1.0 - pow(0.5, 1.0 / float(defs.config.themes.half_life_days))
	var now: float = Bent.shares(w, "brackenford").farming
	if absf((was - now) - (was - goal) * k) > 0.01:
		return "a day should move it %.3f of the way: %.3f -> %.3f (target %.3f)" % [k, was, now, goal]
	for d in 19:
		w.time += Clock.DAY
		Bent.day(w, defs)
	var after: float = Bent.shares(w, "brackenford").farming
	var gap0: float = was - goal
	var gap: float = after - goal
	if gap > gap0 * 0.62 or gap < gap0 * 0.38:
		return "after 20 days (the half-life) about half the gap should be left: %.3f of %.3f" % [gap, gap0]
	print("  farming %.3f -> %.3f after a day, %.3f after 20 (target %.3f)" % [was, now, after, goal])
	return ""


func the_head_may_declare_it() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	if Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, home) != pc:
		return "the player should head the homestead in a fresh world"
	var bree = _who(w, "Bree")
	if Bent.declare_refusal(w, defs, bree, "warlike") == "":
		return "Bree doesn't head Brackenford: she can't say what it's about"
	Bent.day(w, defs)
	var before: float = Bent.target(w, defs, home, Bent._people(w, home)).mix.warlike
	var why: String = Commands.apply(w, defs, {"type": "declare_bent", "theme": "warlike"})
	if why != "":
		return "the head declares: %s" % why
	var after: float = Bent.target(w, defs, home, Bent._people(w, home)).mix.warlike
	if after - before < 0.25:
		return "declaring war should push it as a head's nature does: %.3f -> %.3f" % [before, after]
	if _events(w, "declared_bent").is_empty():
		return "a declaration is recorded"
	Commands.apply(w, defs, {"type": "declare_bent", "theme": ""})
	var back: float = Bent.target(w, defs, home, Bent._people(w, home)).mix.warlike
	if absf(back - before) > 0.002:
		return "taking it back leaves it to the head's nature again: %.3f vs %.3f" % [back, before]
	print("  the homestead's war share %.3f, declared %.3f" % [before, after])
	return ""


func priorities_shift_with_the_bent() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var home := Places.home_id(w, hale)
	for e in Places.members(w, home):
		for st in e.inventory.duplicate():
			if defs.get_def("items", String(st.item)).has("weapon"):
				w.ledger_change(String(st.item), -int(Inventory.take(e.inventory, String(st.item), 999).qty))
	_even(w, home)
	Priorities._cache.clear()
	var even := Priorities._work_out(w, defs, home)
	var winter_even := Priorities.winter_food(w, defs, home, 5.0)
	var fields_even := Priorities.fields_wanted(w, defs, Priorities.members(w, home), home)
	_set_bent(w, home, {"farming": 0.45})
	Priorities._cache.clear()
	var farm := Priorities._work_out(w, defs, home)
	var fields_farm := Priorities.fields_wanted(w, defs, Priorities.members(w, home), home)
	var s: float = Bent.strength(w, defs, home, "farming")
	if not farm.has("food") or not even.has("food"):
		return "a spring household wants food in store: %s / %s" % [even.keys(), farm.keys()]
	# (1.6: in early spring a home wants a standing few days, the bent's share of the winter's coming in with the climb to it)
	var ratio: float = Priorities.winter_food(w, defs, home, 5.0) / winter_even
	if float(farm.food.want) <= float(even.food.want):
		return "and some of that already in spring: %.1f vs %.1f" % [float(farm.food.want), float(even.food.want)]
	if absf(ratio - (1.0 + 0.4 * s)) > 0.02:
		return "farmers want x%.2f the food put by for winter (strength %.2f): got x%.2f" % [1.0 + 0.4 * s, s, ratio]
	if fields_farm <= fields_even:
		return "farmers dig more fields: %d vs %d" % [fields_farm, fields_even]
	if even.has("arms"):
		return "no wolves this season or next, no word of trouble: no arms wanted (%s)" % [even.keys()]
	_set_bent(w, home, {"warlike": 0.4})
	Priorities._cache.clear()
	var war := Priorities._work_out(w, defs, home)
	if not war.has("arms"):
		return "a village given to arms wants them all year: %s" % [war.keys()]
	Bent.day(w, defs)
	_set_bent(w, home, {"warlike": 0.4})
	if not Lazy.l("res://sim/systems/trouble.gd").keeps_watch(w, home):
		Bent.day(w, defs)   # (the day's turn sets the watch; the bent drifts back a little, still strong)
	if not Lazy.l("res://sim/systems/trouble.gd").keeps_watch(w, home):
		return "a village given to arms keeps a watch"
	print("  food wanted x%.2f, fields %d -> %d, arms out of season with war" % [ratio, fields_even, fields_farm])
	return ""


func _make_caster(w: World, e) -> void:
	e.skills["magic"] = 3.0
	if not "hearthglow" in e.spells:
		e.spells.append("hearthglow")
	e.needs["rest"] = 100.0
	e.needs["water"] = 100.0
	e.needs["food"] = 100.0


func a_village_against_magic_drives_a_caster_out() -> String:
	# with no hostility, a cast costs nothing
	var w0 := _world()
	_even(w0, "brackenford")
	var bree0 = _who(w0, "Bree")
	_make_caster(w0, bree0)
	var orrin0 = _who(w0, "Orrin")
	var r0 := Social.opinion(w0, orrin0.id, bree0.id)
	for i in 3:
		Magic.pay(w0, defs, bree0, "hearthglow", bree0.id)
	if Social.opinion(w0, orrin0.id, bree0.id) != r0 or bree0.ai.has(Bent.UNWELCOME):
		return "an even village minds nobody casting"
	var w := _world()
	_set_bent(w, "brackenford", {"anti_magic": 0.4})
	if Bent.hostility(w, defs, "brackenford") < 0.99:
		return "a strongly anti-magic village should be wholly hostile: %.2f" % Bent.hostility(w, defs, "brackenford")
	var bree = _who(w, "Bree")
	var orrin = _who(w, "Orrin")
	_make_caster(w, bree)
	if bree.tier == 1:
		Lazy.l("res://sim/systems/tiers.gd").demote(w, defs, bree)
	var r := Social.opinion(w, orrin.id, bree.id)
	Magic.pay(w, defs, bree, "hearthglow", bree.id)
	var cost := r - Social.opinion(w, orrin.id, bree.id)
	if absf(cost - float(defs.config.themes.hostile.cast_regard)) > 0.01:
		return "a cast seen costs cast_regard x hostility: %.1f" % cost
	var casts := 1
	while _events(w, "told_to_leave").is_empty() and casts < 8:
		Magic.pay(w, defs, bree, "hearthglow", bree.id)
		casts += 1
	if _events(w, "told_to_leave").is_empty():
		return "told to leave once the village thinks ill enough of her: Orrin at %.0f" % Social.opinion(w, orrin.id, bree.id)
	if Places.home_id(w, bree) != "brackenford":
		return "told to leave isn't yet driven out"
	Magic.pay(w, defs, bree, "hearthglow", bree.id)
	if _events(w, "driven_out").is_empty():
		return "casting again once told, she is driven out"
	if Places.home_id(w, bree) == "brackenford":
		return "driven out, she no longer lives there"
	if not Bent.banned_from(w, bree, "brackenford"):
		return "and she is banned from it for a while"
	print("  told to leave after %d casts seen; driven out by the next; now of %s" % [casts, Places.home_id(w, bree)])
	# staying past the days given: driven out at the day's turn
	var w2 := _world()
	_set_bent(w2, "brackenford", {"anti_magic": 0.4})
	var b2 = _who(w2, "Bree")
	_make_caster(w2, b2)
	Social.shift(w2, _who(w2, "Orrin").id, b2.id, -200.0)
	Magic.pay(w2, defs, b2, "hearthglow", b2.id)
	if _events(w2, "told_to_leave").is_empty():
		return "thought ill of already: told at the first cast"
	w2.time += (int(defs.config.themes.hostile.leave_days) + 1) * Clock.DAY
	Bent.day(w2, defs)
	_set_bent(w2, "brackenford", {"anti_magic": 0.4})
	if Places.home_id(w2, b2) == "brackenford" and _events(w2, "driven_out").is_empty():
		return "one who stays past the days given is driven out"
	# the door is shut to her there
	var dw = null
	for s in Places.in_area(w, Places.area(w, "brackenford")):
		if Doors.is_dwelling(defs, s):
			dw = s
			break
	if dw != null and Doors.door(w, defs, dw, bree).open:
		return "the banished find the door shut"
	# a caster at home there holds back from casting
	var w3 := _world()
	_set_bent(w3, "brackenford", {"anti_magic": 0.4})
	var b3 = _who(w3, "Bree")
	_make_caster(w3, b3)
	if not Strain.holds_back(w3, defs, b3):
		return "a caster at home in a village against magic holds back"
	return _problems(w)


func the_banished_are_set_upon() -> String:
	var w := _world()
	_set_bent(w, "brackenford", {"anti_magic": 0.4})
	var pc = w.pc_entity()
	var orrin = _who(w, "Orrin")
	var area := Places.area(w, "brackenford")
	pc.pos = area.get_center()
	orrin.pos = area.get_center() + Vector2i(1, 0)
	orrin.tier = 1
	orrin.action = null
	pc.ai[Bent.UNWELCOME] = {"p": "brackenford", "n": 2, "t": w.time, "out": 1, "until": w.time + 30 * Clock.DAY}
	if Combat.unprovoked(w, orrin, pc):
		return "setting on someone the village drove out isn't unprovoked"
	while Clock.daylight(w.time, defs.config.calendar) <= 0.0:
		w.time += Clock.HOUR
	Bent.hour(w, defs)
	if _events(w, "set_upon").is_empty() or pc.combat.is_empty():
		return "found in the village by day, the banished are set upon: %s" % [pc.combat]
	Combat.leave_combat(w, orrin)
	Combat.leave_combat(w, pc)
	return ""


func opposed_ways_lower_regard() -> String:
	for on in [true, false]:
		var w := _world()
		_set_bent(w, "brackenford", {"magic": 0.45})
		_set_bent(w, "eastmere", {"anti_magic": 0.45})
		var casters := _folk(w, "brackenford", 2, ["curious", "ambitious"], "", "Caster")
		var haters := _folk(w, "eastmere", 2, ["timid", "steady"], "", "Hater")
		for e in casters:
			_view(e, {"magic": 0.5})
		for e in haters:
			_view(e, {"anti_magic": 0.5})
		if not on:
			for e in casters + haters:
				e.ai.erase(Bent.VIEW)
		w.opinions[Vector2i(casters[0].id, haters[0].id)] = 0.0
		w.opinions[Vector2i(haters[0].id, casters[0].id)] = 0.0
		w.opinions[Vector2i(casters[0].id, casters[1].id)] = 0.0
		for d in 30:
			Social.drift(w, defs)
		var across := Social.opinion(w, haters[0].id, casters[0].id)
		var within := Social.opinion(w, casters[0].id, casters[1].id)
		if on and (across >= -5.0 or within <= 5.0):
			return "a hater of magic comes to think ill of a caster's village (%.1f) and two of one mind well (%.1f)" % [across, within]
		if not on and (across != 0.0 or within != 0.0):
			return "without views, regard rests at nothing: %.1f, %.1f" % [across, within]
		if on:
			print("  across opposed ways %.1f, within one %.1f, after 30 days" % [across, within])
			# a chat warms those of one mind more than those at odds
			var a := Social.opinion(w, casters[1].id, casters[0].id)
			Social.chatted(w, defs, casters[0].id, casters[1].id)
			var gain_alike := Social.opinion(w, casters[1].id, casters[0].id) - a
			var b := Social.opinion(w, haters[1].id, casters[1].id)
			Social.chatted(w, defs, casters[1].id, haters[1].id)
			var gain_odd := Social.opinion(w, haters[1].id, casters[1].id) - b
			if gain_alike <= gain_odd:
				return "a chat warms those of one mind more: %.2f vs %.2f" % [gain_alike, gain_odd]
	return ""


func never_built_against_its_ways() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var home := Places.home_id(w, hale)
	hale.skills["construction"] = 15.0
	hale.ai["plans"] = ["stone_house", "stone_storehouse"]
	_even(w, home)
	if String(Priorities._bed_want(w, defs, Places.area(w, home), Priorities.members(w, home), home).get("type", "")) != "stone_house" \
			and not Priorities._bed_want(w, defs, Places.area(w, home), Priorities.members(w, home), home).is_empty():
		return "a mason with the plan builds in stone where nothing is against it"
	_set_bent(w, home, {"hunting": 0.45})
	if not Bent.against(w, defs, home, "stone_house"):
		return "stone is against a village of the woods"
	var bw := Priorities._bed_want(w, defs, Places.area(w, home), Priorities.members(w, home), home)
	if not bw.is_empty() and String(bw.type) != "hut":
		return "a hunting village builds its houses in wood: %s" % [bw]
	if Priorities.plan(w, defs, hale, "stone_house") != "against its ways":
		return "no villager lays out a stone house there: %s" % Priorities.plan(w, defs, hale, "stone_house")
	var pc = w.pc_entity()
	pc.skills["construction"] = 15.0
	pc.ai["plans"] = ["stone_house"]
	if Priorities.plan(w, defs, pc, "stone_house") == "against its ways":
		return "the player may build anything"
	_set_bent(w, "brackenford", {"anti_magic": 0.45})
	if not Bent.against(w, defs, "brackenford", "shrine"):
		return "no standing stones in a village against magic"
	if Bent.against(w, defs, "brackenford", "hut"):
		return "a hut is nobody's theme"
	return ""


func a_village_raises_what_fits() -> String:
	var w := _world()
	var members := Priorities.members(w, "brackenford")
	_set_bent(w, "brackenford", {"mercantile": 0.4})
	var have := {}
	for s in Places.in_area(w, Places.area(w, "brackenford")):
		have[s.type] = true
	var want := Bent.building_want(w, defs, "brackenford", members, {}, have)
	if String(want.get("type", "")) != "market_stall":
		return "a trading village puts up a market stall: %s" % [want]
	_set_bent(w, "brackenford", {"mining": 0.4})
	var orrin = _who(w, "Orrin")
	var known := {}
	for t in Lazy.l("res://sim/systems/plans.gd").known(orrin):
		known[t] = orrin.id
	if not known.has("quarry"):
		return "Orrin knows the quarry's plan (map.json): %s" % [known.keys()]
	var mw := Bent.building_want(w, defs, "brackenford", members, known, have)
	if String(mw.get("type", "")) != "quarry":
		return "a village of stone and iron raises a quarry: %s" % [mw]
	_set_bent(w, "brackenford", {"magic": 0.4})
	var sw := Bent.building_want(w, defs, "brackenford", members, {}, have)
	if String(sw.get("type", "")) != "shrine":
		return "a casting village raises standing stones: %s" % [sw]
	_even(w, "brackenford")
	if not Bent.building_want(w, defs, "brackenford", members, known, have).is_empty():
		return "an even village raises nothing for its ways"
	return ""


func new_aims_drawn_by_traits() -> String:
	var w := _world()
	_even(w, "eastmere")
	var counts := {"timid": 0, "bold": 0}
	var land := {"steady": 0, "bold": 0}
	for pair in [["timid", ["timid", "steady"]], ["bold", ["bold", "curious"]]]:
		var folk := _folk(w, "eastmere", 100, pair[1], "", "Draw " + String(pair[0]))
		for e in folk:
			e.ai.erase("aim")
			Purpose._draw(w, defs, e)
			var g := String(e.ai.get("aim", {}).get("id", ""))
			if g == "no_magic":
				counts[pair[0]] += 1
			if g == "land":
				land["steady" if pair[0] == "timid" else "bold"] += 1
	if counts.timid < 3 * maxi(1, counts.bold) or counts.timid < 8:
		return "the timid and steady live for an end to magic far more often: %s" % [counts]
	if land.steady <= land.bold:
		return "the steady live for the land more often: %s" % [land]
	# a caster never takes up an end to magic
	var c = _folk(w, "eastmere", 1, ["timid", "steady"], "", "Caster")[0]
	c.spells.append("hearthglow")
	if "no_magic" in Purpose.choices(w, defs, c):
		return "a caster doesn't live for an end to magic"
	# a village's ways draw its people's aims
	_set_bent(w, "eastmere", {"hunting": 0.45})
	var hunt := 0
	for e in _folk(w, "eastmere", 60, ["steady", "caring"], "", "Woods"):
		e.ai.erase("aim")
		Purpose._draw(w, defs, e)
		if String(e.ai.get("aim", {}).get("id", "")) == "hunt":
			hunt += 1
	_even(w, "eastmere")
	var hunt_even := 0
	for e in _folk(w, "eastmere", 60, ["steady", "caring"], "", "Even"):
		e.ai.erase("aim")
		Purpose._draw(w, defs, e)
		if String(e.ai.get("aim", {}).get("id", "")) == "hunt":
			hunt_even += 1
	if hunt <= hunt_even:
		return "a village of the woods draws its people to live for the hunt: %d vs %d" % [hunt, hunt_even]
	print("  an end to magic: timid %d of 100, bold %d of 100; the land: steady %d, bold %d; the hunt in the woods %d of 60, even %d" % [counts.timid, counts.bold, land.steady, land.bold, hunt, hunt_even])
	return ""


func the_new_aims_measure_progress() -> String:
	var w := _world()
	var e = _folk(w, "eastmere", 1, ["steady", "caring"], "", "Measured")[0]
	for s in Places.stores(w, defs, Places.area(w, "eastmere")):   # (no coin at home to share)
		w.ledger_change("coin", -int(Inventory.take(s.storage, "coin", 9999).qty))
	var p := func(id: String, skill := "") -> float:
		return Purpose.progress(w, defs, e, {"id": id, "skill": skill})
	if p.call("trade") != 0.0:
		return "no coin, no progress in trade"
	Inventory.add(e.inventory, "coin", 30)
	w.ledger_change("coin", 30)
	if p.call("trade") < 1.0:
		return "thirty coin of their own is wealth enough: %.2f" % p.call("trade")
	e.skills["farming"] = 3.0
	e.ai.erase("aim")
	var why: String = Purpose.take_up(w, defs, e, "land")
	if why != "" or String(e.ai.get("aim", {}).get("skill", "")) != "farming":
		return "living for the land takes the listed skill they're best at: %s %s" % [why, e.ai.get("aim", {})]
	var land_at := float(defs.get_def("goals", "land").level)   # (0.54.2: 50, was 8)
	if absf(Purpose.progress(w, defs, e, e.ai.aim) - 3.0 / land_at) > 0.001:
		return "farming 3 of %d: %.2f" % [int(land_at), Purpose.progress(w, defs, e, e.ai.aim)]
	e.skills["farming"] = land_at
	if Purpose.progress(w, defs, e, e.ai.aim) < 1.0:
		return "farming at the aim's level is the land's aim reached"
	var others := _folk(w, "eastmere", 5, ["caring", "steady"], "", "Fond")
	for o in others:
		w.opinions[Vector2i(o.id, e.id)] = 50.0
	if p.call("care") < 1.0:
		return "five who think warmly of them: cared for others: %.2f" % p.call("care")
	_set_bent(w, "eastmere", {"anti_magic": 0.45})
	if p.call("no_magic") < 1.0:
		return "their village wholly against magic: an end to magic reached"
	return ""


func belonging_follows_a_shared_view() -> String:
	var w := _world()
	_set_bent(w, "eastmere", {"anti_magic": 0.45})
	var a = _folk(w, "eastmere", 1, ["timid", "steady"], "no_magic", "Fits")[0]
	var b = _folk(w, "eastmere", 1, ["curious", "ambitious"], "magic", "Odd")[0]
	b.spells.append("hearthglow")
	b.skills["magic"] = 6.0
	a.bed = null   # (each judged by the village alone: under one roof their own two views would meet)
	b.bed = null
	Bent.day(w, defs)
	_set_bent(w, "eastmere", {"anti_magic": 0.45})
	Bent.day(w, defs)
	var fa := Bent.fit_home(a)
	var fb := Bent.fit_home(b)
	if fa <= 0.3 or fb >= -0.3:
		return "one who lives for an end to magic fits a village against it (%.2f), a caster doesn't (%.2f)" % [fa, fb]
	var c: Dictionary = defs.get_def("needs", "belonging").change
	var ta := Needs.belonging_target(w, defs, a, c)
	var tb := Needs.belonging_target(w, defs, b, c)
	var want := float(c.per_shared_view) * (fa - fb)
	if absf((ta - tb) - want) > 1.0:
		return "belonging differs by per_shared_view x the fits: %.1f vs %.1f (want %.1f apart)" % [ta, tb, want]
	if tb > float(defs.get_def("needs", "belonging").stages[0].at_or_below):
		return "the caster among haters of magic should be lonely: %.1f" % tb
	print("  fit %.2f / %.2f; belonging settles at %.0f / %.0f" % [fa, fb, ta, tb])
	return ""


func misfits_leave_for_like_minded_villages() -> String:
	var w := _world()
	var haters := _folk(w, "brackenford", 9, ["timid", "steady"], "no_magic", "Hater")
	var casters := _folk(w, "brackenford", 2, ["curious", "ambitious"], "magic", "Caster")
	Social.form(w, "partner", casters[0].id, casters[1].id)
	for e in casters:
		e.spells.append("hearthglow")
		e.skills["magic"] = 6.0
	_pe(w, "brackenford").ai["head"] = haters[0].id
	_set_bent(w, "brackenford", {"anti_magic": 0.45})
	_set_bent(w, "eastmere", {"magic": 0.45})
	_food(w, "brackenford", 3000)   # (not pressed for food: only not fitting in moves them)
	Bent.day(w, defs)
	_set_bent(w, "eastmere", {"magic": 0.45})
	_set_bent(w, "brackenford", {"anti_magic": 0.45})
	Bent._rev += 1
	Exodus.day(w, defs)
	for e in casters:
		if int(e.ai.get(Exodus.KEY, 0)) <= 0:
			return "a caster at odds with the village wants to leave: fit %.2f" % Bent.fit_home(e)
	for e in haters.slice(1):
		if int(e.ai.get(Exodus.KEY, 0)) > 0:
			return "those who fit feel no wish to leave an unpressed village (%s: fit %.2f)" % [e.name, Bent.fit_home(e)]
	# past deciding: they go, and to the village that thinks as they do
	if Bent.free_beds(w, defs, Places.area(w, "eastmere")) < 2:
		return "(the check needs two beds free at Eastmere: %d)" % Bent.free_beds(w, defs, Places.area(w, "eastmere"))
	for e in casters:
		e.ai[Exodus.KEY] = 2000
	var went := false
	for d in 30:
		w.time += Clock.DAY
		_set_bent(w, "eastmere", {"magic": 0.45})
		_set_bent(w, "brackenford", {"anti_magic": 0.45})
		Exodus.day(w, defs)
		if not _events(w, "exodus").is_empty():
			went = true
			break
	if not went:
		return "the misfits should have left within 30 days of spring"
	var ev: Dictionary = _events(w, "exodus")[-1]
	var to := String(ev.data.get("to", ""))
	if String(ev.data.get("why", "")) != "view" or to == "brackenford" or to == "city" or not bool(ev.data.get("joined", false)):
		return "they left for not sharing its ways, for a village that thinks as they do: %s" % [ev.data]
	var gain := Bent.fit_to(w, defs, casters[0], to) - Bent.fit_to(w, defs, casters[0], "brackenford")
	if gain < float(defs.config.themes.exodus.join_by):
		return "where they went fits them better by join_by: %.2f" % gain
	for e in casters:
		if Places.home_id(w, e) != to:
			return "%s should live at %s now" % [e.name, to]
	var line := EventText.sentence(ev, w, defs)
	if not "think as they do" in line or not "share its ways" in line:
		return "the words: %s" % line
	print("  " + line)
	return _problems(w)


func children_lean_to_their_village() -> String:
	var w := _world()
	_set_bent(w, "brackenford", {"farming": 0.45})
	var kid = _folk(w, "brackenford", 1, ["bold", "curious"], "", "Child")[0]
	var twin = _folk(w, "eastmere", 1, ["bold", "curious"], "", "Twin")[0]
	_even(w, "eastmere")
	Social.form(w, "parent", _who(w, "Orrin").id, kid.id)
	Leanings.day(w, defs, [kid], {})
	var base: Dictionary = Leanings.of(defs, twin, false)
	var got: int = int(kid.ai.lean.farming)
	var plain := roundi(float(Leanings._raw(defs, kid, "farming")) * 100.0)
	if got <= plain:
		return "a child grown up among farmers leans more to farming: %d vs %d" % [got, plain]
	if String(kid.ai.get("raised_in", "")) != "brackenford":
		return "where they grew up is remembered"
	var Bm := Bent.skill_mult(w, defs, kid, "farming")
	if Bm <= 1.0:
		return "and a farming village wants farming learned: x%.2f" % Bm
	print("  farming leaning %d (as anyone: %d); the village wants it x%.2f" % [got, plain, Bm])
	return ""


func trade_follows_the_bent() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	_even(w, "brackenford")
	var v0 := Trade.value(w, defs, orrin, "barley")
	var s0 := Trade.value(w, defs, orrin, "stone")
	_set_bent(w, "brackenford", {"farming": 0.45})
	var v1 := Trade.value(w, defs, orrin, "barley")
	var s1 := Trade.value(w, defs, orrin, "stone")
	if v1 >= v0 or absf(s1 - s0) > 0.0001:
		return "farmers value their grain less (%.2f -> %.2f), and stone as ever (%.2f -> %.2f)" % [v0, v1, s0, s1]
	_even(w, "brackenford")
	var d0 := Trade.deal_mult(w, defs, orrin)
	_set_bent(w, "brackenford", {"mercantile": 0.45})
	var d1 := Trade.deal_mult(w, defs, orrin)
	if d1 >= d0:
		return "a trading village deals keener: %.3f vs %.3f" % [d1, d0]
	_even(w, "brackenford")
	var area := Places.area(w, "brackenford")
	var at := Priorities.site_for(w, defs, area, "market_stall")
	if at.x < 0:
		return "(no room for a stall at Brackenford)"
	w.add_structure(defs, "market_stall", at)
	var d2 := Trade.deal_mult(w, defs, orrin)
	if absf(d2 - 0.9) > 0.001:
		return "a market stall at home takes a tenth off: %.3f" % d2
	print("  barley to Orrin %.2f -> %.2f among farmers; the deal x%.3f trading, x%.3f with a stall" % [v0, v1, d1, d2])
	return ""


func a_quarry_works_at_home() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var qd := defs.get_def("processes", "quarry_stone")
	if Buildings.works_mult(w, defs, orrin, qd) != 1.0:
		return "no quarry, no help"
	var at := Priorities.site_for(w, defs, Places.area(w, "brackenford"), "quarry")
	if at.x < 0:
		return "(no room for a quarry)"
	w.add_structure(defs, "quarry", at)
	if absf(Buildings.works_mult(w, defs, orrin, qd) - 1.5) > 0.001:
		return "a quarry at home: stone x1.5: %.2f" % Buildings.works_mult(w, defs, orrin, qd)
	if Buildings.works_mult(w, defs, orrin, defs.get_def("processes", "mine_ore")) != 1.5:
		return "and ore"
	if Buildings.works_mult(w, defs, orrin, defs.get_def("processes", "dig_roots")) != 1.0:
		return "but not roots"
	if Buildings.works_mult(w, defs, w.pc_entity(), qd) != 1.0:
		return "only for those of its home"
	return ""


## A forest tile within `within` of a place's area, nearest its middle.
func _forest_near(w: World, pid: String, within := 20) -> Vector2i:
	var area := Places.area(w, pid)
	var mid := area.get_center()
	var best := Vector2i(-1, -1)
	var bd := INF
	for y in range(area.position.y - within, area.end.y + within):
		for x in range(area.position.x - within, area.end.x + within):
			var p := Vector2i(x, y)
			if x < 0 or y < 0 or x >= w.map.width or y >= w.map.height or not w.map.has_tag(p, "forest"):
				continue
			var d: float = (Vector2(p) - Vector2(mid)).length()
			if d < bd:
				bd = d
				best = p
	return best


func a_village_of_stone_clears_the_woods() -> String:
	if not defs.has("processes", "grub_stumps"):
		return "(grubbing out stumps is 0.53's: not in this build's data)"
	var w := _world()
	var orrin = _who(w, "Orrin")
	var tile := _forest_near(w, "brackenford")
	if tile.x < 0:
		return "(no forest near Brackenford)"
	if not w.depleted.has("fell_timber"):
		w.depleted["fell_timber"] = {}
	w.depleted["fell_timber"][tile] = w.time + 90 * Clock.DAY   # a tree felled there
	for th in ["hunting", "hearth"]:
		_set_bent(w, "brackenford", {th: 0.45})
		if Bent.clears(w, defs, "brackenford") > 0.0 or not Bent.clear_job(w, defs, orrin).is_empty() or not Bent.clear_option(w, defs, orrin).is_empty():
			return "a village of %s never clears the woods" % th
	_even(w, "brackenford")
	if not Bent.clear_option(w, defs, orrin).is_empty():
		return "an even village leaves the woods be"
	_set_bent(w, "brackenford", {"mining": 0.45})
	var job := Bent.clear_job(w, defs, orrin)
	if String(job.get("pid", "")) != "grub_stumps" or Vector2i(job.get("spot", Vector2i(-1, -1))) != tile:
		return "a village of stone and iron grubs out the felled tree's stumps: %s" % [job]
	var opt := Bent.clear_option(w, defs, orrin)
	if opt.is_empty() or float(opt.score) <= 0.2:
		return "and it is a chore they'd do: %s" % [opt]
	var wood0 := Inventory.count(Places.stock(w, defs, Places.area(w, "brackenford")), "firewood")
	var used := Bent.clear_day(w, defs, orrin, 8.0)
	if used <= 0.0 or w.map.terrain_at(tile) != "grass":
		return "a day's spare hours grub it out: %.1f h, the tile %s" % [used, w.map.terrain_at(tile)]
	if Inventory.count(Places.stock(w, defs, Places.area(w, "brackenford")), "firewood") <= wood0:
		return "the roots burn: firewood home"
	if Bent.stripped(w, defs, "brackenford") < 1:
		return "the cleared ground counts against the woods about it"
	if not "grubbed out" in Bent.why_words(w, defs, "brackenford"):
		return "the village's words say so: %s" % Bent.why_words(w, defs, "brackenford")
	print("  %.0f h: the felled tree's stumps grubbed out at %s; %s" % [used, tile, Bent.why_words(w, defs, "brackenford")])
	return _problems(w)


func the_woods_think_ill_of_the_stripped() -> String:
	var w := _world()
	_set_bent(w, "brackenford", {"mining": 0.45})
	_set_bent(w, "eastmere", {"hunting": 0.45})
	var miner = _folk(w, "brackenford", 1, ["steady", "ambitious"], "", "Miner")[0]
	var hunter = _folk(w, "eastmere", 1, ["bold", "curious"], "", "Hunter")[0]
	_view(miner, {"mining": 0.4})
	_view(hunter, {"hunting": 0.4, "mining": 0.1})
	var home := {}
	for b in w.bonds:
		var o = w.entities.get(b.b)
		if o != null and o.kind == "place" and not home.has(b.a):
			home[b.a] = b.b
	var before := Bent.rest_of(w, defs, hunter.id, miner.id, home, {})
	var hs = w.entities[w.homestead]
	var list: Array = hs.ai.get("worked", [])
	var mid := Places.area(w, "brackenford").get_center()
	for i in 30:
		list.append("%d,%d,grass" % [mid.x - 10 + i % 6, mid.y + 8 + i / 6])
	hs.ai["worked"] = list
	var after := Bent.rest_of(w, defs, hunter.id, miner.id, home, {})
	if not defs.has("processes", "grub_stumps"):
		return "" if after == before else "no clearing in the data: nothing changes"
	if after > before - 5.0:
		return "someone of the woods comes to think less of a village that stripped its woods: %.1f -> %.1f" % [before, after]
	var back := Bent.rest_of(w, defs, miner.id, hunter.id, home, {})
	print("  the hunter's regard rests at %.1f of the miner's village, %.1f once 30 stretches are cleared (the miner's of the hunter %.1f)" % [before, after, back])
	return ""


## `n` stretches of the woods about a place grubbed out (the world's worked ground, as Work.work_out keeps it).
func _strip(w: World, pid: String, n: int) -> void:
	var hs = w.entities[w.homestead]
	var list: Array = hs.ai.get("worked", [])
	var mid := Places.area(w, pid).get_center()
	for i in n:
		list.append("%d,%d,grass" % [mid.x - 6 + i % 12, mid.y + 6 + i / 12])
	hs.ai["worked"] = list


func the_land_about_home_counts() -> String:
	var w := _world()
	var hunter = _folk(w, "brackenford", 1, ["bold", "curious"], "hunt", "Woodsman")[0]
	var miner = _folk(w, "brackenford", 1, ["ambitious", "steady"], "forge", "Mason")[0]
	var woods := {"woods": 0.9, "open": 0.3, "water": 0.2, "stone": 0.0, "cleared": 0.0}
	var dwarf := {"woods": 0.05, "open": 0.3, "water": 0.2, "stone": 1.0, "cleared": 1.0}
	var hv := Bent.view_arr(w, defs, hunter)
	var mv := Bent.view_arr(w, defs, miner)
	var hw := float(Bent.env_fit_parts(defs, hv, woods).fit)
	var hd := float(Bent.env_fit_parts(defs, hv, dwarf).fit)
	var mw := float(Bent.env_fit_parts(defs, mv, woods).fit)
	var md := float(Bent.env_fit_parts(defs, mv, dwarf).fit)
	if not (hw > 0.2 and hd < -0.2 and md > 0.2 and mw < 0.0):
		return "the woods suit a hunter (%.2f, stripped %.2f), stone and cleared ground a mason (%.2f, in deep woods %.2f)" % [hw, hd, md, mw]
	# continuous: a little stripped is a little worse
	var half := woods.duplicate()
	half.woods = 0.45
	half.cleared = 0.5
	var hh := float(Bent.env_fit_parts(defs, hv, half).fit)
	if not (hh < hw and hh > hd):
		return "half stripped lies between: %.2f %.2f %.2f" % [hw, hh, hd]
	# read off the world: grub out the woods about Brackenford, and it reads cleared
	var e0 := Bent.env_of(w, defs, "brackenford")
	_strip(w, "brackenford", 30)
	var e1 := Bent.env_of(w, defs, "brackenford")
	if float(e1.cleared) <= float(e0.cleared) or float(e1.cleared) < 0.99:
		return "thirty stretches grubbed out read as cleared: %.2f -> %.2f" % [float(e0.cleared), float(e1.cleared)]
	# belonging: the land's term, below the shared view's
	_set_bent(w, "brackenford", {})
	Bent.day(w, defs)
	var c: Dictionary = defs.get_def("needs", "belonging").change
	var lf := Bent.land_fit(hunter)
	if lf >= 0.0:
		return "the woodsman in a stripped Brackenford: the land doesn't suit him (%.2f)" % lf
	var t0 := Needs.belonging_target(w, defs, hunter, c)
	hunter.ai.erase(Bent.LAND_FIT)
	var t1 := Needs.belonging_target(w, defs, hunter, c)
	if absf((t1 - t0) - (-float(c.per_shared_land) * lf)) > 0.6 or float(c.per_shared_land) >= float(c.per_shared_view):
		return "belonging takes per_shared_land x the land's fit, smaller than the view's: %.1f vs %.1f" % [t0, t1]
	Bent.day(w, defs)
	var words := Bent.land_words(w, defs, hunter)
	if not ("woods" in words):
		return "the Belonging sheet says why: %s" % words
	# and it presses on the wish to leave
	var m0 := Bent.misfit(w, defs, hunter)
	hunter.ai[Bent.LAND_FIT] = 0
	if Bent.misfit(w, defs, hunter) >= m0 and m0 > 0.0:
		return "the land not suiting them adds to the wish to leave"
	print("  a woodsman: woods %+.2f, stripped %+.2f; a mason: woods %+.2f, stone %+.2f; \"%s\"" % [hw, hd, mw, md, words])
	return ""


func grumbles_and_contentments() -> String:
	var w := _world()
	_strip(w, "brackenford", 30)
	var woods := _folk(w, "brackenford", 3, ["bold", "curious"], "hunt", "Woodsman")
	var masons := _folk(w, "brackenford", 2, ["ambitious", "steady"], "forge", "Mason")
	Bent.day(w, defs)
	for e in woods:
		var s: Dictionary = e.ai.get(Bent.SAY, {})
		if not String(s.get("g", "")).begins_with("l:") and not String(s.get("g", "")).begins_with("v:"):
			return "%s should grumble (the woods grubbed out about them): %s, land fit %.2f" % [e.name, s, Bent.land_fit(e)]
	var lines: Array = Bent.said_lines(w, defs, "brackenford")
	var text := " | ".join(PackedStringArray(lines.map(func(r): return String(r[1]))))
	var grouped := false
	for r in lines:
		if String(r[0]) == "g" and String(r[1]).begins_with("3 "):
			grouped = true
	if not grouped:
		return "three saying the same are counted together: %s" % text
	var content := 0
	for e in masons:
		if e.ai.get(Bent.SAY, {}).has("c"):
			content += 1
	if content == 0:
		return "masons among cleared ground are content with something: %s" % text
	var talk: Array = Bent.said_by(w, defs, woods[0])
	if talk.is_empty() or String(talk[0][1]) == "":
		return "the Talk sheet has their words"
	# below the threshold, nothing is said
	var quiet = _folk(w, "eastmere", 1, ["steady", "lazy"], "", "Quiet")[0]
	_set_bent(w, "eastmere", {})
	var parts := Bent.belonging_parts(defs, Bent.view_arr(w, defs, quiet), Bent._arr(defs, Bent.shares(w, "eastmere")), {})
	var small := Bent.sayings_from(defs, parts.filter(func(r): return absf(float(r[1])) < float(defs.config.themes.sayings.from)))
	if not small.is_empty():
		return "a shortfall under the threshold isn't said: %s" % [small]
	print("  " + text)
	return ""


func the_village_leans_to_what_it_says() -> String:
	var w := _world()
	_strip(w, "brackenford", 12)
	_folk(w, "brackenford", 5, ["bold", "curious"], "hunt", "Woodsman")
	Bent.day(w, defs)
	_set_bent(w, "brackenford", {"mining": 1.8 / Bent.ids(defs).size()})   # (1.2: a strength of 0.8 however many ways there are; was a share of 0.2 of nine)
	var push := Bent.push_of(w, "brackenford")
	if float(push.get("hunting", 0.0)) <= 0.0 and float(push.get("mining", 0.0)) >= 0.0:
		return "the woodsmen's grumbles push its work toward the woods, away from clearing: %s" % [push]
	var with := Bent.clears(w, defs, "brackenford")
	var said = _pe(w, "brackenford").ai[Bent.SAID]
	_pe(w, "brackenford").ai.erase(Bent.SAID)
	Bent._rev += 1
	var without := Bent.clears(w, defs, "brackenford")
	if with >= without:
		return "a village whose folk miss the trees grubs out less: %.2f vs %.2f" % [with, without]
	_pe(w, "brackenford").ai[Bent.SAID] = said
	Bent._rev += 1
	var t := Bent.target(w, defs, "brackenford", Bent._people(w, "brackenford"))
	_pe(w, "brackenford").ai.erase(Bent.SAID)
	Bent._rev += 1
	var t0 := Bent.target(w, defs, "brackenford", Bent._people(w, "brackenford"))
	if float(t.mix.hunting) <= float(t0.mix.hunting):
		return "and its ways drift toward what its people say: %.3f vs %.3f" % [float(t.mix.hunting), float(t0.mix.hunting)]
	print("  push %s; clearing %.2f (without the grumbles %.2f)" % [push, with, without])
	return ""


func an_unanswered_grumble_presses() -> String:
	var w := _world()
	var e = _folk(w, "brackenford", 1, ["bold", "curious"], "hunt", "Woodsman")[0]
	_set_bent(w, "brackenford", {})
	Bent.day(w, defs)
	e.ai[Bent.FIT] = -20
	e.ai[Bent.LAND_FIT] = 0
	var today := Clock.day(w.time)
	e.ai[Bent.SAY] = {"g": "l:woods:more", "gn": 12, "gs": today}
	var fresh := Bent.misfit(w, defs, e)
	e.ai[Bent.SAY] = {"g": "l:woods:more", "gn": 12, "gs": today - 30}
	var old := Bent.misfit(w, defs, e)
	if old <= fresh:
		return "a grumble a month unanswered presses harder: %.3f vs %.3f" % [old, fresh]
	e.ai[Bent.SAY] = {"g": "l:woods:more", "gn": 12, "gs": today - 30, "c": "v:hunting:more", "cn": 20, "cs": today}
	var held := Bent.misfit(w, defs, e)
	if held >= old:
		return "a contentment holds them: %.3f vs %.3f" % [held, old]
	print("  the wish to leave a day: %.3f fresh, %.3f after a month, %.3f content with the hunt" % [fresh, old, held])
	return ""


func places_that_answer_draw_them() -> String:
	var w := _world()
	Bent.day(w, defs)
	var e = _folk(w, "brackenford", 1, ["bold", "curious"], "hunt", "Woodsman")[0]
	_pe(w, "brackenford").ai[Bent.ENV] = {"woods": 5, "open": 30, "water": 20, "stone": 50, "cleared": 80}
	_pe(w, "eastmere").ai[Bent.ENV] = {"woods": 90, "open": 30, "water": 20, "stone": 0, "cleared": 0}
	_pe(w, "hermitage").ai[Bent.ENV] = {"woods": 5, "open": 30, "water": 20, "stone": 50, "cleared": 80}
	e.ai[Bent.SAY] = {"g": "l:woods:more", "gn": 12, "gs": Clock.day(w.time)}
	if Bent.answers(w, defs, e, "eastmere") <= 0.5 or Bent.answers(w, defs, e, "hermitage") > 0.0:
		return "a place with the woods answers one who misses the trees: %.2f / %.2f" % [Bent.answers(w, defs, e, "eastmere"), Bent.answers(w, defs, e, "hermitage")]
	# Moving: a village whose folk love what they like draws them
	_set_bent(w, "eastmere", {})
	var p0 := Bent.appeal(w, defs, e, "eastmere")
	var folk := _folk(w, "eastmere", 3, ["bold", "curious"], "hunt", "Eastwood")
	for o in folk:
		o.ai[Bent.SAY] = {"c": "l:woods:love_more", "cn": 10, "cs": Clock.day(w.time)}
	var said: Dictionary = _pe(w, "eastmere").ai.get(Bent.SAID, {"g": {}, "c": {}, "push": {}})
	said["c"] = {"l:woods:love_more": 3}
	_pe(w, "eastmere").ai[Bent.SAID] = said
	var p1 := Bent.appeal(w, defs, e, "eastmere")
	if p1 <= p0:
		return "folk who love the woods draw a woodsman: %.2f vs %.2f" % [p1, p0]
	print("  answers: Eastmere %.2f, the hermitage %.2f; appeal %.2f -> %.2f" % [Bent.answers(w, defs, e, "eastmere"), Bent.answers(w, defs, e, "hermitage"), p0, p1])
	return ""


func the_player_eases_a_grumble() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	Bent.day(w, defs)
	var hale = _who(w, "Hale")
	pc.pos = Places.area(w, home).get_center()
	var r0 := Social.opinion(w, hale.id, pc.id)
	hale.ai[Bent.SAY] = {"g": "l:woods:less", "gn": 30, "gs": Clock.day(w.time) - 5}
	w.time += Clock.DAY
	w.record("made", [pc.id], {"process": "grub_stumps", "made": {"firewood": 3}})
	Bent.day(w, defs)
	if _events(w, "grumble_eased").is_empty() or Social.opinion(w, hale.id, pc.id) <= r0:
		return "grubbing out the trees he thought too many eases Hale's grumble, and he thinks better of you: %.1f -> %.1f" % [r0, Social.opinion(w, hale.id, pc.id)]
	var r1 := Social.opinion(w, hale.id, pc.id)
	hale.ai[Bent.SAY] = {"g": "l:woods:less", "gn": 30, "gs": Clock.day(w.time) - 5}
	w.time += Clock.DAY
	w.record("made", [pc.id], {"process": "dig_roots", "made": {"roots": 3}})
	Bent.day(w, defs)
	if absf(Social.opinion(w, hale.id, pc.id) - r1) > 1.5 and _events(w, "grumble_eased").size() > 1:
		return "digging roots answers nothing"
	print("  Hale's regard %.1f -> %.1f" % [r0, r1])
	return ""


func news_carries_what_folk_say() -> String:
	var w := _world()
	_strip(w, "brackenford", 30)
	_folk(w, "brackenford", 3, ["bold", "curious"], "hunt", "Woodsman")
	Bent.day(w, defs)
	var ms := Bent.main_sayings(w, "brackenford")
	if not ms.has("g"):
		return "Brackenford's folk grumble about something: %s" % [ms]
	Lazy.l("res://sim/systems/news.gd").day(w, defs)
	var orrin = _who(w, "Orrin")
	var piece := {}
	for it in orrin.ai.get("news", []):
		if String(it.k) == "ways" and String(it.p) == "brackenford":
			piece = it
	if String(piece.get("g", "")) != String(ms.g):
		return "the ways news carries its main grumble: %s" % [piece]
	var line: String = load("res://view/news_text.gd").words(w, defs, piece, w.pc_entity())
	if not "folk" in line:
		return "and the words say it: %s" % line
	print("  " + line)
	return ""


func magic_land_and_ward() -> String:
	var w := _world()
	_set_bent(w, "brackenford", {"anti_magic": 0.45})
	var bree = _who(w, "Bree")
	_make_caster(w, bree)
	var pe = _pe(w, "brackenford")
	pe.ai.erase("strain")
	Strain.on_cast(w, defs, bree, "hearthglow")
	if int(pe.ai.get("strain", 0)) != 0:
		return "land against magic takes none of its strain: %s" % pe.ai.get("strain", 0)
	_even(w, "brackenford")
	Strain.on_cast(w, defs, bree, "hearthglow")
	if int(pe.ai.get("strain", 0)) <= 0:
		return "an even village's land takes it as ever"
	_set_bent(w, "brackenford", {"anti_magic": 0.45})
	if absf(Bent.ward(w, defs, _who(w, "Orrin")) - minf(0.9, 0.5 * Bent.strength(w, defs, "brackenford", "anti_magic"))) > 0.001:
		return "spells at its people go awry ward x strength of the time"
	return ""


func it_saves_and_loads() -> String:
	var w := _world()
	_folk(w, "brackenford", 4, ["bold", "ambitious"], "warrior")
	_skip(w)
	for d in 3:
		Chronicle.day(w, defs)
	w.skipping = false
	if w.pc_entity().tier != 1:
		Lazy.l("res://sim/systems/tiers.gd").promote(w, defs, w.pc_entity())
	var back: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "check"))), defs)
	if back.world == null:
		return "reload: %s" % back.error
	var w2: World = back.world
	w2._defs = defs
	for p in w.map.places:
		var pid := String(p.id)
		if str(_pe(w, pid).ai.get(Bent.KEY)) != str(_pe(w2, pid).ai.get(Bent.KEY)):
			return "%s's bent should come back as it was" % pid
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and str(e.ai.get(Bent.VIEW)) != str(w2.entities[id].ai.get(Bent.VIEW)) or str(e.ai.get(Bent.FIT)) != str(w2.entities[id].ai.get(Bent.FIT)):
			return "%s's view and fit should come back" % e.name
	w.time += Clock.DAY
	w2.time += Clock.DAY
	Bent.day(w, defs)
	Bent.day(w2, defs)
	for p in w.map.places:
		if str(_pe(w, String(p.id)).ai.get(Bent.KEY)) != str(_pe(w2, String(p.id)).ai.get(Bent.KEY)):
			return "the next day's bent should be the same either way at %s" % p.id
	return _problems(w2)


func old_worlds_load() -> String:
	if fixtures == "":
		return "run with -- --fixtures /abs/fixtures/saves"
	var names := DirAccess.get_files_at(fixtures)
	var n := 0
	for f in names:
		if not f.ends_with(".json"):
			continue
		var r := Store.read_world_file(fixtures.path_join(f), defs)
		if r.world == null:
			return "%s: %s" % [f, r.error]
		var w: World = r.world
		w._defs = defs
		for p in w.map.places:
			if _pe(w, String(p.id)).ai.has(Bent.KEY):
				return "%s: an old world has no bents yet" % f
		Bent.day(w, defs)
		for p in w.map.places:
			if not Bent._people(w, String(p.id)).is_empty() and Bent.shares(w, String(p.id)).is_empty():
				return "%s: %s should have a bent after its first day" % [f, p.id]
		var pr := Invariants.check(w, defs)
		if not pr.is_empty():
			return "%s: %s" % [f, pr]
		n += 1
	print("  %d old worlds given their bents" % n)
	return ""


## 0.54.2 (playtest: "at eastmere they're casters and hunters. eastmere's folk says there's too
## much casting. eastmere's folk welcome the old ways. seems contradictory"): a grumble and a
## contentment over the same thing are said as a village split over it; magic's sayings name it.
func a_split_village_is_said_split() -> String:
	var w := _world()
	var NewsText = load("res://view/news_text.gd")
	var piece := {"k": "ways", "p": "eastmere", "t": w.time, "s": "magic,hunting", "n": 0, "g": "v:magic:less", "c": "v:magic:more"}
	var line: String = NewsText.words(w, defs, piece, w.pc_entity())
	if not "split" in line or not "too much casting" in line or not "welcome casting" in line:
		return "a split village: %s" % line
	if "old ways" in line:
		return "magic's sayings name magic, not the old ways: %s" % line
	piece["c"] = "v:hunting:more"
	line = NewsText.words(w, defs, piece, w.pc_entity())
	if "split" in line or not "Some of" in line:
		return "different things are said as some of its folk: %s" % line
	return ""
