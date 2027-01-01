extends SceneTree
## 0.50 magic's price (sim/systems/strain.gd): every cast strains the land of the place it is
## cast in, in proportion to its price; the land heals; strained land makes casting dearer and
## unreliable, draws on bystanders, sours crops and animals, and at the far end the dead walk.
## Anyone can tend the land or raise standing stones; a household that knows its land is
## strained casts less, tends it and raises stones. tests/test_price050.py runs it.
##   godot --headless --path game --script res://tools/check_price050.gd [-- --only <name> ...]   (a strained century: check_century140.gd)

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Places := preload("res://sim/systems/places.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const News := preload("res://sim/systems/news.gd")
const Social := preload("res://sim/systems/social.gd")
const Dark := preload("res://sim/systems/dark.gd")
const Work := preload("res://sim/systems/work.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Codec := preload("res://sim/save/codec.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

const WILDS := Vector2i(120, 200)   # nobody's land: far from every place

var defs: Defs
var c: Dictionary


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true   # 0.99 (nature_jitter): these count exact growth
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	c = defs.config.balance
	var failed := 0
	var args := OS.get_cmdline_user_args()
	var names := [
			# the land keeps the balance
			"a_cast_strains_the_land_it_is_cast_in", "the_wilds_are_nobodys_land", "the_land_heals",
			"severity_is_a_continuous_ramp", "a_world_without_casting_never_strains",
			# what strain brings
			"strained_casts_cost_more_and_go_awry", "a_bolt_can_go_awry", "the_land_draws_on_someone_near",
			"soured_land_slows_and_kills_crops", "soured_land_kills_animals",
			"the_restless_dead_hurt_and_kill_away_from_the_player", "the_restless_dead_rise_near_the_player_and_go_at_dawn",
			"no_dead_no_restless_dead",
			# what can be done
			"anyone_can_tend_the_land_once_a_day", "standing_stones_heal_faster_and_double_a_rite",
			"a_reader_knows_and_word_travels", "a_household_that_knows_casts_less",
			"a_household_tends_its_land_and_raises_stones_in_the_day_step",
			"anyone_sees_land_gone_sour_and_wants_stones",
			"the_player_sees_it_where_it_matters",
			# the world
			"a_reload_keeps_the_strain"]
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


## Strain at severity `sev` (between felt_from and full_at).
func _at(sev: float) -> float:
	return float(c.felt_from) + sev * (float(c.full_at) - float(c.felt_from))


func _person(w, name: String):
	for e in w.living_people():
		if e.name == name:
			return e
	return null


func _home_of(w, place: String) -> Array:
	return Places.members(w, place)


func _fill(e) -> void:
	for n in e.needs:
		e.needs[n] = 100.0


func _events(w, kind: String, from := 0) -> Array:
	return w.events.slice(from).filter(func(ev): return String(ev.kind) == kind)


# --- the land keeps the balance --------------------------------------------------------------

func a_cast_strains_the_land_it_is_cast_in() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.spells.append("keep")
	Magic.pay(w, defs, pc, "keep", pc.id)
	var want := (25.0 + 25.0) * float(c.per_drain)
	if absf(Strain.strain_of(w, "homestead") - want) > 0.002:
		return "homestead strain %.3f after one Keep, want %.3f (its price 50 x per_drain)" % [Strain.strain_of(w, "homestead"), want]
	if Strain.strain_of(w, "brackenford") != 0.0:
		return "a cast at home strained Brackenford"
	var glim := Strain.draw_of(defs, "glimmer")
	if absf(glim - 20.0 * float(c.per_drain)) > 0.001:
		return "glimmer draws %.3f, want its price 20 x per_drain" % glim
	return ""


func the_wilds_are_nobodys_land() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.pos = WILDS
	if Strain.place_at(w, defs, WILDS) != "":
		return "the check's wilds (%s) are %s's land" % [WILDS, Strain.place_at(w, defs, WILDS)]
	Magic.pay(w, defs, pc, "keep", pc.id)
	for pl in w.map.places:
		if Strain.strain_of(w, String(pl.id)) != 0.0:
			return "a cast in the wilds strained %s" % pl.id
	if Strain.rite_refusal(w, defs, pc) == "":
		return "the land could be tended in the wilds"
	return ""


func the_land_heals() -> String:
	var w := _world()
	_strain_to(w, "eastmere", 20.0)
	var h := pow(0.5, 1.0 / float(c.half_life_days))
	Strain.day(w, defs)
	var want := 20.0 * h - float(c.rest_per_day)
	if absf(Strain.strain_of(w, "eastmere") - want) > 0.002:
		return "after a day 20 -> %.3f, want %.3f" % [Strain.strain_of(w, "eastmere"), want]
	for i in 200:
		Strain.day(w, defs)
	var pe = w.entities[int(w.place_ids["eastmere"])]
	if pe.ai.has("strain"):
		return "200 days on, strain %.3f is left (the land should rest to nothing)" % Strain.strain_of(w, "eastmere")
	return ""


func severity_is_a_continuous_ramp() -> String:
	if Strain.severity_of(defs, float(c.felt_from)) != 0.0 or Strain.severity_of(defs, 0.0) != 0.0:
		return "severity above 0 at or below felt_from"
	if absf(Strain.severity_of(defs, float(c.full_at)) - 1.0) > 1e-6 or Strain.severity_of(defs, float(c.full_at) * 3.0) != 1.0:
		return "severity not 1 at full_at and past it"
	var last := -1.0
	for i in 101:
		var s := float(c.full_at) * 1.2 * i / 100.0
		var sev := Strain.severity_of(defs, s)
		if sev < last - 1e-9:
			return "severity falls at strain %.2f" % s
		if last >= 0.0 and sev - last > 0.06:
			return "severity jumps at strain %.2f (%.3f -> %.3f)" % [s, last, sev]
		last = sev
	var w := _world()
	_strain_to(w, "homestead", _at(0.5))
	if absf(Strain.cost_mult(w, defs, w.pc_entity()) - (1.0 + 0.5 * float(c.cost_at_full))) > 0.001:
		return "cost mult at severity 0.5 is %.3f" % Strain.cost_mult(w, defs, w.pc_entity())
	return ""


## A fresh world, two days of everyone's life: nothing strains (Maud's few Keeps are below
## anything felt), and so no effect has drawn on the rng.
func a_world_without_casting_never_strains() -> String:
	var w := _world(6)
	Sim.run(w, defs, 2 * Clock.DAY)
	for pl in w.map.places:
		if Strain.severity(w, defs, String(pl.id)) > 0.0:
			return "%s felt strain (%.2f) in a fresh world's two days" % [pl.id, Strain.strain_of(w, String(pl.id))]
	if not _events(w, "cast_awry").is_empty() or not _events(w, "restless_dead").is_empty():
		return "awry casts or restless dead in a fresh world"
	return ""


# --- what strain brings ------------------------------------------------------------------------

func strained_casts_cost_more_and_go_awry() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.spells.append("keep")
	_strain_to(w, "homestead", 500.0)   # far past full: it stays at severity 1 however many casts
	_fill(pc)
	Magic.pay(w, defs, pc, "keep", pc.id)
	var want := 100.0 - 25.0 * (1.0 + float(c.cost_at_full))
	if absf(float(pc.needs.water) - want) > 0.01:
		return "water %.2f after a strained Keep, want %.2f" % [pc.needs.water, want]
	var awry := 0
	var t_ev := w.events.size()
	var took := 0
	var n := 400
	pc.inventory.append({"item": "roots", "qty": 1, "spoil": 0.0})
	for i in n:
		_fill(pc)
		pc.keep_until = 0
		var why := Magic.cast(w, defs, pc, "keep", pc)
		if why != "":
			return "Keep refused: %s" % why
		if pc.keep_until > w.time:
			took += 1
		else:
			awry += 1
	var share := float(awry) / n
	if absf(share - float(c.awry_at_full)) > 0.08:
		return "%.2f of strained casts went awry, want about %.2f" % [share, c.awry_at_full]
	if _events(w, "cast_awry", t_ev).size() != awry:
		return "%d awry casts but %d cast_awry events" % [awry, _events(w, "cast_awry", t_ev).size()]
	return ""


func a_bolt_can_go_awry() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_strain_to(w, "homestead", 500.0)
	var t0 := w.events.size()
	var ok := 0
	for i in 200:
		_fill(pc)
		if Magic.pay(w, defs, pc, "firebolt", -1):
			ok += 1
	if ok == 200 or ok == 0:
		return "%d of 200 strained bolts took: want some of each" % ok
	if _events(w, "cast", t0).filter(func(ev): return bool(ev.data.get("awry", false))).size() != 200 - ok:
		return "the cast events don't mark the awry ones"
	return ""


func the_land_draws_on_someone_near() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var mate = null
	for o in _home_of(w, "homestead"):
		if o != pc:
			mate = o
	if mate == null:
		return "no housemate"
	mate.pos = pc.pos + Vector2i(1, 0)
	mate.tier = 1
	_strain_to(w, "homestead", 500.0)
	var t0 := w.events.size()
	for i in 200:
		_fill(pc)
		_fill(mate)
		Magic.pay(w, defs, pc, "glimmer", pc.id)
	var draws := _events(w, "drained", t0).filter(func(ev): return bool(ev.data.get("land", false)) and int(ev.who[0]) == mate.id)
	var want := float(c.draw_at_full) * 200.0
	if absf(draws.size() - want) > 0.25 * want:
		return "the land drew on the one beside %d times in 200, want about %.0f" % [draws.size(), want]
	if not mate.ai.has("drained") or not pc.id in mate.ai.drained[-1].near:
		return "the drawn-on don't remember who was near (Dark's suspicion needs it)"
	# Below draws_from it never does
	_strain_to(w, "homestead", _at(float(c.draws_from) * 0.9))
	var t1 := w.events.size()
	for i in 100:
		_fill(pc)
		Magic.pay(w, defs, pc, "glimmer", pc.id)
		_strain_to(w, "homestead", _at(float(c.draws_from) * 0.9))
	if not _events(w, "drained", t1).is_empty():
		return "the land drew on someone below draws_from"
	return ""


func soured_land_slows_and_kills_crops() -> String:
	var w := _world()
	var fields := Farming.fields_in(w, defs, Places.area(w, "brackenford"))
	if fields.size() < 2:
		return "Brackenford has %d fields" % fields.size()
	for f in fields:
		f["crop"] = {"id": "barley", "sown": w.time, "progress": 0.0, "tended": w.time, "neglect": 0, "failed": ""}
	_strain_to(w, "brackenford", 1000.0)
	var grown := 0.0
	var failed := 0
	for d in 6:
		for f in fields:
			f.crop.tended = w.time   # tended: only the land holds them back
		Farming.day(w, defs)
		Strain.day(w, defs)
		w.time += Clock.DAY
	for f in fields:
		if String(f.crop.get("failed", "")) == "soured":
			failed += 1
		else:
			grown = maxf(grown, float(f.crop.progress))
	var want := 6.0 * (1.0 - float(c.crop_slow_at_full))
	if failed < fields.size() and absf(grown - want) > 0.01:
		return "a crop on soured land grew %.2f days in 6, want %.2f" % [grown, want]
	# and over a season most of a field of them fails
	var tries := 0
	var fails := 0
	for i in 40:
		for f in fields:
			f["crop"] = {"id": "barley", "sown": w.time, "progress": 0.0, "tended": w.time, "neglect": 0, "failed": ""}
		for d in 10:
			_strain_to(w, "brackenford", 1000.0)
			for f in fields:
				f.crop.tended = w.time
			Strain.day(w, defs)
		for f in fields:
			tries += 1
			if String(f.crop.get("failed", "")) == "soured":
				fails += 1
	var p := 1.0 - pow(1.0 - float(c.crop_fail_at_full), 10.0)
	if absf(float(fails) / tries - p) > 0.12:
		return "%.2f of crops soured in 10 days at full strain, want about %.2f" % [float(fails) / tries, p]
	return ""


func soured_land_kills_animals() -> String:
	var w := _world()
	var herd := Livestock.owned(w, "brackenford")
	if herd.is_empty():
		return "Brackenford keeps no animals"
	_strain_to(w, "brackenford", 1000.0)
	var days := 0
	while days < 400 and Livestock.owned(w, "brackenford").any(func(a): return a.alive):
		_strain_to(w, "brackenford", 1000.0)
		Strain.day(w, defs)
		days += 1
	if days >= 400:
		return "Brackenford's herd lived 400 days at full strain"
	if _events(w, "livestock_soured").is_empty():
		return "no livestock_soured events"
	# a little strain kills nothing in a year
	var w2 := _world()
	_strain_to(w2, "brackenford", _at(0.1))
	for i in 60:
		_strain_to(w2, "brackenford", _at(0.1))
		Strain.day(w2, defs)
	if Livestock.owned(w2, "brackenford").size() != herd.size() or not _events(w2, "livestock_soured").is_empty():
		return "animals died at severity 0.1 within a year (%d)" % _events(w2, "livestock_soured").size()
	return ""


## Brackenford's dead lie in its graves; the player at home, far away.
func _with_graves(w, place: String, n: int) -> void:
	var area: Rect2i = Places.area(w, place)
	var at := Vector2i(area.end.x + 2, area.position.y)
	var made := 0
	var y := 0
	while made < n and y < 20:
		for x in 6:
			var p := at + Vector2i(x, y)
			if made < n and w.map.walkable(p) and w.structure_at(p) == null and Strain.place_at(w, defs, p) == place:
				var dead := Entity.new()
				dead.id = w.new_id()
				dead.kind = "person"
				dead.name = "Old %d" % made
				dead.alive = false
				dead.born = 0
				dead.hp_max = 6
				dead.attributes = {"strength": 11, "dexterity": 10, "willpower": 10}   # (1.6: they come back as they were)
				w.add(dead)
				var g: Dictionary = w.add_structure(defs, "grave_mound" if defs.has("structures", "grave_mound") else _grave_kind(), p)
				g["of"] = dead.id
				dead.ai["grave"] = int(g.id)
				made += 1
		y += 1


func _grave_kind() -> String:
	for id in defs.ids("structures"):
		if bool(defs.get_def("structures", id).get("grave", false)):
			return id
	return ""


func the_restless_dead_hurt_and_kill_away_from_the_player() -> String:
	var w := _world()
	_with_graves(w, "brackenford", 6)
	var before := _home_of(w, "brackenford").size()
	var nights := 0
	var hurt := 0
	var killed := 0
	for i in 40:
		_strain_to(w, "brackenford", 1000.0)
		var t0 := w.events.size()
		Strain.day(w, defs)
		for ev in _events(w, "restless_dead", t0):
			nights += 1
			hurt += ev.data.get("hurt", []).size()
			killed += ev.data.get("killed", []).size()
			if bool(ev.data.get("risen", false)):
				return "the dead rose as bodies at Brackenford with the player at home"
		w.time += Clock.DAY
	if nights == 0 or hurt + killed == 0:
		return "Brackenford in 40 days at full strain: %d restless nights, %d hurt, %d killed: %s" % [nights, hurt, killed, _events(w, "restless_dead")]
	if killed == 0:
		return "the restless dead hurt %d and killed nobody at full strain" % hurt
	for ev in w.events:
		if String(ev.kind) == "died" and String(ev.data.get("cause", "")) == "restless_dead":
			return ""
	return "nobody died of the restless dead (cause)"


func the_restless_dead_rise_near_the_player_and_go_at_dawn() -> String:
	var w := _world(0)
	_with_graves(w, "brackenford", 4)
	var pc := w.pc_entity()
	pc.pos = Places.area(w, "brackenford").get_center()
	Tiers.update(w, defs)
	var risen := []
	for i in 60:
		_strain_to(w, "brackenford", 1000.0)
		var t0 := w.events.size()
		Strain.day(w, defs)
		for ev in _events(w, "restless_dead", t0):
			if bool(ev.data.get("risen", false)):
				risen = ev.who
		if not risen.is_empty():
			break
	if risen.is_empty():
		return "no rising in 60 nights at full strain beside Brackenford's graves"
	for id in risen:
		var g = w.entities.get(int(id))
		if g == null or not g.hostile or not g.ai.has("undead") or g.tier != 1:
			return "a risen one isn't a hostile undead in the bubble"
	var problems := Invariants.check(w, defs)
	if not problems.is_empty():
		return "invariants with the dead risen: %s" % str(problems).left(200)
	w.time = Clock.day(w.time) * Clock.DAY + 7 * Clock.HOUR
	for id in risen:
		var g = w.entities.get(int(id))
		if g != null:
			g.combat = {}
	Strain.hour(w, defs)
	for id in risen:
		if w.entities.has(int(id)):
			return "a risen one is still about after dawn"
	return ""


func no_dead_no_restless_dead() -> String:
	var w := _world()
	for s in w.structures.duplicate():
		if bool(defs.get_def("structures", s.type).get("grave", false)) and Strain.place_at(w, defs, Vector2i(int(s.pos[0]), int(s.pos[1]))) == "eastmere":
			return "Eastmere has graves already (the check wants none)"
	for i in 30:
		_strain_to(w, "eastmere", 1000.0)
		Strain.day(w, defs)
	if not _events(w, "restless_dead").is_empty():
		return "the dead walked where nobody is buried"
	return ""


# --- what can be done -------------------------------------------------------------------------

func anyone_can_tend_the_land_once_a_day() -> String:   # (0.58: anyone who knows magic: the spell tend_land)
	var w := _world()
	var pc := w.pc_entity()
	pc.skills.erase("magic")
	_strain_to(w, "homestead", 20.0)
	if Magic.can_cast(w, defs, pc, Strain.TEND, pc) == "":
		return "someone who knows no magic could tend the land"
	pc.skills["magic"] = 1.0
	_strain_to(w, "homestead", 0.0)
	if Magic.can_cast(w, defs, pc, Strain.TEND, pc) == "":
		return "tending was offered on land at rest"
	_strain_to(w, "homestead", 20.0)
	var why: String = Magic.can_cast(w, defs, pc, Strain.TEND, pc)
	if why != "":
		return "can't tend strained land: %s" % why
	if not Strain.tend_now(w, defs, pc):
		return "the land wasn't tended"
	var took := 20.0 - Strain.strain_of(w, "homestead")
	var want := float(c.rite_restores) * (1.0 + float(c.rite_per_level) * Work.effective_level(defs, float(pc.skills.get("magic", 0.0))))
	if absf(took - want) > 0.01:
		return "a rite took %.2f, want %.2f" % [took, want]
	if Magic.can_cast(w, defs, pc, Strain.TEND, pc) == "":
		return "the land could be tended twice in a day"
	w.time += Clock.DAY
	if Magic.can_cast(w, defs, pc, Strain.TEND, pc) != "":
		return "the land couldn't be tended the next day"
	if _events(w, "tended_land").size() != 1:
		return "no tended_land event"
	return ""


func standing_stones_heal_faster_and_double_a_rite() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_strain_to(w, "homestead", 20.0)
	_strain_to(w, "eastmere", 20.0)
	var at: Vector2i = pc.pos + Vector2i(1, 0)
	if w.structure_at(at) != null or not w.map.walkable(at):
		at = pc.pos + Vector2i(0, 1)
	w.add_structure(defs, String(c.shrine), at)
	if not Strain.has_shrine(w, defs, "homestead"):
		return "the stones aren't counted in the homestead's land"
	Strain.day(w, defs)
	var h2 := pow(0.5, float(c.shrine_recovery_mult) / float(c.half_life_days))
	if absf(Strain.strain_of(w, "homestead") - (20.0 * h2 - float(c.rest_per_day))) > 0.002:
		return "with stones the land healed to %.3f, want %.3f" % [Strain.strain_of(w, "homestead"), 20.0 * h2 - float(c.rest_per_day)]
	if Strain.strain_of(w, "eastmere") <= Strain.strain_of(w, "homestead"):
		return "land without stones healed as fast"
	_strain_to(w, "homestead", 20.0)
	pc.skills["magic"] = maxf(1.0, float(pc.skills.get("magic", 0.0)))   # (0.58: tending is a spell, theirs who know magic)
	Strain.tend_now(w, defs, pc)
	var want := float(c.rite_restores) * float(c.shrine_rite_mult) * (1.0 + float(c.rite_per_level) * Work.effective_level(defs, float(pc.skills.get("magic", 0.0))))
	if absf((20.0 - Strain.strain_of(w, "homestead")) - want) > 0.01:
		return "a rite beside the stones took %.2f, want %.2f" % [20.0 - Strain.strain_of(w, "homestead"), want]
	return ""


func a_reader_knows_and_word_travels() -> String:
	var w := _world(12)
	var maud = _person(w, "Maud")
	if maud == null or not Strain.reads(defs, maud):
		return "Maud should read the land (magic %.1f, read_level %s)" % [maud.skills.get("magic", 0.0) if maud else -1.0, c.read_level]
	_strain_to(w, "hermitage", _at(0.5))
	if absf(Strain.known_severity(w, defs, maud, "hermitage") - Strain.severity(w, defs, "hermitage")) > 1e-6:
		return "a reader doesn't know the severity"
	Strain.day(w, defs)
	if not News.carried(w, maud).any(func(it): return String(it.k) == "strained" and String(it.p) == "hermitage"):
		return "Maud carries no word of the hermitage's strain"
	var other = _person(w, "Bree")
	if Strain.known_severity(w, defs, other, "hermitage") > 0.0:
		return "Bree knows before anyone told her"
	other.pos = maud.pos + Vector2i(1, 0)
	for i in 6:
		News.chatted(w, defs, maud, other)
	if Strain.known_severity(w, defs, other, "hermitage") <= 0.0:
		return "the word didn't pass in a chat"
	var it: Dictionary = News.carried(w, other).filter(func(x): return String(x.k) == "strained")[0]
	var said: String = load("res://view/news_text.gd").words(w, defs, it, other)
	if not "hermitage" in said.to_lower() and not "maud" in said.to_lower():
		return "the news reads: %s" % said
	return ""


func a_household_that_knows_casts_less() -> String:
	var w := _world(12)
	var maud = _person(w, "Maud")
	if not Strain.holds_back(w, defs, maud) == false:
		return "Maud holds back on land at rest"
	_strain_to(w, "hermitage", _at(float(c.cut_back_from) + 0.05))
	if not Strain.holds_back(w, defs, maud):
		return "Maud doesn't hold back on land she reads as strained"
	if Strain.holds_back(w, defs, w.pc_entity()):
		return "the player is held back (theirs to decide)"
	# her Keep is not offered to the household, her quickening not cast
	if not maud.spells.has("keep"):
		maud.spells.append("keep")
	var pri: Dictionary = Priorities.of(w, defs, maud)
	if pri.has("keep"):
		return "Keep is still a want on strained land"
	return ""


func a_household_tends_its_land_and_raises_stones_in_the_day_step() -> String:
	var w := _world(6)
	Skip.begin(w, defs)
	var maud = _person(w, "Maud")
	_strain_to(w, "hermitage", _at(0.6))
	var before := Strain.strain_of(w, "hermitage")
	Chronicle.day(w, defs)
	var tended := _events(w, "tended_land").filter(func(ev): return String(ev.data.place) == "hermitage")
	if tended.is_empty():
		return "nobody tended the hermitage's land in the day step (Maud reads it)"
	var planned := false
	for pl in w.plans:
		if String(pl.type) == String(c.shrine) and Strain.place_at(w, defs, Vector2i(int(pl.pos[0]), int(pl.pos[1]))) == "hermitage":
			planned = true
	var stands := Strain.has_shrine(w, defs, "hermitage")
	if not planned and not stands:
		return "no standing stones planned at the hermitage"
	for i in 20:
		Chronicle.day(w, defs)
	if Strain.strain_of(w, "hermitage") >= before:
		return "the hermitage's strain didn't fall (%.1f -> %.1f)" % [before, Strain.strain_of(w, "hermitage")]
	return ""


## 1.5 (stones_seen): nobody in the village knows magic, and nobody was told: past a quarter soured they
## can see it for themselves, and want standing stones; before that they don't know.
func anyone_sees_land_gone_sour_and_wants_stones() -> String:
	var w := _world(6)
	var people := _home_of(w, "brackenford")
	for e in people:
		e.skills.erase("magic")
		e.ai.erase("news")
	_strain_to(w, "brackenford", _at(0.2))
	if not Strain.shrine_want(w, defs, "brackenford", people).is_empty():
		return "wanted stones before anyone could see the land was sour"
	_strain_to(w, "brackenford", _at(0.6))
	var want := Strain.shrine_want(w, defs, "brackenford", people)
	return "" if String(want.get("type", "")) == String(c.shrine) else "nobody wanted stones on land 60%% soured: %s" % want


func the_player_sees_it_where_it_matters() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["magic"] = 0.0
	pc.spells.clear()
	_strain_to(w, "homestead", _at(0.1))
	if Strain.reading_words(w, defs, pc) != "":
		return "someone who knows no magic reads faint strain: %s" % Strain.reading_words(w, defs, pc)
	_strain_to(w, "homestead", _at(0.6))
	if "restless" in Strain.reading_words(w, defs, pc):
		return "the dead are said to be restless where nobody is buried"   # (1.6, dead_game)
	_with_graves(w, "homestead", 1)
	var said := Strain.reading_words(w, defs, pc)
	if not Places.label(w, "homestead") in said or not "restless" in said:   # (0.51: by its name)
		return "strain past the restless mark, plainly: %s" % said
	pc.skills["magic"] = float(c.read_level)
	_strain_to(w, "homestead", 1.0)
	said = Strain.reading_words(w, defs, pc)
	if said == "":
		return "a reader sees nothing of strain below felt_from"
	return ""


# --- the world ----------------------------------------------------------------------------------

func a_reload_keeps_the_strain() -> String:
	var w := _world()
	_strain_to(w, "homestead", 12.345)
	Strain.day(w, defs)
	var r: Dictionary = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "x"))), defs)
	var w2 = r.world
	if w2 == null:
		return "reload failed: %s" % r.error
	if absf(Strain.strain_of(w2, "homestead") - Strain.strain_of(w, "homestead")) > 1e-9:
		return "strain %.4f after a reload, was %.4f" % [Strain.strain_of(w2, "homestead"), Strain.strain_of(w, "homestead")]
	var pe = w2.entities[int(w2.place_ids["homestead"])]
	if typeof(pe.ai.strain) != TYPE_INT:
		return "strain didn't come back a whole number"
	return ""
