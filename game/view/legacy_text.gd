extends RefCounted
## A life's mark in words (0.98, legacy_story): the few lines of impact the life story opens with
## ("Their mark"), read from the person's lifetime record (sim/systems/legacy.gd) and, at the time
## the story is opened, from what became of those they touched: the people they healed and the
## children those went on to have; the people they killed and what those had done themselves; those
## they taught and whom they taught in turn; the places they founded, came to, or led, as they stood
## then and as they stand now (or when they died); the food they brought in against what their
## village eats in a day. The same for everyone, the player or not, so an old character's story keeps
## unfolding after succession while those they affected live.
## The designer: "NOT verbose: impact, not lists": at most MOST_LINES lines, the biggest first.
##
## Ties and cost: reads ai.legacy (Legacy), Kin's parent bonds and born events, the died events'
## band marks, Places' roster and stores. Pure reads, done only when a story is opened: nothing
## per tick or per day.

const Words := preload("res://sim/core/words.gd")
const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const MOST_LINES := 4
const FED_LEAST := 10   # days: food that fed fewer isn't told
const LEGACY := "res://sim/systems/legacy.gd"
const PLACES := "res://sim/systems/places.gd"
const KIN := "res://sim/systems/kin.gd"


## The lines, biggest first ([] when there is nothing to tell).
static func lines(world, defs, id: int) -> PackedStringArray:
	var out := PackedStringArray()
	var e = world.entities.get(id)
	if e == null:
		return out
	var lg: Dictionary = Lazy.l(LEGACY).of(world, e)
	if lg.is_empty():
		return out
	var cands := []   # [score, order, text]
	var bands := _band_dead(world) if not (lg.get("k", []) as Array).is_empty() else {}
	var band_kills := 0   # raiders and bands' people among those they killed
	var foes := 0         # ...and anyone else who was out to hurt (a risen guardian)
	for v in lg.get("k", []):
		var ve = world.entities.get(int(v))
		if bands.has(int(v)) or ve != null and ve.ai.has("raid"):
			band_kills += 1
		elif ve != null and ve.hostile:
			foes += 1
	# The people they healed, and the children those went on to have.
	var healed: Array = lg.get("h", [])
	var hn: int = healed.size() + int(lg.get("hn", 0))
	if hn > 0:
		var days: Array = lg.get("hd", [])
		var born := {}   # (a child of two they healed is one child)
		for i in healed.size():
			var since := (int(days[i]) if i < days.size() else 0) * Clock.DAY
			_children_since(world, int(healed[i]), since, born)
		var kids := born.size()
		var who := _name(world, int(healed[0])) if hn == 1 else "%d people" % hn
		var then := (", who went on to have %s" % _children(kids)) if kids > 0 else ""
		cands.append([hn * 2 + kids * 3, cands.size(), "Healed %s%s." % [who, then]])
	# The people they killed, and what those had done.
	var killed: Array = lg.get("k", [])
	var kn: int = killed.size() + int(lg.get("kn", 0))
	if kn > 0:
		var vk := 0
		var vlc := 0
		var vlg := 0
		for v in killed:
			var vl: Dictionary = Lazy.l(LEGACY).of(world, world.entities.get(int(v)))
			vk += (vl.get("k", []) as Array).size() + int(vl.get("kn", 0))
			vlc += int(vl.get("lc", 0))
			vlg += int(vl.get("lg", 0))
		var kind := "raiders" if band_kills * 2 >= killed.size() and band_kills > 0 else "foes" if (band_kills + foes) * 2 >= killed.size() and band_kills + foes > 0 else "people"
		var who := _name(world, int(killed[0])) if kn == 1 else "%d %s" % [kn, kind]
		var did := PackedStringArray()
		if vk > 0:
			did.append("slain %s" % _people(vk))
		var loot := _loot(vlc, vlg)
		if loot != "":
			did.append("carried off %s" % loot)
		var then := ""
		if not did.is_empty():
			then = (", who between them had %s" if kn > 1 else ", who had %s") % Words.and_list(did)
		cands.append([kn * 3 + vk * 4 + (vlc + vlg / 4) / 10, cands.size(), "Killed %s%s." % [who, then]])
	# What they carried off themselves.
	var own_loot := _loot(int(lg.get("lc", 0)), int(lg.get("lg", 0)))
	if own_loot != "":
		cands.append([(int(lg.get("lc", 0)) + int(lg.get("lg", 0)) / 4) / 5 + 2, cands.size(), "Carried off %s in raids and thefts." % own_loot])
	# The food they brought in, against what their village eats in a day.
	var fd := int(lg.get("fd", 0))
	if fd > 0:
		var home := ""
		var people := 0
		var end: Array = lg.get("end", [])
		if not e.alive and end.size() >= 2:
			home = String(end[0])
			people = int(end[1])
		else:
			home = Lazy.l(PLACES).home_id(world, e)
			if home != "" and world.place_ids.has(home):
				people = int(Lazy.l(PLACES).food_days(world, defs, home, 1.0).people)
		var per: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
		var fed_days := int(float(fd) / (per * maxi(1, people)))
		if fed_days >= FED_LEAST:
			var whom := _where(world, home) if home != "" and world.place_ids.has(home) and people > 1 else "one person"
			cands.append([fed_days / 15 + 3, cands.size(), "The food they gathered, grew, and hunted fed %s for %s." % [whom, _span(fed_days, defs.config.calendar)]])
	# Places founded, come to, or led.
	var placed_builds := 0
	var founded: Array = lg.get("fo", [])
	var led: Array = lg.get("led", [])
	var pl: Dictionary = lg.get("pl", {})
	var bp: Dictionary = lg.get("bp", {})
	var seen := {}
	for pid in founded + pl.keys() + led:
		var p := String(pid)
		if seen.has(p) or not world.place_ids.has(p):
			continue
		seen[p] = true
		var got := _place_line(world, defs, e, lg, p, founded.has(p), led.has(p), int(bp.get(p, 0)), band_kills)
		if not got.is_empty():
			placed_builds += int(got[2])
			cands.append([int(got[0]), cands.size(), String(got[1])])
	# Buildings raised, when the places haven't told them.
	var bn := int(lg.get("bn", 0))
	if bn - placed_builds >= 3 or (placed_builds == 0 and bn >= 2):
		cands.append([bn / 2, cands.size(), "Raised %d buildings." % bn])
	# Those they taught, and whom those taught.
	var taught: Array = lg.get("t", [])
	var tn: int = taught.size() + int(lg.get("tn", 0))
	if tn > 0:
		var firsts := {id: true}
		for p in taught:
			firsts[int(p)] = true
		var seconds := {}   # (each taught in turn counted once, however many of theirs taught them)
		var folded := 0
		for p in taught:
			var pl2: Dictionary = Lazy.l(LEGACY).of(world, world.entities.get(int(p)))
			for q in pl2.get("t", []):
				if not firsts.has(int(q)):
					seconds[int(q)] = true
			folded = maxi(folded, int(pl2.get("tn", 0)))
		var more := seconds.size() + folded
		var who := _name(world, int(taught[0])) if tn == 1 else "%d people" % tn
		var then := (", who taught %d more%s" % [more, " between them" if tn > 1 else ""]) if more > 0 else ""
		cands.append([tn + more / 2, cands.size(), "Taught %s%s." % [who, then]])
	# Those they took in, raids turned away, beasts killed.
	var saved: Array = lg.get("s", [])
	var sn: int = saved.size() + int(lg.get("sn", 0))
	if sn > 0:
		cands.append([sn * 3, cands.size(), "Took in %s with nowhere else to go." % (_name(world, int(saved[0])) if sn == 1 else "%d people" % sn)])
	var rf := int(lg.get("rf", 0))
	if rf > 0:
		cands.append([rf * 3, cands.size(), "Turned raiders away from the stores %s." % _times(rf)])
	var beasts := int(lg.get("b", 0))
	if beasts >= 3:
		cands.append([beasts / 3, cands.size(), "Killed %d beasts." % beasts])
	cands.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	for c in cands.slice(0, MOST_LINES):
		out.append(String(c[2]))
	return out


## [score, words, buildings told] for one place, or [] when nothing of note.
static func _place_line(world, defs, e, lg: Dictionary, pid: String, founded: bool, led: bool, built: int, band_kills: int) -> Array:
	var Legacy = Lazy.l(LEGACY)
	var name := _where(world, pid)
	var home: String = Lazy.l(PLACES).home_id(world, e)
	var end: Array = lg.get("end", [])
	var after := []   # [people, buildings, food tenths]
	var now := false
	if not e.alive and end.size() >= 4 and String(end[0]) == pid:
		after = [int(end[1]), int(end[2]), int(end[3])]
	elif e.alive and home == pid or founded:
		after = Legacy.snapshot(world, defs, pid)
		now = true
	var before: Array = lg.get("pl", {}).get(pid, [])
	var known: bool = before.size() >= 4 and int(before[1]) >= 0
	if founded:
		if after.is_empty():
			return []
		var who := "Founded and led" if led else "Founded"
		if int(after[0]) == 0:
			return [4 + built / 2, "%s %s, which stands empty now." % [who, name], built]
		var b: Array = Legacy.buildings(world, defs, pid)
		var things := PackedStringArray()
		var bs := "%d buildings" % int(after[1]) if int(after[1]) != 1 else "a building"
		if int(b[1]) > 0 and now:
			bs += " (%d of stone)" % int(b[1])
		things.append(bs)
		if int(b[2]) > 0 and now:
			things.append("walls")
		if int(b[3]) > 0 and now:
			things.append("a market")
		var village := "a village of %d with %s" % [int(after[0]), Words.and_list(things)]
		var text := ("%s %s, now %s." % [who, name, village]) if now else ("%s %s, and saw it grow to %s." % [who, name, village])
		return [int(after[0]) + int(after[1]) / 2 + 5, text, built]
	var saves := PackedStringArray()
	var parts := PackedStringArray()
	var score := 0
	if known and not after.is_empty():
		if int(before[3]) < 30 and int(after[2]) >= 100 and int(lg.get("fd", 0)) > 0:
			saves.append("hunger")
		if int(after[0]) >= int(before[1]) + 2:   # (before: [day, people, buildings, food])
			parts.append("it grew from %s to %d" % [_people(int(before[1])), int(after[0])])
			score += int(after[0]) - int(before[1])
	if (int(lg.get("rf", 0)) > 0 or band_kills > 0) and (home == pid or (not e.alive and end.size() >= 1 and String(end[0]) == pid)):
		saves.append("raiders")
	if built >= 3:
		parts.append("they raised %d of its buildings" % built)
		score += built / 2
	if saves.is_empty() and built < 3 and not led:
		return []   # (a place that grew while they lived there, with no hand of theirs in it, is no mark of theirs)
	var head := "Led %s" % name if not known else ("Came to %s and led it" % name if led else "Came to %s" % name)
	if not saves.is_empty():
		head += (", and saved it from %s" if led and known else " and saved it from %s") % Words.and_list(saves)
		score += 6 * saves.size()
	if led:
		score += 4
	var text := head
	if not parts.is_empty():
		text += "; " + ", and ".join(parts)   # (two clauses: "it grew from 3 people to 8, and they raised 8 of its buildings")
	return [score, text + ".", built if built >= 3 else 0]


## Children born to `id` at or after `since` (game seconds), into `out` (a key each).
static func _children_since(world, id: int, since: int, out: Dictionary) -> void:
	for c in Lazy.l(KIN).children(world, id):
		var pending: bool = c.get("pending", false)
		var born := int(c.get("born", 0)) if pending else (int(world.entities[int(c.id)].born) if world.entities.has(int(c.id)) else 0)
		if born >= since:
			out[("p:%s:%d" % [String(c.name), born]) if pending else str(int(c.id))] = true


## Who died of a band: their ids (the died events say a band's dead: Needs.die).
static func _band_dead(world) -> Dictionary:
	var out := {}
	for ev in world.events:
		if ev.kind == "died" and not ev.who.is_empty() and ev.data.has("band"):
			out[int(ev.who[0])] = true
	return out


static func _name(world, id: int) -> String:
	var e = world.entities.get(id)
	return e.name if e != null else "someone long gone"


static func _where(world, id: String) -> String:
	var n: String = Lazy.l(PLACES).label(world, id)
	return ("the" + n.substr(3)) if n.begins_with("The ") else n


static func _loot(coin: int, goods: int) -> String:
	var parts := PackedStringArray()
	if coin > 0:
		parts.append("%d coin" % coin)
	if goods > 0:
		parts.append("%d goods" % goods if goods > 1 else "a thing or two")
	return Words.and_list(parts)


static func _people(n: int) -> String:
	return "one person" if n == 1 else "%d people" % n


static func _children(n: int) -> String:
	match n:
		1:
			return "a child"
		2:
			return "two children"
		3:
			return "three children"
	return "%d children" % n


static func _times(n: int) -> String:
	match n:
		1:
			return "once"
		2:
			return "twice"
	return "%d times" % n


## "12 days", "three seasons", "a year", "4 years".
static func _span(days: int, cal: Dictionary) -> String:
	var yd := Clock.year_days(cal)
	var sd := int(cal.season_days)
	if days >= yd:
		var y := days / yd
		return "a year" if y == 1 else "%d years" % y
	if days >= sd * 2:
		var s := days / sd
		return "two seasons" if s == 2 else "three seasons" if s == 3 else "%d seasons" % s
	return "%d days" % days
