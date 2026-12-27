extends RefCounted
## 1.2 (help_dreams; the designer, 2026-12-24: "Ongoing help dreams: a setting, on by default, for
## tutorial dreams to go on in the game when the player sleeps, after the night scene (the moon over the
## building): one full-screen page like the in-between pages, on bands, trading, and other things as they
## come up"). What the player has just met, read on waking from a night's sleep: the topic of one help
## page, each shown once for the player's line.
##
## A topic is met by a key the almanac first noted lately (its "first met" day: sickness, wounds, a spell,
## wolves, crops, kept animals, ruins, boats, the gods' shrines), or, where the almanac has nothing to
## say, by an event of the player's lately (a band near home or met, a trade or a trader at home, a raid
## or war party at home or of theirs, a prayer or offering). "Lately" is within JUST_DAYS days, so a page
## follows the meeting and nothing met long ago comes back. Of the topics met and not yet shown, the most
## lately met comes first (ties in TOPICS' order). At most one a night, and not two nights running
## (EVERY_DAYS): now and then.
##
## State: the homestead entity's `ai.help_dreams` {t: {topic: the day it was shown}, last: that day},
## whole numbers, so a reload goes on exactly; carried across lands with the almanac (Lands.leave/enter).
## Whether help dreams are shown at all is the screen's setting (ScreenSettings.help_dreams), not the
## world's. Ties and cost: the almanac's book and the event log, read once a morning (a walk back through
## the events of the last JUST_DAYS days); no draw on the rng, nothing anyone does changes.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Almanac := preload("res://sim/systems/almanac.gd")

const KEY := "help_dreams"
const JUST_DAYS := 7
const EVERY_DAYS := 2
const NEAR := 60   # tiles: a band's camp this near the player or their home is a band met

## The topics, in the order a tie goes: what in the almanac meets each (key prefixes, or whole keys),
## and the events that do.
const TOPICS := ["wolves", "sickness", "wounds", "bands", "raids", "trading", "magic", "farming", "animals", "gods", "ruins", "water"]
const BY_BOOK := {
	"wolves": ["animal:wolf"],
	"sickness": ["disease:"],
	"wounds": ["injury:"],
	"magic": ["spell:"],
	"farming": ["crop:"],
	"animals": ["animal:goat", "animal:hen", "animal:sheep", "animal:cow", "animal:pig"],
	"gods": ["structure:god_sticks", "structure:god_shrine", "structure:god_temple"],
	"ruins": ["structure:ruin"],
	"water": ["structure:raft", "structure:coracle", "structure:longship"],
}
const BY_EVENT := {
	"bands": ["band_formed", "far_band", "band_joined", "band_demand", "band_recruited"],
	"raids": ["raided", "clash", "war_party"],
	"trading": ["traded", "trader_at", "trader_came"],
	"gods": ["prayed", "offering", "worshipped", "prayer_answered"],
}
const NONE := {}
const LONG_AGO := -(1 << 60)   # (before any time met: a world's clock may start at or below day 0)


static func _home(world):
	return world.entities.get(world.homestead)


static func state(world) -> Dictionary:
	var home = _home(world)
	if home == null:
		return {}
	var s = home.ai.get(KEY)
	return s if s is Dictionary else {}


## The topics shown already: {topic: day}.
static func shown(world) -> Dictionary:
	var t = state(world).get("t")
	return t if t is Dictionary else {}


## The topic to dream of on waking today, "" for none (shown lately, nothing new met, or all shown).
static func due(world, defs) -> String:
	if _home(world) == null:
		return ""
	var today := Clock.day(world.time)
	var st := state(world)
	if st.has("last") and today - int(st.last) < EVERY_DAYS:
		return ""
	var met := met_lately(world, defs)
	var done := shown(world)
	var best := ""
	var best_t := LONG_AGO
	for th in TOPICS:
		if done.has(th) or not met.has(th):
			continue
		if int(met[th]) > best_t:
			best_t = int(met[th])
			best = th
	return best


## Each topic met within JUST_DAYS: {topic: when (game seconds; a day's start for the almanac's)}.
static func met_lately(world, defs) -> Dictionary:
	var out := {}
	var today := Clock.day(world.time)
	var book := Almanac.known(world)
	for k in book:
		var d := int(book[k])
		if today - d > JUST_DAYS:
			continue
		var key := String(k)
		for th in BY_BOOK:
			for pre in BY_BOOK[th]:
				if key == pre or (String(pre).ends_with(":") and key.begins_with(pre)):
					out[th] = maxi(int(out.get(th, LONG_AGO)), d * Clock.DAY)
	var since: int = world.time - JUST_DAYS * Clock.DAY
	var pc = world.pc_entity()
	if pc == null:
		return out
	var home := String(Lazy.l("res://sim/systems/places.gd").home_id(world, pc))
	var kinds := {}
	for th in BY_EVENT:
		for k in BY_EVENT[th]:
			kinds[k] = th
	for i in range(world.events.size() - 1, -1, -1):
		var ev = world.events[i]
		if int(ev.t) < since:
			break
		var th := String(kinds.get(String(ev.kind), ""))
		if th == "" or (out.has(th) and int(out[th]) >= int(ev.t)):
			continue
		if _mine(world, ev, pc, home):
			out[th] = maxi(int(out.get(th, LONG_AGO)), int(ev.t))
	return out


## Whether an event is the player's to have met: they are in it, it happened at home, or (a band's
## camp) near them or home.
static func _mine(world, ev, pc, home: String) -> bool:
	if int(pc.id) in Array(ev.who).map(func(x): return int(x)):
		return true
	var d: Dictionary = ev.data
	if home != "" and (String(d.get("place", "")) == home or String(d.get("home", "")) == home or String(d.get("to", "")) == home):
		return true
	if d.has("x") and d.has("y") and pc.pos != null:
		var at := Vector2i(int(d.x), int(d.y))
		if maxi(absi(at.x - pc.pos.x), absi(at.y - pc.pos.y)) <= NEAR:
			return true
	return false


## The page for `topic` shown today: kept, so it is never shown again.
static func mark(world, topic: String) -> void:
	var home = _home(world)
	if home == null or topic == "":
		return
	var st: Dictionary = state(world).duplicate(true)
	var t: Dictionary = st.get("t", {})
	t[topic] = Clock.day(world.time)
	st["t"] = t
	st["last"] = Clock.day(world.time)
	home.ai[KEY] = st


## Lands: `from` merged into `into` (every topic, the earlier day; the later `last`).
static func merge(into: Dictionary, from: Dictionary) -> void:
	var t: Dictionary = into.get("t", {})
	var ft = from.get("t", NONE)
	if ft is Dictionary:
		for k in ft:
			if not t.has(k) or int(ft[k]) < int(t[k]):
				t[k] = int(ft[k])
	if not t.is_empty():
		into["t"] = t
	if from.has("last"):
		into["last"] = maxi(int(into.get("last", LONG_AGO)), int(from.last))

