extends SceneTree
## 0.58: tending the land is a spell (playtest: "tend the land should only be doable by people who
## know magic... and is actually casting a spell... give it a cost. maybe make it cost a little bit
## of everything to use, but anyone who knows magic automatically knows that spell and it has no
## cost to learn"), and smoother nights. tests/test_rite058.py runs it.
##   godot --headless --path game --script res://tools/check_rite058.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Places := preload("res://sim/systems/places.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const News := preload("res://sim/systems/news.gd")
const Work := preload("res://sim/systems/work.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Skip := preload("res://sim/systems/skip.gd")
const AI := preload("res://sim/systems/ai.gd")
const Codec := preload("res://sim/save/codec.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Night := preload("res://sim/systems/night.gd")

const NEEDS := ["food", "water", "warmth", "rest", "belonging"]

var defs: Defs
var c: Dictionary


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	c = defs.config.balance
	var failed := 0
	var args := OS.get_cmdline_user_args()
	var names := [
			# the spell
			"tend_is_a_spell_known_to_everyone_who_knows_magic", "nothing_teaches_or_works_it_out",
			"the_cast_takes_time_and_its_price_comes_at_the_end", "walking_away_loses_it_and_costs_nothing",
			"it_strains_nothing_and_never_goes_awry", "once_a_day_a_place_even_mid_cast",
			# who tends
			"villagers_without_magic_dont_tend", "a_mage_tends_in_the_bubble", "away_and_in_the_day_step_only_mages_tend",
			# the world
			"a_reload_mid_cast_carries_on", "a_save_with_the_old_rite_still_loads",
			# 0.58: smoother nights
			"the_rest_of_the_night_is_spread", "a_reload_mid_night_carries_on"]
	for name in names:
		if args.size() > 0 and args[0] == "--only" and not name in args:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

func _world(hour := 10, day := 3) -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.passer = {"place": "brackenford", "settled": true}
	w.time = day * Clock.DAY + hour * Clock.HOUR
	return w


func _strain_to(w, place: String, strain: float) -> void:
	var pe = w.entities[int(w.place_ids[place])]
	pe.ai["strain"] = int(round(strain * 1000.0))
	if pe.ai.strain == 0:
		pe.ai.erase("strain")


func _at(sev: float) -> float:
	return float(c.felt_from) + sev * (float(c.full_at) - float(c.felt_from))


func _person(w, name: String):
	for e in w.living_people():
		if e.name == name:
			return e
	return null


func _fill(e) -> void:
	for n in e.needs:
		e.needs[n] = 100.0


func _events(w, kind: String, from := 0) -> Array:
	return w.events.slice(from).filter(func(ev): return String(ev.kind) == kind)


func _mage(w):
	var pc = w.pc_entity()
	pc.skills["magic"] = 1.0
	_fill(pc)
	return pc


func _want_took(e, stones := false) -> float:
	return float(c.rite_restores) * (float(c.shrine_rite_mult) if stones else 1.0) * (1.0 + float(c.rite_per_level) * Work.effective_level(defs, float(e.skills.get("magic", 0.0))))


func _saved(w) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "x")
	d.erase("saved_at_utc")
	return JSON.stringify(JSON.parse_string(Codec.to_json(d)), "", true)   # (keys sorted: a reload rebuilds some tables in another order)


## "" if two saved forms are the same, floats to 1e-6 (a reload quantizes them to 9 places, rule 7,
## so a world reloaded drifts from one never reloaded in the last place), else where they differ.
func _same(a, b, path: String) -> String:
	if (a is float or a is int) and (b is float or b is int):
		return "" if absf(float(a) - float(b)) <= 1e-6 * maxf(1.0, absf(float(a))) else "%s: %s vs %s" % [path, a, b]
	if typeof(a) != typeof(b):
		return "%s: %s vs %s" % [path, a, b]
	if a is Dictionary:
		if a.size() != b.size():
			return "%s: %d keys vs %d" % [path, a.size(), b.size()]
		for k in a:
			if not b.has(k):
				return "%s/%s missing" % [path, k]
			var w := _same(a[k], b[k], "%s/%s" % [path, k])
			if w != "":
				return w
		return ""
	if a is Array:
		if a.size() != b.size():
			return "%s: %d items vs %d" % [path, a.size(), b.size()]
		for i in a.size():
			var w := _same(a[i], b[i], "%s/%d" % [path, i])
			if w != "":
				return w
		return ""
	return "" if a == b else "%s: %s vs %s" % [path, a, b]


func _dump(a, b, tag: String) -> void:
	var dir := OS.get_environment("RITE058_DUMP")
	if dir == "":
		return
	for pair in [[a, "a"], [b, "b"]]:
		var f := FileAccess.open(dir.path_join("%s_%s.json" % [tag, pair[1]]), FileAccess.WRITE)
		f.store_string(_saved(pair[0]))
		f.close()


func _reload(w):
	var r: Dictionary = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "x"))), defs)
	if r.world != null:
		r.world._defs = defs
		r.world.checks = true
	return r.world


# --- the spell ---------------------------------------------------------------------------------

func tend_is_a_spell_known_to_everyone_who_knows_magic() -> String:
	if not defs.has("spells", Strain.TEND):
		return "no %s spell" % Strain.TEND
	var d: Dictionary = defs.get_def("spells", Strain.TEND)
	if not d.get("innate", false) or d.kind != "utility" or d.get("experiment", false):
		return "Tend the land should be an innate utility spell, never worked out: %s" % d
	if not Magic.learn_parts(defs, Strain.TEND).is_empty() or d.learn_cost.has("attribute"):
		return "it has a learn cost: %s" % d.learn_cost
	var parts := Magic.costs(defs, Strain.TEND)
	var got := {}
	for p in parts:
		got[String(p.need)] = float(p.drain)
	for n in NEEDS:
		if not got.has(n) or got[n] <= 0.0 or got[n] > 10.0:
			return "a little of everything: %s" % [got]
	if defs.has("processes", "keep_rite"):
		return "the old process keep_rite is still in the data"
	var w := _world()
	var hale = _person(w, "Hale")
	hale.skills.erase("magic")
	var had: Array = hale.spells.duplicate()
	if Magic.knows_spell(defs, hale, Strain.TEND) or Strain.TEND in Magic.known_utility(defs, hale):
		return "Hale knows it without magic"
	if not Magic.can_cast(w, defs, hale, Strain.TEND, hale).begins_with("Only someone who knows magic"):
		return "without magic it's refused as: %s" % Magic.can_cast(w, defs, hale, Strain.TEND, hale)
	# taught magic (the skill), however it came: the spell is theirs, and nothing went on e.spells
	hale.skills["magic"] = 0.5
	if not Magic.knows_spell(defs, hale, Strain.TEND) or not Strain.TEND in Magic.known_utility(defs, hale):
		return "Hale knows magic but not Tend the land: %s" % [Magic.known_utility(defs, hale)]
	if hale.spells != had:
		return "knowing it put something on e.spells: %s" % [hale.spells]
	# learning a spell gives the skill, and with it the tending
	var bree = _person(w, "Bree")
	bree.skills.erase("magic")
	Magic.learn(w, defs, bree, "glimmer")
	if not Strain.TEND in Magic.known_utility(defs, bree):
		return "a spell learned (and the skill with it) doesn't bring Tend the land: %s" % [Magic.known_utility(defs, bree)]
	if Magic.learn_words(defs, Strain.TEND) != "nothing lasting":
		return "its learn words: %s" % Magic.learn_words(defs, Strain.TEND)
	return ""


func nothing_teaches_or_works_it_out() -> String:
	var w := _world()
	var maud = _person(w, "Maud")
	var hale = _person(w, "Hale")
	hale.skills["magic"] = 1.0
	hale.spells.clear()
	if Strain.TEND in Magic.teachable(defs, maud, hale) or Strain.TEND in Magic.way_on(defs, hale):
		return "it is offered to teach: %s / %s" % [Magic.teachable(defs, maud, hale), Magic.way_on(defs, hale)]
	if Strain.TEND in Magic.experimentable(defs, hale) or Strain.TEND in Magic.experiment_open(defs, hale):
		return "an experiment could reach for it"
	# the one button: every pick over many draws is something else
	for i in 200:
		var sp := Magic.experiment_pick(w, defs, hale)
		if sp == Strain.TEND:
			return "an open experiment reached for Tend the land"
	if Magic.experiment_refusal(w, defs, hale, Strain.TEND) == "":
		return "it could be worked out alone by name"
	return ""


func the_cast_takes_time_and_its_price_comes_at_the_end() -> String:
	var w := _world()
	var pc = _mage(w)
	_strain_to(w, "homestead", 20.0)
	var before := {}
	for n in NEEDS:
		before[n] = float(pc.needs[n])
	var why: String = Commands.apply(w, defs, {"type": "cast", "spell": Strain.TEND})
	if why != "":
		return "the cast was refused: %s" % why
	if not Magic.channeling(pc, Strain.TEND):
		return "no channel under way: %s" % [pc.action]
	if int(pc.action.until) % Clock.MINUTE != 0:
		return "the channel doesn't end on a whole minute: %d" % int(pc.action.until)
	var want_len: int = int(defs.get_def("spells", Strain.TEND).effect.minutes) * 60
	if int(pc.action.until) - w.time < want_len or int(pc.action.until) - w.time >= want_len + 60:
		return "the channel runs %d s, want %d" % [int(pc.action.until) - w.time, want_len]
	if Strain.strain_of(w, "homestead") != 20.0 or not _events(w, "cast").is_empty():
		return "something was paid or eased at the start"
	var until: int = int(pc.action.until)
	var ran := 0
	while w.time < until - Sim.TICK:
		Sim.step(w, defs)
		ran += 1
		if not Magic.channeling(pc):
			return "the channel ended early at %d (until %d)" % [w.time, until]
		if Magic.channel_progress(w, pc) < 0.0 or Magic.channel_progress(w, pc) > 1.0:
			return "progress %.2f" % Magic.channel_progress(w, pc)
	Sim.run(w, defs, Sim.TICK * 2)
	if Magic.channeling(pc):
		return "still channeling after its end"
	var took := 20.0 - Strain.strain_of(w, "homestead")
	if absf(took - _want_took(pc)) > 0.01:
		return "it took %.2f, want %.2f" % [took, _want_took(pc)]
	var casts := _events(w, "cast").filter(func(ev): return String(ev.data.spell) == Strain.TEND)
	if casts.size() != 1 or _events(w, "tended_land").size() != 1:
		return "%d casts, %d tended_land" % [casts.size(), _events(w, "tended_land").size()]
	var cost := {}
	for p in Magic.costs(defs, Strain.TEND):
		cost[String(p.need)] = float(p.drain)
	for n in NEEDS:
		var spent := float(before[n]) - float(pc.needs[n])
		if spent < float(cost[n]) - 0.001:
			return "%s fell %.2f, the price is %.0f" % [n, spent, cost[n]]
	if Invariants.check(w, defs).size() > 0:
		return "invariants: %s" % [Invariants.check(w, defs)]
	return ""


func walking_away_loses_it_and_costs_nothing() -> String:
	var w := _world()
	var pc = _mage(w)
	_strain_to(w, "homestead", 20.0)
	Commands.apply(w, defs, {"type": "cast", "spell": Strain.TEND})
	Sim.run(w, defs, 10 * 60)
	var why: String = Commands.apply(w, defs, {"type": "stop"})
	if Magic.channeling(pc):
		return "the stop didn't stop it (%s)" % why
	Sim.run(w, defs, 60 * 60)
	if Strain.strain_of(w, "homestead") != 20.0 or not _events(w, "cast").filter(func(ev): return String(ev.data.spell) == Strain.TEND).is_empty():
		return "a channel given up still paid or eased the land"
	# begun again, then a walk away
	Commands.apply(w, defs, {"type": "cast", "spell": Strain.TEND})
	var dir := Vector2i(1, 0) if w.map.walkable(pc.pos + Vector2i(1, 0)) else Vector2i(-1, 0)
	Commands.apply(w, defs, {"type": "walk_to", "x": pc.pos.x + dir.x * 3, "y": pc.pos.y})
	if Magic.channeling(pc):
		return "walking off didn't end it"
	return ""


func it_strains_nothing_and_never_goes_awry() -> String:
	var w := _world()
	var pc = _mage(w)
	var at_full: float = float(c.full_at) + 6.0
	var awry0 := _events(w, "cast_awry").size()
	var drained0 := _events(w, "drained").size()
	var frees := 0
	var was_free := false
	for i in 40:
		_fill(pc)
		_strain_to(w, "homestead", at_full)
		w.time += Clock.DAY
		var before := {}
		for n in NEEDS:
			before[n] = float(pc.needs[n])
		# 0.82: the price is the caster's own (Magic.costs with them: the modifiers grown in it add a
		# little), and a "Gift of the land" leaves every other rite free (never two running): what sick
		# land must not do is add to it
		var price: Array = Magic.costs(defs, Strain.TEND, pc)
		var free: bool = pc.ai.get(Magic.FREE, {}).has(Strain.TEND)
		frees += 1 if free else 0
		if free and was_free:
			return "two free rites running on day %d: a free one frees the next" % i
		was_free = free
		if not Strain.tend_now(w, defs, pc):
			return "not tended on day %d: %s" % [i, Magic.can_cast(w, defs, pc, Strain.TEND, pc)]
		var took := at_full - Strain.strain_of(w, "homestead")
		if absf(took - _want_took(pc)) > 0.01:
			return "at full strain it took %.3f, want %.3f (its own cast strained the land?)" % [took, _want_took(pc)]
		for p in price:
			var spent := float(before[String(p.need)]) - float(pc.needs[String(p.need)])
			var want := 0.0 if free else float(p.drain)
			if absf(spent - want) > 0.001:
				return "on sick land %s cost %.2f, its price to the caster is %.2f (plain %.0f)" % [p.need, spent, want, Magic.costs(defs, Strain.TEND)[0].drain]
	print("  40 rites on sick land: %d free (a modifier's), the rest at the caster's price" % frees)
	if _events(w, "cast_awry").size() != awry0:
		return "tending went awry on strained land"
	if _events(w, "drained").size() != drained0:
		return "the land drew on someone near the one tending it"
	# every other cast still strains
	_strain_to(w, "homestead", 0.0)
	pc.spells.append("glimmer")
	Magic.pay(w, defs, pc, "glimmer", pc.id)
	if Strain.strain_of(w, "homestead") <= 0.0:
		return "Glimmer no longer strains the land"
	return ""


func once_a_day_a_place_even_mid_cast() -> String:
	var w := _world()
	var pc = _mage(w)
	var hale = _person(w, "Hale")
	hale.skills["magic"] = 1.0
	_fill(hale)
	_strain_to(w, "homestead", 20.0)
	Commands.apply(w, defs, {"type": "cast", "spell": Strain.TEND})
	if not Magic.channeling(pc):
		return "no channel"
	# Hale tends it (away, whole) while the player is at it
	hale.pos = null
	if not Strain.tend_now(w, defs, hale):
		return "Hale couldn't tend it"
	var left := Strain.strain_of(w, "homestead")
	var before := float(pc.needs.food)
	Sim.run(w, defs, 50 * 60)
	if Magic.channeling(pc):
		return "still at it"
	if _events(w, "cast_stopped").size() != 1:
		return "the player's channel wasn't stopped: %s" % [_events(w, "cast_stopped")]
	if Strain.strain_of(w, "homestead") < left - 0.0001 or float(pc.needs.food) < before - 3.0:
		return "the stopped cast still eased the land or was paid (strain %.2f -> %.2f, food %.1f -> %.1f)" % [left, Strain.strain_of(w, "homestead"), before, float(pc.needs.food)]
	if Commands.apply(w, defs, {"type": "cast", "spell": Strain.TEND}) == "":
		return "a second tending began the same day"
	return ""


# --- who tends ---------------------------------------------------------------------------------

func villagers_without_magic_dont_tend() -> String:
	var w := _world(10)
	var hale = _person(w, "Hale")
	hale.skills.erase("magic")
	_strain_to(w, "homestead", _at(0.6))
	# Hale has heard the land at home is strained (news), but knows no magic
	News.learn(w, hale, {"k": "strained", "p": "homestead", "s": "sour", "n": 60, "t": w.time})
	if Strain.known_severity(w, defs, hale, "homestead") <= 0.0:
		return "the check's news didn't reach Hale"
	if Strain.rite_wanted(w, defs, hale) > 0.0:
		return "Hale, who knows no magic, wants to tend the land"
	var goal: Dictionary = AI.choose(w, defs, hale)
	if String(goal.name) == "rite":
		return "the AI chose to tend for Hale"
	if Strain.tend_now(w, defs, hale) or Strain.member_day(w, defs, hale, 10.0) > 0.0:
		return "Hale tended away from the player"
	hale.skills["magic"] = 1.0
	_fill(hale)
	if Strain.rite_wanted(w, defs, hale) <= 0.0:
		return "with magic, knowing the land strained, Hale doesn't want to tend it"
	return ""


func a_mage_tends_in_the_bubble() -> String:
	var w := _world(8)
	var pc = w.pc_entity()
	var hale = _person(w, "Hale")
	hale.skills["magic"] = 3.0   # a reader (read_level 2): he sees it himself
	_fill(hale)
	for o in Places.members(w, "homestead"):
		if o != hale and o.id != pc.id:
			o.skills.erase("magic")
	_strain_to(w, "homestead", _at(0.6))
	Tiers.update(w, defs)
	if hale.tier != 1:
		return "Hale isn't in the bubble (tier %d)" % hale.tier
	var seen := false
	for k in 8 * 720:
		Sim.step(w, defs)
		_strain_to(w, "homestead", maxf(Strain.strain_of(w, "homestead"), _at(0.6))) if _events(w, "tended_land").is_empty() else null
		if Magic.channeling(hale, Strain.TEND):
			seen = true
		if not _events(w, "tended_land").is_empty():
			break
	var tended := _events(w, "tended_land")
	if tended.is_empty():
		return "Hale didn't tend the land in eight hours (goal %s, action %s)" % [hale.ai.get("goal", ""), hale.action]
	if int(tended[0].who[0]) != hale.id:
		return "someone else tended it: %s" % [tended[0]]
	if not seen:
		return "it was tended without the channel"
	return ""


func away_and_in_the_day_step_only_mages_tend() -> String:
	var w := _world(6)
	Skip.begin(w, defs)
	_strain_to(w, "hermitage", _at(0.6))
	_strain_to(w, "brackenford", _at(0.6))
	for o in Places.members(w, "brackenford"):   # Brackenford hears it but knows no magic
		o.skills.erase("magic")
		News.learn(w, o, {"k": "strained", "p": "brackenford", "s": "sour", "n": 60, "t": w.time})
	Chronicle.day(w, defs)
	var tended := _events(w, "tended_land")
	if not tended.any(func(ev): return String(ev.data.place) == "hermitage"):
		return "Maud didn't tend the hermitage's land in the day step"
	for ev in tended:
		var who = w.entities.get(int(ev.who[0]))
		if who == null or not who.skills.has("magic"):
			return "%s tended without magic" % (who.name if who != null else "someone")
		if String(ev.data.place) == "brackenford":
			return "Brackenford, with no magic, tended its land"
	if not _events(w, "cast").any(func(ev): return String(ev.data.spell) == Strain.TEND):
		return "the day step's tending wasn't a cast"
	return ""


# --- the world -----------------------------------------------------------------------------------

func a_reload_mid_cast_carries_on() -> String:
	var w := _world()
	_mage(w)
	_strain_to(w, "homestead", 20.0)
	Commands.apply(w, defs, {"type": "cast", "spell": Strain.TEND})
	Sim.run(w, defs, 20 * 60 + Sim.TICK * 3)
	var w2 = _reload(w)
	if w2 == null:
		return "reload failed"
	if not Magic.channeling(w2.pc_entity(), Strain.TEND) or typeof(w2.pc_entity().action.until) != TYPE_INT:
		return "the channel didn't come back whole: %s" % [w2.pc_entity().action]
	Sim.run(w, defs, 40 * 60)
	Sim.run(w2, defs, 40 * 60)
	if _saved(w) != _saved(w2):
		_dump(w, w2, "cast")
		return "a world reloaded mid-cast went on differently"
	if _events(w2, "tended_land").size() != 1:
		return "the reloaded cast didn't take"
	return ""


func a_save_with_the_old_rite_still_loads() -> String:
	var w := _world()
	var hale = _person(w, "Hale")
	var d: Dictionary = JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "x")))
	for ed in (d.entities if d.entities is Array else d.entities.values()):
		if String(ed.get("name", "")) == "Hale":
			ed["action"] = {"type": "work", "process": "keep_rite", "repeat": false, "progress": 600, "done": 0}
			ed["t2"] = {"work": {"process": "keep_rite", "progress": 1200.0}}
	var r: Dictionary = Codec.from_dict(d, defs)
	if r.world == null:
		return "a save from before (Hale at the old rite) didn't load: %s" % r.error
	var h2 = null
	for e in r.world.living_people():
		if e.id == hale.id:
			h2 = e
	if h2 == null or h2.action != null or h2.t2.has("work"):
		return "the old rite's work came back: %s %s" % [h2.action if h2 else null, h2.t2 if h2 else null]
	r.world._defs = defs
	Sim.run(r.world, defs, Clock.HOUR)
	return ""


# --- 0.58: smoother nights ------------------------------------------------------------------------

## The rest's part (people of no village and the world-wide steps), whose first group ran at
## 01:00 in the same step as the hour's own turn, has that group at 00:59; its others stay at
## 01:01-01:03 and the places' parts where they were. A night that missed 00:59 (a world saved by
## 0.57 at 00:59:30) runs it at 01:00, once.
func the_rest_of_the_night_is_spread() -> String:
	var w := _world(23)
	w.time += 50 * 60
	Night.logging = true
	Night.LOG.clear()
	Sim.run(w, defs, 80 * 60)   # to 01:10
	var log: Array = Night.LOG.duplicate()
	Night.logging = false
	var rest := log.filter(func(r): return String(r[2]) == Night.REST)
	var at := rest.map(func(r): return [int(r[1]), int(r[4])])
	if at != [[59, 0]] + range(1, Night.GROUPS).map(func(g): return [60 + g, g]):   # (1.7: a group a minute, eight of them)
		return "the rest's groups ran at %s (minute, group), want 00:59 then one a minute from 01:01" % [at]
	var firsts := log.filter(func(r): return String(r[2]) != Night.REST and int(r[4]) == 0)
	if firsts.is_empty() or int(firsts[0][1]) != Night.PLACES_FROM + Night.GROUPS:
		return "the first place's part moved: %s" % [firsts.slice(0, 1)]
	# a night whose 00:59 was missed: the group runs at 01:00, once
	var w2 := _world(23)
	w2.time += 50 * 60
	Sim.run(w2, defs, 69 * 60 + 30)   # 00:59:30: past the 00:59 minute (a 0.57 save never ran it)
	w2.entities[w2.homestead].ai.erase(Night.REST_KEY)
	Night.logging = true
	Night.LOG.clear()
	Sim.run(w2, defs, 3 * 60)
	var again: Array = Night.LOG.filter(func(r): return String(r[2]) == Night.REST and int(r[4]) == 0).map(func(r): return int(r[1]))
	Night.logging = false
	if again != [60]:
		return "a night that missed 00:59 ran the rest's first group at %s, want once at 01:00" % [again]
	return ""


## Reloaded at 00:59:30 (between the rest's first group and the hour) and again at 01:02 (in the
## rest's part), a world goes on as the one never reloaded, to 02:00 (floats to 1e-6: `_same`).
func a_reload_mid_night_carries_on() -> String:
	var w := _world(23)
	w.time += 50 * 60
	Sim.run(w, defs, 69 * 60 + 30)   # 00:59:30
	var w2 = _reload(w)
	if w2 == null:
		return "reload failed"
	Sim.run(w, defs, 2 * 60 + 30)   # 01:02:00
	Sim.run(w2, defs, 2 * 60 + 30)
	var w3 = _reload(w2)
	Sim.run(w, defs, 58 * 60)
	Sim.run(w3, defs, 58 * 60)
	var why := _same(JSON.parse_string(_saved(w)), JSON.parse_string(_saved(w3)), "")
	if why != "":
		_dump(w, w3, "night")
		return "a world reloaded twice in the small hours went on differently: %s" % why
	return ""
