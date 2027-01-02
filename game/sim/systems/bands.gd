extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## 0.77 Viking: bands grow teeth (docs/ROADMAP.md "## 0.77 Viking"; the designer: "storyteller
## bands didn't grow with the villages they prey on, so raids lost their teeth"). Every camping
## band (systems/groups.gd: leavers, a far place's hungry, a storyteller's band that stayed) is
## a band with a name, a leader's renown and a memory (`ai.rb` on its group entity, whole
## numbers). The numbers are data: `bands` in data/config/bands.json.
##  - **What they take.** A band's raiders take food, then, with nobody awake to stop them (night,
##    no watch kept, nobody of the place by the store), weapons, armour and coin (`take_arms`). The
##    best carried is what is worn and wielded (systems/arms.gd), so they wear what they take, and
##    spare weapons go to whoever of the band has none (`share_gear`).
##  - **Tribute.** A strong band (`demand.least` or more, fed) asks goods of a village within
##    `demand.reach` of its camp that it outnumbers (its fighters `demand.outnumber` x the
##    village's forewarned night strength, Trouble.night_strength). Under the player's eyes
##    (Story.seen: the player's home, or someone of it in the bubble) it walks there and camps
##    (`demand`: the storyteller's greedy band, story.gd: a petition to whoever heads the place, the
##    player's in Talk; refused, the raid when its leader means it, systems/strike.gd); anywhere
##    else the head answers at once (`_resolve_now`: Trouble.choose, by the odds, the cost, their
##    nature, their regard of the band's leader and the leader's renown), and a refusal is raided
##    at once by the numbers (`raid_now`: Trouble.clash with the band's own people). A storyteller's
##    greedy incident at a place a band can reach sends that band (`storyteller`).
##  - **Growing.** Fed (lean 0) and winning (its last fight won or paid off), a band may take in one
##    of the discontented a day (`recruit`: grown, mood or belonging low, no partner or child at
##    home, not a village's head, out of the player's sight), within `recruit.reach` of its camp;
##    wanderers join as ever (Groups._wanderers). Beaten, its people scatter (`scatter.chance`
##    each a day for `scatter.days`) and its leader's renown falls. **Natural growth only**: nothing
##    here looks at whom it will raid.
##  - **Renown** is the leader's (`ai.renown` on them, 0..`renown.most`): up with every raid won
##    and tribute paid, down with every fight lost. A known name makes heads more likely to pay and
##    the discontented more likely to come.
##  - **Spending.** Once a day a band with coin, short of food (under `spend.food_days` a head) or
##    with someone unarmed, buys from what the far places make (Far.worth x `spend.markup`, whole
##    coin), abstractly: the coin leaves the world, the goods come into it.
##  - **Remembered.** `rb.h` {place: [raids, paid, refused, won, lost]} from the band's side (won: a
##    raid that got through; lost: beaten off), `rb.y` [paid, refused] by the player's own answer,
##    `rb.from` where it came from. The Realm shows a row per band and its sheet.
##  - **Size.** At most `cap` (12): past it a band splits (`split`: half go, the strongest of them
##    leading, to a camp a way off) while there are fewer than `most` (3) bands on the map; with
##    `most`, a full band takes nobody more, and nobody founds another (`room`).
##  - **Far.** A band whose camp is beyond tiers.far_radius of the player, none of its people in the
##    bubble, on an errand or in a fight, lives a day at a time in tier 3 (`tiers`, from
##    Tier3.update): at midnight (`day`) its people eat, forage and keep the fire as a skip's band
##    does (Groups._band_day), and a hungry one raids by the numbers. Nothing a tick.
## Raiders burn when beaten back or refused tribute: `_burn_hook` (the burning branch wires it).
##
## Band decisions are daily (`day`, from Groups.hour at midnight live and Groups.day in a skip) or
## come of an event (an answer, a raid's end); never in anyone's think.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Threat := preload("res://sim/systems/threat.gd")

const STORY := "res://sim/systems/story.gd"
const TROUBLE := "res://sim/systems/trouble.gd"
const CAMP_BAND := "res://sim/systems/camp_band.gd"   # 0.92: the permanent band
const TIER3 := "res://sim/systems/tier3.gd"
const FAR := "res://sim/systems/far.gd"
const TRADE := "res://sim/systems/trade.gd"
const BURNING := "res://sim/systems/burning.gd"

const H_RAID := 0
const H_PAID := 1
const H_REFUSED := 2
const H_WON := 3
const H_LOST := 4
const ROAD_TILES_AN_HOUR := 8     # a band on the road to a demand: the walk, in hours, at this pace
const GO_STALE_DAYS := 3          # a band set on a road it never finished (a skip, a dropped arrival) is free again
const FAR_DAY_HOURS := 12         # a far band's day is lived at midnight if it has been in tier 3 this long
const HELD_BY := ["raid", "calling", "commit", "follow", "sally", "trip_goods", "abroad"]
const NONE := {}
const NO_LIST := []

static var off := false           # benchmarks and older checks that want the world without it
static var burn_calls := 0        # (checks: how often `_burn_hook` was reached)
static var far_daily := true      # (benches: false keeps far bands in tier 2, an hour at a time, as before)


# --- reading -----------------------------------------------------------------------------------

static func cfg(defs) -> Dictionary:
	return defs.config.bands


static func cap(defs) -> int:
	return int(cfg(defs).cap)


## The living camping bands (not a trip's), in id order.
static func bands(world, defs) -> Array:
	return Groups.groups(world).filter(func(g): return bool(Groups.kind_of(defs, g).get("camp", false)))


## Whether another band can be on the map (a split, a new band of leavers or from far off).
static func room(world, defs) -> bool:
	return bands(world, defs).size() < int(cfg(defs).most)


## Whether a band takes nobody more: at its cap with no room on the map to split.
static func full(world, defs, g) -> bool:
	return Groups.members(world, g).size() >= cap(defs) and not room(world, defs)


static func band_by_id(world, id: int):
	var g = world.entities.get(id)
	return g if g != null and g.kind == "group" and g.alive else null


## A band's memory, made the first time it is asked for.
static func state(g) -> Dictionary:
	if not g.ai.has("rb"):
		g.ai["rb"] = {"h": {}, "y": [0, 0], "w": 0}
	return g.ai.rb


## The band's line with a place: [raids, paid, refused, won, lost].
static func history(g, place: String) -> Array:
	var h: Dictionary = g.ai.get("rb", NONE).get("h", NONE)
	return (h[place] as Array).duplicate() if h.has(place) else [0, 0, 0, 0, 0]


## The leader's renown (0 with no leader).
static func renown(world, g) -> int:
	var lead = Groups.leader(world, g)
	return int(lead.ai.get("renown", 0)) if lead != null and lead.alive else 0


## What the band could put up: each of them at their worth as a fighter (half at least).
static func strength(world, defs, people: Array) -> float:
	var s := 0.0
	for e in people:
		s += maxf(0.5, Threat.fighter(world, defs, e))
	return s


## How many of them carry a weapon.
static func armed(defs, people: Array) -> int:
	var n := 0
	for e in people:
		if not Needs.carried_weapon(defs, e, "melee").is_empty() or not Needs.carried_weapon(defs, e, "ranged").is_empty():
			n += 1
	return n


## Whether the band is under way at a place (a storyteller's demand) or on the road to one.
static func engaged(g) -> bool:
	return g.ai.has("story") or g.ai.get("rb", NONE).has("go")


static func _is_far(people: Array) -> bool:
	return not people.is_empty() and people.all(func(e): return e.tier == 3)


# --- the record --------------------------------------------------------------------------------

## Something between the band and a place: "raid", "paid", "refused", "won", "lost". `by_pc`: the
## player answered it. Renown moves with it (the leader's).
static func note(world, defs, g, place: String, what: String, by_pc := false) -> void:
	if off or g == null or place == "" or not defs.config.has("bands"):
		return
	var st := state(g)
	var h: Array = history(g, place)
	var i: int = {"raid": H_RAID, "paid": H_PAID, "refused": H_REFUSED, "won": H_WON, "lost": H_LOST}.get(what, -1)
	if i < 0:
		return
	h[i] = int(h[i]) + 1
	st.h[place] = h
	var r: Dictionary = cfg(defs).renown
	var lead = Groups.leader(world, g)
	var dr := 0
	match what:
		"won":
			dr = int(r.won)
			st["w"] = 1
		"paid":
			dr = int(r.paid)
			st["w"] = 1
		"lost":
			dr = -int(r.lost)
			st["w"] = -1
			st["lt"] = world.time
	if lead != null and lead.alive and dr != 0:
		lead.ai["renown"] = clampi(int(lead.ai.get("renown", 0)) + dr, 0, int(r.most))
	if what == "won":
		_revenge_won(world, defs, g, place)   # 0.87: a grudge's raid got through: the village put to the torch
	if by_pc and what in ["paid", "refused"]:
		var y: Array = st.get("y", [0, 0])
		y[0 if what == "paid" else 1] = int(y[0 if what == "paid" else 1]) + 1
		st["y"] = y


## A raider of a band got away with goods from a place (Raids._robbed, live): one raid won for the
## band, however many of them carried something off (one record a place in half a day).
static func on_robbed(world, defs, e, place: String) -> void:
	var g = Groups.group_of(world, e)
	if g == null or not bool(Groups.kind_of(defs, g).get("camp", false)):
		return
	var st := state(g)
	var last: Array = st.get("lr", NO_LIST)
	if not last.is_empty() and String(last[0]) == place and world.time - int(last[1]) < 12 * Clock.HOUR:
		return
	st["lr"] = [place, world.time]
	note(world, defs, g, place, "raid")
	note(world, defs, g, place, "won")


## A band's raid beaten off (live: Raids._away_at_store's clash held; story.gd's refused band beaten).
static func on_beaten(world, defs, g, place: String, refused := false) -> void:
	if g == null:
		return
	note(world, defs, g, place, "lost")
	_burn_hook(world, defs, g, place)


## 0.77 (the burning branch wires it: "raiders burn when beaten back or refused tribute"). Called
## when a band's raid is beaten back, and after the raid that follows a refused demand, whatever
## came of it. `target` is the place id. Does nothing yet: the lead wires burning here at merge,
## e.g. `if Lazy.has_script("res://sim/systems/burning.gd"): Lazy.l(...).raiders_burn(world, defs, band, target)`.
## Wired at the 0.77 merge (systems/burning.gd): one building of the place is put to the torch,
## the burnable one nearest the band's leader (no draw), at most once a day a place a band
## (`ai.burnt` [place, day] on the band). Raiders are taken to carry fire (`abstract`).
static func _burn_hook(world, defs, band, target: String) -> void:
	burn_calls += 1   # (counted for tools/check_bands077.gd)
	if world == null or band == null or target == "" or not world.place_ids.has(target):
		return
	var day: int = world.time / Clock.DAY
	var last: Array = band.ai.get("burnt", [])
	if not last.is_empty() and String(last[0]) == target and int(last[1]) == day:
		return
	var lead = Groups.leader(world, band)
	if lead == null or not lead.alive:
		return
	var Burning = Lazy.l(BURNING)
	var list: Array = Burning.to_burn(world, defs, target)
	if list.is_empty():
		return
	var from: Vector2i = lead.pos if lead.pos != null else Places.area(world, target).get_center()
	var best = null
	var best_d := 1 << 30
	for st in list:
		var d: int = absi(int(st.pos[0]) - from.x) + absi(int(st.pos[1]) - from.y)
		if d < best_d or (d == best_d and int(st.id) < int(best.id)):
			best_d = d
			best = st
	if Burning.set_alight(world, defs, lead, int(best.id), true) == "":
		band.ai["burnt"] = [target, day]


# --- what raiders take ---------------------------------------------------------------------------

## Nobody awake to stop them: night, no watch kept, nobody of the place awake by the store (`spot`).
static func unwatched(world, defs, place: String, spot = null) -> bool:
	if Clock.daylight(world.time, defs.config.calendar) > 0.0:
		return false
	if Lazy.l(TROUBLE).keeps_watch(world, place):
		return false
	if spot != null and Raids._watched(world, spot, place, null) != null:
		return false
	return true


## Whether `e` is one of a camping band (their raids take by this file's rule).
static func member(world, defs, e) -> bool:
	if off or not defs.config.has("bands"):
		return false
	var g = Groups.group_of(world, e)
	return g != null and bool(Groups.kind_of(defs, g).get("camp", false)) and not g.ai.has("story")


## After the food (Raids._take), unwatched: the best weapon in the store better than the one they
## carry, a piece of armour for each slot they have none in, a shield if they have none, and coin
## up to `loot.coin`. A store's security keeps its share. Into their pack (a move). {item: qty}.
static func take_arms(world, defs, store: Dictionary, e) -> Dictionary:
	var got := {}
	if store == null or not store.has("storage"):
		return got
	var keep: float = Lazy.l(TROUBLE).kept_share(defs, store)
	var have_die := _die_of(defs, e)
	var best_w := ""
	var best_die := have_die
	var slots := {}
	for s in e.inventory:
		var d: Dictionary = defs.get_def("items", String(s.item))
		if int(d.get("armour", 0)) > 0 and "clothing" in d.get("tags", NO_LIST):
			slots[String(d.get("slot", ""))] = true
		if int(d.get("block", 0)) > 0:
			slots["shield"] = true
	var armour := {}   # slot -> [armour, item]
	var coin := ""
	for sk in store.storage:
		var item := String(sk.item)
		var can: int = int(sk.qty) - floori(float(sk.qty) * keep)   # (a lone piece goes: arms aren't grabbed by the handful)
		if can <= 0:
			continue
		var d: Dictionary = defs.get_def("items", item)
		if d.has("weapon"):
			if String(d.weapon.get("kind", "melee")) != "melee":
				continue
			var die: float = Lazy.l("res://sim/systems/arms.gd").avg(String(d.weapon.get("damage", "d4")))
			if die > best_die or (die == best_die and best_w != "" and item < best_w):
				best_w = item
				best_die = die
		elif int(d.get("block", 0)) > 0 and not slots.has("shield"):
			var turns: int = Lazy.l("res://sim/systems/arms.gd").block_of(defs, item, int(sk.get("q", 0)))   # 1.7: as good as it is
			if not armour.has("shield") or turns > int(armour.shield[0]):
				armour["shield"] = [turns, item]
		elif int(d.get("armour", 0)) > 0 and "clothing" in d.get("tags", NO_LIST):
			var slot := String(d.get("slot", ""))
			if not slots.has(slot) and (not armour.has(slot) or int(d.armour) > int(armour[slot][0])):
				armour[slot] = [int(d.armour), item]
		elif Lazy.l(TRADE).COIN_TAG in d.get("tags", NO_LIST):
			coin = item
	var want := []
	if best_w != "":
		want.append([best_w, 1])
	var ks := armour.keys()
	ks.sort()
	for k in ks:
		want.append([String(armour[k][1]), 1])
	if coin != "":
		want.append([coin, int(cfg(defs).loot.coin)])
	for w in want:
		var item := String(w[0])
		var n: int = mini(int(w[1]), Inventory.count(store.storage, item) - floori(float(Inventory.count(store.storage, item)) * keep))
		n = mini(n, Inventory.room_for(defs, e, item))
		if n <= 0:
			continue
		var t := Inventory.take(store.storage, item, n, Inventory.BEST)
		Inventory.give(e.inventory, item, t)
		got[item] = int(got.get(item, 0)) + int(t.qty)
	return got


static func _die_of(defs, e) -> float:
	var w: Dictionary = Needs.carried_weapon(defs, e, "melee")
	if w.is_empty() or not w.has("weapon"):
		return 0.0
	return Lazy.l("res://sim/systems/arms.gd").avg(String(w.weapon.get("damage", "d4")))


## The band's spare weapons go to those of it with none: each carries their best, and whoever has
## another of a kind gives it to one with nothing of that kind. Moves; the ledger is untouched.
static func share_gear(world, defs, people: Array) -> int:
	var spares := []   # [owner, item]
	for e in people:
		var best: Dictionary = Needs.carried_weapon(defs, e, "melee")
		var best_item := String(best.get("id", "")) if not best.is_empty() else ""
		for s in e.inventory:
			var d: Dictionary = defs.get_def("items", String(s.item))
			if not d.has("weapon") or String(d.weapon.get("kind", "melee")) != "melee":
				continue
			var n: int = int(s.qty) - (1 if String(s.item) == best_item else 0)
			for i in maxi(0, n):
				spares.append([e, String(s.item)])
	var moved := 0
	for e in people:
		if spares.is_empty():
			break
		if not Needs.carried_weapon(defs, e, "melee").is_empty():
			continue
		for i in spares.size():
			var row: Array = spares[i]
			if row[0] == e:
				continue
			if Inventory.room_for(defs, e, String(row[1])) <= 0:
				continue
			Inventory.give(e.inventory, String(row[1]), Inventory.take(row[0].inventory, String(row[1]), 1, Inventory.BEST))
			spares.remove_at(i)
			moved += 1
			break
	return moved


# --- the day -------------------------------------------------------------------------------------

## Once a game day for every band (Groups.hour at midnight; Groups.day in a skip, after the bands'
## own days there): a far band's day lived, then scatter, spend, recruit, split and a demand.
static func day(world, defs) -> void:
	if off or not defs.config.has("bands"):
		return
	world._defs = defs
	for g in bands(world, defs):
		if not g.alive or g.ai.has("story"):
			continue   # (a storyteller's band under way at a place lives by its hours there: story.gd)
		var st := state(g)
		if st.has("go"):
			if world.time - int(st.go.get("at", 0)) < GO_STALE_DAYS * Clock.DAY:
				continue   # on the road to a demand
			st.erase("go")
		var people := Groups.members(world, g)
		if people.is_empty():
			continue
		Lazy.l("res://sim/systems/rustle.gd").day(world, defs, g, people)   # 1.7: an animal taken on the road, eaten when they're short
		if not world.skipping and far_daily and _is_far(people):
			_far_life(world, defs, g, people)
			people = Groups.members(world, g)
			if people.is_empty() or not g.alive or g.ai.has("story") or st.has("go"):
				continue
		_scatter(world, defs, g, people, st)
		people = Groups.members(world, g)
		if Lazy.l(CAMP_BAND).mine(world, defs, g):
			Lazy.l(CAMP_BAND).day(world, defs, g, people)   # 0.92: the player's own band: the player decides its raids, demands and moves
			continue
		if people.size() <= 1:
			continue   # (Groups' membership breaks it up at its midnight)
		spend(world, defs, g, people)
		if Lazy.l("res://sim/systems/strikeout.gd").joint_day(world, defs, g):
			continue   # 0.87: founded the village beside the player's ground with them, the player away
		if Lazy.l("res://sim/systems/strikeout.gd").band_day(world, defs, g, people) != "":
			continue   # 0.85: settled, and founded a village where it camped (strikeout.gd)
		recruit(world, defs, g, people, st)
		people = Groups.members(world, g)
		split(world, defs, g, people)
		people = Groups.members(world, g)
		_revenge_day(world, defs, g, people)   # 0.87: a revenge band turns its raid on the razer's village
		_demand_day(world, defs, g, people, st)
	Lazy.l(CAMP_BAND).patrol_day(world, defs)   # 0.92: villages a band raided send patrols at its camp
	Lazy.l("res://sim/systems/tend.gd").day(world, defs)   # 0.92: a healer goes to a village whose sick nobody sees to
	Lazy.l("res://sim/systems/seek.gd").day(world, defs)   # 0.96: seeking bands' days at their teachers' villages; a village in need sends a seeker
	Lazy.l("res://sim/systems/prospect.gd").day(world, defs)   # 0.96: a village wanting ore sends a prospector to a tale of it
	Lazy.l("res://sim/systems/parties.gd").npc_day(world, defs)   # 1.2 (work_parties): a smithing village short of stone or ore sends a work party
	Lazy.l("res://sim/systems/mint.gd").day(world, defs)   # 0.97: a village's head who knows the mint works toward coin, rarely
	Lazy.l("res://sim/systems/expel.gd").day(world, defs)   # 0.97: a head sends away one most of the village dislikes, rarely


## A far band's day (tier 3): the skip's band day (Groups._band_day: the camp, the pack's food, the
## fire, foraging, and a hungry band's raid, `hunger_raid`), its people kept in tier 3. Lived when they
## have been in tier 3 FAR_DAY_HOURS or more (the hours before were lived an hour at a time).
static func _far_life(world, defs, g, people: Array) -> void:
	var Tier3 = Lazy.l(TIER3)
	var since: int = world.time
	for e in people:
		since = mini(since, int(e.t2.get(Tier3.KEY, world.time)))
	if world.time - since >= FAR_DAY_HOURS * Clock.HOUR:
		Groups._band_day(world, defs, g, Groups.kind_of(defs, g), true)
	for e in Groups.members(world, g):
		if e.tier == 3:
			e.t2[Tier3.KEY] = world.time


## A beaten band (its last fight lost within `scatter.days`): each but the leader may go their way.
static func _scatter(world, defs, g, people: Array, st: Dictionary) -> void:
	var c: Dictionary = cfg(defs).scatter
	if int(st.get("w", 0)) >= 0 or world.time - int(st.get("lt", -(1 << 40))) > int(c.days) * Clock.DAY or people.size() <= 1:
		return
	var lead = Groups.leader(world, g)
	for e in people:
		if e == lead or not e.alive:
			continue
		if world.rng.randf() < float(c.chance):
			Groups._leave_group(world, defs, e, g, "left")
			world.record("band_scattered", [e.id, g.id], {"name": g.name})


# --- growing ---------------------------------------------------------------------------------------

## Someone a band could take in: grown, of a village (not the player, not its head), out of the
## player's sight, free (Moving's rule), no partner and no child at home, and unhappy there.
static func discontented(world, defs, e, head_id: int) -> bool:
	if not free_to_go(world, defs, e, head_id):
		return false
	var c: Dictionary = cfg(defs).recruit
	return Needs.mood(defs, e) < float(c.mood_below) or float(e.needs.get("belonging", 100.0)) < float(c.belonging_below)


## Whether someone could leave their village for the road at all: grown and settled, no partner, no young child,
## not the head, not the player, nor before the player's eyes. (1.5: systems/outlaws.gd asks it too.)
static func free_to_go(world, defs, e, head_id: int) -> bool:
	if e.id == world.pc or e.kind != "person" or not e.alive or (e.tier == 1 and not world.skipping) or e.ai.has("undead") or e.ai.has("fugitive"):
		return false
	if not Lazy.l("res://sim/systems/moving.gd")._settled(world, e) or not Groups.bond_of(world, e.id).is_empty():
		return false
	if not Lazy.l(TROUBLE)._grown(world, defs, e):
		return false
	if e.id == head_id:
		return false
	if not Social.bonds_of(world, e.id, "partner").is_empty():
		return false
	for b in Social.bonds_of(world, e.id, "parent"):
		if int(b.a) == e.id:
			var k = world.entities.get(int(b.b))
			if k != null and k.alive and not Lazy.l(TROUBLE)._grown(world, defs, k):
				return false
	return true


## A fed and winning band may take one in today: the most discontented within reach of its camp.
static func recruit(world, defs, g, people: Array, st: Dictionary) -> Variant:
	var c: Dictionary = cfg(defs).recruit
	if g.pos == null or int(g.ai.get("lean", 0)) > 0 or int(st.get("w", 0)) <= 0:
		return null
	if people.size() >= cap(defs) and not room(world, defs):
		return null
	var chance := float(c.chance) * (1.0 + float(c.renown) * renown(world, g))
	if world.rng.randf() >= chance:
		return null
	var Tier3 = Lazy.l(TIER3)
	var best = null
	var best_v := 0.0
	var best_p := ""
	for p in world.map.places:
		var pid := String(p.id)
		if not world.place_ids.has(pid) or Tier3.reach(Places.area(world, pid), g.pos) > float(c.reach):
			continue
		var folk := Places.members(world, pid)
		if folk.size() < 2:
			continue   # (not the last of a place)
		var head = Lazy.l(TROUBLE).decider(world, defs, pid)
		for m in folk:
			if not discontented(world, defs, m, head.id if head != null else -1):
				continue
			var v: float = maxf(0.0, float(c.mood_below) - Needs.mood(defs, m)) + maxf(0.0, float(c.belonging_below) - float(m.needs.get("belonging", 100.0))) + 1.0
			if v > best_v or (v == best_v and best != null and m.id < best.id):
				best = m
				best_v = v
				best_p = pid
	if best == null:
		return null
	take_in(world, defs, g, best, best_p)
	return best


## `e` leaves home for the band (Groups.leave: the home bond ends) and joins it at its camp.
static func take_in(world, defs, g, e, from: String) -> void:
	var far: bool = _is_far(Groups.members(world, g))
	Groups.surface(world, defs, e)   # (a far village's: their time lived first)
	Groups.leave(world, e, from)
	Groups.join(world, defs, e, g)
	var lead = Groups.leader(world, g)
	if lead != null:
		Social.shift(world, e.id, lead.id, Groups.WELCOME)
		Social.shift(world, lead.id, e.id, Groups.WELCOME)
	if e.pos != null and e.tier == 2:
		Lazy.l("res://sim/systems/tiers.gd").arrive(world, defs, e, g.pos)   # 0.79: from away into the bubble, at its edge
	else:
		e.pos = g.pos
	var bed := Places.free_bed(world, defs, Groups.camp_rect(g), e)
	e.bed = bed if bed.x >= 0 else null
	if far and not world.skipping and far_daily:
		Lazy.l(TIER3).lower(world, defs, e)
	world.record("band_recruited", [e.id, g.id], {"name": g.name, "place": from}, Lazy.l(TROUBLE)._mine(world, from))


## Past the cap the band splits: half go (those who think least of the leader first), the strongest
## of them leading, to a camp a way off, while there is room on the map; without room, the newest
## past the cap go their own way. The new band starts its own record (`from` the old one).
static func split(world, defs, g, people: Array) -> Variant:
	if people.size() <= cap(defs):
		return null
	var lead = Groups.leader(world, g)
	if not room(world, defs) or g.pos == null:
		var extra := people.slice(cap(defs))
		for e in extra:
			if e != lead:
				Groups._leave_group(world, defs, e, g, "left")
		return null
	var rest := people.filter(func(e): return e != lead)
	rest.sort_custom(func(a, b):
		var oa := Social.opinion(world, a.id, lead.id) if lead != null else 0.0
		var ob := Social.opinion(world, b.id, lead.id) if lead != null else 0.0
		return oa < ob if oa != ob else a.id < b.id)
	var go := rest.slice(0, people.size() / 2)
	var new_lead = Groups._strongest(world, go, null)
	var spot := Groups.camp_spot(world, defs, g.pos, g.pos, Groups.berth(defs, new_lead))
	if spot.x < 0:
		return null
	var kind := String(g.ai.get("type", ""))
	var ng = Groups._new_group(world, defs, kind, Groups._band_name(world, defs, kind, new_lead), spot)
	Groups._place_camp(world, defs, ng, spot)
	for e in go:
		Groups.surface(world, defs, e)   # (out of tier 3: the tiers' next look decides for the new camp)
	for e in go:
		Groups._unbind(world, e, g)
		Groups._bind(world, defs, e, ng, e == new_lead)
		e.pos = spot
		e.t2.erase("spot")
		e.t2.erase("work")
	for e in go:
		var bed := Places.free_bed(world, defs, Groups.camp_rect(ng), e)
		e.bed = bed if bed.x >= 0 else null
	world._home_cache = {}
	ng.ai["moved"] = world.time
	var nst := state(ng)
	nst["from"] = "split:" + g.name
	nst["w"] = int(state(g).get("w", 0))
	new_lead.ai["renown"] = maxi(int(new_lead.ai.get("renown", 0)), renown(world, g) / 2)
	world.record("band_split", [new_lead.id, g.id, ng.id], {"name": g.name, "new": ng.name, "n": go.size()}, true)
	return ng


# --- spending ----------------------------------------------------------------------------------------

## Once a day: a band with coin, short of food or with someone unarmed, buys what the far places
## make: the best food for the coin, the cheapest weapon for each with none. Whole coin, at most
## `spend.most` a day. The coin leaves the map (the ledger) for the seller's purse (0.85, `_to_seller`),
## the goods come into it.
static func spend(world, defs, g, people: Array) -> Dictionary:
	var c: Dictionary = cfg(defs).spend
	var Far = Lazy.l(FAR)
	var coin: String = Far._coin(defs)
	if coin == "":
		return {}
	var purse := 0
	for e in people:
		purse += Inventory.count(e.inventory, coin)
	var budget: int = mini(purse, int(c.most))
	if budget <= 0:
		return {}
	var market := _market(world, defs)
	if market.is_empty():
		return {}
	var bought := {}
	var per := Raids.per_day_food(defs)
	var food := 0.0
	for e in people:
		food += Lazy.l("res://sim/systems/ai.gd").food_in(defs, e.inventory)
	var short: float = float(c.food_days) * per * people.size() - food
	var best_food = _best(defs, market, "food")
	if short > 0.0 and not best_food.is_empty():
		var price: int = int(best_food.price)
		var n: int = mini(ceili(short / float(best_food.nutrition)), budget / price)
		if n > 0:
			budget -= _buy(world, defs, people, coin, String(best_food.item), n, price, bought)
	# 1.2 (tools_wear; the coordinator: "bands want arms too"): an unarmed member buys first from a
	# smiths' village in reach with arms to spare, coin into its stores (it goes to market with it);
	# the far places' market after, for whoever is still unarmed
	for e in people:
		if budget <= 0:
			break
		if not Needs.carried_weapon(defs, e, "melee").is_empty():
			continue
		var vw := _village_weapon(world, defs, g)
		if vw.is_empty() or int(vw.price) > budget:
			break
		var t := Inventory.take(e.inventory, coin, int(vw.price))
		if int(t.qty) < int(vw.price):
			Inventory.add(e.inventory, coin, int(t.qty))
			continue
		var till = Places.lay_in(world, defs, null, vw.area, coin)   # 1.6: into a store that takes coin (it went into the armoury the club came out of)
		Inventory.add((till if till != null else vw.store).storage, coin, int(vw.price))
		Inventory.move(vw.store.storage, e.inventory, String(vw.item), 1, Inventory.BEST)
		budget -= int(vw.price)
		bought[String(vw.item)] = int(bought.get(String(vw.item), 0)) + 1
	var weapon = _best(defs, market, "weapon")
	if not weapon.is_empty():
		for e in people:
			if budget < int(weapon.price):
				break
			if not Needs.carried_weapon(defs, e, "melee").is_empty():
				continue
			budget -= _buy(world, defs, [e], coin, String(weapon.item), 1, int(weapon.price), bought)
	if not bought.is_empty():
		world.record("band_bought", [g.id], {"name": g.name, "items": bought})
	return bought


## 1.2: the nearest village within a round's reach of `g`'s camp with a melee weapon in its stores beyond
## one a head (Rounds' "arms" spare): {item (its cheapest such), price (its worth to the village in
## whole coin), store} or {}. Never the player's home (they sell by hand).
static func _village_weapon(world, defs, g) -> Dictionary:
	var R = Lazy.l("res://sim/systems/rounds.gd")
	var Trade = Lazy.l(TRADE)
	var cr: Rect2i = Groups.camp_rect(g)
	var c := Vector2(cr.get_center()) if cr.size != Vector2i.ZERO else Vector2(-1e6, -1e6)
	var pc = world.pc_entity()
	var pc_home := Places.home_id(world, pc) if pc != null else ""
	var cw: float = maxf(0.01, Trade.base_worth(defs, Lazy.l(FAR)._coin(defs)))
	var best := {}
	var bd := INF
	for pl in world.map.places:
		var pid := String(pl.id)
		if pid == pc_home or not world.place_ids.has(pid):
			continue
		var area: Rect2i = Places.area(world, pid)
		var d: float = Vector2(area.get_center()).distance_to(c)
		if d > R.REACH or d >= bd:
			continue
		var folk: Array = Places.members(world, pid)
		if folk.is_empty() or R.spare_of(world, defs, pid, {"k": "arms"}) < 1.0:
			continue
		var pick := {}
		for st in Places.stores(world, defs, area):
			for x in st.storage:
				var wd: Dictionary = defs.get_def("items", String(x.item)).get("weapon", NONE)
				if wd.is_empty() or String(wd.get("kind", "melee")) != "melee":
					continue
				var price: int = maxi(1, ceili(float(Trade.value(world, defs, folk[0], String(x.item))) / cw))
				if pick.is_empty() or price < int(pick.price):
					pick = {"item": String(x.item), "price": price, "store": st, "area": area}
		if not pick.is_empty():
			best = pick
			bd = d
	return best


## What the far places make, each at the dearest price among those who make it (one market, by day):
## {item: price in whole coin}.
static func _market(world, defs) -> Dictionary:
	var Far = Lazy.l(FAR)
	var markup: float = float(cfg(defs).spend.markup)
	var cw: float = maxf(0.01, Lazy.l(TRADE).base_worth(defs, Far._coin(defs)))
	var out := {}
	for p in world.far.get("places", []):
		if int(p.get("people", 0)) <= 0:
			continue
		var kind: Dictionary = defs.config.far.kinds.get(String(p.kind), NONE)
		for m in kind.get("makes", NO_LIST):
			var item := String(m.item)
			if not defs.has("items", item):
				continue
			var price: int = maxi(1, ceili(Far.worth(defs, p, item) * markup / cw))
			if not out.has(item) or price < int(out[item]):
				out[item] = price
	return out


## The best of the market for `what`: "food" (most nourishment a coin, eaten as it is) or "weapon"
## (the cheapest melee weapon, then the heaviest blow). {item, price, nutrition} or {}.
static func _best(defs, market: Dictionary, what: String) -> Dictionary:
	var best := {}
	var ks := market.keys()
	ks.sort()
	for item in ks:
		var d: Dictionary = defs.get_def("items", String(item))
		var price: int = int(market[item])
		if what == "food":
			var nu := float(d.get("properties", NONE).get("nutrition", 0.0))
			if nu <= 0.0 or bool(d.get("must_cook", false)) or "seed" in d.get("tags", NO_LIST):
				continue
			if best.is_empty() or nu / price > float(best.nutrition) / int(best.price):
				best = {"item": String(item), "price": price, "nutrition": nu}
		elif d.has("weapon") and String(d.weapon.get("kind", "melee")) == "melee":
			if best.is_empty() or price < int(best.price):
				best = {"item": String(item), "price": price}
	return best


## Pays `n x price` coin from the band's packs (the leader's first) for `n` of an item, into the
## pack of the first with room. Returns the coin spent.
static func _buy(world, defs, people: Array, coin: String, item: String, n: int, price: int, bought: Dictionary) -> int:
	var owe := n * price
	var have := 0
	for e in people:
		have += Inventory.count(e.inventory, coin)
	if have < owe:
		return 0
	var left := owe
	for e in people:
		if left <= 0:
			break
		var t := Inventory.take(e.inventory, coin, left)
		left -= int(t.qty)
	world.ledger_change(coin, -owe)
	_to_seller(world, defs, item, owe)
	var to_give := n
	for e in people:
		if to_give <= 0:
			break
		var k: int = mini(to_give, Inventory.room_for(defs, e, item))
		if k <= 0:
			continue
		Inventory.add(e.inventory, item, k)
		world.ledger_change(item, k)
		to_give -= k
	if to_give > 0 and not people.is_empty():   # (nobody has the room: the leader carries it all the same)
		Inventory.add(people[0].inventory, item, to_give)
		world.ledger_change(item, to_give)
	bought[item] = int(bought.get(item, 0)) + n
	return owe


## 0.85 (the coin sink econ085 left open: coin on the map fell 60 -> 23 in five years of the day
## step, on the days no far trader dealt): what a band pays the far places goes into the purse of
## the far place that sells it (the cheapest of those that make it, as `_market` priced it; ties to
## the first), not out of the world; its traders bring coin back onto the map (Far.purse,
## PURSE_MOST). The ledger still counts only the map's coin.
static func _to_seller(world, defs, item: String, owe: int) -> void:
	var Far = Lazy.l(FAR)
	var markup: float = float(cfg(defs).spend.markup)
	var cw: float = maxf(0.01, Lazy.l(TRADE).base_worth(defs, Far._coin(defs)))
	var best = null
	var best_p := 1 << 30
	for p in world.far.get("places", []):
		if int(p.get("people", 0)) <= 0:
			continue
		var kind: Dictionary = defs.config.far.kinds.get(String(p.kind), NONE)
		for m in kind.get("makes", NO_LIST):
			if String(m.item) != item:
				continue
			var price: int = maxi(1, ceili(Far.worth(defs, p, item) * markup / cw))
			if price < best_p:
				best = p
				best_p = price
	if best != null:
		best["coin"] = mini(Far.PURSE_MOST, Far.purse(defs, best) + owe)


# --- tribute -----------------------------------------------------------------------------------------

## How much a band's name leans a head toward paying (Trouble.choose takes it off the will to
## fight): their regard of its leader x `regard`, and the leader's renown x `renown.awe`.
static func sway(world, defs, p: Dictionary, who) -> float:
	var g = band_by_id(world, int(p.get("rb", -1)))
	if g == null:
		return 0.0
	var lead = Groups.leader(world, g)
	var out := float(cfg(defs).renown.awe) * renown(world, g)
	if lead != null and who != null:
		out += float(cfg(defs).regard) * Social.opinion(world, who.id, lead.id)
	return out


## The day's demand, by chance: the richest village within reach it outnumbers (goods in its stores
## against the walk), not asked within `rest_days`, with no band at it already.
static func _demand_day(world, defs, g, people: Array, st: Dictionary) -> void:
	var c: Dictionary = cfg(defs).demand
	if g.pos == null or Clock.day(world.time) < int(c.first_days) or people.size() < int(c.least) or int(g.ai.get("lean", 0)) > 0:
		return
	if world.rng.randf() >= float(c.chance):
		return
	var t := target(world, defs, g, people)
	if t != "":
		demand(world, defs, g, t)


## Where a band would ask: "" for nowhere. No draws.
static func target(world, defs, g, people: Array) -> String:
	var c: Dictionary = cfg(defs).demand
	var Trouble = Lazy.l(TROUBLE)
	var Story = Lazy.l(STORY)
	var Tier3 = Lazy.l(TIER3)
	var st := state(g)
	var bs := strength(world, defs, people)
	var best := ""
	var best_v := 0.0
	var going := {}
	for o in bands(world, defs):
		var og: Dictionary = o.ai.get("rb", NONE).get("go", NONE)
		if not og.is_empty():
			going[String(og.p)] = true
	var foe := revenge_home(world, g)   # 0.87: a revenge band wants blood of the razer's village, not tribute
	for p in world.map.places:
		var pid := String(p.id)
		if not world.place_ids.has(pid) or Places.members(world, pid).is_empty() or going.has(pid) or pid == foe:
			continue
		var d: float = Tier3.reach(Places.area(world, pid), g.pos)
		if d > float(c.reach):
			continue
		if world.time - int(st.get("dm", NONE).get(pid, -(1 << 40))) < int(c.rest_days) * Clock.DAY:
			continue
		if not Story._active(world, pid, ["greedy", "pursuers", "revenge"]).is_empty():
			continue
		var goods: float = Trouble.store_goods(world, defs, pid)
		if goods < float(defs.config.trouble.demand_least) / float(defs.config.trouble.demand_share):
			continue   # (nothing worth the asking)
		if bs < float(c.outnumber) * Trouble.night_strength(world, defs, pid, true):
			continue
		var v := goods / (1.0 + d / 50.0)
		if v > best_v:
			best = pid
			best_v = v
	return best


## A storyteller's greedy incident at `place` (story.gd `fire`): a band that can reach it, free and
## fed, is who comes. False when there is none (the storyteller's strangers come, as before).
static func storyteller(world, defs, place: String) -> bool:
	if off or not defs.config.has("bands"):
		return false
	var Tier3 = Lazy.l(TIER3)
	var best = null
	var best_d := 1e9
	for g in bands(world, defs):
		if engaged(g) or g.pos == null or int(g.ai.get("lean", 0)) > 0:
			continue
		var people := Groups.members(world, g)
		if people.size() < 2:
			continue
		var d: float = Tier3.reach(Places.area(world, place), g.pos)
		if d <= float(cfg(defs).demand.reach) and d < best_d:
			best = g
			best_d = d
	if best == null:
		return false
	return demand(world, defs, best, place)


## The band asks goods of `place`. Under the player's eyes it walks there first (an arrival due in
## the storyteller's schedule: a watchtower sees it on the road), then camps and asks (story.gd
## `_fire_greedy` with `rb`). Anywhere else the head answers now (`_resolve_now`). True if asked.
static func demand(world, defs, g, place: String) -> bool:
	var Story = Lazy.l(STORY)
	var Trouble = Lazy.l(TROUBLE)
	var st := state(g)
	if not st.has("dm"):
		st["dm"] = {}
	st.dm[place] = world.time
	var want: int = Trouble.demand(world, defs, place)
	if Story.seen(world, place) and not world.skipping:
		var d: float = Lazy.l(TIER3).reach(Places.area(world, place), g.pos)
		var hours: int = clampi(ceili(d / ROAD_TILES_AN_HOUR), 2, 30)
		st["go"] = {"p": place, "at": world.time + hours * Clock.HOUR}
		Story.state(world, place).next.append({"do": "band", "at": world.time + hours * Clock.HOUR, "kind": "greedy", "extra": {"rb": g.id, "want": want}})
		if Story._tower(world, defs, place):
			Trouble.set_watch(world, defs, place)   # (seen on the road: a watch is kept)
			Story._watch(world, defs, place)
		return true
	return _resolve_now(world, defs, g, place, want)


## The band comes to `place` to ask (story.gd `_fire_greedy`, at its arrival): out of tier 3, its
## camp made at its leader's berth from the place. Its people, or [] if it can't (gone, busy, no camp).
static func come(world, defs, g, place: String) -> Array:
	if g == null or not g.alive or g.ai.has("story"):
		return []
	var st := state(g)
	st.erase("go")
	var people := Groups.members(world, g)
	if people.size() < 2:
		return []
	for e in people:
		if e.tier == 3:
			Lazy.l(TIER3).lift_one(world, defs, e)
	var spot := Groups.camp_spot(world, defs, Places.area(world, place).get_center(), Vector2i(-1, -1), Groups.berth(defs, Groups.leader(world, g)))
	if spot.x < 0:
		return []
	Groups.relocate(world, defs, g, spot)
	return Groups.members(world, g)


## The petition answered by a place's head where nobody sees (or in a skip): Trouble.choose, the
## player's very options; paid, the goods go to the leader; refused, the raid now.
static func _resolve_now(world, defs, g, place: String, want: int) -> bool:
	var Trouble = Lazy.l(TROUBLE)
	var Story = Lazy.l(STORY)
	var who = Trouble.decider(world, defs, place)
	var lead = Groups.leader(world, g)
	if who == null or lead == null:
		return false
	var people := Groups.members(world, g)
	var p := {"kind": "greedy", "want": want, "n": people.size(), "str": snappedf(strength(world, defs, people), 0.01), "rb": g.id, "lead": lead.id, "place": place}
	var choice: String = Trouble.choose(world, defs, place, p, who)
	var mine: bool = Trouble._mine(world, place)
	var log_id: int = Story._log(world, place, "greedy", -1, {"n": people.size(), "want": want, "rb": g.id, "nm": g.name})
	if choice == "pay":
		var got: Dictionary = Story._hand_over(world, defs, Places.area(world, place), want, lead.inventory)
		if not got.is_empty():
			var worth: int = Story._worth_of(defs, got)
			var s: Dictionary = Story.state(world, place)
			s["known"] = int(s.get("known", 0)) + roundi(float(worth) * float(defs.config.trouble.paid_known))
			note(world, defs, g, place, "paid", who.id == world.pc)
			world.record("band_demand", [who.id, lead.id], {"place": place, "rb": g.id, "name": g.name, "want": want, "choice": "paid", "items": got}, mine)
			Story._log_outcome(world, place, log_id, "paid")
			share_gear(world, defs, people)
			return true
	note(world, defs, g, place, "refused", who.id == world.pc)
	world.record("band_demand", [who.id, lead.id], {"place": place, "rb": g.id, "name": g.name, "want": want, "choice": "refused"}, mine)
	Trouble.set_watch(world, defs, place)
	var res := raid_now(world, defs, g, place, true)
	Story._log_outcome(world, place, log_id, "refused")
	Story._log_outcome(world, place, log_id, "raided" if bool(res.get("took", false)) else "beaten", true)
	return true


# --- raids by the numbers ----------------------------------------------------------------------------

## The band raids `place` where nobody sees: Trouble.clash with its own people (each at their worth;
## its fallen die), then, through, each takes a day's food from the fullest store and, unwatched,
## weapons, armour and coin (`take_arms`), and the band shares out its weapons. `refused`: the raid
## after a refused demand (the place was warned). {held, took, taken}.
static func raid_now(world, defs, g, place: String, refused := false) -> Dictionary:
	var Trouble = Lazy.l(TROUBLE)
	var people := Groups.members(world, g).filter(func(e): return not e.in_break)
	if people.is_empty():
		return {"held": true, "took": false}
	var warned: bool = refused or Trouble.keeps_watch(world, place)
	var res := {"held": false}
	if people.size() >= Groups.BOLD_AT:   # (a bold band meets the household; fewer slip in, and a watch turns them back, as Groups' day raid has it)
		var rows := people.map(func(e): return {"worth": maxf(0.5, Threat.fighter(world, defs, e)), "e": e})
		res = Trouble.clash(world, defs, place, rows, {"warned": warned, "by": String(g.name)})
		for r in rows:
			if r.has("dead"):
				Needs.die(world, defs, r.e, "wounds", String(r.get("by", "")))
	elif warned and world.rng.randf() < float(defs.config.trouble.watch.catch):
		world.record("raid_foiled", [people[0].id], {"place": place})
		res = {"held": true}
	people = people.filter(func(e): return e.alive)
	var out := {"held": bool(res.held), "took": false, "taken": {}}
	if bool(res.held) or people.is_empty():
		on_beaten(world, defs, g, place, refused)
		return out
	var store = Places.fullest_store(world, defs, Places.area(world, place))
	var bare: bool = not warned and Clock.daylight(world.time, defs.config.calendar) <= 0.0
	var taken := {}
	if store != null:
		for e in people:
			var got := Raids._take(world, defs, store, e)
			if bare:
				got.merge(take_arms(world, defs, store, e), true)
			for k in got:
				taken[k] = int(taken.get(k, 0)) + int(got[k])
	note(world, defs, g, place, "raid")
	note(world, defs, g, place, "won")
	if not taken.is_empty():
		var lead = Groups.leader(world, g)
		Groups._robbed(world, defs, g, lead if lead != null else people[0], people, place, taken)
		share_gear(world, defs, people)
	out.took = not taken.is_empty()
	out.taken = taken
	if refused:
		_burn_hook(world, defs, g, place)
	return out


## A far (or skipped) band gone hungry (Groups._band_day): it raids the fullest store as ever
## (Raids.target_for), by the numbers where nobody sees; under the player's eyes, out of tier 3 and on
## the road as a band of people (Raids.start, bold), so the raid is there to be met.
static func hunger_raid(world, defs, g, lead, people: Array) -> void:
	var after: int = defs.config.raids.after_hungry_days
	var hungry := 0
	for e in people:
		if int(e.t2.get("hungry_days", 0)) >= after:
			hungry += 1
	var grudge := String(g.ai.get("grudge_place", ""))
	if hungry * 2 < people.size() and grudge == "":
		return
	g.ai.erase("grudge_place")
	var t := Raids.target_for(world, defs, lead)
	if t.is_empty():
		return
	if Lazy.l(STORY).seen(world, String(t.place)) and not world.skipping:
		for e in people:
			if e.tier == 3:
				Lazy.l(TIER3).lift_one(world, defs, e)
		var bold: bool = people.size() >= Groups.BOLD_AT
		for e in people:
			if e.alive and not e.in_break and not e.ai.has("raid"):
				Raids.start(world, defs, e, t, bold)
		return
	raid_now(world, defs, g, String(t.place), false)


# --- a storyteller's demand (story.gd) ----------------------------------------------------------------

## The demand answered (story.gd `answered`): its record. A refusal is remembered when it raids.
static func answered(world, defs, on: Dictionary, outcome: String, by_pc: bool) -> void:
	var g = world.entities.get(int(on.get("g", -1)))
	if g == null:
		return
	if outcome == "paid":
		note(world, defs, g, String(on.place), "paid", by_pc)
		share_gear(world, defs, Groups.members(world, g))
	elif outcome in ["refused", "lapsed"]:
		note(world, defs, g, String(on.place), "refused", by_pc)


## A demand's raid is over (story.gd `_band_hour`): through or turned back. After a refusal, they burn.
static func raided(world, defs, on: Dictionary, took: bool) -> void:
	var g = world.entities.get(int(on.get("g", -1)))
	if g == null:
		return
	var place := String(on.place)
	var st := state(g)
	var last: Array = st.get("lr", NO_LIST)
	if took and (last.is_empty() or String(last[0]) != place or world.time - int(last[1]) >= 12 * Clock.HOUR):
		note(world, defs, g, place, "raid")
		note(world, defs, g, place, "won")
	elif not took:
		note(world, defs, g, place, "lost")
	if took:
		share_gear(world, defs, Groups.members(world, g).filter(func(e): return e.alive))
	if on.has("refused_by") or not took:
		_burn_hook(world, defs, g, place)


## The band's business at a place is over (story.gd `_end_band`): a band goes on living on the map
## (its camp moved off from the place) rather than leaving the world: a roving band always, and a
## storyteller's greedy strangers when there is room (`room` counts them already) and two or more are
## left. False: they leave the world as before.
static func end_of_demand(world, defs, place: String, on: Dictionary, g) -> bool:
	if off or not defs.config.has("bands") or g == null or not g.alive:
		return false
	var alive := Groups.members(world, g)
	if alive.size() < 2:
		return false
	if not on.has("rb"):
		if String(on.get("k", "")) != "greedy" or on.has("enforce") or on.has("foe"):
			return false
		var st := state(g)
		st["from"] = "came:" + place
	g.ai.erase("story")
	g.ai.erase("story_place")
	for e in alive:
		e.ai.erase("raid")
		e.hostile = false
	Groups.move_camp(world, defs, g, true)
	if not on.has("rb"):
		world.record("band_stays", [g.id], {"name": g.name, "place": place}, Lazy.l(TROUBLE)._mine(world, place))
	return true


# --- 0.87: the revenge band -------------------------------------------------------------------------------
#
# The orphaned-mechanics audit: a razed village's survivors band together (Burning._razed, REVENGE)
# with the razer recorded (`g.ai.revenge_on`) and never used: they acted like any band. Now (config
# bands.revenge): each holds a grudge against the razer (`sworn`); every `raid_days` their raid is
# turned on the razer's village, hungry or not (`grudge_place`, read by every raid path), and they ask
# it no tribute; near the player, one who sees the razer within `sight` sets on them, and the razer
# away from home within `stalk_reach` of the camp is followed (AI option `revenge`; an hour at a time
# `stalk_tiles` closer when away: `revenge_hour`). A raid of theirs that gets through on that village
# puts it to the torch (`_revenge_won`: Burning.raze), as does any band's whose leader holds a grudge
# `raze_grudge` or hotter against someone living there (NPC parity: the player razes; a head with a
# grudge can too); razed by such a band, its ground is salted (`razed_by`, from Burning._razed), and
# a revenge band has had its revenge.
# Ties and cost: grudges (bonds), raids and their targets, burning and salt, the AI's options and
# combat. Nothing a tick: the hunters' map is rebuilt once a game hour (one pass over the groups);
# the AI option is a dict read for anyone while no band hunts; a day's turn a band.

const REVENGE_SIGHT_SCORE := 1.3   # (below a raid's 1.5; above a deadly need's usual)
const REVENGE_STALK_SCORE := 0.42  # (below the day of prayer's 0.46 and the night's sleep)

static var _hunt_memo := []        # [world id, hour, {"group:<id>": [target id, group id]}]


static func _rv(defs) -> Dictionary:
	return cfg(defs).get("revenge", NONE) if defs.config.has("bands") else NONE


## The razer a band hunts (living), or null.
static func revenge_target(world, g):
	var id := int(g.ai.get("revenge_on", -1)) if g != null else -1
	if id < 0:
		return null
	var t = world.entities.get(id)
	return t if t != null and t.alive and t.kind == "person" else null


## The razer's village ("" for none, or a band's camp).
static func revenge_home(world, g) -> String:
	var t = revenge_target(world, g)
	if t == null:
		return ""
	var h: String = Places.home_id(world, t)
	return h if h != "" and not Places.is_group_home(h) and world.place_ids.has(h) else ""


## Burning._razed: the band of those who fled holds the razer as its foe, each of them a grudge.
static func sworn(world, defs, g, razer) -> void:
	g.ai["revenge_on"] = int(razer.id)
	var h := float(_rv(defs).get("grudge", 0.0))
	if h > 0.0:
		var Grudges = Lazy.l("res://sim/systems/grudges.gd")
		for e in Groups.members(world, g):
			Grudges.hold(world, defs, e, razer, "razed", h)
	_hunt_memo = []


## Bands.day: every `raid_days` (a hash of the band and the day: no draw) the band's next raid goes to
## the razer's village. The razer dead, the band lives on as any band.
static func _revenge_day(world, defs, g, people: Array) -> void:
	var c := _rv(defs)
	if c.is_empty() or not g.ai.has("revenge_on") or people.is_empty():
		return
	var t = revenge_target(world, g)
	if t == null:
		g.ai.erase("revenge_on")
		_hunt_memo = []
		return
	var tp := revenge_home(world, g)
	if tp == "" or String(g.ai.get("grudge_place", "")) != "" or (Clock.day(world.time) + int(g.id)) % maxi(1, int(c.raid_days)) != 0:
		return
	g.ai["grudge_place"] = tp
	var lead = Groups.leader(world, g)
	world.record("went_after", [lead.id if lead != null else people[0].id, t.id], {"place": tp, "band": g.id, "revenge": 1}, Lazy.l(TROUBLE)._mine(world, tp))


## The bands hunting someone: {"group:<id>": [target id, group id]}, once a game hour.
static func hunting(world) -> Dictionary:
	var hour: int = world.time / Clock.HOUR
	if _hunt_memo.size() == 3 and int(_hunt_memo[0]) == world.get_instance_id() and int(_hunt_memo[1]) == hour:
		return _hunt_memo[2]
	var out := {}
	for g in Groups.groups(world):
		if g.ai.has("revenge_on"):
			out["group:%d" % int(g.id)] = [int(g.ai.revenge_on), int(g.id)]
	_hunt_memo = [world.get_instance_id(), hour, out]
	return out


## Whether the razer, away from home, is near enough the band's camp to be followed.
static func _stalked(world, defs, g, t) -> bool:
	if g == null or g.pos == null or t.pos == null:
		return false
	var home: Rect2i = Places.home_area(world, t)
	if home.size != Vector2i.ZERO and home.grow(2).has_point(t.pos):
		return false
	return (Vector2(t.pos) - Vector2(g.pos)).length() <= float(_rv(defs).stalk_reach)


## The AI's option for one of a hunting band (tier 1): {name: revenge, score, target} or {}.
static func revenge_option(world, defs, e) -> Dictionary:
	var hunt := hunting(world)
	if hunt.is_empty() or e.pos == null or e.ai.has("raid") or not e.combat.is_empty() or e.hostile:
		return NONE
	var row = hunt.get(Places.home_id(world, e))
	if row == null:
		return NONE
	var t = world.entities.get(int(row[0]))
	if t == null or not t.alive or t.pos == null or t.tier != 1 or t == e:
		return NONE
	var c := _rv(defs)
	if maxi(absi(t.pos.x - e.pos.x), absi(t.pos.y - e.pos.y)) <= int(c.sight):
		return {"name": "revenge", "score": REVENGE_SIGHT_SCORE, "target": int(t.id)}
	if _stalked(world, defs, band_by_id(world, int(row[1])), t):
		return {"name": "revenge", "score": REVENGE_STALK_SCORE, "target": int(t.id)}
	return NONE


## Acting on it: in sight, set on them; else walk after them.
static func act_revenge(world, defs, e, goal: Dictionary) -> void:
	var t = world.entities.get(int(goal.get("target", -1)))
	if t == null or not t.alive or t.pos == null or e.pos == null:
		return
	if maxi(absi(t.pos.x - e.pos.x), absi(t.pos.y - e.pos.y)) <= int(_rv(defs).sight):
		if e.combat.is_empty():
			Lazy.l("res://sim/systems/combat.gd").engage(world, defs, e, t)
		return
	var to: Vector2i = Places.free_beside(world, Rect2i(t.pos, Vector2i.ONE).grow(1), e.pos)
	if to.x >= 0:
		Lazy.l("res://sim/core/commands.gd").apply(world, defs, {"type": "walk_to", "x": to.x, "y": to.y, "who": e.id, "ai": true})


## Once a game hour, live (Groups.hour): those of a hunting band away from the player (tier 2) close
## on the razer when they are followed; within the bubble's reach they come into it (Tiers).
static func revenge_hour(world, defs) -> void:
	var hunt := hunting(world)
	if hunt.is_empty() or world.skipping:
		return
	var Tiers = Lazy.l("res://sim/systems/tiers.gd")
	for key in hunt:
		var g = band_by_id(world, int(hunt[key][1]))
		var t = world.entities.get(int(hunt[key][0]))
		if g == null or t == null or not t.alive or t.tier != 1 or not _stalked(world, defs, g, t):
			continue
		for e in Groups.members(world, g):
			if e.tier == 2 and e.pos != null and not _held(e):
				e.pos = Tiers.toward(world, defs, e.pos, t.pos, int(_rv(defs).stalk_tiles))


## Whether a raid that got through on `place` puts it to the torch: a revenge band at the razer's
## village (always, `raze`), or a leader (a band's, or a village head whose war party it was) holding
## a grudge `raze_grudge` or hotter against someone living there (`raze_chance`, drawn only then).
static func razes(world, defs, g, place: String) -> bool:
	return _razes(world, defs, Groups.leader(world, g) if g != null else null, g, place, false)


static func _razes(world, defs, lead, g, place: String, draw: bool) -> bool:
	var c := _rv(defs)
	if c.is_empty() or place == "" or lead == null or not lead.alive or Places.home_id(world, lead) == place \
			or Lazy.l("res://sim/systems/salt.gd").struck(world, place):
		return false
	if g != null and bool(c.raze) and revenge_home(world, g) == place:
		return true
	var Grudges = Lazy.l("res://sim/systems/grudges.gd")
	for b in Grudges.held_by(world, lead):
		if Grudges.heat(b) < float(c.raze_grudge):
			break
		var o = world.entities.get(int(b.b))
		if o != null and o.alive and Places.home_id(world, o) == place:
			return not draw or world.rng.randf() < float(c.get("raze_chance", 1.0))
	return false


## `note`'s "won": a grudge's raid got through: every building of the place set alight (abstract:
## raiders carry fire), the band's leader the razer (Burning.raze).
static func _revenge_won(world, defs, g, place: String) -> void:
	grudge_raze(world, defs, Groups.leader(world, g), g, place)


## A village's war party got through (Raids._robbed live, Forays.go skipping): its head razes the
## village as a band's leader would, if they hold such a grudge there (NPC parity: the player razes).
static func war_won(world, defs, from: String, place: String) -> void:
	if _rv(defs).is_empty() or from == "" or not world.place_ids.has(from):
		return
	grudge_raze(world, defs, Places.head_of(world, defs, from), null, place)


static func grudge_raze(world, defs, lead, g, place: String) -> void:
	if not _razes(world, defs, lead, g, place, true):
		return
	if Lazy.l(BURNING).raze(world, defs, lead, place, true) == "":
		lead.ai["razing"] = place
		if g != null and revenge_home(world, g) == place:
			g.ai["avenge"] = place


## Burning._razed, before its people are scattered: whether the razer `by` (not the player) salts the
## ground: one who put it to the torch for a grudge (`razing`). Then (`razed_by`) salted, and a
## revenge band at the razer's village has had its revenge.
static func salts(world, defs, by, place: String) -> bool:
	if by == null or by.id == world.pc or _rv(defs).is_empty():
		return false
	return String(by.ai.get("razing", "")) == place


static func razed_by(world, defs, by, place: String) -> void:
	by.ai.erase("razing")
	Lazy.l("res://sim/systems/salt.gd").salt_place(world, defs, by, place, true)
	var g = Groups.group_of(world, by)
	if g == null:
		return
	var t = revenge_target(world, g)
	if String(g.ai.get("avenge", "")) == place:
		g.ai.erase("avenge")
		g.ai.erase("revenge_on")   # (revenge had: they live on as any band)
	if t != null and not g.ai.has("revenge_on"):
		var Grudges = Lazy.l("res://sim/systems/grudges.gd")
		for e in Groups.members(world, g):
			var b: Dictionary = Grudges.between(world, e.id, t.id)
			if not b.is_empty():
				Grudges.end(world, b, "avenged")
		_hunt_memo = []


# --- far: a day at a time (tier 3) ----------------------------------------------------------------------

## Why a band's member must live an hour at a time ("" when nothing holds them).
static func _held(e) -> bool:
	if e.in_break or e.hostile or not e.combat.is_empty():
		return true
	for k in HELD_BY:
		if e.ai.has(k):
			return true
	return false


## Every Tier3.UPDATE_EVERY minutes (Tier3.update, where the player stands then): a band whose camp is
## beyond the far radius (out past the hysteresis to go), none of it in the bubble or held, not under
## way at a place, goes into tier 3; one that isn't comes out (the time since its last day lived as
## needs, Tier3.lift_one). Its people in tier 3 are marked in `seen` (Tier3 lifts anyone else).
static func tiers(world, defs, pc, seen: Dictionary) -> void:
	if off or not far_daily or not defs.config.has("bands") or pc == null or pc.pos == null:
		return
	var Tier3 = Lazy.l(TIER3)
	var r: float = Tier3.radius(defs)
	var h: float = Tier3.hysteresis(defs)
	for g in bands(world, defs):
		var people := Groups.members(world, g)
		if people.is_empty():
			continue
		var far := false
		if g.pos != null and not engaged(g):
			var d: float = (Vector2(g.pos) - Vector2(pc.pos)).length()
			var was: bool = people.any(func(e): return e.tier == 3)
			far = d > r and (was or d > r + h)
			if far:
				for e in people:
					if e.tier == 1 or _held(e) or e.pos == null:
						far = false
						break
		for e in people:
			if far and e.tier == 2:
				Tier3.lower(world, defs, e)
			elif not far and e.tier == 3:
				Tier3.lift_one(world, defs, e)
			if e.tier == 3:
				seen[e.id] = true


## (Invariants) a band's member in tier 3: "" when it may be, else why not. `at`: where the player
## stood at the last tier update.
static func far_ok(world, defs, e, at: Vector2i) -> String:
	var g = Groups.group_of(world, e)
	if g == null or g.pos == null:
		return "with no band's camp for a home"
	var d: float = (Vector2(g.pos) - Vector2(at)).length()
	if d <= Lazy.l(TIER3).radius(defs):
		return "though its band's camp is only %.0f tiles off" % d
	return ""


# --- words (the petition, the Realm's rows and the band's sheet: view/main.gd) ---------------------

static func _times(n: int) -> String:
	return "once" if n == 1 else ("twice" if n == 2 else "%d times" % n)


## The band's dealings with a place, in a line: "" if none.
static func history_words(g, place: String, you := false) -> String:
	var h := history(g, place)
	var parts := []
	if int(h[H_WON]) > 0:
		parts.append(("raided you " if you else "raided it ") + _times(int(h[H_WON])))
	if int(h[H_PAID]) > 0:
		parts.append("been paid " + _times(int(h[H_PAID])))
	if int(h[H_REFUSED]) > 0:
		parts.append("been refused " + _times(int(h[H_REFUSED])))
	if int(h[H_LOST]) > 0:
		parts.append("been driven off " + _times(int(h[H_LOST])))
	if parts.is_empty():
		return ""
	if parts.size() == 1:
		return parts[0]
	return Words.and_list(parts)


## How known the leader's name is, in a word.
static func renown_word(n: int) -> String:
	if n >= 20:
		return "feared far and wide"
	if n >= 10:
		return "well known"
	if n >= 4:
		return "known"
	return "little known"


## Where the band came from, in words.
static func origin_words(world, g) -> String:
	var from := String(g.ai.get("rb", NONE).get("from", ""))
	if from.begins_with("split:"):
		return "broke away from %s" % from.substr(6)
	if from.begins_with("came:"):
		return "came demanding at %s and stayed" % Places.label(world, from.substr(5))
	if g.ai.has("far"):
		return "came from beyond the map, hungry"
	return "left their villages to live in the wild"


## The petition's words for a band of the map's.
static func demand_words(world, defs, p: Dictionary) -> String:
	var g = band_by_id(world, int(p.get("rb", -1)))
	var nm := String(p.get("nm", "Someone"))
	if g == null:
		return "%s's band wants goods worth %d to leave you be. Refuse, and they'll take what they want." % [nm, int(p.want)]
	var people := Groups.members(world, g)
	var out := "%s, who leads %s (%d of them, %d armed), wants goods worth %d to leave you be. Refuse, and they'll take what they want." % [
			nm, g.name, people.size(), armed(defs, people), int(p.want)]
	var place := String(p.get("place", ""))
	var hw := history_words(g, place, true)
	out += (" They have %s before." % hw) if hw != "" else " They've not come here before."
	var r := renown(world, g)
	if r >= 4:
		out += " %s's name is %s." % [nm, renown_word(r)]
	return out
