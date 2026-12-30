extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## 0.83 Strike Out (the designer: "allow the player (not NPCs) to strike out on their own and start
## a village in the middle of nowhere where one doesn't currently exist. If a location has enough
## 'draw', the game prompts the player if they want to turn it into a village and give it a name,
## then its treated like any other village - traders visit, pacts, etc.").
##
## **The spot**: where the player last slept a night (`ai.strike` {x, y}, noted as they wake: a bed,
## a pitched tent, a lean-to, a hut or the bare ground), else their bed. Its **ground**: every
## structure standing within RADIUS tiles of it that belongs to no village (not in any place's area
## or on its outskirts, not a band's camp; never graves, ruins, piles, boats).
##
## **Its draw** is Culture's own (`Culture.ground_counts` and `Culture.score`, the code a village's
## draw runs through): the people sleeping there (the player, and anyone bedded in a dwelling of
## the ground), the kinds of building, the wealth (`Prosperity.structure_worth` of the ground and
## its stores: 0.83.3, not the sleepers' packs, which are no village's), the days of food a head in
## its stores, its fields and plantings. **A start** (0.83.3): the spot under a roof of the ground (a
## tent, a lean-to, a hut) and food in a store of it (`start_refusal`). **Enough** is FOUND_DRAW
## (see CLAUDE.md "0.83: Strike Out" and "0.83.3" for what was measured).
##
## **Where**: outside every village's area and every village's border (Culture), and the Exodus
## site `gap`'s half clear of a gate (0.85: no gap from villages, only their ground and border), not on salted ground. The new
## village's ground (`rect`) is the spot and its ground's footprints grown by AREA_MARGIN, at least
## AREA_HALF round the spot, kept to the map.
##
## **Asked**: once a game day, as the player wakes from a night's sleep (`woke`, from Sleep): not
## while skipping or in a fight, never for anyone else. When the spot qualifies `ai.strike.up` is set
## and the screen raises the card (view/found_card.gd). "Not yet" (`not_yet`) holds the asking
## ASK_REST_DAYS; the Realm sheet's row opens the same card whenever the spot qualifies.
##
## **Founding** (`found`, the command `found_village {name}`): Exodus's own path for the place
## (`Exodus.make_place`: id `v<x>_<y>`, `founded_area`, `founded_from` the player's old home,
## `founded_on`, a map place with `founded: true`, put back on load by `Exodus.restore_places`),
## the player its head. The player's home bond ends and a new one is made; whoever else is bedded on
## the ground joins; the ground's structures are the place's by its area (a structure belongs to
## whoever's area holds it). The old village's head is chosen again at once (`Trouble.decider`: a
## head who no longer lives there is replaced by the longest settled). Partner and children stay
## where they are (Talk → Move in, and Moving, can bring them later). Event `founded_village`
## (history), news `founded` for the old village's people, and Culture's draw set for the day.
## No save format change: everything rides on keys Exodus founding already uses, plus `ai.strike`.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")

const KEY := "strike"          # the player's ai: {x, y: the spot; a: the day last asked; r: not asked again before this day; up: 1 while the card waits}
const RADIUS := 12             # tiles round the spot whose structures are its ground
const AREA_MARGIN := 2         # the new village's ground: the spot's footprints grown by this
const AREA_HALF := 4           # ...and at least this far round the spot
const FOUND_DRAW := 8          # 0.83.3: a shelter slept in, a store with food, and a field or a drying rack besides a fire (9-10); not a hut or a lean-to and a store with a fire alone (8), a tent and a fire (5): CLAUDE.md "0.83.3"
                               # 1.1 (camp_no_border): 9 -> 8: a campfire is makeshift, no kind of building in the draw any more, so the same lots draw one less (8-9 against 7 and under); the same lots found
const ASK_REST_DAYS := 7       # "Not yet" holds the asking this long
const NONE := {}


static func state(pc) -> Dictionary:
	return pc.ai.get(KEY, NONE) if pc != null else NONE


static func _st(pc) -> Dictionary:
	if not pc.ai.has(KEY):
		pc.ai[KEY] = {}
	return pc.ai[KEY]


## Where the player last slept a night, else their bed, else (-1, -1).
static func spot(world, pc) -> Vector2i:
	var st := state(pc)
	if st.has("x"):
		return Vector2i(int(st.x), int(st.y))
	if pc != null and pc.bed != null:
		return pc.bed
	return Vector2i(-1, -1)


# --- the ground and its draw ------------------------------------------------------------------

static func _rect(defs, s: Dictionary) -> Rect2i:
	var fp: Array = defs.get_def("structures", s.type).get("footprint", [1, 1])
	return Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))


## Tiles between a tile and a rect (0 inside it), as the king walks.
static func _gap(r: Rect2i, at: Vector2i) -> int:
	var dx := maxi(0, maxi(r.position.x - at.x, at.x - (r.end.x - 1)))
	var dy := maxi(0, maxi(r.position.y - at.y, at.y - (r.end.y - 1)))
	return maxi(dx, dy)


## The structures standing within RADIUS of `at` that belong to no village.
static func ground(world, defs, at: Vector2i) -> Array:
	var out := []
	if at.x < 0:
		return out
	var held := []   # every place's ground with its outskirts, and the bands' camps
	for p in world.map.places:
		held.append((p.area as Rect2i).grow(Places.OUTSKIRTS))
	for id in world.entity_ids():
		var g = world.entities[id]
		if g.kind == "group" and g.alive and g.pos != null:
			held.append(Places.camp_rect(g))
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		if bool(d.get("grave", false)) or d.has("ground_mark") or d.has("finds") or bool(d.get("fallen", false)) or bool(d.get("loose", false)) or d.has("raft"):
			continue
		var r := _rect(defs, s)
		if _gap(r, at) > RADIUS:
			continue
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if held.any(func(h: Rect2i): return h.has_point(p)):
			continue
		out.append(s)
	return out


## The new village's ground: the spot and its ground's footprints, grown by AREA_MARGIN, at least
## AREA_HALF round the spot, kept to the map.
static func ground_rect(world, defs, at: Vector2i, g: Array) -> Rect2i:
	var r := Rect2i(at, Vector2i.ONE).grow(AREA_HALF)
	for s in g:
		r = r.merge(_rect(defs, s).grow(AREA_MARGIN))
	return r.intersection(Rect2i(0, 0, int(world.map.width), int(world.map.height)))


## Who sleeps there: the player, and anyone living bedded in a dwelling of the ground.
static func folk(world, defs, pc, g: Array) -> Array:
	var out := [pc] if pc != null else []
	var rects := []
	for s in g:
		if int(defs.get_def("structures", s.type).get("capacity", 0)) > 0:
			rects.append(_rect(defs, s))
	if rects.is_empty():
		return out
	for e in world.living_people():
		if e == pc or e.kind != "person" or not e.alive or e.bed == null or e.ai.has("trader") or e.ai.has("undead"):
			continue
		if rects.any(func(r: Rect2i): return r.has_point(e.bed)):
			out.append(e)
	return out


## The spot's reckoning: {at, ground, rect, folk, parts: Culture's five, draw}.
static func reckon(world, defs, pc, at := Vector2i(-2, -2)) -> Dictionary:
	if at == Vector2i(-2, -2):
		at = spot(world, pc)
	var Culture = Lazy.l("res://sim/systems/culture.gd")
	var Prosperity = Lazy.l("res://sim/systems/prosperity.gd")
	var g := ground(world, defs, at)
	var rect := ground_rect(world, defs, at, g) if at.x >= 0 else Rect2i()
	var people := folk(world, defs, pc, g)
	# 0.85 (fair founding): a wildling band camped beside the spot is one village with it
	var band = band_beside(world, defs, pc, rect) if at.x >= 0 else null
	if band != null:
		for st in camp_structures(world, defs, band):
			if not g.has(st):
				g.append(st)
			rect = rect.merge(_rect(defs, st).grow(AREA_MARGIN))
		rect = rect.merge(Places.camp_rect(band)).intersection(Rect2i(0, 0, int(world.map.width), int(world.map.height)))
		for e in band_folk(world, band):
			if not people.has(e):
				people.append(e)
	var counts: Array = Culture.ground_counts(world, defs, g, rect)
	var wealth := 0.0
	var food := 0.0
	var roof := false
	var nut: Dictionary = Places.item_property(defs, "nutrition")
	var Doors = Lazy.l("res://sim/systems/doors.gd")
	for s in g:
		wealth += float(Prosperity.structure_worth(defs, s)[0])
		if Places.is_store(defs, s):
			for st in s.storage:
				food += float(nut.get(st.item, 0.0)) * int(st.qty)
		if not roof and Doors.is_dwelling(defs, s) and _rect(defs, s).has_point(at):
			roof = true
	# 0.83.3 (playtest: "game prompted me to found a village just because i started a fire and I'm
	# carrying lots of coins"): what the sleepers carry is no village's: only the ground and its stores
	var per := float(Lazy.l("res://sim/systems/raids.gd").per_day_food(defs))
	var days := food / (per * maxi(1, people.size()))
	var f: Array = Culture.score(people.size(), int(counts[0]), wealth, days, int(counts[1]))
	var head = head_of(world, defs, people, band)
	var nxt = head_of(world, defs, people.filter(func(e): return e.id != world.pc), band) if head != null and head.id == world.pc and people.size() > 1 else null
	return {"at": at, "ground": g, "rect": rect, "folk": people, "parts": f, "draw": Culture.total(f), "roof": roof, "fed": food > 0.0,
			"band": int(band.id) if band != null else -1, "head": int(head.id) if head != null else -1, "next": int(nxt.id) if nxt != null else -1}


# --- 0.85: fair founding ---------------------------------------------------------------------------
# The designer: "pull together that situation - hut and fields vs coldwater band ground, they're like
# three tiles apart. It should all count as a single village with everyone as the founder, rather
# than giving me an option just for my hut and fields"; and "who gets presented the option? shouldn't
# be me just cuz i'm the player". A wildling band whose ground (its camp and the reach it claims,
# `Places.band_ground`) meets the spot's ground founds the village with the player: its camp's
# buildings and its people join the reckoning, the head is chosen as any village chooses one (the
# founders' standing among themselves, `head_of`), and whoever would head it decides: the player by
# the card, anyone else on a night's chance as the player wakes there (`JOINT_CHANCE`, a hash).

const JOINT_CHANCE := 0.3   # a night: a founder who'd head the place makes up their mind within a few days


## A wildling band (camping, not the player's, not a trip's or the storyteller's, none fighting, not
## on the road) whose ground meets `rect`, the nearest; else null.
static func band_beside(world, defs, pc, rect: Rect2i):
	if rect.size == Vector2i.ZERO:
		return null
	var best = null
	var best_d := INF
	var Bands = Lazy.l("res://sim/systems/bands.gd")
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	for g in Bands.bands(world, defs):
		if g.pos == null or g.ai.has("story") or g.ai.has("trip") or Bands.state(g).has("go"):
			continue
		if not Places.band_ground(g).intersects(rect):
			continue
		var people: Array = Groups.members(world, g)
		if people.is_empty() or people.any(func(e): return e.id == world.pc or not e.combat.is_empty() or e.hostile):
			continue
		var d := (Vector2(g.pos) - Vector2(rect.get_center())).length()
		if d < best_d:
			best_d = d
			best = g
	return best


## The band's camp buildings (inside its camp: its lean-to, fire, store), as Strike Out's ground skips.
static func camp_structures(world, defs, band) -> Array:
	var out := []
	var cr := Places.camp_rect(band)
	for st in world.structures:
		var d: Dictionary = defs.get_def("structures", st.type)
		if bool(d.get("grave", false)) or d.has("ground_mark") or d.has("finds") or bool(d.get("fallen", false)) or bool(d.get("loose", false)) or d.has("raft"):
			continue
		if cr.has_point(Vector2i(int(st.pos[0]), int(st.pos[1]))):
			out.append(st)
	return out


## The band's living people who would settle (persons, not the risen).
static func band_folk(world, band) -> Array:
	return Lazy.l("res://sim/systems/groups.gd").members(world, band).filter(func(e): return e.kind == "person" and e.alive and not e.ai.has("undead"))


## Who would head a village of `people`, as a village chooses: the grown among them (and the
## player, whose spot it is: Trouble's "a founder heads it at any age"), by their standing with the
## others (Groups.standing); a tie to the band's leader, then the lowest id.
static func head_of(world, defs, people: Array, band = null):
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var grown := people.filter(func(m): return m.id == world.pc or Trouble._grown(world, defs, m))
	if grown.is_empty():
		grown = people
	var lead_id := int(Groups.leader_id(band)) if band != null else -1
	var best = null
	var best_s := -INF
	for m in grown:
		var sc: float = Groups.standing(world, m.id, grown) + (0.001 if m.id == lead_id else 0.0)
		if best == null or sc > best_s + 0.0000001 or (absf(sc - best_s) <= 0.0000001 and m.id < best.id):
			best = m
			best_s = sc
	return best


## 0.85 (the designer: "if whoever is offered the founding declines, the offer passes to the next
## eligible founder in the head order"): who the founding is offered to now: the head, or, when the
## player would head it and has said "Not yet" (their own card resting, ASK_REST_DAYS), the next
## among the founders by standing. -1 for nobody.
static func offered(world, pc, r: Dictionary) -> int:
	var hid := int(r.get("head", -1))
	var st := state(pc)
	if hid == world.pc and st.has("r") and Clock.day(world.time) < int(st.r):
		return int(r.get("next", -1))
	return hid


## Whether someone else than the player would head the spot's village ("" if the player would).
static func head_refusal(world, r: Dictionary) -> String:
	var hid := int(r.get("head", -1))
	if hid < 0 or hid == world.pc:
		return ""
	var h = world.entities.get(hid)
	return "%s would head a village here, with you among its founders: it's theirs to found." % (String(h.name) if h != null else "Someone")


# --- whether a village may be founded there ---------------------------------------------------------

## Why no village could be founded at the spot whatever its draw ("" if one could): the player's
## state, the place itself (inside a village's ground or border, by the road out, salted).
static func place_refusal(world, defs, pc, at: Vector2i, rect := Rect2i()) -> String:
	if pc == null or not pc.alive:
		return "Nobody to found it."
	if world.skipping:
		return "Not while the years pass."
	if not pc.combat.is_empty():
		return "Not in the middle of a fight."
	if world.map == null or String(world.map.id).begins_with("arena"):
		return "Not here."
	if at.x < 0:
		return "Sleep a night where you'd found it first."
	if rect.size == Vector2i.ZERO:
		rect = ground_rect(world, defs, at, ground(world, defs, at))
	return site_refusal(world, defs, rect)


## Why no village could stand on `rect` ("" if one could): another's ground or border, too near a
## place or a gate, salted. The player's spot and a band's camp alike (0.85).
static func site_refusal(world, defs, rect: Rect2i) -> String:
	var Culture = Lazy.l("res://sim/systems/culture.gd")
	for p in world.map.places:
		var pid := String(p.id)
		if (p.area as Rect2i).intersects(rect):
			return "This is %s's ground already." % Places.label(world, pid)
	for p in world.map.places:
		var pid := String(p.id)
		if Culture.border(world, pid).intersects(rect):
			return "This lies inside %s's border." % Places.label(world, pid)
	# 0.85 (playtest: "make it outside of any village influence, not a specific number of tiles"):
	# no tile gap from other villages any more; their ground and border (above) are the rule
	var gap := int(Lazy.l("res://sim/systems/exodus.gd").cfg(defs).site.gap)
	for gt in world.map.gates:
		if rect.grow(gap / 2).has_point(gt.pos):
			return "Too near the road out of this land: a village wants to stand clear of it."
	if Lazy.l("res://sim/systems/salt.gd").salted_in(world, rect):
		return "The ground here is salted: nothing will grow on it."
	return ""


## The village whose ground or border `at` lies in ("" for none).
static func village_at(world, at) -> String:
	if at == null or world.map == null:
		return ""
	var Culture = Lazy.l("res://sim/systems/culture.gd")
	for p in world.map.places:
		if (p.area as Rect2i).has_point(at) or Culture.border(world, String(p.id)).has_point(at):
			return String(p.id)
	return ""


## Why the player can't found a village at the spot now ("" if they can): the place, then its draw.
static func refusal(world, defs, pc, r := NONE) -> String:
	if r.is_empty():
		r = reckon(world, defs, pc)
	var why := place_refusal(world, defs, pc, r.at, r.rect)
	if why != "":
		return why
	why = start_refusal(r)
	if why != "":
		return why
	return head_refusal(world, r)


## 0.83.3: why the spot isn't a start yet ("" if it is): a roof of the ground slept under (a tent, a
## lean-to, a hut), food in a store of the ground, then the draw.
static func start_refusal(r: Dictionary) -> String:
	var short := []
	if not bool(r.get("roof", false)):
		short.append("sleep under a roof of your own here (a tent, a lean-to or a hut)")
	if not bool(r.get("fed", false)):
		short.append("keep food in a store here")
	if not short.is_empty():
		return "Not a start yet: %s." % Words.and_list(short)
	if int(r.draw) < FOUND_DRAW:
		return "Not enough here yet to draw people: %d of %d. More kinds of building, days of food in store and a field would do it." % [int(r.draw), FOUND_DRAW]
	return ""


## Why `raw` can't be the new village's name ("" if it can).
static func name_refusal(world, defs, raw: String) -> String:
	var Villages = Lazy.l("res://sim/systems/villages.gd")
	var n: String = Villages.clean_name(raw)
	if n == "":
		return "A name is %d to %d letters (and spaces, hyphens or apostrophes)." % [Villages.NAME_MIN, Villages.NAME_MAX]
	return Villages.name_clash(world, defs, n)


## A name to suggest: Villages' style, picked by a hash of the spot and `k` (Suggest another),
## with no draw on world.rng.
static func suggest(world, defs, pc, k := 0) -> String:
	var at := spot(world, pc)
	var Villages = Lazy.l("res://sim/systems/villages.gd")
	return Villages.suggest_name(world, defs, absi(hash([at.x, at.y, int(world.world_seed)])) + k * 97, Villages.peoples_of([pc], defs), Lazy.l("res://sim/systems/tongues.gd").of_folk(defs, [pc]))   # 0.93: the founder's culture; 0.84 (folk): in a style the founder's people lean to


# --- asking -------------------------------------------------------------------------------------

## Sleep, as the player wakes from a night (not a nap): the spot noted, and, once a game day unless
## "not yet" holds it, the card raised if the spot qualifies. No cost for anyone else (only the
## player is asked, and only as they wake).
static func woke(world, defs, pc) -> void:
	if pc == null or pc.pos == null or world.skipping or not pc.combat.is_empty():
		return
	var st := _st(pc)
	st["x"] = int(pc.pos.x)
	st["y"] = int(pc.pos.y)
	var today := Clock.day(world.time)
	if int(st.get("a", -1)) == today:
		return
	var r := reckon(world, defs, pc)
	var who := offered(world, pc, r)
	if who >= 0 and who != world.pc and place_refusal(world, defs, pc, r.at, r.rect) == "" and start_refusal(r) == "":
		# 0.85: someone else would head it (or the player said not yet, and it passed on): theirs to
		# found, on a night's chance (no draw on world.rng)
		st["a"] = today
		_their_call(world, defs, pc, r, who, today)
		return
	if today < int(st.get("r", 0)):
		return
	if refusal(world, defs, pc, r) != "":
		return
	st["a"] = today
	st["up"] = 1


## 0.85: a founder who isn't the player makes up their mind on a night's chance (a hash, no draw on
## world.rng: the same nights whether asked on the player's waking or the band's day). True if founded.
static func _their_call(world, defs, pc, r: Dictionary, who: int, today: int) -> bool:
	var h = world.entities.get(who)
	if h == null or not h.alive:
		return false
	# 0.93: a spot that fits the village they'd make is taken up sooner (x0.5..1.5)
	var roll := absi(hash([int(world.world_seed), who, today, "found"])) % 10000
	if roll >= roundi(JOINT_CHANCE * (FIT_LEAST + 1.0) * 10000.0) or roll >= roundi(JOINT_CHANCE * fit_mult(world, defs, [h], r.at) * 10000.0):
		return false
	var Villages = Lazy.l("res://sim/systems/villages.gd")
	for k in 5:   # (a name in the style of the head's people, as the player's card suggests one)
		var nm: String = Villages.suggest_name(world, defs, absi(hash([r.at.x, r.at.y, int(world.world_seed)])) + k * 97, Villages.peoples_of([h], defs), Lazy.l("res://sim/systems/tongues.gd").of_folk(defs, [h]))
		if name_refusal(world, defs, nm) == "":
			_found(world, defs, pc, r, h, nm)
			return true
	return false


## 0.87 (playtest: "let the band found it without me sleeping there. The idea is NPCs can found their
## own villages with player help"): once a day, for the band beside the player's spot (where they last
## slept), when the founding is someone else's to make (they'd head it, or the player said "Not yet"
## and it passed on), the same night's chance as on the player's waking, wherever the player is now.
## The player is still among its founders: they built there. True if founded.
static func joint_day(world, defs, g) -> bool:
	var pc = world.pc_entity()
	if pc == null or not pc.alive or world.skipping or not state(pc).has("x"):
		return false
	var st := _st(pc)
	var today := Clock.day(world.time)
	if int(st.get("a", -1)) == today:
		return false   # (asked already today, on the player's waking)
	var sp := Vector2i(int(st.x), int(st.y))
	if not Places.band_ground(g).grow(RADIUS).has_point(sp):
		return false   # (cheap: not this band's neighbour)
	var r := reckon(world, defs, pc, sp)
	if int(r.band) != int(g.id):
		return false
	var who := offered(world, pc, r)
	if who < 0 or who == world.pc or place_refusal(world, defs, pc, r.at, r.rect) != "" or start_refusal(r) != "":
		return false
	st["a"] = today
	return _their_call(world, defs, pc, r, who, today)


## 0.93 (cute villages; the designer: "the player's Strike Out spot hint says what kind of village
## the spot suits"): one short line from the land about the spot (Siting.hint: the kind whose
## wants it meets best), "" where none fits. A hint only: founding is the same whatever it says.
static func suits(world, defs, at: Vector2i) -> String:
	return Lazy.l("res://sim/systems/siting.gd").hint(world, defs, at)


## 0.93: how much a founder (not the player) is drawn to found at `at`: x(FIT_LEAST + the spot's
## fit, 0..1, for the kind of village they'd make: Siting.intended from their skills and bent).
const FIT_LEAST := 0.5

static func fit_mult(world, defs, people: Array, at: Vector2i) -> float:
	var Siting = Lazy.l("res://sim/systems/siting.gd")
	return FIT_LEAST + Siting.fit(world, defs, Siting.intended(world, defs, people), at)


## Whether the card waits for an answer.
static func asking(pc) -> bool:
	return int(state(pc).get("up", 0)) == 1


## "Not yet": the card goes, and isn't raised again for ASK_REST_DAYS.
static func not_yet(world, pc) -> void:
	var st := _st(pc)
	st["up"] = 0
	st["r"] = Clock.day(world.time) + ASK_REST_DAYS


# --- founding -----------------------------------------------------------------------------------

## The command `found_village {name}`: "" or why not.
static func found(world, defs, pc, raw: String) -> String:
	var r := reckon(world, defs, pc)
	var why := refusal(world, defs, pc, r)
	if why != "":
		return why
	why = name_refusal(world, defs, raw)
	if why != "":
		return why
	_found(world, defs, pc, r, pc, Lazy.l("res://sim/systems/villages.gd").clean_name(raw))
	return ""


## The founding itself, the player's card and a founder's choice alike (0.85): the place (Exodus's
## path, `head` its head), a band beside it ended and its people founders with the rest, everyone
## settled in the beds they sleep in, the old village's head chosen again, the draw set.
static func _found(world, defs, pc, r: Dictionary, head, n: String) -> String:
	var Exodus = Lazy.l("res://sim/systems/exodus.gd")
	var from := Places.home_id(world, pc)
	if Places.is_group_home(from) or not world.place_ids.has(from):
		from = ""
	var joins: bool = int(head.id) == int(pc.id)   # 0.90: someone else heads it: the player is asked to join or stay (`ask_join`)
	if not joins:
		from = ""   # (the village is theirs; the player's old home only if they join)
	world._defs = defs
	var band = world.entities.get(int(r.get("band", -1))) if int(r.get("band", -1)) >= 0 else null
	var band_name := String(band.name) if band != null else ""
	var slept := {}
	for e in r.folk:
		slept[e.id] = e.bed if e.bed != null else Vector2i(-1, -1)
	slept[pc.id] = r.at
	if band != null and band.alive:
		Lazy.l("res://sim/systems/groups.gd").disband(world, defs, band, "settled")   # (their beds go with the camp: taken again below)
	var pid: String = Exodus.make_place(world, defs, from, r.rect, head, n)
	var area := Places.area(world, pid)
	var who := [int(head.id)]
	for e in r.folk:
		if e.alive and (joins or e != pc):
			_settle(world, defs, e, pid, area, slept.get(e.id, Vector2i(-1, -1)))
			if int(e.id) != int(head.id):
				who.append(int(e.id))
	if joins:
		bring_herd(world, pid)   # 0.87: the old home's animals penned on the new ground are the new village's
	if from != "":
		Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, from)   # (the old village chooses its head again now: the player no longer lives there)
	var pe = _open(world, defs, pid)
	var st := _st(pc)
	st["up"] = 0
	st.erase("r")
	if not joins and pc.alive:
		var old := Places.home_id(world, pc)
		st["j"] = {"p": pid, "h": int(head.id), "x": int(r.at.x), "y": int(r.at.y), "o": old if world.place_ids.has(old) else ""}
	var data := {"place": pid, "name": String(pe.name), "from": from, "draw": int(r.draw)}
	if band_name != "":
		data["band"] = band_name
	world.record("founded_village", who, data, true)
	if not joins:
		ask_join(world, defs)
	return pid


# --- 0.90: join or stay ----------------------------------------------------------------------------
# The designer: a village founded by a band or someone else, on ground the player helped build,
# doesn't make the player a founder by itself: they are asked, "Join <it> or stay with <home>?", by
# a petition (kind "join", Petitions' own sheet at the top of Talk; it waits Petitions.HOURS). Joining
# settles them there as founding did (`_settle`: the home bond, their bed where they slept if it is a
# dwelling's and free, else a free one; the old home's animals on its ground with them, `bring_herd`;
# the old village chooses its head again); staying leaves everything as it is, and so does leaving it
# unanswered. Held on the player's `ai.strike.j` {p, h, x, y, o} while another petition waits (asked
# from Petitions.hour once the slot is free). Ties and cost: Petitions (the ask, the lapse), Strike
# Out's founding, Exodus's home bond; one dictionary read an hour.

## The join-or-stay petition, when one waits to be asked and nothing else is being asked.
static func ask_join(world, defs) -> void:
	var pc = world.pc_entity()
	if pc == null or not pc.ai.has(KEY):
		return
	var st: Dictionary = pc.ai[KEY]
	if not st.has("j"):
		return
	var j: Dictionary = st.j
	var pid := String(j.get("p", ""))
	if not pc.alive or not world.place_ids.has(pid) or Places.home_id(world, pc) == pid:
		st.erase("j")
		return
	var Petitions = Lazy.l("res://sim/systems/petitions.gd")
	if world.skipping or not Petitions.pending(world).is_empty():
		return   # (asked once the player's hands are free)
	st.erase("j")
	var h = world.entities.get(int(j.get("h", -1)))
	Petitions.arrive(world, defs, {"kind": "join", "need": "join", "from": int(h.id) if h != null and h.alive else -1,
			"nm": String(h.name) if h != null else "Someone", "place": pid, "far_name": Places.label(world, pid),
			"home": String(j.get("o", "")), "x": int(j.get("x", -1)), "y": int(j.get("y", -1))})


static func owns(kind: String) -> bool:
	return kind == "join"


## The ask gone stale: the village is gone, or the player already lives there ("" while it stands).
static func stale(world, p: Dictionary) -> String:
	var pid := String(p.get("place", ""))
	if not world.place_ids.has(pid):
		return "%s is no more." % String(p.get("far_name", "The village"))
	var pc = world.pc_entity()
	if pc != null and Places.home_id(world, pc) == pid:
		return "You live there already."
	return ""


static func _home_words(world, p: Dictionary) -> String:
	var home := String(p.get("home", ""))
	return Places.mid(world, home) if home != "" and world.place_ids.has(home) else "where you are"


static func options(world, _defs, p: Dictionary) -> Array:
	var pid := String(p.get("place", ""))
	var ok: bool = stale(world, p) == ""
	var nm := Places.label(world, pid) if world.place_ids.has(pid) else String(p.get("far_name", "it"))
	var home := String(p.get("home", ""))
	return [{"id": "join", "label": "Join %s" % nm, "can": ok,
			"sub": "Make it your home, as one of its founders, with a bed there; %s heads it. Your partner and children stay where they are." % String(p.get("nm", "someone"))},
			{"id": "stay", "label": ("Stay with %s" % Places.label(world, home)) if home != "" and world.place_ids.has(home) else "Stay as you are", "can": true,
			"sub": "Home stays where it is, and %s goes on without you." % nm}]


static func words(world, _defs, p: Dictionary) -> String:
	return "%s has founded %s on the ground you built, and heads it. Join it, or stay %s?" % [
			String(p.get("nm", "Someone")), String(p.get("far_name", "a village")), ("with " + _home_words(world, p)) if String(p.get("home", "")) != "" else "as you are"]


static func lapse_words(_p: Dictionary) -> String:
	return "Leave it unanswered and you stay."


static func answered(world, defs, p: Dictionary, choice: String) -> void:
	if choice == "join":
		join(world, defs, p)


## Joining: the player settles at the new village as a founder would have (`_settle`), the old
## home's animals on its ground with them, the old village's head chosen again. "" or why not.
static func join(world, defs, p: Dictionary) -> String:
	var pc = world.pc_entity()
	var why := stale(world, p)
	if pc == null or not pc.alive:
		return "Nobody to join it."
	if why != "":
		return why
	var pid := String(p.get("place", ""))
	var from := Places.home_id(world, pc)
	if Places.is_group_home(from) or not world.place_ids.has(from):
		from = ""
	_settle(world, defs, pc, pid, Places.area(world, pid), Vector2i(int(p.get("x", -1)), int(p.get("y", -1))))
	bring_herd(world, pid, from)
	if from != "":
		Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, from)
	world._home_cache = {}
	Lazy.l("res://sim/systems/tier3.gd")._forget_households()
	var who := [int(pc.id)]
	if int(p.get("from", -1)) >= 0:
		who.append(int(p.from))
	world.record("joined_village", who, {"place": pid, "name": Places.label(world, pid), "from": from}, true)
	return ""


## 0.87 (playtest: "I moved some pigs from lindenthorpe to the coldwater band pen, but when the
## village was created they didn't become the villages. They should convert"): kept animals of the
## place the founders left (`founded_from`) standing on the new village's ground become the new
## village's, as its people do. How many. Ties and cost: Livestock's keeper (`owner`); one pass over
## the animals, at founding and once on load (`populate_herds`).
static func bring_herd(world, pid: String, from := "") -> int:
	var Exodus = Lazy.l("res://sim/systems/exodus.gd")
	var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
	if pe == null:
		return 0
	if from == "":   # (0.90: or the home the player joined it from)
		from = String(pe.ai.get(Exodus.FROM, ""))
	if from == "" or not world.place_ids.has(from):
		return 0
	var old_id := int(world.place_ids[from])
	var area := Places.area(world, pid)
	var n := 0
	for e in world.entities.values():
		if e.kind == "animal" and e.alive and int(e.owner) == old_id and e.pos != null and area.has_point(e.pos):
			e.owner = pe.id
			n += 1
	if n > 0:
		world._home_cache = {}
	return n


## On loading a world saved before 0.87 (Codec): each founded village's herd brought over, as a
## founding now does (that world's founding left it behind).
static func populate_herds(world) -> void:
	var Exodus = Lazy.l("res://sim/systems/exodus.gd")
	for pid in world.place_ids:
		var pe = world.entities.get(int(world.place_ids[pid]))
		if pe != null and pe.ai.has(Exodus.AREA):
			bring_herd(world, String(pid))


## A new village opened (Strike Out, a band settling): the households forgotten, its draw set for the day.
static func _open(world, defs, pid: String):
	var Culture = Lazy.l("res://sim/systems/culture.gd")
	world._home_cache = {}
	Lazy.l("res://sim/systems/tier3.gd")._forget_households()
	var pe = world.entities[int(world.place_ids[pid])]
	var f: Array = Culture.parts(world, defs, pid, Culture.people(world, pid))
	var fi := []
	for x in f:
		fi.append(roundi(float(x)))
	pe.ai[Culture.KEY] = {"d": Culture.total(f), "w": Culture.total(f), "f": fi, "r": 0}
	Culture.touch()
	return pe


## `e` comes to live at the new village without moving: the home bond, and a bed there (the one
## they slept in when it is a dwelling's and free, else a free one, else none).
static func _settle(world, defs, e, pid: String, area: Rect2i, slept: Vector2i) -> void:
	for b in Social.bonds_of(world, e.id, "home"):
		world.bonds.erase(b)
	world.touch_bonds()
	Social.form(world, "home", e.id, int(world.place_ids[pid]), {}, true)
	world._home_cache = {}
	var bed: Vector2i = e.bed if e.bed != null and area.has_point(e.bed) else Vector2i(-1, -1)
	if bed.x < 0 and slept.x >= 0 and area.has_point(slept) and world.dwelling_at(slept) != null \
			and int(defs.get_def("structures", world.dwelling_at(slept).type).get("capacity", 0)) > 0 \
			and not Places.roster(world).taken.has(slept):
		bed = slept
	if bed.x < 0:
		bed = Places.free_bed(world, defs, area, e)
	e.bed = bed if bed.x >= 0 else null
	for k in ["goal", "farm_field", "claim", "exodus", "wandering", "visit"]:   # (0.85: a band's people, wandering once their camp broke)
		e.ai.erase(k)
	if e.id != world.pc:
		e.ai["moved_at"] = world.time   # (Moving leaves them be for a while, as anyone who has just moved)


# --- 0.85: a band settles ------------------------------------------------------------------------------

## 0.85 (playtest: "Will bands in the wilds create a village? They should if they generate enough draw
## like the player can"): a band camped in the wilds founds a village where its camp stands when the
## camp draws as the player's spot must (Culture's draw, `reckon_band`, to FOUND_DRAW) and it is a
## real start: camped at the one spot BAND_CAMPED_DAYS, fed (BAND_FOOD_DAYS a head in their packs: a
## band's larder), the ground free (`site_refusal`, a square of the Exodus site's size about the
## camp), the world with room for another village (Exodus `max_villages`, `world_ceiling`); then a
## chance a day (BAND_CHANCE, a hash of the band and the day: no draw on world.rng). Never a band the
## player is of (theirs is Strike Out), a trip's, one on the road to a demand or under a storyteller.
## Founding is Exodus's: `make_place` (the leader its head), `make_camp` (their first hut a plan,
## the camp beside it; given up as any founding if the hut isn't raised), the band disbanded
## ("settled") and everyone rehomed there (`Exodus.rehome`). Event `band_settled` (history; news).
## Ties and cost: Strike Out's ground and site rules, Culture's score, Exodus's founding, Groups'
## disband; once a day for each band (three at most): a pass over the structures near its camp. New
## state: the band's `rb.c` [x, y, day camped there].
const BAND_CAMPED_DAYS := 20
const BAND_FOOD_DAYS := 3.0     # (a day is ~50 nutrition a head: three days is what a fed band carries)
const BAND_CHANCE := 0.04

## The band's camp reckoned as a spot: {at, ground, rect, heads, parts, draw, food_days}.
## 0.92.1 (the designer: founding from a camp counts stored food only): `stored` true (the player's
## band for good, CampBand.reckon) counts the food in the stores of the camp itself (its home area,
## Places.camp_rect: lean-tos hold nothing, so whatever store the band has built there), not the
## packs: a fresh camp draws nothing for food. False (a wildling band settling by itself, 0.85) keeps
## the packs: that band's larder, already held back by BAND_CAMPED_DAYS and BAND_FOOD_DAYS.
static func reckon_band(world, defs, g, people: Array, stored := false) -> Dictionary:
	var Culture = Lazy.l("res://sim/systems/culture.gd")
	var Prosperity = Lazy.l("res://sim/systems/prosperity.gd")
	var at: Vector2i = g.pos
	var g_ground := _band_ground(world, defs, g, at)
	var half := int(Lazy.l("res://sim/systems/exodus.gd").cfg(defs).site.size) / 2
	var rect := Rect2i(at, Vector2i.ONE).grow(half)
	for st in g_ground:
		rect = rect.merge(_rect(defs, st).grow(AREA_MARGIN))
	rect = rect.intersection(Rect2i(0, 0, int(world.map.width), int(world.map.height)))
	var counts: Array = Culture.ground_counts(world, defs, g_ground, rect)
	var wealth := 0.0
	for st in g_ground:
		wealth += float(Prosperity.structure_worth(defs, st)[0])
	var food := 0.0
	if stored:
		food = Places.food_at(world, defs, Places.camp_rect(g))
	else:
		var AI = Lazy.l("res://sim/systems/ai.gd")
		for e in people:
			food += float(AI.food_in(defs, e.inventory))
	var per := float(Lazy.l("res://sim/systems/raids.gd").per_day_food(defs))
	var days := food / (per * maxi(1, people.size()))
	var f: Array = Culture.score(people.size(), int(counts[0]), wealth, days, int(counts[1]))
	return {"at": at, "ground": g_ground, "rect": rect, "parts": f, "draw": Culture.total(f), "food_days": days}


## The structures within RADIUS of the camp in no village (the band's own camp counts: it is theirs).
static func _band_ground(world, defs, g, at: Vector2i) -> Array:
	var out := []
	var held := []
	for p in world.map.places:
		held.append((p.area as Rect2i).grow(Places.OUTSKIRTS))
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		if bool(d.get("grave", false)) or d.has("ground_mark") or d.has("finds") or bool(d.get("fallen", false)) or bool(d.get("loose", false)) or d.has("raft"):
			continue
		var r := _rect(defs, s)
		if _gap(r, at) > RADIUS:
			continue
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if held.any(func(h: Rect2i): return h.has_point(p)):
			continue
		out.append(s)
	return out


## Why the band `g` doesn't settle today ("" if it may: the day's chance is `band_day`'s).
static func band_refusal(world, defs, g, people: Array, r := NONE) -> String:
	if g == null or not g.alive or g.pos == null or world.map == null or String(world.map.id).begins_with("arena"):
		return "no camp"
	if g.ai.has("story") or g.ai.has("trip") or people.size() < 2:
		return "busy"
	for e in people:
		if e.id == world.pc:
			return "the player's"
		if not e.combat.is_empty():
			return "fighting"
	var st: Dictionary = Lazy.l("res://sim/systems/bands.gd").state(g)
	if st.has("go"):
		return "on the road"
	var c: Array = st.get("c", [])
	if c.size() < 3 or int(c[0]) != int(g.pos.x) or int(c[1]) != int(g.pos.y) or Clock.day(world.time) - int(c[2]) < BAND_CAMPED_DAYS:
		return "not settled"
	var Ex = Lazy.l("res://sim/systems/exodus.gd")
	var ec: Dictionary = Ex.cfg(defs)
	if world.map.places.size() >= int(ec.max_villages) or Ex.population(world) >= int(ec.world_ceiling):
		return "no room"
	if r.is_empty():
		r = reckon_band(world, defs, g, people)
	if float(r.food_days) < BAND_FOOD_DAYS:
		return "hungry"
	var pc = world.pc_entity()   # 0.85: beside the player's own spot, the village is founded with them (Strike Out's fair founding)
	if pc != null and pc.alive and state(pc).has("x"):
		var sp := Vector2i(int(state(pc).x), int(state(pc).y))
		if Places.band_ground(g).grow(RADIUS).has_point(sp) and not ground(world, defs, sp).is_empty():
			return "beside the player's ground"
	if int(r.draw) < FOUND_DRAW:
		return "too little draw"
	return site_refusal(world, defs, r.rect)


## Once a day for each band (Bands.day): the camp noted, and, when it may settle, the day's chance.
## The pid of the village founded, or "".
static func band_day(world, defs, g, people: Array) -> String:
	if g == null or g.pos == null:
		return ""
	var st: Dictionary = Lazy.l("res://sim/systems/bands.gd").state(g)
	var c: Array = st.get("c", [])
	if c.size() < 3 or int(c[0]) != int(g.pos.x) or int(c[1]) != int(g.pos.y):
		st["c"] = [int(g.pos.x), int(g.pos.y), Clock.day(world.time)]
		return ""
	if Clock.day(world.time) - int(c[2]) < BAND_CAMPED_DAYS:
		return ""   # (cheap: nothing reckoned until the band has stayed)
	# 0.93: a camp fitting the village the band would make (its people's skills and bent) settles sooner
	var roll := absi(hash([int(g.id), Clock.day(world.time), "settle"])) % 10000
	if roll >= roundi(BAND_CHANCE * (FIT_LEAST + 1.0) * 10000.0) or roll >= roundi(BAND_CHANCE * fit_mult(world, defs, people, g.pos) * 10000.0):
		return ""
	var r := reckon_band(world, defs, g, people)
	if band_refusal(world, defs, g, people, r) != "":
		return ""
	return settle_band(world, defs, g, people, r)


## The band founds its village (Exodus's path): the place, its first hut a plan, everyone rehomed.
static func settle_band(world, defs, g, people: Array, r: Dictionary) -> String:
	var Exodus = Lazy.l("res://sim/systems/exodus.gd")
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var lead = head_of(world, defs, people.filter(func(e): return e.alive), g)   # 0.85: chosen as any village chooses its head
	if lead == null:
		lead = people[0]
	var rect: Rect2i = r.rect
	var band_name := String(g.name)
	world._defs = defs
	var pid: String = Exodus.make_place(world, defs, "", rect, lead)
	var sc: Dictionary = Exodus.cfg(defs).site
	var keep := Rect2i(g.pos, Vector2i.ONE).grow(2)
	var fire = Groups.camp_fire(world, g)
	if fire != null:
		keep = keep.merge(_rect(defs, fire).grow(1))
	var spot: Vector2i = Exodus._open_spot(world, defs, rect, String(sc.home), keep)
	if spot.x >= 0:
		Exodus.make_camp(world, defs, pid, rect, spot, lead, people.size())
	Groups.disband(world, defs, g, "settled")
	var who := []
	for e in people:
		if e.alive:
			Exodus.rehome(world, defs, e, pid)
			who.append(int(e.id))
	var pe = _open(world, defs, pid)
	world.record("band_settled", who, {"place": pid, "name": String(pe.name), "band": band_name, "draw": int(r.draw)}, true)
	return pid
