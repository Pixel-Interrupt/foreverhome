extends RefCounted
## Word gets around (0.38; design 4.4: "pressure should be readable before it hits: price
## changes and rumours act as the storyteller's voice"). Playtest: "let's do rumor and prices".
##
## News is something people **carry**, not a message the world sends the player. Each
## person's `ai.news` is a short list of pieces (whole numbers and words only, so a save
## carries it exactly):
##   {k: kind, p: place id ("" / a map place / "far:<id>"), t: when it happened,
##    h: hops from whoever saw it (0 = saw it), by: who told them (-1 = saw it),
##    a: who it's about (-1), nm: their name, s: a detail word, n: a count,
##    x, y: where (-1), w: {item: worth in tenths} for prices, f: food's dearness in tenths}
##
## Where it starts (`hour`, from the event log since the last look; `day`, each place's
## prices and stores): a death, sickness, a raid, a hungry band's camp, wolves, a crop
## lost, a birth, a newcomer, a trader on the road, a far place's hard times. Those who saw
## it know it: the people of the place it happened at, and anyone near enough to see.
##
## How it travels: a chat passes the freshest pieces each way (`Social.chatted`); a
## household shares everything of an evening; a trader tells each place they stop at
## what they carry and learns its prices; a migrant brings their far home's troubles; a
## calling friend tells the player what's going round. The player hears it the same ways,
## and someone standing by mentions something now and then (`_mention`); "Ask what's new"
## on the Talk sheet hears all of it (`ask`).
##
## What it does (needs and intents): word of a band, wolves or a raid near home lowers
## safety (`threat_near`, Standing.safety) and has an unarmed household make arms
## (Priorities); word of hard times (a far hard season, a neighbour's empty store or dear
## food) makes food worth more to whoever heard it (`dread`, Trade) and has a household
## stock more of it (Priorities): prices move before the trouble arrives.
##
## Nothing here runs in the day step or a skip: news is live talk, and old pieces simply
## age out by `world.time` (`keep_days`).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Repute := preload("res://sim/systems/repute.gd")   # 0.59

const NO_NEWS := []
const MAX_CARRIED := 24         # pieces one person carries; the stalest go first
const CHAT_TELLS := 2           # pieces each side draws out in a chat, at Social 0
const CHAT_TELLS_BEST := 4      # 1.3 (social_information): ...and at the best Social (Social.knack 1), evenly between
const CALLER_TELLS := 3         # a calling friend
const STRANGER_TELLS := 1       # "Ask what's new" of someone who doesn't know you well, at Social 0 (1.3: was 2 for everyone)
const STRANGER_POWER := 2.0     # 1.3: ...rising as the knack squared, so to all of it (MAX_CARRIED) at the best Social: about 2 at Social 5, 5 at 10, 9 at 15
const TELL_ALL_AT := 30.0       # someone who thinks this well of you tells all of it, at Social 0 (and matters: someone close)
const TELL_ALL_AT_BEST := 10.0  # 1.3: ...falling evenly to this at the best Social
const MENTION_WITHIN := 3       # tiles: someone this close may mention something
const MENTION_REST := Clock.DAY # each person mentions something unasked once a day, to a player of Social 0
const MENTION_SOONER := 0.5     # 1.3: ...that day shortened by up to this part at the best Social (twice a day)
const SEE_WITHIN := 8           # tiles: who saw it happen (a death, a raid)
const SIGHT_WITHIN := 20        # tiles: who saw wolves or a camp
const NEAR_HOME := 60           # tiles from home: a threat this close matters
const EVENING_HOUR := 20        # a household shares what it heard
const TOASTS_A_DAY := 3         # unasked news the screen says aloud; the rest waits in the sheet
const THREAT_SAFETY_KINDS := ["band", "wolves", "raided", "waylaid", "far_band", "greedy", "pursuers",
		"sighted"]   # (0.39: the storyteller's bands; 0.40: a band sighted from the watchtower, story.gd)
const STORY_KINDS := ["greedy", "pursuers", "tribute", "plea", "outbreak",
		"sighted"]   # 0.39: the storyteller's word: always said aloud
const HARD_KINDS := ["store_empty", "far_hard", "far_empty", "far_abandoned"]
const DREAD := 1.2              # food's worth to someone who has heard of hard times
const DREAD_SHARE := 1.25       # and how much more a household wants in store
const THREAT_DAYS := 4          # word of a threat unsettles for this long
const DREAD_DAYS := 6           # and of hard times

## How long a kind of news is worth telling, in days.
const KEEP_DAYS := {
	"died": 12, "born": 12, "orphans": 12, "joined": 12, "fell_ill": 6, "raided": 8, "band": 6, "far_band": 6,
	"waylaid": 20,   # 1.6: somebody robbed on the road (systems/waylay.gd)
	"wolves": 4, "livestock_killed": 6, "crop_failed": 8, "store_empty": 5, "prices": 8,
	"trader": 3, "far_hard": 20, "far_empty": 12, "far_abandoned": 30,
	"greedy": 4, "pursuers": 4, "tribute": 3, "plea": 4, "outbreak": 10,   # 0.39: the storyteller (story.gd)
	"ore": 30,   # 0.96: word of ore to be had (tales.gd), not always true
	"seam": 40,   # 1.2: a new seam of silver struck in the hills (systems/seams.gd)
	"herd": 20,   # 1.6: feral beasts seen, and where (systems/herd_tales.gd)
	"way": 30,   # 1.6: where a village is, about (systems/whereabouts.gd): only the player keeps it as news
	"site": 30,   # 0.40: a site in the wilds (explore.gd), told of while it stands unsearched
	"sighted": 2,   # 0.40: from the watchtower (story.gd, systems/buildings.gd)
	"strained": 10, "restless": 8,   # 0.50: the land worn by casting, and the dead walking (systems/strain.gd)
	"resents": 15,   # 1.5: a village jealous of a rich neighbour who shares nothing (systems/outlaws.gd)
	"border": 8,   # 0.78: a neighbour's border closing in (systems/culture.gd)
	"year": 6,   # 0.50: the signs for the coming season (systems/years.gd)
	"old_ways": 20,   # 0.86: word that the old ways keep a place fed (systems/hollow.gd)
	"assault": 10,   # 0.50.3: an unprovoked attack (Combat._assault)
	"sally": 8,   # 0.66: a sally against a band, and what came of it (systems/sally.gd)
	"decided": 12, "trip": 8, "seeker": 20,   # (0.96: a village's seeker sent off, systems/seek.gd)
	   # 0.67: what a stand-in decided while the head was out with a band; a band's trip and what came of it (systems/trip.gd)
	"ways": 40,   # 0.54: what a village is given to (systems/bent.gd): {s: its themes, "farming,mercantile"}
	"master": 120,   # 0.99: word of a master of an apprentice's skill (systems/apprentice.gd)
	"repute": 120,   # 0.59: what someone is known for (systems/repute.gd): fades sooner by its strength
	"founded": 20,   # 0.83: someone struck out and founded a village of their own (systems/strikeout.gd)
	"market": 5,   # 1.3: a village's next market day (systems/mercantile.gd): {d: the day it falls on}
}

const NONE := {}

static var off := false   # benchmarks only: a world with no news at all


# --- what someone knows ------------------------------------------------------------------

## Standing conditions: one piece per place, kept current (a fresher reading replaces the
## old one quietly, and is news only the first time).
const STANDING := ["master", "prices", "store_empty", "far_hard", "far_empty", "far_abandoned", "site", "strained", "year", "ways", "repute", "old_ways", "ore", "seam", "market", "herd", "way"]   # (1.6: herd, a piece each; 1.3: market; 1.2: seam; 0.96: ore; 0.86: old_ways; 0.40: site; 0.50: strained, year; 0.54: ways; 0.59: repute)


static func key(it: Dictionary) -> String:
	if it.has("id"):
		return it.id   # worked out once, when it was first learned
	if String(it.k) == "site" or String(it.k) == "ore" or String(it.k) == "seam":   # 0.40: one piece a site (explore.gd), whoever tells it (0.96: a tale of ore likewise)
		return "%s|%d|%d" % [String(it.k), int(it.get("x", -1)), int(it.get("y", -1))]
	if String(it.k) == "repute":   # 0.59: one piece a person and kind of deed (repute.gd), wherever it was done
		return "repute|%d|%s" % [int(it.get("a", -1)), String(it.get("s", ""))]
	if String(it.k) in STANDING:
		return "%s|%s|%s" % [it.k, it.p, "" if it.k == "prices" else String(it.get("s", ""))]
	return "%s|%s|%d|%s|%d" % [it.k, it.p, int(it.get("a", -1)), String(it.get("s", "")), Clock.day(int(it.t))]


static func fresh(world, it: Dictionary) -> bool:
	if world.time - int(it.t) > int(KEEP_DAYS.get(String(it.k), 7)) * Clock.DAY:
		return false
	return String(it.k) != "repute" or Repute.fresh(world, it)   # 0.59: a name lasts by its strength, and only while they live


## What `e` carries that is still worth telling, freshest first.
static func carried(world, e) -> Array:
	var out := []
	for it in e.ai.get("news", []):
		if fresh(world, it):
			out.append(it)
	out.sort_custom(func(a, b): return int(a.t) > int(b.t))
	return out


static func knows(e, k: String) -> bool:
	for it in e.ai.get("news", []):
		if key(it) == k:
			return true
	return false


## `e` comes to know `it` (told by `by`, or saw it if -1). True if it was news to them; a
## fresher reading of prices replaces an older one.
static func learn(world, e, it: Dictionary, by := -1) -> bool:
	if e == null or not e.alive or e.kind != "person" or e.ai.has("undead") or not fresh(world, it):
		return false
	if String(it.k) == "way":   # 1.6: anyone else just knows the way from then on
		if e.id != world.pc:
			return Lazy.l("res://sim/systems/whereabouts.gd").learned(world, e, String(it.p))
		Lazy.l("res://sim/systems/whereabouts.gd").heard(world, it)
	if int(it.get("f", 0)) == 1 and (String(it.k) == "site" or String(it.k) == "ore") and not knows(e, key(it)) \
			and (Lazy.l("res://sim/systems/tales.gd").disproved(world, world._defs, e, it) or Lazy.l("res://sim/systems/tales.gd").sees_through(world, world._defs, e, it, by)):
		return false   # 1.7 (maps_stop_rumours): they know that ground, and it isn't there   # 1.3 (social_information): a false tale seen through is not taken in (tales.gd)
	if e.id == world.pc:   # 0.72: the household remembers the gist of what it hears of other villages (Menu → Realm)
		Lazy.l("res://sim/systems/known.gd").heard(world, it)
		if String(it.k) == "herd":   # 1.6: marked on the land map (herd_tales.gd)
			Lazy.l("res://sim/systems/herd_tales.gd").heard(world, it)
	var k := key(it)
	var list: Array = e.ai.get("news", [])
	for i in list.size():
		if key(list[i]) == k:
			if String(it.k) in STANDING and int(it.t) > int(list[i].t):
				var old: Dictionary = list[i]
				list[i] = _copy(world, it, by)
				if it.k != "prices":
					list[i]["got"] = int(old.get("got", world.time))   # still the same old news
					list[i]["by"] = int(old.get("by", -1))
					list[i]["h"] = int(old.get("h", 0))
					_stamp(world, e, it)
					if it.k == "repute":   # 0.59: a fresher word of a name: hearsay worked out again
						Repute.heard(world, e, list[i], false)
					return false
				_stamp(world, e, it)
				list[i]["was"] = old.get("w", NONE).duplicate()   # the reading before: which way prices are moving
				list[i]["wf"] = int(old.get("f", 10))
				# Told again what things cost: news only when food has turned dear, or cheap again.
				var dear := dear_at(world)
				if e.id == world.pc and by >= 0 and (int(it.get("f", 0)) >= dear) != (int(old.get("f", 0)) >= dear):
					_heard(world, e, list[i], by)
				return true
			return false
	list.append(_copy(world, it, by))
	if list.size() > MAX_CARRIED:
		# 0.57 (playtest: Tamsin's "Ask what's new (2 you haven't heard)" leads to "Tamsin hasn't
		# heard anything you haven't heard"): what has gone stale goes first, then the oldest (it
		# was the oldest only, so 14 stale pieces of Yara's 24 held the slots, and what Tamsin
		# told her that was older than the rest was dropped as it was learned). `_before`'s order,
		# which `would_keep` reads too, so the count on the button is what asking brings.
		list = _trim(world, list)
	e.ai["news"] = list
	var kept := list.filter(func(x): return key(x) == k)
	if kept.is_empty():
		return false   # staler than everything they carry
	_stamp(world, e, it)
	if String(it.k) == "waylaid":
		Lazy.l("res://sim/systems/waylay.gd").heard(world, e, it)   # 1.6: their village knows the road is dangerous
	if String(it.k) == "repute":   # 0.59: hearing of someone sets a stranger's regard (repute.gd)
		Repute.heard(world, e, kept[0], true)
	if String(it.k) == "trip" and String(it.get("s", "")) == "nothing" and int(it.get("x", -1)) >= 0:   # 1.7: somebody looked, and it wasn't there
		Lazy.l("res://sim/systems/tales.gd").looked_into(world, world._defs, [e], Vector2i(int(it.x), int(it.y)), "ore" if String(it.get("o", "")) == "prospect" else "site", false)
	if e.id == world.pc and by >= 0:
		_heard(world, e, kept[0], by)
	return true


## 0.59: a full head keeps MAX_CARRIED pieces of news (`_before`'s order) and, besides them, up to
## `repute.carried` names (the strongest: Repute.keep_before), so names don't crowd out the news nor
## the news the names. With no names carried, exactly as before.
static func _trim(world, list: Array) -> Array:
	var names := []
	var rest := []
	for x in list:
		(names if String(x.k) == "repute" else rest).append(x)
	# 0.79 (speed: a raid's deaths had every witness with a full head sort their news, two `fresh`
	# and two keys a comparison: ~0.5 s of an hour's news on a loaded dev PC): each piece's terms of
	# `_before` (and of Repute.keep_before for the names) worked out once, compared as they compare,
	# so the sort is asked the same questions and gives the same order
	if rest.size() > MAX_CARRIED:
		var dec := []
		for x in rest:
			dec.append([fresh(world, x), int(x.t), key(x), x])
		dec.sort_custom(func(a, b): return a[0] if a[0] != b[0] else (a[1] > b[1] if a[1] != b[1] else a[2] < b[2]))
		rest = []
		for i in MAX_CARRIED:
			rest.append(dec[i][3])
	var most := _names_carried(world)
	if names.size() > most:
		var decn := []
		for x in names:
			decn.append([Repute.piece_n(world, x) if Repute.fresh(world, x) else -1.0, String(x.get("id", "")), x])
		decn.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
		names = []
		for i in most:
			names.append(decn[i][2])
	if names.is_empty():
		return rest
	return rest + names


static func _names_carried(world) -> int:
	return int(Repute.cfg(world._defs).get("carried", 12)) if world._defs != null else 12


## The order a full list keeps pieces in: the fresh before the stale, then the newest, then by key.
static func _before(world, a: Dictionary, b: Dictionary) -> bool:
	var fa := fresh(world, a)
	if fa != fresh(world, b):
		return fa
	if int(a.t) != int(b.t):
		return int(a.t) > int(b.t)
	return key(a) < key(b)


## 0.57: whether `e` learning `it` would keep it (its list not so full of fresher things that it
## goes again at once): what "you haven't heard" counts.
static func would_keep(world, e, it: Dictionary) -> bool:
	var list: Array = e.ai.get("news", [])
	var name := String(it.k) == "repute"   # 0.59: names are kept apart from the news (_trim)
	var most := _names_carried(world) if name else MAX_CARRIED
	var ahead := 0
	var same := 0
	for x in list:
		if (String(x.k) == "repute") != name:
			continue
		same += 1
		if (Repute.keep_before(world, x, it) if name else _before(world, x, it)):
			ahead += 1
	return same < most or ahead < most


## 0.57: the pieces `from` carries that `to` hasn't heard and would keep: what asking brings
## (Ask what's new's count on the screen reads this, so the two agree).
static func untold(world, from, to) -> Array:
	var out := []
	for it in carried(world, from):
		if not knows(to, key(it)) and would_keep(world, to, it):
			out.append(it)
	if to.id == world.pc:   # 1.6: and where villages are
		for pid in Lazy.l("res://sim/systems/whereabouts.gd").untold(world, world._defs, from):
			out.append(Lazy.l("res://sim/systems/whereabouts.gd").piece(world, pid))
	return out


static func _copy(world, it: Dictionary, by: int) -> Dictionary:
	var c := it.duplicate(true)
	c.erase("was")
	c["id"] = key(it)
	c["by"] = by
	c["got"] = world.time   # when this person heard it
	if by >= 0:
		c["h"] = int(it.get("h", 0)) + 1
	return c


## `from` tells `to` up to `most` pieces `to` hasn't heard (the freshest; what matters to
## `to` first). Returns how many were news.
static func tell(world, defs, from, to, most: int) -> int:
	if from == null or to == null or from.id == to.id or not from.alive or not to.alive:
		return 0
	world._defs = defs
	var told := 0
	var mine := []
	for it in carried(world, from):   # only what's new to them, so the sorting is short
		if not knows(to, key(it)):
			mine.append(it)
	if mine.is_empty() and to.id != world.pc:
		return 0
	if to.id == world.pc and mine.size() > most:
		var first := []
		var rest := []
		for it in mine:
			(first if matters(world, defs, to, it) else rest).append(it)
		mine = first + rest
	for it in mine:
		if told >= most:
			break
		if learn(world, to, it, from.id):
			told += 1
	if to.id == world.pc and told < most:   # 1.6: and where the villages they know are
		told += Lazy.l("res://sim/systems/whereabouts.gd").tell(world, defs, from, most - told)
	return told


## Everything one person knows passes to the other, both ways (a household's evening).
static func share(world, a, b) -> void:
	for it in carried(world, a):
		learn(world, b, it, a.id)
	for it in carried(world, b):
		learn(world, a, it, b.id)


## A chat (Social.chatted, both tiers): the freshest pieces each way. 0.99 (chat_wears): `w`, what
## the chat counts for (a third chat with someone today a quarter): CHAT_TELLS x it, at least one;
## the prices of home only on a chat that counts in full.
## 1.3 (social_information): each side draws out more with its own Social (`chat_tells`).
static func chatted(world, defs, a, b, w := 1.0) -> void:
	if world.skipping or off or w <= 0.0:
		return
	var na := chat_tells(defs, a, w)   # what a hears
	var nb := chat_tells(defs, b, w)   # what b hears
	var ha := Places.home_id(world, a)
	var hb := Places.home_id(world, b)
	if ha != "" and hb != "" and ha != hb and Lazy.l("res://sim/systems/mercantile.gd").partners(world, ha, hb):
		na = MAX_CARRIED   # 1.3 (trading_partners): partners' people tell each other everything
		nb = MAX_CARRIED
	tell(world, defs, a, b, nb)
	tell(world, defs, b, a, na)
	Lazy.l("res://sim/systems/whereabouts.gd").chatted(world, a, b)   # 1.6: and one place each way the other didn't know the way to
	Repute.chatted(world, defs, a, b, w)   # 0.59: and what people are known for
	if w >= 1.0:
		_prices_of_home(world, defs, a, b)
		_prices_of_home(world, defs, b, a)


## 1.3 (social_information): the pieces `hearer` draws out of a chat that counts for `w`: CHAT_TELLS
## at Social 0, rising evenly with Social.knack to CHAT_TELLS_BEST; times `w`, at least one.
static func chat_tells(defs, hearer, w := 1.0) -> int:
	var per := float(CHAT_TELLS) + float(CHAT_TELLS_BEST - CHAT_TELLS) * Social.knack(defs, hearer)
	return maxi(1, roundi(per * w))


## 1.3 (social_information; the designer: "Make ask what's new more effective with higher social level
## and less effective with lower"): what a stranger tells `asker`: STRANGER_TELLS at Social 0, rising as
## the knack to STRANGER_POWER to all they know (MAX_CARRIED) at the best.
static func stranger_tells(defs, asker) -> int:
	var k := Social.knack(defs, asker)
	return STRANGER_TELLS + roundi(float(MAX_CARRIED - STRANGER_TELLS) * pow(k, STRANGER_POWER))


## 1.3: the regard at which someone tells `asker` all of it: TELL_ALL_AT at Social 0, falling evenly
## to TELL_ALL_AT_BEST at the best.
static func tell_all_at(defs, asker) -> float:
	return lerpf(TELL_ALL_AT, TELL_ALL_AT_BEST, Social.knack(defs, asker))


## Whether `teller` tells `asker` everything they know when asked (the Talk sheet's count reads it too).
static func opens_up(world, defs, teller, asker) -> bool:
	return Social.opinion(world, teller.id, asker.id) >= tell_all_at(defs, asker)


## "Ask what's new": a stranger tells a thing or two (more with the asker's Social), someone who
## thinks well of you all of it (sooner with it). The number told.
static func ask(world, defs, asker, target) -> int:
	var most := MAX_CARRIED if opens_up(world, defs, target, asker) else stranger_tells(defs, asker)
	var way: Array = Lazy.l("res://sim/systems/whereabouts.gd").untold(world, defs, target) if asker.id == world.pc else []
	var n := tell(world, defs, target, asker, most)
	if not way.is_empty() and Lazy.l("res://sim/systems/whereabouts.gd").untold(world, defs, target).size() == way.size():   # 1.6: where one village is, whatever else they say
		n += Lazy.l("res://sim/systems/whereabouts.gd").tell(world, defs, target, 1)
	if _prices_of_home(world, defs, target, asker):
		n += 1
	world.record("asked_news", [asker.id, target.id], {"told": n})
	return n


## Anyone can tell you what things cost at home: their place's prices as they are now.
static func _prices_of_home(world, defs, from, to) -> bool:
	var home := Places.home_id(world, from)
	if home == "" or Places.is_group_home(home) or not world.place_ids.has(home):
		return false
	if home == Places.home_id(world, to):
		return false   # they know what things cost at their own home
	var it := prices_of(world, defs, home)
	return not it.is_empty() and learn(world, to, it, from.id)


# --- what it means -----------------------------------------------------------------------

## Where a piece of news happened: its own spot, else its place's middle, else none.
static func where(world, it: Dictionary) -> Vector2i:
	if int(it.get("x", -1)) >= 0:
		return Vector2i(int(it.x), int(it.y))
	var p := String(it.get("p", ""))
	if p != "" and not p.begins_with("far:"):
		var r := Places.area(world, p)
		if r.size != Vector2i.ZERO:
			return r.position + r.size / 2
	return Vector2i(-1, -1)


static func _home_spot(world, e) -> Vector2i:
	var r: Rect2i = Places.home_area(world, e)
	if r.size != Vector2i.ZERO:
		return r.position + r.size / 2
	return e.pos if e.pos != null else Vector2i(-1, -1)


## Has `e` heard of a band, wolves or a raid near their home in the last few days? Kept as
## a stamp on learning (`ai.threat_until`, a whole number), so the check is one compare:
## safety asks it for everyone, every minute.
static func threat_near(world, e) -> bool:
	return world.time < int(e.ai.get("threat_until", 0))


## Stamps what a newly learned piece means for `e`: a threat near home, hard times.
static func _stamp(world, e, it: Dictionary) -> void:
	var k := String(it.k)
	if k in THREAT_SAFETY_KINDS and _threat_near(world, e, [it]):
		e.ai["threat_until"] = maxi(int(e.ai.get("threat_until", 0)), int(it.t) + THREAT_DAYS * Clock.DAY)
	if k in HARD_KINDS or (k == "prices" and int(it.get("f", 0)) >= dear_at(world) and String(it.p) != Places.home_id(world, e)) \
			or (k == "year" and String(it.get("s", "")) == "lean"):   # 0.50: a lean season foretold: food is worth more
		e.ai["dread_until"] = maxi(int(e.ai.get("dread_until", 0)), int(it.t) + DREAD_DAYS * Clock.DAY)


static func _threat_near(world, e, list: Array) -> bool:
	var home := _home_spot(world, e)
	if home.x < 0:
		return false
	for it in list:
		if not String(it.k) in THREAT_SAFETY_KINDS or world.time - int(it.t) > THREAT_DAYS * Clock.DAY:
			continue
		var at := where(world, it)
		if at.x >= 0 and absi(at.x - home.x) <= NEAR_HOME and absi(at.y - home.y) <= NEAR_HOME:
			return true
	return false


## Hard times heard of (a far place's hard season or empty store, a neighbour's empty
## store, food dear somewhere): food is worth DREAD times as much to them.
static func dread(world, e) -> float:
	return DREAD if e != null and world.time < int(e.ai.get("dread_until", 0)) else 1.0


## Food this dear against plenty (tenths) is hard times: config `trade.rumour_at`.
static func dear_at(world) -> int:
	return roundi(float(world._defs.config.trade.rumour_at) * 10.0) if world._defs != null else 20


## Would the player want to be told this out loud? Threats near home, anything at home or
## about someone they're close to, hard times anywhere, prices where food is dear.
static func matters(world, defs, pc, it: Dictionary) -> bool:
	var k := String(it.k)
	if k in STORY_KINDS:   # 0.39: what the storyteller sends is always worth saying
		return true
	if k == "site" or k == "ore" or k == "seam":   # 0.40: a site the household hasn't seen yet is worth saying aloud (0.96: and ore)
		return not Lazy.l("res://sim/systems/explore.gd").seen(world, defs, where(world, it))
	if k == "herd":   # 1.6: worth saying aloud while it's marked, near enough to go and look
		var hs := where(world, it)
		var hh := _home_spot(world, pc)
		return hh.x >= 0 and maxi(absi(hs.x - hh.x), absi(hs.y - hh.y)) <= NEAR_HOME * 2 \
				and Lazy.l("res://sim/systems/herd_tales.gd").unseen(world).any(func(r): return String(r[0]) == key(it))
	if k == "market":   # 1.3: a market day is told quietly (the News sheet has it)
		return false
	var home := Places.home_id(world, pc)
	if k == "ways":   # 0.54: worth saying aloud to a caster, of somewhere turned against magic
		return String(it.get("p", "")) != home and "anti_magic" in String(it.get("s", "")).split(",") and not pc.spells.is_empty()
	if String(it.get("p", "")) == home and home != "":
		return true
	if k in HARD_KINDS or k == "far_band" or k == "year":   # (0.50: the signs for the season)
		return true
	if k in THREAT_SAFETY_KINDS:
		var at := where(world, it)
		var h := _home_spot(world, pc)
		return at.x < 0 or h.x < 0 or (absi(at.x - h.x) <= NEAR_HOME * 2 and absi(at.y - h.y) <= NEAR_HOME * 2)
	if k == "prices":   # only when food has turned dear there (not each time it's told)
		return int(it.get("f", 0)) >= dear_at(world) and int(it.get("wf", 0)) < dear_at(world)
	if k == "trader":
		return trader_near(world, pc, it)
	if int(it.get("a", -1)) >= 0 and (Social.opinion(world, pc.id, int(it.a)) >= TELL_ALL_AT or not Social.bonds_between(world, pc.id, int(it.a)).is_empty()):
		return true
	return false


## The crops `e` has lately heard blight took ({crop: true}): they sow less of them (Soil.weigh).
static func blights(world, e) -> Dictionary:
	var out := {}
	for it in e.ai.get("news", NO_NEWS):
		if String(it.k) == "crop_failed" and String(it.get("nm", "")) == "blight" and fresh(world, it):
			out[String(it.get("s", ""))] = true
	return out


## 0.45 (playtest: Aldith came "just to tell me there was a trader on the road"): a trader is
## worth saying aloud only near home (within NEAR_HOME x 2, as a threat is); one at a far
## gate waits quietly in the News sheet.
static func trader_near(world, pc, it: Dictionary) -> bool:
	var at := where(world, it)
	var h := _home_spot(world, pc)
	return at.x < 0 or h.x < 0 or (absi(at.x - h.x) <= NEAR_HOME * 2 and absi(at.y - h.y) <= NEAR_HOME * 2)


## 1.5 (news_count): what the News tab opens with, and so the number on the menu: what someone told the
## player since they last looked, but not what they saw themselves or was said aloud as they heard it.
static func unread(world, pc) -> Array:
	var since := int(pc.ai.get("news_read_at", 0))
	return carried(world, pc).filter(func(it): return it.k != "prices" and int(it.get("got", 0)) > since and int(it.get("by", -1)) >= 0 and int(it.get("said", 0)) == 0)


## 1.5: the prices told since the player last looked at them.
static func unread_prices(world, pc) -> Array:
	var since := int(pc.ai.get("prices_read_at", pc.ai.get("news_read_at", 0)))
	return carried(world, pc).filter(func(it): return it.k == "prices" and int(it.get("got", 0)) > since and int(it.get("by", -1)) >= 0)


# --- the player hears ----------------------------------------------------------------------

static func _heard(world, pc, it: Dictionary, by: int) -> void:
	var defs = world._defs
	var loud := defs != null and matters(world, defs, pc, it) and (String(it.k) in STORY_KINDS or _toast_free(world))
	var data := it.duplicate(true)
	data["loud"] = loud
	if loud:
		it["said"] = 1   # 0.53: said aloud as it was heard; the News sheet doesn't count it new
	world.record("heard", [pc.id, by], data, loud and it.k != "prices")


static func _toast_free(world) -> bool:
	var home = world.entities.get(world.homestead)
	if home == null:
		return true
	var d: Array = home.ai.get("news_toasts", [-1, 0])
	var today := Clock.day(world.time)
	if int(d[0]) != today:
		d = [today, 0]
	if int(d[1]) >= TOASTS_A_DAY:
		return false
	home.ai["news_toasts"] = [today, int(d[1]) + 1]
	return true


# --- where it starts -----------------------------------------------------------------------

## Once a game hour (Sim.step): what happened since the last look becomes news for those
## who saw it; traders and migrants bring theirs; a household shares of an evening; someone
## near the player may mention something.
static func hour(world, defs) -> void:
	if world.skipping or off:
		return
	world._defs = defs
	var home = world.entities.get(world.homestead)
	if home == null:
		return
	var since: int = int(home.ai.get("news_seen", -1))
	if since < world.time - 2 * Clock.DAY:
		since = world.time - Clock.HOUR   # a fresh world, or just back from a skip: nothing stale
	_origins(world, defs, since)
	home.ai["news_seen"] = world.time
	_travellers(world, defs)
	Lazy.l("res://sim/systems/known.gd").visit(world, defs)   # 0.72: a village the player stands in is seen
	if Clock.hour(world.time) == EVENING_HOUR:
		_evening(world, defs)
	_mention(world, defs)


## The event log since `since`, newest last.
static func _origins(world, defs, since: int) -> void:
	var start: int = world.events.size()
	while start > 0 and int(world.events[start - 1].t) > since:
		start -= 1
	for i in range(start, world.events.size()):
		var ev: Dictionary = world.events[i]
		_from_event(world, defs, ev)
		Repute.from_event(world, defs, ev)   # 0.59: a deed done becomes word of the doer (repute.gd)
		Lazy.l("res://sim/systems/gods.gd").from_event(world, defs, ev)   # 0.81: a taboo broken


static func _from_event(world, defs, ev: Dictionary) -> void:
	var who: Array = ev.who
	var d: Dictionary = ev.data
	var t := int(ev.t)
	match String(ev.kind):
		"died":
			var e = world.entities.get(int(who[0])) if not who.is_empty() else null
			if e == null or e.kind != "person" or e.ai.has("trader"):
				return
			var p := _place_of(world, e)
			var it := {"k": "died", "p": p, "t": t, "a": e.id, "nm": e.name, "s": String(d.get("cause", ""))}
			# 0.45 (playtest: "the bandits are listed as 'of the homestead'"): someone of no village (a
			# band's, a wanderer) is told by where they died, never as of that place: `o` the band's
			# name (from the death: their bond to it is gone by now), `u` 1 for no village of their own.
			var home := Places.home_id(world, e)
			if home == "" or Places.is_group_home(home) or String(d.get("band", "")) != "":
				it["u"] = 1
				if String(d.get("band", "")) != "":
					it["o"] = String(d.band)
			_witnessed(world, it, e.pos, SEE_WITHIN)
		"fell_ill":
			var e = world.entities.get(int(who[0])) if not who.is_empty() else null
			if e == null:
				return
			_witnessed(world, {"k": "fell_ill", "p": _place_of(world, e), "t": t, "a": e.id, "nm": e.name, "s": String(d.get("disease", ""))}, e.pos, 2)
		"assaulted":   # 0.50.3: someone set on another unprovoked (Combat._assault): seen, and told at the victim's home
			var a = world.entities.get(int(who[0])) if who.size() > 0 else null
			var v = world.entities.get(int(who[1])) if who.size() > 1 else null
			if a == null or v == null:
				return
			var p := String(d.get("place", ""))   # (their home when it happened: by the hour's turn they may be dead and homeless)
			var at := Vector2i(int(d.get("x", -1)), int(d.get("y", -1)))   # (where it happened, not where they are now)
			if p == "" and at.x >= 0:
				p = _nearest_place(world, at)
			var it := {"k": "assault", "p": p, "t": t, "a": a.id, "nm": a.name, "s": v.name}
			_witnessed(world, it, at if at.x >= 0 else null, SEE_WITHIN)
			for i in range(1, who.size()):   # the one attacked and those who saw it, wherever they are now
				if int(who[i]) != a.id:
					learn(world, world.entities.get(int(who[i])), it)
		"decided":   # 0.67: a stand-in's answer (systems/trip.gd): known at once at home, but not by those out with the band
			if int(d.get("si", -1)) < 0 or who.is_empty():
				return
			var sw = world.entities.get(int(who[0]))
			var dp := String(d.get("place", ""))
			if sw == null or dp == "":
				return
			var it := {"k": "decided", "p": dp, "t": t, "a": sw.id, "nm": sw.name, "s": String(d.get("choice", "")), "o": String(d.get("kind", "")),
					"wn": String(d.get("nm", ""))}
			var Trip = Lazy.l("res://sim/systems/trip.gd")
			for m in Places.members(world, dp):
				if not Trip.out_with_band(world, m):
					learn(world, m, it)
		"trip_over":   # 0.67: a band's trip, told at its leader's home and by whoever saw it end
			var tl = world.entities.get(int(who[0])) if not who.is_empty() else null
			if tl == null or String(d.get("outcome", "")) in ["called_off", "never_out", "arrived"]:
				return
			var tit := {"k": "trip", "p": String(d.get("place", "")), "t": t, "a": tl.id, "nm": tl.name, "s": String(d.get("outcome", "")),
					"n": int(d.get("n", 0)), "o": String(d.get("k", "")), "wn": String(d.get("nm", ""))}
			if String(d.get("sk", "")) != "":
				tit["sk"] = String(d.sk)   # 0.96: what was sought
			if String(d.get("k", "")) == "prospect" or String(d.get("outcome", "")) == "nothing":   # 0.96: the tale's spot, so word of nothing found there stops others going (systems/prospect.gd; 1.7: or a ruin's)
				tit["x"] = int(d.get("x", -1))
				tit["y"] = int(d.get("y", -1))
			_witnessed(world, tit, tl.pos, SEE_WITHIN)
		"trip_out", "seek_far":   # 0.96: a village sends someone to learn a skill it lacks: known at home, and travels (systems/seek.gd)
			var sl = world.entities.get(int(who[0])) if not who.is_empty() else null
			if sl == null or sl.id == world.pc or (String(ev.kind) == "trip_out" and String(d.get("k", "")) != "seek"):
				return
			var sp := String(d.get("place", ""))
			if sp == "":
				return
			_witnessed(world, {"k": "seeker", "p": sp, "t": t, "a": sl.id, "nm": sl.name, "s": String(d.get("to", "")) if String(ev.kind) == "trip_out" else String(d.get("sk", ""))}, null, 0)
		"sally_over":   # 0.66: told at the place it went out from, and by those who saw it
			var lead = world.entities.get(int(who[0])) if not who.is_empty() else null
			if lead == null or String(d.get("outcome", "")) == "called_off":
				return
			_witnessed(world, {"k": "sally", "p": String(d.get("place", "")), "t": t, "a": lead.id, "nm": lead.name, "s": String(d.get("outcome", "")),
					"n": int(d.get("n", 0)), "o": String(d.get("nm", ""))}, lead.pos, SEE_WITHIN)
		"raided":
			var from := String(d.get("from", ""))
			var e = world.entities.get(int(who[0])) if not who.is_empty() else null
			_witnessed(world, {"k": "raided", "p": from, "t": t, "a": int(who[0]) if not who.is_empty() else -1,
					"nm": e.name if e != null else String(d.get("nm", "")), "n": int(d.get("band", 1))}, null, 0)
		"waylaid":   # 1.6: known to the robbed, and to whoever was near enough to see
			var v = world.entities.get(int(who[1])) if who.size() > 1 else null
			var at := Vector2i(int(d.get("x", -1)), int(d.get("y", -1)))
			var it := {"k": "waylaid", "p": String(d.get("near", "")), "t": t, "a": v.id if v != null else -1, "nm": v.name if v != null else "", "s": String(d.get("how", "")),
					"o": String(d.get("nm", "")), "n": 1 if not d.get("taken", NONE).is_empty() or d.has("beasts") else 0, "x": at.x, "y": at.y, "c": int(d.get("n", 2))}
			for i in range(1, who.size()):
				learn(world, world.entities.get(int(who[i])), it)
			for e in world.living_people():
				if e.tier == 1 and e.pos != null and absi(e.pos.x - at.x) <= SEE_WITHIN and absi(e.pos.y - at.y) <= SEE_WITHIN:
					learn(world, e, it)
		"band_formed":
			if bool(d.get("story", false)):
				return   # 0.39: the storyteller's band: its word is its own (story.gd `_word`)
			var g = world.entities.get(int(d.get("group", -1)))
			if g == null or g.pos == null:
				return
			_witnessed(world, {"k": "band", "p": _nearest_place(world, g.pos), "t": t, "a": int(g.id), "nm": String(d.get("name", "")),
					"n": who.size(), "x": g.pos.x, "y": g.pos.y}, g.pos, SIGHT_WITHIN, String(d.get("from", "")))
		"far_band":
			var at := _gate_spot(world, defs, String(d.get("gate", "")))
			var fb := {"k": "far_band", "p": _nearest_place(world, at) if at.x >= 0 else "", "t": t, "nm": String(d.get("from_name", "")),
					"n": int(d.get("count", who.size())), "s": String(d.get("gate", "")), "x": at.x, "y": at.y}
			if d.has("why"):
				fb["w"] = 1   # (1.5: come for riches, not for hunger)
			_witnessed(world, fb, at if at.x >= 0 else null, SIGHT_WITHIN)
		"animals_came":
			var aid := String(d.get("animal", ""))
			if not bool(defs.get_def("animals", aid).get("hostile", false)):
				return
			var at := Vector2i(int(d.get("x", -1)), int(d.get("y", -1)))
			if at.x < 0:
				return
			_witnessed(world, {"k": "wolves", "p": _nearest_place(world, at), "t": t, "s": aid, "n": int(d.get("count", 1)), "x": at.x, "y": at.y}, at, SIGHT_WITHIN)
		"livestock_killed":
			_witnessed(world, {"k": "livestock_killed", "p": String(d.get("place", "")), "t": t, "s": String(d.get("animal", ""))}, null, 0)
		"crop_failed":
			var f = _structure(world, int(d.get("field", -1)))
			var at := Vector2i(int(f.pos[0]), int(f.pos[1])) if f != null else Vector2i(-1, -1)
			var p := String(world.map.place_at(at).get("id", "")) if at.x >= 0 else ""
			if p == "":
				return
			_witnessed(world, {"k": "crop_failed", "p": p, "t": t, "s": String(d.get("crop", "")), "nm": String(d.get("why", "")),
					"n": int(f.get("strain", 0)) if f != null and String(d.get("why", "")) == "blight" else 0}, null, 0)   # (1.5: how far the strain jumps)
		"born":
			var p := String(d.get("place", ""))
			var a = world.entities.get(int(who[0])) if not who.is_empty() else null
			var b = world.entities.get(int(who[1])) if who.size() > 1 else null
			_witnessed(world, {"k": "born", "p": p, "t": t, "a": a.id if a != null else -1,
					"nm": "%s and %s" % [a.name if a != null else "someone", b.name if b != null else "someone"], "s": String(d.get("name", ""))}, null, 0)
		"orphans":   # 0.84 (systems/children.gd): an emptied village's children taken in, or away by kin
			var kids: Array = d.get("children", [])
			_witnessed(world, {"k": "orphans", "p": String(d.get("from", "")), "t": t, "s": String(d.get("place", "")), "n": kids.size(),
					"nm": ", ".join(PackedStringArray(kids.map(func(x): return String(x))))}, null, 0, String(d.get("near", "")))
		"joined":
			var e = world.entities.get(int(who[0])) if not who.is_empty() else null
			if e == null:
				return
			_witnessed(world, {"k": "joined", "p": String(d.get("place", "")), "t": t, "a": e.id, "nm": e.name, "s": String(d.get("from_name", ""))}, null, 0)
			if d.has("from"):   # a migrant brings their far home's troubles
				_far_news_to(world, defs, e, int(d.from))
		"founded_village", "band_settled":   # 0.83: the player struck out (systems/strikeout.gd): known at the new place and at the one they left (0.85: a band settled, the same)
			var fe = world.entities.get(int(who[0])) if not who.is_empty() else null
			if fe == null:
				return
			_witnessed(world, {"k": "founded", "p": String(d.get("place", "")), "t": t, "a": fe.id, "nm": fe.name, "s": String(d.get("name", "")),
					"o": String(d.get("from", ""))}, fe.pos, SEE_WITHIN, String(d.get("from", "")))
		"settled":   # 0.38 playtest: a stranger has moved into a village that stood empty
			var e = world.entities.get(int(who[0])) if not who.is_empty() else null
			if e == null or not bool(d.get("empty", false)) or e.pos == null:
				return
			_witnessed(world, {"k": "joined", "p": String(d.get("place", "")), "t": t, "a": e.id, "nm": e.name, "s": ""}, e.pos, SEE_WITHIN)
		"trader_came":
			var e = world.entities.get(int(who[0])) if not who.is_empty() else null
			if e == null:
				return
			_far_news_to(world, defs, e, int(d.get("from", -1)))
			var at := _gate_spot(world, defs, String(d.get("gate", "")))
			var it := {"k": "trader", "p": "far:%d" % int(d.get("from", -1)), "t": t, "a": e.id, "nm": e.name, "s": String(d.get("home", "")), "x": at.x, "y": at.y}
			learn(world, e, it)
		"traded":   # the player learns what things cost where whoever they traded with lives
			if who.size() < 2 or int(who[0]) != world.pc:
				return
			var pc = world.pc_entity()
			var o = world.entities.get(int(who[1]))
			if o == null:
				return
			if o.ai.has("trader"):
				var Far = Lazy.l("res://sim/systems/far.gd")
				var fp: Variant = Far.place_by_id(world, int(o.ai.trader.from))
				if fp != null:
					learn(world, pc, far_prices(world, defs, fp))
				return
			var home := Places.home_id(world, o)
			if home != "" and world.place_ids.has(home):
				var pr := prices_of(world, defs, home)
				if not pr.is_empty():
					learn(world, pc, pr)
		"trader_at":
			var e = world.entities.get(int(who[0])) if not who.is_empty() else null
			if e == null:
				return
			var place_id := String(d.get("place", ""))
			for o in _members(world, place_id):   # the trader tells the place everything they carry...
				if o.id != world.pc and not o.ai.has("follow") and not o.ai.has("sally"):   # (0.80: not those away with a band: they aren't there to hear it)
					share(world, e, o)
			var pr := prices_of(world, defs, place_id)   # ...and learns what things cost there
			if not pr.is_empty():
				learn(world, e, pr)


## People of place `p` (and `also`, a second place), plus anyone within `within` tiles of
## `at`, come to know `it` as having seen it.
static func _witnessed(world, it: Dictionary, at, within: int, also := "") -> void:
	var p := String(it.get("p", ""))
	# 0.40: a watchtower's household, at home, sees bands, wolves and strangers from much
	# further (systems/buildings.gd `sight`): home id -> true, for those whose tower sees `at`.
	var towers := _towers_seeing(world, at) if at != null and within >= SIGHT_WITHIN else {}
	var told := {}
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.kind != "person" or not e.alive:
			continue
		var home := Places.home_id(world, e)
		var saw: bool = (p != "" and home == p) or (also != "" and home == also)
		if not saw and at != null and within > 0 and e.pos != null:
			saw = absi(e.pos.x - at.x) <= within and absi(e.pos.y - at.y) <= within
		if not saw and towers.has(home) and (e.tier != 1 or e.pos == null or Places.area(world, home).has_point(e.pos)):
			if e.id == world.pc:
				told["pc"] = home   # (the player hears it from a housemate on the watch, below)
			elif learn(world, e, it):
				told[home] = e.id
			continue
		if saw:
			learn(world, e, it)
	if told.has("pc"):
		var by: int = int(told.get(String(told.pc), -1))
		learn(world, world.pc_entity(), it, by)   # (alone at home, they see it for themselves: no word said)


## 0.40: the homes whose watchtower sees a spot (home id -> true).
static func _towers_seeing(world, at: Vector2i) -> Dictionary:
	var out := {}
	var defs = world._defs
	if defs == null:
		return out
	var Buildings = Lazy.l("res://sim/systems/buildings.gd")
	for s in world.structures:
		var sight: float = Buildings.effect(defs, s.type, "sight")
		if sight <= 0.0 or absi(int(s.pos[0]) - at.x) > int(sight) or absi(int(s.pos[1]) - at.y) > int(sight):
			continue
		var pl := String(world.map.place_at(Vector2i(s.pos[0], s.pos[1])).get("id", ""))
		if pl != "":
			out[pl] = true
	return out


static func _members(world, place_id: String) -> Array:
	var out := []
	if place_id == "":
		return out
	# 0.55 (speed: every place's day and prices scanned everyone alive): the living of that home
	# from the roster (Places.members: the same people, in id order), less any trader.
	for e in Places.members(world, place_id):
		if not e.ai.has("trader"):
			out.append(e)
	return out


static func _structure(world, id: int):
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


static func _place_of(world, e) -> String:
	var home := Places.home_id(world, e)
	if home != "" and not Places.is_group_home(home):
		return home
	return _nearest_place(world, e.pos) if e.pos != null else ""


## The named place whose middle is nearest a spot (what news of the wilds is told by).
static func _nearest_place(world, at: Vector2i) -> String:
	var best := ""
	var best_d := 1 << 30
	for p in world.map.places:
		var c: Vector2i = p.area.position + p.area.size / 2
		var dd := (c - at).length_squared()
		if dd < best_d:
			best_d = dd
			best = String(p.id)
	return best


static func _gate_spot(world, defs, gate: String) -> Vector2i:
	if gate == "":
		return Vector2i(-1, -1)
	return Lazy.l("res://sim/systems/far.gd").gate_pos(world, defs, gate)


# --- places' prices and troubles -----------------------------------------------------------

## Each place's prices as they stand, and its store if it is nearly empty: once a day,
## its own people know (Sim's life day).
static func day(world, defs) -> void:
	if world.skipping or off:
		return
	world._defs = defs
	var Raids = Lazy.l("res://sim/systems/raids.gd")
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var sign := _year_sign(world, defs)   # 0.50: everyone can read the signs for the coming season
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own only)
	for p in world.map.places:
		var id := String(p.id)
		if not Night.mine_place(id):
			continue
		var people := _members(world, id)
		if people.is_empty():
			continue
		var ways: Array = Bent.top(world, defs, id)   # 0.54: each place knows its own ways, and the word travels
		if not ways.is_empty():
			var wp := {"k": "ways", "p": id, "s": ",".join(PackedStringArray(ways)), "t": world.time, "n": Bent.stripped(world, defs, id)}   # (n: the woods grubbed out about it)
			# 0.72 (playtest: "how many people live there, how prosperous they are"): its people know how
			# many they are and how well off (Prosperity's band), and say so with its ways
			wp["m"] = people.filter(func(o): return not o.ai.has("trader")).size()
			wp["b"] = int(Lazy.l("res://sim/systems/prosperity.gd")._work_out(world, defs, id).band)
			var ms: Dictionary = Bent.main_sayings(world, id)   # (g, c: what its folk most grumble at and are content with)
			for kk in ["g", "c"]:
				if ms.has(kk):
					wp[kk] = String(ms[kk])
			for e in people:
				learn(world, e, wp)
		var pr := prices_of(world, defs, id)
		var mk: Dictionary = Lazy.l("res://sim/systems/mercantile.gd").market_news(world, defs, id)   # 1.3: its next market day
		if not mk.is_empty():
			for e in people:
				learn(world, e, mk)
		var store = Raids.store_in(world, p.area)
		var empty: bool = store != null and Places.food_at(world, defs, p.area) < people.size() * Raids.per_day_food(defs)
		for e in people:
			if not pr.is_empty():
				learn(world, e, pr)
			if empty:
				learn(world, e, {"k": "store_empty", "p": id, "t": world.time})
			if not sign.is_empty():   # (the player is told it by a housemate, when there is one)
				var teller := -1
				if e.id == world.pc:
					for o in people:
						if o.id != e.id:
							teller = o.id
							break
				learn(world, e, sign, teller)
	if Night.part == "":   # (the night has its own minute for it)
		Lazy.l("res://sim/systems/explore.gd").rumours(world, defs)   # 0.40: the sites in the wilds people know of


## 0.50: a piece for the coming season when the signs say lean or good ({} when ordinary):
## {k: "year", s: "lean"/"good", nm: the season, n: z in hundredths}. Heard of from home, not
## seen: the player hears it when a housemate tells it (an evening's talk), as other news.
static func _year_sign(world, defs) -> Dictionary:
	var Y = Lazy.l("res://sim/systems/years.gd")
	var z: float = Y.next(world, defs)
	var w: String = Y.word(defs, z)
	if w == "":
		return {}
	var cal: Dictionary = defs.config.calendar
	var seasons: Array = cal.seasons
	var next: String = seasons[(seasons.find(Clock.season(world.time, cal)) + 1) % seasons.size()]
	return {"k": "year", "p": "", "s": w, "nm": next, "n": roundi(z * 100.0), "t": world.time}


## What things cost at a map place now (worth to its first member), or {} where nobody
## lives or nothing is listed. `f` is food's dearness against plenty, in tenths.
## Worked out once a game hour per place (not saved: read off the world, the same either way).
static var _prices_memo := {}
static var _prices_world := -1
static var _prices_hour := -1


static func prices_of(world, defs, place_id: String) -> Dictionary:
	var hour: int = world.time / Clock.HOUR
	if hour != _prices_hour or world.get_instance_id() != _prices_world:
		_prices_hour = hour
		_prices_world = world.get_instance_id()
		_prices_memo = {}
	if not _prices_memo.has(place_id):
		_prices_memo[place_id] = _prices_now(world, defs, place_id)
	return _prices_memo[place_id]


static func _prices_now(world, defs, place_id: String) -> Dictionary:
	var people := _members(world, place_id)
	if people.is_empty():
		return {}
	var Trade = Lazy.l("res://sim/systems/trade.gd")
	var w := {}
	for item in defs.config.get("news", NONE).get("price_items", []):
		if defs.has("items", item):
			w[item] = roundi(Trade.value(world, defs, people[0], String(item)) * 10.0)
	return {"k": "prices", "p": place_id, "t": world.time, "w": w, "f": roundi(Trade.food_scarcity(world, defs, place_id) * 10.0)}


## A far place's prices (a trader's or migrant's home), as the far store stands.
static func far_prices(world, defs, p: Dictionary) -> Dictionary:
	var Far = Lazy.l("res://sim/systems/far.gd")
	var w := {}
	for item in defs.config.get("news", NONE).get("price_items", []):
		if defs.has("items", item):
			w[item] = roundi(Far.worth(defs, p, String(item)) * 10.0)
	var k := float(defs.config.trade.scarcity)
	return {"k": "prices", "p": "far:%d" % int(p.id), "t": world.time, "w": w, "nm": String(p.name),
			"f": roundi((1.0 + k / (1.0 + Far.food_days(p))) * 10.0)}


## Someone from a far place carries its troubles and its prices.
static func _far_news_to(world, defs, e, far_id: int) -> void:
	var Far = Lazy.l("res://sim/systems/far.gd")
	var p: Variant = Far.place_by_id(world, far_id)
	if p == null:
		return
	var base := {"p": "far:%d" % int(p.id), "nm": String(p.name), "s": String(p.gate)}
	if int(p.people) <= 0:
		learn(world, e, _with(base, {"k": "far_abandoned", "t": int(p.empty_at)}))
	elif int(p.hungry) > 0:
		learn(world, e, _with(base, {"k": "far_empty", "t": world.time}))
	if String(p.cond) != "":
		learn(world, e, _with(base, {"k": "far_hard", "t": world.time, "since": int(p.cond_at), "s": String(p.cond), "gate": String(p.gate)}))
	learn(world, e, far_prices(world, defs, p))


static func _with(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	out.merge(b, true)
	return out


## A trader on the map keeps their home's news current (it is theirs to tell).
static func _travellers(world, defs) -> void:
	var Far = Lazy.l("res://sim/systems/far.gd")
	var tr = Far.trader(world)
	if tr != null and tr.alive and Clock.hour(world.time) == 8:
		_far_news_to(world, defs, tr, int(tr.ai.trader.from))


## Of an evening, a household shares what it heard (both tiers).
static func _evening(world, defs) -> void:
	var by_home := {}
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.kind != "person" or not e.alive or e.ai.has("trader") or e.ai.has("undead"):
			continue
		var home := Places.home_id(world, e)
		if home == "":
			continue
		if not by_home.has(home):
			by_home[home] = []
		by_home[home].append(e)
	for home in by_home:
		var people: Array = by_home[home]
		if people.size() < 2 or people.size() > 12:
			continue
		Lazy.l("res://sim/systems/whereabouts.gd").shared(world, people)   # 1.6: and the way to wherever one of them has been
		var pc_there := false
		var pool := {}   # key -> [item, who had it]: what the household knows between them
		for e in people:
			pc_there = pc_there or e.id == world.pc
			if e.id == world.pc:
				continue
			for it in e.ai.get("news", []):
				var k := key(it)
				if fresh(world, it) and (not pool.has(k) or int(it.t) > int(pool[k][0].t)):
					pool[k] = [it, e.id]
		for e in people:
			if e.id == world.pc:
				continue
			var have := {}
			for it in e.ai.get("news", []):
				have[key(it)] = int(it.t)
			for k in pool:
				if int(pool[k][1]) != e.id and (not have.has(k) or int(pool[k][0].t) > int(have[k])):
					learn(world, e, pool[k][0], int(pool[k][1]))
		if pc_there:   # the player hears from whoever at home knows most that they don't
			var pc = world.pc_entity()
			for e in people:
				if e.id != world.pc and (e.pos == null or pc.pos == null or (e.pos - pc.pos).length() <= 12.0):
					tell(world, defs, e, pc, MAX_CARRIED)


## Someone standing by the player who knows something they don't may mention it (once a
## game hour at most, each person once a day).
static func _mention(world, defs) -> void:
	var pc = world.pc_entity()
	if pc == null or not pc.alive or pc.pos == null or (pc.action != null and pc.action.type == "sleep"):
		return
	var rest := mention_rest(defs, pc)   # 1.3 (social_information): sooner to a player good with people
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.id == pc.id or e.kind != "person" or not e.alive or e.pos == null or e.tier != 1 or e.hostile:
			continue
		if absi(e.pos.x - pc.pos.x) > MENTION_WITHIN or absi(e.pos.y - pc.pos.y) > MENTION_WITHIN:
			continue
		if e.action != null and e.action.type == "sleep":
			continue
		if world.time - int(e.ai.get("mentioned_at", -MENTION_REST)) < rest:
			continue
		if Social.opinion(world, e.id, pc.id) < 0.0:
			continue
		if tell(world, defs, e, pc, 1) > 0:
			e.ai["mentioned_at"] = world.time
			return


## 1.3 (social_information): how long someone waits before mentioning something unasked again to
## `hearer`: MENTION_REST, shortened by up to MENTION_SOONER of it with their Social.
static func mention_rest(defs, hearer) -> int:
	return roundi(float(MENTION_REST) * (1.0 - MENTION_SOONER * Social.knack(defs, hearer)))
