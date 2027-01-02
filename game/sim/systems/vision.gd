extends RefCounted
## 0.99 (npe_showcase, npe_vision_scenes, npe_vision_villages): the third night of the tutorial dream,
## the Vision. The designer, 2026-12-22: "it needs to showcase the depth of the game. Magic,
## oaksinging, bands, formations, all the cool shit - but as a showcase, not as a task or chore for
## the player", then "make it a band putting out in a couple of longships, a wizard warding a friend
## and slinging firebolts with both of them fighting off a pack of wolves. Maybe add visions of the
## different village types to encourage the different playstyles?", "Yeah what it does now, don't
## showcase anything that doesn't exist yet", and "Maybe a vision of someone exploring the
## countryside - camping with a tent and a campfire next to a ruin with a dog companion by their side."
##
## A scene is a small World of its own, made here on demand (`build`) and never saved: a hand-laid
## map (the dream isles' builder: World.found with the map's src), a few folk and things placed, and
## the ordinary simulation run on it while the player watches. What the folk do is scripted
## (`ai.vision`): each does the game's own commands in turn (work, board, take aboard, set a heading,
## cast), and the AI leaves them to it (AI.tick_begin hands them to `tick`). The fight is the Arena's
## (Arena.build on a made-up pair: the wizard and their friend against a pack matched to them).
## Nothing is shown that the game doesn't have: every scene is built from the data (the village
## kinds from mapgen's `kinds`, their buildings, skills, and folk), and a scene whose pieces the data
## lacks is left out (`ids`).
##
## Ties and cost: World.found and the dream's no-teeth rules (world.dreaming, so no need falls past
## its first stage, nobody dies, the hour's trouble isn't run), Commands (work, board, take_aboard,
## set_heading, cast, walk_to), Rafts (boats, crews, headings), Work and Oaksong (the songs), the
## Arena (the fight), Companion (the dog at heel), Animals.spawn_at. Nothing at start-up and nothing
## in an ordinary world's tick: one `ai.has` per think (AI.tick_begin). A scene is built when it is
## shown (World.found on a map of ~26 x 20 with three to six folk) and let go when the next one is.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const World := preload("res://sim/state/world.gd")
const Explore := preload("res://sim/systems/explore.gd")

const W := 26
const H := 20
const SALT := 99300
const KEY := "vision"          # ai key on a scene's folk: {do: [steps], i, keep, t0}
const RATE := 120.0            # game seconds a real second while a scene runs (two tiles walked a second)
const MINUTES := 30            # a scene runs this long (a quarter of a minute), then holds still until the player goes on
const FIGHT_RATE := 40.0       # a fight's: a round a quarter of a second (the combat clock's pace)
const FIGHT_AFTER := 60        # game seconds a fight is held on after it's over
const TICKS_A_FRAME := 4       # at most this many ticks a frame (a slow frame doesn't run the scene on in a burst)
const PAD := 8                 # rows of the edge's ground above and below a scene's map (`_pad`), at least
const PAD_SIDE := 4            # ...and columns either side
## 1.0 (vision_no_black; the designer: "The visions never show the black past the map's edge: the
## dream's land is extended where a scene needs it"): every scene's land is grown out to at least
## LEAST_W x LEAST_H tiles with more of its own edge ground (`_pad`), so the camera, kept inside the
## land (MapView.keep_in), never needs to come closer than about 1.1 to fill a phone's screen; the
## fights' grounds are made BOUT_ROWS taller above and below (Arena.made_ground).
const LEAST_W := 30
const LEAST_H := 54
const BOUT_ROWS := 12
const SIT := "sit"             # ai key on one of a scene's folk sitting down (drawn so: MapView)
const LEAD := ["longships", "wizard", "shieldwall", "oaksong", "explorer"]
const KIND_FIRST := ["traders", "hunters", "smiths"]   # the designer's examples first, then the data's order

## The caption under each scene: one or two lines in the game's voice (docs/WRITING.md).
const CAPTIONS := {
	"longships": "Raiders put out in two longships, land on the far shore, and set a village burning.",
	"wizard": "A wizard wards a friend and slings firebolts. Together they fight off a pack of wolves, then make camp and cook their meat.",
	"shieldwall": "Bandits fall on a caravan's camp. Its folk stand in a shield wall, archers behind, and then see to their hurt.",
	"oaksong": "Oaksingers by night at the old cairn: a felled stump sung green, gear sung out of living oaks, and the glow-lanterns woken one by one along the path.",
	"explorer": "An explorer camps in the snow beside an old ruin: a tent, a fire, and a dog at their side.",
	"traders": "A trading village on the river. Its traders paddle coracles down to a market in the woods and trade there.",
	"hunters": "A hunting village walled in the deep woods, living by the bow, the snare, and the oak's song.",
	"smiths": "A stone town of dwarves cuts stone from its hill and works iron at the forge.",
	"farmers": "A farming village tends its fields and milks its goats.",
	"weavers": "A weaving village by the reed beds: thatch cut, wool spun, and cloth woven.",
	"guards": "A village of mercenaries drills at the training yard behind its palisade, ready to fight for whoever pays.",
	"healers": "A village of healers gathers woundwort and makes poultices for the hurt.",
	"fishers": "A fishing village works the shore and dries its catch on the racks.",
	"herders": "A herding village milks its cows and goats, and shears its sheep.",
	"wisefolk": "A village of wise folk deep in the old woods, where magic is an everyday thing.",
}
const LAST_WORDS := "Where you go from here is yours to choose."
## The villages' names in the scenes (made up for the dream: none is a place in the player's world).
const PLACES := {"longships": "Skerwick", "traders": "Saltmere", "hunters": "Ashenholt", "smiths": "Stonebarrow",
		"farmers": "Barleyford", "weavers": "Reedwick", "guards": "Shieldhurst", "healers": "Willowbrook",
		"fishers": "Gullhaven", "herders": "Oxlea", "wisefolk": "Elderglade"}
## 1.0 (vision_scenes_more): the second village a scene goes to (the raiders' far shore, the traders' market).
const OTHER_PLACES := {"longships": "Hollowby", "traders": "Fernhollow"}


# --- the scenes there are -----------------------------------------------------------------------

## The scenes, in order: the four the designer named, then a village of each kind the data has.
static func ids(defs) -> Array:
	var out := []
	for id in LEAD:
		if _has_pieces(defs, id):
			out.append(id)
	var kinds := []
	for k in _kinds(defs):
		kinds.append(String(k.id))
	for id in KIND_FIRST:
		if id in kinds and CAPTIONS.has(id):
			out.append(id)
	for id in kinds:
		if not id in out and CAPTIONS.has(id):
			out.append(id)
	return out


static func _kinds(defs) -> Array:
	var mg: Dictionary = defs.config.get("mapgen", {})
	return mg.get("kinds", [])


static func _kind(defs, id: String) -> Dictionary:
	for k in _kinds(defs):
		if String(k.id) == id:
			return k
	return {}


## What a lead scene needs from the data.
static func _has_pieces(defs, id: String) -> bool:
	match id:
		"longships":
			return defs.has("structures", "longship")
		"wizard":
			return defs.has("spells", "ward") and defs.has("spells", "firebolt") and defs.has("animals", "wolf")
		"shieldwall":
			return defs.has("formations", "shield_wall") and defs.has("items", "shield") and defs.has("items", "bow")
		"oaksong":
			return defs.has("processes", "sing_stump") and defs.has("processes", "sing_lantern_staff")
		"explorer":
			return defs.has("structures", "tent") and defs.has("structures", "ruin") and defs.has("animals", "dog")
	return false


static func caption(id: String) -> String:
	return String(CAPTIONS.get(id, ""))


# --- building one --------------------------------------------------------------------------------

## The scene `id` for the real world's dreamer: {world, focus: [entity ids the camera follows],
## frame: [ids the opening view is fitted to], caption, rate, minutes}. Reads the real world only (its
## seed, and the dreamer's name for the seed): draws nothing from its rng and writes nothing to it.
static func build(defs, real, id: String, utc: String) -> Dictionary:
	var seed_of := int(hash([int(real.world_seed), String(real.pc_entity().name), id, SALT]) & 0x7fffffff)
	if id == "wizard":
		return _wizard(defs, real, seed_of, utc)
	if id == "shieldwall":
		return _shieldwall(defs, real, CARAVAN_BOUT, utc)
	var plan := _plan(defs, id)
	if plan.is_empty():
		return {}
	var w0: int = (plan.rows[0] as String).length()
	var h0: int = (plan.rows as Array).size()
	var side := maxi(PAD_SIDE, ceili((LEAST_W - w0) / 2.0))
	var top := maxi(PAD, ceili((LEAST_H - h0 - int(plan.get("pad_foot", 0))) / 2.0))
	plan = _pad(plan, top, top + int(plan.get("pad_foot", 0)), side)
	if String(plan.get("place", "")) == "":
		plan["place"] = String(PLACES.get(id, ""))
	var w := _found(defs, plan, seed_of, utc)
	var focus := []
	var frame := []
	var by_name := {}
	for f in plan.folk:
		var e = _person(w, String(f.name))
		if e == null:
			continue
		by_name[String(f.name)] = e
		if bool(f.get("watch", true)):
			focus.append(e.id)
		if bool(f.get("frame", f.get("watch", true))):
			frame.append(e.id)
	for f in plan.folk:
		var e = by_name.get(String(f.name))
		if e == null:
			continue
		var steps := []
		for st in f.get("do", []):
			steps.append(_resolve(w, st, by_name))
		e.ai[KEY] = {"do": steps, "i": 0, "keep": _resolve(w, f.get("keep", {}), by_name), "t0": w.time}
		for k in f.get("ai", {}):
			e.ai[k] = f.ai[k]
	for a in plan.get("animals", []):
		var an = Lazy.l("res://sim/systems/animals.gd").spawn_at(w, defs, String(a.kind), Vector2i(int(a.pos[0]), int(a.pos[1])))
		if an == null:
			continue
		an.persistent = true
		if a.has("name"):
			an.name = String(a.name)
		if bool(a.get("kept", true)):
			an.owner = w.homestead
		if a.has("with"):   # a companion at someone's heel
			var p = by_name.get(String(a.with))
			if p != null:
				w.bonds.append({"id": w.new_id(), "type": "companion", "a": an.id, "b": p.id, "since": w.time - 200 * Clock.DAY, "state": {}})
				w.touch_bonds()
				an.owner = -1
				focus.append(an.id)
				frame.append(an.id)
	for c in plan.get("crops", []):   # a field with its crop half grown, wanting tending
		var f = w.structure_at(Vector2i(int(c.pos[0]), int(c.pos[1])))
		if f != null:
			f["crop"] = {"id": String(c.crop), "sown": w.time - 8 * Clock.DAY, "progress": 0.5, "tended": w.time - 6 * Clock.DAY, "neglect": 0, "failed": ""}
	for t in plan.get("felled", []):
		if not w.depleted.has("fell_timber"):
			w.depleted["fell_timber"] = {}
		w.depleted["fell_timber"][Vector2i(int(t[0]), int(t[1]))] = w.time + 400 * Clock.DAY
	_lay_paths(w, defs, plan.get("paths", []))
	_burning_since(w, defs, plan.get("alight", []), by_name)
	return {"world": w, "focus": focus, "frame": frame, "caption": caption(id), "rate": float(plan.get("rate", RATE)), "rates": plan.get("rates", []),
			"minutes": int(plan.get("minutes", MINUTES)), "id": id}


## 1.7 (npe_vision_fire_soon; the designer: "fire needs to start after like 3 seconds. I know it takes
## longer in the game but new players will skip"): the fires lit before the scene opens, [{by: Name,
## structure: [x, y], ago: game minutes}], the longest ago first: each set by its raider's own torch
## from beside it (Burning.set_alight), and the fires' own minutes run on (Burning.tick) to the next
## and to the opening. So a house smoulders as the scene opens and catches when its time comes.
static func _burning_since(w, defs, alight: Array, by_name: Dictionary) -> void:
	var Burning = Lazy.l("res://sim/systems/burning.gd")
	for i in alight.size():
		var a: Dictionary = alight[i]
		var s = w.structure_at(Vector2i(int(a.structure[0]), int(a.structure[1])))
		if s == null or Burning.set_alight(w, defs, by_name.get(String(a.by)), int(s.id)) != "":
			continue
		s.fire.t = w.time - int(a.ago) * 60
		var until := int(alight[i + 1].ago) if i + 1 < alight.size() else 0
		for k in int(a.ago) - until:
			Burning.tick(w, defs, 60)


## A scene's world: World.found on its map, the dreamer an onlooker out of the way (not drawn: the
## screen hides them), a summer's late morning, fair, the whole map seen; a dream (no teeth).
static func _found(defs, plan: Dictionary, p_seed: int, utc: String) -> World:
	var rows: Array = (plan.rows as Array).duplicate()
	for t in plan.get("tiles", []):   # a few tiles set by hand: [char, x, y]
		var s: String = rows[int(t[2])]
		rows[int(t[2])] = s.substr(0, int(t[1])) + String(t[0]) + s.substr(int(t[1]) + 1)
	var people := []
	var bonds := []
	var opinions := []
	for f in plan.folk:
		var mp := {"id": String(f.name).to_lower(), "name": String(f.name), "age_years": int(f.get("age", 30)),
				"pos": f.pos, "bed": f.get("bed", f.pos), "colour": String(f.get("colour", "#6a6a5a")),
				"skills": f.get("skills", {}), "traits": f.get("traits", ["steady", "lazy"]), "kit": f.get("kit", [])}
		for k in ["people", "spells", "attributes"]:
			if f.has(k):
				mp[k] = f[k]
		people.append(mp)
		if bool(f.get("home", true)):
			bonds.append({"type": "home", "a": mp.id, "b": String(f.get("home_place", "homestead"))})
	for a in people:
		for b in people:
			if a != b:
				opinions.append({"from": a.id, "to": b.id, "value": 60})
	var spawn: Array = plan.get("watch", [0, 0])
	var places := [{"id": "homestead", "label": String(plan.get("place", "")), "area": plan.area}]
	if plan.has("other_area"):   # 1.0: the scene's second village (named, its own folk at home there)
		places.append({"id": "other", "label": String(OTHER_PLACES.get(String(plan.id), "")), "area": plan.other_area})
	var meta := {"id": "vision_" + String(plan.id), "label": "A vision", "size": [rows[0].length(), rows.size()], "spawn": spawn,
			"places": places, "structures": plan.get("structures", []), "people": people, "bonds": bonds, "opinions": opinions,
			"stores": plan.get("stores", []), "gates": []}
	var w := World.new()
	w._defs = defs
	w.far = {"v": 1, "founded": 0, "places": [], "trader": {}, "due": {}}
	var cal: Dictionary = defs.config.calendar
	var day := int(cal.season_days) * int(plan.get("season", 1)) + 3   # (summer, unless the plan says: the sap moving, the racks drying, the sheep in fleece)
	w.found(defs, p_seed, utc, true, {"src": {"meta": meta, "rows": PackedStringArray(rows)}, "time": day * Clock.DAY + int(float(plan.get("hour", 10.0)) * Clock.HOUR),
			"village_name": String(plan.get("place", ""))})
	w.far = {"v": 1, "founded": w.time, "places": [], "trader": {}, "due": {}}
	w.weather["sky"] = String(plan.get("sky", "fair"))
	for s in w.structures:
		if defs.get_def("structures", String(s.type)).has("burns") and not bool(plan.get("cold", false)):
			s["fuel"] = maxf(float(s.get("fuel", 0.0)), 24.0)
	var cw := Explore.cells_w(w.map)
	var ch := Explore.cells_h(w.map)
	var seen := PackedByteArray()
	seen.resize(cw * ch)
	seen.fill(255)
	w.entities[w.homestead].ai["seen"] = Explore.encode(seen, cw, ch)
	w.dreaming = {"night": "vision", "scene": String(plan.id), "seen": {}}
	return w


## The map grown by `top` rows above, `foot` below, and `side` columns either side, everything on it
## moved with it: the screen is taller than a scene's ground, and past the map's edge is black. The new
## ground is the edge's own, a little stirred along the edge (`_edge_char`) so a copied row of trees
## doesn't run on as stripes; water, reeds, rock, and built ground are copied straight, so a river runs
## on off the edge as it came.
static func _pad(plan: Dictionary, top: int, foot: int, side := 0) -> Dictionary:
	var p := plan.duplicate(true)
	var rows: Array = p.rows
	var w0: int = (rows[0] as String).length()
	var h0: int = rows.size()
	var out := []
	for y in h0 + top + foot:
		var r := ""
		for x in w0 + 2 * side:
			r += _edge_char(rows, x - side, y - top, w0, h0)
		out.append(r)
	p.rows = out
	var by := func(a) -> Array:
		var b: Array = (a as Array).duplicate()
		b[0] = int(b[0]) + side
		b[1] = int(b[1]) + top
		return b
	for k in ["watch", "area", "other_area"]:
		if p.has(k):
			p[k] = by.call(p[k])
	for list in ["structures", "animals", "crops"]:
		for it in p.get(list, []):
			it.pos = by.call(it.pos)
	for i in p.get("felled", []).size():
		p.felled[i] = by.call(p.felled[i])
	for pa in p.get("paths", []):
		for i in (pa[1] as Array).size():
			pa[1][i] = by.call(pa[1][i])
	for al in p.get("alight", []):
		al.structure = by.call(al.structure)
	for t in p.get("tiles", []):
		t[1] = int(t[1]) + side
		t[2] = int(t[2]) + top
	for f in p.folk:
		f.pos = by.call(f.pos)
		if f.has("bed"):
			f.bed = by.call(f.bed)
		for st in f.get("do", []):
			if st.has("x"):
				st.x = int(st.x) + side
			if st.has("y"):
				st.y = int(st.y) + top
			for k in ["raft", "structure", "at_tile"]:
				if st.get(k) is Array:
					st[k] = by.call(st[k])
	return p


const STIRRED := "Tb.,*"   # ground that may be stirred along a grown edge (trees, thicket, grass, meadow)

## The ground at (x, y) of a map grown past its `w0` x `h0` rows: inside, as it is; outside, the
## nearest edge tile's, stirred: a tile a hashed step along the edge, when both are stirrable ground.
static func _edge_char(rows: Array, x: int, y: int, w0: int, h0: int) -> String:
	var cx := clampi(x, 0, w0 - 1)
	var cy := clampi(y, 0, h0 - 1)
	var c := (rows[cy] as String)[cx]
	if cx == x and cy == y:
		return c
	var k := absi(hash([x, y, 77]))
	var jx := cx
	var jy := cy
	if cy != y:
		jx = clampi(cx + k % 7 - 3, 0, w0 - 1)
	if cx != x:
		jy = clampi(cy + (k / 7) % 5 - 2, 0, h0 - 1)
	var j := (rows[jy] as String)[jx]
	return j if STIRRED.contains(c) and STIRRED.contains(j) else c


## A step's names made ids: {"of": "Name"} -> the person's id.
static func _resolve(w, s: Dictionary, by_name: Dictionary) -> Dictionary:
	var out := s.duplicate(true)
	for k in ["of", "target", "from"]:
		if out.get(k) is String and by_name.has(String(out[k])):
			out[k] = int(by_name[String(out[k])].id)
	if out.get("raft") is Array:   # the boat standing at [x, y]
		var st = w.structure_at(Vector2i(int(out.raft[0]), int(out.raft[1])))
		out["raft"] = int(st.id) if st != null else -1
	if out.get("structure") is Array:   # 1.0: the building standing at [x, y] (one to set alight)
		var sb = w.structure_at(Vector2i(int(out.structure[0]), int(out.structure[1])))
		out["structure"] = int(sb.id) if sb != null else -1
	return out


static func _person(w, name: String):
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.name == name:
			return e
	return null


# --- what the folk do ----------------------------------------------------------------------------

## From AI.tick_begin, every minute for one of a scene's folk: the next of their steps once they're
## free and its minute (`at`, from the scene's start) has come, else their `keep` again whenever
## they're free. The AI leaves them be. Returns null (no think).
static func tick(world, defs, e):
	var v: Dictionary = e.ai[KEY]
	if e.action != null and String(e.action.get("type", "")) != "relax":
		return null
	var steps: Array = v.get("do", [])
	var i := int(v.get("i", 0))
	var since: int = (world.time - int(v.get("t0", world.time))) / 60
	if i < steps.size():
		var s: Dictionary = steps[i]
		if since < int(s.get("at", 0)):
			return null
		if String(s.get("type", "")) == "_sit" and not e.combat.is_empty():
			return null   # (1.5: a wolf back for one more go: nobody sits down to that)
		if String(s.get("type", "")) == "_sit" and int(v.get("again", 0)) < 4:   # 1.5: a walk dropped as the fight ended is finished before they sit (the wizard sat two tiles from the fire, and never cooked)
			for j in range(i - 1, -1, -1):
				if String(steps[j].get("type", "")) == "walk_to":
					if e.pos != Vector2i(int(steps[j].x), int(steps[j].y)):
						v["again"] = int(v.get("again", 0)) + 1
						_apply(world, defs, e, steps[j])
						return null
					break
		v["i"] = i + 1
		_apply(world, defs, e, s)
		return null
	var keep: Dictionary = v.get("keep", {})
	if not keep.is_empty() and e.action == null:
		_apply(world, defs, e, keep)
	return null


static func _apply(world, defs, e, s: Dictionary) -> String:
	var cmd := s.duplicate()
	cmd.erase("at")
	match String(cmd.get("type", "")):
		"":
			return ""
		"_seat":   # one of the crew aboard (they came for this: no asking)
			return Lazy.l("res://sim/systems/rafts.gd").seat(world, defs, e, world.entities.get(int(cmd.get("of", -1))), false)
		"_sit":   # 1.0: sat down where they are (drawn sitting: MapView; it changes nothing in the world)
			e.ai[SIT] = 1
			return ""
		"_stand":
			e.ai.erase(SIT)
			return ""
	cmd["who"] = e.id
	var why: String = Lazy.l("res://sim/core/commands.gd").apply(world, defs, cmd)
	if why != "" and OS.has_feature("editor") and OS.get_cmdline_user_args().has("--why"):
		print("  vision %s %s: %s" % [e.name, cmd, why])
	return why


# --- running one ----------------------------------------------------------------------------------

## The scene run on by `seconds` (a multiple of Sim.TICK), as the screen runs it a frame at a time
## and the checks a minute at a time: the world's own simulation; then the scene's player copy's
## steps (a bout's: the AI never thinks for a world's player, so theirs are taken here); then, the
## first time a fight is seen to be over, what comes after it (`_after_fight`).
static func advance(defs, sc: Dictionary, seconds: int) -> void:
	var w = sc.world
	if seconds > 0:
		Lazy.l("res://sim/sim.gd").run(w, defs, seconds)
	var pc = w.pc_entity()
	if pc != null and pc.alive and pc.ai.has(KEY):
		tick(w, defs, pc)
	if sc.has("fight") and not sc.has("over_at") and Lazy.l("res://sim/systems/arena.gd").over(w, defs) != "":
		sc["over_at"] = int(w.time)
		_after_fight(w, defs, sc)


## When the scene stops running and is held still (game time).
static func end_of(sc: Dictionary, t0: int) -> int:
	var end: int = t0 + int(sc.get("minutes", MINUTES)) * 60
	if sc.has("over_at"):
		end = mini(end, int(sc.over_at) + int(sc.get("after", FIGHT_AFTER)))
	return end


## The clock's pace at game time `now` of a scene begun at `t0`: a fight's until it's over, then the
## scene's after-pace; else the scene's, or (a plan's `rates`: [[minute, rate]...]) the last change due.
static func rate_of(sc: Dictionary, now := 0, t0 := 0) -> float:
	if sc.has("fight") and not sc.has("over_at"):
		return FIGHT_RATE
	if sc.has("over_at"):
		return float(sc.get("after_rate", RATE))
	var r := float(sc.get("rate", RATE))
	for ch in sc.get("rates", []):
		if (now - t0) / 60 >= int(ch[0]):
			r = float(ch[1])
	return r


## 1.0 (vision_scenes_more; the designer: "the wolf hunters build a campfire and sit down to cook their
## meat"): the wizard's pair, the pack seen off, lay out a campfire between them and build it, feed it,
## then sit and cook the meat they carry (the game's own place_plan, build, feed_fire, and cook_meat).
static func _after_fight(w, defs, sc: Dictionary) -> void:
	if String(sc.get("id", "")) == "shieldwall":
		_tend_the_hurt(w, defs, sc)
		return
	if String(sc.get("id", "")) != "wizard":
		return
	var pair := []
	for fid in w.arena.get("sides", {}).get("you", []):
		var e = w.entities.get(int(fid))
		if e != null and e.alive and e.pos != null:
			pair.append(e)
	if pair.size() < 2:
		return
	var Combat = Lazy.l("res://sim/systems/combat.gd")
	for fid in w.arena.get("sides", {}).get("foe", []):   # the pack that ran is let go (Combat.driven_off: it runs from people, and goes)
		var f = w.entities.get(int(fid))
		if f != null and f.alive:
			Combat.leave_combat(w, f)
			Combat.driven_off(f)
	for e in pair:   # (the wizard may still be after a wolf that ran: the fight is done with, and they let the pack go)
		Combat.leave_combat(w, e)
		e.stance["intent"] = "defensive"
		e.action = null
	var builder = pair[1] if pair[0].id == w.pc else pair[0]   # the friend lays it out
	var other = pair[0] if builder == pair[1] else pair[1]
	var cook0 := {"type": "work", "process": "cook_meat", "repeat": true}
	var lit = sc.get("fire_at")
	if lit is Array and w.structure_at(Vector2i(int(lit[0]), int(lit[1]))) != null:   # 1.3: back to the camp's own fire, fed, and the meat on
		var f := Vector2i(int(lit[0]), int(lit[1]))
		var s1 := _camp_spot(w, f, builder.pos)
		var s2 := _camp_spot(w, f, other.pos, s1)
		builder.ai[KEY] = {"i": 0, "keep": cook0.duplicate(), "t0": w.time, "do": [
				{"at": 0, "type": "walk_to", "x": s1.x, "y": s1.y},
				{"at": 1, "type": "feed_fire", "qty": 2},
				{"at": 1, "type": "_sit"},
				{"at": 1, "type": "work", "process": "cook_meat", "repeat": true}]}
		other.ai[KEY] = {"i": 0, "keep": cook0.duplicate(), "t0": w.time, "do": [
				{"at": 0, "type": "walk_to", "x": s2.x, "y": s2.y},
				{"at": 1, "type": "_sit"},
				{"at": 1, "type": "work", "process": "cook_meat", "repeat": true}]}
		sc["camp"] = f
		return
	var spot := _camp_spot(w, builder.pos, other.pos)
	var by := _camp_spot(w, spot, other.pos, builder.pos)
	var t := 0
	# the plan is laid out at once (so the other's hand on it never comes before it: either may be first to step)
	Lazy.l("res://sim/core/commands.gd").apply(w, defs, {"type": "place_plan", "who": builder.id, "structure": "campfire", "x": spot.x, "y": spot.y})
	# 1.2: cooking is also their `keep`, so one who sits down before the fire is fed tries again while
	# free (the player's copy steps once per frame the screen runs: at a fine pace its cook came while
	# the fire stood unfed, was refused, and it sat idle beside a lit fire for the rest of the scene)
	var cook := {"type": "work", "process": "cook_meat", "repeat": true}
	builder.ai[KEY] = {"i": 0, "keep": cook.duplicate(), "t0": w.time, "do": [
			{"at": t, "type": "build"},
			{"at": t + 2, "type": "feed_fire", "qty": 2},
			{"at": t + 2, "type": "_sit"},
			{"at": t + 2, "type": "work", "process": "cook_meat", "repeat": true}]}
	other.ai[KEY] = {"i": 0, "keep": cook.duplicate(), "t0": w.time, "do": [
			{"at": t, "type": "walk_to", "x": by.x, "y": by.y},
			{"at": t + 1, "type": "build"},
			{"at": t + 2, "type": "_sit"},
			{"at": t + 2, "type": "work", "process": "cook_meat", "repeat": true}]}
	sc["camp"] = spot


## An open tile for the camp (or a seat by it): from `a`, a step toward `b`, the first open one about it.
static func _camp_spot(w, a: Vector2i, b: Vector2i, not_at := Vector2i(-1, -1)) -> Vector2i:
	var d := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
	if d == Vector2i.ZERO:
		d = Vector2i(1, 0)
	for p in [a + d, a + Vector2i(d.x, 0), a + Vector2i(0, d.y), a + Vector2i(1, 0), a + Vector2i(-1, 0), a + Vector2i(0, 1), a + Vector2i(0, -1)]:
		if p != not_at and p != a and w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null:
			return p
	return a + Vector2i(1, 0)


# --- the fight -----------------------------------------------------------------------------------

## The wizard and their friend against a wolf pack: the Arena's bout (Arena.build) on a made-up
## pair, the wizard Protecting by magic (a ward on the friend as it opens, then wards on whoever the
## pack is on and bolts), the friend in front with spear and shield. The pack is matched to them at EVEN_WOLVES of an even fight, so it breaks.
const EVEN_WOLVES := 0.55
const AFTER_CAMP := 90 * 60    # 1.0: game seconds the pair's camp runs after the fight (the fire built, fed, and the meat cooking)
const CAMP_RATE := 280.0       # ...at this pace (a little quicker than a scene's: building and cooking, nobody walking far)
static func _wizard(defs, real, p_seed: int, utc: String) -> Dictionary:
	var rows := []
	for y in 12:
		rows.append(".".repeat(12))
	var src := {"meta": {"id": "vision_pair", "label": "A vision", "size": [12, 12], "spawn": [5, 5],
			"places": [{"id": "homestead", "label": "", "area": [2, 2, 8, 8]}], "structures": [],
			"people": [{"id": "brann", "name": "Brann", "age_years": 32, "pos": [6, 5], "bed": [6, 5], "colour": "#7a4a3a",
				"skills": {"melee": 6, "hunting": 3}, "traits": ["bold", "steady"], "attributes": {"strength": 14, "dexterity": 11},
				"kit": [{"item": "spear", "qty": 1}, {"item": "shield", "qty": 1}, {"item": "hide_cloak", "qty": 1}]}],
			"bonds": [{"type": "home", "a": "brann", "b": "homestead"}],
			"opinions": [{"from": "brann", "to": "pc", "value": 80}, {"from": "pc", "to": "brann", "value": 80}], "stores": [], "gates": []},
			"rows": PackedStringArray(rows)}
	var pair := World.new()
	pair._defs = defs
	pair.far = {"v": 1, "founded": 0, "places": [], "trader": {}, "due": {}}
	pair.found(defs, p_seed, utc, true, {"src": src, "pc": {"name": "Ysolde", "colour": "#4a3a8a", "hair": "20:1"}})
	var wiz = pair.pc_entity()
	wiz.attributes["willpower"] = 15
	wiz.skills["magic"] = 7.0
	for sp in ["ward", "firebolt"]:
		if not wiz.spells.has(sp):
			wiz.spells.append(sp)
	var friend = _person(pair, "Brann")
	var setup := {"ground": "field", "foe": "wolves", "side": [wiz.id, friend.id], "bout": 1, "even": {"wolves": EVEN_WOLVES},
			"stances": {wiz.id: {"intent": "protect", "method": "magic"}, friend.id: {"intent": "defensive", "method": "melee"}},
			"rows_more": BOUT_ROWS}
	var a = Lazy.l("res://sim/systems/arena.gd").build(pair, defs, setup)
	var w_copy = a.pc_entity()
	for fid in a.arena.get("sides", {}).get("you", []):   # the opening: the friend warded as the pack comes on
		var f = a.entities.get(int(fid))
		if f != null and f != w_copy:
			Lazy.l("res://sim/systems/magic.gd").cast(a, defs, w_copy, "ward", f)
		if f != null:   # 1.0: the meat they'll cook after, and the friend's firewood for the camp (as a kit is: through the ledger)
			for k in ([["raw_meat", 2]] if f == w_copy else [["raw_meat", 2], ["firewood", 3]]):
				f.inventory.append({"item": String(k[0]), "qty": int(k[1]), "spoil": 0.0})
				a.ledger_change(String(k[0]), int(k[1]))
	var sc := _fight_scene(a, "wizard")
	var fire_at := _wizard_camp(a, defs, w_copy.pos)   # 1.3 (vision_wizard_camp): a band camping in the woods
	if fire_at.x >= 0:
		sc["fire_at"] = [fire_at.x, fire_at.y]
	sc["after"] = AFTER_CAMP
	sc["after_rate"] = CAMP_RATE
	sc["minutes"] = 40 + AFTER_CAMP / 60
	return sc


## 1.3 (vision_wizard_camp; the designer, playtesting the dream: "no campfire is visible; add a lean-to
## and some trees off to the left, like a band camping in the woods fending off wolves"): the pair's camp
## behind them, on the side away from the pack: a campfire laid CAMP_BACK tiles behind the wizard, a
## lean-to beyond it, and woods from there on to the left (thinner nearest the camp). The fire is laid
## cold (CAMP_FUEL): a lit fire's warmth is a refuge wolves won't come into (Combat.tile_is_refuge), so a
## burning one would end the fight before it began; once the pack is seen off, the friend puts wood on
## it and it is lit (`_after_fight`). Where the fire stands, or (-1, -1) if it couldn't be laid. The
## ground is the bout's own; the pack still comes from the right.
const CAMP_BACK := 2
const CAMP_FUEL := 0.0
const WOODS_FROM := 5          # tiles left of the wizard the trees begin
const WOODS_ROWS := 9          # rows above and below the wizard the woods run
static func _wizard_camp(a, defs, at: Vector2i) -> Vector2i:
	if not defs.has("structures", "campfire"):
		return Vector2i(-1, -1)
	var fire := at + Vector2i(-CAMP_BACK, 0)
	if not a.map.walkable(fire) or a.structure_at(fire) != null:
		return Vector2i(-1, -1)
	var lean := at + Vector2i(-CAMP_BACK - 3, -2)   # (2 x 2, its foot beside the fire)
	var keep := {}
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			keep[fire + Vector2i(dx, dy)] = true
	if defs.has("structures", "lean_to"):
		for dy in range(-1, 3):
			for dx in range(-1, 3):
				keep[lean + Vector2i(dx, dy)] = true
	if defs.has("terrain", "forest"):
		for y in range(at.y - WOODS_ROWS, at.y + WOODS_ROWS + 1):
			for x in range(0, at.x - WOODS_FROM + 1):
				var p := Vector2i(x, y)
				if not a.map.in_bounds(p) or keep.has(p) or a.structure_at(p) != null:
					continue
				var k := (x * 37 + y * 101 + (x * y) % 13) % 100
				if k < (45 if x >= at.x - WOODS_FROM - 1 else 75):
					a.map.set_terrain(p, "forest")
	if defs.has("structures", "lean_to") and a.map.in_bounds(lean) and a.structure_at(lean) == null:
		a.add_structure(defs, "lean_to", lean, 0.0, false)
	a.add_structure(defs, "campfire", fire, CAMP_FUEL, false)
	a.index_structures(defs)
	return fire


## A bout's scene: the camera on both sides.
static func _fight_scene(a, id: String) -> Dictionary:
	var focus := []
	for which in ["you", "foe"]:
		for fid in a.arena.get("sides", {}).get(which, []):
			focus.append(int(fid))
	return {"world": a, "focus": focus, "caption": caption(id), "rate": -1.0, "minutes": 40, "id": id, "fight": true}


## A small world of its own folk for a bout to copy from (`Arena.build` reads a real world's people):
## the leader is its player, `people` its villagers.
static func _bout_world(defs, p_seed: int, utc: String, lead: Dictionary, people: Array) -> World:
	var n := 14
	var rows := []
	for y in n:
		rows.append(".".repeat(n))
	var bonds := []
	var opinions := []
	for p in people:
		bonds.append({"type": "home", "a": p.id, "b": "homestead"})
		opinions.append({"from": p.id, "to": "pc", "value": 80})
		opinions.append({"from": "pc", "to": p.id, "value": 80})
	var src := {"meta": {"id": "vision_bout", "label": "A vision", "size": [n, n], "spawn": [6, 6],
			"places": [{"id": "homestead", "label": "", "area": [2, 2, 10, 10]}], "structures": [],
			"people": people, "bonds": bonds, "opinions": opinions, "stores": [], "gates": []},
			"rows": PackedStringArray(rows)}
	var w := World.new()
	w._defs = defs
	w.far = {"v": 1, "founded": 0, "places": [], "trader": {}, "due": {}}
	w.found(defs, p_seed, utc, true, {"src": src, "pc": lead})
	return w


const EVEN_BAND := 0.8     # the bandits a little weaker than an even match: the wall holds (1.7: 0.7 left nobody hurt as often as not)
const CARAVAN_BOUT := 6    # 1.7: one bout for every world: the fight is fought out as any is, and this one leaves three of the wall hurt
const AFTER_TENDING := 55 * 60   # 1.7: game seconds the caravan's camp runs after the fight (its hurt seen to)
const TENDING_RATE := 200.0      # ...at this pace: each goes up to the hurt one at a time, to be followed
const MENDS_EACH := 3            # mendings one healer has in them (the spell's own price in rest: 30 of 100)
## A caravan's folk in a shield wall (Formations: shields at the front, the bold on the flanks,
## archers behind) before their camp, against a band of bandits; the leader is the scene's player copy.
## 1.7 (npe_vision_caravan; the designer: "after the fight, people could do some healing? ... maybe an
## oxcart or two and a campfire and tents so it's like a caravan defending itself against bandits"):
## the archers are its healers, knowing mending and medicine (`_tend_the_hurt`).
static func _shieldwall(defs, real, p_seed: int, utc: String, even := EVEN_BAND) -> Dictionary:
	var shield := [{"item": "spear", "qty": 1}, {"item": "shield", "qty": 1}, {"item": "hide_cloak", "qty": 1}]
	var bow := [{"item": "bow", "qty": 1}, {"item": "knife", "qty": 1}, {"item": "hide_cloak", "qty": 1}]
	var at := 0
	var folk := []
	for f in [["Halvard", shield, {"melee": 6}, {"strength": 13}], ["Sigrun", shield, {"melee": 5}, {"strength": 12}],
			["Bjorn", shield, {"melee": 6}, {"strength": 14}], ["Eira", bow, {"ranged": 6, "hunting": 4, "medicine": 5, "magic": 4}, {"dexterity": 13, "willpower": 13}],
			["Tove", bow, {"ranged": 5, "hunting": 3, "medicine": 4, "magic": 3}, {"dexterity": 12, "willpower": 13}]]:
		folk.append({"id": String(f[0]).to_lower(), "name": f[0], "age_years": 30 + at * 3, "pos": [4 + at, 6], "bed": [4 + at, 6],
				"colour": ["#7a4a3a", "#3a5a7a", "#5a6a3a", "#6a3a5a", "#7a6a3a"][at], "skills": f[2], "traits": ["steady", "caring"],
				"attributes": f[3], "kit": f[1]})
		at += 1
	var home := _bout_world(defs, p_seed, utc, {"name": "Ragna", "colour": "#8a5a2a", "hair": "20:1"}, folk)
	var lead = home.pc_entity()
	lead.skills["melee"] = 7.0
	lead.attributes["strength"] = 13
	for k in shield:   # (the leader's kit, through the ledger as a start kit is)
		lead.inventory.append({"item": String(k.item), "qty": int(k.qty), "spoil": 0.0})
		home.ledger_change(String(k.item), int(k.qty))
	var side := [lead.id]
	var stances := {lead.id: {"intent": "defensive", "method": "melee"}}
	for f in folk:
		var e = _person(home, String(f.name))
		if e == null:
			continue
		side.append(e.id)
		var shoots: bool = (f.kit as Array)[0].item == "bow"
		if shoots and defs.has("spells", "mend") and not e.spells.has("mend"):
			e.spells.append("mend")
		stances[e.id] = {"intent": "defensive", "method": "ranged" if shoots else "melee"}
	var setup := {"ground": "field", "foe": "band", "side": side, "bout": 1, "even": {"band": even},
			"stances": stances, "formation": "shield_wall", "rows_more": BOUT_ROWS}
	var a = Lazy.l("res://sim/systems/arena.gd").build(home, defs, setup)
	var sc := _fight_scene(a, "shieldwall")
	var fire := _caravan_camp(a, defs, a.pc_entity().pos)
	for id in a.entity_ids():   # (the camera takes in the camp too: its cows, in the shafts)
		if a.entities[id].kind == "animal":
			sc.focus.append(id)
	sc["fire_at"] = [fire.x, fire.y]
	sc["after"] = AFTER_TENDING
	sc["after_rate"] = TENDING_RATE
	sc["minutes"] = 40 + AFTER_TENDING / 60
	return sc


## 1.7 (npe_vision_caravan): the caravan's camp behind its wall, on the side away from the bandits: a
## campfire burning, tents about it, and the two oxcarts drawn up above and below, a cow in the shafts
## of each and goods in the hold, the one below on the road they came by. Where the fire stands.
const CAMP_TENTS := [[-3, -2], [-4, 0], [-3, 2]]
const CAMP_CARTS := [[-2, -5], [-2, 5]]
static func _caravan_camp(a, defs, at: Vector2i) -> Vector2i:
	var fire := at + Vector2i(-CAMP_BACK, 0)
	var road: int = at.y + int(CAMP_CARTS[1][1])
	_lay_paths(a, defs, [["earth_path", [[0, road], [a.map.width - 1, road]]]])
	a.add_structure(defs, "campfire", fire, 24.0, false)
	for t in CAMP_TENTS:
		a.add_structure(defs, "tent", at + Vector2i(int(t[0]), int(t[1])), 0.0, false)
	var Oxcarts = Lazy.l("res://sim/systems/oxcarts.gd")
	for c in CAMP_CARTS:
		var cart: Dictionary = a.add_structure(defs, Oxcarts.TYPE, at + Vector2i(int(c[0]), int(c[1])), 0.0, false)
		cart["face"] = [1, 0]
		for k in [["barley", 20], ["wool_cloak", 4]]:   # (through the ledger, as a kit is)
			cart.storage.append({"item": String(k[0]), "qty": int(k[1]), "spoil": 0.0})
			a.ledger_change(String(k[0]), int(k[1]))
		var cow = Lazy.l("res://sim/systems/animals.gd").spawn_at(a, defs, String(Oxcarts.cfg(defs).draws), Oxcarts.at(cart) + Vector2i(0, 1))
		if cow != null:
			cow.persistent = true
			cow.owner = a.homestead
			Oxcarts.hitch_now(a, cart, cow)
	a.index_structures(defs)
	return fire


## 1.7 (npe_vision_caravan): the bandits beaten, those still standing make off down the road; the
## caravan's hurt go back to the fire and sit, and its two healers go to them one at a time, the worst
## hurt first: a wound treated (Injuries.treat), then a mending (the spell, at its own price). Whoever
## is whole sits down with them.
static func _tend_the_hurt(w, defs, sc: Dictionary) -> void:
	var Arena = Lazy.l("res://sim/systems/arena.gd")
	var Combat = Lazy.l("res://sim/systems/combat.gd")
	w.arena["ended"] = Arena.over(w, defs)   # (so neither side is sent at the other again)
	for fid in w.arena.get("sides", {}).get("foe", []):
		var f = w.entities.get(int(fid))
		if f != null and f.alive and f.pos != null:
			Combat.leave_combat(w, f)
			f.action = null
			f.ai[KEY] = {"i": 0, "keep": {}, "t0": w.time, "do": [{"at": 0, "type": "walk_to", "x": w.map.width - 1, "y": f.pos.y}]}
	var hurt := []
	var healers := []
	var whole := []
	for fid in w.arena.get("sides", {}).get("you", []):
		var e = w.entities.get(int(fid))
		if e == null or not e.alive or e.pos == null:
			continue
		Combat.leave_combat(w, e)
		e.stance["intent"] = "defensive"
		e.action = null
		if e.spells.has("mend"):
			healers.append(e)
		elif int(e.hp) < int(e.hp_max) or not e.injuries.is_empty():
			hurt.append(e)
		else:
			whole.append(e)
	var lost := func(e) -> int: return int(e.hp_max) - int(e.hp) + 4 * e.injuries.size()
	hurt.sort_custom(func(p, q): return lost.call(p) > lost.call(q) or (lost.call(p) == lost.call(q) and p.id < q.id))
	var fire := Vector2i(int(sc.fire_at[0]), int(sc.fire_at[1]))
	var seats := _seats(w, fire)
	var settled := 1   # minutes until the last of the hurt has sat down
	var seat_of := {}
	for e in hurt + whole:
		if seats.is_empty():
			break
		var seat: Vector2i = seats.pop_front()
		seat_of[e.id] = seat
		var do := [{"at": 0, "type": "walk_to", "x": seat.x, "y": seat.y}]
		if hurt.has(e):
			settled = maxi(settled, 2 + absi(seat.x - e.pos.x) + absi(seat.y - e.pos.y))
		do.append({"at": 1, "type": "_sit"})
		e.ai[KEY] = {"i": 0, "keep": {}, "t0": w.time, "do": do}
	var rounds := {}
	for h in healers:
		rounds[h.id] = []
		if int(h.hp) < int(h.hp_max) or not h.injuries.is_empty():
			rounds[h.id].append({"at": 0, "type": "cast", "spell": "mend", "target": h.id})
	for i in hurt.size():
		if healers.is_empty():
			break
		var h = healers[i % healers.size()]
		var do: Array = rounds[h.id]
		var p = hurt[i]
		var seat: Vector2i = seat_of.get(p.id, p.pos)
		var by := _camp_spot(w, seat, h.pos, fire)
		do.append({"at": settled, "type": "walk_to", "x": by.x, "y": by.y})
		if not p.injuries.is_empty():
			do.append({"at": settled, "type": "treat", "target": p.id})
		if do.filter(func(s): return String(s.type) == "cast").size() < MENDS_EACH:
			do.append({"at": settled, "type": "cast", "spell": "mend", "target": p.id})
	for h in healers:
		h.ai[KEY] = {"i": 0, "keep": {}, "t0": w.time, "do": rounds[h.id]}
	sc["camp"] = fire


## The open tiles to sit on about a fire, the nearest first: beside it, then a step further out.
static func _seats(w, fire: Vector2i) -> Array:
	var out := []
	for d in [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, -1], [1, -1], [-1, 1], [2, 0], [0, 2], [0, -2]]:
		var p := fire + Vector2i(int(d[0]), int(d[1]))
		if w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null:
			out.append(p)
	return out


# --- the maps ------------------------------------------------------------------------------------

## A map of w x h (W x H unless said) from a few strokes: `fill` everywhere, then each [char, x0, y0, x1, y1] rect, then
## each [char, cx, cy, r] disc (r in tiles), in order.
static func _draw(fill: String, rects: Array, discs := [], h := H, w := W) -> Array:
	var g := []
	for y in h:
		var row := []
		for x in w:
			row.append(fill)
		g.append(row)
	for r in rects:
		for y in range(maxi(0, int(r[2])), mini(h, int(r[4]) + 1)):
			for x in range(maxi(0, int(r[1])), mini(w, int(r[3]) + 1)):
				g[y][x] = String(r[0])
	for d in discs:
		var rr := float(d[3])
		for y in h:
			for x in w:
				if Vector2(x - float(d[1]), (y - float(d[2])) * 1.2).length() <= rr:
					g[y][x] = String(d[0])
	var out := []
	for row in g:
		out.append("".join(row))
	return out


## 1.1 (vision_village_mockups): a scene's laid paths, [[kind, [[x, y], ...]], ...]: each a line
## through its points, straight runs between them (along a row, then a column), laid as the game lays
## a path (Paths.set_kind): a forest path in the hunters' woods, stone in the smiths' town.
static func _lay_paths(w, defs, paths: Array) -> void:
	if paths.is_empty():
		return
	var Paths = Lazy.l("res://sim/systems/paths.gd")
	for pa in paths:
		var kind := String(pa[0])
		if not defs.has("paths", kind):
			continue
		var pts: Array = pa[1]
		for i in range(1, pts.size()):
			var a := Vector2i(int(pts[i - 1][0]), int(pts[i - 1][1]))
			var b := Vector2i(int(pts[i][0]), int(pts[i][1]))
			var at := a
			var tiles := [a]
			while at.x != b.x:
				at.x += signi(b.x - at.x)
				tiles.append(at)
			while at.y != b.y:
				at.y += signi(b.y - at.y)
				tiles.append(at)
			for t in tiles:
				if w.map.in_bounds(t) and w.map.walkable(t) and w.structure_at(t) == null:
					Paths.set_kind(w, defs, t, kind)


## `rows` with each [char, x0, y0, x1, y1] rect painted over them (inclusive), in order: ground cleared
## for buildings and paths after a scatter.
static func _paint(rows: Array, rects: Array) -> Array:
	var g := []
	for r in rows:
		g.append((r as String).split(""))
	for r in rects:
		for y in range(maxi(0, int(r[2])), mini(g.size(), int(r[4]) + 1)):
			for x in range(maxi(0, int(r[1])), mini((g[y] as PackedStringArray).size(), int(r[3]) + 1)):
				g[y][x] = String(r[0])
	var out := []
	for row in g:
		out.append("".join(row))
	return out


## 1.1 (vision_village_mockups): a village's ground made ready for it: under every building (not
## walls, gates, boats, bridges, or the quarry, which stand on their own ground) and along every path,
## `ground`: the scatter's trees and bushes cleared where a building or a way goes.
const ON_OWN_GROUND := ["palisade", "palisade_ns", "wooden_gate", "stone_wall", "stone_wall_ns", "stone_gate", "stone_turret", "coracle", "raft",
		"longship", "timber_bridge", "stone_bridge", "quarry"]

static func _settle(defs, rows: Array, st: Array, paths: Array, ground: String) -> Array:
	var clear := []
	for o in st:
		if String(o.type) in ON_OWN_GROUND:
			continue
		var fp: Array = defs.get_def("structures", String(o.type)).get("footprint", [1, 1])
		clear.append([ground, int(o.pos[0]), int(o.pos[1]), int(o.pos[0]) + int(fp[0]) - 1, int(o.pos[1]) + int(fp[1]) - 1])
	for pa in paths:
		var pts: Array = pa[1]
		for k in range(1, pts.size()):
			clear.append([ground, mini(int(pts[k - 1][0]), int(pts[k][0])), mini(int(pts[k - 1][1]), int(pts[k][1])),
					maxi(int(pts[k - 1][0]), int(pts[k][0])), maxi(int(pts[k - 1][1]), int(pts[k][1]))])
	return _paint(rows, clear)


## A dash of `ch` over a map's rows at hashed tiles of `on` (a share of them), for a less even look.
static func _scatter(rows: Array, ch: String, on: String, share: float, salt: int) -> Array:
	var out := []
	for y in rows.size():
		var s: String = rows[y]
		var r := ""
		for x in s.length():
			var c := s[x]
			if c == on and float(absi(hash([x, y, salt])) % 1000) / 1000.0 < share:
				c = ch
			r += c
		out.append(r)
	return out


static func _folk_of(kind: Dictionary, i: int) -> Dictionary:
	var peoples: Dictionary = kind.get("peoples", {})
	var ids: Array = peoples.keys()
	ids.sort_custom(func(a, b): return float(peoples[a]) > float(peoples[b]) or (float(peoples[a]) == float(peoples[b]) and String(a) < String(b)))
	var f := {"skills": kind.get("skills", {}).duplicate(), "traits": kind.get("traits", ["steady", "lazy"]).duplicate(),
			"kit": kind.get("kit", []).duplicate(true), "attributes": kind.get("attributes", {}).duplicate()}
	if not ids.is_empty():
		f["people"] = String(ids[i % mini(ids.size(), 2)])
	if kind.has("spells"):
		f["spells"] = kind.spells.duplicate()
	return f


## Each scene laid out: {id, rows, area, place, watch (where the onlooker stands), structures,
## stores, folk [{name, pos, skills, kit, do [steps], keep, watch, frame, home_place, ...}], animals,
## crops, felled; 1.0: other_area (a second village, OTHER_PLACES), rate, minutes}. A folk's `watch`
## false keeps the camera from following them (the far village's own, in a scene that travels);
## `frame` (as `watch` unless said) whether the opening view is fitted to take them in.
## 1.0 (vision_villages_flavour; the designer: "The dream's vision villages fleshed out past two huts,
## each keeping its theme, taking inspiration from the designer's own villages (Hearthfold, a stone
## township; Ithevael, a trade village in the forest; Isolation, a hunter-gatherer oaksung fort)"):
## every village has three homes or more and the buildings of its trade; the smiths' is a stone town
## (Hearthfold), the traders' market lies in the woods (Ithevael), the hunters' is a walled fort in the
## deep woods with oak-grown lamps and an oaksinger at work (Isolation).
const LIT_AGO := 33    # 1.7: game minutes the first house of the longships' has smouldered as its scene opens (a fire catches at some forty)

static func _plan(defs, id: String) -> Dictionary:
	var kind := _kind(defs, id)
	match id:
		"longships":
			# 1.0 (vision_scenes_more: "raiders land on the far shore in longboats and set a village
			# burning"): Skerwick's band crosses the water to Hollowby, its folk run for the trees, and
			# the raiders put its houses to the torch (Burning.set_alight, the game's own fire).
			# 1.7 (npe_vision_fire_soon): the first longship is over already and its crew ashore, a house
			# smouldering since (`alight`), so it bursts into flame some three seconds in; the second
			# puts out as the scene opens, across a narrower water, and its crew lights the next
			var rows := _draw(".", [["T", 0, 0, 25, 1], ["_", 6, 4, 19, 8], ["r", 0, 11, 25, 11], ["~", 0, 12, 25, 18], ["r", 0, 19, 25, 19],
					["_", 5, 22, 20, 30], ["T", 0, 33, 25, 34]], [], 35)
			rows = _scatter(rows, "T", ".", 0.05, 1)
			var band := []
			var names := [["Hrefna", "#7a3a3a"], ["Sigrun", "#3a5a7a"], ["Torvi", "#6a6a3a"], ["Egil", "#5a3a6a"], ["Ulf", "#3a6a4a"], ["Asa", "#7a5a2a"]]
			var at := [[7, 22], [10, 23], [12, 21], [16, 10], [15, 10], [17, 10]]
			for i in 6:
				var kit := [{"item": "spear", "qty": 1}, {"item": "shield", "qty": 1}]
				if i != 5:
					kit.append({"item": "torch", "qty": 1})
				band.append({"name": names[i][0], "colour": names[i][1], "pos": at[i], "skills": {"construction": 5, "melee": 4, "hunting": 3},
						"traits": ["bold", "curious"], "kit": kit, "age": 24 + i * 3})
			# ashore already: one has fired the first house, one fires the next, one goes on to the store
			band[0]["do"] = [{"at": 3, "type": "walk_to", "x": 10, "y": 26}]
			band[1]["do"] = [{"at": 3, "type": "walk_to", "x": 10, "y": 27}, {"at": 4, "type": "set_alight", "structure": [11, 27]}]
			band[2]["do"] = [{"at": 0, "type": "set_alight", "structure": [11, 22]}, {"at": 2, "type": "walk_to", "x": 14, "y": 21}]
			# the second crew: aboard, seated, across to the far reeds, and off; then the house by the shore
			band[3]["do"] = [{"at": 0, "type": "board", "raft": [16, 11]}, {"at": 1, "type": "_seat", "of": "Ulf"}, {"at": 1, "type": "_seat", "of": "Asa"},
					{"at": 2, "type": "walk_to", "x": 16, "y": 19}, {"at": 3, "type": "leave_raft"},
					{"at": 4, "type": "walk_to", "x": 17, "y": 22}, {"at": 5, "type": "set_alight", "structure": [16, 23]}]
			band[4]["do"] = [{"at": 7, "type": "walk_to", "x": 15, "y": 24}]
			band[5]["do"] = [{"at": 7, "type": "walk_to", "x": 15, "y": 27}]
			var folk := band
			for v in [["Brin", [8, 26], [3, 34], "#5a5a3a"], ["Maddy", [14, 26], [12, 34], "#6a4a5a"], ["Oswin", [10, 29], [21, 34], "#4a5a6a"]]:
				folk.append({"name": v[0], "pos": v[1], "colour": v[3], "home_place": "other", "watch": false, "skills": {"farming": 4},
						"do": [{"at": 1, "type": "walk_to", "x": v[2][0], "y": v[2][1]}], "keep": {}})
			return {"id": id, "rows": rows, "area": [6, 4, 14, 5], "other_area": [5, 22, 16, 9], "place": "", "watch": [1, 3],
					"rate": 150.0, "rates": [[24, 320.0]], "minutes": 85,   # (quicker once the fires are set: the raiders stand and watch them catch)
					"alight": [{"by": "Hrefna", "structure": [6, 23], "ago": LIT_AGO}],
					"structures": [{"type": "hut", "pos": [7, 4]}, {"type": "hut", "pos": [11, 4]}, {"type": "hut", "pos": [15, 4]}, {"type": "drying_rack", "pos": [8, 8]},
						{"type": "longship", "pos": [9, 19]}, {"type": "longship", "pos": [16, 11]},
						{"type": "hut", "pos": [6, 23]}, {"type": "hut", "pos": [11, 22]}, {"type": "hut", "pos": [16, 23]}, {"type": "storehouse", "pos": [11, 27]},
						{"type": "field", "pos": [6, 28]}, {"type": "pen", "pos": [16, 28]}, {"type": "drying_rack", "pos": [8, 27]}],
					"animals": [{"kind": "goat", "pos": [17, 29]}, {"kind": "goat", "pos": [16, 29]}],
					"folk": folk}
		"oaksong":
			# 1.1 (vision4_livelier; the designer: "Vision 4 is a bit boring. I'll let you figure that one
			# out"): the singing grove at dusk. Four oaksingers at their songs in a glade: one sings a
			# felled stump green, one sings a lantern-staff out of a living oak and another bark armour out
			# of a second, and the youngest goes down the forest path waking the dark glow-lanterns one by
			# one as the light goes, deer and rabbits grazing the glade, fireflies over the meadow
			var rows := _draw("T", [], [["f", 12, 11, 8.0], [",", 12, 12, 3.5]], 24)
			rows = _scatter(rows, "b", "T", 0.08, 21)
			rows = _scatter(rows, "T", "f", 0.07, 22)
			rows = _scatter(rows, "b", "f", 0.06, 23)
			var lamps := [[5, 15], [7, 11], [13, 11], [19, 11], [17, 7]]
			var paths := [["forest_path", [[0, 16], [6, 16], [6, 12], [18, 12], [18, 6], [25, 6]]]]
			var clear := [["f", 0, 16, 6, 16], ["f", 6, 12, 18, 12], ["f", 18, 6, 18, 12], ["f", 18, 6, 25, 6], ["f", 11, 8, 11, 8],
					["f", 16, 9, 16, 9], ["f", 8, 14, 8, 14], ["T", 10, 8, 10, 8], ["T", 16, 8, 16, 8], ["T", 8, 15, 8, 15]]
			var st := [{"type": "cairn", "pos": [14, 9]}]   # 1.1 (vision_grove_night: "add a cairn and show it at nighttime"): the grove's old cairn, by the oaks being sung
			clear.append(["f", 14, 9, 14, 9])
			for l in lamps:
				st.append({"type": "glow_lantern", "pos": l})
				clear.append(["f", int(l[0]), int(l[1]), int(l[0]), int(l[1])])
			rows = _paint(rows, clear)
			var wake := []
			var t := 1
			for w0 in [[5, 16], [7, 12], [13, 12], [19, 12], [18, 7]]:
				wake.append({"at": t, "type": "walk_to", "x": w0[0], "y": w0[1]})
				wake.append({"at": t, "type": "work", "process": "wake_lantern", "repeat": false})
				t += 2
			return {"id": id, "rows": rows, "area": [25, 0, 1, 1], "place": "", "watch": [0, 23], "felled": [[10, 8]], "minutes": 60,
					"hour": 23.0, "cold": true, "structures": st, "paths": paths,   # (1.1: night, the glow-lanterns the only light)
					"folk": [
						{"name": "Ithil", "people": "elf", "pos": [11, 8], "colour": "#4a7a3a", "skills": {"oaksinging": 6, "foraging": 4}, "age": 70,
							"do": [{"at": 1, "type": "work", "process": "sing_stump", "repeat": false}], "keep": {}},
						{"name": "Saelin", "people": "elf", "pos": [16, 9], "colour": "#3a6a5a", "skills": {"oaksinging": 4, "foraging": 5}, "age": 40,
							"do": [{"at": 3, "type": "work", "process": "sing_lantern_staff", "repeat": false}], "keep": {}},
						{"name": "Caelir", "people": "elf", "pos": [8, 14], "colour": "#5a6a2a", "skills": {"oaksinging": 5, "hunting": 4}, "age": 55,
							"do": [{"at": 2, "type": "work", "process": "sing_bark_armour", "repeat": false}], "keep": {}},
						{"name": "Nimue", "people": "elf", "pos": [3, 16], "colour": "#3a5a6a", "skills": {"oaksinging": 2, "foraging": 3}, "age": 19,
							"do": wake, "keep": {}},
					],
					"animals": [{"kind": "deer", "pos": [14, 15], "kept": false}, {"kind": "rabbit", "pos": [11, 13], "kept": false},
						{"kind": "rabbit", "pos": [10, 12], "kept": false}]}
		"explorer":
			# 1.7 (npe_vision_winter; the designer: "Make vision 5 in winter and make sure the character is
			# dressed warmly, and make it snowing")
			var rows := _draw(".", [["T", 0, 0, 3, 19], ["T", 22, 0, 25, 19]], [[",", 8, 14, 4.0]])
			rows = _scatter(rows, "T", ".", 0.06, 3)
			rows = _scatter(rows, "b", "T", 0.1, 4)
			var r: Array = rows
			for y in range(6, 13):   # clear ground about the camp and the ruin
				var s: String = r[y]
				r[y] = s.substr(0, 7) + ".".repeat(12) + s.substr(19)
			return {"id": id, "rows": r, "area": [25, 0, 1, 1], "place": "", "watch": [0, 19], "season": 3, "sky": "snow",
					"structures": [{"type": "ruin", "pos": [14, 7]}, {"type": "tent", "pos": [9, 9]}, {"type": "campfire", "pos": [11, 10]}],
					"folk": [{"name": "Fenna", "pos": [11, 9], "colour": "#6a5a3a", "skills": {"foraging": 5, "hunting": 4, "cooking": 3}, "home": false,
						"traits": ["curious", "bold"], "kit": [{"item": "raw_meat", "qty": 2}, {"item": "lined_cloak", "qty": 1}, {"item": "quilted_jerkin", "qty": 1},
							{"item": "fur_hood", "qty": 1}, {"item": "hide_gloves", "qty": 1}, {"item": "hide_boots", "qty": 1}, {"item": "sling", "qty": 1}],
						"do": [{"at": 2, "type": "work", "process": "cook_meat", "repeat": false}, {"at": 14, "type": "walk_to", "x": 13, "y": 9},
							{"at": 18, "type": "work", "process": "search_ruin", "repeat": false}], "keep": {}}],
					"animals": [{"kind": "dog", "pos": [10, 9], "with": "Fenna", "kept": false, "name": "Burr"}]}
		"traders":
			# 1.0 (vision_scenes_more: "traders land coracles at another village and trade at a
			# market"; vision_villages_flavour: Ithevael, a trade village in the forest): Saltmere on the
			# river, its traders paddling down to Fernhollow's market in the woods (Trade.offer at a stall)
			var rows := _draw(".", [["T", 0, 20, 27, 45], ["r", 10, 0, 10, 45], ["~", 11, 0, 13, 45], ["r", 14, 0, 14, 45], [",", 15, 0, 27, 12],
					["f", 15, 25, 27, 41]], [], 46, 28)
			# 1.1 (vision_village_mockups): Saltmere a river village of lanes, a quay of coracles, a green
			# of stalls; Fernhollow's market a forest-floor clearing under lanterns, forest paths to its huts
			rows = _scatter(rows, "T", ".", 0.07, 9)
			rows = _scatter(rows, "T", "f", 0.08, 10)
			var f0 := _folk_of(kind, 0)
			var f1 := _folk_of(kind, 1)
			var f2 := _folk_of(kind, 2)
			for f in [f0, f1]:
				f["kit"] = (f.kit as Array) + [{"item": "wool_cloak", "qty": 2}, {"item": "barley", "qty": 6}]
			f0.merge({"name": "Aldo", "pos": [9, 6], "colour": "#7a6a2a", "do": [{"at": 1, "type": "board", "raft": [10, 6]}, {"at": 2, "type": "walk_to", "x": 15, "y": 30},
					{"at": 3, "type": "leave_raft"}, {"at": 3, "type": "walk_to", "x": 18, "y": 31},
					{"at": 4, "type": "trade", "of": "Ysmay", "give": {"wool_cloak": 1}, "take": {"rabbit_pelt": 2}}]})
			f1.merge({"name": "Merrin", "pos": [9, 10], "colour": "#2a5a7a", "do": [{"at": 2, "type": "board", "raft": [10, 10]}, {"at": 3, "type": "walk_to", "x": 15, "y": 34},
					{"at": 4, "type": "leave_raft"}, {"at": 4, "type": "walk_to", "x": 18, "y": 35},
					{"at": 5, "type": "trade", "of": "Cael", "give": {"wool_cloak": 1}, "take": {"hide": 2}}]})
			f2.merge({"name": "Tamsa", "pos": [6, 9], "colour": "#6a3a5a", "watch": false, "frame": true})
			var k0 := _folk_of(kind, 4)
			var k1 := _folk_of(kind, 5)
			for k in [k0, k1]:
				k["people"] = "elf"
				k["kit"] = (k.kit as Array) + [{"item": "dried_meat", "qty": 6}, {"item": "hide", "qty": 3}, {"item": "rabbit_pelt", "qty": 4}]
			k0.merge({"name": "Ysmay", "pos": [19, 30], "colour": "#3a6a4a", "home_place": "other", "watch": false})
			k1.merge({"name": "Cael", "pos": [19, 34], "colour": "#5a4a6a", "home_place": "other", "watch": false})
			var st := [{"type": "hut", "pos": [2, 2]}, {"type": "hut", "pos": [6, 2]}, {"type": "hut", "pos": [2, 12]}, {"type": "storehouse", "pos": [1, 7]},
					{"type": "market_stall", "pos": [6, 8]}, {"type": "market_stall", "pos": [6, 11]}, {"type": "drying_rack", "pos": [6, 14]}, {"type": "well", "pos": [8, 13]},
					{"type": "coracle", "pos": [10, 6]}, {"type": "coracle", "pos": [10, 10]}, {"type": "coracle", "pos": [10, 14]},
					{"type": "standing_torch", "pos": [5, 6]}, {"type": "standing_torch", "pos": [9, 8]}, {"type": "standing_torch", "pos": [5, 16]},
					{"type": "market_stall", "pos": [17, 30]}, {"type": "market_stall", "pos": [17, 34]}, {"type": "hut", "pos": [21, 26]}, {"type": "hut", "pos": [24, 31]},
					{"type": "hut", "pos": [21, 38]}, {"type": "glow_lantern", "pos": [20, 32]}, {"type": "glow_lantern", "pos": [16, 27]}, {"type": "glow_lantern", "pos": [16, 37]},
					{"type": "glow_lantern", "pos": [23, 29]}, {"type": "well", "pos": [20, 36]}]
			var paths := [["earth_path", [[1, 6], [9, 6]]], ["earth_path", [[1, 10], [9, 10]]], ["earth_path", [[5, 1], [5, 17]]], ["earth_path", [[5, 15], [9, 15]]],
					["earth_path", [[3, 5], [3, 6]]], ["earth_path", [[7, 5], [7, 6]]], ["earth_path", [[3, 11], [3, 10]]],
					["forest_path", [[15, 32], [22, 32], [22, 25]]], ["forest_path", [[22, 32], [22, 45]]], ["forest_path", [[22, 30], [25, 30]]],
					["forest_path", [[15, 30], [16, 30]]], ["forest_path", [[15, 34], [16, 34]]]]
			rows = _settle(defs, rows, st.slice(0, 14), paths.slice(0, 7), ".")
			rows = _settle(defs, rows, st.slice(14), paths.slice(7), "f")
			rows = _paint(rows, [["f", 17, 31, 19, 33], ["f", 17, 35, 19, 35], ["f", 15, 29, 19, 29]])
			return {"id": id, "rows": rows, "area": [1, 2, 9, 15], "other_area": [16, 26, 9, 14], "place": "", "watch": [26, 2], "minutes": 45,
					"structures": st, "paths": paths, "folk": [f0, f1, f2, k0, k1]}
		"hunters":
			# 1.1 (vision7_forest_floor, vision_village_mockups; the designer, on Isolation: "Forest paths,
			# nestled in the trees, not too many fields, no cut down trees, not too many stone buildings,
			# lots of sung glow lanterns instead of torches... lots of trees for hunting and lots of bushes
			# for gathering, and a palisade to protect the food source"): Ashenholt inside its palisade on
			# forest floor among standing trees and bushes, forest paths gate to gate and door to door, the
			# lodge at its heart, glow-lanterns along the ways, snares and berry thickets out in the woods
			var rows := _draw("T", [["f", 4, 5, 20, 22], [",", 6, 25, 11, 28]], [], 30)
			rows = _scatter(rows, "b", "T", 0.10, 5)
			rows = _scatter(rows, "T", "f", 0.10, 6)
			rows = _scatter(rows, "b", "f", 0.08, 7)
			var st := [{"type": "storehouse", "pos": [13, 6]}, {"type": "hut", "pos": [5, 6]}, {"type": "hut", "pos": [17, 6]},
					{"type": "hut", "pos": [5, 16]}, {"type": "hut", "pos": [16, 18]}, {"type": "root_cellar", "pos": [8, 7]},
					{"type": "smokehouse", "pos": [4, 10]}, {"type": "campfire", "pos": [10, 14]}, {"type": "archery_butts", "pos": [17, 15]},
					{"type": "drying_rack", "pos": [9, 19]}, {"type": "drying_rack", "pos": [9, 21]}, {"type": "well", "pos": [14, 20]},
					{"type": "god_shrine", "pos": [19, 22]},
					{"type": "glow_lantern", "pos": [11, 5]}, {"type": "glow_lantern", "pos": [11, 11]}, {"type": "glow_lantern", "pos": [13, 16]},
					{"type": "glow_lantern", "pos": [7, 13]}, {"type": "glow_lantern", "pos": [19, 11]}, {"type": "glow_lantern", "pos": [11, 3]},
					{"type": "glow_lantern", "pos": [13, 3]}, {"type": "glow_lantern", "pos": [11, 24]}, {"type": "glow_lantern", "pos": [13, 24]},
					{"type": "snare_trap", "pos": [1, 12]}, {"type": "snare_trap", "pos": [24, 17]}, {"type": "snare_trap", "pos": [8, 26]},
					{"type": "snare_trap", "pos": [18, 27]}]
			for y in [4, 23]:   # the palisade: north and south walls, each with its gate
				for x in [3, 6, 9, 13, 16, 19]:
					st.append({"type": "palisade", "pos": [x, y]})
				st.append({"type": "wooden_gate", "pos": [12, y]})
			for x in [3, 21]:
				for y in [5, 8, 11, 14, 17, 20]:
					st.append({"type": "palisade_ns", "pos": [x, y]})
			var paths := [["forest_path", [[12, 0], [12, 29]]], ["forest_path", [[6, 12], [18, 12]]],
					["forest_path", [[6, 9], [6, 15]]], ["forest_path", [[18, 9], [18, 12]]], ["forest_path", [[17, 13], [17, 17]]],
					["forest_path", [[12, 17], [10, 17], [10, 18]]], ["forest_path", [[12, 25], [9, 25], [9, 27]]]]
			# the ground under the buildings and along the paths is clear (a building on a tree looks felled)
			var clear := [["f", 12, 0, 12, 29], ["f", 6, 12, 18, 12], ["f", 6, 9, 6, 15], ["f", 18, 9, 18, 12], ["f", 17, 13, 17, 17],
					["f", 10, 17, 12, 18], [",", 9, 25, 12, 27], [".", 3, 4, 21, 4], [".", 3, 23, 21, 23], [".", 3, 5, 3, 22], [".", 21, 5, 21, 22],
					["f", 11, 2, 13, 3], ["f", 11, 24, 13, 24]]
			for o in st:
				var fp: Array = defs.get_def("structures", String(o.type)).get("footprint", [1, 1])
				if String(o.type) in ["palisade", "palisade_ns", "wooden_gate"]:
					continue
				clear.append(["f", int(o.pos[0]), int(o.pos[1]), int(o.pos[0]) + int(fp[0]) - 1, int(o.pos[1]) + int(fp[1]) - 1])
			clear.append(["T", 8, 10, 8, 10])   # the stump the oaksinger sings green
			rows = _paint(rows, clear)
			var f0 := _folk_of(kind, 0)
			var f1 := _folk_of(kind, 1)
			var f2 := _folk_of(kind, 2)
			var f3 := _folk_of(kind, 0)
			f0.merge({"name": "Faelen", "pos": [17, 14], "colour": "#3a6a3a", "do": [{"at": 2, "type": "work", "process": "shoot_at_butts", "repeat": true}]})
			f1.merge({"name": "Rowan", "pos": [12, 13], "colour": "#5a4a2a", "do": [{"at": 1, "type": "walk_to", "x": 13, "y": 26},
					{"at": 3, "type": "work", "process": "hunt_small_game", "repeat": true}]})
			f2.merge({"name": "Lirel", "pos": [11, 19], "colour": "#4a5a3a", "do": [{"at": 4, "type": "work", "process": "dry_meat", "repeat": true}]})
			f2["kit"] = (f2.kit as Array) + [{"item": "raw_meat", "qty": 8}]
			f3.merge({"name": "Ithrel", "pos": [9, 10], "colour": "#2a5a4a", "age": 80, "do": [{"at": 2, "type": "work", "process": "sing_stump", "repeat": false}], "keep": {}})
			f3["skills"] = (f3.skills as Dictionary).merged({"oaksinging": 6})
			return {"id": id, "rows": rows, "area": [4, 5, 17, 18], "place": "", "watch": [24, 28], "felled": [[8, 10]], "minutes": 45,
					"structures": st, "paths": paths, "folk": [f0, f1, f2, f3],
					"animals": [{"kind": "dog", "pos": [13, 14], "with": "Rowan", "kept": false, "name": "Ash"}]}
		"smiths":
			# 1.1 (vision8_stone, vision_village_mockups; the designer: "add some more stone buildings, maybe
			# a stone watchtower and a stone storehouse, and some stone paths"): Stonebarrow, a stone town on
			# grass below its hill (not a square of dirt), paved streets between rows of stone houses, the
			# stone store and granary, the forge and workshop on the high street, a stone watchtower at the
			# town's edge, forged lanterns along the ways, the quarry and the ore at the hill's foot
			var rows := _draw(".", [["^", 0, 0, 25, 3]], [["^", 4, 4, 3.0], ["^", 21, 4, 3.0], [",", 2, 25, 6.0], [",", 23, 18, 4.0]], 28)
			rows = _scatter(rows, "T", ",", 0.10, 11)
			var st := [{"type": "quarry", "pos": [13, 4]}, {"type": "forge", "pos": [14, 13]}, {"type": "workshop", "pos": [17, 13]},
					{"type": "stone_house", "pos": [4, 8]}, {"type": "stone_house", "pos": [8, 8]}, {"type": "stone_house", "pos": [15, 8]},
					{"type": "stone_house", "pos": [19, 8]}, {"type": "stone_house", "pos": [15, 17]}, {"type": "stone_house", "pos": [19, 17]},
					{"type": "stone_house", "pos": [8, 21]}, {"type": "stone_house", "pos": [15, 21]},
					{"type": "stone_storehouse", "pos": [4, 13]}, {"type": "stone_granary", "pos": [4, 17]}, {"type": "stone_watchtower", "pos": [20, 22]},
					{"type": "stone_watchtower", "pos": [4, 23]},   # 1.1 (vision_stonebarrow_tower: "bottom left so it doesn't obscure anything")
					{"type": "smelter", "pos": [8, 13]},   # 1.7 (npe_vision_smelter: "Add a glowing smelter"): set charring as the scene opens
					{"type": "well", "pos": [10, 14]}, {"type": "god_shrine", "pos": [9, 18]},
					{"type": "standing_lantern", "pos": [11, 11]}, {"type": "standing_lantern", "pos": [13, 15]}, {"type": "standing_lantern", "pos": [7, 15]},
					{"type": "standing_lantern", "pos": [18, 11]}, {"type": "standing_lantern", "pos": [11, 19]}, {"type": "standing_lantern", "pos": [13, 24]}]
			var paths := [["stone_path", [[12, 6], [12, 27]]], ["stone_path", [[3, 12], [23, 12]]], ["stone_path", [[3, 16], [23, 16]]],
					["stone_path", [[3, 20], [19, 20]]], ["stone_path", [[5, 11], [5, 12]]], ["stone_path", [[9, 11], [9, 12]]],
					["stone_path", [[16, 11], [16, 12]]], ["stone_path", [[20, 11], [20, 12]]], ["stone_path", [[9, 24], [16, 24]]],
					["earth_path", [[9, 5], [12, 5], [12, 6]]], ["earth_path", [[16, 5], [15, 5], [15, 6]]]]
			var clear := []
			for o in st:
				var fp: Array = defs.get_def("structures", String(o.type)).get("footprint", [1, 1])
				if String(o.type) != "quarry":
					clear.append([".", int(o.pos[0]), int(o.pos[1]), int(o.pos[0]) + int(fp[0]) - 1, int(o.pos[1]) + int(fp[1]) - 1])
			for pa in paths:
				var pts: Array = pa[1]
				for k in range(1, pts.size()):
					clear.append([".", mini(int(pts[k - 1][0]), int(pts[k][0])), mini(int(pts[k - 1][1]), int(pts[k][1])),
							maxi(int(pts[k - 1][0]), int(pts[k][0])), maxi(int(pts[k - 1][1]), int(pts[k][1]))])
			clear.append(["%", 9, 4, 10, 4])   # the hill's foot: ore showing
			clear.append(["%", 16, 4, 16, 4])
			rows = _paint(rows, clear)
			var f0 := _folk_of(kind, 0)
			var f1 := _folk_of(kind, 1)
			var f2 := _folk_of(kind, 0)
			f0.merge({"name": "Brunhald", "pos": [9, 15], "colour": "#6a3a2a", "do": [{"at": 0, "type": "char", "structure": [8, 13], "load": 8},
					{"at": 1, "type": "walk_to", "x": 16, "y": 14}, {"at": 2, "type": "work", "process": "forge_knife", "repeat": true}]})
			f0["kit"] = (f0.kit as Array) + [{"item": "iron", "qty": 4}, {"item": "firewood", "qty": 8}]
			f1.merge({"name": "Kelda", "pos": [15, 5], "colour": "#5a5a5a", "do": [{"at": 3, "type": "work", "process": "quarry_stone", "repeat": true}]})
			f2.merge({"name": "Ormstok", "pos": [10, 5], "colour": "#4a3a2a", "do": [{"at": 4, "type": "work", "process": "mine_ore", "repeat": true}]})
			return {"id": id, "rows": rows, "area": [3, 6, 21, 21], "place": "", "watch": [24, 27], "pad_foot": 14,
					"structures": st, "paths": paths, "folk": [f0, f1, f2]}
		"farmers":
			# 1.1 (vision_village_mockups): Barleyford, a patchwork of fields along a lane, hedgerow trees
			# between them, the homes and the granary at the crossroads, the goats penned by the well and the hens up top
			var rows := _draw(".", [], [[",", 4, 24, 5.0], [",", 22, 4, 4.0]], 26)
			rows = _paint(rows, [["T", 1, 10, 24, 10], ["T", 1, 13, 1, 22], ["T", 24, 13, 24, 22], ["T", 1, 23, 24, 23]])
			rows = _scatter(rows, ".", "T", 0.35, 31)
			var st := [{"type": "hut", "pos": [4, 3]}, {"type": "hut", "pos": [8, 3]}, {"type": "hut", "pos": [15, 3]}, {"type": "granary", "pos": [19, 3]},
					{"type": "well", "pos": [13, 7]}, {"type": "drying_rack", "pos": [5, 7]}, {"type": "pen", "pos": [16, 6]}, {"type": "pen", "pos": [19, 0]}, {"type": "nest", "pos": [22, 1]},   # 1.1 (vision_barleyford_hens: the hens penned on their own, up top)
					{"type": "standing_torch", "pos": [11, 8]}, {"type": "standing_torch", "pos": [13, 10]}, {"type": "standing_torch", "pos": [11, 20]}]
			var crops := []
			var kinds := ["barley", "barley", "turnip", "cabbage", "oats", "carrot"]
			var n := 0
			for y in [12, 15, 18]:
				for x in [3, 6, 9, 14, 17, 20]:
					st.append({"type": "field", "pos": [x, y]})
					crops.append({"pos": [x, y], "crop": kinds[(n + y) % kinds.size()]})
					n += 1
			var paths := [["earth_path", [[12, 0], [12, 25]]], ["earth_path", [[2, 9], [23, 9]]], ["earth_path", [[5, 6], [5, 9]]],
					["earth_path", [[9, 6], [9, 9]]], ["earth_path", [[16, 6], [15, 6], [15, 9]]]]
			rows = _settle(defs, rows, st, paths, ".")
			var f0 := _folk_of(kind, 0)
			var f1 := _folk_of(kind, 0)
			var f2 := _folk_of(kind, 0)
			f0.merge({"name": "Hob", "pos": [5, 12], "colour": "#6a5a2a", "do": [{"at": 2, "type": "work", "process": "tend_field", "repeat": true}]})
			f1.merge({"name": "Marra", "pos": [15, 7], "colour": "#7a3a3a", "do": [{"at": 3, "type": "work", "process": "milk_goat", "repeat": true}]})
			f2.merge({"name": "Ned", "pos": [13, 15], "colour": "#4a5a2a", "do": [{"at": 4, "type": "work", "process": "tend_field", "repeat": true}]})
			return {"id": id, "rows": rows, "area": [3, 2, 20, 21], "place": "", "watch": [0, 25], "structures": st, "paths": paths, "crops": crops,
					"animals": [{"kind": "goat", "pos": [17, 7]}, {"kind": "goat", "pos": [18, 7]}, {"kind": "hen", "pos": [20, 1]}, {"kind": "hen", "pos": [21, 0]}],
					"folk": [f0, f1, f2]}
		"weavers":
			# 1.1 (vision_village_mockups): Reedwick on the mere's shore, the reed beds between the homes and
			# the water, the looms in the middle of the village, the flocks penned on the meadow above, a field
			# of flax, a coracle drawn up in the reeds
			var rows := _draw(".", [[",", 0, 0, 25, 5], ["~", 0, 18, 25, 25]], [["r", 6, 16, 4.0], ["r", 18, 16, 5.0], ["~", 12, 18, 3.0]], 26)
			rows = _paint(rows, [["r", 0, 15, 25, 15]])
			rows = _scatter(rows, "T", ",", 0.05, 41)
			var st := [{"type": "hut", "pos": [1, 7]}, {"type": "hut", "pos": [5, 7]}, {"type": "hut", "pos": [16, 7]}, {"type": "hut", "pos": [20, 7]}, {"type": "hut", "pos": [9, 3]},
					{"type": "loom", "pos": [11, 9]}, {"type": "loom", "pos": [14, 9]}, {"type": "drying_rack", "pos": [17, 13]}, {"type": "drying_rack", "pos": [4, 13]},
					{"type": "pen", "pos": [4, 2]}, {"type": "pen", "pos": [18, 2]}, {"type": "field", "pos": [13, 2]}, {"type": "field", "pos": [15, 2]},
					{"type": "well", "pos": [12, 12]}, {"type": "coracle", "pos": [12, 15]},
					{"type": "standing_torch", "pos": [11, 7]}, {"type": "standing_torch", "pos": [15, 12]}]
			var paths := [["earth_path", [[0, 11], [25, 11]]], ["earth_path", [[12, 5], [12, 11]]], ["earth_path", [[9, 11], [9, 14]]],
					["earth_path", [[6, 6], [6, 5]]], ["earth_path", [[17, 6], [17, 5]]], ["earth_path", [[10, 6], [12, 6]]]]
			rows = _settle(defs, rows, st, paths, ".")
			var f0 := _folk_of(kind, 0)
			var f1 := _folk_of(kind, 0)
			var f2 := _folk_of(kind, 0)
			f0.merge({"name": "Nessa", "pos": [9, 14], "colour": "#5a6a3a", "do": [{"at": 2, "type": "work", "process": "cut_thatch", "repeat": true}]})
			f1.merge({"name": "Orla", "pos": [13, 8], "colour": "#7a5a6a", "do": [{"at": 3, "type": "work", "process": "spin_wool", "repeat": true}]})
			f1["kit"] = (f1.kit as Array) + [{"item": "drop_spindle", "qty": 1}, {"item": "wool", "qty": 6}]
			f2.merge({"name": "Bede", "pos": [14, 10], "colour": "#3a4a6a", "do": [{"at": 4, "type": "work", "process": "weave_wool_cloth", "repeat": true}]})
			f2["kit"] = (f2.kit as Array) + [{"item": "yarn", "qty": 9}]
			return {"id": id, "rows": rows, "area": [2, 2, 22, 13], "place": "", "watch": [0, 0], "structures": st, "paths": paths,
					"crops": [{"pos": [13, 2], "crop": "flax"}, {"pos": [15, 2], "crop": "flax"}],
					"animals": [{"kind": "sheep", "pos": [5, 3]}, {"kind": "sheep", "pos": [6, 3]}, {"kind": "sheep", "pos": [5, 4]}, {"kind": "sheep", "pos": [19, 3]},
						{"kind": "sheep", "pos": [20, 4]}],
					"folk": [f0, f1, f2]}
		"guards":
			# 1.1 (vision_village_mockups): Shieldhurst, a ring of palisade with a watchtower in each corner,
			# the ground about it cleared for a field of view, the training yards and butts in the middle, the
			# armoury by the gate, torches at the gates, its fields outside the wall to the south
			var rows := _draw(".", [["^", 0, 0, 25, 1]], [["^", 3, 2, 2.0], ["^", 22, 2, 2.5]], 28)
			var st := [{"type": "watchtower", "pos": [4, 5]}, {"type": "watchtower", "pos": [19, 5]}, {"type": "watchtower", "pos": [4, 21]},
					{"type": "watchtower", "pos": [19, 21]}, {"type": "hut", "pos": [7, 6]}, {"type": "armoury", "pos": [17, 6]}, {"type": "hut", "pos": [13, 7]},
					{"type": "training_yard", "pos": [6, 13]}, {"type": "training_yard", "pos": [9, 13]}, {"type": "archery_butts", "pos": [16, 13]},
					{"type": "archery_butts", "pos": [16, 16]}, {"type": "hut", "pos": [6, 17]}, {"type": "drying_rack", "pos": [10, 20]}, {"type": "pen", "pos": [15, 18]},
					{"type": "standing_torch", "pos": [11, 3]}, {"type": "standing_torch", "pos": [13, 3]}, {"type": "standing_torch", "pos": [11, 24]},
					{"type": "standing_torch", "pos": [13, 24]}, {"type": "standing_torch", "pos": [11, 11]}, {"type": "standing_torch", "pos": [13, 16]},
					{"type": "field", "pos": [5, 25]}, {"type": "field", "pos": [8, 25]}, {"type": "field", "pos": [15, 25]}, {"type": "field", "pos": [18, 25]}]
			for y in [4, 23]:
				for x in [3, 6, 9, 13, 16, 19]:
					st.append({"type": "palisade", "pos": [x, y]})
				st.append({"type": "wooden_gate", "pos": [12, y]})
			for x in [3, 21]:
				for y in [5, 8, 11, 14, 17, 20]:
					st.append({"type": "palisade_ns", "pos": [x, y]})
			var paths := [["earth_path", [[12, 2], [12, 27]]], ["earth_path", [[4, 11], [20, 11]]], ["earth_path", [[8, 9], [8, 11]]],
					["earth_path", [[14, 10], [14, 11]]], ["earth_path", [[18, 8], [18, 11]]]]
			rows = _settle(defs, rows, st, paths, ".")
			var f0 := _folk_of(kind, 0)
			var f1 := _folk_of(kind, 1)
			var f2 := _folk_of(kind, 0)
			f0.merge({"name": "Grukh", "pos": [8, 13], "colour": "#5a3a2a", "do": [{"at": 2, "type": "work", "process": "drill_melee", "repeat": true}]})
			f1.merge({"name": "Hilde", "pos": [8, 14], "colour": "#6a4a4a", "do": [{"at": 3, "type": "work", "process": "drill_melee", "repeat": true}]})
			f2.merge({"name": "Rakh", "pos": [11, 13], "colour": "#3a3a5a", "do": [{"at": 4, "type": "work", "process": "drill_melee", "repeat": true}]})
			return {"id": id, "rows": rows, "area": [4, 5, 17, 18], "place": "", "watch": [0, 27], "structures": st, "paths": paths,
					"crops": [{"pos": [5, 25], "crop": "rye"}, {"pos": [8, 25], "crop": "rye"}, {"pos": [15, 25], "crop": "barley"}, {"pos": [18, 25], "crop": "barley"}],
					"animals": [{"kind": "goat", "pos": [16, 19]}, {"kind": "goat", "pos": [17, 19]}],
					"folk": [f0, f1, f2]}
		"healers":
			# 1.1 (vision_village_mockups): Willowbrook beside its brook, willows on the banks and a footbridge
			# over, the infirmary at its heart, herb gardens and flower meadow for the woundwort, glow-lanterns
			# along the ways, a shrine, the woods behind for berries
			var rows := _draw(",", [["T", 0, 0, 25, 2], ["~", 20, 0, 21, 25]], [["T", 4, 3, 3.0]], 26)
			rows = _scatter(rows, "b", "T", 0.25, 51)
			rows = _paint(rows, [["T", 19, 3, 19, 3], ["T", 22, 6, 22, 6], ["T", 19, 9, 19, 9], ["T", 22, 14, 22, 14], ["T", 19, 18, 19, 18], ["T", 22, 21, 22, 21]])
			var st := [{"type": "infirmary", "pos": [10, 9]}, {"type": "hut", "pos": [5, 6]}, {"type": "hut", "pos": [14, 5]}, {"type": "hut", "pos": [5, 14]},
					{"type": "campfire", "pos": [14, 12]}, {"type": "well", "pos": [9, 14]}, {"type": "drying_rack", "pos": [14, 15]}, {"type": "god_shrine", "pos": [16, 18]},
					{"type": "field", "pos": [3, 20]}, {"type": "field", "pos": [6, 20]}, {"type": "field", "pos": [9, 20]},
					{"type": "timber_bridge", "pos": [20, 12]}, {"type": "timber_bridge", "pos": [21, 12]},
					{"type": "glow_lantern", "pos": [11, 5]}, {"type": "glow_lantern", "pos": [13, 14]}, {"type": "glow_lantern", "pos": [8, 17]}, {"type": "glow_lantern", "pos": [18, 11]}]
			var paths := [["earth_path", [[12, 3], [12, 8]]], ["earth_path", [[6, 12], [19, 12]]], ["earth_path", [[11, 12], [11, 18], [4, 18]]],
					["earth_path", [[22, 12], [25, 12]]], ["earth_path", [[15, 8], [15, 12]]]]
			rows = _settle(defs, rows, st, paths, ",")
			var f0 := _folk_of(kind, 0)
			var f1 := _folk_of(kind, 1)
			var f2 := _folk_of(kind, 0)
			f0.merge({"name": "Maelis", "pos": [16, 22], "colour": "#5a7a5a", "do": [{"at": 2, "type": "work", "process": "gather_woundwort", "repeat": true}]})
			f1.merge({"name": "Corwen", "pos": [14, 13], "colour": "#7a5a4a", "do": [{"at": 3, "type": "work", "process": "make_woundwort_poultice", "repeat": true}]})
			f1["kit"] = (f1.kit as Array) + [{"item": "woundwort", "qty": 9}, {"item": "water", "qty": 4}]
			f2.merge({"name": "Ysa", "pos": [9, 3], "colour": "#6a3a5a", "do": [{"at": 4, "type": "work", "process": "forage_berries", "repeat": true}]})
			return {"id": id, "rows": rows, "area": [3, 4, 16, 18], "place": "", "watch": [0, 25], "structures": st, "paths": paths,
					"crops": [{"pos": [3, 20], "crop": "onion"}, {"pos": [6, 20], "crop": "cabbage"}, {"pos": [9, 20], "crop": "carrot"}],
					"folk": [f0, f1, f2]}
		"fishers":
			# 1.1 (vision_village_mockups): Gullhaven along its shore: the homes and the smokehouse facing the
			# water across the strand lane, racks of fish drying on the strand, coracles drawn up in the reeds, a
			# jetty out into the water, hens and pigs penned behind, a field or two
			var rows := _draw(".", [[",", 0, 0, 25, 4], ["~", 0, 16, 25, 27]], [["r", 3, 15, 2.5], ["r", 22, 15, 3.0]], 28)
			rows = _paint(rows, [["r", 0, 15, 1, 15], ["r", 24, 15, 25, 15]])
			rows = _scatter(rows, "T", ",", 0.08, 61)
			var st := [{"type": "hut", "pos": [3, 9]}, {"type": "hut", "pos": [7, 9]}, {"type": "hut", "pos": [15, 9]}, {"type": "hut", "pos": [19, 9]},
					{"type": "smokehouse", "pos": [11, 10]}, {"type": "drying_rack", "pos": [4, 14]}, {"type": "drying_rack", "pos": [8, 14]},
					{"type": "drying_rack", "pos": [15, 14]}, {"type": "drying_rack", "pos": [19, 14]}, {"type": "coracle", "pos": [2, 15]}, {"type": "coracle", "pos": [23, 15]},
					{"type": "timber_bridge", "pos": [12, 16]}, {"type": "timber_bridge", "pos": [12, 17]}, {"type": "timber_bridge", "pos": [12, 18]},
					{"type": "pen", "pos": [4, 4]}, {"type": "field", "pos": [16, 4]}, {"type": "field", "pos": [19, 4]}, {"type": "well", "pos": [11, 7]},
					{"type": "standing_torch", "pos": [10, 12]}, {"type": "standing_torch", "pos": [14, 14]}, {"type": "standing_torch", "pos": [13, 15]}]
			var paths := [["earth_path", [[0, 13], [25, 13]]], ["earth_path", [[12, 6], [12, 15]]], ["earth_path", [[5, 8], [5, 7]]]]
			rows = _settle(defs, rows, st, paths, ".")
			var f0 := _folk_of(kind, 0)
			var f1 := _folk_of(kind, 0)
			var f2 := _folk_of(kind, 0)
			f0.merge({"name": "Pim", "pos": [12, 18], "colour": "#3a5a6a", "do": [{"at": 2, "type": "work", "process": "catch_fish", "repeat": true}]})
			f0["skills"] = (f0.skills as Dictionary).merged({"hunting": 5})
			f1.merge({"name": "Gull", "pos": [18, 15], "colour": "#5a6a7a", "do": [{"at": 3, "type": "work", "process": "catch_fish", "repeat": true}]})
			f1["skills"] = (f1.skills as Dictionary).merged({"hunting": 4})
			f2.merge({"name": "Wrenna", "pos": [8, 13], "colour": "#6a5a3a", "do": [{"at": 4, "type": "work", "process": "dry_fish", "repeat": true}]})
			f2["kit"] = (f2.kit as Array) + [{"item": "raw_fish", "qty": 8}]
			return {"id": id, "rows": rows, "area": [2, 3, 22, 13], "place": "", "watch": [0, 0], "structures": st, "paths": paths,
					"crops": [{"pos": [16, 4], "crop": "barley"}, {"pos": [19, 4], "crop": "turnip"}],
					"animals": [{"kind": "hen", "pos": [5, 5]}, {"kind": "hen", "pos": [6, 5]}, {"kind": "pig", "pos": [5, 6]}],
					"folk": [f0, f1, f2]}
		"herders":
			# 1.1 (vision_village_mockups): Oxlea on rolling meadow: a pen for each kind along the lane, the
			# hay meadow, a drystone wall round the pasture below where the flock grazes, the homes and the
			# granary above, the hill behind
			var rows := _draw(",", [["^", 21, 0, 25, 3]], [["*", 5, 22, 4.0], ["*", 19, 22, 4.0], ["^", 23, 4, 2.0]], 26)
			rows = _scatter(rows, "T", ",", 0.03, 71)
			var st := [{"type": "granary", "pos": [3, 3]}, {"type": "hut", "pos": [7, 3]}, {"type": "hut", "pos": [13, 3]}, {"type": "hut", "pos": [16, 3]},
					{"type": "well", "pos": [13, 7]}, {"type": "drying_rack", "pos": [19, 7]}, {"type": "pen", "pos": [4, 11]}, {"type": "pen", "pos": [10, 11]}, {"type": "pen", "pos": [16, 11]},
					{"type": "standing_torch", "pos": [11, 8]}, {"type": "standing_torch", "pos": [13, 15]}]
			for x in [2, 5, 8, 14, 17, 20]:
				st.append({"type": "stone_wall", "pos": [x, 17]})
			for x in [2, 10, 14, 22]:   # 1.7 (npe_vision_wall_ends: "Add end caps to the walls"): a post on each end, either side of the lane too
				st.append({"type": "stone_turret", "pos": [x, 17]})
			var paths := [["earth_path", [[2, 9], [23, 9]]], ["earth_path", [[12, 0], [12, 25]]], ["earth_path", [[4, 6], [4, 9]]], ["earth_path", [[8, 6], [8, 9]]],
					["earth_path", [[14, 6], [14, 9]]], ["earth_path", [[17, 6], [17, 9]]]]
			rows = _settle(defs, rows, st, paths, ",")
			var f0 := _folk_of(kind, 0)
			var f1 := _folk_of(kind, 1)
			var f2 := _folk_of(kind, 0)
			f0.merge({"name": "Tilda", "pos": [7, 12], "colour": "#6a4a2a", "do": [{"at": 2, "type": "work", "process": "milk_cow", "repeat": true}]})
			f1.merge({"name": "Gorm", "pos": [13, 12], "colour": "#4a4a3a", "do": [{"at": 3, "type": "work", "process": "shear_sheep", "repeat": true}]})
			f2.merge({"name": "Elske", "pos": [19, 12], "colour": "#7a6a4a", "do": [{"at": 4, "type": "work", "process": "milk_goat", "repeat": true}]})
			return {"id": id, "rows": rows, "area": [3, 2, 19, 15], "place": "", "watch": [0, 0], "structures": st, "paths": paths,
					"animals": [{"kind": "cow", "pos": [5, 12]}, {"kind": "cow", "pos": [6, 12]}, {"kind": "sheep", "pos": [11, 12]}, {"kind": "sheep", "pos": [12, 12]},
						{"kind": "sheep", "pos": [11, 13]}, {"kind": "goat", "pos": [17, 12]}, {"kind": "goat", "pos": [18, 12]},
						{"kind": "sheep", "pos": [6, 20]}, {"kind": "sheep", "pos": [9, 21]}, {"kind": "sheep", "pos": [16, 20]}, {"kind": "cow", "pos": [19, 21]}],
					"folk": [f0, f1, f2]}
		"wisefolk":
			# 1.1 (vision_village_mockups): Elderglade deep in the old woods: homes in a ring about the
			# standing stones, glow-lanterns and sung lanterns lighting a ring of forest paths, the glade's
			# floor among standing trees, bushes for the gathering at its edge
			var rows := _draw("T", [], [["f", 12, 12, 9.0], [",", 12, 12, 2.5]], 26)
			rows = _scatter(rows, "b", "T", 0.08, 81)
			rows = _scatter(rows, "T", "f", 0.06, 82)
			var st := [{"type": "shrine", "pos": [12, 12]}, {"type": "hut", "pos": [6, 5]}, {"type": "hut", "pos": [16, 5]}, {"type": "hut", "pos": [5, 15]},
					{"type": "hut", "pos": [17, 15]}, {"type": "drying_rack", "pos": [11, 19]}, {"type": "root_cellar", "pos": [11, 5]},
					{"type": "glow_lantern", "pos": [9, 9]}, {"type": "glow_lantern", "pos": [15, 9]}, {"type": "glow_lantern", "pos": [9, 15]},
					{"type": "glow_lantern", "pos": [15, 15]}, {"type": "sung_lantern", "pos": [12, 8]}, {"type": "sung_lantern", "pos": [12, 17]},
					{"type": "sung_lantern", "pos": [8, 12]}, {"type": "sung_lantern", "pos": [16, 12]}]
			var paths := [["forest_path", [[12, 0], [12, 11]]], ["forest_path", [[12, 13], [12, 25]]], ["forest_path", [[7, 8], [7, 10], [10, 10], [10, 14], [14, 14], [14, 10], [17, 10], [17, 8]]],
					["forest_path", [[6, 14], [6, 13], [10, 13]]], ["forest_path", [[18, 14], [18, 13], [14, 13]]]]
			rows = _settle(defs, rows, st, paths, "f")
			rows = _paint(rows, [["b", 13, 7, 14, 7], ["b", 15, 8, 15, 8]])
			var f0 := _folk_of(kind, 0)
			var f1 := _folk_of(kind, 1)
			var f2 := _folk_of(kind, 0)
			f0.merge({"name": "Aelith", "pos": [11, 12], "colour": "#5a3a7a", "do": [{"at": 2, "type": "cast", "spell": "hearthglow"}]})
			# 0.99.1 (the designer: "make Vaelor tend the land, that's an impressive looking cast")
			f1.merge({"name": "Vaelor", "pos": [13, 11], "colour": "#3a3a7a", "do": [{"at": 4, "type": "cast", "spell": "tend_land"}]})
			f1["spells"] = (f1.get("spells", []) as Array) + ["tend_land"]
			f2.merge({"name": "Nyla", "pos": [13, 8], "colour": "#4a6a5a", "do": [{"at": 5, "type": "work", "process": "forage_berries", "repeat": true}]})
			return {"id": id, "rows": rows, "area": [4, 4, 17, 17], "place": "", "watch": [12, 25], "structures": st, "paths": paths,
					"folk": [f0, f1, f2]}

	return {}
