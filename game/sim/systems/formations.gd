extends RefCounted
## Formations (0.67 "Bands"; the designer: "Each band or village has a leader who sets a formation;
## a formation is built on stances... Shield wall: Defensive Melee at the front, Aggressive Melee
## split between the flanks, casters behind, ranged at the back. Flank attack: Defensive Melee at
## the front, all Aggressive Melee and casters on one flank, ranged behind the Defensive Melee. A PC
## who isn't the leader follows the leader's formation."). Six, as data (data/formations): Shield
## wall, Flank attack, Wedge, Skirmish, Ring and Loose (no formation: as everyone fought before).
##
## A fighting side's **leader** (`leader_of`): the leader of a sally (0.66) for those led out; a
## group's leader (`Groups.leader`) for its members (bands, a trip's band); the village
## head (`Trouble.decider`) for the people of a village. The formation lives on the leader:
## `ai.formation` (a formation id; the player's is set on the Stance sheet, `formation` command).
## Absent, an NPC leader chooses one by situation and nature (`choose`) as their fight begins
## (`on_enter`, from Combat), kept for that fight on `combat.form`; the player's absent one is
## Loose (theirs to choose). A fight that was under way in a save from before has no `combat.form`:
## it is fought Loose to its end.
##
## In a live fight (`round`, from Combat._person_round, before Team's ways) each of the side within
## NEAR of the leader who is in the fight takes a place by their **role** (`role`: from their
## stance) on a frame about an anchor facing the foe (`layout`): the formation's places for each role
## (row 0 the front, + ahead, - behind; a spread along the row). There they hold, striking what
## comes within reach; drawn off it (giving ground, a step after a foe) they go back to it. A foe at
## arm's length is fought as their stance has it, and so is one within the role's `engage`; a
## flank `with_front` goes in once a foe is at the front; the wedge's point drives at the other
## side's leader; a skirmisher's place is the row behind once a foe is within `fall_back.within`.
## The player's character too, whoever leads: in a fight you don't walk (Commands refuses it),
## your stance and the formation move you.
##
## The frame: an anchor and a facing (one of eight ways), kept on the leader's `combat.fm` {k, x, y,
## fx, fy, t} (whole numbers: a fight saved and loaded goes on the same). It forms where the leader
## stands (the leader in their own place); with `wall` and a palisade between them and the foe, the
## front at the palisade (Cover.post_for). The facing turns only when the nearest foe has gone a
## right angle or more round. A leader whose stance closes (Aggressive, Protect, Subdue) takes the
## whole frame to the foe a tile at a time, at a run's pace (`t`: the last step), until its front
## meets them; one who holds their ground (Defensive) holds it where it formed. The wedge's frame
## is about its point instead, wherever they are.
##
## 0.79 (playtest: "I've got everyone set to Aggressive Melee and they don't appear to be being very
## aggressive, they seem to be keeping their distance a bit"). **Those who go in hard are let go**
## (`go` on the frame, kept for the fight): once a foe is within RELEASE_NEAR of anyone of the side,
## or after STANDOFF game seconds in which no foe has come any closer (both sides holding, nobody
## coming), the attack role leaves its place and fights as its stance has it ("Charges!"); the
## guards keep the centre, casters and archers their rows. Not behind a palisade (the wall is the
## point of it there). **The wedge goes in as one**: its frame is kept like any other and moves a
## tile at a time at the pace of the slowest of its point and arms, toward the other side's leader,
## once they stand in their places (or after FORM_WAIT); everyone keeps their place on it, the point
## too, until the side is let go: then the point drives at their leader and the arms go in with it.
## Saying so: `holds_line` the first time someone holds their place in a formation with `line`
## (shield wall, ring), `went_in` as someone of the attack role is let go: once each a fight.
## No draw on world.rng.

const Lazy := preload("res://sim/core/lazy.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Places := preload("res://sim/systems/places.gd")
const Threat := preload("res://sim/systems/threat.gd")
const Clock := preload("res://sim/core/clock.gd")
const Traits := preload("res://sim/systems/traits.gd")
const Cover := preload("res://sim/systems/cover.gd")

const TEAM := "res://sim/systems/team.gd"
const SALLY := "res://sim/systems/sally.gd"
const GROUPS := "res://sim/systems/groups.gd"
const TROUBLE := "res://sim/systems/trouble.gd"
const STORY := "res://sim/systems/story.gd"
const STANCES := "res://sim/systems/stances.gd"

const LOOSE := "loose"
const ROLES := ["guard", "attack", "caster", "ranged", "weak"]
const WIDE := [0, -1, 1, -2, 2, -3, 3]   # a centre row, from the middle out (seven at most; then a row further back)
const DEEP := 6                          # rows a spread may overflow into
const WALL_LOOK := 6                     # a palisade this near the leader can hold the front
const SNAP := 2                          # a place on ground that can't be stood on moves this far at most
const NONE := {}
const NO_LIST := []
const NO_PLACE := Vector2i(99, 99)
const RELEASE_NEAR := 3                  # 0.79: a foe this near anyone of the side lets the attack role go
const STANDOFF := 40                     # 0.79: ...or this long (game s, four rounds) with no foe coming any closer
const FORM_WAIT := 3                     # 0.79: a wedge waits for its stragglers this many of its steps at most
const FAR := 1 << 20

## Ways to face, round from the east (atan2's order).
const DIRS := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]

## A fight's lookups, kept for one game time (a round's members ask the same): [world, time, bonds].
static var _at := []
static var _leads := {}   # person id -> leader id (-1: none)
static var _lay := {}     # leader id -> layout


## Forget the kept lookups (a formation changed by hand; a test that changes bonds at one time).
static func forget() -> void:
	_at = []
	_leads = {}
	_lay = {}


static func _fresh(world) -> void:
	var key := [world.get_instance_id(), int(world.time), int(world.bonds_rev), world.bonds.size()]
	if _at != key:
		_at = key
		_leads = {}
		_lay = {}


# --- who leads ---------------------------------------------------------------------------------

## The leader of `e`'s side (the contract for 0.67's bands): their sally's leader (themselves while
## they lead one); else their group's leader; else their village's head. Null for none (a wanderer,
## a beast, the dead). Can be `e` themselves. `write`: the head may be settled (Trouble.decider
## keeps it on the place); the screen asks without (`false`: the head as kept, or none).
static func leader_of(world, defs, e, write := true):
	if e == null or e.kind != "person" or not e.alive or e.ai.has("undead"):
		return null
	if not write:
		return _leader_of(world, defs, e, false)
	_fresh(world)
	if _leads.has(e.id):
		var id := int(_leads[e.id])
		return world.entities.get(id) if id >= 0 else null
	var l = _leader_of(world, defs, e, true)
	_leads[e.id] = l.id if l != null else -1
	return l


static func _leader_of(world, defs, e, write: bool):
	if e.ai.has("sally") or e.ai.has("follow"):
		var aid = Lazy.l("res://sim/systems/defend.gd").commander_for(world, e)
		if aid != null:
			return aid   # 0.80: a band sent to help, under Follow me: the one they follow leads their side (systems/defend.gd)
	if e.ai.has("sally"):
		return e
	var sl = Lazy.l(SALLY).leader_of(world, e)
	if sl != null:
		return sl
	var Groups = Lazy.l(GROUPS)
	var g = Groups.group_of(world, e)
	if g != null:
		var gl = Groups.leader(world, g)
		if gl != null and gl.alive:
			return gl
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return null
	return head_of(world, defs, home, write)


## A village's head: as kept on the place, else (writing) Trouble.decider's.
static func head_of(world, defs, place: String, write := true):
	var Trouble = Lazy.l(TROUBLE)
	var pe = Trouble.place_entity(world, place)
	if pe == null:
		return null
	var h = world.entities.get(int(pe.ai.get("head", -1)))
	if h != null and h.alive and h.kind == "person" and Places.home_id(world, h) == place:
		return h
	return Trouble.decider(world, defs, place) if write else null


## Someone follows `e` (a sally, a group, a village of more than them). The screen's question
## (the Formation row): asked without writing.
static func leads(world, defs, e) -> bool:
	if e == null or e.kind != "person" or not e.alive:
		return false
	if e.ai.has("sally"):
		return true
	if Lazy.l(GROUPS).leads(world, e):
		return true
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return false
	return head_of(world, defs, home, false) == e and Places.members(world, home).size() > 1


## The formation `lead` has their side in now: their own choice (`ai.formation`), else the one
## chosen as the fight began (`combat.form`), else "" (Loose: nobody has chosen). The player's
## absent one is Loose.
static func formation_of(world, defs, lead) -> String:
	if lead == null:
		return ""
	var k := String(lead.ai.get("formation", ""))
	if k != "" and defs.has("formations", k):
		return k
	if lead.id == world.pc:
		return LOOSE
	k = String(lead.combat.get("form", "")) if lead.combat is Dictionary else ""
	return k if defs.has("formations", k) else ""


## The formation someone follows, for the screen: [leader or null, formation id ("" none)]. An NPC
## leader out of a fight shows what they would choose about home as things stand.
static func follows(world, defs, e) -> Array:
	var l = leader_of(world, defs, e, false)
	if l == null:
		return [null, ""]
	var k := formation_of(world, defs, l)
	if k == "" and l.id != world.pc:
		k = choose(world, defs, l, NO_LIST, false)
	return [l, k]


## Combat, as someone comes into a fight: an NPC who leads and hasn't set a formation chooses one
## for this fight (`combat.form`). The player never has one chosen for them.
static func on_enter(world, defs, e) -> void:
	if defs == null or e == null or e.kind != "person" or e.id == world.pc or e.combat.has("form") or e.ai.has("formation"):
		return
	if not defs.has("formations", LOOSE) or not _leads_any(world, defs, e):
		return
	e.combat["form"] = choose(world, defs, e)
	_lay.erase(e.id)


static func _leads_any(world, defs, e) -> bool:
	if e.ai.has("sally") or Lazy.l(GROUPS).leads(world, e):
		return true
	var home := Places.home_id(world, e)
	return home != "" and not Places.is_group_home(home) and head_of(world, defs, home) == e


# --- choosing --------------------------------------------------------------------------------------

## The side `lead` leads came to attack: hostile, out on a raid, or (0.72.2) a band refused and meaning
## to strike (Story.committed), wherever the fight finds it. It doesn't stand and wait for those it
## came for: an attacking formation, and its frame goes to the foe.
static func attacking(world, lead) -> bool:
	return lead.hostile or lead.ai.has("raid") or Lazy.l(STORY).committed(world, lead)


## An NPC leader's choice (and anyone's, by the same rule): by the ground, who they have and their
## nature. Fewer than three: Loose. The side that came to attack (hostile, or out on a raid): a
## Flank attack with two hard hitters and two holders under a leader who isn't bold, else a Wedge
## with two hard hitters, else Loose (it doesn't stand and wait for those it came for). A palisade between them and the foe (or theirs at home, before
## one is in sight): Shield wall behind it. Half or more of them shooting (two at least):
## Skirmish. Two or more weak or casters to keep, three or more hand to hand, and a timid or caring
## leader or more foes than them: Ring. Two or more who go in hard and a leader who isn't timid: a
## bold leader drives a Wedge; with two who hold their ground, a Flank attack; an ambitious one a
## Wedge. Two who hold their ground (or a timid leader with two hand to hand): Shield wall. Two who go
## in hard: Wedge. Else Loose. A formation missing from the data is passed over.
static func choose(world, defs, lead, foes := [], write := true) -> String:
	if lead == null or lead.pos == null or not defs.has("formations", LOOSE):
		return LOOSE
	var n := {"guard": 0, "attack": 0, "caster": 0, "ranged": 0, "weak": 0}
	var total := 0
	for m in side_of(world, defs, lead, false, write):
		var r := role(world, defs, m)
		if r != "":
			n[r] = int(n[r]) + 1
			total += 1
	if total < 3:
		return LOOSE
	if foes.is_empty() and write:
		foes = Combat.hostiles_near(world, defs, lead)
	var melee: int = int(n.guard) + int(n.attack)
	var bold := Traits.has(defs, lead, "bold")
	var timid := Traits.has(defs, lead, "timid")
	var caring := Traits.has(defs, lead, "caring")
	var ambitious := Traits.has(defs, lead, "ambitious")
	if attacking(world, lead):
		# The side that came to attack (a band raiding, anyone hostile; 0.72.2: a band refused and
		# meaning to strike, fought at its camp too) doesn't stand and wait for those it came for: a
		# wedge or a flank attack, else Loose.
		if int(n.attack) >= 2 and int(n.guard) >= 2 and not bold and _ok(defs, "flank"):
			return "flank"
		if int(n.attack) >= 2 and _ok(defs, "wedge"):
			return "wedge"
		return LOOSE
	if melee >= 1 and _ok(defs, "shield_wall") and behind_wall(world, defs, lead, foes):
		return "shield_wall"
	if int(n.ranged) >= 2 and int(n.ranged) * 2 >= total and _ok(defs, "skirmish"):
		return "skirmish"
	if int(n.weak) + int(n.caster) >= 2 and melee >= 3 and (timid or caring or foes.size() > total) and _ok(defs, "ring"):
		return "ring"
	if int(n.attack) >= 2 and not timid:
		if bold and _ok(defs, "wedge"):
			return "wedge"
		if int(n.guard) >= 2 and _ok(defs, "flank"):
			return "flank"
		if ambitious and _ok(defs, "wedge"):
			return "wedge"
	if (int(n.guard) >= 2 or (timid and melee >= 2)) and _ok(defs, "shield_wall"):
		return "shield_wall"
	if int(n.attack) >= 2 and _ok(defs, "wedge"):
		return "wedge"
	return LOOSE


static func _ok(defs, id: String) -> bool:
	return defs.has("formations", id)


## A stretch of palisade near `lead` that they are within (not on its outer side), with the foe on
## its outer side; with no foe known, one of their own (it has an inside).
static func behind_wall(world, defs, lead, foes: Array) -> bool:
	if lead.pos == null or not Cover.any(world, defs):
		return false
	for st in Cover.stretches(world, defs):
		if not Cover._by(st, lead.pos, WALL_LOOK) or Cover.outer(st, lead.pos):
			continue
		if foes.is_empty():
			if int(st.inner) != 0:
				return true
			continue
		for f in foes:
			if f.pos != null and Cover.outer(st, f.pos):
				return true
	return false


# --- the side --------------------------------------------------------------------------------------

## Someone's role by their stance: "guard" (holds its ground or protects, hand to hand), "attack"
## (goes in hard or to subdue, hand to hand), "caster" (the Magic method with a bolt to throw),
## "ranged" (a bow or a sling), "weak" (a child or the old, or frail and unarmed); "" on Flee.
## The method is the one they'd use unpressed (Combat.blow_method without the world).
static func role(world, defs, e) -> String:
	if e == null or e.kind != "person":
		return ""
	var intent := String(e.stance.get("intent", "defensive"))
	if intent == "flee":
		return ""
	# Threat.fighter is home defence's rule (who is called out): under age or old is nobody to
	# call. In a fight already joined, the young who carry a weapon fight by their stance (a
	# fresh world's player is 17); unarmed children and the old keep to the middle or the back.
	if Threat.fighter(world, defs, e) <= 0.0 and not _young_and_armed(world, defs, e):
		return "weak"
	var m := String(Combat.blow_method(null, defs, e)[0])
	if m == "magic":
		return "caster"
	if m == "ranged":
		return "ranged"
	if not Combat.armed(defs, e) and int(e.attributes.get("strength", 10)) <= int(Lazy.l(STANCES).FRAIL):
		return "weak"
	var word := String(defs.get_def("intents", intent).get("target", "approaching"))
	return "guard" if word == "approaching" or word == "threat_to_ally" else "attack"


## 0.69.1 (playtest: "villagers in Shield wall take them up when the armoury has them"): what `e`
## would take up from the stores at home for their place in the formation they follow (the
## place's `gear`, in order: a shield wall's and a ring's front a tower shield, a skirmish's
## archers a longbow). [] when they follow none, or their place asks for nothing.
static func gear_for(world, defs, e) -> Array:
	if e == null or e.kind != "person" or e.id == world.pc:
		return NO_LIST
	var lead = leader_of(world, defs, e)
	if lead == null:
		return NO_LIST
	var k := formation_of(world, defs, lead)
	if k == "" and lead.id != world.pc:
		k = choose(world, defs, lead)   # (what they would choose about home as things stand)
	if k == "" or not defs.has("formations", k):
		return NO_LIST
	var r := role(world, defs, e)
	if r == "":
		return NO_LIST
	return defs.get_def("formations", k).get("places", NONE).get(r, NONE).get("gear", NO_LIST)


## Under the age to be called out, not old, and carrying a weapon (Combat.armed).
static func _young_and_armed(world, defs, e) -> bool:
	if e.ai.has("undead") or not Combat.armed(defs, e):
		return false
	var years := float(world.time - int(e.born)) / float(Clock.year_seconds(defs.config.calendar))
	return years < float(defs.config.chronicle.get("come_of_age_years", 18))


## Still of the side in a fight: not running (Flee, a panic, in flight), not in a break, awake.
static func _able(o) -> bool:
	if o.in_break or String(o.stance.get("intent", "")) == "flee":
		return false
	if o.action != null and o.action.type == "sleep":
		return false
	return not (o.combat.get("flight", false) or o.combat.get("panic", false))


## `lead` and those who follow them within NEAR, in the bubble and able (in the fight, `fighting`):
## the leader first, then by id.
static func side_of(world, defs, lead, fighting := true, write := true) -> Array:
	var out := []
	if lead == null or lead.pos == null:
		return out
	if _able(lead) and (not fighting or not lead.combat.is_empty()):
		out.append(lead)
	for o in world.living_people():
		if o == lead or o.tier != 1 or o.pos == null or Combat.dist(o.pos, lead.pos) > Combat.NEAR:
			continue
		if fighting and o.combat.is_empty():
			continue
		if not _able(o) or o.ai.has("undead"):
			continue
		if leader_of(world, defs, o, write) == lead:
			out.append(o)
	return out


# --- the places ------------------------------------------------------------------------------------

## The places of a formation for members of these roles, in the frame's own terms: one
## Vector2i(row, col) a member (NO_PLACE for a role it has no place for), and `falls` (index ->
## row, col) for those with a place to fall back to. Roles are laid out front row first (then in
## ROLES order), each member the next free spot of their role's spread. The screen draws the same.
static func local_places(d: Dictionary, roles: Array) -> Dictionary:
	var places: Dictionary = d.get("places", NONE)
	var taken := {}
	var out := []
	out.resize(roles.size())
	out.fill(NO_PLACE)
	var falls := {}
	var count := {}
	for r in roles:
		count[r] = int(count.get(r, 0)) + 1
	var inside := 0
	for r in count:
		if places.has(r) and String(places[r].spread) == "inside":
			inside += int(count[r])
	var order := []
	for r in ROLES:
		if places.has(r) and count.has(r):
			order.append(r)
	order.sort_custom(func(a, b): return int(places[a].row) > int(places[b].row) or (int(places[a].row) == int(places[b].row) and ROLES.find(a) < ROLES.find(b)))
	for r in order:
		var spec: Dictionary = places[r]
		var spots := _spread(String(spec.spread), int(spec.row), int(count.get("guard", 0)), inside)
		var k := 0
		for i in roles.size():
			if roles[i] != r:
				continue
			while k < spots.size() and taken.has(spots[k]):
				k += 1
			if k >= spots.size():
				break
			out[i] = spots[k]
			taken[spots[k]] = true
	for r in order:
		var spec: Dictionary = places[r]
		if not spec.has("fall_back"):
			continue
		var spots := _spread(String(spec.spread), int(spec.fall_back.row), int(count.get("guard", 0)), inside)
		var k := 0
		for i in roles.size():
			if roles[i] != r or out[i] == NO_PLACE:
				continue
			while k < spots.size() and taken.has(spots[k]):
				k += 1
			if k >= spots.size():
				break
			falls[i] = spots[k]
			taken[spots[k]] = true
	return {"at": out, "falls": falls}


## A spread's spots in order along (and behind) its row: Vector2i(row, col).
static func _spread(spread: String, row: int, guards: int, inside: int) -> Array:
	var out := []
	match spread:
		"flanks":
			for back in DEEP:
				for k in range(1, 7):
					out.append(Vector2i(row - back, -k))
					out.append(Vector2i(row - back, k))
		"flank":
			var start := guards / 2 + 1
			for back in DEEP:
				for k in 7:
					out.append(Vector2i(row - back, start + k))
		"wedge":
			out.append(Vector2i(row, 0))
			for k in range(1, 9):
				out.append(Vector2i(row - k, -k))
				out.append(Vector2i(row - k, k))
		"ring":
			for rad in range(1 if inside <= 1 else 2, 5):
				out.append_array(_ring(row, rad))
		"inside":
			out.append(Vector2i(row, 0))
			for rad in range(1, 3):
				out.append_array(_ring(row, rad))
		_:   # centre
			for back in DEEP:
				for c in WIDE:
					out.append(Vector2i(row - back, c))
	return out


## The spots at Chebyshev radius `rad` round (row, 0), spread round it as they fill: the front
## first, then a stride round the circle (so five of sixteen stand all round, not five in front).
static func _ring(row: int, rad: int) -> Array:
	var cells := []
	for dr in range(rad, -rad - 1, -1):
		for dc in range(-rad, rad + 1):
			if maxi(absi(dr), absi(dc)) == rad:
				cells.append(Vector2i(dr, dc))
	# round the circle clockwise from the front (+row is the front, +col the right)
	cells.sort_custom(func(a, b): return _round_key(a) < _round_key(b))
	var n := cells.size()
	var step := maxi(1, roundi(float(n) * 0.382))
	while _gcd(step, n) != 1:
		step += 1
	var out := []
	for i in n:
		var c: Vector2i = cells[(i * step) % n]
		out.append(Vector2i(row + c.x, c.y))
	return out


static func _round_key(c: Vector2i) -> float:
	return fposmod(atan2(float(c.y), float(c.x)), TAU)


static func _gcd(a: int, b: int) -> int:
	while b != 0:
		var t := b
		b = a % b
		a = t
	return a


## One of the eight ways, nearest the way of `v` (north for none).
static func dir8(v: Vector2i) -> Vector2i:
	if v == Vector2i.ZERO:
		return Vector2i(0, -1)
	var k := roundi(atan2(float(v.y), float(v.x)) / (PI / 4.0))
	return DIRS[posmod(k, 8)]


## The frame's world tile for (row, col): anchor + forward x row + right x col.
static func tile(at: Vector2i, f: Vector2i, local: Vector2i) -> Vector2i:
	var r := Vector2i(-f.y, f.x)
	return at + f * local.x + r * local.y


## The side's layout this game time (kept for the round): {} when there is none (Loose, nobody to
## face, a side of one). {k, roles {id: role}, specs {role: spec}, places {id: tile}, falls {id:
## tile}, foes [able foes], point (id or -1), target (the point's: the other side's leader, or
## null), front (a foe at the front), go (0.79: the attack role let go), line (the formation's `line`)}.
static func layout(world, defs, lead) -> Dictionary:
	if lead == null:
		return NONE
	_fresh(world)
	if _lay.has(lead.id):
		return _lay[lead.id]
	var out := _layout(world, defs, lead)
	_lay[lead.id] = out
	return out


static func _layout(world, defs, lead) -> Dictionary:
	if not lead.alive or lead.pos == null or lead.tier != 1 or lead.combat.is_empty():
		return NONE
	var key := formation_of(world, defs, lead)
	if key == "" or key == LOOSE:
		return NONE
	var d: Dictionary = defs.get_def("formations", key)
	var specs: Dictionary = d.get("places", NONE)
	if specs.is_empty():
		return NONE
	var side := side_of(world, defs, lead)
	var members := []
	var roles := []
	var role_of := {}
	for m in side:
		var r := role(world, defs, m)
		if r != "" and specs.has(r):
			members.append(m)
			roles.append(r)
			role_of[m.id] = r
	if members.size() < 2:
		return NONE
	var foes: Array = Lazy.l(TEAM).foes(world, lead, side.filter(func(x): return x != lead))
	if foes.is_empty():
		return NONE
	var lp := local_places(d, roles)
	var local: Array = lp.at
	# the frame
	var c: Dictionary = lead.combat
	var fm: Dictionary = c.get("fm", NONE)
	if String(fm.get("k", "")) != key:
		fm = {}
	var point = null
	var target = null
	var at := Vector2i.ZERO
	var f := Vector2i(0, -1)
	if String(d.get("anchor", "leader")) == "point":
		for i in members.size():
			if local[i] != NO_PLACE and bool(specs[roles[i]].get("drives", false)) and local[i].y == 0 and local[i].x == int(specs[roles[i]].row):
				point = members[i]
				break
	var go := int(fm.get("go", 0)) == 1
	var walled := int(fm.get("w", 0)) == 1
	var moved := int(fm.get("t", world.time))
	if point != null:
		# 0.79: the wedge's frame is kept and goes in as one, at the pace of its slowest (`_wedge_step`)
		target = _their_leader(world, defs, foes, point)
		var aim = target if target != null else Lazy.l(TEAM).nearest(point.pos, foes)
		var li := members.find(point)
		if fm.is_empty():
			f = dir8(aim.pos - point.pos)
			at = point.pos - tile(Vector2i.ZERO, f, local[li])
		else:
			var kept := Vector2i(int(fm.get("fx", 0)), int(fm.get("fy", 0)))
			var pp := tile(Vector2i(int(fm.x), int(fm.y)), kept, local[li])   # the point's place
			f = _turn(kept, dir8(aim.pos - pp))
			at = pp - tile(Vector2i.ZERO, f, local[li])
			if not go and _wedge_step(world, defs, members, roles, local, at, f, pp, aim.pos, moved):
				at += dir8(aim.pos - pp)
				moved = world.time
	else:
		var from: Vector2i = lead.pos if fm.is_empty() else Vector2i(int(fm.x), int(fm.y))
		var near = Lazy.l(TEAM).nearest(from, foes)
		f = _turn(Vector2i(int(fm.get("fx", 0)), int(fm.get("fy", 0))), dir8(near.pos - from))
		if fm.is_empty():
			at = lead.pos
			var li := members.find(lead)
			if li >= 0 and local[li] != NO_PLACE:
				at = lead.pos - tile(Vector2i.ZERO, f, local[li])
			if bool(d.get("wall", false)) and behind_wall(world, defs, lead, foes):
				var post := Cover.post_for(world, defs, lead, near.pos, 1, WALL_LOOK)
				if post.x >= 0:
					at = post
					walled = true
		else:
			at = from
		if not fm.is_empty() and (Combat._closes(defs, lead) or attacking(world, lead)):
			# A leader whose stance closes takes the formation to the foe, a step at a run's pace,
			# until the front meets them; one who holds their ground holds it there. 0.72.2: so does
			# the side that came to attack, whatever its leader's own stance (playtest: a refused band's
			# Defensive leader held his frame at the camp while the household's archers shot it down).
			var foe_at = Lazy.l(TEAM).nearest(at, foes)
			var pace := int(ceil(Combat._pace(defs, lead) / Combat._charge(defs, lead, world)))
			if Combat.dist(foe_at.pos, at) > 1 and world.time - moved >= pace:
				var nxt: Vector2i = at + dir8(foe_at.pos - at)
				if world.map.in_bounds(nxt) and world.map.walkable(nxt):
					at = nxt
					moved = world.time
	var places := {}
	var falls := {}
	var used := {}
	for i in members.size():
		if local[i] == NO_PLACE:
			continue
		var p := _stand(world, defs, tile(at, f, local[i]), used)
		if p.x >= 0:
			places[members[i].id] = p
			used[p] = true
	for i in lp.falls:
		var p := _stand(world, defs, tile(at, f, lp.falls[i]), used)
		if p.x >= 0:
			falls[members[i].id] = p
			used[p] = true
	var front := false
	var closest := FAR
	for m in members:
		var guard := String(role_of[m.id]) == "guard"
		for x in foes:
			var dx := Combat.dist(x.pos, m.pos)
			closest = mini(closest, dx)
			if guard and dx <= 2:
				front = true
	# 0.79: the attack role let go: a foe near the side, or a standoff (no foe any closer for STANDOFF)
	var cd := int(fm.get("cd", FAR))
	var cs := int(fm.get("cs", world.time))
	if closest < cd:
		cd = closest
		cs = world.time
	if not go and not walled and (closest <= RELEASE_NEAR or world.time - cs >= STANDOFF):
		go = true
	var keep := {"k": key, "x": at.x, "y": at.y, "fx": f.x, "fy": f.y, "t": moved, "cd": cd, "cs": cs}
	if go:
		keep["go"] = 1
	if walled:
		keep["w"] = 1
	c["fm"] = keep
	return {"k": key, "roles": role_of, "specs": specs, "places": places, "falls": falls, "foes": foes,
			"point": point.id if point != null else -1, "target": target, "front": front, "lead": lead.id,
			"go": go, "line": bool(d.get("line", false))}


## 0.79: the wedge takes its next step toward `aim`: not yet let go, its point's place not yet at the
## foe, the pace of the slowest of its point and arms (at a run) gone by since its last, and every
## one of them within a tile of their place (else, after FORM_WAIT of those steps, without the
## stragglers).
static func _wedge_step(world, defs, members: Array, roles: Array, local: Array, at: Vector2i, f: Vector2i,
		pp: Vector2i, aim: Vector2i, moved: int) -> bool:
	if Combat.dist(aim, pp) <= 1:
		return false
	var pace := 0
	var formed := true
	for i in members.size():
		if roles[i] != "attack" or local[i] == NO_PLACE:
			continue
		var m = members[i]
		pace = maxi(pace, int(ceil(Combat._pace(defs, m) / Combat._charge(defs, m, world))))
		if Combat.dist(m.pos, tile(at, f, local[i])) > 1:
			formed = false
	var since: int = world.time - moved
	if since < pace or (not formed and since < pace * FORM_WAIT):
		return false
	var nxt: Vector2i = pp + dir8(aim - pp)
	return world.map.in_bounds(nxt) and world.map.walkable(nxt)


## The facing kept, unless the new way is a right angle or more round from it (or none is kept).
static func _turn(kept: Vector2i, now: Vector2i) -> Vector2i:
	if kept == Vector2i.ZERO:
		return now
	return kept if Vector2(kept).normalized().dot(Vector2(now).normalized()) > 0.5 else now


## The other side's leader among the foes (by `leader_of` on the nearest of them), or null.
static func _their_leader(world, defs, foes: Array, from):
	var n = Lazy.l(TEAM).nearest(from.pos, foes)
	if n == null or n.kind != "person":
		return null
	var l = leader_of(world, defs, n)
	return l if l != null and foes.has(l) else null


## A tile to stand on for a place at `p`: itself if it can be stood on (walkable, no building but
## cover on it) and nobody else's place; else the nearest such within SNAP (the frame's order of
## search, so the same every time); (-1, -1) for none.
static func _stand(world, defs, p: Vector2i, used: Dictionary) -> Vector2i:
	if _standable(world, defs, p) and not used.has(p):
		return p
	for rad in range(1, SNAP + 1):
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if maxi(absi(dx), absi(dy)) != rad:
					continue
				var q := p + Vector2i(dx, dy)
				if _standable(world, defs, q) and not used.has(q):
					return q
	return Vector2i(-1, -1)


static func _standable(world, defs, p: Vector2i) -> bool:
	if not world.map.in_bounds(p) or not world.map.walkable(p):
		return false
	var s = world.structure_at(p)
	return s == null or float(defs.get_def("structures", String(s.type)).get("cover", 0.0)) > 0.0


# --- the round -------------------------------------------------------------------------------------

## Someone's round in their side's formation (Combat._person_round, after the method is settled,
## before Team's ways): true when the round was taken here. False (the round as before) for Loose,
## no leader in the fight, nobody to face, no place for them, pressed hand to hand, giving ground,
## a foe within their role's `engage`, a flank once the front is met, the wedge's point with no
## leader of theirs to drive at.
static func round(world, defs, e, intent: Dictionary, candidates: Array, method: String, range: int, stepping: bool) -> bool:
	if e.kind != "person" or stepping or e.action != null or String(intent.get("target", "")) == "none":
		return false
	var lead = leader_of(world, defs, e)
	if lead == null:
		return false
	var lay := layout(world, defs, lead)
	if lay.is_empty() or not lay.places.has(e.id) or Combat.pressed(world, e):
		return false
	var Team = Lazy.l(TEAM)
	var r := String(lay.roles[e.id])
	var spec: Dictionary = lay.specs[r]
	var f = Team.nearest(e.pos, lay.foes)
	if f == null:
		return false
	var df := Combat.dist(f.pos, e.pos)
	var c: Dictionary = e.combat
	if r == "attack" and bool(lay.go):
		# 0.79: let go, those who go in hard fight as their stance has it (the point at their leader)
		if not c.has("went"):
			c["went"] = 1
			world.record("went_in", [e.id], {"form": String(lay.k)})
		if int(lay.point) == e.id and bool(spec.get("drives", false)):
			var t = lay.target
			if t != null and t.alive and t.pos != null:
				Team._go_for(world, defs, e, t, method, range)
				return true
		return false
	var engage := int(spec.get("engage", 1))
	if engage > 0 and df <= engage:
		return false
	if bool(spec.get("with_front", false)) and bool(lay.front):
		return false
	var place: Vector2i = lay.places[e.id]
	if spec.has("fall_back") and lay.falls.has(e.id) and df <= int(spec.fall_back.within):
		place = lay.falls[e.id]
	var ctx: Dictionary = Team.context(world, defs, e) if e.id != world.pc else NONE
	var in_reach: bool = Team._strike_in_reach(world, defs, e, candidates, method, range, ctx)
	if e.pos == place:
		if in_reach:
			c.erase("hold")
		else:
			c["hold"] = true
			c["move"] = 0
			if bool(lay.line) and not c.has("hl"):
				c["hl"] = 1   # 0.79: said once, the first time they hold their place in the line
				world.record("holds_line", [e.id], {"form": String(lay.k)})
		return true
	if in_reach and not Combat.is_shot(Combat.weapon_of(defs, e, method)):
		return true   # a foe in hand's reach: stand and strike
	c.erase("hold")
	Combat._step_toward(world, defs, e, place, 0)
	return true


## 0.79: `e` has a place in their side's formation now (not Loose): Team's Aggressive wait is the
## formation's to keep, not theirs (the formation is the going in together).
static func in_formation(world, defs, e) -> bool:
	return e != null and e.kind == "person" and place_of(world, defs, e).x >= 0


## The place `e` has in their side's formation now (-1, -1 for none): the screen and the checks.
static func place_of(world, defs, e) -> Vector2i:
	var lead = leader_of(world, defs, e)
	if lead == null:
		return Vector2i(-1, -1)
	var lay := layout(world, defs, lead)
	return lay.places.get(e.id, Vector2i(-1, -1)) if not lay.is_empty() else Vector2i(-1, -1)
