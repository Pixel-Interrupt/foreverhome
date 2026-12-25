extends RefCounted
## Fights remembered (0.43; playtest: "would be cool if fights like that had a log of what
## everyone did. 'Wren killed <bandit> with a firebolt. <Bandit> scarred Bree with a spear.
## Bree killed <bandit> with an axe'. maybe as well as obituaries we can have... conflicts?").
##
## The blows themselves are in the event log, which forgets them after World.KEEP_DAYS. When
## the last one in a fight is out of it (Combat._end), the fight is gathered from the log and
## written down as one `fight` event that is kept (World.KEEP_KINDS) and, when the player or
## someone of the player's village (0.51: whichever it is) had a hand in it, copied into the
## history. Nothing else is saved: it is an ordinary event.
##
## A fight is the blows, joinings, wounds, kills and flights linked by who was in them, with
## no more than GAP seconds between one and the next. A hunt of something that never struck
## back (a deer) isn't a fight and isn't written down.
##
## The record: who = everyone in it; data = {
##   place: where it was ("" in the wilds), start, end (game seconds),
##   names: {id: name} (people) — beasts are named by `beasts`: {id: animal id},
##   sides: [[ids], [ids]] (the player's or the homestead's side first when they're in it),
##   lines: in order, each [what, a, b, how]:
##     ["joined", a, b, ""]      a came to b's side
##     ["struck", a, b, how]     a's blows on b that neither wounded nor killed (`how` as below; n in the 5th place)
##     ["missed", a, b, how]     0.54.2: a's shots at b that missed (n in the 5th place)
##     ["parried", a, b, how]    0.95: a parried b's blows (`how` what a turned them with; n in the 5th place)
##     ["blocked", a, b, how]    0.95: a took b's shots on a shield (`how` the shield; n)
##     ["riposte", a, b, how]    0.95: a struck back at b after a parry (n)
##     ["wounded", a, b, how, injury]
##     ["killed", a, b, how]
##     ["fled", a, -1, ""]
##     ["covered", a, b, ""]     0.44: a stepped in front of b (a Protect before its charge, a friend covering the hurt)
##   where `how` is the weapon item, else "spell:<id>", else the method ("melee", "ranged") }

const KINDS := ["engaged", "ally_joined", "attacked", "killed", "injured", "fled", "morale_broke", "cast", "covered"]
const LINKS := ["engaged", "ally_joined", "attacked", "killed", "injured", "fled", "morale_broke", "covered"]   # a cast doesn't make its caster one of the fight
const GAP := 1800   # seconds: blows further apart than this are another fight (a chase after a fleeing wolf runs to 25 min)
const NONE := {}


## Called as `e` leaves a fight they fought in. Writes the fight down once its last fighter
## is out of it.
static func ended(world, e) -> void:
	var window := _window(world)
	if window.is_empty():
		return
	var members := _linked(window, e.id)
	if members.size() < 2:
		return
	for id in members:
		var o = world.entities.get(id)
		if o != null and o.alive and o != e and o.combat is Dictionary and not o.combat.is_empty() and not o.combat.get("panic", false) \
				and (o.combat.get("fought", false) or o.combat.has("target") or o.combat.has("engaged_by")):
			return   # someone is still at it: the last one out writes it down (0.44: one only watching, holding ground with nobody on them, isn't)
	var evs := window.filter(func(ev): return _touches(ev, members) and (ev.kind in LINKS or members.has(int(ev.who[0]))))
	while not evs.is_empty() and not evs[0].kind in LINKS:
		evs.pop_front()   # a cast before the first blow belongs to before the fight
	# 0.66 (playtest: "two dead wolves at the homestead... should show up in Fights"; only one did):
	# a fight already written down that these blows began with is not the end of it. A second wolf
	# fought inside GAP of the first was folded into the first fight's window and dropped as written.
	# Records are never changed once made (the autosave shares the log), so a fresh engagement after
	# the written one's end begins a fight of its own, with whoever it links; what comes before one (a
	# rally, the last of a chase) is the written fight's tail and left out, as before.
	for i in 4:
		if evs.is_empty():
			return
		var prior := _already_end(world, members, int(evs[0].t))
		if prior < 0:
			break
		evs = evs.filter(func(ev): return int(ev.t) > prior)
		while not evs.is_empty() and evs[0].kind != "engaged":
			evs.pop_front()   # a fresh fight begins with someone setting on someone; before that it's the last one's tail
		if evs.is_empty():
			return
		members = {}
		for ev in evs:
			if ev.kind in LINKS:
				for w in ev.who:
					members[int(w)] = true
		if members.size() < 2:
			return
	if evs.is_empty() or _already(world, members, int(evs[0].t)):
		return
	if not _real_fight(world, evs):
		return
	var data := _gather(world, evs, members)
	var ids: Array = members.keys()
	ids.sort()
	var mine := false
	var home := _pc_home(world)
	for id in ids:
		var o = world.entities.get(id)
		if id == world.pc or (o != null and o.kind == "person" and home != "" and _home_of(world, o) == home):
			mine = true
	world.record("fight", ids, data, mine)


## The combat events up to now, back to the first gap of more than GAP seconds.
static func _window(world) -> Array:
	var out := []
	var last := int(world.time)
	for i in range(world.events.size() - 1, -1, -1):
		var ev = world.events[i]
		if int(ev.t) < last - GAP:
			break
		if ev.kind in KINDS:
			out.push_front(ev)
			if ev.kind in LINKS:
				last = int(ev.t)   # (a cast nearby doesn't stretch the fight back in time)
	return out


## Everyone linked to `start` through the window's events.
static func _linked(window: Array, start: int) -> Dictionary:
	var members := {start: true}
	var grew := true
	while grew:
		grew = false
		for ev in window:
			if not ev.kind in LINKS or not _touches(ev, members):
				continue
			for w in ev.who:
				if not members.has(int(w)):
					members[int(w)] = true
					grew = true
	return members


static func _touches(ev, members: Dictionary) -> bool:
	for w in ev.who:
		if members.has(int(w)):
			return true
	return false


## 0.66: the end of a fight already written down that began with these blows, else -1.
static func _already_end(world, members: Dictionary, start: int) -> int:
	for i in range(world.events.size() - 1, maxi(-1, world.events.size() - 200), -1):
		var ev = world.events[i]
		if ev.kind == "fight" and int(ev.data.get("start", -1)) == start and _touches(ev, members):
			return int(ev.data.get("end", start))
	return -1


## A fight already written down that began with these blows (several fighters end in one moment).
static func _already(world, members: Dictionary, start: int) -> bool:
	for i in range(world.events.size() - 1, maxi(-1, world.events.size() - 200), -1):
		var ev = world.events[i]
		if ev.kind == "fight" and int(ev.data.get("start", -1)) == start and _touches(ev, members):
			return true
	return false


## Someone struck back: a beast or a person struck a person (a hunt of a deer isn't a fight).
## 0.57 (playtest: "Two dead wolves at the homestead, probably killed while I was asleep. They
## should show up in Fights"): or came at one. Tamsin's two wolves on day 114 engaged her and
## were shot as they came and as they ran, never landing a blow, so it wasn't written down.
## A beast or a person that went for a person (`engaged`, the person its target) makes a fight
## of it; a hunt is still the hunter's engaging of the beast, the other way round.
static func _real_fight(world, evs: Array) -> bool:
	for ev in evs:
		if not ev.kind in ["attacked", "engaged"] or ev.who.size() < 2 or int(ev.who[0]) == int(ev.who[1]):
			continue
		var b = world.entities.get(int(ev.who[1]))
		if b != null and b.kind == "person":
			return true
		# 0.66 (the same playtest note, still seen): a hostile beast set on by the household is a
		# fight too, though it never came at anyone: wolves at the homestead's edge (they don't hunt
		# inside it) shot by housemates while the player slept. Game hunted is still a hunt.
		var a = world.entities.get(int(ev.who[0]))
		if b != null and b.kind == "animal" and b.hostile and a != null and a.kind == "person":
			return true
	return false


static func _how(ev) -> String:
	var item := String(ev.data.get("item", ""))
	if item != "":
		return item
	var spell := String(ev.data.get("spell", ""))
	if spell != "":
		return "spell:" + spell
	return String(ev.data.get("method", "melee"))


static func _gather(world, evs: Array, members: Dictionary, at_place = null) -> Dictionary:
	var names := {}
	var beasts := {}
	for id in members:
		var o = world.entities.get(id)
		if o == null:
			var kind := _beast_in(evs, int(id))   # 0.57: a beast gone since (recover): what the blows say it was
			if kind != "":
				beasts[str(id)] = kind
			continue
		if o.kind == "person":
			names[str(id)] = String(o.name)
		else:
			beasts[str(id)] = String(o.animal)
	# Sides: an engaging puts two apart, a joining puts two together.
	var side := {}
	var first: int = int(world.pc) if members.has(world.pc) else -1
	var home := _pc_home(world)
	if first < 0 and home != "":
		for id in members:
			var o = world.entities.get(id)
			if o != null and o.kind == "person" and _home_of(world, o) == home:
				first = id
				break
	if first < 0:   # else a person before a beast, then the lowest id: the same telling every time
		var ids: Array = members.keys()
		ids.sort()
		for id in ids:
			var o = world.entities.get(id)
			if o != null and o.kind == "person":
				first = id
				break
		if first < 0:
			first = int(ids[0])
	side[first] = 0
	var changed := true
	while changed:
		changed = false
		for ev in evs:
			if ev.who.size() < 2 or not ev.kind in ["engaged", "ally_joined", "attacked", "covered"]:
				continue
			var a := int(ev.who[0])
			var b := int(ev.who[1])
			var same: bool = ev.kind == "ally_joined" or ev.kind == "covered"
			if side.has(a) and not side.has(b):
				side[b] = side[a] if same else 1 - int(side[a])
				changed = true
			elif side.has(b) and not side.has(a):
				side[a] = side[b] if same else 1 - int(side[b])
				changed = true
	var sides := [[], []]
	for id in members:
		sides[int(side.get(id, 1))].append(id)
	sides[0].sort()
	sides[1].sort()
	# The lines: joinings, then each blow that wounded or killed in its place, then each
	# attacker's other blows on each foe as one line, and who ran.
	var joined := []
	var lines := []
	var struck := {}   # "a|b|how" -> [a, b, how, n]
	var order := []
	for i in evs.size():
		var ev = evs[i]
		match ev.kind:
			"cast":
				# a spell cast in the fight that wasn't a blow (a ward, a mending): [cast, caster, target, spell]
				if String(ev.data.get("kind", "")) != "combat" and ev.who.size() > 1 and members.has(int(ev.who[1])):
					lines.append(["cast", int(ev.who[0]), int(ev.who[1]), String(ev.data.get("spell", ""))])
			"ally_joined":
				if ev.who.size() > 1 and int(ev.t) > int(evs[0].t):   # who was there from the first moment didn't "come"
					joined.append(["joined", int(ev.who[0]), int(ev.who[1]), ""])
			"attacked":
				if ev.who.size() < 2:
					continue
				var a := int(ev.who[0])
				var b := int(ev.who[1])
				var how := _how(ev)
				var inj := String(ev.data.get("injury", ""))
				if bool(ev.data.get("missed", false)):   # 0.54.2: shots that missed, told as one line a pair (0.95: a blow parried, a shot blocked: b's, by what turned it)
					var kind := "parried" if bool(ev.data.get("parried", false)) else ("blocked" if bool(ev.data.get("blocked", false)) else "missed")
					var mkey := "%d|%d|%s|%s" % [a, b, how, kind]
					if kind != "missed":
						mkey = "%d|%d|%s|%s" % [b, a, String(ev.data.get("by", "")), kind]
					if not struck.has(mkey):
						struck[mkey] = [a, b, how, 0, kind] if kind == "missed" else [b, a, String(ev.data.get("by", "")), 0, kind]
						order.append(mkey)
					struck[mkey][3] = int(struck[mkey][3]) + 1
				elif bool(ev.data.get("riposte", false)) and inj == "" and not _killing_blow(evs, i):   # 0.95: struck back after a parry
					var rkey := "%d|%d|%s|riposte" % [a, b, how]
					if not struck.has(rkey):
						struck[rkey] = [a, b, how, 0, "riposte"]
						order.append(rkey)
					struck[rkey][3] = int(struck[rkey][3]) + 1
				elif inj != "":
					lines.append(["wounded", a, b, how, inj])
				elif _killing_blow(evs, i):
					lines.append(["killed", a, b, how])
				else:
					var key := "%d|%d|%s" % [a, b, how]
					if not struck.has(key):
						struck[key] = [a, b, how, 0]
						order.append(key)
					struck[key][3] = int(struck[key][3]) + 1
			"killed":
				# a kill whose blow wounded too, or that the blows don't show (a beast's maul)
				var a := int(ev.who[0])
				var b := int(ev.who[1]) if ev.who.size() > 1 else -1
				var told := false
				for l in lines:
					if l[0] == "killed" and int(l[1]) == a and int(l[2]) == b:
						told = true
				if not told:
					lines.append(["killed", a, b, _last_how(evs, a, b)])
			"covered":   # 0.44: told once for each pair
				if ev.who.size() > 1:
					var told := false
					for l in lines:
						if l[0] == "covered" and int(l[1]) == int(ev.who[0]) and int(l[2]) == int(ev.who[1]):
							told = true
					if not told:
						lines.append(["covered", int(ev.who[0]), int(ev.who[1]), ""])
			"fled", "morale_broke":
				var a := int(ev.who[0])
				var told := false
				for l in lines:
					if l[0] == "fled" and int(l[1]) == a:
						told = true
				if not told:
					lines.append(["fled", a, -1, ""])
	var tallies := []
	for key in order:
		var s: Array = struck[key]
		tallies.append([String(s[4]) if s.size() > 4 else "struck", int(s[0]), int(s[1]), String(s[2]), int(s[3])])
	var place := ""
	var pos = null
	for ev in evs:
		var o = world.entities.get(int(ev.who[0]))
		if o != null and o.pos != null:
			pos = o.pos
			break
	if at_place != null:
		place = String(at_place)   # 0.57: written down afterwards (recover): where they were then
	elif pos != null and world.map != null:
		place = String(world.map.place_at(pos).get("id", ""))
	# Those of the first side who were in it and did nothing that's told: "stood with them".
	var idle := []
	for id in sides[0]:
		var o = world.entities.get(id)
		if o == null or o.kind != "person":
			continue
		var did := false
		for l in joined + tallies + lines:
			if int(l[1]) == int(id):
				did = true
				break
		if not did:
			idle.append(id)
	if not idle.is_empty():
		lines.append(["idle", idle, -1, ""])
	return {"place": place, "start": int(evs[0].t), "end": int(evs[-1].t), "names": names, "beasts": beasts,
			"sides": sides, "lines": joined + tallies + lines}


## The blow that killed: an attack followed at the same moment by its attacker's kill of its target.
static func _killing_blow(evs: Array, at: int) -> bool:
	var blow = evs[at]
	for j in range(at + 1, evs.size()):
		var ev = evs[j]
		if int(ev.t) != int(blow.t):
			return false
		if ev.kind == "killed" and int(ev.who[0]) == int(blow.who[0]) and ev.who.size() > 1 and int(ev.who[1]) == int(blow.who[1]):
			return true
		if ev.kind == "attacked" and int(ev.who[0]) == int(blow.who[0]):
			return false
	return false


static func _last_how(evs: Array, a: int, b: int) -> String:
	var how := ""
	for ev in evs:
		if ev.kind == "attacked" and ev.who.size() > 1 and int(ev.who[0]) == a and int(ev.who[1]) == b:
			how = _how(ev)
	return how


## What kind of beast `id` was, from the fight's events ("" when none says: a person).
static func _beast_in(evs: Array, id: int) -> String:
	for ev in evs:
		if ev.who.is_empty():
			continue
		var d: Dictionary = ev.data
		if int(ev.who[0]) == id and String(d.get("animal", "")) != "" and ev.kind in ["engaged", "fled", "morale_broke"]:
			return String(d.animal)
		if ev.who.size() > 1 and int(ev.who[1]) == id:
			if ev.kind == "engaged" and String(d.get("victim_animal", "")) != "":
				return String(d.victim_animal)
			if ev.kind == "killed" and String(d.get("animal", "")) != "":
				return String(d.animal)
	return ""


# --- an older world ---------------------------------------------------------------------------

## 0.57, once on load (stamp `fights_v` on the homestead entity, set at founding too): the fights
## still in the event log that 0.43-0.56 didn't write down because nobody landed a blow on a
## person (the player's two wolves, day 114: they came at Tamsin and were shot). Each is written as
## it would have been when it ended, in its place in the log (and the history, when it was the
## village's), where the people in it were then.
static func recover(world) -> void:
	var hs = world.entities.get(world.homestead)
	if hs == null or int(hs.ai.get("fights_v", 0)) >= 1:
		return
	hs.ai["fights_v"] = 1
	var windows := []
	var cur := []
	var last := -1
	for ev in world.events:
		if not ev.kind in KINDS:
			continue
		if ev.kind in LINKS:
			if last >= 0 and int(ev.t) > last + GAP and not cur.is_empty():
				windows.append(cur)
				cur = []
			last = int(ev.t)
		cur.append(ev)
	if not cur.is_empty():
		windows.append(cur)
	var home := _pc_home(world)
	for window in windows:
		var done := {}
		for ev in window:
			if not ev.kind in LINKS or done.has(int(ev.who[0])):
				continue
			var members := _linked(window, int(ev.who[0]))
			for id in members:
				done[id] = true
			if members.size() < 2 or _still_at_it(world, members):
				continue
			var evs: Array = window.filter(func(x): return _touches(x, members) and (x.kind in LINKS or members.has(int(x.who[0]))))
			while not evs.is_empty() and not evs[0].kind in LINKS:
				evs.pop_front()
			if evs.is_empty() or not _real_fight(world, evs) or _written(world, members, int(evs[0].t)):
				continue
			var data := _gather(world, evs, members, _where_then(world, members, int(evs[0].t)))
			var ids: Array = members.keys()
			ids.sort()
			var mine := false
			for id in ids:
				var o = world.entities.get(id)
				if id == world.pc or (o != null and o.kind == "person" and home != "" and _home_of(world, o) == home):
					mine = true
			var rec := {"t": int(evs[-1].t), "kind": "fight", "who": ids, "data": world._rounded(data)}
			_insert(world.events, rec)
			if mine and Lazy.l("res://sim/systems/history.gd").keeps(world, rec):   # 0.82: the history keeps the big fights (systems/history.gd)
				_insert(world.homestead_history, rec.duplicate(true))


static func _still_at_it(world, members: Dictionary) -> bool:
	for id in members:
		var o = world.entities.get(id)
		if o != null and o.alive and o.combat is Dictionary and not o.combat.is_empty():
			return true
	return false


## A fight already written down that began at `start` with any of these in it (the whole log).
static func _written(world, members: Dictionary, start: int) -> bool:
	for list in [world.events, world.homestead_history]:
		for ev in list:
			if ev.kind == "fight" and int(ev.data.get("start", -1)) == start and _touches(ev, members):
				return true
	return false


## The place the people of a fight were in at `t`, by their last entering or leaving before it.
static func _where_then(world, members: Dictionary, t: int) -> String:
	var best_t := -1
	var place := ""
	for ev in world.events:
		if int(ev.t) > t:
			break
		if (ev.kind == "entered_place" or ev.kind == "left_place") and not ev.who.is_empty() and members.has(int(ev.who[0])) and int(ev.t) >= best_t:
			best_t = int(ev.t)
			place = String(ev.data.get("place", "")) if ev.kind == "entered_place" else ""
	return place


## Into a list kept in time order, after everything at or before its time.
static func _insert(list: Array, rec: Dictionary) -> void:
	var i := list.size()
	while i > 0 and int(list[i - 1].t) > int(rec.t):
		i -= 1
	list.insert(i, rec)


static func _home_of(world, o) -> String:
	return Lazy.l("res://sim/systems/places.gd").home_id(world, o)


## 0.51: the player's village (a map place), whose fights are "ours" like the player's own; "".
static func _pc_home(world) -> String:
	var pc = world.pc_entity()
	var h: String = _home_of(world, pc) if pc != null else ""
	return h if world.place_ids.has(h) else ""


const Lazy := preload("res://sim/core/lazy.gd")
