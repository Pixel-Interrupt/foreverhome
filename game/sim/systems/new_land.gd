extends RefCounted
## 0.94 (the designer, after Yara's death: "I don't currently have the option of starting on a new
## map"): a new character may begin on another land of the world's atlas, one the player's line has
## never lived on. One world forever: the land is another cell of the same cylinder (systems/atlas.gd),
## made from its summary exactly as a land first crossed into is (`Atlas.thaw` → `Atlas.build`, then
## caught up), and the land left behind is frozen as it is at any crossing: the dead character and
## everyone there go on (caught up when someone of the line next comes).
##
## The new character is made on the land left (`Newcomer.make`: that map's draws and ids, so the
## atlas's id high-water mark covers them) and left there only as the player's stub, as a crossing
## leaves one (so the land, caught up later, is caught up with its player away, and an old character
## still living there lives on under the AI: `Newcomer.step_back`); they are carried over alone as a
## crossing's bundle (`Atlas._take_in`: their pack into the new land's ledger). There they arrive at the village
## the player picks on the same picker as here (the designer, 2026-12-19: "the same village picker as here,
## listing the new land's villages. No auto-pick"): the land is made first (`begin`), the picker reads
## its real villages, and only then are they settled (`settle`), one of its people with a bed (or a
## tent of their own), as a newcomer at a village here does. Until then nothing is saved: a game closed
## (or Back) while the village is being picked comes back as it was before beginning; their explored map is their own
## (`Explore.new_eyes`: only their own corner, 0.93); the line's book of things known goes with them as
## it does at a crossing. Event `new_character [them] {after, land}` on the new land (the one before
## them lies on another land: named, not linked). The land's map is home now (`atlas.home`).
##
## Cost: nothing per tick. Beginning costs what a first crossing costs (a land built, ~a minute on the
## phone; the screen's crossing picture shows it), once.

const Lazy := preload("res://sim/core/lazy.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Succession := preload("res://sim/systems/succession.gd")
const Places := preload("res://sim/systems/places.gd")

const MOST := 6   # lands offered, the nearest first


## Whether a new character could begin on another land at all (a world of maps).
static func possible(world) -> bool:
	return Atlas.on(world) and not lands(world).is_empty()


## The lands of the atlas the line has never lived on (never built, no explored map of the line's,
## not the live one), the nearest to the live land first (east-west wraps), at most `most`.
static func lands(world, most := MOST) -> Array:
	var out := []
	if not Atlas.on(world):
		return out
	var seen: Dictionary = world.atlas.get("line", {}).get("seen", {}) if world.atlas.get("line") is Dictionary else {}
	var here := Atlas.cell_of(String(world.cell))
	var cols := int(world.atlas.get("cols", Atlas.COLS))
	for k in world.atlas.get("maps", {}):
		var key := String(k)
		if refusal(world, key) != "":
			continue
		var at := Atlas.cell_of(key)
		var dx := absi(at.x - here.x)
		dx = mini(dx, cols - dx)
		out.append([dx + absi(at.y - here.y), key])
	out.sort()
	return out.slice(0, most).map(func(x): return String(x[1]))


## Why a new character can't begin on land `k` ("" if they can).
static func refusal(world, k: String) -> String:
	if not Atlas.on(world):
		return "This world is one land."
	if not world.atlas.get("maps", {}).has(k):
		return "There's no such land."
	if k == String(world.cell):
		return "That's this land."
	if Atlas.built(world.atlas, k):
		return "Your line has been there."
	var ln = world.atlas.get("line")
	if ln is Dictionary and ln.get("seen", {}) is Dictionary and (ln.seen as Dictionary).has(k):
		return "Your line has been there."
	return ""


## The summary's words for land `k`: {name, villages, folk}.
static func card(world, k: String) -> Dictionary:
	var m: Dictionary = world.atlas.get("maps", {}).get(k, {})
	var folk := 0
	for v in m.get("villages", []):
		folk += int(v.get("people", 0))
	return {"key": k, "name": String(m.get("name", k)), "villages": (m.get("villages", []) as Array).size(), "folk": folk}


## The new character begins on land `k`: made here, this land frozen (Store.freeze_map) and the
## other made live, they are taken in there, not yet in any village. As `Atlas.cross`: {world (the
## new live map), built, error}, and `pending` for `settle`: the caller has the player pick a village
## (Newcomer.start_places on the new map), settles them, then saves the new live map (the atlas, then
## world.json: the commit point). On a freezing
## error the caller reloads the land as it saved it just before (as a failed crossing does not: this
## one has already changed who the player is).
static func begin(store, world, defs, k: String, name: String, game_version: String, progress := Callable(), digest := Callable(), pc := {}) -> Dictionary:
	var why := refusal(world, k)
	if why != "":
		return {"world": null, "error": why}
	var old = world.pc_entity()
	if progress.is_valid():
		progress.call("freeze", 0, 1)
	var now := int(world.time)
	var e = Newcomer.make(world, defs, name, false, pc)   # (0.94: as the player made them: name, people, look, aim)
	var carried: Dictionary = e.to_dict()
	Succession._close_lineage(world)
	world.lineage.append({"id": e.id, "from": now, "until": -1})
	if old != null:
		Newcomer.step_back(world, defs, old)   # (alive, they live on here under the AI like anyone)
	# On the land left the new character is the player's stub, as a crossing leaves one: the land
	# is caught up later with its player away (never the old character, who may be living there).
	e.inventory = []
	e.pos = old.pos if old != null and old.pos != null else world.map.spawn
	world.add(e)
	world.pc = int(e.id)
	Atlas._stub(world, e, k)
	world._home_cache = {}
	world._ids_cache = []
	if digest.is_valid():
		Lazy.l("res://sim/systems/lands.gd").keep_digest(world, digest.call(world, defs))
	Lazy.l("res://sim/systems/lands.gd").leave(world)
	var from := String(world.cell)
	var from_name := Atlas.map_name(world.atlas, from)
	Atlas.summarise(world, defs)
	Atlas.hand_on_ids(world)
	var err: Error = store.freeze_map(world, defs, game_version) if store != null else OK
	if err != OK:   # (the caller saved the land just before: the game reloads it as it was)
		return {"world": null, "error": "the land couldn't be written (%s)" % error_string(err)}
	world.frozen_at = -1
	var r := Atlas.thaw(store, defs, world.atlas, k, now, int(e.id), progress)
	if r.world == null:
		return r
	if progress.is_valid():
		progress.call("arrive", 0, 1)
	r["pending"] = arrive(r.world, defs, carried, world.lineage, from, from_name, old.name if old != null else "", bool(r.get("built", false)))
	return r


## The new character `e` (made on the land `from`) is taken in on the just-made-live land `w`, at
## its spawn and in no village yet: what `settle` needs is returned.
static func arrive(w, defs, carried: Dictionary, lineage: Array, from: String, from_name: String, after: String, first: bool) -> Dictionary:
	var id := int(carried.id)
	var bundle := {"from": from, "to": String(w.cell), "ents": [carried], "bonds": [], "opinions": [], "lineage": lineage.duplicate(true), "homes": {}, "pc": id}
	Atlas._take_in(w, defs, bundle)
	w.pc = id
	var me = w.entities[id]
	me.pos = w.map.spawn
	Lazy.l("res://sim/systems/lands.gd").enter(w, defs, first)
	w.atlas["live"] = String(w.cell)
	Lazy.l("res://sim/systems/known.gd").begin(w)
	Lazy.l("res://sim/systems/nature.gd").begin(w, me)
	return {"id": id, "after": after, "land": from_name}


## The new character settles at `place` on the new land (the village the player picked; "" the
## one most live in, for a tool). "" done, else why not (the caller asks again).
static func settle(w, defs, pending: Dictionary, place := "") -> String:
	var me = w.entities.get(int(pending.get("id", -1)))
	if me == null or int(w.pc) != int(me.id):
		return "There's nobody to settle."
	if place == "":
		place = start_place(w, defs)
	elif Newcomer.start_refusal(w, defs, place) != "":
		return Newcomer.start_refusal(w, defs, place)
	me.pos = Lazy.l("res://sim/systems/villages.gd").arrival_spot(w, place) if place != "" else w.map.spawn
	w.record("new_character", [me.id], {"old_alive": false, "after": String(pending.get("after", "")), "land": String(pending.get("land", ""))}, true)
	if place != "":
		Newcomer._take_up_home(w, defs, me, place)
		w.atlas["home"] = String(w.cell)
	else:
		w.atlas["home"] = ""
	Lazy.l("res://sim/systems/explore.gd").new_eyes(w, defs, -1)   # (their own corner only: the line's maps of other lands aren't theirs)
	w.record("arrived", [me.id], {}, true)
	Newcomer.chose_aim(w, me)
	return ""


## Where on the new land a tool begins them (`settle` with no place): of the places a new character
## may start in, the one most live in (the map's order on a tie); "" if none may be chosen.
static func start_place(w, defs) -> String:
	var best := ""
	var most := -1
	for p in w.map.places:
		var pid := String(p.id)
		if Newcomer.start_refusal(w, defs, pid) != "":
			continue
		var n := Places.members(w, pid).size()
		if n > most:
			most = n
			best = pid
	return best
