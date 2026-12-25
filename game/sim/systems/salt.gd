extends RefCounted
## 0.77 Viking: salting the earth (systems/burning.gd razes; this keeps the ground barren).
##
## A razed village's ground may be salted: `salt` (an item, cheap: boiled down from water at a
## fire) is spread a measure a square of `SQUARE` tiles over the village's area. Salted ground
## is kept coarsely, by square, on the homestead entity's `ai.salt` {"sx,sy": [from, until]}
## (whole numbers, no format change). For `YEARS` it grows nothing: a crop sown there fails
## ("salt") and a young planting dies, both read where growth is worked out daily
## (Farming.day, Saplings.day); a gathering picked clean there grows back only when the salt is
## gone (Work). For the first `FULL_SHARE` of that time it is certain; then it fades, a growing
## chance each day that a crop or a planting comes through. Nobody settles a salted village
## (Newcomer's refusals, stands_empty, Moving, Exodus's sites) until the salt is gone.
## `struck` (the place entity's `ai.razed`) is for ever: a razed village is off the traders'
## roads (Far._stops) whoever lives there later.
## Nothing here costs anything while no ground is salted: every question first asks whether
## `ai.salt` is empty.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const SQUARE := 16          # tiles a side of a square of salted ground
const YEARS := 30.0         # how long salted ground stays barren
const FULL_SHARE := 0.75    # ...certainly barren for this share of it, then fading
const ITEM := "salt"
const NONE := {}


static func _salt(world) -> Dictionary:
	var home = world.entities.get(world.homestead)
	return home.ai.get("salt", NONE) if home != null else NONE


static func _key(pos: Vector2i) -> String:
	return "%d,%d" % [floori(float(pos.x) / SQUARE), floori(float(pos.y) / SQUARE)]


## The game time the salt at `pos` is gone, or 0 (none, or gone already).
static func until_at(world, pos: Vector2i) -> int:
	var salt := _salt(world)
	if salt.is_empty():
		return 0
	var v = salt.get(_key(pos))
	if v == null or int(v[1]) <= world.time:
		return 0
	return int(v[1])


## How much of the salt at `pos` is left: 1 just salted, 0 gone.
static func share_at(world, pos: Vector2i) -> float:
	var salt := _salt(world)
	if salt.is_empty():
		return 0.0
	var v = salt.get(_key(pos))
	if v == null or int(v[1]) <= world.time:
		return 0.0
	return clampf(float(int(v[1]) - world.time) / float(maxi(1, int(v[1]) - int(v[0]))), 0.0, 1.0)


## Whether salted ground at `pos` kills what grows there today (a draw on world.rng only while
## the salt is fading).
static func blights(world, pos: Vector2i) -> bool:
	var left := share_at(world, pos)
	if left <= 0.0:
		return false
	var fade := 1.0 - FULL_SHARE
	if left >= fade:
		return true
	return world.rng.randf() < left / fade


## Whether any of `rect` is salted.
static func salted_in(world, rect: Rect2i) -> bool:
	if _salt(world).is_empty():
		return false
	for sy in range(floori(float(rect.position.y) / SQUARE), floori(float(rect.end.y - 1) / SQUARE) + 1):
		for sx in range(floori(float(rect.position.x) / SQUARE), floori(float(rect.end.x - 1) / SQUARE) + 1):
			if until_at(world, Vector2i(sx * SQUARE, sy * SQUARE)) > 0:
				return true
	return false


## The place entity's mark: razed {t, by}, or {}.
static func razed(world, place: String) -> Dictionary:
	var pe = world.entities.get(int(world.place_ids.get(place, -1)))
	return pe.ai.get("razed", NONE) if pe != null else NONE


## Struck off for ever: razed.
static func struck(world, place: String) -> bool:
	return not razed(world, place).is_empty()


## Nobody settles here: razed, and its ground still salted.
static func barred(world, place: String) -> bool:
	if _salt(world).is_empty() or not struck(world, place):
		return false
	return salted_in(world, Lazy.l("res://sim/systems/places.gd").area(world, place))


## The squares of a place's area: [Vector2i, ...] (a square's top-left tile).
static func squares(world, place: String) -> Array:
	var r: Rect2i = Lazy.l("res://sim/systems/places.gd").area(world, place)
	var out := []
	if r.size == Vector2i.ZERO:
		return out
	for sy in range(floori(float(r.position.y) / SQUARE), floori(float(r.end.y - 1) / SQUARE) + 1):
		for sx in range(floori(float(r.position.x) / SQUARE), floori(float(r.end.x - 1) / SQUARE) + 1):
			out.append(Vector2i(sx * SQUARE, sy * SQUARE))
	return out


## The salt it takes to salt a place.
static func needed(world, place: String) -> int:
	return squares(world, place).size()


## Why `e` can't salt `place`'s ground now, or "".
static func refusal(world, defs, e, place: String) -> String:
	if place == "" or not world.place_ids.has(place):
		return "There's no village here."
	if not struck(world, place):
		return "Only a razed village's ground is salted."
	if int(razed(world, place).get("salted", 0)) == 1 and salted_in(world, Lazy.l("res://sim/systems/places.gd").area(world, place)):
		return "Its ground is salted already."
	if not Lazy.l("res://sim/systems/places.gd").area(world, place).has_point(e.pos):
		return "Stand in the village to salt its ground."
	var n := needed(world, place)
	if Inventory.count(e.inventory, ITEM) < n:
		return "It takes %d salt (one for each stretch of its ground): %s has %d." % [n, e.name, Inventory.count(e.inventory, ITEM)]
	return ""


## `who` salts the ground of the razed `place`: the salt from their pack (the ledger enters it),
## every square of its area barren for YEARS. "" or why not. A hook for bands: Salt.salt_place.
## 0.87 `abstract` (a band that razed it for a grudge, Bands.razed_by): nowhere to stand; the salt
## from what the razer and their own carry, the razed village's stores, then the razer's home's
## (`_salt_from`: the designer, "salting needs real salt"). Short of it, the ground isn't salted.
static func salt_place(world, defs, who, place: String, abstract := false) -> String:
	var why := ""
	if not abstract:
		why = refusal(world, defs, who, place)
	elif place == "" or not world.place_ids.has(place) or not struck(world, place):
		why = "Only a razed village's ground is salted."
	elif int(razed(world, place).get("salted", 0)) == 1 and salted_in(world, Lazy.l("res://sim/systems/places.gd").area(world, place)):
		why = "Its ground is salted already."
	if why != "":
		return why
	var n := needed(world, place)
	if not abstract:
		Inventory.take(who.inventory, ITEM, n)
		world.ledger_change(ITEM, -n)
	elif not _salt_from(world, defs, who, place, n):
		return "Not enough salt to salt its ground."
	var home = world.entities.get(world.homestead)
	if home == null:
		return "There's no world to salt."
	var salt: Dictionary = home.ai.get("salt", {})
	for k in salt.keys():   # (what has faded is forgotten)
		if int(salt[k][1]) <= world.time:
			salt.erase(k)
	var until: int = world.time + int(YEARS * float(Clock.year_seconds(defs.config.calendar)))
	for sq in squares(world, place):
		salt[_key(sq)] = [world.time, until]
	home.ai["salt"] = salt
	var pe = world.entities.get(int(world.place_ids.get(place, -1)))
	if pe != null and pe.ai.has("razed"):
		pe.ai.razed["salted"] = 1
	world.record("salted", [who.id], {"place": place, "salt": n}, true)
	return ""


## 0.87: `n` salt from the stacks an NPC razer can draw on (their pack, their band's or household's
## packs, the razed village's stores, their home's), taken through the ledger only if all `n` are
## there. Whether it was.
static func _salt_from(world, defs, who, place: String, n: int) -> bool:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var lists := [who.inventory]
	var g = Groups.group_of(world, who)
	var kin: Array = Groups.members(world, g) if g != null else Places.members(world, Places.home_id(world, who))
	for m in kin:
		if m.id != who.id and m.alive:
			lists.append(m.inventory)
	for s in Places.stores(world, defs, Places.area(world, place)):
		lists.append(s.storage)
	var home: Rect2i = Places.home_area(world, who)
	if home.size != Vector2i.ZERO:
		for s in Places.stores(world, defs, home):
			lists.append(s.storage)
	var have := 0
	for l in lists:
		have += Inventory.count(l, ITEM)
	if have < n:
		return false
	var left := n
	for l in lists:
		if left <= 0:
			break
		var k := mini(left, Inventory.count(l, ITEM))
		if k > 0:
			Inventory.take(l, ITEM, k)
			left -= k
	world.ledger_change(ITEM, -n)
	return true


## Words for the ground at `pos` ("" when it isn't salted).
static func words(world, pos: Vector2i) -> String:
	var left := share_at(world, pos)
	if left <= 0.0:
		return ""
	var years := float(until_at(world, pos) - world.time) / float(maxi(1, Clock.year_seconds(world._defs.config.calendar))) if world._defs != null else 0.0
	if left >= 1.0 - FULL_SHARE:
		return "Salted: nothing will grow here for about %d years." % maxi(1, roundi(years))
	return "Salted, the salt fading: a little may grow (about %d years left)." % maxi(1, roundi(years))
