extends RefCounted
## Where a new character starts (0.70; the designer: "a new player character picks the village they
## start in ... any map village incl. the homestead, a short card each (people, food, bent,
## dangers); arrive as a newcomer with a bed"). Read only: no draw, nothing written.
##
## `card(world, defs, place)`: what the screen shows of a village, as data:
##   {id, name, n (its people), names (up to NAMES_SHOWN), folk {people id: count}, couples,
##    days (food in its stores, days a head; -1 with nobody there), bent (Bent.folk_words: "farmers
##    and traders", "" when no way of life stands out or none is known yet), dangers [short words],
##    bed ("bed" | "tent" | ""), home (the line's village), empty}
## `cards(world, defs)`: one for every place a new character may start in (Newcomer.start_places:
## the line's village first). `skip_pc`: leave the player character out of the people (the
## new-world screen reads a preview world whose player is a stand-in).
## Dangers, each from what the world already keeps: food short (Sight's own measure, the season's),
## firewood short in the cold, a band camped near or foes at hand (Sight), the Realm's threats
## (Pacts.threats: a band sworn to come back, asking for help), raided in the last RAIDED_DAYS,
## sickness among its people, the land strained by magic (Strain: uneasy or worse), a village that
## turns on casters (Bent: against magic among its ways).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")

const NAMES_SHOWN := 4
const RAIDED_DAYS := 20
const STRAINED_FROM := 0.1        # severity: "uneasy" and worse


static func cards(world, defs, skip_pc := false) -> Array:
	var out := []
	for pid in Lazy.l("res://sim/systems/newcomer.gd").start_places(world, defs):
		out.append(card(world, defs, pid, skip_pc))
	return out


static func _folk(world, pid: String, skip_pc: bool) -> Array:
	return Places.members(world, pid).filter(func(e): return e.kind == "person" and e.alive and not e.ai.has("trader") and not e.ai.has("undead") \
			and not (skip_pc and e.id == world.pc))


static func card(world, defs, pid: String, skip_pc := false) -> Dictionary:
	var Couples = Lazy.l("res://sim/systems/couples.gd")
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var folk := _folk(world, pid, skip_pc)
	var names := []
	var kinds := {}
	var couples := 0
	for e in folk:
		if names.size() < NAMES_SHOWN:
			names.append(String(e.name))
		var k := String(e.people)
		kinds[k] = int(kinds.get(k, 0)) + 1
		var o = Couples._partner_here(world, e, pid)
		if o != null and o.id > e.id and not (skip_pc and o.id == world.pc):
			couples += 1
	var area := Places.area(world, pid)
	var per: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
	var days := -1
	if not folk.is_empty():
		days = floori(Places.food_at(world, defs, area) / (per * float(folk.size())))
	return {"id": pid, "name": Lazy.l("res://sim/systems/villages.gd").name_of(world, pid), "n": folk.size(), "names": names, "folk": kinds,
			"couples": couples, "days": days, "bent": Bent.folk_words(world, defs, pid), "dangers": dangers(world, defs, pid, folk),
			"bed": Lazy.l("res://sim/systems/newcomer.gd").bed_at(world, defs, pid), "home": pid == Lazy.l("res://sim/systems/villages.gd").line_home(world),
			"empty": folk.is_empty()}


static func dangers(world, defs, pid: String, folk: Array) -> Array:
	var out := []
	var Sight = Lazy.l("res://sim/systems/sight.gd")
	if not folk.is_empty():
		for c in Sight.place_cases(world, defs, pid, folk):
			match String(c.k):
				"short_food":
					out.append("food short")
				"short_fuel":
					out.append("firewood short")
				"threat":
					out.append("a band near" if String(c.what) == "band" else "foes at hand")
	for t in Lazy.l("res://sim/systems/pacts.gd").threats(world, pid):
		if String(t).begins_with("a band camped") or String(t).ends_with("bands camped"):
			if not out.has("a band near"):
				out.append("a band near")
		elif not out.has(String(t)):
			out.append(String(t))
	var since: int = world.time - RAIDED_DAYS * Clock.DAY
	for i in range(world.events.size() - 1, -1, -1):
		var ev = world.events[i]
		if int(ev.t) < since:
			break
		if String(ev.kind) == "raided" and String(ev.data.get("from", "")) == pid:
			out.append("raided lately")
			break
	if folk.any(func(e): return not e.conditions.is_empty()):
		out.append("sickness")
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	var sev: float = Strain.severity(world, defs, pid)
	if sev >= STRAINED_FROM:
		out.append("the land is %s" % String(Strain.word(sev)))
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	if Bent.top(world, defs, pid).has("anti_magic"):
		out.append("no friend to magic")
	return out
