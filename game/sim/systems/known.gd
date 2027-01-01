extends RefCounted
## What the household knows of the other villages (0.72; playtest: "Would be nice if in the Realms
## menu I could get a summary of what I've learned about other villages in news - they hate magic,
## how many people live there, how prosperous they are, etc.").
##
## Not omniscient: it is only ever written from what the player comes to know. News pieces the
## player learns (`heard`, from News.learn: told, overheard or seen), and a visit (`visit`, from
## News.hour: an hour stood inside a village's area sees how many live there and how well off it
## looks). News itself ages out of a head (News.KEEP_DAYS) and a head holds 24 pieces; this is the
## household's longer memory of the gist, kept per village and dated, so the Realm can say what was
## last heard and how long ago, and "nothing heard" where nothing was.
##
## Kept on the homestead entity's `ai.known` (beside the explored map, `ai.seen`: the line's, so an
## heir knows what their parent knew): {place id: {field: value}}, whole numbers and words only (a
## save carries it exactly; no format bump). Every fact has its time beside it:
##   t     the last time anything was learned of the place
##   w, wt its ways (Bent's themes, "farming,anti_magic"), from a `ways` piece; g, c its folk's grumble
##         and contentment (Bent.main_sayings' keys)
##   n, nt how many live there: a `ways` piece's `m` (0.72: a place's own people count themselves
##         in it), or a visit
##   b, bt how well off (Prosperity's band, 0..4): a `ways` piece's `b`, or a visit
##   f, ft food's dearness there, tenths (a `prices` piece)
##   v     the last visit
##   and for trouble, the time last heard: raided (rn: how many raided), hungry (store_empty),
##   ill (is: the sickness; fell_ill and outbreak), died (dnm: who), danger (dk: band, wolves,
##   greedy, pursuers; near it), strained (ss: the word), restless (the dead walked), crop (a crop lost)
## Nothing here draws on the rng or changes what anyone does.

const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const KEY := "known"
const TROUBLE_DAYS := 30      # trouble heard longer ago than this is not said on the Realm's row
const OLD_DAYS := 60          # a count or a standing older than this is said as "when last heard"
const NONE := {}
const DANGERS := ["band", "wolves", "greedy", "pursuers"]


static func _book(world) -> Dictionary:
	var home = world.entities.get(world.homestead)
	if home == null:
		return {}
	var b = home.ai.get(KEY)
	if not b is Dictionary:
		b = {}
		home.ai[KEY] = b
	return b


## The book begun, empty if there was none (0.80: a map of the cylinder the player arrives on, Atlas.arrive).
## 0.94: a land's book written by another character (a land the one before left, come to by the
## player now) is theirs, kept aside (`new_book`).
static func begin(world) -> void:
	_book(world)
	var home = world.entities.get(world.homestead)
	if home == null or world.pc < 0:
		return
	var by := int(home.ai.get(BY, -1))
	if by < 0:
		by = _writer(world)
	if by >= 0 and by != int(world.pc):
		new_book(world, by)   # (nothing is written when the book is theirs already: a crossing's save is as it was)


# --- 0.94: a new character's own book ----------------------------------------------------------
# The designer (2026-12-19): "the book of villages and the rumoured sites should start fresh for a
# new character, like the explored map and the flags; the almanac stays the family's". On a new
# character or an heir (Explore.new_eyes, from Newcomer.arrive, Succession.succeed and NewLand),
# the book (`known`) and the sites heard of (`sites_heard`, Explore) are kept aside under
# `known_of` {old id: {"known": book, "sites_heard": ids}} on the homestead entity (the last
# KEEP_PAST characters'; nothing reads them: hidden, not lost), and the new player's start from what
# they themselves carry in their head (their news, as Known.populate does for an old world; the sites
# from it on their first step, Explore._note_heard). `by` (BY) on the homestead says whose the book
# is, so a land the one before left, come to later, has theirs set aside on arrival (`begin`).
# Ties and cost: Explore.new_eyes (the same moment), News (the new player's own head). Once a
# character, a pass over their news; nothing per tick; no world.rng.
const BY := "known_by"
const KEEP_PAST := 3
const OF := "known_of"
const HEARD := "sites_heard"


static func new_book(world, old_id: int) -> void:
	var home = world.entities.get(world.homestead)
	if home == null:
		return
	var past := {}
	var b = home.ai.get(KEY)
	if b is Dictionary and not (b as Dictionary).is_empty():
		past[KEY] = b
	var h = home.ai.get(HEARD)
	if h is Array and not (h as Array).is_empty():
		past[HEARD] = h
	_keep(home, old_id, past)
	home.ai[KEY] = {}
	home.ai.erase(HEARD)
	home.ai[BY] = int(world.pc)
	var pc = world.entities.get(world.pc)   # (not pc_entity: arriving, they may not be on the land yet)
	if pc == null:
		return
	var list: Array = pc.ai.get("news", []).duplicate()
	list.sort_custom(func(x, y): return int(x.get("t", 0)) < int(y.get("t", 0)) or (int(x.get("t", 0)) == int(y.get("t", 0)) and String(x.get("id", "")) < String(y.get("id", ""))))
	for it in list:
		heard(world, it)


static func _keep(home, old_id: int, past: Dictionary) -> void:
	if past.is_empty():
		return
	var keep: Dictionary = home.ai.get(OF, {})
	keep[str(old_id)] = past
	while keep.size() > KEEP_PAST:
		keep.erase(keep.keys()[0])
	home.ai[OF] = keep


## Whose a book from before 0.94 is (no `by`): the player's if this land has seen them as the player
## (they arrived here, began here, or took over here), else -1 for "not known: someone before".
static func _writer(world) -> int:
	var pcid := int(world.pc)
	for i in range(world.events.size() - 1, -1, -1):
		var ev = world.events[i]
		if ev.kind in ["arrived_from", "arrived", "new_character", "succeeded"] and not ev.who.is_empty():
			return int(ev.who[0])
	return pcid if world.events.is_empty() else -1


## Once a world (stamp: `known_by` on the homestead entity, written only when there is something to
## put right), on load: a player who came by a new
## character or took over before 0.94 had the one before's book and sites. Theirs now: the book keeps
## only what was learned since they began (each fact by its own time; a fact from before is set
## aside with the rest), and the sites only those in their own head. Returns the one before's id, or
## -1 for nothing done.
static func retrofit(world) -> int:
	var home = world.entities.get(world.homestead)
	if home == null or home.ai.has(BY) or world.pc < 0:
		return -1
	var since := -1
	var old_id := -1
	for i in range(world.events.size() - 1, -1, -1):
		var ev = world.events[i]
		if (ev.kind == "new_character" or ev.kind == "succeeded") and ev.who.size() >= 2 and int(ev.who[0]) == int(world.pc):
			since = int(ev.t)
			old_id = int(ev.who[1])
			break
	if since < 0:
		return -1   # (no stamp: a world with no change of character loads as it was saved)
	home.ai[BY] = int(world.pc)
	var past := {}
	var b = home.ai.get(KEY)
	var mine := {}
	if b is Dictionary:
		past[KEY] = b
		for pid in b:
			var e := _since(b[pid], since)
			if not e.is_empty():
				mine[pid] = e
	var h = home.ai.get(HEARD)
	if h is Array and not (h as Array).is_empty():
		past[HEARD] = h
	_keep(home, old_id, past)
	home.ai[KEY] = mine
	home.ai.erase(HEARD)   # (filled again from the player's own news on their next step: Explore._note_heard)
	return old_id


## The facts of one entry learned at or after `t0` ({} for none).
const _PAIRS := [["w", "wt", ["g", "c"]], ["n", "nt", []], ["b", "bt", []], ["f", "ft", []], ["raided", "raided", ["rn"]],
		["hungry", "hungry", []], ["ill", "ill", ["is"]], ["died", "died", ["dnm"]], ["danger", "danger", ["dk"]],
		["strained", "strained", ["ss"]], ["restless", "restless", []], ["crop", "crop", []], ["v", "v", []]]

static func _since(e: Dictionary, t0: int) -> Dictionary:
	var out := {}
	var last := -1
	for pr in _PAIRS:
		var tf := String(pr[1])
		if e.has(pr[0]) and int(e.get(tf, -1)) >= t0:
			out[pr[0]] = e[pr[0]]
			out[tf] = e[tf]
			for k in pr[2]:
				if e.has(k):
					out[k] = e[k]
			last = maxi(last, int(e[tf]))
	if not out.is_empty():
		out["t"] = maxi(last, int(e.get("t", last)) if int(e.get("t", -1)) >= t0 else last)
	return out


## What is known of one village ({} for nothing).
static func of(world, place_id: String) -> Dictionary:
	var home = world.entities.get(world.homestead)
	if home == null:
		return NONE
	return (home.ai.get(KEY, NONE) as Dictionary).get(place_id, NONE)


## The kept entry for a village (made if new), or null for no village of the map.
static func _entry(world, place_id: String):
	if place_id == "" or place_id.begins_with("far:") or Places.is_group_home(place_id) or not world.place_ids.has(place_id):
		return null
	if world.entities.get(world.homestead) == null:
		return null
	var b := _book(world)
	var e = b.get(place_id)
	if not e is Dictionary:
		e = {}
		b[place_id] = e
	return e


## Sets `field` (and its time `tfield`) when `t` is at least as fresh as what is kept.
static func _put(e: Dictionary, field: String, tfield: String, value, t: int) -> void:
	if t >= int(e.get(tfield, -1)):
		e[field] = value
		e[tfield] = t


static func _when(e: Dictionary, field: String, t: int) -> void:
	e[field] = maxi(int(e.get(field, -1)), t)


## On load (Codec.from_dict), once: a world from before the household kept a book starts it from
## what the player carries in their head now (their news, fresh or gone stale), so an old world's
## Realm isn't blank. Marked by the book itself: a world of this build has one from the first word of
## a village the player hears, so this never runs on one (a reload is the world as it was).
static func populate(world) -> void:
	var home = world.entities.get(world.homestead)
	var pc = world.pc_entity()
	if home == null or home.ai.has(KEY) or pc == null:
		return   # (the book is begun by the first piece of a village's news: none, and there is nothing to begin)
	var list: Array = pc.ai.get("news", []).duplicate()
	list.sort_custom(func(a, b): return int(a.get("t", 0)) < int(b.get("t", 0)) or (int(a.get("t", 0)) == int(b.get("t", 0)) and String(a.get("id", "")) < String(b.get("id", ""))))
	for it in list:
		heard(world, it)


## The player has come to know `it` (News.learn, before anything else is done with it).
static func heard(world, it: Dictionary) -> void:
	var e = _entry(world, String(it.get("p", "")))
	if e == null:
		return
	var t := int(it.get("t", world.time))
	_when(e, "t", t)
	match String(it.get("k", "")):
		"ways":
			_put(e, "w", "wt", String(it.get("s", "")), t)
			for kk in ["g", "c"]:
				if t >= int(e.get("wt", -1)):
					if it.has(kk):
						e[kk] = String(it[kk])
					else:
						e.erase(kk)
			if it.has("m"):
				_put(e, "n", "nt", int(it.m), t)
			if it.has("b"):
				_put(e, "b", "bt", int(it.b), t)
		"prices":
			if it.has("f"):
				_put(e, "f", "ft", int(it.f), t)
		"raided":
			if t >= int(e.get("raided", -1)):
				e["raided"] = t
				e["rn"] = int(it.get("n", 1))
		"store_empty":
			_when(e, "hungry", t)
		"fell_ill", "outbreak":
			if t >= int(e.get("ill", -1)):
				e["ill"] = t
				e["is"] = String(it.get("s", ""))
		"died":
			if String(it.get("o", "")) == "" and t >= int(e.get("died", -1)):   # (one of a band dying near it is not the village's loss)
				e["died"] = t
				e["dnm"] = String(it.get("nm", ""))
		"band", "wolves", "greedy", "pursuers":
			if t >= int(e.get("danger", -1)):
				e["danger"] = t
				e["dk"] = String(it.k)
		"strained":
			if t >= int(e.get("strained", -1)):
				e["strained"] = t
				e["ss"] = String(it.get("s", ""))
		"restless":
			_when(e, "restless", t)
		"crop_failed":
			_when(e, "crop", t)


## Once a game hour (News.hour): the player stands in another village's area, and sees it.
static func visit(world, defs) -> void:
	var pc = world.pc_entity()
	if pc == null or not pc.alive or pc.pos == null:
		return
	var at: Dictionary = world.map.place_at(pc.pos)
	if at.is_empty():
		return
	var pid := String(at.id)
	if pid == Places.home_id(world, pc):
		return
	var e = _entry(world, pid)
	if e == null:
		return
	e["v"] = world.time
	_when(e, "t", world.time)
	var n := 0
	for o in Places.members(world, pid):
		if not o.ai.has("trader"):
			n += 1
	_put(e, "n", "nt", n, world.time)
	if n > 0:
		_put(e, "b", "bt", int(Lazy.l("res://sim/systems/prosperity.gd")._work_out(world, defs, pid).band), world.time)


# --- in words (the Realm, view/main.gd) ----------------------------------------------------------

static func _ago(world, t: int) -> String:
	var d: int = maxi(0, (int(world.time) - t) / Clock.DAY)
	if d < 1:
		return "today"
	return "%dd ago" % d


## The other villages the household knows anything of, or has seen: map places with a place entity,
## not `except` (the player's home), the known first (freshest word first), then the seen, by name.
static func villages(world, defs, except: String) -> Array:
	var Explore = Lazy.l("res://sim/systems/explore.gd")
	var b: PackedByteArray = Explore.grid(world, defs)
	var known := []
	var seen := []
	for p in world.map.places:
		var pid := String(p.id)
		if pid == except or not world.place_ids.has(pid):
			continue
		var e := of(world, pid)
		if not e.is_empty():
			known.append([int(e.get("t", -1)), pid])
		elif Explore.seen_in(b, world.map, (p.area as Rect2i).get_center()):
			seen.append([Places.label(world, pid), pid])
	known.sort_custom(func(x, y): return x[0] > y[0] or (x[0] == y[0] and String(x[1]) < String(y[1])))
	seen.sort()
	return known.map(func(x): return x[1]) + seen.map(func(x): return x[1])


## A village's summary, from what is known: {name, known: bool, line (its ways, people, how well
## off, food), trouble (recent trouble, worst first), last (when word last came), facts: [[label,
## words]] for its own sheet}. Unknown parts are left out of the line and said as "Not heard" in
## the facts.
static func summary(world, defs, place_id: String) -> Dictionary:
	var e := of(world, place_id)
	var out := {"name": Places.label(world, place_id), "known": not e.is_empty(), "line": "", "trouble": "", "last": "", "facts": []}   # (where it is: main.gd's _where_row, 1.6)
	if e.is_empty():
		out.line = "Nothing heard."
		var seen_short := short_words(world, defs, place_id)
		out.facts = ([["Short of", seen_short]] if seen_short != "" else []) + [["Word", "Nothing heard of them yet. Talk to their people, trade, or visit."]]
		return out
	var bits := PackedStringArray()
	var facts := []
	var ways := ways_words(defs, String(e.get("w", "")))
	if ways != "":
		bits.append(ways)
		var said := ways
		for kk in ["g", "c"]:
			var w: String = String(Lazy.l("res://sim/systems/bent.gd").said_words(defs, kk, String(e.get(kk, "")), 2))
			if w != "":
				said += "; some %s" % w
		facts.append(["Their ways", "%s (%s)" % [said, _ago(world, int(e.wt))]])
	else:
		facts.append(["Their ways", "Not heard."])
	if e.has("n"):
		var n := int(e.n)
		var old: bool = world.time - int(e.nt) > OLD_DAYS * Clock.DAY
		bits.append(("%d %s" % [n, "person" if n == 1 else "people"]) if n > 0 else "nobody living")
		facts.append(["People", "%s (%s%s)" % [("%d" % n) if n > 0 else "Nobody living there", "when last heard, " if old else "", _ago(world, int(e.nt))]])
	else:
		facts.append(["People", "Not heard."])
	if e.has("b") and int(e.get("n", 1)) > 0:
		var labels: Array = Lazy.l("res://sim/systems/prosperity.gd").LABELS
		var w := String(labels[clampi(int(e.b), 0, labels.size() - 1)])
		bits.append(w)
		facts.append(["How well off", "%s (%s)" % [w.substr(0, 1).to_upper() + w.substr(1), _ago(world, int(e.bt))]])
	else:
		facts.append(["How well off", "Not heard."])
	if e.has("f"):
		var f := int(e.f)
		var dear: int = int(Lazy.l("res://sim/systems/news.gd").dear_at(world))
		var fw := "food dear" if f >= dear else ("food cheap" if f <= 8 else "")
		if fw != "" and world.time - int(e.ft) <= TROUBLE_DAYS * Clock.DAY:
			bits.append(fw)
		facts.append(["Food", "%s (%s)" % ["Dear" if f >= dear else ("Cheap" if f <= 8 else "Fair"), _ago(world, int(e.ft))]])
	var troubles := []   # [time, words]
	var within: int = world.time - TROUBLE_DAYS * Clock.DAY
	if e.has("restless") and int(e.restless) >= within:
		troubles.append([int(e.restless), "the dead walked"])
	if e.has("raided") and int(e.raided) >= within:
		troubles.append([int(e.raided), "raided"])
	if e.has("ill") and int(e.ill) >= within:
		var dz := String(defs.get_def("diseases", String(e.get("is", ""))).get("label", "sickness")).to_lower()
		troubles.append([int(e.ill), dz])
	if e.has("danger") and int(e.danger) >= within:
		troubles.append([int(e.danger), {"band": "a band near", "wolves": "wolves near", "greedy": "armed men near", "pursuers": "riders near"}.get(String(e.get("dk", "")), "danger near")])
	if e.has("hungry") and int(e.hungry) >= within:
		troubles.append([int(e.hungry), "stores near empty"])
	if e.has("strained") and int(e.strained) >= within:
		troubles.append([int(e.strained), "the land %s" % String(e.get("ss", "worn"))])
	if e.has("crop") and int(e.crop) >= within:
		troubles.append([int(e.crop), "a crop lost"])
	if e.has("died") and int(e.died) >= within and String(e.get("dnm", "")) != "":
		troubles.append([int(e.died), "%s died" % String(e.dnm)])
	troubles.sort_custom(func(a, b): return a[0] > b[0])
	var tw := PackedStringArray()
	for tr in troubles:
		tw.append("%s %s" % [tr[1], _ago(world, int(tr[0]))])
	out.trouble = ", ".join(tw.slice(0, 3)).substr(0, 1).to_upper() + ", ".join(tw.slice(0, 3)).substr(1) if not tw.is_empty() else ""
	var lacks := short_words(world, defs, place_id)
	if lacks != "":   # 1.6 (village_short_of): nothing known, nothing said
		if e.has("hungry") and lacks.to_lower().contains("food"):   # (a fair price heard before their stores ran out says nothing now)
			facts = facts.filter(func(f): return f[0] != "Food" or String(f[1]).begins_with("Dear"))
		facts.append(["Short of", lacks])
	facts.append(["Trouble", ("%s." % ", ".join(tw)).substr(0, 1).to_upper() + ("%s." % ", ".join(tw)).substr(1) if not tw.is_empty() else "None heard of lately."])
	if e.has("v"):
		facts.append(["You were there", _ago(world, int(e.v))])
	out.line = (" · ".join(bits)).substr(0, 1).to_upper() + (" · ".join(bits)).substr(1) if not bits.is_empty() else "Little heard."
	out.last = "Word %s" % _ago(world, int(e.get("t", world.time)))
	out.facts = facts
	return out


## 1.6 (village_short_of; the designer, building a workshop, to know what is worth making: "Should see
## what they are short of"): what a village is short of, as far as the player knows: [[what, when]], the
## freshest first; [] for nothing known of it. Only what they have come by, none of it older than
## TROUBLE_DAYS:
##  - what they see there now, standing in the village: its food, firewood, and water (Priorities' own
##    wants, `seen`);
##  - its prices, as last heard (a `prices` piece in their head): a thing at News.dear_at times its
##    plentiful worth, the mark at which people talk of it as dear;
##  - what they were told: its stores near empty, and its people asking them for food or water.
## Driven by: the village's own wants, as they reach the player. Over-optimised: carrying what one is
## told to where it is short is a trader's living, and the price falls as it fills.
## Ties and cost: News and this book, read when a village's page opens; nothing kept.
const ASKED := {"short_food": "food", "hungry": "food", "thirsty": "water"}
const SEEN_SHORT := [["food", "food"], ["fuel", "firewood"], ["water", "water"]]

static func short_of(world, defs, place_id: String) -> Array:
	var News = Lazy.l("res://sim/systems/news.gd")
	var pc = world.pc_entity()
	var e := of(world, place_id)
	var at := {}   # what -> when last known short
	var fine := {} # what -> when last known not to be
	var dear: int = int(News.dear_at(world))
	if e.has("f"):
		(at if int(e.f) >= dear else fine)["food"] = int(e.ft)
	if e.has("hungry"):
		at["food"] = maxi(int(at.get("food", -1)), int(e.hungry))
	if e.has("f") and int(e.f) < dear and int(at.get("food", -1)) <= int(e.ft):
		at.erase("food")
	if pc != null:
		for it in pc.ai.get("news", []):
			if String(it.k) != "prices" or String(it.get("p", "")) != place_id:
				continue
			for item in it.get("w", NONE):
				if not defs.has("items", item) or float(defs.get_def("items", item).get("properties", NONE).get("nutrition", 0.0)) > 0.0:
					continue   # (food is weighed as a whole, `f`)
				var worth := float(Lazy.l("res://sim/systems/trade.gd").base_worth(defs, item)) * 10.0
				if worth > 0.0 and float(it.w[item]) * 10.0 >= worth * float(dear):
					at[defs.item_words(item, 2)] = int(it.t)   # ("hides", "wool cloaks", "iron")
		for ev in world.events:
			if ev.kind == "help_answered" and int(ev.who[0]) == pc.id and String(ev.data.get("place", "")) == place_id and ASKED.has(String(ev.data.get("need", ""))):
				var what: String = ASKED[String(ev.data.need)]
				if int(ev.t) >= int(fine.get(what, -1)):
					at[what] = maxi(int(at.get(what, -1)), int(ev.t))
		if pc.pos != null and String(world.map.place_at(pc.pos).get("id", "")) == place_id:
			var ms: Array = Places.members(world, place_id)
			var pri: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, ms[0]) if not ms.is_empty() else NONE
			for w in SEEN_SHORT:
				if pri.has(w[0]) and float(pri[w[0]].get("u", 0.0)) > 0.0:
					at[w[1]] = int(world.time)
				elif not ms.is_empty():
					at.erase(w[1])   # (seen, and they have enough)
	var out := []
	for what in at:
		if world.time - int(at[what]) <= TROUBLE_DAYS * Clock.DAY:
			out.append([what, int(at[what])])
	out.sort_custom(func(a, b): return a[1] > b[1] or (a[1] == b[1] and String(a[0]) < String(b[0])))
	return out


## `short_of` in words, each with how long ago ("Food (today), iron, and hides (3d ago)"); "" for nothing known.
static func short_words(world, defs, place_id: String) -> String:
	var list := short_of(world, defs, place_id)
	var parts := []
	for i in list.size():
		var ago := _ago(world, int(list[i][1]))
		var last: bool = i == list.size() - 1 or _ago(world, int(list[i + 1][1])) != ago
		parts.append("%s%s" % [list[i][0], " (%s)" % ago if last else ""])
	var w: String = Lazy.l("res://sim/core/words.gd").and_list(parts)
	return w.substr(0, 1).to_upper() + w.substr(1)


## A village's ways in a few words: "farmers, against magic".
static func ways_words(defs, s: String) -> String:
	if s == "":
		return ""
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var out := PackedStringArray()
	for th in s.split(","):
		if th == "anti_magic":
			out.append("against magic")
		elif th != "":
			out.append(String(Bent.theme(defs, th).get("folk", th)))
	return ", ".join(out)
