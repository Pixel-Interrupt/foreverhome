extends RefCounted
## 0.45: hospitality (playtest: "Hut and lean to settings to allow traders etc who stop in the
## homestead to sleep there. Per-hut setting. Make sure the traders then actually use it.
## Maybe we do the same thing with food and water - settings on the store and well to let
## passers by use them. Per-building settings so I can keep the good food in different
## stores. Then earns bond points with traders and their villages.")
##
## Three settings, each a whole-number key on the structure itself (carried by the codec, no
## format change; absent = off, so nothing changes for a world until the player opens a door):
##   `guests`      on a dwelling (capacity > 0): guests may sleep here.
##   `share_food`  on a store: passers-by may eat and drink from it.
##   `share_water` on a well (a structure that gives hydration): passers-by may draw water.
##
## A guest is someone at a place who doesn't live there and comes in peace: a trader on
## their round, a wanderer, a passer-by, a visitor from another village (never a raider, a
## band's camper, the risen, or anyone hostile). Without a bed of their own, a guest sleeps in
## a dwelling left open (a bed nobody of the household sleeps in, and no other guest has
## taken); a hungry or thirsty guest eats from a shared store before their own pack, and draws
## at a shared well before walking to the stream. Both tiers: in the bubble through the AI
## (AI._act sleep, AI._satisfy), away an hour at a time (Far.hour_away for traders).
##
## Each kindness is a bond: the guest thinks the better of the household (the player most:
## the doors are theirs to open) and, from a map village, so does their household at home;
## a trader carries it home as their place's standing (Far._depart: regard -> standing ->
## better prices and more frequent traders). Capped a day a guest. Event `hosted`.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const GUESTS := "guests"
const SHARE_FOOD := "share_food"
const SHARE_WATER := "share_water"
const KEYS := [GUESTS, SHARE_FOOD, SHARE_WATER]

const REACH := 24             # tiles: how far a guest will go for an open bed, store or well
const BED_REGARD := 4.0       # a night under the household's roof
const FOOD_REGARD := 2.0      # a meal from its store
const WATER_REGARD := 1.0     # a drink at its well
const DAY_CAP := 6.0          # what one guest's regard can rise by in a day from hospitality
const HOUSEHOLD_SHARE := 0.5  # the other members of the household: this much of the player's
const HOME_SHARE := 0.25      # the guest's own household at home (word of the welcome)


# --- the settings ---------------------------------------------------------------------------

## The settings a structure can carry: [key, ...] (a dwelling with a store has two).
static func keys_for(defs, s: Dictionary) -> Array:
	var d: Dictionary = defs.get_def("structures", s.type)
	var out := []
	if int(d.get("capacity", 0)) > 0:
		out.append(GUESTS)
	if s.has("storage") and Places.is_store(defs, s) and (Places.general(defs, s) or not Places.only_tags(defs, s).is_empty()):   # (0.58: not a craft's store: no food is kept there)
		out.append(SHARE_FOOD)
	if float(d.get("properties", {}).get("hydration", 0.0)) > 0.0:
		out.append(SHARE_WATER)
	return out


static func is_on(s: Dictionary, key: String) -> bool:
	return int(s.get(key, 0)) > 0


## The words for a setting: [label, what it does].
static func words(key: String, on: bool) -> Array:
	match key:
		GUESTS:
			return ["Guests may sleep here", ("Traders and travellers stopping here sleep in a spare bed. Each night under your roof warms them to you, and a trader takes it home." if on
					else "Off: travellers sleep out in the open. Allow it and a trader or wanderer stopping here takes a spare bed, and thinks the better of you for it.")]
		SHARE_FOOD:
			return ["Passers-by may eat and drink from it", ("A hungry or thirsty traveller here eats from this store before their own pack, and is grateful. Keep the good food in another store." if on
					else "Off: what's in it is the household's. Share it and travellers here eat from it, and think the better of you.")]
		SHARE_WATER:
			return ["Passers-by may draw water", ("Thirsty travellers drink here rather than walk to the stream, and are grateful for it." if on
					else "Off: travellers find their own water.")]
	return [key, ""]


## Why the player can't change a setting here ("" if they can): their own home's buildings only,
## and (0.88) only as its head.
static func refusal(world, defs, pc, s, key: String) -> String:
	if s == null:
		return "That's gone."
	if not key in keys_for(defs, s):
		return "That isn't something the %s has." % String(defs.get_def("structures", s.type).label).to_lower()
	if not at_home(world, pc, s):
		return "Only your own home's buildings are yours to open to guests."
	return head_refusal(world, defs, pc)


## 0.45: a building of `e`'s own home (in its area or on its outskirts).
static func at_home(world, e, s) -> bool:
	var home := Places.home_area(world, e)
	return s != null and home.size != Vector2i.ZERO and Places.on_outskirts(world, home, Vector2i(int(s.pos[0]), int(s.pos[1])))


## 0.88 (playtest: "I can set houses to be sleepable and eatable by guests, that should be reserved
## for the village leader. Make sure the NPCs actually set and reset it based on the village drive
## and their personality"): who may open a village's beds, stores and wells to travellers is whoever
## decides for it (Trouble.decider: its head, or the one standing in while the head is away with a
## band). "" for `e` when that is them, or when the home is no village (a band's camp, a lone bed),
## else the refusal naming who does.
static func head_refusal(world, defs, e) -> String:
	var hid := Places.home_id(world, e)
	if hid == "" or Places.is_group_home(hid) or not world.place_ids.has(hid):
		return ""
	var d = Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, hid)
	if d == e:
		return Lazy.l("res://sim/systems/trouble.gd").setting_refusal(world, defs, hid, e, "Who may stay")   # 1.0: a stand-in decides, but sets nothing
	if d == null:
		return ""
	return "That's for %s to say, as %s of %s." % [d.name, "standing in for its head" if _stands_in(world, hid, d) else "head", Places.mid(world, hid)]


static func _stands_in(world, hid: String, d) -> bool:
	return Lazy.l("res://sim/systems/trip.gd").stands_in(world, hid, d)


## The `set_open {structure, key, on}` command. "" or why not.
static func set_open(world, defs, pc, sid: int, key: String, on: bool) -> String:
	var s = null
	for st in world.structures:
		if int(st.id) == sid:
			s = st
	var why := refusal(world, defs, pc, s, key)
	if why != "":
		return why
	if on:
		s[key] = 1
	else:
		s.erase(key)
	_in_save_order(s)
	world.record("opened" if on else "closed", [pc.id], {"structure": sid, "type": String(s.type), "key": key})
	return ""


## The settings last on the structure, in the codec's order, so a world and its reload write the same form.
static func _in_save_order(s: Dictionary) -> void:
	for k in KEYS:
		if s.has(k):
			var v = s[k]
			s.erase(k)
			s[k] = v


# --- who is a guest, and where ----------------------------------------------------------------

## The map place a structure belongs to: the place it stands in, or whose outskirts hold it ("").
static func place_of(world, s: Dictionary) -> String:
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	var p := String(world.map.place_at(at).get("id", ""))
	if p != "":
		return p
	for pl in world.map.places:
		if Places.on_outskirts(world, pl.area, at):
			return String(pl.id)
	return ""


## Whether `e` would be a guest of `place_id`: a living person in peace who doesn't live there.
static func guest_of(world, e, place_id: String) -> bool:
	if e == null or e.kind != "person" or not e.alive or place_id == "" or e.pos == null:
		return false
	if bool(e.hostile) or e.ai.has("raid") or e.ai.has("undead") or not e.combat.is_empty():
		return false
	var home := Places.home_id(world, e)
	if home == place_id or Places.is_group_home(home):
		return false   # the household, or a band's camper
	return true


## Every structure within REACH of `e` with `key` on, not of `e`'s home, nearest first: [[s, place]].
static func open_near(world, defs, e, key: String) -> Array:
	var out := []
	if e.pos == null:
		return out
	var home := Places.home_id(world, e)
	var lies: String = Lazy.l("res://sim/systems/cure.gd").at(e) if e.ai.has("cure") else ""   # 1.7: the village whose sick they lie among beds and feeds them
	for s in world.structures:
		if not is_on(s, key) and (lies == "" or not key in keys_for(defs, s) or place_of(world, s) != lies):
			continue
		var d := Vector2(int(s.pos[0]), int(s.pos[1])) - Vector2(e.pos)
		if d.length() > REACH:
			continue
		var place := place_of(world, s)
		if place == "" or place == home or not guest_of(world, e, place):
			continue
		out.append([s, place, d.length()])
	out.sort_custom(func(a, b): return float(a[2]) < float(b[2]) or (float(a[2]) == float(b[2]) and int(a[0].id) < int(b[0].id)))
	return out


## A bed for `e` as a guest tonight: a tile of an open dwelling near them that nobody sleeps
## in (a resident's bed, or another guest's for tonight), the dwelling under its capacity, or
## (-1, -1). `e`'s own claim (ai.guest_bed) is kept while it holds.
static func guest_bed(world, defs, e) -> Vector2i:
	if e.pos == null or (e.bed != null and not Lazy.l("res://sim/systems/ai.gd").away(world, e, Places.home_area(world, e))):
		return Vector2i(-1, -1)   # (1.3, neighbour_traders: a villager a day's walk from their own bed is a traveller too)
	var open := open_near(world, defs, e, GUESTS)
	if open.is_empty():
		e.ai.erase("guest_bed")
		return Vector2i(-1, -1)
	var taken := {}
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o.kind != "person" or not o.alive or o == e:
			continue
		if o.bed != null:
			taken[o.bed] = true
		var gb = o.ai.get("guest_bed")
		if gb is Array and gb.size() >= 2:
			taken[Vector2i(int(gb[0]), int(gb[1]))] = true
		var cb = o.ai.get("camp_bed")   # 0.83.2: a band's bed for tonight (systems/orders.gd)
		if cb is Array and cb.size() >= 3 and world.time < int(cb[2]):
			taken[Vector2i(int(cb[0]), int(cb[1]))] = true
	var mine = e.ai.get("guest_bed")
	for entry in open:
		var s: Dictionary = entry[0]
		var d: Dictionary = defs.get_def("structures", s.type)
		var fp: Array = d.footprint
		var tiles := []
		var used := 0
		for dy in int(fp[1]):
			for dx in int(fp[0]):
				var p := Vector2i(int(s.pos[0]) + dx, int(s.pos[1]) + dy)
				if taken.has(p):
					used += 1
				elif world.map.walkable(p):
					tiles.append(p)
		if used >= int(d.capacity) or tiles.is_empty():
			continue
		if mine is Array and mine.size() >= 2 and Vector2i(int(mine[0]), int(mine[1])) in tiles:
			return Vector2i(int(mine[0]), int(mine[1]))
		var p: Vector2i = tiles[0]
		e.ai["guest_bed"] = [p.x, p.y]
		return p
	e.ai.erase("guest_bed")
	return Vector2i(-1, -1)


## Whether `e` may eat or drink from `store` as a guest (it's shared, and they're a guest of its place).
static func shared_with(world, defs, store, e) -> bool:
	return store != null and is_on(store, SHARE_FOOD) and guest_of(world, e, place_of(world, store))


## The nearest shared store near `e` holding something for `prop` (nutrition, hydration), or null.
static func store_for(world, defs, e, prop: String):
	for entry in open_near(world, defs, e, SHARE_FOOD):
		var s: Dictionary = entry[0]
		for st in s.storage:
			if float(defs.get_def("items", st.item).get("properties", {}).get(prop, 0.0)) > 0.0 and int(st.qty) > 0:
				return s
	return null


## The nearest shared well near `e`, or null.
static func well_for(world, defs, e):
	var open := open_near(world, defs, e, SHARE_WATER)
	return open[0][0] if not open.is_empty() else null


# --- what it earns ----------------------------------------------------------------------------

## `guest` was given `what` ("bed", "food", "water") by the household of `place_id`: their
## regard rises (capped a day), and the event is recorded. Returns the regard given the player.
static func credit(world, defs, guest, place_id: String, what: String) -> float:
	if guest == null or place_id == "":
		return 0.0
	var day := Clock.day(world.time)
	var h: Dictionary = guest.ai.get("hosted", {})
	if int(h.get("day", -1)) != day:
		h = {"day": day, "n": 0}
	if what == "bed" and int(h.get("bed", -1)) == day:
		return 0.0   # one night is one night, however often they turn over
	var amount: float = {"bed": BED_REGARD, "food": FOOD_REGARD, "water": WATER_REGARD}.get(what, 0.0)
	amount = minf(amount, DAY_CAP - float(h.get("n", 0)))
	if what == "bed":
		h["bed"] = day
	if amount <= 0.0:
		guest.ai["hosted"] = h
		return 0.0
	h["n"] = int(h.get("n", 0)) + int(round(amount))
	guest.ai["hosted"] = h
	var members: Array = Lazy.l("res://sim/systems/raids.gd").members(world, place_id)
	var pc_id: int = world.pc
	var to_pc := 0.0
	for m in members:
		if not m.alive or m.id == guest.id:
			continue
		var share := amount if m.id == pc_id else amount * HOUSEHOLD_SHARE
		Social.shift(world, guest.id, m.id, share)
		if m.id == pc_id:
			to_pc = share
	# From a map village: word of the welcome reaches their household at home.
	var home := Places.home_id(world, guest)
	if home != "" and not Places.is_group_home(home) and home != place_id:
		for m in Lazy.l("res://sim/systems/raids.gd").members(world, home):
			if m.alive and m.id != guest.id:
				for host in members:
					if host.alive and host.id != m.id:
						Social.shift(world, m.id, host.id, amount * HOME_SHARE * (1.0 if host.id == pc_id else HOUSEHOLD_SHARE))
	var mine: bool = members.any(func(m): return m.id == pc_id)
	world.record("hosted", [guest.id] + ([pc_id] if mine else []), {"what": what, "place": place_id, "name": guest.name,
			"trader": 1 if guest.ai.has("trader") else 0}, mine and what == "bed")
	return to_pc


## Called when `e` falls asleep at `pos`: a night in an open dwelling of another place is
## hospitality (both tiers).
static func slept(world, defs, e, pos: Vector2i) -> void:
	if e.bed != null:
		return
	var s = world.structure_at(pos)
	if s == null or not is_on(s, GUESTS):
		return
	var place := place_of(world, s)
	if guest_of(world, e, place):
		credit(world, defs, e, place, "bed")


## 0.45: who is a guest in or at a structure now, in words ("Floris, a trader, is sleeping
## here."), or "": for its sheet.
static func guests_here(world, defs, s: Dictionary) -> String:
	var fp: Array = defs.get_def("structures", s.type).footprint
	var r := Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))
	var names := []
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o.kind != "person" or not o.alive or o.pos == null or o.bed != null:
			continue
		var gb = o.ai.get("guest_bed")
		var bound: bool = gb is Array and gb.size() >= 2 and r.has_point(Vector2i(int(gb[0]), int(gb[1])))
		if bound or (r.has_point(o.pos) and o.action != null and o.action.type == "sleep"):
			names.append(o.name)
	if names.is_empty():
		return ""
	return "%s %s staying the night here." % [", ".join(names), "is" if names.size() == 1 else "are"]


# --- 0.88: the head decides ----------------------------------------------------------------------
# A village's NPC head opens and shuts its doors, store and well to travellers once a day (from
# Covenant.day, which already asks each village's head once a day: every tier and the day step).
# How open they are (`openness`) is three things already in the world:
#  - the village's ways: Bent.effect(..., "host") (data: themes.json `effects.host`: hearth's carers
#    and the traders most open, the faithful a little; fighters and haters of magic closed);
#  - the head's own nature (TRAIT_OPEN: caring and curious open, timid and steady closed);
#  - trouble: a band camped against it or a raid under way (`ai.trouble`, Trouble.ask_help) shuts
#    every door however open the place is; a raid or a theft lately (`raided_at`,
#    Training.note_raided; `robbed_at`, `wronged`) weighs against it for WRONGED_DAYS.
# Beds and the well open from OPEN_AT and shut below SHUT_AT (between, they stay as they are: no
# flapping day to day); the store opens only from FOOD_AT, with FOOD_DAYS of food a head to spare,
# and shuts below FOOD_SHUT or under FOOD_LOW days. Settings an earlier, non-head hand made stay until
# the head next decides. The player as head decides for themselves.
# Ties and cost: Bent's memoised effect, Traits.of, two stamps on the place entity, Places.in_area's
# kept list of the village's structures, Places.food_days (only when the store would open); once a
# game day per village with an NPC head, nothing per tick. Draws nothing from world.rng.

const TRAIT_OPEN := {"caring": 0.35, "curious": 0.25, "ambitious": 0.1, "timid": -0.35, "steady": -0.2, "bold": -0.05}
const TROUBLE_SHUT := 1.0      # a band camped against it, a raid under way: below nothing, however open
const WRONGED_SHUT := 0.6      # raided or stolen from within WRONGED_DAYS
const WRONGED_DAYS := 8
const OPEN_AT := 0.3           # beds and water opened from this
const SHUT_AT := 0.05          # ...and shut below this
const FOOD_AT := 0.6           # the store shared from this...
const FOOD_SHUT := 0.35        # ...and shut below this
const FOOD_DAYS := 10.0        # ...with this many days' food a head (Places.food_days) to spare
const FOOD_LOW := 5.0          # ...and shut again under this
const ROBBED := "robbed_at"    # a place entity's ai: when it was last stolen from (Theft)


## A village's people were stolen from (Theft: a store, a boat): its head shuts up for a while.
static func wronged(world, place: String) -> void:
	var pe = Lazy.l("res://sim/systems/trouble.gd").place_entity(world, place) if place != "" else null
	if pe != null:
		pe.ai[ROBBED] = world.time


## How open a village's `head` would keep it to travellers now (about -2..2; 0 is neither).
static func openness(world, defs, pid: String, head) -> float:
	var v: float = Lazy.l("res://sim/systems/bent.gd").effect(world, defs, pid, "host")
	if head != null:
		for t in Lazy.l("res://sim/systems/traits.gd").of(defs, head):
			v += float(TRAIT_OPEN.get(String(t), 0.0))
	var pe = Lazy.l("res://sim/systems/trouble.gd").place_entity(world, pid)
	if pe != null:
		var tr = pe.ai.get("trouble")
		if tr is Dictionary and world.time < int(tr.get("until", 0)):
			v = minf(v, 0.0) - TROUBLE_SHUT   # a band at the door bars it, however open the place is
		var last := maxi(int(pe.ai.get("raided_at", -WRONGED_DAYS * Clock.DAY)), int(pe.ai.get(ROBBED, -WRONGED_DAYS * Clock.DAY)))
		if world.time - last < WRONGED_DAYS * Clock.DAY:
			v -= WRONGED_SHUT
	return v


## Once a day, for a village whose head is not the player: the head opens or shuts its beds, its
## best-stocked store and its wells as `openness` says. Returns the settings changed: [[key, on], ...].
static func head_day(world, defs, pid: String, head) -> Array:
	var out := []
	if head == null or head.id == world.pc:
		return out
	var area := Places.area(world, pid)
	if area.size == Vector2i.ZERO:
		return out
	var v := openness(world, defs, pid, head)
	var want := {}   # key -> true (open) / false (shut); absent: leave as it is
	if v >= OPEN_AT:
		want[GUESTS] = true
		want[SHARE_WATER] = true
	elif v < SHUT_AT:
		want[GUESTS] = false
		want[SHARE_WATER] = false
	var feed = null   # the one store a head shares: the fullest of food
	if v < FOOD_SHUT:
		want[SHARE_FOOD] = false
	elif v >= FOOD_AT or _any_on(world, defs, area, pid, SHARE_FOOD):
		var days := float(Places.food_days(world, defs, pid, Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)).get("days", 0.0))
		if days < FOOD_LOW:
			want[SHARE_FOOD] = false
		elif v >= FOOD_AT and days >= FOOD_DAYS:
			want[SHARE_FOOD] = true
			feed = Places.fullest_store(world, defs, area)
	if want.is_empty():
		return out
	var changed := {}
	for s in Places.in_area(world, area):
		for k in keys_for(defs, s):
			if not want.has(k) or place_of(world, s) != pid:
				continue
			var on: bool = want[k]
			if k == SHARE_FOOD and on and s != feed:
				on = is_on(s, k)   # (only the fullest is opened; others shared before stay as they are)
			if on == is_on(s, k):
				continue
			if on:
				s[k] = 1
			else:
				s.erase(k)
			_in_save_order(s)
			changed[k] = [on, int(changed.get(k, [on, 0])[1]) + 1]
	for k in KEYS:
		if changed.has(k):
			out.append([k, changed[k][0]])
			world.record("hosting", [head.id], {"place": pid, "key": k, "on": 1 if changed[k][0] else 0, "n": int(changed[k][1])})
	return out


static func _any_on(world, defs, area: Rect2i, pid: String, key: String) -> bool:
	for s in Places.in_area(world, area):
		if is_on(s, key) and place_of(world, s) == pid:
			return true
	return false
