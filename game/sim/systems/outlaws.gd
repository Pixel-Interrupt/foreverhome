extends RefCounted
## 1.5 (banditry_drivers): why people turn to robbing besides hunger, so a prosperous world still has bandits.
## The designer, 2026-12-27 ("is it just me or are bandits way less common?": bands formed only of the
## starved, and raided only when hungry, so a fed land had none): "make banditry a 1.5 ask. Greed, Outcasts,
## Rumours, Jealousy - actual very prosperous neighbours who don't share". Everything after the choosing is
## what there was: wanderers, bands, tribute, raids, war parties, grudges.
##
##  - **Riches** (`riches`): what a village is worth robbing, 0..1: its goods and buildings a head
##    (Prosperity), a little more when its people go finely dressed (Finery).
##  - **Rumours** (`heard`): nobody knows a village is rich but by word of it: News' "ways" pieces, which
##    carry how well off a place is (`b`), go from mouth to mouth as any news does. A greedy band, or a
##    jealous head, picks from what its people have heard. (A skip has no news: what is so is known.)
##  - **Greed** (`greed`): 0..1 by nature: the `greedy` most, the ambitious and the lazy some, the caring and
##    the timid least. Someone greedy, held in little esteem at home, who has heard of riches they haven't
##    got, may take to the road (`day`): with a band camped in reach, or with others leaving the same week,
##    never alone. Those with a partner or a young child, or who feel they belong, stay.
##  - **The road** (1.6: Waylay.pickings): rich loads going by their own village every few days, by carts nobody guards, are as
##    good as riches heard of: the greedy see it for themselves. A far place's traders tell of them at home too (`word_l`).
##  - **From beyond the map** (`far_word`, `far_mark`, `far_party`): a far place's traders tell at home how rich
##    the villages they called at are and how well guarded; now and then its greedy come up the road armed, as a
##    band, for the best of them (Far._maybe_band, which had only the starving). Settlers and robbers come the
##    same way the word went.
##  - **Outcasts** (`takes_road`): someone turned out by their household, or sent away by a head, goes to the
##    band camped in reach rather than to a strange village, the likelier the greedier, the bolder, and the
##    worse thought of they are.
##  - **A greedy band** (`_band_raid`): a fed band goes for goods too: once in a while its leader turns it on
##    the richest, worst guarded village it has heard of, as a leader's grudge does (`grudge_place`).
##  - **Jealousy** (`_envy_day`): a village that hears a neighbour does far better, and has had nothing of it
##    in SHARED_DAYS (alms, or a gift to one of its people), comes to resent it: its people think less of
##    whoever heads that village by the gap, a little a day, to RESENT_FLOOR; its head's war party finds them the
##    better target by as much (Forays); and it is said aloud once a year (`resents`). Sharing ends it at
##    once; the ill feeling fades as any does.
##
## Driven by: esteem (little thought of at home), belonging (what holds people, and what an outcast wants), and
## the want of goods. The same for everyone; the player's village is resented, and shares, as any other.
## Over-optimised: a village that piles up wealth, shares nothing, and guards it badly draws bands, war
## parties, and its own greedy away.
## Ties and cost: Groups' wanderers and bands, Bands, Raids, Forays, News, Prosperity, Kindness.alms, Share,
## Bent.drive_out, Traits. Once a day: a hash a villager, and the weighing only for those whose hash could
## pass; one look at the neighbours a village. State: a place entity's `ai.envy` {place: thousandths} and
## `ai.shared` {place: day}, whole numbers.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")

const NATURE := {"greedy": 0.6, "ambitious": 0.2, "lazy": 0.15, "bold": 0.15, "caring": -0.4, "timid": -0.3, "steady": -0.15, "devout": -0.15}
const NATURE_BASE := 0.2
const RICH_FROM := 0.35       # riches heard of from which they tempt
const WEEK := 8               # days one's mind is made up for: those leaving the same week go together
const ROAD := 0.5             # the chance a week, all greed, no esteem, no belonging, and great riches heard of
const TOGETHER := 2           # the most who leave one village on one day
const STAY_LEAST := 4         # grown people a village is never brought below
const RAID_EVERY := 12        # days between a fed band's raids for goods
const RAID_CHANCE := 0.5      # ...and the chance on that day, all greed and an easy, rich mark
const WORD_DAYS := 60         # a trader's word of riches is told at home so long
const FAR_PARTY := 4.0        # the party a far place's greedy reckon on
const FAR_EACH := 1.5         # ...and what each is worth in a fight (Threat.fighter: a spear, no armour)
const FAR_SET_OUT := [25.0, 42.0]   # 1.6: the days of word of the richest, wholly unguarded place it takes their greedy to set out (each place its own)
const BEFORE_SNOW := 10       # days: nobody sets out for riches with winter nearer than this
const NEIGHBOUR := 160        # tiles: whose fortunes a village is jealous of
const GAP_FROM := 0.25        # riches this much over their own, before it rankles
const SHARED_DAYS := 60       # a year: this long after sharing, nobody is called stingy
const RESENT := 0.6           # regard lost a day at the widest gap
const RESENT_FLOOR := -30.0   # ...never below this by envy alone
const ENVY := "envy"
const SHARED := "shared"
const NONE := {}


## (tools: the world as it was before 1.5, to measure against)
static var off := false


# --- what is known, and by whom ----------------------------------------------------------------------------

## How well worth robbing `pid` is, 0..1.
static func riches(world, defs, pid: String) -> float:
	var pr: Dictionary = Lazy.l("res://sim/systems/prosperity.gd").of(world, defs, pid)
	return _by_band(int(pr.get("band", 0)) + _show(world, defs, pid))


static func _by_band(b: float) -> float:
	return clampf(b / float(Lazy.l("res://sim/systems/prosperity.gd").BANDS.size()), 0.0, 1.0)


## What fine clothes add to how rich a place looks, in bands (0..0.5: everyone in full finery).
static func _show(world, defs, pid: String) -> float:
	var Finery = Lazy.l("res://sim/systems/finery.gd")
	var folk := Places.members(world, pid)
	var t := 0.0
	for e in folk:
		t += Finery.share(defs, e)
	return 0.5 * t / float(maxi(1, folk.size()))


## The riches `people` have heard `pid` has, 0..1 (the freshest word of it any of them carries); 0 when they have
## heard nothing.
static func heard(world, defs, people: Array, pid: String) -> float:
	if world.skipping or Lazy.l("res://sim/systems/news.gd").off:
		return riches(world, defs, pid)
	var News = Lazy.l("res://sim/systems/news.gd")
	var best = null
	for e in people:
		for it in e.ai.get("news", []):
			if String(it.k) == "ways" and String(it.p) == pid and it.has("b") and (best == null or int(it.t) > int(best.t)) and News.fresh(world, it):
				best = it
	return _by_band(float(best.b) + _show(world, defs, pid)) if best != null else 0.0


static func greed(defs, e) -> float:
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	var g := NATURE_BASE
	for t in Traits.of(defs, e):
		g += float(NATURE.get(String(t), 0.0))
	return clampf(g, 0.0, 1.0)


# --- the day --------------------------------------------------------------------------------------------------

## Once a day, before the wanderers band together (Groups.hour at midnight, Groups.day in a skip).
static func day(world, defs) -> void:
	if off or not defs.config.has("bands"):
		return
	var places := []
	for p in world.map.places:
		var pid := String(p.id)
		if world.place_ids.has(pid) and not Places.is_group_home(pid) and not Places.members(world, pid).is_empty():
			places.append(pid)
	for pid in places:
		_envy_day(world, defs, pid, places)
	_road_day(world, defs, places)
	_band_raid(world, defs, places)


# --- greed takes to the road ------------------------------------------------------------------------------------

static func _draw(world, id: int, turn: int, what: String) -> float:
	return float(posmod(hash([int(world.world_seed), id, turn, what]), 1000003)) / 1000003.0


## The chance this week that `e` takes to the road, of `home`; `tempts`, the greatest riches they have heard of
## beyond their own.
static func road_chance(_world, defs, e, tempts: float) -> float:
	var little := 1.0 - float(e.needs.get("esteem", 100.0)) / 100.0
	var loose := 1.0 - float(e.needs.get("belonging", 100.0)) / 100.0
	return ROAD * greed(defs, e) * clampf((tempts - RICH_FROM) / (1.0 - RICH_FROM), 0.0, 1.0) * clampf(little + 0.5 * loose, 0.0, 1.0)


static func _road_day(world, defs, places: Array) -> void:
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var Bands = Lazy.l("res://sim/systems/bands.gd")
	var turn: int = Clock.day(world.time) / WEEK
	var going := []   # [e, home, middle]
	for pid in places:
		var grown := []
		var home_worth := -1.0
		var n := 0
		for e in Places.members(world, pid):
			if _draw(world, e.id, turn, "road") >= ROAD:
				continue   # (no chance could reach it)
			if grown.is_empty():
				grown = Places.members(world, pid).filter(func(m): return Lazy.l("res://sim/systems/trouble.gd")._grown(world, defs, m))
			if grown.size() - n <= STAY_LEAST or not _free(world, defs, e, pid):
				continue
			if home_worth < 0.0:
				home_worth = riches(world, defs, pid)
			var tempts := 0.0
			for q in places:
				if q != pid:
					var h := heard(world, defs, [e], q)
					if h > home_worth:
						tempts = maxf(tempts, h)
			tempts = maxf(tempts, float(Lazy.l("res://sim/systems/waylay.gd").pickings(world, pid)))   # 1.6: what they see go by
			if _draw(world, e.id, turn, "road") < road_chance(world, defs, e, tempts):
				going.append([e, pid, Vector2(Places.area(world, pid).get_center())])
				n += 1
				if n >= TOGETHER:
					break
	if going.is_empty():
		return
	var out: Array = Groups.wanderers(world).map(func(w): return Vector2(Groups._from_pos(world, w)))
	for g in going:
		var company: bool = Bands.room(world, defs) and (going.any(func(o): return o != g and (o[2] as Vector2).distance_to(g[2]) <= Groups.JOIN_REACH) \
				or out.any(func(p): return (p as Vector2).distance_to(g[2]) <= Groups.JOIN_REACH))
		if company or _band_near(world, defs, g[2]) != null:
			world.record("took_road", [g[0].id], {"place": g[1], "why": "greed"}, true)
			Groups.leave(world, g[0], g[1])


## Whether `e` of `pid` could go: grown, nobody's partner, no young child of theirs, not its head, nor the player,
## nor someone the player can see.
static func _free(world, defs, e, pid: String) -> bool:
	var h = Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, pid)
	var head: int = h.id if h != null else -1
	return Lazy.l("res://sim/systems/bands.gd").free_to_go(world, defs, e, head)


## The band camped nearest `at` within Groups.JOIN_REACH that would take one more; null if none.
static func _band_near(world, defs, at: Vector2):
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var Bands = Lazy.l("res://sim/systems/bands.gd")
	var best = null
	for g in Bands.bands(world, defs):
		if g.pos == null or Bands.full(world, defs, g) or Vector2(g.pos).distance_to(at) > Groups.JOIN_REACH:
			continue
		if best == null or Vector2(g.pos).distance_to(at) < Vector2(best.pos).distance_to(at):
			best = g
	return best


# --- outcasts -----------------------------------------------------------------------------------------------------

## Whether `e`, turned out of or driven from `from`, goes to the band camped in reach rather than to another
## village: by their nature, and by how little the village thought of them.
static func takes_road(world, defs, e, from: String) -> bool:
	if off or e.id == world.pc or e.kind != "person" or not Lazy.l("res://sim/systems/trouble.gd")._grown(world, defs, e):
		return false
	if _band_near(world, defs, Vector2(Places.area(world, from).get_center())) == null:
		return false
	if _draw(world, e.id, Clock.day(world.time), "outcast") >= outcast_chance(world, defs, e, from):
		return false
	world.record("took_road", [e.id], {"place": from, "why": "outcast"}, true)
	return true


static func outcast_chance(world, defs, e, from: String) -> float:
	var folk := Places.members(world, from).filter(func(o): return o.id != e.id)
	var ill := 0.0
	for o in folk:
		ill -= Social.opinion(world, o.id, e.id)
	ill = clampf(ill / float(maxi(1, folk.size())) / 50.0, 0.0, 1.0)
	return clampf(0.2 + 0.6 * greed(defs, e) + 0.3 * ill, 0.0, 0.95)


# --- a fed band goes for goods ------------------------------------------------------------------------------------

## The richest, worst guarded village `people` (a band at `at`, led by `lead`) have heard of: {place, v} (v 0..1).
static func mark(world, defs, at: Vector2, people: Array, places: Array) -> Dictionary:
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	var s: float = Lazy.l("res://sim/systems/bands.gd").strength(world, defs, people)
	var best := {}
	for pid in places:
		var d := Vector2(Places.area(world, pid).get_center()).distance_to(at)
		if d > 2.0 * NEIGHBOUR:
			continue
		var h := heard(world, defs, people, pid)
		if h <= RICH_FROM or Places.fullest_store(world, defs, Places.area(world, pid)) == null:
			continue
		var dn: float = Trouble.night_strength(world, defs, pid, false)
		var odds := s * s / (s * s + dn * dn) if s > 0.0 else 0.0
		var v := odds * odds * (h - RICH_FROM) / (1.0 - RICH_FROM) / (1.0 + d / float(NEIGHBOUR))
		if v > float(best.get("v", 0.0)):
			best = {"place": pid, "v": v}
	return best


static func _band_raid(world, defs, places: Array) -> void:
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var Bands = Lazy.l("res://sim/systems/bands.gd")
	var today := Clock.day(world.time)
	for g in Bands.bands(world, defs):
		if (today + int(g.id)) % RAID_EVERY != 0 or g.pos == null or g.ai.has("story") or String(g.ai.get("grudge_place", "")) != "":
			continue
		var lead = Groups.leader(world, g)
		if lead == null or lead.id == world.pc or Bands.engaged(g):
			continue
		var people: Array = Groups.members(world, g)
		if people.any(func(o): return o.id == world.pc):
			continue   # (the player's band raids when the player says)
		var m := mark(world, defs, Vector2(g.pos), people, places)
		if not m.is_empty() and _draw(world, int(g.id), today, "goods") < RAID_CHANCE * greed(defs, lead) * minf(1.0, 4.0 * float(m.v)):
			g.ai["grudge_place"] = String(m.place)


# --- word of riches beyond the map ----------------------------------------------------------------------------------

## A trader of far place `p` has seen `pid`: the best mark they have seen is told at home (`word_p`, how rich
## `word_b`, how well guarded `word_g`, and what goes unguarded on its roads `word_l`, in hundredths, and the day `word_t`), till it is old.
static func far_word(world, defs, p: Dictionary, pid: String) -> void:
	if off or Places.members(world, pid).is_empty() or Places.fullest_store(world, defs, Places.area(world, pid)) == null:
		return
	var r := riches(world, defs, pid)
	var dn: float = Lazy.l("res://sim/systems/trouble.gd").night_strength(world, defs, pid, false)
	var road: float = Lazy.l("res://sim/systems/waylay.gd").pickings(world, pid)   # 1.6: and the carts they passed, with nobody guarding them
	var today := Clock.day(world.time)
	if String(p.get("word_p", "")) != pid and today - int(p.get("word_t", -WORD_DAYS)) < WORD_DAYS and _worth_going(r, dn) + road <= _drawn(p):
		return
	p["word_p"] = pid
	p["word_b"] = roundi(r * 100.0)
	p["word_g"] = roundi(dn * 100.0)
	p["word_l"] = roundi(road * 100.0)
	p["word_t"] = today


## How far what the traders of far place `p` told draws its greedy: the village itself, and (1.6) the loads on its roads.
static func _drawn(p: Dictionary) -> float:
	return _worth_going(int(p.word_b) / 100.0, int(p.word_g) / 100.0) + int(p.get("word_l", 0)) / 100.0


## How far a rich, ill guarded place draws a party of FAR_PARTY, 0..1.
static func _worth_going(r: float, dn: float) -> float:
	var s := FAR_PARTY * FAR_EACH
	var odds := s * s / (s * s + dn * dn)
	return odds * clampf((r - RICH_FROM) / (1.0 - RICH_FROM), 0.0, 1.0)


## Winter, at `t`: the greedy, who have a home to be warm in, stay in it. (The starving come when they starve.)
static func snow(defs, t: int) -> bool:
	return Clock.season(t, defs.config.calendar) == "winter"


## What the greedy of far place `p` set out for today: {place, b}, {} when nobody does.
## 1.6: no chance in it. Each day the word is fresh their minds are made up by as much as it draws them (`word_r`,
## hundredths of a day), and at the place's own measure they go; old word is forgotten, and starts again from nothing.
static func far_mark(world, defs, p: Dictionary) -> Dictionary:
	var today := Clock.day(world.time)
	if off or not p.has("word_p") or today - int(p.word_t) >= WORD_DAYS:
		p.erase("word_r")
		return NONE
	if world.time - int(p.get("band_at", -1000000000)) < int(defs.config.far.band.rest_days) * Clock.DAY:
		return NONE   # (those who would have gone went lately)
	p["word_r"] = int(p.get("word_r", 0)) + roundi(_drawn(p) * 100.0)
	if int(p.word_r) < roundi(lerpf(FAR_SET_OUT[0], FAR_SET_OUT[1], _draw(world, int(p.id), int(p.get("band_at", 0)) / Clock.DAY, "far")) * 100.0):
		return NONE
	if snow(defs, world.time) or snow(defs, world.time + BEFORE_SNOW * Clock.DAY):
		return NONE   # (their minds are made up; they go when it's warm enough to sleep out)
	return {"place": String(p.word_p), "b": int(p.word_b)}


## Those who came for it: greedy folk, armed, who have all heard where they are going.
static func far_party(world, defs, p: Dictionary, party: Array, rich: Dictionary) -> void:
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	var Inventory = Lazy.l("res://sim/systems/inventory.gd")
	for i in party.size():
		var e = party[i]
		var other := "bold"
		for t in Traits.of(defs, e):
			if String(t) != "greedy" and String(t) != "caring" and String(t) != "timid":
				other = String(t)
		e.ai["traits"] = ["greedy", "bold" if i == 0 else other]
		var arm := "axe" if i == 0 else "spear"
		if defs.has("items", arm) and Inventory.count(e.inventory, arm) == 0:
			Inventory.add(e.inventory, arm, 1)
			world.ledger_change(arm, 1)
		if not world.skipping:
			Lazy.l("res://sim/systems/news.gd").learn(world, e, {"k": "ways", "p": String(rich.place), "s": "", "t": world.time, "n": 0,
					"m": Places.members(world, String(rich.place)).size(), "b": roundi(int(rich.b) / 100.0 * Lazy.l("res://sim/systems/prosperity.gd").BANDS.size())})
	p.erase("word_r")
	p.erase("word_p")   # (the greedy of it have gone: till a trader says so again)


# --- jealousy -----------------------------------------------------------------------------------------------------

static func _pe(world, pid: String):
	return world.entities.get(int(world.place_ids.get(pid, -1)))


## `from` gave to `to` (Kindness: alms, a gift): not stingy for SHARED_DAYS.
static func shared(world, from: String, to: String) -> void:
	var pe = _pe(world, to)
	if pe == null or from == "" or from == to:
		return
	var sh: Dictionary = pe.ai.get(SHARED, NONE).duplicate()
	sh[from] = Clock.day(world.time)
	pe.ai[SHARED] = sh
	if pe.ai.get(ENVY, NONE).has(from):
		var en: Dictionary = pe.ai[ENVY].duplicate()
		en.erase(from)
		pe.ai[ENVY] = en


## How far `pid` envies `of`, 0..1.
static func envy(world, pid: String, of: String) -> float:
	var pe = _pe(world, pid)
	return float(pe.ai.get(ENVY, NONE).get(of, 0)) / 1000.0 if pe != null else 0.0


static func _envy_day(world, defs, pid: String, places: Array) -> void:
	var pe = _pe(world, pid)
	if pe == null:
		return
	var folk := Places.members(world, pid)
	var mine := riches(world, defs, pid)
	var at := Vector2(Places.area(world, pid).get_center())
	var today := Clock.day(world.time)
	var sh: Dictionary = pe.ai.get(SHARED, NONE)
	var best := ""
	var best_gap := 0.0
	for q in places:
		if q == pid or Vector2(Places.area(world, q).get_center()).distance_to(at) > NEIGHBOUR or today - int(sh.get(q, -SHARED_DAYS)) < SHARED_DAYS:
			continue
		if not Lazy.l("res://sim/systems/pacts.gd").between(world, pid, q).is_empty():
			continue
		var gap := heard(world, defs, folk, q) - mine
		if gap > best_gap:
			best = q
			best_gap = gap
	var was: Dictionary = pe.ai.get(ENVY, NONE)
	if best_gap <= GAP_FROM:
		if not was.is_empty():
			pe.ai.erase(ENVY)
		return
	var v := clampf((best_gap - GAP_FROM) / (1.0 - GAP_FROM), 0.0, 1.0)
	pe.ai[ENVY] = {best: roundi(v * 1000.0)}
	var o = Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, best)   # (whoever heads it answers for it)
	for e in folk:
		if e.id == world.pc or o == null:
			continue
		var op := Social.opinion(world, e.id, o.id)
		if op > RESENT_FLOOR:
			Social.shift(world, e.id, o.id, -minf(RESENT * v, op - RESENT_FLOOR))
	if today - int(pe.ai.get("grumbled", -SHARED_DAYS)) >= SHARED_DAYS and v >= 0.2:
		pe.ai["grumbled"] = today
		world.record("resents", [], {"place": pid, "of": best})
		if not world.skipping:
			for e in folk:
				Lazy.l("res://sim/systems/news.gd").learn(world, e, {"k": "resents", "p": pid, "s": best, "nm": Places.label(world, best), "t": world.time})
