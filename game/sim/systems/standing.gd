extends RefCounted
## The upper tiers of need (0.31+; design 4.3: "upper tiers reuse existing systems rather
## than adding new ones: belonging is computed from bonds, esteem from other entities'
## opinions"). Each settles toward a target read off the world, as belonging does:
##  - Safety (tier 2, driver `from_safety`): a base, plus a bed under a roof, a lit fire at
##    home, the home's security (its structures' `security`), being unhurt and well; less a
##    great deal while something hostile is near. It falls fast and comes back slowly.
##  - Esteem (tier 4, driver `from_regard`): a base, plus what people think of them on the
##    whole, how many think well of them (admirers), and the best they are at something
##    (their highest skill): respect, reputation and achievement.
## Neither is a chip on the top bar (`on_hud` false): the Mood sheet and Character sheet say
## where they stand. Animals don't have them (design: tier 1 and 2 only, and animals'
## needs here are only food). Nothing the AI pursues directly: they move through mood.

const Places := preload("res://sim/systems/places.gd")
const Lazy := preload("res://sim/core/lazy.gd")

static var _index_at := [-1, -1]
static var _index := {}   # person id -> [sum of others' regard, count, admirers]


## 0.46 (speed; the player's world after the century: 63 people, ~3900 opinions): the index was
## rebuilt every game minute (and at each settlement step's own minute), ~13 ms each time on
## the dev PC. It is the same index whenever the opinions (values and order: the sums run in the
## dictionary's order), the living and `respect_at` are what it was built from, so those are
## kept and compared (as arrays, in the engine: ~0.5 ms), and it is rebuilt only when one of
## them differs. Exact: the same index as rebuilding every moment.
static var _built_keys := []      # the opinions the index was built from: their keys, in order
static var _built_values := []    # ...and values
static var _built_living := []    # the living people's ids, in id order
static var _built_respect := NAN

static func _regard_index(world, respect_at: float) -> Dictionary:
	if _index_at[0] == world.get_instance_id() and _index_at[1] == world.time:
		return _index
	var alive := []
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		var id: int = o.id
		if o.kind == "person" and o.alive:
			alive.append(id)
	if _index_at[0] == world.get_instance_id() and respect_at == _built_respect and alive == _built_living \
			and world.opinions.size() == _built_keys.size() and world.opinions.keys() == _built_keys and world.opinions.values() == _built_values:
		_index_at = [world.get_instance_id(), world.time]
		return _index
	_built_keys = world.opinions.keys()
	_built_values = world.opinions.values()
	_built_living = alive
	_built_respect = respect_at
	_index = {}
	var living := {}
	for id in alive:
		living[id] = true
	# 0.46 (speed: once a day for every opinion in the world): keys and values side by side,
	# in the table's own order (so the sums add up the same), and no row made for nothing.
	for i in _built_keys.size():
		var k: Vector2i = _built_keys[i]
		if not living.has(k.x):
			continue
		var v: float = _built_values[i]
		var row = _index.get(k.y)
		if row == null:
			row = [0.0, 0, 0]
			_index[k.y] = row
		row[0] = float(row[0]) + v
		row[1] = int(row[1]) + 1
		if v >= respect_at:
			row[2] = int(row[2]) + 1
	_index_at = [world.get_instance_id(), world.time]
	return _index


## What esteem settles toward, and its parts: {"target", "regard", "admirers", "mastery"}.
static func esteem(world, e, c: Dictionary) -> Dictionary:
	var row: Array = _regard_index(world, float(c.respect_at)).get(e.id, [0.0, 0, 0])
	var avg: float = float(row[0]) / float(row[1]) if int(row[1]) > 0 else 0.0
	var regard: float = avg * float(c.per_regard)
	var admirers: float = minf(float(c.admirers_max), int(row[2]) * float(c.per_admirer))
	var best := 0.0
	for sk in e.skills:
		best = maxf(best, float(e.skills[sk]))
	var mastery: float = minf(float(c.mastery_max), best * float(c.per_level))
	var dress: float = Lazy.l("res://sim/systems/finery.gd").esteem_part(world._defs, e, c)   # 1.5: finery; 1.3: dyed clothes worn (systems/dyes.gd)
	var work: float = Lazy.l("res://sim/systems/longing.gd").eased(e, c, "e")   # 1.6: things made lately
	return {"target": clampf(float(c.base) + regard + admirers + mastery + dress + work, 0.0, 100.0), "work": work, "regard": regard, "admirers": int(row[2]), "mastery": mastery, "avg": avg, "dress": dress}


static var _facts_at := [-1, -1]
static var _facts := {}
static var _standing_at := []   # 0.57: [world, structures_gen, structures' number] the areas' standing parts were listed at
static var _standing := {}      # home -> [area, its burning kinds, best security, best watch, its lights, its ring of walls]

static func _place_facts(world, defs, home: String) -> Array:
	if _facts_at[0] != world.get_instance_id() or _facts_at[1] != world.time:
		_facts = {}
		_facts_at = [world.get_instance_id(), world.time]
	if _facts.has(home):
		return _facts[home]
	var area := Places.area(world, home)
	# 0.57 (perf057): what stands in the area (its fires, its best walls and watch) is kept while
	# the structures and the area are as they were (`World.structures_gen`, their number): a
	# sleeper's minute walked all 265 structures for it (~1.4 ms on the dev PC, the night's costliest
	# need). Only whether a fire is lit is read afresh.
	var key := [world.get_instance_id(), world.structures_gen, world.structures.size()]
	if _standing_at != key:
		_standing_at = key
		_standing = {}
	var st = _standing.get(home)
	if st == null or st[0] != area:
		var fires := []
		var security := 0.0
		var watch := 0.0
		var lights: Array = Lazy.l("res://sim/systems/light.gd").lights_near(world, defs, area)   # 0.87: lamps and campfires about home
		for s in world.structures:
			if not area.has_point(Vector2i(s.pos[0], s.pos[1])):
				continue
			var d: Dictionary = defs.get_def("structures", s.type)
			if d.has("burns"):
				fires.append(s)
			security = maxf(security, float(d.get("properties", {}).get("security", 0.0)))
			watch = maxf(watch, float(d.get("effects", {}).get("watch", 0.0)))   # 0.40: a watchtower
		st = [area, fires, security, watch, lights, float(Lazy.l("res://sim/systems/wary.gd").ring(world, defs, home))]
		_standing[home] = st
	var lit := false
	for s in st[1]:
		if float(s.get("fuel", 0.0)) > 0.0:
			lit = true
			break
	var lights := 0
	for s in st[4]:
		if float(s.get("fuel", 0.0)) > 0.0:
			lights += 1
	_facts[home] = [lit, float(st[2]), float(st[3]), lights, float(st[5])]
	return _facts[home]


## What safety settles toward, and its parts.
static func safety(world, defs, e, c: Dictionary) -> Dictionary:
	var parts := {"base": float(c.base)}
	if e.bed != null:
		var s = world.structure_at(e.bed)
		if s != null and float(defs.get_def("structures", s.type).get("properties", {}).get("weatherproofing", 0.0)) > 0.0:
			parts["shelter"] = float(c.shelter)
	var home := Places.home_id(world, e)
	if home != "" and world.place_ids.has(home):
		var at: Array = _place_facts(world, defs, home)   # [lit, security], once a moment per place
		var lit: bool = at[0]
		var security: float = at[1]
		if lit:
			parts["fire"] = float(c.fire)
		if security > 0.0:
			parts["walls"] = minf(float(c.security_max), security * float(c.security_per_point))
		if float(at[4]) > 0.0 and float(c.get("ring", 0.0)) > 0.0:
			parts["ring"] = float(c.ring) * float(at[4])   # 1.6 (walls_when_unsafe): how much of the way in is walled (systems/wary.gd)
		var fear: float = Lazy.l("res://sim/systems/wary.gd").fear(world, home, c)
		if fear > 0.0:
			parts["fear"] = -fear   # 1.6: trouble that came to their own, not forgotten yet
		if float(at[2]) > 0.0:
			parts["watch"] = float(at[2])   # 0.40: someone keeps watch (systems/buildings.gd)
		# 0.87 (the orphaned-mechanics audit: light lit nothing the sim could see): at night, lit
		# lamps and campfires about home (systems/light.gd), in full at `light_full` of them.
		# Ties and cost: needs (safety) through the existing chores that keep lamps fed; the
		# lights are listed with the area's standing parts, lit read once a moment per place.
		if int(at[3]) > 0 and float(c.get("light", 0.0)) > 0.0 and Lazy.l("res://sim/systems/light.gd").dark(world, defs):
			parts["light"] = float(c.light) * minf(1.0, float(at[3]) / float(maxi(1, int(c.get("light_full", 1)))))
	if e.injuries.is_empty() and e.conditions.is_empty() and int(e.hp) >= int(e.hp_max):
		parts["health"] = float(c.health)
	if e.tier == 1 and e.pos != null:
		var within: int = int(c.threat_within)
		for o in world.hostiles():   # 0.46: the hostile only (World.hostiles), in id order as before
			if o.alive and o.hostile and o.pos != null and absi(o.pos.x - e.pos.x) <= within and absi(o.pos.y - e.pos.y) <= within:
				parts["threat"] = -float(c.threat)
				break
	if world.time < int(e.ai.get("threat_until", 0)) and float(c.get("word", 0.0)) > 0.0:   # 0.38: word of trouble near home (News.threat_near)
		parts["word"] = -float(c.word)
	if e.tier == 1 and e.ai.has("unease"):   # 1.6: a stranger about whose business nobody can explain (systems/unease.gd)
		var odd: float = Lazy.l("res://sim/systems/unease.gd").on_mind(world, e)
		if odd > 0.0:
			parts["stranger"] = -odd
	var t := 0.0
	for k in parts:
		t += float(parts[k])
	parts["target"] = clampf(t, 0.0, 100.0)
	return parts
