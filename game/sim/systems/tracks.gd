extends RefCounted
## 1.1 hf_tracks (the designer, 2026-12-24, Hunting & Foraging piece 2: "Do → 'Look for tracks' in
## the woods: footprints show on the map toward the nearest game for an hour; better hunters see
## further and know what made them").
##
## The work (process `look_for_tracks`, `tracks` in the data: a quarter of an hour in the woods,
## hunting's, one round) ends in `look`: a search, only then, of what is on the land within the
## looker's reach (`reach`: REACH_BASE tiles, REACH_PER more a level of hunting, effective, to
## REACH_MOST). First the game itself (`_beast`: a wild beast that gives meat, alive near you, no
## keeper, not hostile, not a pet or a feral herd's): the nearest, its tracks fresh. Else the land's own numbers
## (Wildlife: the rabbits and deer each stretch carries), the stretch in reach with the most
## (`_stretch`, at least MIN_GAME of them): older tracks, leading toward its middle. Nothing either
## way: no tracks. A hunter of KNOW_LEVEL or better knows what made them.
## What was found is kept on the looker (`ai.tracks` {x, y: where they looked; tx, ty: where the
## tracks lead; until: the hour's end; k: the beast, "" when they can't tell; fresh: 1 or 0}),
## whole numbers and words, so it saves and reloads as it is; the map draws footprints from where
## they looked toward where it leads until the hour is out (view/map_fx.gd `_draw_tracks`), and the
## event `tracks_found` / `tracks_none` says it. Nothing is drawn from world.rng: the same world
## gives the same tracks.
##
## Parity: anyone may do the work (the same process, the same `look`). A villager on a band's hunt
## reads the ground the same way: their sight for game is a hunting band's (Trip.HUNT_SIGHT) and
## what their reach is beyond an unskilled one's (`extra`), so a good hunter finds game further off.
##
## Ties and cost: needs & intents (food, a hunt with a goal), the game on the land (Animals' beasts,
## Wildlife's numbers), map marks as the snares' drumstick. Cost: one look over the bubble's entities
## and at most (2 x REACH_MOST / 16 + 1)² of the land's stretches, only when someone looks; nothing a
## tick; the map reads the player's own `ai.tracks` once a frame (a dictionary read).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")

const KEY := "tracks"
const HOURS := 1
const REACH_BASE := 12      # tiles an unskilled looker reads the ground for
const REACH_PER := 1.5      # ...and this many more a level of hunting (effective: 100 is worth ~33)
const REACH_MOST := 60
const KNOW_LEVEL := 5.0     # hunting at which you can tell what made them
const MIN_GAME := 2.0       # beasts a stretch of land must have to leave tracks worth following
const MARKS := 7            # footprints drawn at most
const GAP := 2              # tiles between them
const SKILL := "hunting"
const NONE := {}


## How far `e` reads the ground for tracks, in tiles.
static func reach(defs, e) -> int:
	var Work = Lazy.l("res://sim/systems/work.gd")
	var lv: float = Work.effective_level(defs, float(e.skills.get(SKILL, 0.0)))
	return mini(REACH_MOST, REACH_BASE + int(floor(REACH_PER * lv)))


## How much further than an unskilled looker `e` reads it (a band hunter's sight for game).
static func extra(defs, e) -> int:
	return reach(defs, e) - REACH_BASE


## Whether `e` can tell what made the tracks.
static func knows(e) -> bool:
	return float(e.skills.get(SKILL, 0.0)) >= KNOW_LEVEL


## The end of a round of looking (Work._complete): what `e` finds kept on them and said.
static func look(world, defs, e) -> Dictionary:
	if e == null or e.pos == null:
		return NONE
	var r := reach(defs, e)
	var found := _beast(world, defs, e, r)
	if found.is_empty():
		found = _stretch(world, defs, e, r)
	if found.is_empty():
		e.ai.erase(KEY)
		world.record("tracks_none", [e.id], {"x": e.pos.x, "y": e.pos.y})
		return NONE
	var t := {"x": e.pos.x, "y": e.pos.y, "tx": int(found.at.x), "ty": int(found.at.y), "until": world.time + HOURS * Clock.HOUR,
			"k": String(found.k) if knows(e) else "", "fresh": int(found.fresh)}
	e.ai[KEY] = t
	world.record("tracks_found", [e.id], t.duplicate())
	return t


## The nearest wild beast that gives meat within `r` of `e`: {at, k, fresh 1}, or {}.
static func _beast(world, defs, e, r: int) -> Dictionary:
	var best = null
	var bd := r + 1
	for a in world.bubble():
		if a.kind != "animal" or not a.alive or a.pos == null or a.hostile or int(a.owner) >= 0 or a.ai.has("leaving"):
			continue
		var d: Dictionary = defs.get_def("animals", String(a.animal))
		if d.is_empty() or d.has("pet") or d.has("livestock") or d.get("drops", []).is_empty():
			continue
		var dd: int = maxi(absi(a.pos.x - e.pos.x), absi(a.pos.y - e.pos.y))
		if dd < bd or (dd == bd and best != null and int(a.id) < int(best.id)):
			best = a
			bd = dd
	if best == null:
		return NONE
	return {"at": best.pos, "k": String(best.animal), "fresh": 1}


## The stretch of land within `r` of `e` with the most game (Wildlife's numbers, the kinds together),
## at least MIN_GAME: {at (its middle), k (the kind that eats most of it), fresh 0}, or {}.
static func _stretch(world, defs, e, r: int) -> Dictionary:
	var Land = Lazy.l("res://sim/systems/land.gd")
	var Wildlife = Lazy.l("res://sim/systems/wildlife.gd")
	var cs: int = Land.cell_size(defs)
	var seen := {}
	var best_n := MIN_GAME - 1e-6
	var best := NONE
	var kinds: Array = Wildlife.kinds(defs)
	for y in range(e.pos.y - r, e.pos.y + r + cs, cs):
		for x in range(e.pos.x - r, e.pos.x + r + cs, cs):
			var p := Vector2i(clampi(x, e.pos.x - r, e.pos.x + r), clampi(y, e.pos.y - r, e.pos.y + r))
			if not world.map.in_bounds(p):
				continue
			var cell: int = Land.cell_of(world, defs, p)
			if seen.has(cell):
				continue
			seen[cell] = true
			var mid: Vector2i = Land.cell_centre(world, defs, cell)
			if maxi(absi(mid.x - e.pos.x), absi(mid.y - e.pos.y)) > r:
				continue
			var n := 0.0
			var quiet: float = 1.0 - Lazy.l("res://sim/systems/imprint.gd").shuns(world, defs, cell)   # 1.6: the game keeps off dug ground
			var k := ""
			var kw := -1.0
			for kind in kinds:
				var m: float = Wildlife.number(world, defs, String(kind), cell) * quiet
				n += m
				var w: float = m * float(Wildlife.cfg(defs).kinds[kind].get("eats", 1.0))
				if w > kw:
					kw = w
					k = String(kind)
			if n > best_n + 1e-9:
				best_n = n
				best = {"at": mid, "k": k, "fresh": 0}
	return best


## The tracks `e` is following now ({} when none or the hour is out).
static func now(world, e) -> Dictionary:
	if e == null:
		return NONE
	var t = e.ai.get(KEY)
	if not (t is Dictionary) or world.time >= int(t.get("until", 0)):
		return NONE
	return t


## The footprints' tiles from where they looked toward where the tracks lead: MARKS at most, GAP
## apart, stopping short of the end. [[tile, the way it leads (a unit-ish Vector2)], ...].
static func marks(t: Dictionary) -> Array:
	var out := []
	if t.is_empty():
		return out
	var a := Vector2(int(t.x), int(t.y))
	var b := Vector2(int(t.tx), int(t.ty))
	var dv := b - a
	var len := dv.length()
	if len < 1.0:
		return out
	var dir := dv / len
	var i := 1
	while i <= MARKS and float(i * GAP) < len:
		var p := a + dir * float(i * GAP)
		out.append([Vector2i(roundi(p.x), roundi(p.y)), dir])
		i += 1
	return out


## "north-east" for where the tracks lead from where they were found.
static func heading(t: Dictionary) -> String:
	var Places = Lazy.l("res://sim/systems/places.gd")
	return Places.bearing(Rect2i(Vector2i(int(t.x), int(t.y)), Vector2i.ONE), Vector2i(int(t.tx), int(t.ty)))


## The player's words for tracks found (`t` as kept): "Fresh deer tracks, heading north-east."
static func words(defs, t: Dictionary) -> String:
	if t.is_empty():
		return "No tracks here worth following."
	var p := phrase(defs, t)
	return p.substr(0, 1).to_upper() + p.substr(1) + ("." if String(t.get("k", "")) != "" else ". You can't tell what made them.")


## "fresh deer tracks, heading north-east", "old tracks, close by" (the event's words too).
static func phrase(defs, t: Dictionary) -> String:
	var h := heading(t)
	var where := "close by" if h == "middle" else "heading %s" % h
	var k := String(t.get("k", ""))
	var age := "fresh" if int(t.get("fresh", 0)) == 1 else "old"
	if k == "":
		return "%s tracks, %s" % [age, where]
	var d: Dictionary = defs.get_def("animals", k) if defs.has("animals", k) else NONE
	return "%s %s tracks, %s" % [age, String(d.get("label", k)).to_lower(), where]
