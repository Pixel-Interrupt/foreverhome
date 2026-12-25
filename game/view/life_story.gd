extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## A person's life, told from the events they took part in. Pure functions over the world
## (nothing here changes it), so the same world always tells the same story. Warm and
## plain: past lives are celebrated, and an inglorious death is fine.

const Clock := preload("res://sim/core/clock.gd")
const EventText := preload("res://view/event_text.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const LegacyText := preload("res://view/legacy_text.gd")   # 0.98: a life's mark


## The story of one person as a few sentences, oldest first, ending with how they died
## (or that they are still here).
static func story(world, defs, entity_id: int) -> PackedStringArray:
	return _told(world, defs, entity_id)[0]


## 0.82 UI (the designer: "break it into sections"): the same story in its parts, each
## [title, PackedStringArray of sentences], empty parts left out, in the story's order.
## 0.91: `merge` (the default), the lands left behind are told too (`_merged`).
static func sections(world, defs, entity_id: int, merge := true) -> Array:
	var told := _told(world, defs, entity_id)
	var out_lines: PackedStringArray = told[0]
	var marks: Array = told[1]
	var secs := []
	for i in marks.size():
		var from: int = marks[i][0]
		var to: int = marks[i + 1][0] if i + 1 < marks.size() else out_lines.size()
		if to > from:
			secs.append([String(marks[i][1]), out_lines.slice(from, to)])
	return _merged(world, defs, entity_id, secs, bool(told[2])) if merge else secs


## 0.91: whether `id`'s story here opens only with their being here when it began (they came from another land).
static func fell_back(world, defs, id: int) -> bool:
	return bool(_told(world, defs, id)[2])


## 0.91: "Yara crossed into Broadwold on ..." for a story that began on another land: the day the land
## before it was left (the newest other land's `t`), or "" when there is no other land.
static func crossing_line(world, defs, name: String) -> String:
	var olds: Array = Lazy.l("res://sim/systems/lands.gd").other_lands(world)
	if olds.is_empty():
		return ""
	var land: String = Lazy.l("res://sim/systems/atlas.gd").map_name(world.atlas, String(world.cell))
	return "%s crossed into %s on %s." % [name, land if land != "" else "this land", Clock.describe(int(olds[0][1].get("t", world.time)), defs.config.calendar)]


## 0.91 (the designer: "the player's story leaves out Hearthfold entirely"): a story is told from this
## land's event log, and the land the player founded Hearthfold in was another (left for a new land
## since: its log is in that land's file, which a screen here never reads). Each land left keeps the
## player's story as it stood when they left it (`mine` on its digest: view/lands_digest.gd), so the
## player's story is those, oldest land first, each sentence "In <land>, ...", then this land's; the
## opening this land gave them when it never saw them begin ("was living nearby when...") is
## "crossed into <land> on <day>" instead. A sentence the same in both is told once. View only.
static func _merged(world, defs, id: int, secs: Array, fell_back: bool) -> Array:
	var Lands = Lazy.l("res://sim/systems/lands.gd")
	var olds: Array = Lands.other_lands(world)
	olds.reverse()   # (oldest left first)
	var told := []
	for x in olds:
		var dg: Dictionary = x[1]
		if int(dg.get("pc", -1)) == id and dg.get("mine", []) is Array and not (dg.get("mine", []) as Array).is_empty():
			told.append(dg)
	if told.is_empty():
		return secs
	var e = world.entities.get(id)
	var name: String = e.name if e != null else "They"
	var here := {}
	for sec in secs:
		for l in sec[1]:
			here[String(l)] = true
	if fell_back and not secs.is_empty() and String(secs[0][0]) == "How it began" and not (secs[0][1] as PackedStringArray).is_empty():
		var lines: PackedStringArray = secs[0][1]
		lines[0] = crossing_line(world, defs, name)
		secs[0][1] = lines
	var by := {}
	var order := []
	for dg in told:
		var land := String(dg.get("name", "another land"))
		for sec in dg.mine:
			var title := String(sec[0])
			if not by.has(title):
				by[title] = PackedStringArray()
				order.append(title)
			for l in sec[1]:
				var line := String(l)
				if here.has(line):
					continue
				by[title].append("In %s, %s" % [land, line if line.begins_with(name) else line.left(1).to_lower() + line.substr(1)])
	var out := []
	var used := {}
	for sec in secs:
		var title := String(sec[0])
		var lines := PackedStringArray()
		if by.has(title):
			lines.append_array(by[title])
			used[title] = true
		lines.append_array(sec[1])
		out.append([title, lines])
	for title in order:   # (a part this land has nothing for, in its place in the story)
		if not used.has(title):
			out.append([title, by[title]])
	out.sort_custom(func(a, b): return PARTS.find(String(a[0])) < PARTS.find(String(b[0])))
	return out


## The story's parts, in order (_told's marks).
const PARTS := ["How it began", "Their mark", "What they lived for", "Ties", "Learning", "Work", "Hard times", "Fights", "Deeds", "The end", "Now"]


## [the sentences, the marks: [index of a part's first sentence, its title]].
static func _told(world, defs, entity_id: int) -> Array:
	var out := PackedStringArray()
	var marks := [[0, "How it began"]]
	var e = world.entities.get(entity_id)
	if e == null:
		out.append("Someone long gone; nothing more is remembered of them.")
		return [out, marks, false]
	var cal: Dictionary = defs.config.calendar
	var name: String = e.name
	var evs := events_of(world, entity_id)
	var fell_back := false   # 0.91: the opening says only that they were here when it began (`_merged`)

	# How they came to be here.
	var founded := _first(evs, "founded")
	var called := name + _people_words(defs, e)   # the peoples: "Mog, an orc, was of Eastmere..."
	if _first(evs, "arrived").size() > 0:
		var joined_ev := _first(evs, "joined")   # 0.97: the start village joined like anywhere else, not founded
		var then := ""
		if founded.size() > 0:
			then = ", and founded %s" % EventText._founded_name(world, founded)
		elif joined_ev.size() > 0:
			then = ", and was taken in at %s" % _where(world, String(joined_ev.data.get("place", "")))
		out.append("%s came to a strange land with almost nothing%s." % [called, then])
	elif founded.size() > 0:
		out.append("%s founded %s." % [called, EventText._founded_name(world, founded)])
	elif e.born > _founded_at(world):
		out.append("%s was born on %s." % [called, Clock.describe(e.born, cal)])
	elif _came(world, defs, evs, entity_id) != "":
		# 0.45 (playtest: "Perrin joined and immediately left the homestead in his story"): someone who
		# came after the homestead began is told by how they came, not as one who was always there.
		out.append("%s %s." % [called, _came(world, defs, evs, entity_id)])
	else:
		var homes := _home_names(world, entity_id)
		fell_back = true
		if homes.is_empty():
			out.append("%s was living nearby when %s began." % [called, _first_village(world)])
		else:
			out.append("%s was of %s when %s began." % [called, _join(homes), _first_village(world)])

	# Ties: formed and ended, with the bonds that were simply always there.
	var friends := PackedStringArray()
	var worked_for := PackedStringArray()
	var employed := PackedStringArray()
	var ended := PackedStringArray()
	var partners := PackedStringArray()   # 0.31
	var pupils := PackedStringArray()
	for ev in evs:
		if ev.kind == "taught" and int(ev.who[0]) == entity_id and ev.who.size() > 1:
			_add(pupils, _name(world, int(ev.who[1])))
		if ev.kind == "bond_formed":
			var other := _other(ev, entity_id)
			match ev.data.get("type", ""):
				"partner":
					_add(partners, _name(world, other))
				"friend":
					_add(friends, _name(world, other))
				"employer":
					if int(ev.who[0]) == entity_id:
						_add(employed, _name(world, other))
					else:
						_add(worked_for, _name(world, other))
		elif ev.kind == "bond_ended":
			var other := _other(ev, entity_id)
			var label: String = defs.get_def("bonds", ev.data.get("type", "")).get("label", "a bond").to_lower()
			_add(ended, "%s with %s" % ["the friendship" if label == "friend" else label, _name(world, other)])
	for b in world.bonds:  # ties from before the world's memory (the map's cast)
		if b.type != "friend" or (b.a != entity_id and b.b != entity_id):
			continue
		var o: int = b.b if b.a == entity_id else b.a
		var oe = world.entities.get(o)
		if oe != null and oe.kind == "person":
			_add(friends, oe.name)
	# 0.98 (legacy_story): their mark, the impact of a life, biggest first (view/legacy_text.gd)
	marks.append([out.size(), "Their mark"])
	out.append_array(LegacyText.lines(world, defs, entity_id))
	marks.append([out.size(), "What they lived for"])
	for ev in evs:   # 0.31+: what they lived for, reached
		if ev.kind == "achieved" and int(ev.who[0]) == entity_id:
			out.append(EventText.sentence(ev, world, defs))
	marks.append([out.size(), "Ties"])
	if not partners.is_empty():
		out.append("%s and %s were partners." % [name, _join(partners)])
	if not pupils.is_empty():
		out.append("%s taught %s what they knew." % [name, _join(pupils)])
	if not friends.is_empty():
		out.append("%s counted %s %s." % [name, _join(friends), "a friend" if friends.size() == 1 else "as friends"])
	if not worked_for.is_empty():
		out.append("%s worked for %s." % [name, _join(worked_for)])
	if not employed.is_empty():
		out.append("%s gave work to %s." % [name, _join(employed)])
	if not ended.is_empty():
		out.append("%s came to an end." % _cap(_join(ended)))

	# Groups (slice 6): founded, banded, joined, led, left; overthrown or overthrowing.
	var led := PackedStringArray()
	var joined := PackedStringArray()
	var quit := PackedStringArray()
	var coups := PackedStringArray()
	for ev in evs:
		var gname: String = EventText._group(world, ev.data) if ev.kind in ["band_formed", "founded_group", "joined_group", "left_group", "expelled", "overthrown", "new_leader", "disbanded"] else ""
		match ev.kind:
			"founded_group":
				if int(ev.who[0]) == entity_id:
					_add(led, "founded %s" % gname)
			"band_formed":
				_add(led if int(ev.who[0]) == entity_id else joined, ("led %s" if int(ev.who[0]) == entity_id else "banded together in %s") % gname)
			"joined_group":
				_add(joined, "joined %s" % gname)
			"new_leader":
				if int(ev.who[0]) == entity_id:
					_add(led, "came to lead %s" % gname)
			"left_group":
				_add(quit, "left %s" % gname)
			"expelled":
				if ev.who.size() > 1 and int(ev.who[1]) == entity_id:
					_add(quit, "was turned out of %s" % gname)
			"overthrown":
				if int(ev.who[0]) == entity_id:
					_add(coups, "was overthrown as leader of %s" % gname)
				elif ev.who.size() > 1 and int(ev.who[1]) == entity_id:
					_add(coups, "overthrew %s to lead %s" % [_name(world, ev.who[0]), gname])
	var ties := PackedStringArray()
	for part in [led, joined, quit, coups]:
		for s in part:
			_add(ties, s)
	if not ties.is_empty():
		out.append("%s %s." % [name, _join(ties)])

	# Skills learned and buildings built.
	marks.append([out.size(), "Learning"])
	var skills := PackedStringArray()
	# 0.42.1 (playtest: "It lists every single spell learned, just say 'Wren learned magic from
	# Maud, and <num> spells'"): spells are counted by who taught them, not named one by one.
	var spells_from := {}   # teacher's name ("" = worked out alone) -> spells learned
	var spell_order := []
	for ev in evs:
		if ev.kind == "learned" and int(ev.who[0]) == entity_id:
			var teacher := _name(world, ev.who[1]) if ev.who.size() > 1 else "someone"
			_add(skills, "%s from %s" % [defs.get_def("skills", ev.data.get("skill", "")).get("label", "a skill").to_lower(), teacher])
		elif ev.kind == "learned_spell" and int(ev.who[0]) == entity_id:  # magic (slice 4)
			var from := "" if ev.data.get("experiment", false) or ev.who.size() < 2 else _name(world, ev.who[1])
			if not spells_from.has(from):
				spell_order.append(from)
			spells_from[from] = int(spells_from.get(from, 0)) + 1
	for from in spell_order:
		var n: int = spells_from[from]
		var what := "a spell" if n == 1 else "%d spells" % n
		var magic_from := "%s from %s" % [String(defs.get_def("skills", "magic").get("label", "magic")).to_lower(), from]
		var at := skills.find(magic_from) if from != "" else -1
		if at >= 0:
			skills[at] = "%s and %s from %s" % [String(defs.get_def("skills", "magic").get("label", "magic")).to_lower(), what, from]   # "magic and 7 spells from Maud"
		else:
			_add(skills, ("%s, worked out alone" % what) if from == "" else ("%s from %s" % [what, from]))
	if not skills.is_empty():
		out.append("%s learned %s." % [name, _join(skills)])
	var taught := PackedStringArray()
	for ev in evs:
		if ev.kind in ["learned", "learned_spell"] and ev.who.size() > 1 and int(ev.who[1]) == entity_id:
			_add(taught, _name(world, ev.who[0]))
	if not taught.is_empty():
		out.append("%s taught %s." % [name, _join(taught)])
	# Spells cast, and the price still being paid for knowing them.
	var casts := {}
	for ev in evs:
		if ev.kind == "cast" and int(ev.who[0]) == entity_id:
			var label: String = EventText.spell_label(defs, String(ev.data.get("spell", ""))).to_lower()
			casts[label] = int(casts.get(label, 0)) + 1
	if not casts.is_empty():
		var parts := PackedStringArray()
		var keys := casts.keys()
		keys.sort_custom(func(a, b): return casts[a] > casts[b] or (casts[a] == casts[b] and a < b))
		for k in keys:
			parts.append("%s %s" % [k, _times(casts[k])])
		out.append("%s cast %s." % [name, _join(parts)])
	# magic2: spells tried for and not won (the price paid anyway); hurts knitted and borne.
	var failed := 0
	var knit_for := PackedStringArray()
	var knit_by := PackedStringArray()
	for ev in evs:
		if ev.kind == "experiment_failed" and int(ev.who[0]) == entity_id:
			failed += 1
		elif ev.kind == "knitted" and ev.who.size() > 1:
			var hurt: String = EventText.injury_label(defs, String(ev.data.get("injury", ""))).to_lower()
			if int(ev.who[1]) == entity_id:
				_add(knit_for, "%s's %s" % [_name(world, ev.who[0]), hurt])
			elif int(ev.who[0]) == entity_id:
				_add(knit_by, "%s knitted by %s" % [EventText._an(hurt), _name(world, ev.who[1])])
	if failed > 0:
		out.append("%s tried to work out a spell alone and failed %s, and paid for it every time." % [name, _times(failed)])
	if not knit_for.is_empty():
		out.append("%s knitted %s, and bore each hurt a while." % [name, _join(knit_for)])
	if not knit_by.is_empty():
		out.append("%s had %s." % [name, _join(knit_by)])
	# Dark magic (slice 6): what they made others pay, what was drawn from them (by whom, they
	# never knew), what they saw, and who they came to suspect.
	var dark := 0
	var drained := 0
	var saw := 0
	var suspected := PackedStringArray()
	for ev in evs:
		if int(ev.who[0]) != entity_id:
			continue
		match ev.kind:
			"cast":
				if ev.data.has("from"):
					dark += 1
			"drained":
				drained += 1
			"witnessed_dark":
				saw += 1
			"suspects":
				if ev.who.size() > 1:
					_add(suspected, _name(world, ev.who[1]))
	if dark > 0:
		out.append("%s made others pay for it %s." % [name, _times(dark)])
	if drained > 0:
		out.append("%s was drained by something unseen %s." % [name, _times(drained)])
	if saw > 0:
		out.append("%s saw the hollow art used %s." % [name, _times(saw)])
	if not suspected.is_empty():
		out.append("%s came to suspect %s." % [name, _join(suspected)])
	if not e.spells.is_empty() and e.alive:
		out.append("%s knows %s, and pays for %s every day." % [name, "a spell" if e.spells.size() == 1 else "%d spells" % e.spells.size(), "it" if e.spells.size() == 1 else "them"])
	marks.append([out.size(), "Work"])
	var built := {}
	var planted := {}   # 0.99 (flora_not_built; designer 2026-12-22: "its own line"): trees and bushes are planted, not built
	var sang := 0
	for ev in evs:
		if ev.kind == "built":
			var d: Dictionary = defs.get_def("structures", ev.data.get("type", ""))
			var label: String = d.get("label", "building").to_lower()
			if d.has("grows"):
				label = label.trim_prefix("young ")
				planted[label] = int(planted.get(label, 0)) + 1
			else:
				built[label] = int(built.get(label, 0)) + 1
		elif ev.kind == "sang_stump":
			sang += 1
	if not built.is_empty():
		out.append("%s built %s." % [name, _counted(built, 99, true)])
	if not planted.is_empty():
		out.append("%s planted %s." % [name, _counted(planted, 99, true)])
	if sang > 0:
		out.append("%s sang %s green from %s." % [name, "a tree" if sang == 1 else "%s trees" % _count_word(sang), "its stump" if sang == 1 else "their stumps"])

	var laid := PackedStringArray()   # 0.45: the dead they saw to (sim/systems/graves.gd)
	for ev in evs:
		if ev.kind == "buried" and ev.who.size() > 1 and int(ev.who[0]) == entity_id:
			_add(laid, _name(world, ev.who[1]))
	if not laid.is_empty():
		out.append("%s laid %s to rest." % [name, _join(laid)])

	# Work: what their hands made.
	var made := {}
	var rounds := 0
	for ev in evs:
		if ev.kind == "made":
			rounds += 1
			for k in ev.data.get("made", {}):
				var label: String = defs.get_def("items", k).get("label", k).to_lower()
				made[label] = int(made.get(label, 0)) + int(ev.data.made[k])
	if not made.is_empty():
		out.append("%s's hands made %s." % [name, _counted(made, 3)])

	# Word kept and broken.
	var kept := 0
	var broke := 0
	for ev in evs:
		if int(ev.who[0]) != entity_id:
			continue
		if ev.kind == "kept_word":
			kept += 1
		elif ev.kind == "obligation_broken":
			broke += 1
	if kept > 0 and broke == 0:
		out.append("%s kept their word%s." % [name, ", every time it was asked" if kept > 1 else " when it was asked"])
	elif kept > 0:
		out.append("%s kept their word %s and let someone down %s." % [name, _times(kept), _times(broke)])
	elif broke > 0:
		out.append("%s let someone down %s." % [name, _times(broke)])

	# Hard times.
	marks.append([out.size(), "Hard times"])
	var breaks := 0
	var whys := PackedStringArray()
	for ev in evs:
		if ev.kind == "break_started":
			breaks += 1
			_add(whys, String(ev.data.get("why", "")))
	if breaks > 0:
		out.append("%s broke down %s%s, and came back each time." % [name, _times(breaks),
				" (%s)" % _join(whys) if not whys.is_empty() else ""])

	# Fights (slice 3): what they killed and hunted, the wounds they took, when they ran.
	marks.append([out.size(), "Fights"])
	var killed := {}
	var slain := PackedStringArray()   # 0.91: the people they killed, by name, in order (beasts are counted in `killed`)
	var hunted := {}
	var wounds := PackedStringArray()
	var ran := 0
	# 0.42.1 (playtest: "Wren killed 5 wolves. Wren hunted 5 wolves"): a beast that was hunted is
	# told once, as hunted; "killed" keeps people, and beasts that weren't hunted.
	var hunted_ids := {}
	for ev in evs:
		if ev.kind == "hunted" and int(ev.who[0]) == entity_id and ev.who.size() > 1:
			hunted_ids[int(ev.who[1])] = true
	for ev in evs:
		if int(ev.who[0]) != entity_id:
			continue
		match ev.kind:
			"killed":
				if ev.who.size() > 1 and hunted_ids.has(int(ev.who[1])):
					continue
				var label := _victim_label(world, defs, ev.data)
				if _victim_is_person(world, ev.data):
					slain.append(label)
				else:
					killed[label] = int(killed.get(label, 0)) + 1
			"hunted":
				var label: String = EventText.animal_label(defs, String(ev.data.get("animal", ""))).to_lower()
				hunted[label] = int(hunted.get(label, 0)) + 1
			"injured":
				var inj: String = String(ev.data.get("injury", ""))
				var by := _treated_by(world, evs, entity_id, inj)
				_add(wounds, "a %s%s" % [EventText.injury_label(defs, inj).to_lower(), (" (treated by %s)" % by) if by != "" else ""])
			"fled":
				ran += 1
	if not killed.is_empty() or not slain.is_empty():
		out.append("%s killed %s." % [name, kills_words(slain, killed)])
	if not hunted.is_empty():
		out.append("%s hunted %s." % [name, _counted(hunted, 99, true)])
	if not wounds.is_empty():
		out.append("%s was wounded: %s." % [name, _join(wounds)])
	var lasting := PackedStringArray()
	for inj in e.injuries:
		if not inj.get("treated", false):
			_add(lasting, "a %s" % EventText.injury_label(defs, String(inj.get("id", ""))).to_lower())
	if not lasting.is_empty() and e.alive:
		out.append("%s still carries %s." % [name, _join(lasting)])
	if ran > 0:
		out.append("%s ran from a fight %s." % [name, _times(ran)])
	marks.append([out.size(), "Deeds"])
	for line in _feats(world, defs, e, evs):
		out.append("%s %s." % [name, line])

	# The end, or not yet.
	marks.append([out.size(), "The end" if not e.alive else "Now"])
	var age: int = ((e.died if not e.alive else world.time) - e.born) / Clock.year_seconds(cal)
	if not e.alive and e.ai.has("left") and String(e.ai.left.get("to", "")) == "far":   # 0.56: gone home beyond the map, a partner still (sim/systems/settling.gd)
		out.append("%s went home to %s on %s and lives there still, %d days' road away." % [name, String(e.ai.left.get("home", "far away")), Clock.describe(int(e.ai.left.get("t", e.died)), cal),
				int(Lazy.l("res://sim/systems/far.gd").place_by_id(world, int(e.ai.left.get("far", -1))).get("days", 0)) if Lazy.l("res://sim/systems/far.gd").place_by_id(world, int(e.ai.left.get("far", -1))) != null else 0])
	elif not e.alive and e.ai.has("left"):   # 0.52: gone to the city with a crowded village's leavers (systems/exodus.gd)
		var left: Dictionary = e.ai.left
		var city := String(left.get("city", ""))
		out.append("%s left %s for the city%s on %s, aged %d, and was not seen again." % [name, _where(world, String(left.get("from", ""))), (" (%s)" % city) if city != "" else "", Clock.describe(e.died, cal), age])
	elif not e.alive:
		var ob: Dictionary = EventText.obituary_of(world, int(e.id))
		var how: String = EventText.end_words(defs, ob) if not ob.is_empty() else "died of %s" % EventText.died_of(defs, e.cause)
		out.append("%s %s on %s, aged %d." % [name, ("was " + how) if how.begins_with("slain") or how.begins_with("killed") else how, Clock.describe(e.died, cal), age])
		var rest := resting_words(world, defs, entity_id)
		if rest != "":
			out.append(rest)
	else:
		out.append("%s is still here, aged %d." % [name, age])
	return [out, marks, fell_back]


## 0.45: how someone came to live here after it began ("" if the log doesn't say): taken in on
## the run, come of age, come looking for a place, settled, moved in or moved.
static func _came(world, defs, evs: Array, id: int) -> String:
	var cal: Dictionary = defs.config.calendar
	for ev in evs:
		var on := Clock.describe(int(ev.t), cal)
		match ev.kind:
			"took_in":
				if ev.who.size() > 1 and int(ev.who[1]) == id:
					return "came to %s on the run on %s, and was taken in by %s" % [_where(world, String(ev.data.get("place", ""))), on, _name(world, ev.who[0])]
			"came_of_age":
				if int(ev.who[0]) == id:
					if int(ev.data.get("home", 0)) == 1:   # 0.84: grew up at home
						return "came of age at %s on %s" % [_where(world, String(ev.data.get("place", ""))), on]
					return "came home to %s, raised away, on %s" % [_where(world, String(ev.data.get("place", ""))), on]
			"joined":
				if int(ev.who[0]) == id:
					return "came looking for a place and was taken in at %s on %s" % [_where(world, String(ev.data.get("place", ""))), on]
			"settled":
				if int(ev.who[0]) == id:
					return "settled at %s on %s" % [_where(world, String(ev.data.get("place", ""))), on]
			"exodus":   # 0.52: came with a crowded village's leavers, to found a village or settle an empty one
				if ev.who.has(id) and String(ev.data.get("to", "")) != "city":
					return "%s %s with %s's leavers on %s" % ["founded" if bool(ev.data.get("founded", false)) else "came to", _where(world, String(ev.data.get("to", ""))),
							_where(world, String(ev.data.get("place", ""))), on]
			"moved_in":
				if int(ev.who[0]) == id:
					return "came to live at %s on %s" % [_where(world, String(ev.data.get("to", ""))), on]
			"passing_through":
				if int(ev.who[0]) == id:
					return "was passing through on %s" % on
	return ""


## A place's name mid-sentence: "the Mere", not "The Mere".
static func _where(world, id: String) -> String:
	var n: String = EventText._place(world, id)
	return "the" + n.substr(3) if n.begins_with("The ") else n


## 0.45: where they lie (sim/systems/graves.gd), "" if nowhere yet.
static func resting_words(world, defs, id: int) -> String:
	var e = world.entities.get(id)
	if e == null or not e.ai.has("grave"):
		return ""
	var g := int(e.ai.grave)
	if g < 0:
		if int(e.ai.get("unmarked", 0)) == 1:   # 0.69.1: buried where they lay (Graves.bury_plain): nothing marks it
			return "Buried where they fell; nothing marks the place."
		return "Nobody came for their body; the wild took it."
	for ev in world.events:
		if ev.kind == "buried" and int(ev.data.get("grave", -1)) == g:
			var marker := String(defs.get_def("structures", String(ev.data.get("marker", ""))).get("label", "grave")).to_lower()
			var by: String = _name(world, ev.who[0]) if ev.who.size() > 1 else ""
			var where := _where(world, String(ev.data.get("place", ""))) if String(ev.data.get("place", "")) != "" else ""
			return "%s lies under a %s%s%s." % [e.name, marker, (" at " + where) if where != "" else "", (", laid to rest by " + by) if by != "" else ""]
	return "%s lies in a grave." % e.name


## The lifespan line for an obituary: age, when they were born (if the world saw it) and
## when they died.
static func lifespan(world, defs, ob: Dictionary) -> String:
	var cal: Dictionary = defs.config.calendar
	var born := int(ob.born)
	var died := int(ob.died)
	var age: int = (died - born) / Clock.year_seconds(cal)
	var birth := "born %s" % Clock.describe(born, cal) if born >= 0 else "born %d years before %s began" % [-born / Clock.year_seconds(cal), _first_village(world)]
	return "%d %s. %s; died %s." % [age, "year" if age == 1 else "years", _cap(birth), Clock.describe(died, cal)]


## Every event the person took part in, oldest first.
## ", an elf," for someone not of the default people (the peoples, format 14), else "".
static func _people_words(defs, e) -> String:
	var Peoples = load("res://sim/systems/peoples.gd")
	if e.kind != "person" or String(e.people) == "" or String(e.people) == Peoples.default_id(defs):
		return ""
	return ", %s," % Peoples.one(defs, e)


static func events_of(world, entity_id: int) -> Array:
	var out := []
	for ev in world.events:
		for id in ev.get("who", []):
			if int(id) == entity_id:
				out.append(ev)
				break
	return out


static func _first(evs: Array, kind: String) -> Dictionary:
	for ev in evs:
		if ev.kind == kind:
			return ev
	return {}


static func _other(ev: Dictionary, me: int) -> int:
	for id in ev.who:
		if int(id) != me:
			return int(id)
	return me


static func _name(world, id) -> String:
	var e = world.entities.get(int(id))
	return e.name if e != null else "someone long gone"


## When the world began: the founding event's time (the first event's, failing that).
static func _founded_at(world) -> int:
	for ev in world.events:
		if ev.kind == "founded":
			return int(ev.t)
	return int(world.events[0].t) if not world.events.is_empty() else 0


## What the world's story began with (0.51): the place the first `founded` event founded, by its
## name now; else (a world begun in a village that already stood) the line's village.
static func _first_village(world) -> String:
	for list in [world.homestead_history, world.events]:
		for ev in list:
			if ev.kind == "founded":
				return EventText._founded_name(world, ev)
	var Villages = Lazy.l("res://sim/systems/villages.gd")
	return EventText._mid(Villages.name_of(world, Villages.line_home(world)))


static func _home_names(world, id: int) -> PackedStringArray:
	var out := PackedStringArray()
	for b in world.bonds:
		if b.type == "home" and b.a == id:
			var p = world.entities.get(b.b)
			if p != null:
				_add(out, p.name)
	return out


static func _add(list: PackedStringArray, s: String) -> void:
	if s != "" and not list.has(s):
		list.append(s)


## What a killed event's victim was: "wolf" for an animal (even one long cleared away),
## a person's name otherwise.
static func _victim_label(world, defs, data: Dictionary) -> String:
	if String(data.get("animal", "")) != "":
		return EventText.animal_label(defs, String(data.animal)).to_lower()
	var v = world.entities.get(int(data.get("victim", -1)))
	if v == null:
		return "someone long gone"
	return v.name.to_lower() if v.kind == "animal" else v.name


## 0.91: whether a `killed` event's victim was a person (not a beast).
static func _victim_is_person(world, data: Dictionary) -> bool:
	if String(data.get("animal", "")) != "":
		return false
	var v = world.entities.get(int(data.get("victim", -1)))
	return v == null or v.kind != "animal"


## 0.91 (the designer: "'Yara killed a Colin' should be 'Yara killed Colin'. Past 3 kills, summarise:
## killed 7, among them X, Y, Z"): people by name (never "a"), beasts counted ("a wolf", "two
## wolves"); three or fewer all told, else the number and three of them, people first.
static func kills_words(people: PackedStringArray, beasts: Dictionary) -> String:
	var parts := PackedStringArray()
	var seen := {}   # (one named the same more than once, a ruin's "An old guardian": counted)
	for p in people:
		seen[p] = int(seen.get(p, 0)) + 1
	for p in seen:
		var n: int = seen[p]
		if n == 1:
			parts.append(p)
		elif p.begins_with("A ") or p.begins_with("An "):
			parts.append("%s %s" % [_count_word(n), _plural(p.substr(p.find(" ") + 1).to_lower())])
		else:
			parts.append("%s (%d times)" % [p, n])
	var total := people.size()
	for k in beasts:
		total += int(beasts[k])
	var keys := beasts.keys()
	keys.sort_custom(func(a, b): return beasts[a] > beasts[b] or (beasts[a] == beasts[b] and a < b))
	for k in keys:
		var n: int = beasts[k]
		parts.append("%s %s" % [_count_word(n), _plural(k) if n > 1 else k])
	if total <= 3:
		return _join(parts)
	return "%d, among them %s" % [total, _join(parts.slice(0, 3))]


## Who treated this person's injury, from a later treated event, or "".
static func _treated_by(world, evs: Array, me: int, injury: String) -> String:
	for ev in evs:
		if ev.kind == "treated" and String(ev.data.get("injury", "")) == injury:
			var healer: int = int(ev.data.get("by", ev.who[0]))
			if healer != me:
				return _name(world, healer)
	return ""


## "wolves", "huts", "drying racks".
static func _plural(s: String) -> String:
	if s.ends_with("f"):
		return s.substr(0, s.length() - 1) + "ves"
	if s.ends_with("y") and s.length() > 1 and not s[s.length() - 2] in "aeiou":
		return s.substr(0, s.length() - 1) + "ies"
	return s + "s"


## "a, b and c"
static func _join(parts: PackedStringArray) -> String:
	if parts.size() <= 1:
		return "".join(parts)
	return Words.and_list(parts)


## "two huts and a drying rack" (things) or "12 berries and 4 firewood" (quantities), the
## biggest counts first, at most `top` of them.
static func _counted(counts: Dictionary, top := 99, things := false) -> String:
	var keys := counts.keys()
	keys.sort_custom(func(a, b): return counts[a] > counts[b] or (counts[a] == counts[b] and a < b))
	var parts := PackedStringArray()
	for k in keys.slice(0, top):
		var n: int = counts[k]
		if things:
			parts.append("%s %s" % [_count_word(n), _plural(k) if n > 1 else k])
		else:
			parts.append("%d %s" % [n, k])
	if keys.size() > top:
		parts.append("more besides")
	return _join(parts)


static func _count_word(n: int) -> String:
	match n:
		1:
			return "a"
		2:
			return "two"
		3:
			return "three"
	return str(n)


## The first letter upper-cased (String.capitalize would upper-case every word).
static func _cap(s: String) -> String:
	return s if s.is_empty() else s.substr(0, 1).to_upper() + s.substr(1)


static func _times(n: int) -> String:
	match n:
		1:
			return "once"
		2:
			return "twice"
	return "%d times" % n


## 0.42.1 (playtest: "cool achievements… 'Once incinerated a wolf with a firebolt'… I don't want
## to add 'achievements'. If something like that can be tied into existing game mechanics, add
## it"): moments read off what the world already recorded, nothing kept for the purpose —
## a foe felled by the only blow anyone struck it; a sickness pulled through with no one to
## treat it; the old places found; raiders sent away empty-handed.
static func _feats(world, defs, e, evs: Array) -> PackedStringArray:
	var out := PackedStringArray()
	var id: int = e.id
	# One blow: what they killed, and how many blows anyone landed on each.
	var mine := {}
	for ev in evs:
		if ev.kind == "killed" and int(ev.who[0]) == id and ev.who.size() > 1:
			mine[int(ev.who[1])] = ev.data
	if not mine.is_empty():
		var blows := {}
		var how := {}
		for ev in world.events:
			if ev.kind != "attacked" or bool(ev.data.get("missed", false)):   # (0.54.2: a miss landed nothing)
				continue
			var t := int(ev.data.get("target", -1))
			if mine.has(t):
				blows[t] = int(blows.get(t, 0)) + 1
				how[t] = [int(ev.who[0]), String(ev.data.get("spell", ""))]
		var once := {}
		var order := []
		for t in mine:
			if int(blows.get(t, 0)) == 1 and int(how[t][0]) == id:
				var spell: String = how[t][1]
				var key := "%s|%s" % [_victim_label(world, defs, mine[t]), spell]
				if not once.has(key):
					order.append(key)
				once[key] = int(once.get(key, 0)) + 1
		for key in order:
			var parts: PackedStringArray = key.split("|")
			var with := ("a single %s" % EventText.spell_label(defs, parts[1]).to_lower()) if parts[1] != "" else "a single blow"
			out.append(("once felled %s with %s" % [EventText._an(parts[0]), with]) if once[key] == 1
					else "felled %s with %s, %s" % [_plural(parts[0]), with, _times(once[key])])
	# Sickness borne alone: fell ill and recovered, and nobody treated it between.
	var alone := {}
	var since := {}
	var treated := {}
	for ev in evs:
		if int(ev.who[0]) != id:
			continue
		var dz := String(ev.data.get("disease", ""))
		match ev.kind:
			"fell_ill":
				since[dz] = true
				treated[dz] = false
			"treated":
				treated[dz] = true
			"recovered":
				if since.get(dz, false) and not treated.get(dz, false):
					alone[dz] = int(alone.get(dz, 0)) + 1
				since[dz] = false
	for dz in alone:
		var what := EventText.disease_label(defs, dz).to_lower()
		out.append(("pulled through %s with no one to treat it" % EventText._an(what)) if alone[dz] == 1
				else "pulled through %s untreated %s" % [what, _times(alone[dz])])
	# The old places found (the almanac's discoveries are the player's).
	var found := PackedStringArray()
	for ev in evs:
		if ev.kind == "discovered" and int(ev.who[0]) == id:
			for k in ev.data.get("keys", []):
				var ks := String(k)
				if ks.begins_with("structure:") and defs.has("structures", ks.substr(10)) and defs.get_def("structures", ks.substr(10)).has("searches"):
					_add(found, "the %s" % String(defs.get_def("structures", ks.substr(10)).get("label", "ruin")).to_lower())
	if not found.is_empty():
		out.append("found %s" % _join(found))
	# Raiders sent away by being there, awake, at the store.
	var foiled := 0
	for ev in evs:
		if ev.kind == "raid_foiled" and ev.who.size() > 1 and int(ev.who[1]) == id:
			foiled += 1
	if foiled > 0:
		out.append("sent raiders away empty-handed %s" % _times(foiled))
	return out

