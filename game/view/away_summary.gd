extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## "While you were away": what the player's home (0.51: whichever village it is) did since they left it,
## from the event log (the settlement tier records everything the bubble would).

const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const EventText := preload("res://view/event_text.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Defs := preload("res://sim/defs/defs.gd")


## 1.5 (home_again_short; the designer: "This is a bit wordy... Any big things like people joining or leaving the
## village, and then things like traders arriving, births, deaths, partnerships - that's the kind of stuff I want to
## know, not how many times Wenda had lunch"): how long the food lasts; who isn't fine, and nobody who is; then
## the news: what the village's history keeps (systems/history.gd), raids, deaths, what was built that took some
## building, who came to trade, and the herd. The household's chores, meals, and fires aren't told.
const BIG_BUILD := 12.0   # hours' work: a hut, a forge, a well; not a rack or a pen
const NEWS_MOST := 12     # the newest told, the rest counted
const TOLD_ELSEWHERE := ["clash", "died", "exodus", "fight", "plan_dropped", "settled_in"]   # said by the lines below, or no news

static func lines(world, defs, since: int, place := "") -> PackedStringArray:
	if place == "":
		place = Places.home_id(world, world.pc_entity())
	var out := PackedStringArray()
	out.append("You were away %s." % _span(world.time - since))
	if place == "":
		return out
	var members := []
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "person" and id != world.pc and Places.home_id(world, e) == place:
			members.append(e)
	var home := Places.area(world, place)
	if world.structures.any(func(s): return home.has_point(Vector2i(s.pos[0], s.pos[1])) and Places.is_store(defs, s)):   # 0.38: every store at home together
		var fd: Dictionary = Places.food_days(world, defs, place, Raids.per_day_food(defs), true)   # 0.57: less the herd's share
		var days := float(fd.days)
		if days <= 0.0:
			out.append("No food in the stores.")   # 0.94 (the designer: with none at all it said "less than a day")
		else:
			out.append("The stores have food for about %s for everyone." % ("%.0f days" % days if days >= 1.5 else "a day" if days >= 0.75 else "less than a day"))
	for e in members:
		var ails := _ails(defs, e, since) if e.alive else []
		if not ails.is_empty():
			out.append("%s isn't well: %s." % [e.name, Words.and_list(ails)])
	var told := raid_lines(world, defs, since, place)   # 1.2 (away_raids_told): raids and war parties, and who died in them
	for l in told.lines:
		out.append(l)
	var news := []   # [t, words]
	for e in members:
		if not e.alive and int(e.died) >= since and not told.dead.has(int(e.id)):
			news.append([int(e.died), "%s died of %s." % [e.name, EventText.died_of_who(world, defs, e)]])   # 1.2 (wounds_by): who dealt the wounds
	if place == String(preload("res://sim/systems/villages.gd").line_home(world)):
		for ev in world.homestead_history:
			if int(ev.t) < since or String(ev.kind) in TOLD_ELSEWHERE or (not ev.who.is_empty() and int(ev.who[0]) == world.pc):
				continue   # (nor what the player did themself)
			if String(ev.kind) == "bond_formed" and ev.who.size() > 1:
				var two: Array = ev.who.slice(0, 2).map(func(i): return world.entities[int(i)].name if world.entities.has(int(i)) else "Someone")
				news.append([int(ev.t), "%s are partners now." % Words.and_list(two)])
				continue
			news.append([int(ev.t), EventText.told(ev, world, defs)])
	var built := {}
	var came := []
	var herd := {}   # [what became of them, kind]: how many
	for ev in world.events:
		if int(ev.t) < since:
			continue
		match String(ev.kind):
			"exodus":   # 0.52: a group that left home while you were away
				if String(ev.data.get("place", "")) == place:
					news.append([int(ev.t), EventText.told(ev, world, defs)])
			"raided":   # (a thief's or a band's haul from home)
				if String(ev.data.get("from", "")) == place:
					news.append([int(ev.t), EventText.told(ev, world, defs)])
			"built":
				var d: Dictionary = defs.get_def("structures", String(ev.data.get("type", "")))
				if float(d.get("build", {}).get("labour_hours", 0.0)) >= BIG_BUILD and members.any(func(m): return ev.who.has(m.id)):
					built[String(d.label).to_lower()] = int(built.get(String(d.label).to_lower(), 0)) + 1
			"trader_at":
				if String(ev.data.get("place", "")) == place and not String(ev.data.get("home", "")) in came:
					came.append(String(ev.data.get("home", "far away")))
			"round_called":
				if String(ev.data.get("to", "")) == place and not Places.label(world, String(ev.data.get("from", ""))) in came:
					came.append(Places.label(world, String(ev.data.get("from", ""))))
			"born_animal", "strayed", "livestock_killed", "livestock_starved":
				if String(ev.data.get("place", "")) == place:
					var k := [HERD[String(ev.kind)], String(ev.data.get("animal", ""))]
					herd[k] = int(herd.get(k, 0)) + 1
	news.sort_custom(func(a, b): return int(a[0]) < int(b[0]))
	for n in news.slice(maxi(0, news.size() - NEWS_MOST)):
		if String(n[1]) != "":
			out.append(n[1])
	if news.size() > NEWS_MOST:
		out.append("And %d more before that, in the history." % (news.size() - NEWS_MOST))
	if not built.is_empty():
		out.append("Built: %s." % Words.and_list(built.keys().map(func(l): return _count(String(l), int(built[l])))))
	if not came.is_empty():
		out.append("Traders came from %s." % Words.and_list(came))
	for fate in HERD.values():
		var bits := []
		var n := 0
		for k in herd:
			if k[0] == fate:
				bits.append(_count(_beast_word(defs, k[1], fate == HERD.born_animal), int(herd[k])))
				n += int(herd[k])
		if not bits.is_empty():
			out.append("%s %s." % [_cap(Words.and_list(bits)), fate.replace("were", "was") if n == 1 else fate])
	return out


## What became of the herd's beasts, by event.
const HERD := {"born_animal": "were born", "strayed": "strayed and were lost", "livestock_killed": "were killed", "livestock_starved": "starved for want of feed"}


## A beast's word: the young's own for one just born ("lamb").
static func _beast_word(defs, kind: String, young: bool) -> String:
	var d: Dictionary = defs.get_def("animals", kind)
	return String(d.get("livestock", {}).get("young_label", d.label) if young else d.label).to_lower()


## "a forge", "two huts".
static func _count(label: String, n: int) -> String:
	if n == 1:
		return ("an " if label.left(1) in "aeiou" else "a ") + label
	var words := label.split(" ")
	words[words.size() - 1] = "sheep" if words[words.size() - 1] == "sheep" else Defs.plural_word(words[words.size() - 1])
	return "%s %s" % [_number(n), " ".join(words)]


## What is wrong with them, worst first ([] when they are well enough): a need past its first stage (hungry before a
## meal is nothing), an illness, an injury got since `since` (a lost eye is for life, and old news), a bad spell.
static func _ails(defs, e, since: int) -> Array:
	var out := []
	for id in defs.ids("needs"):
		var stages: Array = defs.get_def("needs", id).get("stages", [])
		var s: Dictionary = Needs.stage_of(defs, e, id)
		if not s.is_empty() and String(s.id) != String(stages[0].id):
			out.append(String(s.get("label", "")).to_lower())
	for c in e.conditions:
		out.append(EventText.disease_label(defs, String(c.id)).to_lower())
	for i in e.injuries:
		if int(i.get("since", 0)) >= since:
			out.append(_count(String(defs.get_def("injuries", String(i.id)).get("label", i.id)).to_lower(), 1))
	if e.in_break:
		out.append("a bad spell")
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


static func _span(seconds: int) -> String:
	var d := seconds / Clock.DAY
	var h := (seconds % Clock.DAY) / Clock.HOUR
	if d == 0:
		return "%d hour%s" % [h, "" if h == 1 else "s"]   # (0.99.1: "1 hours")
	return "%d day%s%s" % [d, "" if d == 1 else "s", "" if h == 0 else " and %d hour%s" % [h, "" if h == 1 else "s"]]
