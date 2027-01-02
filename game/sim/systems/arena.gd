extends RefCounted
## 0.66: the Arena (playtest: a segregated pretend fight on the phone: "the PC with their current
## gear, plus their village's fighters, against opponents. Rinse and repeat. ZERO effect on the real
## world"). A bout is fought on a World of its own, made here from the real one and never saved:
## a small ground (a field, a palisade, woods, a bridge over a river, or a copy of the land round
## the homestead), copies of the chosen people (new ids, their gear, skills, spells, stance), and
## the opponents. The screen (view/arena_view.gd) swaps it in while the Arena is open and the real
## world back on leaving; nothing here writes to the real world, and Store refuses to save a world
## whose `arena` is set (World.arena).
##
## Setup (a Dictionary): `ground` (GROUNDS), `foe` (FOES), `side` (the real ids of who fights for
## you: the player and their household's fighters), `tuning` ({attack_speed, charge_speed}:
## Combat.tune's knobs, set on the arena's world only), `bout` (a number: each bout its own seed),
## `formation` (0.67), `stances` (0.68: real id -> {intent, method}, the copies' for this match).
##
## The arena's world (World.arena): {ground, foe, start, sides: {you: [ids], foe: [ids]}, real:
## {arena id: real id}, ended: "" (set by the screen: "fled")}. `over` says when a bout is done,
## `summary` what happened in it (from the arena's own event log).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Places := preload("res://sim/systems/places.gd")
const Threat := preload("res://sim/systems/threat.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Explore := preload("res://sim/systems/explore.gd")

const GROUNDS := ["field", "palisade", "woods", "home", "bridge"]
const FOES := ["band", "wolves", "boar", "dead", "caster", "mirror"]
const SIZE := 30                 # a made-up ground is SIZE x SIZE tiles
const HOME_SIZE := 32            # the land cut round the homestead (within the bubble's 40 + 8 corner to corner)
const GAP := 11                  # tiles between the two sides at the start (within Combat.NEAR: they see each other)
const BEAST_GAP := 6             # 0.67.1: ...and a pack or a sounder, out of cover nearer
const BOUT_MOST := 40 * 60       # game seconds: a bout still going after this is a draw ("time")
const QUIET := 6 * 60            # ...and one where nobody has struck for this long is over ("quiet": both standing off)
const START := 12 * 3600 + 5 * 60   # the bout begins at 12:05 on the real world's day: daylight, and no hour's turn inside BOUT_MOST
const ID_GAP := 100000           # the arena's ids start this far past the real world's (no id the two share)
const SIDE_MOST := 12            # the most fighters offered for your side
const SIDE_DEFAULT := 5          # ...and how many of the best are in it at first
const SKILL_WORTH := 0.05        # a level of fighting skill adds this to a fighter's worth (see _worth)
const WOLF_PACK := 99            # an arena pack is never put off by company (Combat.safe_from_animals reads ai.pack)
const KEEP_AI := ["traits", "traits_from_map", "wear", "hand", "tool", "bolt", "lore", "lore_from_map", "look",
		"unweave_off", "hard", "nature", "map_build", "plans", "formation", "cards", "card"]   # what of a person's memory the copy keeps: how they fight and look

const LABELS := {
	"field": "Open field", "palisade": "Behind a palisade", "woods": "Woods", "home": "Your home", "bridge": "Bridge over a river",
	"band": "Bandit band", "wolves": "Wolf pack", "boar": "Wild boars", "dead": "Restless dead", "caster": "Band with a caster",
	"mirror": "Mirror match",
}


static func label(id: String) -> String:
	return String(LABELS.get(id, id.capitalize()))


## Who can fight for your side: the player, then their household's people of fighting age
## (Threat.fighter: grown, not the risen dead; 0.72: the old too, for less), the best first, at most SIDE_MOST.
static func fighters(real, defs) -> Array:
	var pc = real.pc_entity()
	var out := []
	if pc != null and pc.alive:
		out.append(pc)
	var home := Places.home_id(real, pc) if pc != null else ""
	var rest := []
	if home != "":
		for e in Places.members(real, home):
			if e != pc and e.kind == "person" and e.alive and Threat.fighter(real, defs, e) > 0.0:
				rest.append(e)
	rest.sort_custom(func(a, b):
		var fa := Threat.fighter(real, defs, a)
		var fb := Threat.fighter(real, defs, b)
		return fa > fb or (fa == fb and a.id < b.id))
	out.append_array(rest.slice(0, SIDE_MOST - out.size()))
	return out


## The side as it starts: the player and the SIDE_DEFAULT best of the household.
static func default_side(real, defs) -> Array:
	var ids := []
	for e in fighters(real, defs).slice(0, SIDE_DEFAULT + 1):
		ids.append(e.id)
	return ids


## A new world for one bout. `real` is read, never written.
static func build(real, defs, setup: Dictionary) -> World:
	var ground := String(setup.get("ground", "field"))
	if not ground in GROUNDS:
		ground = "field"
	var foe := String(setup.get("foe", "band"))
	if not foe in FOES:
		foe = "band"
	var bout := int(setup.get("bout", 1))
	var made: Dictionary = home_ground(real, defs) if ground == "home" else made_ground(defs, ground, int(setup.get("rows_more", 0)))
	var src: Dictionary = made.src
	var w := World.new()
	w._defs = defs
	w.world_seed = int(hash([int(real.world_seed), int(real.time), bout, ground, foe]) & 0x7fffffff)
	w.rng.seed = w.world_seed
	w.time = Clock.day(int(real.time)) * Clock.DAY + START
	w.founded_utc = String(real.founded_utc)
	w.next_id = int(real.next_id) + ID_GAP
	w.attach(defs, String(src.meta.id), src)
	var weather: Dictionary = real.weather.duplicate(true)
	weather["day"] = Clock.day(w.time)
	w.weather = weather
	w.people_placed = true
	w.tuning = {}
	var tune: Dictionary = setup.get("tuning", {})
	for k in ["attack_speed", "charge_speed"]:
		w.tuning[k] = clampf(float(tune.get(k, 1.0)), 0.25, 3.0)
	# the household's place (and, for a mirror, the other's): what makes housemates of them
	var pc_real = real.pc_entity()
	var home_name := "Home"
	var real_home := Places.home_id(real, pc_real) if pc_real != null else ""
	if real_home != "" and real.place_ids.has(real_home) and real.entities.has(int(real.place_ids[real_home])):
		home_name = String(real.entities[int(real.place_ids[real_home])].name)
	var home := Entity.new()
	home.id = w.new_id()
	home.kind = "place"
	home.name = home_name
	w.homestead = w.add(home).id
	w.place_ids = {"homestead": w.homestead}
	var cw := Explore.cells_w(w.map)
	var ch := Explore.cells_h(w.map)
	var seen := PackedByteArray()
	seen.resize(cw * ch)
	seen.fill(255)
	home.ai["seen"] = Explore.encode(seen, cw, ch)   # the whole ground is in sight from the start
	for s in made.structures:
		var st: Dictionary = w.add_structure(defs, String(s.type), Vector2i(int(s.pos[0]), int(s.pos[1])), float(s.get("fuel", 0.0)), false)
		for k in ["dir", "q"]:
			if s.has(k):
				st[k] = s[k]
	w.index_structures(defs)
	# your side
	var chosen: Array = setup.get("side", default_side(real, defs))
	var people := []
	for e in fighters(real, defs):
		if chosen.has(e.id):
			people.append(e)
	if people.is_empty() and pc_real != null:
		people.append(pc_real)
	if not people.has(pc_real) and pc_real != null:
		people.push_front(pc_real)   # the player is always in it
	var at_you: Vector2i = made.you
	var at_foe: Vector2i = made.foe
	if foe in ["wolves", "boar"]:
		# 0.67.1: beasts come out of cover nearer (BEAST_GAP): from GAP off, a pack walking in was
		# shot at for three minutes and broke before a bite (tools/arena_balance0671.gd)
		at_foe = at_you + (at_foe - at_you) * BEAST_GAP / GAP
	var spots := _formation(w, people.size(), at_you, -1 if at_foe.x > at_you.x else 1)
	var you := []
	var real_of := {}
	var stances: Dictionary = setup.get("stances", {})
	var draws: Dictionary = draws_for(real, defs, people, stances, setup.get("draws", {}))
	for i in people.size():
		var c := _copy(w, defs, people[i], spots[i])
		_home_bond(w, c, w.homestead)
		if set_stance(defs, c, stances.get(people[i].id, stances.get(str(people[i].id), {}))):
			fit_hand(defs, c, String(c.stance.method))
		draw_into(w, defs, c, draws.get(people[i].id, []), people[i] == pc_real)
		if people[i] == pc_real:
			w.pc = c.id
		you.append(c)
		real_of[c.id] = people[i].id
	w.lineage = [{"id": w.pc, "from": w.time, "until": -1}]
	# 0.67: the player leads their side (the arena's home is theirs to head), in the formation chosen
	home.ai["head"] = w.pc
	var form := String(setup.get("formation", ""))
	var pc_copy = w.pc_entity()
	if pc_copy != null and form != "" and defs.has("formations", form):
		pc_copy.ai["formation"] = form
	_copy_opinions(real, w, people, you)
	# the opponents, matched to your side (0.67.1: `_opponents`, `matching` says how)
	var facing := 1 if at_foe.x > at_you.x else -1
	var made_foes := _opponents(w, defs, real, foe, people, you, at_foe, facing, setup.get("even", {}))   # (`even`: tools/arena_balance0671's sweep)
	var foes: Array = made_foes.foes
	var foe_ids := []
	for f in foes:
		foe_ids.append(f.id)
	var you_ids := []
	for c in you:
		you_ids.append(c.id)
	w.arena = {"ground": ground, "foe": foe, "bout": bout, "start": w.time, "sides": {"you": you_ids, "foe": foe_ids}, "real": real_of, "ended": "",
			"matching": made_foes.matching}
	# they come on: every opponent goes for the nearest of your side; 0.67.1 (playtest: "sometimes
	# when I start bouts, the fight starts immediately, and sometimes I have to push the fight
	# toggle"): and your side goes for theirs, the player too, whatever the range (`minute` keeps it so)
	for f in foes:
		var t = _nearest(f, you)
		if t != null:
			Combat.engage(w, defs, f, t)
	for c in you:
		_keep_on(w, defs, c, foes)
	w.arena["roster"] = roster(w, defs)
	return w


## 0.68 (playtest: "Arena should also let me change the stance of people in my team as part of
## the setup"): the stance a copy fights this match in (setup `stances`: real id -> {intent,
## method}), on the copy only: the real person is never changed. Any intent; a method only if they
## can fight that way (Stances.method_scores: a sling for ranged, a bolt for magic), else their
## own. False if it was left as it was.
static func set_stance(defs, c, want) -> bool:
	if not (want is Dictionary) or want.is_empty():
		return false
	if want.has("card"):
		# 0.75: one of the player's stance cards (their copy keeps the cards: KEEP_AI), for this match
		var list = c.ai.get("cards")
		var i := int(want.card)
		if list is Array and i >= 0 and i < list.size() and list[i] is Dictionary:
			c.ai["card"] = i
			c.stance = Lazy.l("res://sim/systems/cards.gd").derive(list[i])
			return true
		return false
	c.ai.erase("card")   # (0.75: a stance chosen for the match is a preset)
	var intent := String(want.get("intent", c.stance.get("intent", "defensive")))
	var method := String(want.get("method", c.stance.get("method", "melee")))
	if not defs.has("intents", intent) or not usable(defs, c, method):
		return false
	c.stance = {"intent": intent, "method": method}
	return true


## 0.68.1 (the designer: "when a person's stance changes, their weapon switches automatically to
## match"): the copy takes up what the method fights with: melee the best hand weapon and ranged
## the best bow or sling (a piece chosen at home for that hand is let go: the best for the stance
## is taken up), magic the best caster carried (a staff or an idol: the least cost) in hand.
static func fit_hand(defs, c, method: String) -> void:
	var h = c.ai.get("hand")
	if method in ["melee", "ranged"] and h is Dictionary:
		h.erase(method)
	if method != "magic":
		return
	var best := ""
	var best_m := INF
	for st in c.inventory:
		var d: Dictionary = defs.get_def("items", String(st.item))
		if not d.has("caster"):
			continue
		var mult := float(d.caster.get("mult", 1.0))
		if mult < best_m or (mult == best_m and String(st.item) < best):
			best_m = mult
			best = String(st.item)
	if best != "":
		c.ai[Lazy.l("res://sim/systems/tools.gd").SLOT] = best


# --- 0.68.1: the armoury's arms for the match -----------------------------------------------------
# (the designer: "they may draw any weapons and armour currently in the household's ARMOURY for the
# match (copies only; the real stores untouched; offer the best-fitting automatically and let a
# tap swap)"). Setup `draws`: real id -> [[item, grade], ...] chosen for them (an empty list: none);
# anyone not named is offered the best-fitting by `offer`. What one draws, another can't (the
# armoury holds so many), in the side's order, the player first.

## What the household's armouries hold now: [[item, grade, qty]], weapons, armour and shields.
static func armoury_stock(real, defs) -> Array:
	var pc = real.pc_entity()
	if pc == null:
		return []
	var by := {}
	var order := []
	for s in Places.armouries(real, defs, Places.home_area(real, pc)):
		for st in s.storage:
			var key := [String(st.item), int(st.get("q", 0))]
			if not by.has(key):
				by[key] = 0
				order.append(key)
			by[key] += int(st.qty)
	var out := []
	for k in order:
		if int(by[k]) > 0:
			out.append([k[0], k[1], int(by[k])])
	return out


## How good a piece is for what it's drawn for: a weapon by its die (a grade two faces), armour
## and a shield by their points (a grade one more).
static func _piece_worth(defs, item: String, q: int) -> float:
	var d: Dictionary = defs.get_def("items", item)
	if d.has("weapon"):
		var dmg := String(d.weapon.get("damage", "d4"))
		var n: int = int(dmg.get_slice("d", 0)) if dmg.get_slice("d", 0) != "" else 1
		return float(n * int(dmg.get_slice("d", 1)) + 2 * q)
	if int(d.get("block", 0)) > 0:   # 1.7: as it blocks
		return float(Lazy.l("res://sim/systems/arms.gd").block_of(defs, item, q))
	return float(d.get("armour", d.get("block", 0))) + (0.5 * q if float(d.get("armour", d.get("block", 0))) > 0.0 else 0.0)


## What a piece is drawn as: "melee" / "ranged" (a weapon of that kind), "shield", "armour:<slot>", or "".
static func piece_use(defs, item: String) -> String:
	var d: Dictionary = defs.get_def("items", item)
	if d.has("weapon") and not d.has("light"):
		return String(d.weapon.get("kind", "melee"))
	if float(d.get("block", 0)) > 0.0:
		return "shield"
	if float(d.get("armour", 0)) > 0.0 and String(d.get("slot", "")) != "":
		return "armour:" + String(d.slot)
	return ""


## The best-fitting the armoury (`left`: [[item, grade, qty]]) offers `e` for `method`: a better
## weapon of the method's kind than they carry, and for each slot armour better than theirs.
static func offer(defs, e, method: String, left: Array) -> Array:
	var have := {}   # use -> the best carried's worth
	for st in e.inventory:
		var u := piece_use(defs, String(st.item))
		if u != "":
			have[u] = maxf(float(have.get(u, 0.0)), _piece_worth(defs, String(st.item), int(st.get("q", 0))))
	var best := {}   # use -> [worth, item, grade]
	for k in left:
		if int(k[2]) <= 0:
			continue
		var u := piece_use(defs, String(k[0]))
		if u == "" or (u in ["melee", "ranged"] and u != method) or u == "shield":
			continue
		var v := _piece_worth(defs, String(k[0]), int(k[1]))
		if v > float(have.get(u, 0.0)) and (not best.has(u) or v > float(best[u][0])):
			best[u] = [v, String(k[0]), int(k[1])]
	var uses := best.keys()
	uses.sort()
	return uses.map(func(u): return [best[u][1], best[u][2]])


## Who draws what: `chosen` (real id -> list) as given while the armoury holds it, else `offer`.
static func draws_for(real, defs, people: Array, stances: Dictionary, chosen: Dictionary) -> Dictionary:
	var left: Array = armoury_stock(real, defs).map(func(k): return k.duplicate())
	var out := {}
	if left.is_empty():
		return out
	for e in people:
		var want = chosen.get(e.id, chosen.get(str(e.id)))
		if want == null:
			var st: Dictionary = stances.get(e.id, stances.get(str(e.id), {}))
			var method := String(st.get("method", e.stance.get("method", "melee"))) if st is Dictionary and not st.is_empty() else String(e.stance.get("method", "melee"))
			want = offer(defs, e, method, left)
		var got := []
		for p in want:
			for k in left:
				if String(k[0]) == String(p[0]) and int(k[1]) == int(p[1]) and int(k[2]) > 0:
					k[2] = int(k[2]) - 1
					got.append([String(p[0]), int(p[1])])
					break
		out[e.id] = got
	return out


## The drawn pieces into the copy's pack (made for the match: the real armoury keeps its own); the
## armour worn first (the player's by their choice of it, as Wear does; a villager's as when a fight
## starts: Clothes.arm_up), the weapon taken up by the best-for-the-stance rule.
static func draw_into(w, defs, c, got: Array, is_pc: bool) -> void:
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	if not is_pc:
		c.ai[Needs.ARMED] = []
	for p in got:
		var item := String(p[0])
		Inventory.add(c.inventory, item, 1, 0.0, int(p[1]))
		if w != null:   # (0.69.1: none for `preview`'s copy, in no world)
			w.ledger_change(item, 1)
		var u := piece_use(defs, item)
		if is_pc and u.begins_with("armour:"):
			var wear: Dictionary = c.ai.get("wear", {})
			wear[u.get_slice(":", 1)] = [item, int(p[1])]
			c.ai["wear"] = wear
		elif u in ["melee", "ranged"] and c.ai.get("hand") is Dictionary:
			c.ai.hand.erase(u)


## 0.69.1 (playtest: "tapping a person shows the equipment they'll use... verify he can SEE the
## gear"): `e` as their copy will be in a match, for the setup's sheet to show: made as `build` makes
## it (the stance chosen `want`, its weapon taken up by `fit_hand`, the armoury's `drawn` pieces
## carried and worn by `draw_into`), in no world and touching nothing of the real one.
static func preview(defs, e, want, drawn: Array, is_pc: bool) -> Entity:
	var c := Entity.new()
	var problems := []
	c.load_dict(e.to_dict().duplicate(true), defs, problems)
	c.combat = {}
	var ai := {}
	for k in KEEP_AI:
		if c.ai.has(k):
			ai[k] = c.ai[k]
	c.ai = ai
	if set_stance(defs, c, want):
		fit_hand(defs, c, String(c.stance.method))
	draw_into(null, defs, c, drawn, is_pc)
	return c


## They can fight this way (a weapon or a bolt for it: Stances.method_scores' -1 is "can't").
static func usable(defs, e, method: String) -> bool:
	if not defs.has("methods", method):
		return false
	return float(Lazy.l("res://sim/systems/stances.gd").method_scores(defs, e).get(method, -1.0)) >= 0.0


## Combat.tune's knobs on the arena's world (never the real one): clamped to 0.25..3.
static func set_tuning(w, tuning: Dictionary) -> void:
	for k in ["attack_speed", "charge_speed"]:
		if tuning.has(k):
			w.tuning[k] = clampf(float(tuning[k]), 0.25, 3.0)


# --- the grounds ---------------------------------------------------------------------------------

## A made-up ground: {src: {meta, rows}, structures: [{type, pos}], you, foe}. 1.0 (vision_no_black):
## `more` rows of the same ground above it and as many below (the dream's Vision asks for them, so a
## tall phone screen never shows past the ground's edge), everything on it moved down by as much.
static func made_ground(defs, ground: String, more := 0) -> Dictionary:
	var rows := []
	var mid := SIZE / 2
	for y0 in SIZE + 2 * more:
		var y := y0 - more
		var row := ""
		for x in SIZE:
			var ch := "."
			if ground == "field" and posmod(x * 7 + y * 3, 23) == 0:
				ch = ","   # a few meadow flowers
			elif ground == "woods":
				# trees thick between the sides, thinner behind them; the start columns clear
				var k := (x * 37 + y * 101 + (x * y) % 13) % 100
				var between := x >= mid - 5 and x <= mid + 4
				if (between and k < 45) or (not between and k < 18):
					ch = "T"
				if absi(x - (mid - GAP / 2 - 1)) <= 1 or absi(x - (mid + GAP / 2)) <= 1:
					ch = "."
			elif ground == "bridge":
				if x >= mid - 1 and x <= mid + 1:
					ch = "~"
				elif x == mid - 2 or x == mid + 2:
					ch = "r" if (y * 5) % 7 < 3 else "."
			row += ch
		rows.append(row)
	var structures := []
	var you := Vector2i(mid - GAP / 2 - 1, mid)
	var foe := Vector2i(mid + GAP / 2, mid)
	if ground == "palisade" and defs.has("structures", "palisade_ns"):
		# a wall three tiles in front of your side, a gate's gap in the middle
		var wx := you.x + 3
		for y0 in [mid - 7, mid - 4, mid + 2, mid + 5]:
			structures.append({"type": "palisade_ns", "pos": [wx, y0]})
	elif ground == "bridge":
		var deck := "timber_bridge" if defs.has("structures", "timber_bridge") else ""
		if deck != "":
			for y in [mid - 1, mid]:
				for x in range(mid - 1, mid + 2):
					structures.append({"type": deck, "pos": [x, y]})
	if more > 0:
		you.y += more
		foe.y += more
		for st in structures:
			st.pos = [int(st.pos[0]), int(st.pos[1]) + more]
	var meta := {"id": "arena_" + ground, "label": label(ground), "size": [SIZE, SIZE + 2 * more], "spawn": [you.x, you.y],
			"places": [], "structures": [], "people": [], "gates": []}
	return {"src": {"meta": meta, "rows": PackedStringArray(rows)}, "structures": structures, "you": you, "foe": foe}


## The land round the homestead, cut from the real map: its ground as it is now (worked ground
## included), the structures standing wholly inside the cut (fires with their fuel, stores empty),
## the homestead's area (so it is a place, as at home: wild beasts keep out of the yard). Your
## side starts in the middle of it, the opponents GAP tiles out in the most open direction.
static func home_ground(real, defs) -> Dictionary:
	var pc = real.pc_entity()
	var home := Places.home_id(real, pc) if pc != null else ""
	var area: Rect2i = Places.area(real, home) if home != "" else Rect2i()
	var centre: Vector2i = area.get_center() if area.size != Vector2i.ZERO else (pc.pos if pc != null and pc.pos != null else real.map.spawn)
	var n := mini(HOME_SIZE, mini(real.map.width, real.map.height))
	var x0 := clampi(centre.x - n / 2, 0, real.map.width - n)
	var y0 := clampi(centre.y - n / 2, 0, real.map.height - n)
	var chars := {}
	for t in defs.ids("terrain"):
		chars[t] = String(defs.get_def("terrain", t).char)
	var rows := []
	for y in n:
		var row := ""
		for x in n:
			row += String(chars.get(real.map.terrain_at(Vector2i(x0 + x, y0 + y)), "."))
		rows.append(row)
	var structures := []
	var cut := Rect2i(x0, y0, n, n)
	for s in real.structures:
		var d: Dictionary = defs.get_def("structures", String(s.type))
		var fp: Array = d.get("footprint", [1, 1])
		var r := Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))
		if not cut.encloses(r):
			continue
		var c := {"type": String(s.type), "pos": [r.position.x - x0, r.position.y - y0]}
		if s.has("fuel"):
			c["fuel"] = float(s.fuel)
		for k in ["dir", "q"]:
			if s.has(k):
				c[k] = s[k]
		structures.append(c)
	var places := []
	if area.size != Vector2i.ZERO:
		var a := area.intersection(cut)
		places.append({"id": "homestead", "label": "Home", "area": [a.position.x - x0, a.position.y - y0, a.size.x, a.size.y]})
	var mid := centre - Vector2i(x0, y0)
	var foe := mid + Vector2i(GAP, 0)
	var best := -1
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var p: Vector2i = mid + dir * GAP
		var open := 0
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var q := p + Vector2i(dx, dy)
				if q.x >= 0 and q.y >= 0 and q.x < n and q.y < n and real.map.walkable(q + Vector2i(x0, y0)):
					open += 1
		if p.x >= 1 and p.y >= 1 and p.x < n - 1 and p.y < n - 1 and open > best:
			best = open
			foe = p
	var sig := ("|".join(PackedStringArray(rows))).md5_text().substr(0, 10)
	var meta := {"id": "arena_home_" + sig, "label": label("home"), "size": [n, n], "spawn": [mid.x, mid.y],
			"places": places, "structures": [], "people": [], "gates": []}
	return {"src": {"meta": meta, "rows": PackedStringArray(rows)}, "structures": structures, "you": mid, "foe": foe}


# --- people --------------------------------------------------------------------------------------

## A copy of a real person for the arena: a new id, everything they carry, know and are (skills,
## spells, attributes, stance, injuries, needs as they are), fresh for the bout (HP full, Strength
## back, no action, no fight, no break), their memory kept only for how they fight and look.
static func _copy(w, defs, src, pos: Vector2i) -> Entity:
	var e := Entity.new()
	var problems := []
	e.load_dict(src.to_dict(), defs, problems)
	e.id = w.new_id()
	e.pos = pos
	e.bed = null
	e.tier = 1
	e.action = null
	e.combat = {}
	e.t2 = {}
	e.in_break = false
	e.break_state = {}
	e.moodlets = []
	e.glow = {}
	e.keep_until = 0
	e.hostile = false
	e.persistent = true
	e.offers_work = {}
	var ai := {}
	for k in KEEP_AI:
		if e.ai.has(k):
			ai[k] = e.ai[k]
	e.ai = ai
	e.attributes["strength"] = int(e.attributes.get("strength", 10)) + int(e.wounds)
	e.wounds = 0
	e.hp = e.hp_max
	for s in e.inventory:
		w.ledger_change(String(s.item), int(s.qty))
	w.add(e)
	return e


static func _home_bond(w, e, place_id: int) -> void:
	w.bonds.append({"id": w.new_id(), "type": "home", "a": e.id, "b": place_id, "since": w.time - Clock.year_seconds(w._defs.config.calendar), "state": {}})
	w.touch_bonds()
	w._home_cache = {}


## What the real people think of each other, between their copies.
static func _copy_opinions(real, w, people: Array, copies: Array) -> void:
	for i in people.size():
		for j in people.size():
			if i == j:
				continue
			var k := Vector2i(people[i].id, people[j].id)
			if real.opinions.has(k):
				w.opinions[Vector2i(copies[i].id, copies[j].id)] = float(real.opinions[k])


## What one fighter is worth (0.66's measure, kept for the band's leader): Threat.fighter's
## (the weapon's die, armour) x their training (1 + SKILL_WORTH a level of their best fighting
## skill, to 20).
static func _worth(w, defs, e) -> float:
	return Threat.fighter(w, defs, e) * (1.0 + SKILL_WORTH * _skill(e))


static func _skill(e) -> float:
	var best := 0.0
	for sk in ["melee", "ranged", "magic"]:
		best = maxf(best, float(e.skills.get(sk, 0.0)))
	return minf(best, 20.0)


# --- 0.67.1: matching the opponents to your side ---------------------------------------------------
# (playtest: "Opponents need more balance... The bandit bands constantly get their ass kicked... I
# still one-shot boars... DO that for all the opponents - if I pick 'Boar' but bring my whole
# village, spawn a pack of boars.") A side's fight is measured as Lanchester had it for a melee of
# many: what it deals a second (each fighter's best blow, in hand or by their stance, against the
# other side's armour one by one: dice, quality, skill, a shot's chance to land, the cadence; a bolt
# goes through armour) times what it can take (HP and Strength, every one of it). The opponents
# are made, a step at a time, until theirs reaches EVEN[kind] x yours: first more of them (up to
# `_cap`: about twice your side, never fewer than three to pick from), then better armed and
# armoured (bands and the dead, one fighter's kit at a time) or fiercer (beasts: a harder bite, a
# tougher hide), then more of them to FOES_MOST, then more skilled (bands) or bigger (beasts).
# EVEN is what the many-match measurements (tools/arena_balance0671.gd on the player's world)
# showed it takes for your side to win about half (45-65%) with losses on both sides.

const FOES_MOST := 16
## Their fight over yours that makes an even match, by kind, for a side of one, three and six
## (between them, the nearest two weighed; past six, six's): the estimate leaves out nerve's
## cascade (a side checks at its first loss and at half) and who strikes first, which favour a
## side of a few hard hitters and a side that shoots as the other walks in.
const EVEN := {"band": [1.6, 1.75, 3.0], "caster": [1.8, 1.6, 2.52], "wolves": [3.5, 3.2, 3.5], "boar": [2.8, 3.15, 4.6], "dead": [1.6, 1.5, 2.45]}
const EVEN_AT := [1, 3, 6]
## 0.68: EVEN for a side that all shoots (bows, slings, bolts), a band's kinds only: such a side met
## by a band of iron and armour lost 6 of 7 on the phone at EVEN (armour takes most of every arrow,
## and archers caught hand to hand have axes or bare hands), and the band now gathers and comes on
## together instead of being shot a few at a time. Measured on the player's household (five of six
## shooting; his best three, two shooting) with tools/arena_balance068.gd; a side is weighed between
## EVEN and this by its share. One alone is EVEN's (a lone archer is no line of them: Team.volley).
## The three-a-side figure is an extrapolation from two in three, so it is low.
const EVEN_SHOT := {"band": [1.6, 0.4, 0.55], "caster": [1.8, 0.4, 0.43]}
const GEAR := ["spear", "hide_cloak", "iron_spear", "iron_cap", "quilted_jerkin"]   # a band's kit, a step at a time
## 0.68 (playtest: thirteen alike, every one in iron and armour 4): how far down GEAR each of a band
## goes, by their place in it: a band is a few well found, some middling, and some in what they
## stood up in (a spear and a cloak). The matching makes up the rest in numbers and skill.
const KIT_MOST := [5, 3, 5, 2, 4, 3, 5, 2, 4]

static func kit_most(i: int) -> int:
	return int(KIT_MOST[i % KIT_MOST.size()])
const DEAD_GEAR := ["club", "spear", "iron_spear"]       # the risen take up what was buried with them
const SKILL_STEP := 3.0
const SKILL_MOST := 45.0
const FIERCE_MOST := 4     # a beast's bite: + this much at most (ai.fierce: Combat.weapon_of), and its nerve as much
const NERVE_MOST := 18     # Willpower no step takes anyone past
const HIDE_STEP := 3       # ...and HP added a step (bigger beasts), BIG_STEPS at most
const BIG_STEPS := 4


## What `e` deals a game second on average to someone of armour `arm`: the better of a blow in
## hand and what their stance fights with (a shot by its chance to land).
static func _rate(w, defs, e, arm: int) -> float:
	if e.kind == "animal":
		var bite: Dictionary = Combat.weapon_of(defs, e, "melee")
		return _expect(String(bite.damage), int(bite.get("bonus", 0)), arm) / float(Combat.strike_seconds(defs, w))
	var best := _rate_by(w, defs, e, "melee", arm)
	var m := Combat.effective_method(w, defs, e)
	if m != "melee":
		best = maxf(best, _rate_by(w, defs, e, m, arm))
	return best


static func _rate_by(w, defs, e, mm: String, arm: int) -> float:
	var wpn: Dictionary = Combat.weapon_of(defs, e, mm)
	var shot := Combat.is_shot(wpn)
	var bonus := int(wpn.get("bonus", 0)) + Combat._skill_bonus(defs, e, mm)
	var through := 0 if Combat.is_spell_blow(wpn) else arm
	var hit := _aim(defs, e, mm) if shot else 1.0
	return _expect(String(wpn.get("damage", "d4")), bonus, through) * hit / float(Combat.strike_seconds(defs, w, shot, e))   # (0.72: an elder's slower blows)


## A shot's chance at someone four tiles off (Combat.hit_chance's terms, no cover).
static func _aim(defs, e, method: String) -> float:
	var magic := method == "magic"
	var p: float = Combat.AIM_BASE + Combat.AIM_PER_LEVEL * Lazy.l("res://sim/systems/work.gd").effective_level(defs, float(e.skills.get("magic" if magic else "ranged", 0.0)))
	p += Combat.AIM_PER_ATTR * float(int(e.attributes.get("willpower" if magic else "dexterity", 10)) - 10)
	p -= Combat.AIM_PER_TILE * 2.0 + Combat.AIM_PERSON
	return clampf(p, Combat.AIM_LEAST, Combat.AIM_MOST)


## The mean of max(0, dice + bonus - arm): "2d6", "d8".
static func _expect(dice: String, bonus: int, arm: int) -> float:
	var parts := dice.to_lower().split("d")
	var n := maxi(1, int(parts[0]) if parts[0] != "" else 1)
	var sides := maxi(1, int(parts[1]) if parts.size() > 1 else 4)
	var dist := {0: 1.0}
	for i in n:
		var next := {}
		for s in dist:
			for f in range(1, sides + 1):
				next[s + f] = float(next.get(s + f, 0.0)) + float(dist[s]) / float(sides)
		dist = next
	var out := 0.0
	for s in dist:
		out += float(dist[s]) * float(maxi(0, int(s) + bonus - arm))
	return out


## What one fighter can take: HP, then Strength (Cairn), the Strength as far as their nerve holds
## (a beast brought to 0 HP, a person too, checks it: d20 under Willpower, or they run).
static func _tough(e) -> float:
	var hold := clampf(float(int(e.attributes.get("willpower", 10))) / 20.0, 0.05, 1.0)
	return float(e.hp_max) + float(e.attributes.get("strength", 10)) * hold


## Side `a`'s fight against side `b`: what it deals a second (against b's armour, one by one) x
## what it can take.
static func power(w, defs, a: Array, b: Array) -> float:
	if a.is_empty() or b.is_empty():
		return 0.0
	var arms := []
	for o in b:
		arms.append(int(Combat.armour_of(defs, o, w)))
	var deal := 0.0
	var take := 0.0
	for e in a:
		var r := 0.0
		for arm in arms:
			r += _rate(w, defs, e, int(arm))
		deal += r / float(arms.size())
		take += _tough(e)
	return deal * take


## How many to field before they are armed better: about twice your side (at least three, so a
## lone fighter can face a few), never more than FOES_MOST.
static func _cap(you: Array) -> int:
	return clampi(you.size() * 2 + 1, 3, FOES_MOST)


## The opponents of kind `foe`, matched to your side: {foes, matching}.
static func _opponents(w, defs, real, foe: String, people: Array, you: Array, at: Vector2i, facing: int, even_by := {}) -> Dictionary:
	var foes := []
	var share := float(shoot_share(w, defs, you)[0]) if foe in ["band", "caster"] else 0.0
	var even := float(even_by.get(foe, even_for(foe, you.size(), share) * float(even_by.get("scale", 1.0))))
	var made := {"added": 0, "gear": 0, "skill": 0.0, "fierce": 0, "bigger": 0}
	match foe:
		"mirror":
			var other := Entity.new()
			other.id = w.new_id()
			other.kind = "place"
			other.name = "Mirror"
			w.add(other)
			w.place_ids["mirror"] = other.id
			for i in people.size():
				var p: Vector2i = you[i].pos
				var q := Vector2i(w.map.width - 1 - p.x, p.y)
				var c := _copy(w, defs, people[i], _free_near(w, q))
				c.name = "Mirror %s" % people[i].name
				c.hostile = true
				_home_bond(w, c, other.id)
				foes.append(c)
			_copy_opinions(real, w, people, foes)
			made.added = foes.size()
		"wolves", "boar":
			foes = _beasts(w, defs, "boar" if foe == "boar" else "wolf", you, at, facing, even, 2 if foe == "wolves" else 1, made)
		"dead":
			foes = _dead(w, defs, you, at, facing, even, made)
		_:
			foes = _band(w, defs, you, at, facing, foe == "caster", even, made)
			_band_group(w, defs, foes)
	var yours := power(w, defs, you, foes)
	var theirs := power(w, defs, foes, you)
	var matching := {"yours": snappedf(yours, 0.001), "theirs": snappedf(theirs, 0.001), "even": even,
			"ratio": snappedf(theirs / maxf(yours, 0.0001), 0.001), "count": foes.size()}
	matching.merge(made)
	return {"foes": foes, "matching": matching}


## EVEN for `kind` and a side of `n`; for a band (0.68) by how much of the side shoots: `share`
## (0..1) of the way from EVEN to EVEN_SHOT.
static func even_for(kind: String, n: int, share := 0.0) -> float:
	var plain := _even_row(EVEN.get(kind, [1.0, 1.0, 1.0]), n)
	if share <= 0.0 or not EVEN_SHOT.has(kind):
		return plain
	return lerpf(plain, _even_row(EVEN_SHOT[kind], n), clampf(share, 0.0, 1.0))


static func _even_row(row: Array, n: int) -> float:
	if n <= EVEN_AT[0]:
		return float(row[0])
	for i in range(1, EVEN_AT.size()):
		if n <= EVEN_AT[i]:
			var f := float(n - EVEN_AT[i - 1]) / float(EVEN_AT[i] - EVEN_AT[i - 1])
			return lerpf(float(row[i - 1]), float(row[i]), f)
	return float(row[-1])


## Not yet a match for your side: their fight under `even` x yours.
static func _short(w, defs, you: Array, them: Array, even: float) -> bool:
	return them.is_empty() or power(w, defs, them, you) < even * power(w, defs, you, them)


## A band matched to your side: strangers (the storyteller's, Story._stranger), clubs in hand,
## Aggressive and melee, as trained as your side is on average; with `caster`, the second is a
## hedge mage (firebolt and ward, as a band against casters brings: Story._hedge_mage), and every
## fifth after. Made a step at a time (see above): more of them, then each one's kit a piece at a
## time (GEAR), then more, then more skill.
static func _band(w, defs, you: Array, at: Vector2i, facing: int, caster: bool, even: float, made: Dictionary) -> Array:
	var Story = Lazy.l("res://sim/systems/story.gd")
	var trained := 0.0   # the band is as trained as your side is on average
	for e in you:
		trained += _skill(e)
	trained = maxf(2.0, roundf(trained / float(maxi(1, you.size()))))
	var ncfg: Dictionary = defs.config.newcomers
	var folk := Peoples.default_id(defs)
	var band := []
	var year := Clock.year_seconds(defs.config.calendar)
	var least := 2 if caster else 1
	var add := func() -> void:
		var born: int = w.time - w.rng.randi_range(int(ncfg.age_years[0]), int(ncfg.age_years[1]) + 10) * year
		var nm: String = Peoples.name_for(w, defs, folk, ncfg.names, band.map(func(o): return o.name))
		var e = Story._stranger(w, defs, nm, born, at, folk, true, "club")
		e.tier = 1
		e.hostile = true
		e.stance = {"intent": "aggressive", "method": "melee"}
		e.skills["melee"] = maxf(float(e.skills.get("melee", 0.0)), trained)
		if caster and (band.size() == 1 or (band.size() > 1 and band.size() % 5 == 1)):
			_hedge(defs, e, Story)
		band.append(e)
		made.added = int(made.added) + 1
	# 0.68: one more of them is a big step for a side of a few (his household against twelve won half,
	# against thirteen a quarter); the last is left out when it would overshoot by more than OVERSHOOT
	# of itself, and kit makes up the rest, finer
	var last_step := 0.0
	while band.size() < least or (band.size() < _cap(you) and _short(w, defs, you, band, even)):
		var theirs := power(w, defs, band, you)
		if band.size() >= least and band.size() >= 2 and theirs + OVERSHOOT * last_step * float(band.size() + 1) / float(band.size()) > even * power(w, defs, you, band):
			break
		add.call()
		last_step = power(w, defs, band, you) - theirs
	_mix(w, defs, you, band, made)
	var step := 0
	while _short(w, defs, you, band, even) and step < GEAR.size() * band.size():
		var k: int = step / band.size()
		var item: String = GEAR[k]
		var i: int = step % band.size()
		var e = band[i]
		step += 1
		if not defs.has("items", item) or Inventory.count(e.inventory, item) > 0 or e.spells.has("firebolt") or k >= kit_most(i):
			continue
		Inventory.add(e.inventory, item, 1)
		w.ledger_change(item, 1)
		made.gear = int(made.gear) + 1
	while band.size() < FOES_MOST and _short(w, defs, you, band, even):
		add.call()
		var e = band[-1]
		for k in mini(GEAR.size(), step / maxi(1, band.size() - 1)):   # (a late one comes as well kitted as the rest)
			if defs.has("items", GEAR[k]) and not e.spells.has("firebolt") and k < kit_most(band.size() - 1):
				Inventory.add(e.inventory, GEAR[k], 1)
				w.ledger_change(GEAR[k], 1)
	while _short(w, defs, you, band, even) and trained + float(made.skill) < SKILL_MOST:
		made.skill = float(made.skill) + SKILL_STEP
		for e in band:
			var sk := "magic" if e.spells.has("firebolt") else "melee"
			e.skills[sk] = float(e.skills.get(sk, 0.0)) + SKILL_STEP
			if String(e.stance.get("method", "")) == "ranged":
				e.skills["ranged"] = float(e.skills.get("ranged", 0.0)) + SKILL_STEP   # (0.68: a band's bows train with it)
			_steel(e)   # (seasoned: they hold when one of theirs falls)
	var spots := _formation(w, band.size(), at, facing)
	for i in band.size():
		band[i].pos = spots[i]
	return band


## 0.68 (playtest: a band of thirteen iron spears against a household of five longbows and slings
## "basically did zero damage"): a band made to meet the side it faces, by what that side is, not
## only by how strong. Against a side that shoots (two or more, a third or more of it, with a bow, a sling or a
## bolt), MIX_SHARE of that share of the band (MIX_MOST at most) take up a bow (a sling if none of
## yours shoots past a sling's reach) and fight Aggressive at range; as many again take a shield and
## Protect (a shield turns a point of every blow, a shot's too). Before their kit, which they then get
## like the rest (a shooter's spear is for when they're pressed), so the matching counts them.
## `made` says how many: `shooters`, `shields`.
const OVERSHOOT := 0.75   # (see _band: the last one left out when it would overshoot by more than this share of itself)
const MIX_SHARE := 0.4
const MIX_MOST := 0.35
const MIX_FROM := 0.34

static func shoot_share(w, defs, you: Array) -> Array:
	var Formations = Lazy.l("res://sim/systems/formations.gd")
	var n := 0
	var far := 0
	for e in you:
		var r := String(Formations.role(w, defs, e))
		if r == "ranged" or r == "caster":
			n += 1
		for m in ["ranged", "magic"]:
			var wpn: Dictionary = Combat.weapon_of(defs, e, m)
			if Combat.is_shot(wpn):
				far = maxi(far, int(wpn.get("range", 1)))
	return [float(n) / float(maxi(1, you.size())), far]


static func _mix(w, defs, you: Array, band: Array, made: Dictionary) -> void:
	var sh: Array = shoot_share(w, defs, you)
	var share: float = sh[0]
	if share < MIX_FROM or band.size() < 2 or roundi(share * float(you.size())) < 2:
		return   # (a lone archer, or one of a few, isn't "a side of archers": a pair of bow and shield took a lone caster 15 times in 16)
	var k := mini(band.size() - 1, floori(float(band.size()) * minf(MIX_MOST, share * MIX_SHARE) + 0.25))   # (rounded a little down: one more bow and shield each was half the difference between a band of five and of six)
	var bow := "bow" if int(sh[1]) > 6 and defs.has("items", "bow") else "sling"
	var shooters := 0
	var shields := 0
	# from the back of the band: the shooters, then the shields (the leader, the worthiest, is
	# chosen after and keeps a spear in hand); never the hedge mages
	var i := band.size() - 1
	while i >= 0 and (shooters < k or shields < k):
		var e = band[i]
		i -= 1
		if e.spells.has("firebolt"):
			continue
		if shooters < k and defs.has("items", bow):
			Inventory.add(e.inventory, bow, 1)
			w.ledger_change(bow, 1)
			e.stance = {"intent": "aggressive", "method": "ranged"}
			e.skills["ranged"] = maxf(float(e.skills.get("ranged", 0.0)), float(e.skills.get("melee", 0.0)))   # (as trained with it as the rest are with a spear)
			shooters += 1
		elif shields < k and defs.has("items", "shield"):
			Inventory.add(e.inventory, "shield", 1)
			w.ledger_change("shield", 1)
			e.stance = {"intent": "protect", "method": "melee"}
			shields += 1
	made["shooters"] = shooters
	made["shields"] = shields


## Steadier nerve: Willpower up by `k`, to NERVE_MOST (morale is a d20 under it).
static func _steel(e, k := 1) -> void:
	e.attributes["willpower"] = mini(NERVE_MOST, int(e.attributes.get("willpower", 10)) + k)


## A hedge mage (Story._hedge_mage's): firebolt and ward with their learn costs, Aggressive magic.
static func _hedge(defs, m, Story) -> void:
	m.skills["magic"] = maxf(float(m.skills.get("magic", 0.0)), float(Story.HEDGE_MAGIC))
	for sp in ["firebolt", "ward"]:
		if defs.has("spells", sp) and not m.spells.has(sp):
			m.spells.append(sp)
			for part in Magic.learn_parts(defs, sp):
				m.modifiers.append({"need": part.need, "rate_mult": float(part.rate_mult), "source": "spell:" + sp})
	m.spells.sort()
	m.stance = {"intent": "aggressive", "method": "magic"}


## A pack (wolves) or a sounder (boars) matched to your side: more of them, then fiercer (a
## harder bite, one beast at a time, to FIERCE_MOST), then more to FOES_MOST, then bigger (HP).
static func _beasts(w, defs, kind: String, you: Array, at: Vector2i, facing: int, even: float, least: int, made: Dictionary) -> Array:
	var pack := []
	var add := func() -> void:
		var a := Animals.spawn_at(w, defs, kind, at)
		a.hostile = true
		a.needs["food"] = 0.0   # hungry: it comes on, and comes on again
		a.ai["pack"] = WOLF_PACK
		pack.append(a)
		made.added = int(made.added) + 1
	while pack.size() < least or (pack.size() < _cap(you) and _short(w, defs, you, pack, even)):
		add.call()
	var step := 0
	while _short(w, defs, you, pack, even) and step < FIERCE_MOST * pack.size():
		var a = pack[step % pack.size()]
		step += 1
		a.ai["fierce"] = int(a.ai.get("fierce", 0)) + 1
		_steel(a, 2)   # (and bolder: a pack's first loss doesn't send it running)
		made.fierce = int(made.fierce) + 1
	while pack.size() < FOES_MOST and _short(w, defs, you, pack, even):
		add.call()
		pack[-1].ai["fierce"] = step / maxi(1, pack.size() - 1)
		_steel(pack[-1], 2 * int(pack[-1].ai.fierce))
	step = 0
	while _short(w, defs, you, pack, even) and step < BIG_STEPS * pack.size():
		var a = pack[step % pack.size()]
		step += 1
		a.hp_max = int(a.hp_max) + HIDE_STEP
		a.hp = a.hp_max
		made.bigger = int(made.bigger) + 1
	var spots := _formation(w, pack.size(), at, facing)
	for i in pack.size():
		pack[i].pos = spots[i]
	return pack


## The restless dead matched to your side: more of them, then each takes up a weapon (DEAD_GEAR,
## one at a time), then more, then sturdier (HP).
static func _dead(w, defs, you: Array, at: Vector2i, facing: int, even: float, made: Dictionary) -> Array:
	var dead := []
	while dead.size() < 2 or (dead.size() < _cap(you) and _short(w, defs, you, dead, even)):
		dead.append(_risen(w, defs, at, dead.size()))
		made.added = int(made.added) + 1
	var step := 0
	while _short(w, defs, you, dead, even) and step < DEAD_GEAR.size() * dead.size():
		var item: String = DEAD_GEAR[step / dead.size()]
		var e = dead[step % dead.size()]
		step += 1
		if defs.has("items", item) and Inventory.count(e.inventory, item) == 0:
			Inventory.add(e.inventory, item, 1)
			w.ledger_change(item, 1)
			_steel(e)
			made.gear = int(made.gear) + 1
	while dead.size() < FOES_MOST and _short(w, defs, you, dead, even):
		var e := _risen(w, defs, at, dead.size())
		dead.append(e)
		made.added = int(made.added) + 1
		for k in mini(DEAD_GEAR.size(), step / maxi(1, dead.size() - 1)):
			if defs.has("items", DEAD_GEAR[k]):
				Inventory.add(e.inventory, DEAD_GEAR[k], 1)
				w.ledger_change(DEAD_GEAR[k], 1)
	step = 0
	while _short(w, defs, you, dead, even) and step < BIG_STEPS * dead.size():
		var e = dead[step % dead.size()]
		step += 1
		e.hp_max = int(e.hp_max) + HIDE_STEP
		e.hp = e.hp_max
		made.bigger = int(made.bigger) + 1
	var spots := _formation(w, dead.size(), at, facing)
	for i in dead.size():
		dead[i].pos = spots[i]
	return dead


## 0.67: the band is a band (a group under its strongest), so it has a leader to choose its
## formation (Formations.choose) and a leader for a wedge to drive at.
static func _band_group(w, defs, band: Array) -> void:
	if band.size() < 2 or not defs.has("groups", "band"):
		return
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var lead = band[0]
	for e in band:
		if _worth(w, defs, e) > _worth(w, defs, lead):
			lead = e
	var g = Groups._new_group(w, defs, "band", "The band", lead.pos)   # (its camp where its leader stands: nothing of a band's days runs in a bout)
	Groups._bind(w, defs, lead, g, true)
	for e in band:
		if e != lead:
			Groups._bind(w, defs, e, g, false)
	w._home_cache = {}


## One of the restless dead (Strain._rise's: masterless, hostile, after the living), unarmed.
static func _risen(w, defs, pos: Vector2i, i: int) -> Entity:
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	var g := Entity.new()
	g.id = w.new_id()
	g.kind = "person"
	g.name = "The restless dead" if i == 0 else "The restless dead (%d)" % (i + 1)
	g.born = w.time - 40 * Clock.year_seconds(defs.config.calendar)
	for n in defs.ids("needs"):
		g.needs[n] = 100.0
	for a in ["strength", "dexterity", "willpower"]:
		g.attributes[a] = 10
	g.hp_max = int(Strain.RISEN_HP)
	g.hp = g.hp_max
	g.hostile = true
	g.ai = {"undead": {"master": -1, "since": w.time, "spell": ""}}
	g.stance = {"intent": "aggressive", "method": "melee"}
	g.pos = pos
	g.tier = 1
	w.add(g)
	return g


## `n` places about `at`: a column facing the other side (down the column, alternately above and
## below), a second column behind it past seven; each the nearest free, walkable tile.
static func _formation(w, n: int, at: Vector2i, facing: int) -> Array:
	var out := []
	var taken := {}
	for i in n:
		var col := i / 7
		var k := i % 7
		var dy := 0 if k == 0 else ((k + 1) / 2) * (1 if k % 2 == 1 else -1)
		var p := _free_near(w, at + Vector2i(-facing * col, dy), taken)
		taken[p] = true
		out.append(p)
	return out


static func _free_near(w, p: Vector2i, taken := {}) -> Vector2i:
	for r in 8:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var q := p + Vector2i(dx, dy)
				if w.map.in_bounds(q) and w.map.walkable(q) and w.structure_at(q) == null and not taken.has(q) and not _someone_at(w, q):
					return q
	return p


static func _someone_at(w, p: Vector2i) -> bool:
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.alive and o.pos == p:
			return true
	return false


static func _nearest(e, list: Array):
	var best = null
	var bd := 1 << 30
	for o in list:
		if not o.alive or o.pos == null:
			continue
		var d := Combat.dist(o.pos, e.pos)
		if d < bd or (d == bd and best != null and o.id < best.id):
			best = o
			bd = d
	return best


# --- the bout's end ------------------------------------------------------------------------------

## Still in the bout for their side: alive, not beaten (subdued), not broken and running (a
## panic, a Flee stance; a beast driven off).
static func standing(w, e) -> bool:
	if e == null or not e.alive or e.pos == null:
		return false
	if e.combat.get("subdued", false) or e.combat.get("panic", false):
		return false
	if e.kind == "person":
		return String(e.stance.get("intent", "")) != "flee"
	return not e.combat.get("flight", false) and not e.ai.has("leaving") and int(e.ai.get("fled_until", 0)) <= int(w.time)


static func _side(w, which: String) -> Array:
	var out := []
	for id in w.arena.get("sides", {}).get(which, []):
		var e = w.entities.get(int(id))
		if e != null:
			out.append(e)
	return out


## Why the bout is over, or "": "won" (nobody of the other side standing), "lost" (nobody of
## yours), "they_yielded" / "yielded" (0.68: a side down to a third against three times as many), "time" (BOUT_MOST), "quiet" (nobody fighting any more, or nobody striking for QUIET,
## both sides standing), or what
## the screen set (`ended`: "fled", the player ran).
static func over(w, _defs = null) -> String:
	if w.arena.is_empty():
		return ""
	if String(w.arena.get("ended", "")) != "":
		return String(w.arena.ended)
	var you := _side(w, "you").filter(func(e): return standing(w, e))
	var foe := _side(w, "foe").filter(func(e): return standing(w, e))
	if foe.is_empty():
		return "won"
	if you.is_empty():
		return "lost"
	# 0.68 (playtest: every lost match was everyone of the side dead or run off): a side of three or
	# more down to a third of itself standing, against three times as many, gives up: the match is
	# over before the last of them is cut down (nothing in the Arena is real; out in the world the
	# broken run and are let go, `let_the_broken_go`)
	# (held for YIELD_WAIT first: the panicked steady again within a minute or two)
	var ys := _side(w, "you").size()
	var fs := _side(w, "foe").size()
	var beaten := ""
	if fs >= YIELD_FROM and foe.size() * YIELD_ODDS <= fs and you.size() >= YIELD_ODDS * foe.size():
		beaten = "they_yielded"
	elif ys >= YIELD_FROM and you.size() * YIELD_ODDS <= ys and foe.size() >= YIELD_ODDS * you.size():
		beaten = "yielded"
	if beaten == "":
		w.arena.erase("beaten")
	else:
		var was: Array = w.arena.get("beaten", [])
		if was.is_empty() or String(was[0]) != beaten:
			w.arena["beaten"] = [beaten, int(w.time)]
		elif int(w.time) - int(was[1]) >= YIELD_WAIT:
			return beaten
	if int(w.time) - int(w.arena.start) >= BOUT_MOST:
		return "time"
	if int(w.time) - _last_blow(w) >= QUIET:
		return "quiet"   # both sides standing off (Defensive against Defensive): nobody has struck in QUIET
	if int(w.time) - int(w.arena.start) >= 60 and int(w.time) - _last_blow(w) >= 120:   # (0.67.1: a minute's turn, Arena.minute, to take it up again first)
		var fighting := false
		for e in _side(w, "you") + _side(w, "foe"):
			if e.alive and not e.combat.is_empty():
				fighting = true
				break
		if not fighting:
			return "quiet"
	return ""


## The time of the bout's last blow struck, hit or miss (its start before any).
static func _last_blow(w) -> int:
	for i in range(w.events.size() - 1, -1, -1):
		var ev: Dictionary = w.events[i]
		if int(ev.t) < int(w.arena.start):
			break
		if String(ev.kind) == "attacked":
			return int(ev.t)
	return int(w.arena.start)


## What happened in the match, from the arena's own log: {why, winner ("you", "foe", ""),
## rounds, minutes, people: [...] (your side first), fell: [names], broke: [names]}. Each person
## (0.67.1, playtest: "Clicking the button should show what that person did... add healing/warding"):
## {id, name, side, pc, alive, fell, broke, fled, dealt, taken, healed (HP their mending gave back),
## warded (0.68: the damage their wards stopped, `ward_turned`, not the ward's worth), heal_got
## and ward_got (0.68: HP mended back into them; damage the wards on them stopped), blows (struck, a shot loosed or a bolt thrown; a cleave's
## carry is not one), landed, crits, kills, fought ({name: blows between them}), casts ({spell: n}),
## hp, hp_max, strength (now)}.
static func summary(w, defs) -> Dictionary:
	var why := over(w, defs)
	var start := int(w.arena.get("start", 0))
	var p := {}   # id -> the person's tallies
	var order := []
	for which in ["you", "foe"]:
		for e in _side(w, which):
			p[e.id] = {"id": e.id, "name": e.name, "side": which, "pc": e.id == w.pc, "alive": e.alive, "fell": not e.alive, "broke": false,
					"fled": false, "dealt": 0, "taken": 0, "healed": 0, "warded": 0, "heal_got": 0, "ward_got": 0, "blows": 0, "landed": 0, "crits": 0, "kills": 0,
					"fought": {}, "casts": {}, "hp": int(e.hp), "hp_max": int(e.hp_max), "strength": int(e.attributes.get("strength", 0))}
			order.append(e.id)
	var first := -1
	var last := -1
	var names := {}
	for id in p:
		names[id] = String(p[id].name)
	for ev in w.events:
		if int(ev.t) < start:
			continue
		var who: Array = ev.who
		var a := int(who[0]) if who.size() > 0 else -1
		var t := int(who[1]) if who.size() > 1 else -1
		var d: Dictionary = ev.data
		match String(ev.kind):
			"attacked":
				var dmg := int(d.get("damage", 0))
				if p.has(a):
					if not d.get("cleave", false):
						p[a].blows += 1
						if not d.get("missed", false):
							p[a].landed += 1
					p[a].dealt += dmg
					if d.get("critical", false):
						p[a].crits += 1
					if p.has(t):
						p[a].fought[names[t]] = int(p[a].fought.get(names[t], 0)) + 1
				if p.has(t):
					p[t].taken += dmg
					if p.has(a):
						p[t].fought[names[a]] = int(p[t].fought.get(names[a], 0)) + 1
				var by := int(d.get("ward_by", -1))
				var turned := int(d.get("ward_turned", d.get("warded", 0)))   # 0.68: what it stopped, not what it could
				if p.has(by):
					p[by].warded += turned
				if p.has(t):
					p[t].ward_got += turned
				if first < 0:
					first = int(ev.t)
				last = int(ev.t)
			"killed", "subdued":
				if p.has(t):
					p[t].fell = true
				if p.has(a) and a != t:
					p[a].kills += 1
			"morale_broke":
				if p.has(a):
					p[a].broke = true
			"fled", "ran_from_fight":
				if p.has(a):
					p[a].fled = true
			"cast":
				if p.has(a):
					var sp := String(d.get("spell", ""))
					p[a].casts[sp] = int(p[a].casts.get(sp, 0)) + 1
			"mended":   # (the Arena's own: Magic._effect, the HP a mend gave back: the caster's)
				if p.has(a):
					p[a].healed += int(d.get("hp", 0))
				if p.has(t):
					p[t].heal_got += int(d.get("hp", 0))
	var people := []
	for id in order:
		people.append(p[id])
	var round_s := int(defs.config.combat.round_seconds)
	var winner := ""
	match why:
		"won", "they_yielded":
			winner = "you"
		"lost", "fled", "yielded":
			winner = "foe"
		_:
			var a := _side(w, "you").filter(func(e): return standing(w, e)).size()
			var b := _side(w, "foe").filter(func(e): return standing(w, e)).size()
			winner = "you" if a > 0 and b == 0 else ("foe" if b > 0 and a == 0 else "")
	return {"why": why, "winner": winner, "rounds": 0 if first < 0 else (last - first) / round_s + 1,
			"minutes": maxi(0, int(w.time) - start) / 60, "seconds": maxi(0, int(w.time) - start), "people": people,
			"fell": people.filter(func(x): return x.fell).map(func(x): return x.name),
			"broke": people.filter(func(x): return x.broke).map(func(x): return x.name)}


# --- 0.67.1: the fight goes on, and the record of it ------------------------------------------------

## Once a game minute while a match runs (Sim.step_begin): anyone of either side still standing and
## out of the fight (their foe fell or ran, a beast that lost sight of its prey) goes for the
## nearest of the other side still standing (a person: the one their stance would pick), so a
## match is fought out rather than left standing about. Not on Flee, not someone running.
static func minute(w, defs) -> void:
	if w.arena.is_empty() or String(w.arena.get("ended", "")) != "":
		return
	var you := _side(w, "you").filter(func(e): return standing(w, e))
	var foe := _side(w, "foe").filter(func(e): return standing(w, e))
	if you.is_empty() or foe.is_empty():
		return
	for e in you:
		_keep_on(w, defs, e, foe)
	for e in foe:
		_keep_on(w, defs, e, you)
	if int(w.time) - _last_blow(w) >= STANDOFF:
		# a standoff (both sides holding their ground, a mirror of Defensives): those holding with
		# nobody in reach walk in, as far as a minute's steps take them, so the match is fought
		for e in you:
			_walk_in(w, defs, e, foe)
		for e in foe:
			_walk_in(w, defs, e, you)


const STANDOFF := 60   # game seconds without a blow, both sides standing, before the holders walk in
const YIELD_FROM := 3  # 0.68: a side of at least this many...
const YIELD_ODDS := 3  # ...down to a third of itself standing against three times as many gives up (`over`)
const YIELD_WAIT := 120   # ...once it has been so this long (game seconds)


static func _walk_in(w, defs, e, others: Array) -> void:
	if e.kind != "person" or e.combat.is_empty() or e.combat.get("panic", false) or e.combat.get("flight", false):
		return
	if String(e.combat.get("assault", "")) in ["gather", "off"]:
		return   # 0.68: a side on the attack gathering or standing off out of reach goes in as one (Team.assault_round)
	var t = _nearest(e, others)
	if t == null or Combat.dist(t.pos, e.pos) <= 1:
		return
	e.combat["move"] = maxi(int(e.combat.get("move", 0)), 60)
	Combat._step_toward(w, defs, e, t.pos, 1, true)


static func _keep_on(w, defs, e, others: Array) -> void:
	if e == null or not e.alive or e.pos == null or e.combat.has("target") or e.combat.get("flight", false) or e.in_break:
		return   # (in a fight with nobody to go for, as someone set upon at the start is, they choose one)
	if e.kind == "person" and String(e.stance.get("intent", "")) == "flee":
		return
	var live := others.filter(func(o): return o.alive and o.pos != null)
	if live.is_empty():
		return
	var t = Combat._choose_target(w, defs, e, live) if e.kind == "person" else null
	if t == null:
		t = _nearest(e, live)
	if t != null:
		Combat.engage(w, defs, e, t)


## 0.68.1 (the designer: after a match, "a line-by-line breakdown of everything they did, in order"):
## what `id` did and had done to them, from the match's events: [[the match's time "m:ss", words]].
## "hit Edric with a longbow for 6", "was hit by Joan's spear for 3", "slew Ada", "fled", "rallied",
## "cast Steadfast", "healed Bree for 4", "missed Edric", "unwove Emeline's firebolt".
static func lines_for(w, defs, id: int) -> Array:
	var out := []
	if w.arena.is_empty():
		return out
	var start := int(w.arena.get("start", 0))
	for ev in w.events:
		if int(ev.t) < start:
			continue
		var who: Array = ev.who
		var a := int(who[0]) if who.size() > 0 else -1
		var t := int(who[1]) if who.size() > 1 else -1
		if a != id and t != id:
			continue
		var words := _line(w, defs, String(ev.kind), ev.data, a, t, id)
		if words != "":
			var secs := maxi(0, int(ev.t) - start)
			out.append(["%d:%02d" % [secs / 60, secs % 60], words])
	return out


static func _who(w, defs, id: int) -> String:
	var e = w.entities.get(id)
	if e == null:
		return "someone"
	if e.kind == "animal" and defs.has("animals", String(e.animal)):
		return "a " + String(defs.get_def("animals", String(e.animal)).get("label", e.animal)).to_lower()
	return String(e.name)


## What struck: "a longbow", "a firebolt", or "" (bare hands).
static func _with(defs, d: Dictionary) -> String:
	if String(d.get("spell", "")) != "" and defs.has("spells", String(d.spell)):
		return String(defs.get_def("spells", String(d.spell)).label).to_lower()
	if String(d.get("item", "")) != "" and defs.has("items", String(d.item)):
		return String(defs.get_def("items", String(d.item)).label).to_lower()
	return ""


static func _spell_words(defs, sp: String) -> String:
	return String(defs.get_def("spells", sp).label) if defs.has("spells", sp) else sp.capitalize()


static func _line(w, defs, kind: String, d: Dictionary, a: int, t: int, id: int) -> String:
	var other := _who(w, defs, t if a == id else a)
	match kind:
		"attacked":
			var with := _with(defs, d)
			var dmg := int(d.get("damage", 0))
			var turned := int(d.get("ward_turned", 0))
			var ward := (" (a ward turned %d)" % turned) if turned > 0 else ""
			if a == id:
				var by := (" with " + ("an " if with.left(1) in "aeiou" else "a ") + with) if with != "" else ""
				if d.get("parried", false) or d.get("blocked", false):   # 0.95
					return "was %s by %s%s" % ["parried" if d.get("parried", false) else "blocked", other, by]
				if d.get("missed", false):
					return "missed %s%s" % [other, by]
				return "hit %s%s for %d%s%s" % [other, by, dmg, " into Strength" if d.get("critical", false) else "", ward]
			var from := ("%s's %s" % [other, with]) if with != "" else other
			if d.get("parried", false) or d.get("blocked", false):   # 0.95
				return "%s %s" % ["parried" if d.get("parried", false) else "blocked", from]
			if d.get("missed", false):
				return "%s missed" % from
			return "was hit by %s for %d%s%s" % [from, dmg, " into Strength" if d.get("critical", false) else "", ward]
		"killed":
			if a == id and t != id:
				return "slew " + other
			return "fell to " + other if a != t and a >= 0 else "fell"
		"subdued":
			return ("beat %s down" % other) if a == id and t != id else "was beaten down by " + other
		"morale_broke":
			return "broke and ran" if a == id else ""
		"fled", "ran_from_fight":
			return "fled" if a == id else ""
		"rallied":
			return "rallied" if a == id else ""
		"cast":
			var sp := _spell_words(defs, String(d.get("spell", "")))
			var on := int(d.get("target", -1))
			if a == id:
				return "cast %s%s" % [sp, (" on " + _who(w, defs, on)) if on >= 0 and on != id else ""]
			return "%s cast %s on them" % [other, sp]
		"mended":
			if a == id:
				return ("healed themself for %d" % int(d.get("hp", 0))) if t == id or t < 0 else "healed %s for %d" % [other, int(d.get("hp", 0))]
			return "was healed by %s for %d" % [other, int(d.get("hp", 0))]
		"unwove":
			var sp := _spell_words(defs, String(d.get("spell", ""))).to_lower()
			if a == id:
				return ("unwove %s's %s" if int(d.get("took", 0)) == 1 else "tried to unweave %s's %s") % [other, sp]
			return ("had their %s unwoven by %s" if int(d.get("took", 0)) == 1 else "%s tried to unweave their %s") % ([sp, other] if int(d.get("took", 0)) == 1 else [other, sp])
		"dispelled":
			if a == id:
				return "dispelled %s" % ("their own spells" if t == id or t < 0 else other + "'s spells")
			return "had their spells dispelled by " + other
	return ""


## Everyone in the match as they start it, for the record (tools/arena_report: who brought what).
static func roster(w, defs) -> Array:
	var Formations = Lazy.l("res://sim/systems/formations.gd")
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	var year := float(Clock.year_seconds(defs.config.calendar))
	var out := []
	for which in ["you", "foe"]:
		for e in _side(w, which):
			var r := {"id": e.id, "real": int(w.arena.get("real", {}).get(e.id, -1)), "name": e.name, "side": which, "pc": e.id == w.pc,
					"kind": e.animal if e.kind == "animal" else ("risen" if e.ai.has("undead") else "person"),
					"age": snappedf(float(w.time - int(e.born)) / year, 0.1), "attributes": e.attributes.duplicate(),
					"hp": int(e.hp), "hp_max": int(e.hp_max), "strength": int(e.attributes.get("strength", 0)),
					"armour": int(Combat.armour_of(defs, e, w)), "power": snappedf(_rate(w, defs, e, 0) * 60.0, 0.01)}
			if e.kind == "animal":
				var bite: Dictionary = Combat.weapon_of(defs, e, "melee")
				r["weapon"] = {"melee": {"damage": String(bite.damage), "bonus": int(bite.get("bonus", 0))}}
			else:
				var sk := {}
				for k in ["melee", "ranged", "magic", "hunting"]:
					if float(e.skills.get(k, 0.0)) > 0.0:
						sk[k] = snappedf(float(e.skills[k]), 0.1)
				r["skills"] = sk
				r["stance"] = e.stance.duplicate()
				var lead = Formations.leader_of(w, defs, e, false)
				r["formation"] = Formations.formation_of(w, defs, lead) if lead != null else ""
				r["role"] = Formations.role(w, defs, e)
				var wp := {}
				for kind in ["melee", "ranged"]:
					var h: Dictionary = Arms.hand(defs, e, kind)
					var wpn: Dictionary = Combat.weapon_of(defs, e, kind)
					wp[kind] = {"item": String(h.get("item", "")), "damage": String(wpn.get("damage", "")), "bonus": int(wpn.get("bonus", 0)) + Combat._skill_bonus(defs, e, kind)}
				var bolt: Dictionary = Combat.weapon_of(defs, e, "magic") if e.spells.size() > 0 else {}
				if bolt.has("spell"):
					wp["magic"] = {"spell": String(bolt.spell), "damage": String(bolt.get("damage", "")), "bonus": Combat._skill_bonus(defs, e, "magic")}
				r["weapon"] = wp
				r["shield"] = String(Arms.shield_held(defs, e, Combat.effective_method(w, defs, e)).get("item", ""))
				r["worn"] = Needs.worn(defs, e).values()
				r["spells"] = e.spells.duplicate()
				var ench := []
				for s in e.inventory:
					if s.has("en"):
						ench.append({"item": String(s.item), "en": s.en})
				r["enchanted"] = ench
			if e.ai.has("fierce"):
				r["fierce"] = int(e.ai.fierce)
			out.append(r)
	return out


## The whole match for the log (view/arena_view.gd writes it, one JSON line a match, to
## user://arena/matches.jsonl): `extra` is the screen's (when, version, the real day, the match's
## number); then the ground, the opponent kind, the matching's inputs and outputs, the tuning,
## everyone as they started and as they ended, the blow-by-blow (every event of the match's own
## log with its game second from the start and the names of those in it), the outcome and the
## card's summary.
static func record(w, defs, extra := {}) -> Dictionary:
	var s := summary(w, defs)
	var start := int(w.arena.get("start", 0))
	var names := {}
	for id in w.arena.get("sides", {}).get("you", []) + w.arena.get("sides", {}).get("foe", []):
		var e = w.entities.get(int(id))
		if e != null:
			names[int(id)] = e.name
	var fighters := []
	for r in w.arena.get("roster", []):
		var e = w.entities.get(int(r.id))
		var f: Dictionary = r.duplicate(true)
		if e != null:
			f["end"] = {"hp": int(e.hp), "strength": int(e.attributes.get("strength", 0)), "alive": e.alive,
					"stance": e.stance.duplicate() if e.stance is Dictionary else {}, "injuries": e.injuries.map(func(i): return String(i.get("id", "")))}
		fighters.append(f)
	var blows := []
	for ev in w.events:
		if int(ev.t) < start:
			continue
		var b := {"t": int(ev.t) - start, "kind": String(ev.kind), "who": ev.who.map(func(i): return String(names.get(int(i), str(i)))), "data": ev.data}
		blows.append(b)
	var out := {"match": int(w.arena.get("bout", 0)), "ground": String(w.arena.ground), "foe": String(w.arena.foe),
			"tuning": w.tuning.duplicate(), "matching": w.arena.get("matching", {}), "game_day": Clock.day(start),
			"fighters": fighters, "events": blows,
			"outcome": {"why": s.why, "winner": s.winner, "seconds": s.seconds, "minutes": s.minutes, "rounds": s.rounds},
			"summary": s.people}
	out.merge(extra, true)
	return out
