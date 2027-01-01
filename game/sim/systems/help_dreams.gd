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
##
## 1.3 (help_dream_find_goods ... help_dream_chores; the designer, 2026-12-25: "Let's add a few that tie
## back to the game's main mechanics", then "more help dreams"): twelve more topics, met the same ways and
## three more:
##  - **by event, the player's part in it** (EVENT_ROLE): some events count only for the one in a given
##    place in `who` (told to leave, not the head who told them; the student, not the teacher);
##  - **by what the player is like this morning** (`_now`, read as the dream is weighed): no home
##    (own_village); far from home (exploring, FAR_FROM_HOME); a cart or sumpter pack over half full near
##    water (waterways); a pack nearly full (carrying); mood low with a need of the heart (belonging,
##    esteem, purpose) staged for LOW_DAYS or more and not met since (change_life); and hunting, fishing,
##    or drinking from the ground on NEEDS_DAYS or more days of the week (needs_time); hardened to a need
##    (hardy: a `hardening` modifier on the player, help_dream_hardy); asking what's new, or seeing through
##    a tall tale (social, social_information: the asker, the hearer);
##  - **by a screen opened** (`meet`: the chore board): kept in state `m` {topic: when}, whole numbers.
## 1.5 (help_dream_market, help_dream_pacing): a twenty-seventh, on markets; and help pages never stack up: at
## most one a morning and never two mornings running (EVERY_DAYS, as ever), a new character's first-day
## page counts as one (`paced`), and on a morning with another card to answer the page waits for the next
## (main's `_dream_due`): what met it is kept for JUST_DAYS.
## One topic follows another (REQUIRES): finding goods is met by the trade events that meet Trading, but
## only on a day after Trading was shown, so the two pages come apart. Ties and cost: as above, and the
## player's own pack and needs read once a morning.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Almanac := preload("res://sim/systems/almanac.gd")

const KEY := "help_dreams"
const JUST_DAYS := 7
const EVERY_DAYS := 2
const NEAR := 60   # tiles: a band's camp this near the player or their home is a band met
const HARDENING := "hardening"   # 1.3 (help_dream_hardy): Hardening.SOURCE, a need's rate lowered by living with it

## The topics, in the order a tie goes: what in the almanac meets each (key prefixes, or whole keys),
## and the events that do.
const TOPICS := ["wolves", "sickness", "wounds", "bands", "raids", "trading", "magic", "farming", "animals", "gods", "ruins", "water",
		"find_goods", "needs_time", "change_life", "own_village", "waterways", "carrying", "stances", "exploring", "companions",
		"oaksinging", "paths", "chores", "hardy", "social", "markets"]   # (1.5: help_dream_market)   # (1.3: the second twelve; then help_dream_hardy, and social_information's)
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
	"carrying": ["item:handcart", "item:sumpter_pack", "item:pikau"],
	"markets": ["structure:market_stall"],   # 1.5 (help_dream_market): a stall first seen, or being told of a market (main's `_market_watch`, by `meet`)
	"oaksinging": ["structure:thornwall", "structure:thorn_gate", "item:oaksung_longbow", "item:oaksung_glaive", "item:lantern_staff"],
}
const BY_EVENT := {
	"bands": ["band_formed", "far_band", "band_joined", "band_demand", "band_recruited"],
	"raids": ["raided", "clash", "war_party"],
	"trading": ["traded", "trader_at", "trader_came"],
	"gods": ["prayed", "offering", "worshipped", "prayer_answered"],
	"find_goods": ["traded", "trader_at", "trader_came"],
	"own_village": ["told_to_leave", "turned_away_settler", "turned_out", "driven_out", "reply"],
	"waterways": ["boarded_raft"],
	"stances": ["fight_over", "trip_out"],
	"exploring": ["pitched_tent"],
	"companions": ["companion", "tamed_animal"],
	"oaksinging": ["learned", "sang_wall"],
	"paths": ["laid_path"],
	"chores": ["chore_taken", "project_set"],
	"social": ["asked_news", "tale_seen_through"],   # 1.3 (social_information: "add an in-game help dream for social"): the morning after asking what's new, or seeing through a tall tale
}
## 1.3: events that count only for the one at this place in `who` (the player): told to leave, turned
## away, or turned out, not whoever did it; the band's leader setting out; a tent's pitcher; a companion's
## keeper; a tamer; the student; whoever took on a chore.
const EVENT_ROLE := {"told_to_leave": 1, "turned_away_settler": 1, "turned_out": 0, "driven_out": 1, "reply": 1,
		"boarded_raft": 0, "fight_over": 0, "trip_out": 0, "pitched_tent": 0, "companion": 1, "tamed_animal": 0,
		"learned": 0, "chore_taken": 0, "asked_news": 0, "tale_seen_through": 0}
const REQUIRES := {"find_goods": "trading"}   # 1.3: a topic met only on a day after this one was shown
const SEE := 20                # tiles: a thornwall sung this near is Oaksinging seen
const FAR_FROM_HOME := 90      # tiles from home's middle: a long way from home
const WATER_NEAR := 6          # tiles: water this near, with a heavy load on, is a waterway's draw
const HEAVY := 0.5             # a cart or sumpter pack this full is a heavy load
const PACK_FULL := 0.9         # a pack this full of what it can carry
const LOW_MOOD := 40.0         # mood under this ...
const LOW_DAYS := 3            # ... with a need of the heart staged this many days, not met since
const HEART := ["belonging", "esteem", "purpose"]
const NEEDS_DAYS := 4          # days of the week spent on hunting, fishing, or drinking from the ground
const FISHING := ["catch_fish"]
const PETS := ["cat", "dog"]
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
		if REQUIRES.has(th) and (not done.has(REQUIRES[th]) or Clock.day(int(met[th])) <= int(done[REQUIRES[th]])):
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
			if not kinds.has(k):
				kinds[k] = []
			kinds[k].append(th)
	var busy := {}         # 1.3 (needs_time): the days of the week spent hunting, fishing, or at the water
	var met_since := {}    # 1.3 (change_life): needs of the heart met since (walking back: met later)
	var lasting := false
	for i in range(world.events.size() - 1, -1, -1):
		var ev = world.events[i]
		if int(ev.t) < since:
			break
		var kind := String(ev.kind)
		if _busy(defs, ev, pc):
			busy[Clock.day(int(ev.t))] = true
		if kind == "need_met" or kind == "need_stage":
			if _first(ev) == int(pc.id) and String(ev.data.get("need", "")) in HEART:
				var nd := String(ev.data.need)
				if kind == "need_met":
					met_since[nd] = true
				elif not met_since.has(nd) and world.time - int(ev.t) >= LOW_DAYS * Clock.DAY:
					lasting = true
			continue
		for th in kinds.get(kind, NO_LIST):
			if out.has(th) and int(out[th]) >= int(ev.t):
				continue
			if _counts(world, defs, th, ev, pc, home):
				out[th] = maxi(int(out.get(th, LONG_AGO)), int(ev.t))
	if busy.size() >= NEEDS_DAYS:
		out["needs_time"] = world.time
	if lasting and _low(defs, pc):
		out["change_life"] = world.time
	_now(world, defs, pc, home, out)
	var m = state(world).get("m")
	if m is Dictionary:
		for th in m:
			if world.time - int(m[th]) <= JUST_DAYS * Clock.DAY:
				out[th] = maxi(int(out.get(th, LONG_AGO)), int(m[th]))
	return out


const NO_LIST := []


static func _first(ev) -> int:
	return int(ev.who[0]) if not Array(ev.who).is_empty() else -1


## 1.3: whether an event meets topic `th` for the player: in EVENT_ROLE's place for its kind, with what
## the topic asks of its data; else as `_mine`.
static func _counts(world, defs, th: String, ev, pc, home: String) -> bool:
	var kind := String(ev.kind)
	var d: Dictionary = ev.data
	if EVENT_ROLE.has(kind):
		var at: int = EVENT_ROLE[kind]
		var who: Array = ev.who
		if who.size() <= at or int(who[at]) != int(pc.id):
			return false
	match kind:
		"reply":
			return String(d.get("about", "")) == "stay" and String(d.get("kind", "")) == "declined"
		"learned":
			return String(d.get("skill", "")) == "oaksinging"
		"tamed_animal":
			return String(d.get("animal", "")) in PETS
		"sang_wall":
			return int(pc.id) in Array(ev.who).map(func(x): return int(x)) or _near(d, pc, SEE)
	if EVENT_ROLE.has(kind):
		return true
	return _mine(world, ev, pc, home)


static func _near(d: Dictionary, pc, within := SEE) -> bool:
	if not (d.has("x") and d.has("y")) or pc.pos == null:
		return false
	return maxi(absi(int(d.x) - pc.pos.x), absi(int(d.y) - pc.pos.y)) <= within


## 1.3 (needs_time): the player hunting, fishing, or drinking from the ground (not a well).
static func _busy(defs, ev, pc) -> bool:
	if _first(ev) != int(pc.id):
		return false
	match String(ev.kind):
		"hunted":
			return true
		"made":
			return String(ev.data.get("process", "")) in FISHING
		"satisfied":
			return String(ev.data.get("need", "")) == "water" and defs.has("terrain", String(ev.data.get("from", "")))
	return false


## 1.3 (change_life): mood low, with a need of the heart staged now.
static func _low(defs, pc) -> bool:
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	if Needs.mood(defs, pc) >= LOW_MOOD:
		return false
	for n in HEART:
		if pc.needs.has(n) and not Needs.stage_of(defs, pc, n).is_empty():
			return true
	return false


## 1.3: what the player is like this morning: no home, far from it, laden near water, a full pack.
static func _now(world, defs, pc, home: String, out: Dictionary) -> void:
	if pc.pos == null:
		return
	var Places = Lazy.l("res://sim/systems/places.gd")
	if home == "":
		out["own_village"] = world.time
	else:
		var area: Rect2i = Places.area(world, home)
		if area.size != Vector2i.ZERO:
			var c := area.get_center()
			if maxi(absi(c.x - pc.pos.x), absi(c.y - pc.pos.y)) > FAR_FROM_HOME:
				out["exploring"] = world.time
	# 1.3 (help_dream_hardy; the designer: "working out in the cold for long periods of time makes your
	# warmth go down slower as you build up tolerances"): hardened to any need this morning
	for md in pc.modifiers:
		if String(md.get("source", "")) == HARDENING and float(md.get("rate_mult", 1.0)) < 1.0:
			out["hardy"] = world.time
			break
	var Inventory = Lazy.l("res://sim/systems/inventory.gd")
	if float(Inventory.cart_load(defs, pc)) > HEAVY and _water_near(world, pc.pos):
		out["waterways"] = world.time
	var limit: float = Inventory.carry_limit(defs, pc)
	if limit > 0.0 and Inventory.weight(defs, pc.inventory) >= PACK_FULL * limit:
		out["carrying"] = world.time


static func _water_near(world, at: Vector2i) -> bool:
	for dy in range(-WATER_NEAR, WATER_NEAR + 1):
		for dx in range(-WATER_NEAR, WATER_NEAR + 1):
			var p := at + Vector2i(dx, dy)
			if world.map.in_bounds(p) and world.map.terrain_at(p) == "stream":
				return true
	return false


## 1.3 (help_dream_chores): a topic met by a screen opened (the chore board), now.
static func meet(world, topic: String) -> void:
	var home = _home(world)
	if home == null or not topic in TOPICS or shown(world).has(topic):
		return
	var st: Dictionary = state(world).duplicate(true)
	var m: Dictionary = st.get("m", {})
	if m.has(topic) and world.time - int(m[topic]) <= JUST_DAYS * Clock.DAY:
		return
	m[topic] = world.time
	st["m"] = m
	home.ai[KEY] = st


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


## 1.5 (help_dream_pacing): a help page the game showed by itself (a new character's first day) counts as
## the day's: the next is no sooner than any other would be.
static func paced(world) -> void:
	var home = _home(world)
	if home == null:
		return
	var st: Dictionary = state(world).duplicate(true)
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

