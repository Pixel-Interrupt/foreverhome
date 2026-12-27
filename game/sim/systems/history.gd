extends RefCounted
## 0.82 UI (the designer: "show only the main points" in the history, and "also wipe out the old
## history items that won't be shown (it loads slowly)"): what the homestead's history
## (`world.homestead_history`, Menu → History) keeps. Births and deaths, partnerships begun and
## ended, people joining or leaving the village, big fights with bands, alliances shifting, and the
## line's own beginnings (the founding, a new character, an heir). Nothing else is written there
## from now on (`World.record` asks `keeps`), and a world from before has the rest taken out once,
## on load (`trim`, stamp MARK on the homestead entity's `ai`; set at founding by `mark_new`).
##
## The event log (`world.events`) is untouched: it is what life stories, obituaries, the away
## card, news and the rest read, and it still holds every one of these kinds (World.KEEP_KINDS).
## Only the history's copy goes. Whole numbers only (no format bump).

const Lazy := preload("res://sim/core/lazy.gd")

const MARK := "hist082"

## The line's own beginnings, the band fights' and the alliances' kinds: kept as recorded (the
## systems that write them already ask whether they are the player's village's).
const KEEP := {
	"founded": true, "arrived": true, "succeeded": true, "new_character": true,
	"founded_home": true, "founding_failed": true, "founded_village": true, "left_home": true, "came_home": true,
	"clash": true, "sally_over": true, "razed": true, "challenged": true,
	"pact_made": true, "pact_ended": true, "grudge_formed": true, "grudge_ended": true, "made_peace": true,
	"rebelled": true, "rebellion_over": true, "broke_away": true,
	"apprenticed": true,   # 0.99: recorded for history only for the player (sim/systems/apprentice.gd)
	"stepped_down": true,   # 0.85: a head stood down (sim/systems/trouble.gd)
	"joined_village": true,   # 0.90: the player joined a village founded on ground they built (sim/systems/strikeout.gd)
	"band_permanent": true, "band_challenged": true, "band_joined": true,   # 0.92: the permanent band (sim/systems/camp_band.gd)
}

## Comings and goings (and births): written for every village, so kept only when about the
## village the history is of (any of these data keys naming it).
const AT_HOME := {
	"born": true, "came_of_age": true, "joined": true, "settled": true, "settled_in": true, "moved_in": true,
	"taken_in": true, "took_in": true, "took_refuge": true, "couple_settled": true, "left": true, "moved": true,
	"exodus": true, "turned_out": true, "driven_out": true,
	"hollow_land": true, "ash_sown": true, "let_god_go": true,   # 0.86: the descent dated (sim/systems/hollow.gd)
	"shrine_wronged": true,   # 0.86: a god's shrine of the village taken down or burned (sim/systems/gods.gd)
	"plan_dropped": true,   # 0.86: a plan its materials could not be had for, given up (sim/systems/supply.gd)
	"coin_struck": true,   # 0.97: the village's first coin struck (sim/systems/mint.gd: only the first is marked for history)
	"trip_over": true,   # 1.2 (band_disband_told): a band of the village home (sim/systems/trip.gd), the player's or not
}
const PLACE_KEYS := ["place", "to", "from"]

## A fight is big enough to keep when the other side had this many people (a band, not a wolf
## or one thief).
const BIG_FIGHT := 2


## Whether the history keeps this event (one already recorded with `history` true).
static func keeps(world, ev: Dictionary) -> bool:
	var kind := String(ev.get("kind", ""))
	if KEEP.has(kind):
		return true
	var data: Dictionary = ev.get("data", {})
	match kind:
		"bond_formed", "bond_ended":   # a partnership of someone of the village (Social.form writes every one)
			if String(data.get("type", "")) != "partner":
				return false
			var home := _home(world)
			for id in ev.get("who", []):
				if _home_of(world, int(id)) == home:
					return true
			return false
		"fight":
			return big_fight(data)
		"died":
			return _one_of_ours(world, ev)
	if AT_HOME.has(kind):
		return _about(data, _home(world))
	return false


## A fight with BIG_FIGHT or more people on the side against the homestead's.
static func big_fight(data: Dictionary) -> bool:
	var sides: Array = data.get("sides", [])
	if sides.size() < 2:
		return false
	var names: Dictionary = data.get("names", {})
	var n := 0
	for id in sides[1]:
		if names.has(str(id)):
			n += 1
	return n >= BIG_FIGHT


## Takes out of the history what it no longer keeps, once per world. Returns how many went.
static func trim(world) -> int:
	var hs = world.entities.get(world.homestead)
	if hs != null and int(hs.ai.get(MARK, 0)) > 0:
		return 0
	var kept := []
	for ev in world.homestead_history:
		if keeps(world, ev):
			kept.append(ev)
	var gone: int = world.homestead_history.size() - kept.size()
	world.homestead_history = kept
	if hs != null:
		hs.ai[MARK] = 1
	return gone


## A world founded now has nothing to trim.
static func mark_new(world) -> void:
	var hs = world.entities.get(world.homestead)
	if hs != null:
		hs.ai[MARK] = 1


static func _home(world) -> String:
	return Lazy.l("res://sim/systems/villages.gd").line_home(world)


## Whether any of the data's place keys names `home` (an event naming no place is kept).
static func _about(data: Dictionary, home: String) -> bool:
	var named := false
	for k in PLACE_KEYS:
		if data.has(k) and data[k] is String:
			named = true
			if String(data[k]) == home:
				return true
	return not named


## A death in the village: not a band's (the band fights tell those), not a risen dead's, and
## not someone whose home is known to have been elsewhere.
static func _one_of_ours(world, ev: Dictionary) -> bool:
	var data: Dictionary = ev.get("data", {})
	if data.has("band"):
		return false
	if ev.who.is_empty():
		return true
	var e = world.entities.get(int(ev.who[0]))
	if e == null:
		return true
	if e.ai.has("undead"):
		return false
	var theirs := _home_of(world, int(e.id))
	return theirs == "" or theirs == _home(world)


## Where someone lives (or, dead, lived): their home (at a death the bonds are still there),
## else the place their bed is in (a death from before), else "".
static func _home_of(world, id: int) -> String:
	var e = world.entities.get(id)
	if e == null or e.kind != "person":
		return ""
	var theirs: String = Lazy.l("res://sim/systems/places.gd").home_id(world, e)
	if theirs == "" and e.bed is Vector2i:
		theirs = place_at(world, e.bed)
	return theirs


## The map place whose area holds `pos`, or "".
static func place_at(world, pos: Vector2i) -> String:
	for p in world.map.places:
		if p.area.has_point(pos):
			return String(p.id)
	return ""
