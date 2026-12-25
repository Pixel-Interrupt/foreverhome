extends RefCounted
## Sharing the kill (1.1 Hunting & Foraging, piece 7; the designer, 2026-12-24: "Bringing big game
## home (a deer or a boar) to your household's store warms your housemates toward you, once a day").
##
## Big game is an animal marked `big_game` in its data (the deer, the boar). At the kill
## (Combat.drops, every tier: the player's hunt, a villager's in the bubble, the hourly tier's hunt
## of game at home) the hunter remembers it: `ai.kill` [the game hour of the kill, the animal]. When
## they then put the kill's meat (an item of the animal's `drops` that feeds: raw meat) into a store
## of their own home within KEEP_HOURS of the kill, every housemate thinks WARMTH better of them
## (Social.shift), and `ai.shared_kill` is stamped with the day, so it happens once a day however
## much is brought in. The memory is spent with it. One check where meat is stored: Commands' store
## and put-away-all (the player, and villagers in the bubble through the same command), and the
## hourly tier's putting away (Tiers._deposit). Parity: the same rule for the player and villagers.
## Event `shared_kill` [hunter] {animal, n housemates}: a floater over the hunter, a toast for the
## player.
##
## Ties and cost: bonds (regard, Social's opinions), needs and intents (meat for the household).
## A dictionary look on the storer for every item stored (most have no `kill`: nothing more); a
## kill is one key on the hunter's ai. Saved: `ai.kill` [whole number, word] and `ai.shared_kill`
## (a whole-number day), round-tripped by the codec as any ai key; no format change.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")

const KILL := "kill"              # ai: [game hour of the kill, animal kind]
const SHARED := "shared_kill"     # ai: the day the household last warmed to a kill brought home
const KEEP_HOURS := 24            # the kill's meat counts as the kill's this long after it
const WARMTH := 4.0               # regard each housemate gains (a chat is 3, a favour 5)
const NO_LIST := []


## Whether `kind` is big game (its data says so).
static func is_big_game(defs, kind: String) -> bool:
	return defs.has("animals", kind) and bool(defs.get_def("animals", kind).get("big_game", false))


## At the kill (Combat.drops): a person who killed big game and got some of its meat remembers it.
static func on_kill(world, defs, victim, killer, got: Dictionary) -> void:
	if killer == null or killer.kind != "person" or victim == null or not is_big_game(defs, String(victim.animal)):
		return
	if not got.keys().any(func(item): return _feeds(defs, String(item))):
		return
	killer.ai[KILL] = [int(world.time / Clock.HOUR), String(victim.animal)]


static func _feeds(defs, item: String) -> bool:
	return defs.has("items", item) and float(defs.get_def("items", item).get("properties", {}).get("nutrition", 0.0)) > 0.0


## Whether `item` is meat from the kill `e` remembers (one of the animal's drops that feeds), still
## within KEEP_HOURS of it.
static func _kill_meat(world, defs, e, item: String) -> bool:
	var k = e.ai.get(KILL)
	if not (k is Array and k.size() >= 2):
		return false
	if int(world.time / Clock.HOUR) - int(k[0]) > KEEP_HOURS:
		return false
	if not _feeds(defs, item) or not defs.has("animals", String(k[1])):
		return false
	for s in defs.get_def("animals", String(k[1])).get("drops", NO_LIST):
		if String(s.item) == item:
			return true
	return false


## `qty` of `item` went into `store` from `e` (the one check when meat is stored). The kill's meat
## into a store at their own home warms the household toward them, once a day. Whether it did.
static func stored(world, defs, e, store, item: String, qty: int) -> bool:
	if qty <= 0 or e == null or e.kind != "person" or not e.ai.has(KILL) or store == null:
		return false
	if not _kill_meat(world, defs, e, item) or not Places.is_store(defs, store):
		return false
	var home_id := Places.home_id(world, e)
	if home_id == "" or Places.is_group_home(home_id):
		return false
	var home: Rect2i = Places.area(world, home_id)
	if not Places.on_outskirts(world, home, Vector2i(int(store.pos[0]), int(store.pos[1]))):
		return false
	var day: int = Clock.day(world.time)
	if int(e.ai.get(SHARED, -1)) == day:
		return false
	var mates: Array = Places.members(world, home_id).filter(func(m): return m.alive and m.id != e.id)
	if mates.is_empty():
		return false
	for m in mates:
		Social.shift(world, m.id, e.id, WARMTH)
	var animal := String(e.ai[KILL][1])
	e.ai[SHARED] = day
	e.ai.erase(KILL)
	world.record("shared_kill", [e.id], {"animal": animal, "n": mates.size()}, e.id == world.pc)
	return true


## The same, for a store named by id (Commands' put-away-all).
static func stored_at(world, defs, e, store_id: int, item: String, qty: int) -> bool:
	if e == null or not e.ai.has(KILL):
		return false
	for st in world.structures:
		if int(st.id) == store_id:
			return stored(world, defs, e, st, item, qty)
	return false
