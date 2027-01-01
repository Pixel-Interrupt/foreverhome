extends SceneTree
## Groups and leaders (Slice 6, piece G): hungry leavers band together at a camp in the
## wild; a band raids when hungry (the day step and the night, in live play), fights when
## engaged in numbers, and breaks up when down to one; a group's members defend its leader; a
## despised band leader is overthrown by the band's succession rule and a member who thinks too
## little of them leaves; "join us" settles a band at home; groups round-trip a save with the
## invariants whole; an old world still loads and runs; 0.79: a company saved before is
## dissolved on load, quietly. tests/test_groups.py runs it.
##   godot --headless --path game --script res://tools/check_groups.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const AI := preload("res://sim/systems/ai.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const EventText := preload("res://view/event_text.gd")
const LifeStory := preload("res://view/life_story.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	fixtures = Args.parse().get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["two_hungry_leavers_form_a_band", "the_band_raids_in_the_day_step", "a_bold_band_fights_when_engaged",
			"a_hungry_band_raids_in_the_night", "a_band_down_to_one_breaks_up", "a_band_moves_camp_when_the_land_is_bare",
			"members_defend_the_leader", "a_despised_leader_is_overthrown", "join_us_settles_a_band",
			"groups_round_trip_a_save", "an_old_world_loads_and_runs", "an_old_company_is_dissolved_on_load"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(e): return e.kind == kind)


func _empty_food(w: World, stacks: Array) -> void:
	for s in stacks.duplicate():
		if float(defs.get_def("items", s.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			w.ledger_change(s.item, -int(s.qty))
			stacks.erase(s)


func _stock(w: World, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)


## Runs hours with the player's needs kept met; the invariant problems found.
func _run(w: World, hours: int) -> PackedStringArray:
	var pc := w.pc_entity()
	var out := PackedStringArray()
	for h in hours:
		Sim.run(w, defs, Clock.HOUR)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
		pc.health = 100.0
		out.append_array(Invariants.check(w, defs))
	return out


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


## Brackenford starves: deep winter (nothing to gather), four villagers (two newcomers), no
## food anywhere, the day step. One leaves a day: after `days` days there are that many
## leavers. Returns the world, skipping.
func _starving_village(days: int, p_seed := 7) -> World:
	var w := _world(p_seed)
	w.time = 3 * int(defs.config.calendar.season_days) * Clock.DAY + 6 * Clock.HOUR  # the first day of winter
	var born: int = w.time - 25 * Clock.year_seconds(defs.config.calendar)
	Chronicle._new_adult(w, defs, "Jory", born, "brackenford")
	Chronicle._new_adult(w, defs, "Nell", born + Clock.DAY, "brackenford")
	for s in w.structures:
		if s.has("storage"):
			_empty_food(w, s.storage)
	Skip.begin(w, defs)
	for d in days:
		_starve(w)
		Chronicle.day(w, defs)
	_starve(w)
	return w


## Brackenford's people with nothing to eat and hungry long enough to leave. Held each morning: since 1.6
## (gathering_for_all) everyone can hunt and fish, and a day's catch would keep the next of them at home.
func _starve(w: World) -> void:
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and Places.home_id(w, e) == "brackenford":
			_empty_food(w, e.inventory)
			e.t2["hungry_days"] = int(defs.config.chronicle.leave_after_hungry_days)


## A band of three in the wild, and the player back in the bubble at home with the store
## stocked (the fullest store within reach).
func _band_world(p_seed := 7) -> Dictionary:
	var w := _starving_village(3, p_seed)
	var bands := Groups.groups(w)
	if bands.size() != 1:
		return {"error": "expected one band, got %d" % bands.size()}
	var g = bands[0]
	w.skipping = false
	var pc := w.pc_entity()
	pc.tier = 1
	pc.pos = Places.area(w, "homestead").get_center()
	for n in defs.ids("needs"):
		pc.needs[n] = 100.0
	var home = Raids.store_in(w, Places.area(w, "homestead"))
	_stock(w, home.storage, "dried_berries", 120)
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return {"error": "%s" % p}
	return {"world": w, "band": g, "store": home}


## A group led by the player with Hale (and Tamsin) in it, of a kind whose members keep their
## homes (0.79: a trip's band kind; it was a company, which is gone). Defence rides the bonds.
func _side(w: World, with_tamsin: bool):
	var pc := w.pc_entity()
	var g = Groups._new_group(w, defs, "trip", "%s's band" % pc.name, null)
	Groups._bind(w, defs, pc, g, true)
	Groups._bind(w, defs, _who(w, "Hale"), g, false)
	if with_tamsin:
		Groups._bind(w, defs, _who(w, "Tamsin"), g, false)
	w._home_cache = {}
	return g


# --- scenarios ----------------------------------------------------------------------------

func two_hungry_leavers_form_a_band() -> String:
	var w := _starving_village(2)
	var left := _events(w, "left")
	if left.size() != 2:
		return "two should have left Brackenford by now, not %d" % left.size()
	if left[0].who.is_empty() or not w.entities.has(left[0].who[0]):
		return "a leaver stays in the world (a wanderer), and the event names them"
	var bands := Groups.groups(w)
	if bands.size() != 1:
		return "two leavers within a season should found one band, got %d" % bands.size()
	var g = bands[0]
	if g.kind != "group" or Groups.kind_of(defs, g).id != "band" or g.pos == null:
		return "the band should be a group entity of kind band with a camp: %s" % [g.ai]
	var people := Groups.members(w, g)
	if people.size() != 2:
		return "the band should have the two leavers, got %d" % people.size()
	var lead = Groups.leader(w, g)
	if lead == null or lead != Groups._strongest(w, people, null):
		return "the strongest should lead"
	for e in people:
		if Places.home_id(w, e) != Places.GROUP_HOME + str(g.id):
			return "%s's home should be the camp, not \"%s\"" % [e.name, Places.home_id(w, e)]
		if not Places.home_area(w, e).has_point(e.pos):
			return "%s should be at the camp (%s), not %s" % [e.name, Places.home_area(w, e), e.pos]
		if not Social.bonds_of(w, e.id, "home").is_empty():
			return "%s should have no home bond" % e.name
	var fire = Groups.camp_fire(w, g)
	if fire == null or fire.type != Groups.CAMP_STRUCTURE:
		return "a lean-to should stand at the camp"
	for p in w.map.places:
		if p.area.grow(Groups.CAMP_FROM_PLACES).has_point(g.pos):
			return "the camp should be well away from %s" % p.id
	if not w.events.any(func(e): return e.kind == "band_formed"):
		return "the band's forming should be in the history"
	var line := EventText.sentence(_events(w, "band_formed")[0], w, defs)
	if not line.to_lower().contains(g.name.to_lower()) or not line.contains(lead.name):
		return "the sentence should name the band and its leader: %s" % line
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return "%s" % p
	Chronicle.day(w, defs)
	if Groups.members(w, g).size() != 3:
		return "a third leaver should join the band camped within reach"
	if _events(w, "joined_group").is_empty():
		return "joining should be recorded"
	p = Invariants.check(w, defs)
	print("  %s: %s leads %s at %s" % [g.name, lead.name, Groups.members(w, g).map(func(e): return e.name), g.pos])
	return "" if p.is_empty() else "%s" % p


func the_band_raids_in_the_day_step() -> String:
	var s := _band_world()
	if s.has("error"):
		return s.error
	var w: World = s.world
	var g = s.band
	Skip.begin(w, defs)
	var people := Groups.members(w, g)
	for e in people:
		e.t2["hungry_days"] = int(defs.config.raids.after_hungry_days)
		_empty_food(w, e.inventory)
	var hale = _who(w, "Hale")
	Chronicle.day(w, defs)
	var raided := _events(w, "raided").filter(func(e): return int(e.data.get("band", 0)) > 1)
	if raided.is_empty():
		# 0.50: the household meets the band (Trouble.clash) and may beat it off: that is the band
		# acting too, and the store keeps what it had
		var held := _events(w, "clash").filter(func(e): return String(e.data.get("place", "")) == "homestead" and bool(e.data.get("held", false)) and String(e.data.get("by", "")).to_lower().contains(g.name.to_lower()))
		if held.is_empty():
			return "a band hungry for %d days should raid in the day step (or be beaten off there)" % int(defs.config.raids.after_hungry_days)
		print("  the homestead held against %s: %s" % [g.name, held[0].data])
		return ""
	var ev: Dictionary = raided[0]
	# 0.50: the household meets a bold band in the day step (Trouble.clash): some on either side
	# may fall, so the raid is the band's survivors' and the resentment the living's.
	people = people.filter(func(e): return e.alive)
	if ev.data.get("from", "") != "homestead" or ev.data.taken.is_empty() or int(ev.data.band) != people.size():
		return "the raid should be the whole band's, on the homestead's store: %s" % [ev.data]
	if AI.food_in(defs, s.store.storage) >= 120 * 1.5 - 1.0:
		return "the homestead's store should be lighter"
	for e in people:
		if AI.food_in(defs, e.inventory) <= 0.0:
			return "%s should carry some of what was taken" % e.name
		if hale.alive and Social.opinion(w, hale.id, e.id) > -Raids.RESENTMENT + 1.0:
			return "Hale should resent %s" % e.name
	var line := EventText.sentence(ev, w, defs)
	if not line.to_lower().contains(g.name.to_lower()) or not line.contains(EventText._place(w, "homestead")):   # 0.51: by the place's name
		return "the raid's sentence should name the band and the place: %s" % line
	var p := Invariants.check(w, defs)
	print("  %s" % line)
	return "" if p.is_empty() else "%s" % p


## Three or more at the camp: attack one and the others come to their side through the
## group's bond (no friendship between them, only the band).
func a_bold_band_fights_when_engaged() -> String:
	var s := _band_world()
	if s.has("error"):
		return s.error
	var w: World = s.world
	var g = s.band
	var pc := w.pc_entity()
	pc.pos = Places.free_beside(w, Places.camp_rect(g), g.pos)
	Sim.run(w, defs, Clock.MINUTE)  # the tiers: the band comes into the bubble
	var people := Groups.members(w, g)
	for e in people:
		if e.tier != 1:
			return "%s should be in the bubble beside the player" % e.name
		if not Social.bonds_between(w, e.id, pc.id, "friend").is_empty():
			return "no friendships: the test is the band's bond"
	var lead = Groups.leader(w, g)
	for e in people:
		for o in people:
			if e != o:
				w.opinions[Vector2i(e.id, o.id)] = 100.0
	var victim = people[1]
	pc.pos = Places.free_beside(w, Rect2i(victim.pos, Vector2i.ONE), pc.pos)
	Combat.engage(w, defs, pc, victim)
	var allies := _events(w, "ally_joined").filter(func(e): return int(e.data.get("for", -1)) == victim.id)
	if allies.is_empty():
		return "the band should come to %s's side (leader %s)" % [victim.name, lead.name]
	for e in people:
		Combat.leave_combat(w, e)
	Combat.leave_combat(w, pc)
	var p := Invariants.check(w, defs)
	print("  %s came to %s's side" % [allies.map(func(e): return w.entities[e.who[0]].name), victim.name])
	return "" if p.is_empty() else "%s" % p


## Live play: the band, hungry at night, sets out together at its leader's word (bold: they
## don't run), reaches the homestead's store while the household sleeps, and goes home.
func a_hungry_band_raids_in_the_night() -> String:
	var Bands = load("res://sim/systems/bands.gd")
	Bands.far_daily = false
	var r := _hungry_band_raids()
	Bands.far_daily = true
	return r


func _hungry_band_raids() -> String:
	var s := _band_world()
	if s.has("error"):
		return s.error
	var w: World = s.world
	var g = s.band
	var pc := w.pc_entity()
	var home = Places.area(w, "homestead")
	pc.pos = Vector2i(home.position.x + 2, home.end.y - 2)  # at home, well clear of the store
	var people := Groups.members(w, g)
	for e in people:
		_empty_food(w, e.inventory)
		e.needs["food"] = 20.0
	for name in ["Hale", "Tamsin"]:
		_who(w, name).needs["rest"] = 40.0
	w.time = (w.time / Clock.DAY) * Clock.DAY + 22 * Clock.HOUR
	# (1.1: the band's camp falls where its leader last gathered, and with gathering bounded by the
	# village's reach it can land just past the far radius from home, where a band lives a day at a
	# time and raids by the numbers at midnight: this scenario is the night's raid lived an hour at a time)
	var p := _run(w, 12)
	if not p.is_empty():
		return "%s" % p
	var out := _events(w, "raid_set_out")
	if out.size() < people.size():
		return "the whole band should set out (%d of %d)" % [out.size(), people.size()]
	var raider = w.entities[out[0].who[0]]
	# (1.6: only the band's own: one of them may have robbed Eastmere, hungry, before leaving home)
	var raided := _events(w, "raided").filter(func(e): return String(e.data.get("place", "")) == Places.GROUP_HOME + str(g.id))
	var foiled := _events(w, "raid_foiled")   # (0.95: parries let the household see a band off at the store: as good an end)
	for ev in out:
		var rr: Dictionary = w.entities[ev.who[0]].ai.get("raid", {})
		if rr.has("foiled") or String(rr.get("clash", "")) == "lost":
			foiled.append({"data": {"how": "foiled" if rr.has("foiled") else "beaten back"}})
	if raided.is_empty() and foiled.is_empty():
		return "the band should have reached the store within twelve hours (raider %s at %s, tier %d, %s)" % [raider.name, raider.pos, raider.tier, raider.ai.get("raid", {})]
	if not raided.is_empty():
		if raided[0].data.get("place", "") != Places.GROUP_HOME + str(g.id):
			return "the raid should be the band's: %s" % [raided[0].data]
		if AI.food_in(defs, s.store.storage) >= 120 * 1.5 - 1.0:
			return "the store should be lighter"
	else:
		print("  seen off at the store: %s" % [foiled.map(func(ev): return ev.data.get("how", ""))])
	for ev in out:
		var e = w.entities[ev.who[0]]
		var raid: Dictionary = e.ai.get("raid", {})
		if not raid.is_empty() and not raid.get("bold", false):
			return "a band of three raids boldly"
	p = _run(w, 10)
	if not p.is_empty():
		return "%s" % p
	for e in people:
		if e.alive and (e.ai.has("raid") or e.hostile):   # (0.91.1: one killed seeing it off has no going home)
			return "%s should be home at the camp and stood down: %s" % [e.name, e.ai.get("raid", {})]
	print("  %d set out at night; store now %.0f nutrition" % [out.size(), AI.food_in(defs, s.store.storage)])
	return ""


func a_band_down_to_one_breaks_up() -> String:
	var w := _starving_village(2)
	var g = Groups.groups(w)[0]
	var people := Groups.members(w, g)
	# Everyone is fed from here on, so no one else leaves to band with the last of them.
	# 0.60: every village, not only Brackenford and the homestead. _starving_village emptied every
	# store in the world, so Eastmere starved on; once 0.60's learning pace shifted the world's draws
	# its Wynn moved to Brackenford for food (day 51) with Eastmere's hungry days, left on day 62
	# and banded with the last of them, who was then no wanderer to forget.
	for pid in w.place_ids:
		if Places.is_group_home(String(pid)):
			continue
		var store = Raids.store_in(w, Places.area(w, String(pid)))
		if store != null:
			_stock(w, store.storage, "dried_berries", 600)
	for id in w.entity_ids():
		var e = w.entities[id]
		var h := String(Places.home_id(w, e)) if e.kind == "person" else ""
		if h != "" and not Places.is_group_home(h):
			e.t2["hungry_days"] = 0
	var gone = people[1]
	gone.needs["water"] = 0.0
	Needs.die(w, defs, gone)
	Chronicle.day(w, defs)
	if g.alive:
		return "a band down to one should break up"
	if _events(w, "disbanded").is_empty():
		return "breaking up should be recorded"
	var last = people[0]
	if not last.alive or not last.ai.has("wandering") or Groups.group_of(w, last) != null:
		return "the last of them should be wandering again"
	for b in w.bonds:
		if b.b == g.id:
			return "a dead group keeps no bonds"
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return "%s" % p
	for it in ["peasant_clothes", "wool_cloak"]:  # 0.29's winter kills the unclothed inside a day; the test is the forgetting
		if Inventory.count(last.inventory, it) == 0:
			Inventory.add(last.inventory, it, 1)
			w.ledger_change(it, 1)
	for d in Groups.WANDER_DAYS + 1:
		Chronicle.day(w, defs)
		if w.entities.has(last.id):  # kept alive through the winter: the test is the forgetting, not the cold
			for n in defs.ids("needs"):
				last.needs[n] = 100.0
			last.health = 100.0
		p = Invariants.check(w, defs)
		if not p.is_empty():
			return "day %d: %s" % [d, p]
	if w.entities.has(last.id):
		return "a wanderer alone a season is forgotten (%s: alive %s, %s)" % [last.name, last.alive, last.ai]
	return "" if _events(w, "passed_on").any(func(e): return e.data.get("name", "") == last.name) else "the forgetting should be recorded"


func a_band_moves_camp_when_the_land_is_bare() -> String:
	var w := _starving_village(3)
	var g = Groups.groups(w)[0]
	var old: Vector2i = g.pos
	var old_fire = Groups.camp_fire(w, g)
	# The land picked clean around the camp, the band hungry, and the camp old enough.
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if d.kind != "gather" or not AI._makes_food(defs, d) or not d.get("requires", {}).has("terrain_tag"):
			continue
		for q in Groups._spots(w, defs, g.pos, pid, 1 << 30):
			if not w.depleted.has(pid):
				w.depleted[pid] = {}
			w.depleted[pid][q] = w.time + 30 * Clock.DAY
	for e in Groups.members(w, g):
		e.needs["food"] = 30.0
		_empty_food(w, e.inventory)
	g.ai["moved"] = w.time - (Groups.MIN_MOVE_DAYS + 1) * Clock.DAY
	Chronicle.day(w, defs)
	if g.pos == old:
		return "the band should have moved camp (land left: %s)" % Groups.land_left(w, defs, g)
	if _events(w, "camp_moved").is_empty():
		return "moving should be recorded"
	if w.structures.has(old_fire):
		return "the old lean-to should be gone"
	var fire = Groups.camp_fire(w, g)
	if fire == null or Vector2i(fire.pos[0], fire.pos[1]) != g.pos + Vector2i(1, 0):
		return "a new lean-to should stand at the new camp"
	for e in Groups.members(w, g):
		if not Places.camp_rect(g).has_point(e.pos) or e.bed == null or not Places.camp_rect(g).has_point(e.bed):
			return "%s should be at the new camp with a bed there (%s, bed %s)" % [e.name, e.pos, e.bed]
	var p := Invariants.check(w, defs)
	print("  camp %s -> %s" % [old, g.pos])
	return "" if p.is_empty() else "%s" % p


## No friendship, no shared home bond in play: Tamsin defends Wren by the group's bond.
func members_defend_the_leader() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var tamsin = _who(w, "Tamsin")
	var hale = _who(w, "Hale")
	_side(w, true)
	hale.pos = Places.area(w, "brackenford").get_center()  # Hale (Wren's friend) out of it
	Tiers.demote(w, defs, hale)
	tamsin.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	tamsin.action = null
	w.opinions[Vector2i(tamsin.id, pc.id)] = 100.0
	for b in Social.bonds_of(w, tamsin.id, "home"):  # not a housemate's coin toss either
		w.bonds.erase(b)
	w._home_cache = {}
	var orrin = _who(w, "Orrin")
	orrin.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos + Vector2i(1, 1))
	orrin.action = null
	Combat.engage(w, defs, orrin, pc)
	var allies := _events(w, "ally_joined").filter(func(e): return e.who[0] == tamsin.id and int(e.data.get("for", -1)) == pc.id)
	if allies.is_empty():
		return "Tamsin should come to Wren's side through the group's bond"
	for e in [pc, tamsin, orrin]:
		Combat.leave_combat(w, e)
	return ""


## A band's member who thinks too little of the leader leaves; one who outstands a leader they
## dislike brings on the band's succession rule (the strongest); the player in a group someone
## else leads can leave it (`lead {do: leave}`, all that is left of the by-hand orders).
func a_despised_leader_is_overthrown() -> String:
	var s := _band_world()
	if s.has("error"):
		return s.error
	var w: World = s.world
	var g = s.band
	var pc := w.pc_entity()
	var lead = Groups.leader(w, g)
	var people := Groups.members(w, g)
	if people.size() < 3:
		return "the band should be three or more for this (it is %d)" % people.size()
	# A member leaving: below LEAVE_BELOW of the leader.
	var quitter = people[people.size() - 1]
	w.opinions[Vector2i(quitter.id, lead.id)] = Groups.LEAVE_BELOW - 5.0
	Groups._membership(w, defs, g)
	if Groups.group_of(w, quitter) != null or _events(w, "left_group").is_empty():
		return "a member thinking that little of the leader leaves"
	if not quitter.ai.has("wandering"):
		return "a band's leaver wanders again"
	people = Groups.members(w, g)
	# The coup: a rival's standing beats the leader's by the margin, and the rival thinks ill of them.
	var rival = people[1]
	for m in people:
		if m != rival:
			w.opinions[Vector2i(m.id, rival.id)] = 80.0
		if m != lead:
			w.opinions[Vector2i(m.id, lead.id)] = 30.0
	w.opinions[Vector2i(rival.id, lead.id)] = -5.0
	var heir = Groups._strongest(w, people.filter(func(e): return e != lead), lead)
	w.time = (w.time / Clock.DAY + 1) * Clock.DAY  # midnight: the daily pass
	Groups.hour(w, defs)
	if Groups.leader(w, g) != heir:
		return "%s should lead now by the band's rule (leads: %s)" % [heir.name, Groups.leader(w, g).name if Groups.leader(w, g) != null else "no one"]
	if not _events(w, "overthrown").any(func(e): return e.who[0] == lead.id and e.who[1] == heir.id):
		return "the coup is recorded"
	if Groups.group_of(w, lead) != g or Groups.leads(w, lead):
		return "the old leader is a member now"
	# The player in a group someone else leads may leave it; its leader may not; nothing else is asked.
	Groups.join(w, defs, pc, g)
	var err := Commands.apply(w, defs, {"type": "lead", "do": "assign", "member": lead.id, "process": "forage_berries"})
	if err == "":
		return "the by-hand orders are gone"
	err = Commands.apply(w, defs, {"type": "lead", "do": "leave"})
	if err != "" or Groups.group_of(w, pc) != null or Places.home_id(w, pc) != "homestead":
		return "the player can leave a group someone else leads, keeping their home: %s" % err
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return "%s" % p
	var story := " ".join(LifeStory.story(w, defs, heir.id))
	if not story.contains("overthrew " + lead.name):
		return "%s's story should tell of the coup: %s" % [heir.name, story]
	return ""


func join_us_settles_a_band() -> String:
	var s := _band_world()
	if s.has("error"):
		return s.error
	var w: World = s.world
	var g = s.band
	var pc := w.pc_entity()
	var lead = Groups.leader(w, g)
	var people := Groups.members(w, g)
	pc.pos = Places.free_beside(w, Places.camp_rect(g), g.pos)
	Sim.run(w, defs, Clock.MINUTE)
	pc.pos = Places.free_beside(w, Rect2i(lead.pos, Vector2i.ONE), pc.pos)
	lead.action = null
	var opts: Array = Requests.options(w, defs, pc, lead).filter(func(o): return o[0] == "join_us")
	if opts.is_empty() or not String(opts[0][1]).contains(g.name):
		return "the band's leader should be offered \"join us\": %s" % [opts]
	w.opinions[Vector2i(lead.id, pc.id)] = Groups.JOIN_OPINION - 10.0
	Commands.apply(w, defs, {"type": "ask", "of": lead.id, "request": "join_us"})
	if g.alive == false or w.events[-1].kind != "reply" or w.events[-1].data.kind != "declined":
		return "a leader thinking little of you declines: %s" % [w.events[-1]]
	w.opinions[Vector2i(lead.id, pc.id)] = Groups.JOIN_OPINION
	var err := Commands.apply(w, defs, {"type": "ask", "of": lead.id, "request": "join_us"})
	if err != "" or w.events[-1].data.get("kind", "") != "agreed":
		return "at %d the band comes in: %s %s" % [int(Groups.JOIN_OPINION), err, w.events[-1]]
	if g.alive:
		return "the band should be no more"
	for e in people:
		if Places.home_id(w, e) != "homestead" or Groups.group_of(w, e) != null:
			return "%s should live at the homestead as a housemate, in no group (home %s)" % [e.name, Places.home_id(w, e)]
	if _events(w, "taken_in").size() < people.size():
		return "settling is recorded for each"
	var p := _run(w, 2)
	print("  %s joined: %s" % [g.name, people.map(func(e): return e.name)])
	return "" if p.is_empty() else "%s" % p


func groups_round_trip_a_save() -> String:
	var dir := ProjectSettings.globalize_path("user://check_groups_tmp")
	var st := Store.new(dir)
	st.wipe()
	var s := _band_world(5)
	if s.has("error"):
		return s.error
	var w: World = s.world
	for e in Groups.members(w, s.band):
		e.needs["food"] = 20.0
		_empty_food(w, e.inventory)
	w.time = (w.time / Clock.DAY) * Clock.DAY + 22 * Clock.HOUR
	Sim.run(w, defs, Clock.HOUR)
	st.save(w, defs, "t")
	var r := st.load_world(defs)
	if r.world == null:
		return "the world should load: %s" % r.error
	var w2: World = r.world
	w2.checks = true
	st.wipe()
	if _form(w) != _form(w2):
		return "a world with groups should save and load exactly"
	var g2 = Groups.groups(w2).filter(func(x): return Groups.kind_of(defs, x).camp)
	if g2.size() != 1 or g2[0].pos != s.band.pos or Groups.members(w2, g2[0]).size() != Groups.members(w, s.band).size():
		return "the band should be the same after a reload"
	var p := Invariants.check(w2, defs)
	if not p.is_empty():
		return "loaded: %s" % p
	for x in [w, w2]:
		var q := _run(x, 8)
		if not q.is_empty():
			return "%s" % q
	return "" if _form(w) == _form(w2) else "groups should go on the same after a reload"


func an_old_world_loads_and_runs() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v11_conditions_owner.json"), defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	w.checks = true
	if not Groups.groups(w).is_empty():
		return "an old world has no groups"
	var p := _run(w, 2)
	if not p.is_empty():
		return "%s" % p
	Skip.begin(w, defs)
	Chronicle.run_days(w, defs, 3)
	p = Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


## 0.79: a world saved with a company (the player leading, Hale with a task and its wage on his
## bond, Tamsin summoned) and an older company long since broken up loads with both gone: the
## bonds and the group entities dropped, everyone at home as before, nobody's word broken.
func an_old_company_is_dissolved_on_load() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var g = Groups._new_group(w, defs, "company", "%s's company" % pc.name, null)
	g.ai["leader"] = pc.id
	Social.form(w, "leader_of", pc.id, g.id, {}, true)
	var hb: Dictionary = Social.form(w, "member_of", hale.id, g.id, {}, true)
	hb.state["task"] = {"process": "forage_berries", "rounds": 2, "due": w.time + Clock.HOUR, "wage": [{"item": "dried_berries", "qty": 3}]}
	Social.form(w, "member_of", tamsin.id, g.id, {}, true)
	tamsin.ai["summon"] = {"to": pc.id, "until": w.time + 12 * Clock.HOUR}
	tamsin.ai["goal"] = "summoned"
	var old = Groups._new_group(w, defs, "company", "An old company", null)
	old.alive = false
	old.died = w.time
	w._home_cache = {}
	var homes := {}
	for e in [pc, hale, tamsin]:
		homes[e.id] = Places.home_id(w, e)
	var regard := Social.opinion(w, hale.id, pc.id)
	var d := Codec.to_dict(w, defs, "t")
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs)
	if r.world == null:
		return "the world should load: %s" % r.error
	var w2: World = r.world
	w2.checks = true
	if w2.entities.has(g.id) or w2.entities.has(old.id):
		return "the companies should be gone, the live one and the old"
	for b in w2.bonds:
		if int(b.b) == g.id or int(b.b) == old.id:
			return "a bond to a company is left: %s" % b
	for e in [pc, hale, tamsin]:
		var e2 = w2.entities[e.id]
		if Places.home_id(w2, e2) != homes[e.id] or Groups.group_of(w2, e2) != null:
			return "%s should keep their home and be in no group (home %s)" % [e.name, Places.home_id(w2, e2)]
	var t2 = w2.entities[tamsin.id]
	if t2.ai.has("summon") or String(t2.ai.get("goal", "")) == "summoned":
		return "the summons should be dropped"
	if Social.opinion(w2, hale.id, pc.id) != regard:
		return "the dropped task breaks nobody's word (regard %s -> %s)" % [regard, Social.opinion(w2, hale.id, pc.id)]
	var p := Invariants.check(w2, defs)
	if not p.is_empty():
		return "loaded: %s" % p
	w2.time = w.time
	p = _run(w2, 3)
	if not p.is_empty():
		return "%s" % p
	if _events(w2, "obligation_broken").any(func(e): return int(e.who[0]) == hale.id):
		return "Hale's task should not come due as a broken word"
	return ""
