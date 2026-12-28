extends RefCounted
## 0.76 Alchemist: omens and dreams (the designer: "follow your dreams, omens, that sort of thing").
## The player's alone (villagers have none), and never a card: nothing here stops play.
##
##  - **An omen** (`hour`, from the hour's turn; at most one a day): at an hour of the day drawn
##    from the seed, FROM..FROM+SPAN-1, on CHANCE days in a hundred, while the player is awake, out
##    of a fight and a break, with an aim whose next step something on the land could advance
##    (`target`): a sign is set on `pc.ai.omen` {x, y, sign, until} for LINGER, and event `omen`
##    {sign, what, name, x, y}. The sign is the view's to draw near the player, toward the target
##    (view/map_fx.gd: a hawk circling, a glint on the ground, a white stag at the edge of sight),
##    with one calm line in the bell and a toast. `pc.ai.omen_day` keeps it to one a day.
##  - **What it points at** (`target`), only within NEAR tiles of the player (nothing in range
##    that advances the aim, no omen that day), by the aim's kind: a village not yet seen, else unseen land
##    near (the Explorer's path); a hidden cache they haven't found; something not in the almanac
##    (a building or a beast in sight of the road); a site not searched out (the old ways); someone
##    who thinks well of them (bonds, a family, regard); someone better at the aim's skill (any
##    skill aim, a building, trade: someone to learn from). Nothing for an end to magic or faith.
##    1.3 (omen_says_why; the designer: "Why is the omen hawk circling Ghrask"): the event carries why it
##    points at someone (`skill`: better than you at it; `fond`: thinks well of you), and the words say it.
##  - **A dream** (`dream`, from Sleep.maybe_wake for the player's night, not a nap): at most every
##    DREAM_EVERY nights, on DREAM_CHANCE in a hundred of them, with an aim: of the aim's next step
##    (its `dream` words; a fork's, one of them), else of the place an omen would point to. Event
##    `dream` {goal} or {what, name, x, y}; `pc.ai.dreamt` the day. The screen says it with the
##    woke toast.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Aims := preload("res://sim/systems/aims.gd")

const FROM := 8              # an omen's hour: 08:00..
const SPAN := 9              # ..16:00
const CHANCE := 25           # days in a hundred with an omen (when there is something to point at); 0.88 (playtest: "Hawk is probably a little too often. It's cool, just too frequent"): was 60
const SAME_DAYS := 10        # 0.88: the same sign at the same thing (a hawk over Briony) not again within this many days
const LINGER := 3 * Clock.HOUR
const NEAR := 150            # tiles: what an omen may point at (nothing in range, no omen that day)
const DREAM_EVERY := 6       # nights between dreams, at least (0.86: was 3; playtest: "a road of carts" far too often)
const DREAM_CHANCE := 35     # (0.86: was 50)
const DREAM_SAME_DAYS := 40  # 0.86: the same dream (a goal's, or the same place's) not again within this many days
const DREAM_SLEPT := 4 * Clock.HOUR
const SIGNS := {"village": "stag", "land": "stag", "cache": "glint", "site": "glint", "almanac": "hawk", "person": "hawk"}

const NONE := {}


## The hour's turn: today's omen, if this is its hour.
static func hour(world, defs) -> void:
	if world.skipping or not world.arena.is_empty():
		return
	var pc = world.pc_entity()
	if pc == null or not pc.alive or pc.pos == null:
		return
	var d := Clock.day(world.time)
	if int(pc.ai.get("omen_day", -1)) == d:
		return
	if Clock.hour(world.time) != FROM + Aims.mix(world.world_seed, d, 1, 764) % SPAN:
		return
	pc.ai["omen_day"] = d
	if Aims.mix(world.world_seed, d, 2, 764) % 100 >= CHANCE:
		return
	if pc.in_break or not pc.combat.is_empty() or pc.tier != 1 or (pc.action != null and String(pc.action.type) == "sleep"):
		return
	var g: Dictionary = pc.ai.get("aim", NONE)
	if g.is_empty():
		return
	var t := target(world, defs, pc, g)
	if t.is_empty():
		return
	var key := "%s|%s" % [String(t.what), String(t.get("name", ""))]
	var last: Dictionary = pc.ai.get("omen_last", NONE)
	if String(last.get("k", "")) == key and d - int(last.get("d", -SAME_DAYS)) < SAME_DAYS:
		return
	if show(world, defs, pc, t):
		pc.ai["omen_last"] = {"k": key, "d": d}


## Sets the omen for `t` (a target), unless there is none. True if shown.
static func show(world, defs, pc, t: Dictionary) -> bool:
	if t.is_empty():
		return false
	var sign := String(SIGNS.get(String(t.what), "hawk"))
	pc.ai["omen"] = {"x": int(t.x), "y": int(t.y), "sign": sign, "until": world.time + LINGER}
	var data := {"sign": sign, "what": String(t.what), "name": String(t.get("name", "")), "x": int(t.x), "y": int(t.y)}
	for k in ["skill", "fond"]:   # 1.3 (omen_says_why): why it points at someone, for the words
		if t.has(k):
			data[k] = t[k]
	world.record("omen", [pc.id], data)
	return true


## What an omen would point at for aim `g`: {what, name, x, y}, or {}.
static func target(world, defs, pc, g: Dictionary) -> Dictionary:
	var id := String(g.get("id", ""))
	if not defs.has("goals", id):
		return NONE
	var kind := String(defs.get_def("goals", id).kind)
	match kind:
		"explored", "villages":
			var v := _unseen_village(world, defs, pc)
			return v if not v.is_empty() else _unseen_land(world, defs, pc)
		"caches":
			return _cache(world, defs, pc)
		"almanac":
			var a := _unmet(world, defs, pc)
			return a if not a.is_empty() else _unseen_land(world, defs, pc)
		"spell", "spells_of":
			var s := _site(world, defs, pc)
			return s if not s.is_empty() else _better(world, defs, pc, "magic")
		"bond", "child", "regard":
			return _fond(world, defs, pc)
		"no_magic", "worship":
			return NONE
	return _better(world, defs, pc, Aims.aim_skill(defs, g))


static func _near(pc, p: Vector2i) -> bool:
	return maxi(absi(p.x - pc.pos.x), absi(p.y - pc.pos.y)) <= NEAR


static func _unseen_village(world, defs, pc) -> Dictionary:
	var Maps = Lazy.l("res://sim/systems/maps.gd")
	var best := NONE
	var bd := 1 << 30
	for p in Maps.villages(world, pc):
		var c: Vector2i = (p.area as Rect2i).get_center()
		if not _near(pc, c) or Maps.seen(world, defs, pc, c):
			continue
		var d: int = (c - pc.pos).length_squared()
		if d < bd:
			bd = d
			best = {"what": "village", "name": String(p.label), "x": c.x, "y": c.y}
	return best


## The nearest square not yet seen, within NEAR.
static func _unseen_land(world, defs, pc) -> Dictionary:
	var Maps = Lazy.l("res://sim/systems/maps.gd")
	var b: PackedByteArray = Maps.pc_bits(world, defs)
	var w: int = Maps.sq_w(world.map)
	var h: int = Maps.sq_h(world.map)
	var at: Vector2i = pc.pos / Maps.SQ
	var r: int = NEAR / Maps.SQ
	var best := NONE
	var bd := 1 << 30
	for y in range(maxi(0, at.y - r), mini(h - 1, at.y + r) + 1):
		for x in range(maxi(0, at.x - r), mini(w - 1, at.x + r) + 1):
			if Maps.has_bit(b, y * w + x):
				continue
			var c := Vector2i(x * Maps.SQ + Maps.SQ / 2, y * Maps.SQ + Maps.SQ / 2)
			if not world.map.in_bounds(c) or not _near(pc, c):
				continue
			var d: int = (c - pc.pos).length_squared()
			if d < bd:
				bd = d
				best = {"what": "land", "name": "", "x": c.x, "y": c.y}
	return best


static func _cache(world, defs, pc) -> Dictionary:
	var Maps = Lazy.l("res://sim/systems/maps.gd")
	var all: Array = Maps.caches(world, defs)
	var got: Array = Maps.found_by(pc)
	var best := NONE
	var bd := 1 << 30
	for i in all.size():
		var c := Vector2i(int(all[i][0]), int(all[i][1]))
		if i in got or not _near(pc, c):
			continue
		var d: int = (c - pc.pos).length_squared()
		if d < bd:
			bd = d
			best = {"what": "cache", "name": "", "x": c.x, "y": c.y}
	return best


## A building or a beast near that isn't in the almanac yet.
static func _unmet(world, defs, pc) -> Dictionary:
	var Almanac = Lazy.l("res://sim/systems/almanac.gd")
	var book: Dictionary = Almanac.known(world)
	var best := NONE
	var bd := 1 << 30
	for s in world.structures:
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if not _near(pc, p):
			continue
		var sd: Dictionary = defs.get_def("structures", s.type)
		if bool(sd.get("loose", false)) or book.has("structure:" + String(sd.get("turned", s.type))):
			continue
		var d: int = (p - pc.pos).length_squared()
		if d < bd:
			bd = d
			best = {"what": "almanac", "name": String(sd.get("label", s.type)).to_lower(), "x": p.x, "y": p.y}
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind != "animal" or not e.alive or e.pos == null or not _near(pc, e.pos) or book.has("animal:" + String(e.animal)):
			continue
		var d: int = (e.pos - pc.pos).length_squared()
		if d < bd:
			bd = d
			best = {"what": "almanac", "name": String(defs.get_def("animals", String(e.animal)).get("label", e.animal)).to_lower(), "x": e.pos.x, "y": e.pos.y}
	return best


## A site in the wilds or a ruin not yet searched out.
static func _site(world, defs, pc) -> Dictionary:
	var Explore = Lazy.l("res://sim/systems/explore.gd")
	var Ruins = Lazy.l("res://sim/systems/ruins.gd")
	var best := NONE
	var bd := 1 << 30
	for s in Explore.sites(world, defs):
		if Ruins.picked_over(defs, s):
			continue
		var c: Vector2i = Explore.centre(defs, s)
		if not _near(pc, c):
			continue
		var d: int = (c - pc.pos).length_squared()
		if d < bd:
			bd = d
			best = {"what": "site", "name": String(defs.get_def("structures", s.type).get("label", s.type)).to_lower(), "x": c.x, "y": c.y}
	return best


## Someone who thinks well of them (the warmest within reach).
static func _fond(world, defs, pc) -> Dictionary:
	var Social = Lazy.l("res://sim/systems/social.gd")
	var best := NONE
	var bv := 20.0
	for o in world.living_people():
		if o == pc or o.kind != "person" or o.pos == null or o.ai.has("trader") or o.ai.has("undead") or o.hostile or not _near(pc, o.pos):
			continue
		var v: float = Social.opinion(world, o.id, pc.id)
		if v > bv:
			bv = v
			best = {"what": "person", "name": o.name, "x": o.pos.x, "y": o.pos.y, "fond": 1}
	return best


## Someone near who is better than the player at `skill` (someone to learn from).
static func _better(world, defs, pc, skill: String) -> Dictionary:
	if skill == "":
		return NONE
	var mine := float(pc.skills.get(skill, 0.0))
	var best := NONE
	var bd := 1 << 30
	for o in world.living_people():
		if o == pc or o.kind != "person" or o.pos == null or o.ai.has("undead") or o.hostile or not _near(pc, o.pos):
			continue
		if float(o.skills.get(skill, 0.0)) < mine + 5.0:
			continue
		var d: int = (o.pos - pc.pos).length_squared()
		if d < bd:
			bd = d
			best = {"what": "person", "name": o.name, "x": o.pos.x, "y": o.pos.y, "skill": skill}
	return best


## On waking from a night (Sleep.maybe_wake): now and then, a dream.
static func dream(world, defs, pc, slept: int) -> void:
	if world.skipping or slept < DREAM_SLEPT or not world.arena.is_empty():
		return
	var g: Dictionary = pc.ai.get("aim", NONE)
	if g.is_empty():
		return
	var d := Clock.day(world.time)
	if d - int(pc.ai.get("dreamt", -DREAM_EVERY)) < DREAM_EVERY:
		return
	if Aims.mix(world.world_seed, d, int(pc.id), 765) % 100 >= DREAM_CHANCE:
		return
	pc.ai["dreamt"] = d
	# 0.86 (playtest: "I dreamt of a road of carts, and every one of them mine" far too often): each
	# dream remembered (`pc.ai.dreams` {key: day}, a goal's id or "what|name"), not dreamt again within
	# DREAM_SAME_DAYS; a goal's words a variant of its `dream` list (`v`, by a hash of the day)
	var seen: Dictionary = pc.ai.get("dreams", NONE).duplicate()
	for k in seen.keys():
		if d - int(seen[k]) >= DREAM_SAME_DAYS:
			seen.erase(k)
	var fresh := func(key: String) -> bool: return not seen.has(key)
	var nx: Array = Aims.next_of(defs, String(g.get("id", "")))
	var odd: bool = (d / DREAM_EVERY) % 2 == 1
	var data := NONE
	var pick := ""
	if not nx.is_empty():
		pick = String(nx[Aims.mix(world.world_seed, d, 3, 765) % nx.size()])
	elif dream_count(defs, String(g.get("id", ""))) > 0:
		pick = String(g.get("id", ""))
	if pick != "" and fresh.call(pick) and (odd or pc.pos == null):
		data = {"goal": pick}
	if data.is_empty() and pc.pos != null:
		var t := target(world, defs, pc, g)
		if not t.is_empty() and fresh.call("%s|%s" % [String(t.what), String(t.get("name", ""))]):
			data = {"what": String(t.what), "name": String(t.get("name", "")), "x": int(t.x), "y": int(t.y)}
	if data.is_empty() and pick != "" and fresh.call(pick):
		data = {"goal": pick}
	if data.is_empty():
		pc.ai["dreams"] = seen
		return   # (nothing new to dream of: a dreamless night)
	if data.has("goal"):
		var nv := dream_count(defs, String(data.goal))
		if nv > 1:
			data["v"] = Aims.mix(world.world_seed, d, int(pc.id), 766) % nv
		seen[String(data.goal)] = d
	else:
		seen["%s|%s" % [String(data.what), String(data.name)]] = d
	pc.ai["dreams"] = seen
	world.record("dream", [pc.id], data)


## 0.86: a goal's dream variants (its `dream`: one text, or a list).
static func dream_count(defs, gid: String) -> int:
	if gid == "" or not defs.has("goals", gid):
		return 0
	var dr = defs.get_def("goals", gid).get("dream", "")
	if dr is Array:
		return dr.size()
	return 1 if String(dr) != "" else 0


## 0.86: variant `v` of a goal's dream ("" for none).
static func dream_words(defs, gid: String, v := 0) -> String:
	if gid == "" or not defs.has("goals", gid):
		return ""
	var dr = defs.get_def("goals", gid).get("dream", "")
	if dr is Array:
		return "" if dr.is_empty() else String(dr[clampi(v, 0, dr.size() - 1)])
	return String(dr)
