extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## "While you were away": what the player's home (0.51: whichever village it is) did since they left it,
## from the event log (the settlement tier records everything the bubble would).

const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const EventText := preload("res://view/event_text.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Defs := preload("res://sim/defs/defs.gd")


static func lines(world, defs, since: int, place := "") -> PackedStringArray:
	if place == "":
		place = Places.home_id(world, world.pc_entity())
	var out := PackedStringArray()
	var away: int = world.time - since
	out.append("You were away %s." % _span(away))
	var home := Places.area(world, place)
	var members := []
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "person" and id != world.pc and place != "" and Places.home_id(world, e) == place:
			members.append(e)
	var fires := []
	var store = null
	for s in world.structures:
		if home.has_point(Vector2i(s.pos[0], s.pos[1])):
			if defs.get_def("structures", s.type).has("burns"):
				fires.append(s.id)
			if Places.is_store(defs, s) and store == null:
				store = s
	var fire_out := 0
	var raids := []
	var herd := []   # home's animals: births, strays, kills, starvation (slice 5)
	var rotted := {}
	var per := {}
	for e in members:
		per[e.id] = {"meals": 0, "fires": 0, "made": {}, "worst": "", "broke": false, "died": "", "built": [],
				"tended": {}, "sowed": {}, "cared": 0, "fed": 0, "taught": {}, "supplied": 0}
	var told := raid_lines(world, defs, since, place)   # 1.2 (away_raids_told): raids and war parties, and who died in them
	for ev in world.events:
		if ev.t < since:
			continue
		match ev.kind:
			"fire_out":
				if ev.who[0] in fires:
					fire_out += 1
				continue
			"raided":
				if place != "" and ev.data.get("from", "") == place:
					raids.append(ev)
				continue
			"exodus":   # 0.52: a group that left home while you were away
				if place != "" and String(ev.data.get("place", "")) == place:
					raids.append(ev)   # (told with the raids: a sentence each, after the household's lines)
				continue
			"born_animal", "strayed", "livestock_killed", "livestock_starved":
				if place != "" and ev.data.get("place", "") == place:
					herd.append(ev)
				continue
			"rotted":
				if store != null and ev.who[0] == store.id or per.has(ev.who[0]):
					rotted[ev.data.item] = rotted.get(ev.data.item, 0) + int(ev.data.qty)
				continue
		if ev.who.is_empty() or not per.has(ev.who[0]):
			continue
		var p: Dictionary = per[ev.who[0]]
		match ev.kind:
			"satisfied":
				if ev.data.has("used"):
					p.meals += 1
			"fed_fire":
				p.fires += 1
			"made":
				for k in ev.data.made:
					p.made[k] = p.made.get(k, 0) + int(ev.data.made[k])
			"need_stage":
				if ev.data.get("worse", false):
					p.worst = ev.data.stage
			"break_started":
				p.broke = true
			"died":
				p.died = ev.data.cause
			"built":
				p.built.append(ev.data.type)
			# 0.38 playtest ("all my house mates are 'kept to themselves'... I'm pretty
			# sure they're doing stuff"): the chores the card didn't count.
			"tended":
				p.tended[int(ev.data.get("field", -1))] = true
			"sowed":
				p.sowed[int(ev.data.get("field", -1))] = true
			"cared_animal":
				p.cared += 1
			"fed_animal":
				p.fed += 1
			"taught":
				if ev.who.size() > 1 and world.entities.has(int(ev.who[1])):
					p.taught[world.entities[int(ev.who[1])].name] = true
			"delivered":
				p.supplied += 1
	for e in members:
		var p: Dictionary = per[e.id]
		if p.died != "" and told.dead.has(int(e.id)):
			continue   # (1.2: said with the raid they fell in)
		if p.died != "":
			out.append("%s died of %s." % [e.name, EventText.died_of_who(world, defs, e) if not e.alive else EventText.died_of(defs, p.died)])   # 1.2 (wounds_by): who dealt the wounds
			continue
		if not e.alive:
			continue  # 0.28 (playtest: "Tamsin kept to themselves": Tamsin was dead): died before this stretch; said then
		var did := PackedStringArray()
		if p.meals > 0:
			did.append("ate %d time%s" % [p.meals, "" if p.meals == 1 else "s"])
		if p.fires > 0:
			did.append("kept the fire going")
		for k in p.made:
			did.append("brought in %s" % defs.count_words(String(k), int(p.made[k])))
		var built := {}   # 0.60 (playtest: "finished the young berry bush, finished the young berry bush"): one phrase a kind
		for t in p.built:
			built[t] = int(built.get(t, 0)) + 1
		for t in built:
			did.append(_finished(String(defs.get_def("structures", t).label).to_lower(), int(built[t])))
		if not p.sowed.is_empty():
			did.append("sowed %s" % _fields(p.sowed.size()))
		if not p.tended.is_empty():
			did.append("tended %s" % _fields(p.tended.size()))
		if p.cared > 0 or p.fed > 0:
			did.append(("cared for and fed the animals" if p.cared > 0 and p.fed > 0 else "cared for the animals" if p.cared > 0 else "fed the animals"))
		if p.supplied > 0:
			did.append("brought materials to a building")
		if not p.taught.is_empty():
			did.append("gave %s a lesson" % Words.and_list(p.taught.keys()))
		if p.broke:
			did.append("had a bad spell")
		var now := Needs.worst(defs, e)
		var state := "Fine now." if now.is_empty() else "Now %s." % String(now[1].get("label", "")).to_lower()
		out.append("%s %s. %s" % [e.name, Words.and_list(did) if not did.is_empty() else "kept to themselves", state])
	for l in told.lines:
		out.append(l)
	for ev in raids:
		out.append(EventText.told(ev, world, defs))
	for ev in herd:
		out.append(EventText.told(ev, world, defs))
	if fire_out > 0:
		out.append("The fire went out %s." % ("once" if fire_out == 1 else "%d times" % fire_out))
	if not rotted.is_empty():
		var bits := PackedStringArray()
		for k in rotted:
			bits.append(defs.count_words(String(k), int(rotted[k])))
		out.append("Spoiled: %s." % Words.and_list(bits))
	if store != null:   # 0.38: every store at home together (it read the first only)
		var fd: Dictionary = Places.food_days(world, defs, place, Raids.per_day_food(defs), true)   # 0.57: less the herd's share
		var days := float(fd.days)
		if days <= 0.0:
			out.append("No food in the stores.")   # 0.94 (the designer: with none at all it said "less than a day")
		else:
			out.append("The stores have food for about %s for everyone." % ("%.0f days" % days if days >= 1.5 else "a day" if days >= 0.75 else "less than a day"))
	return out


## 1.2 (away_raids_told; the designer: "The 'while you were away' / welcome-home card tells of raids and
## war parties and who died in them: 'Isolation raided Broadham. Mabel and one of Broadham's villagers
## died.'"): a line or two for each war party `place` sent, and each raid on it, since `since`.
## A war party is its `war_party` event, and its fight, when it was decided by the numbers (a skipped or
## caught-up day: Forays.go), the `clash` at the place it went against with its people; a raid on home
## is a `clash` at home. Who died: the party's or home's people who died at the fight (by name), and
## the other side's dead as a number ("one of Broadham's villagers", "two of the raiders"). A war party
## out in the live world (no clash yet) says it went, and names any of it who have died since.
## {lines: [String], dead: {id: true} (named here, so the household's lines leave them out)}.
static func raid_lines(world, defs, since: int, place: String) -> Dictionary:
	var out := {"lines": [], "dead": {}}
	if place == "":
		return out
	var home := Places.mid(world, place)
	var parties := []   # [war_party event, clash event or {}]
	for ev in world.events:
		if int(ev.t) < since:
			continue
		var k := String(ev.kind)
		if k == "war_party" and String(ev.data.get("place", "")) == place:
			parties.append([ev, {}])
		elif k == "clash":
			var at := String(ev.data.get("place", ""))
			var claimed := false
			for pr in parties:
				if (pr[1] as Dictionary).is_empty() and String(pr[0].data.get("target", "")) == at and int(ev.t) - int(pr[0].t) <= Clock.DAY \
						and not ev.who.is_empty() and (pr[0].who as Array).has(int(ev.who[0])):
					pr[1] = ev
					claimed = true
					break
			if not claimed and at == place:
				var bits := []
				var held := bool(ev.data.get("held", true))
				var by := String(ev.data.get("by", ""))
				var line := ("%s fought off a raid%s." % [_cap(home), (" by " + by) if by != "" else ""]) if held \
						else ("%s raided %s." % [_cap(by) if by != "" else "Raiders", home])
				for id in _fallen(world, place, int(ev.t)):
					bits.append(world.entities[id].name)
					out.dead[id] = true
				var theirs := int(ev.data.get("raid_dead", 0))
				if theirs > 0:
					bits.append("%s of the raiders" % _number(theirs))
				if not bits.is_empty():
					line += " %s died." % _cap(Words.and_list(bits))
				out.lines.append(line)
	for pr in parties:
		var wp: Dictionary = pr[0]
		var cl: Dictionary = pr[1]
		var target := Places.mid(world, String(wp.data.get("target", "")))
		var bits := []
		for id in wp.who:
			var m = world.entities.get(int(id))
			if m != null and not m.alive and m.kind == "person" and int(m.died) >= int(wp.t) and String(m.cause) != "away":
				bits.append(String(m.name))
				out.dead[int(id)] = true
		var line := ""
		if cl.is_empty():
			line = "%s sent a war party against %s." % [_cap(home), target]
		else:
			line = ("%s's war party was beaten off at %s." % [_cap(home), target]) if bool(cl.data.get("held", true)) else ("%s raided %s." % [_cap(home), target])
			var theirs := int(cl.data.get("def_dead", 0))
			if theirs > 0:
				bits.append("%s of %s's villagers" % [_number(theirs), target])
		if not bits.is_empty():
			line += " %s died." % _cap(Words.and_list(bits))
		out.lines.append(line)
	return out


## The people of `place` who died of wounds at the moment `t` (a fight decided by the numbers).
static func _fallen(world, place: String, t: int) -> Array:
	var out := []
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "person" and not e.alive and int(e.died) == t and String(e.cause) == "wounds" and Places.home_id(world, e) == place:
			out.append(int(id))
	return out


static func _number(n: int) -> String:
	return ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"][n] if n <= 10 else str(n)


static func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s


## "finished the drying rack", "finished 2 young berry bushes".
static func _finished(label: String, n: int) -> String:
	if n == 1:
		return "finished the %s" % label
	var words := label.split(" ")
	words[words.size() - 1] = Defs.plural_word(words[words.size() - 1])
	return "finished %d %s" % [n, " ".join(words)]


static func _fields(n: int) -> String:
	return "the field" if n == 1 else "%d fields" % n


static func _span(seconds: int) -> String:
	var d := seconds / Clock.DAY
	var h := (seconds % Clock.DAY) / Clock.HOUR
	if d == 0:
		return "%d hour%s" % [h, "" if h == 1 else "s"]   # (0.99.1: "1 hours")
	return "%d day%s%s" % [d, "" if d == 1 else "s", "" if h == 0 else " and %d hour%s" % [h, "" if h == 1 else "s"]]
