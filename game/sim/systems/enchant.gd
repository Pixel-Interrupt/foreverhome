extends RefCounted
## 0.64: enchantments (playtest: "counterspells, auras, enchantments, all sorts of cool shit like
## that"). An enchantment is a spell of kind `enchant` (data/spells/enchantments.json) laid on one
## thing someone carries: an hour's working standing still (a channel, as Tend the land is), its
## price paid once at the end in the caster's needs (Magic.pay: the land strains by the price, and
## by `lasting_strain` more for a working that lasts, Strain.draw_of), and then it holds for the
## effect's `days`. The magic-needs-balance pillar: a lasting gift, bought with a need and the land.
##
## On the stack: `en` {id (the spell), until (whole game seconds, a midnight)}, the way `q` is
## (systems/inventory.gd keeps it through take/move/give and merges only like with like). What it
## gives is read off the stack wherever the thing is read:
##  - `blow` (Flame edge, on a weapon): each blow it lands also burns for that dice, a spell's
##    blow, so armour doesn't turn it, only a ward (Combat._strike: `edge`; Arms._hand puts `edge`
##    on the weapon block and counts it in what the weapon is worth).
##  - `armour` (Warding, on armour, a cloak or a shield): that much more armour from that piece
##    while worn (Needs.carried_armour) or held (Arms.shield), within ARMOUR_MAX.
##  - `insulation` (Warmth-weave, on clothing with a place): that much warmer while worn
##    (Needs.carried_property, and the warmest-worn ranking `_slot_rank`).
##  - `work_pace` (Tireless, on a work tool): the work it is held for takes that share less time
##    (Tools.mult).
## It fades at the day's turn on or after `until` (`day`: Sim's day turn, Night's group 2 and
## Chronicle.day), told to the holder (`enchant_faded`; the screen toasts the player's). An
## enchanted thing is worth more in trade and as a gift (`worth_mult`).
##
## Villagers (parity: the same command, the same price): someone who knows an enchantment lays it
## where it is wanted (`job`): Warding and Flame edge on the household's fighters' gear when
## wolves are about this season or next or a threat is near (Priorities' `arms` reasons),
## Warmth-weave on their own clothes in autumn and winter, Tireless on the tool a housemate holds.
## Once per thing while it lasts (an enchanted stack isn't a candidate), one a day each, never when
## the land is known strained (`Strain.holds_back`), never below the weak stage of the need it
## costs. AI goal `enchant` (the bubble: walk beside the holder, then the hour's channel), its
## arm in Tiers (the hour, cast whole), and the day step / tier 3 (`member_day`: an hour of the day).
##
## Dispel (systems of others): `dispel(world, defs, holder, item, by)` ends the enchantments on
## what `holder` (a person, or a structure with storage) holds, all or one item's.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const KIND := "enchant"
const NONE := {}
const NO_LIST := []
const WORTH_FULL := 1.3     # trade and gift worth while more than half its time is left...
const WORTH_FROM := 0.5     # ...sliding to x1 as the rest of it runs out
const SCORE_GUARD := 0.37   # AI: Warding or Flame edge with wolves about or a threat near (as arming for wolves due, 0.37)...
const SCORE_WARM := 0.35    # ...Warmth-weave in the cold seasons (under winter clothes' 0.38: an hour, once a lasting)...
const SCORE_TOOL := 0.24    # ...Tireless (under gathering food's 0.3: a sixth off work is a nicety)
const BESIDE := 1           # tiles: a housemate's gear is worked beside them (Chebyshev)
const MATES_WITHIN := 30    # tiles: in the bubble, a housemate this near is walked to for it
const SLOTS := ["body", "cloak", "head", "feet", "hands"]
const ON_WORDS := {"weapon": "a weapon", "armour": "a piece of armour, a cloak or a shield", "clothing": "something worn in a place of its own (a tunic, a cloak, boots)", "tool": "a work tool"}


# --- the data -------------------------------------------------------------------------------

static var _defs = null
static var _ids: Array = []
static var _fx := {}


static func _ix(defs) -> void:
	if _defs == defs:
		return
	_defs = defs
	_ids = []
	_fx = {}
	for id in defs.ids("spells"):
		var d: Dictionary = defs.get_def("spells", id)
		if String(d.get("kind", "")) == KIND:
			_ids.append(id)
			_fx[id] = d.effect
	_ids.sort()


## Every enchantment's id, sorted.
static func ids(defs) -> Array:
	_ix(defs)
	return _ids


static func is_enchant(defs, spell: String) -> bool:
	_ix(defs)
	return _fx.has(spell)


## An enchantment's effect block ({} for anything else).
static func effect(defs, spell: String) -> Dictionary:
	_ix(defs)
	return _fx.get(spell, NONE)


## The enchantments `e` knows, sorted.
static func known(defs, e) -> Array:
	_ix(defs)
	if e == null or e.spells.is_empty() or _ids.is_empty():
		return NO_LIST
	var out := []
	for sp in e.spells:
		if _fx.has(sp):
			out.append(sp)
	return out


# --- on a stack -----------------------------------------------------------------------------

static func of(s: Dictionary) -> Dictionary:
	return Inventory.en_of(s)


## What a stack's enchantment gives of `key` (0 / "" when none).
static func armour(defs, s: Dictionary) -> int:
	if not s.has("en"):
		return 0
	return int(effect(defs, String(s.en.get("id", ""))).get("armour", 0))


static func insulation(defs, s: Dictionary) -> float:
	if not s.has("en"):
		return 0.0
	return float(effect(defs, String(s.en.get("id", ""))).get("insulation", 0.0))


static func blow(defs, s: Dictionary) -> String:
	if not s.has("en"):
		return ""
	return String(effect(defs, String(s.en.get("id", ""))).get("blow", ""))


static func work_pace(defs, s: Dictionary) -> float:
	if not s.has("en"):
		return 0.0
	return float(effect(defs, String(s.en.get("id", ""))).get("work_pace", 0.0))


## The labour multiplier a tool `item` carried by `e` gives for being Tireless: 1 - the best
## work_pace among its stacks carried (1 for none).
static func tool_mult(defs, e, item: String) -> float:
	var best := 0.0
	for s in e.inventory:
		if s.has("en") and String(s.item) == item:
			best = maxf(best, work_pace(defs, s))
	return 1.0 - best


## "" if `spell` takes to `item`, else why not.
static func fits(defs, spell: String, item: String) -> String:
	var fx := effect(defs, spell)
	if fx.is_empty() or not defs.has("items", item):
		return "That isn't an enchantment."
	var d: Dictionary = defs.get_def("items", item)
	var on := String(fx.get("on", ""))
	var ok := false
	var tags: Array = d.get("tags", NO_LIST)
	var slot := String(d.get("slot", ""))
	match on:
		"weapon":
			ok = d.has("weapon") and String(d.weapon.get("kind", "")) in ["melee", "ranged"]
		"armour":
			ok = int(d.get("block", 0)) > 0 or ("clothing" in tags and slot != "" and (int(d.get("armour", 0)) > 0 or slot == "cloak"))
		"clothing":
			ok = "clothing" in tags and slot != ""
		"tool":
			ok = "tool" in tags and Lazy.l("res://sim/systems/tools.gd").takes_slot(defs, item)
	if ok:
		return ""
	return "%s takes only to %s." % [String(defs.get_def("spells", spell).label), ON_WORDS.get(on, "something else")]


static func days(defs, spell: String) -> float:
	return float(effect(defs, spell).get("days", 0.0))


## When one laid now lasts until: the midnight on or before `days` from now (so it fades at a
## day's turn, the one moment `day` looks, live and in a skip alike).
static func until_from(world, defs, spell: String, e = null) -> int:
	var d: float = days(defs, spell) if e == null else float(Lazy.l("res://sim/systems/magic.gd").effect_of(defs, e, spell).get("days", days(defs, spell)))   # 0.82: a lasting weave, by the caster's modifier
	var end: int = world.time + int(d * float(Clock.DAY))
	return maxi(world.time + Clock.DAY, end - end % Clock.DAY)


## How much of its time an enchantment has left, 0..1.
static func share_left(world, defs, en: Dictionary) -> float:
	if en.is_empty():
		return 0.0
	var span := days(defs, String(en.get("id", ""))) * float(Clock.DAY)
	if span <= 0.0:
		return 0.0
	return clampf(float(int(en.get("until", 0)) - world.time) / span, 0.0, 1.0)


## Days left (rounded up), 0 when it has run out.
static func days_left(world, en: Dictionary) -> int:
	if en.is_empty():
		return 0
	return maxi(0, ceili(float(int(en.get("until", 0)) - world.time) / float(Clock.DAY)))


## What an enchantment does to a thing's worth in trade and as a gift: x WORTH_FULL while more
## than WORTH_FROM of its time is left, sliding to x1 as it fades. 1 for none.
static func worth_mult(world, defs, en: Dictionary) -> float:
	if en.is_empty() or world == null:
		return 1.0
	return 1.0 + (WORTH_FULL - 1.0) * clampf(share_left(world, defs, en) / WORTH_FROM, 0.0, 1.0)


## Every enchanted stack `e` carries: [{item, q, id, until}], in pack order (Dispel's targets).
static func carried(e) -> Array:
	var out := []
	if e == null:
		return out
	for s in e.inventory:
		if s.has("en"):
			out.append({"item": String(s.item), "q": int(s.get("q", 0)), "id": String(s.en.id), "until": int(s.en.until)})
	return out


# --- laying one ------------------------------------------------------------------------------

## The spell's price as `e` would pay it now (a staff or idol never holds for an enchantment).
static func costs(defs, spell: String, e = null) -> Array:
	return Lazy.l("res://sim/systems/magic.gd").costs(defs, spell, e)


## Beside them in the bubble; away from the player, of one home (the hour is abstract there).
static func _near(world, a, b) -> bool:
	if a == b:
		return true
	if a.tier == 1 and b.tier == 1 and a.pos != null and b.pos != null:
		return maxi(absi(a.pos.x - b.pos.x), absi(a.pos.y - b.pos.y)) <= BESIDE
	if a.tier == 1 or b.tier == 1:
		return false
	var P = Lazy.l("res://sim/systems/places.gd")
	var h := String(P.home_id(world, a))
	return h != "" and h == String(P.home_id(world, b))


## "" if `e` could lay `spell` on one unenchanted `item` of grade `q` that `holder` carries (e
## themself, or someone of their household beside them), now; else why not. `going` is true
## while the hour's working is under way (it is asked again at its end).
static func refusal(world, defs, e, spell: String, item: String, q: int, holder = null, going := false) -> String:
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	if not is_enchant(defs, spell):
		return "That isn't an enchantment."
	var label := String(defs.get_def("spells", spell).label)
	if not e.alive:
		return "%s is dead." % e.name
	if not Magic.knows(e, spell):
		return "%s doesn't know %s." % [e.name, label.to_lower()]
	if holder == null:
		holder = e
	if holder.kind != "person" or not holder.alive:
		return "Lay it on whose?"
	if not defs.has("items", item):
		return "Lay it on what?"
	var why := fits(defs, spell, item)
	if why != "":
		return why
	var iname := String(defs.get_def("items", item).label).to_lower()
	if Inventory.count_exact(holder.inventory, item, q, NONE) <= 0:
		if Inventory.count_grade(holder.inventory, item, q) > 0:
			return "That %s is enchanted already." % iname
		return ("%s isn't carrying it." % holder.name) if holder != e else ("%s isn't carrying the %s." % [e.name, iname])
	if holder != e:
		var P = Lazy.l("res://sim/systems/places.gd")
		var h := String(P.home_id(world, e))
		if h == "" or h != String(P.home_id(world, holder)):
			return "Only gear of %s's own household." % e.name
		if not going and not _near(world, e, holder):
			return "Go up to %s first." % holder.name
	if e.action != null and String(e.action.get("type", "")) == "sleep":
		return "%s is asleep." % e.name
	if e.combat is Dictionary and not e.combat.is_empty():
		return "Not in the middle of a fight."
	if not going and Magic.channeling(e):
		return "%s is in the middle of a working." % e.name
	for p in costs(defs, spell, e):
		var nd: Dictionary = defs.get_def("needs", String(p.need))
		if float(e.needs.get(String(p.need), 100.0)) - float(p.drain) <= Magic.deadly_floor(nd):
			return "%s takes %d %s: more than %s has to give now." % [label, roundi(float(p.drain)), String(nd.label).to_lower(), e.name]
	return ""


## The working begins: an hour (the effect's `minutes`) standing still, ended on a whole game
## minute, as Magic.begin_channel does; nothing is paid until it ends (Magic.channel_tick ->
## `finish`). "" or why not.
static func begin(world, defs, e, spell: String, item: String, q: int, holder = null) -> String:
	var why := refusal(world, defs, e, spell, item, q, holder)
	if why != "":
		return why
	if holder == null:
		holder = e
	var until: int = world.time + int(Lazy.l("res://sim/systems/magic.gd").effect_of(defs, e, spell).get("minutes", 60)) * 60   # 0.82: quicker hands, by a modifier
	until += (Clock.MINUTE - until % Clock.MINUTE) % Clock.MINUTE
	e.action = {"type": "channel", "spell": spell, "item": item, "q": q, "holder": int(holder.id), "since": world.time, "until": until}
	return ""


## The working's end (Magic.channel_tick, with the action it ended): asked again, then laid.
static func finish(world, defs, e, a: Dictionary) -> void:
	var spell := String(a.get("spell", ""))
	var holder = world.entities.get(int(a.get("holder", e.id)))
	var why := refusal(world, defs, e, spell, String(a.get("item", "")), int(a.get("q", 0)), holder, true) if holder != null else "Lay it on whose?"
	if why != "":
		world.record("cast_stopped", [e.id], {"spell": spell, "why": why}, e.id == world.pc)
		return
	lay(world, defs, e, spell, String(a.item), int(a.get("q", 0)), holder)


## Pays and lays it (no asking: the callers have). True if it took; false if it went awry on
## strained land (paid for, nothing done: Strain's `cast_awry` says so) or the thing was gone.
static func lay(world, defs, e, spell: String, item: String, q: int, holder) -> bool:
	if holder == null:
		holder = e
	if Inventory.count_exact(holder.inventory, item, q, NONE) <= 0:
		return false
	if not Lazy.l("res://sim/systems/magic.gd").pay(world, defs, e, spell, int(holder.id)):
		return false
	var got := Inventory.take(holder.inventory, item, 1, q, "")
	if int(got.qty) <= 0:
		return false
	var en := {"id": spell, "until": until_from(world, defs, spell, e)}
	Inventory.add(holder.inventory, item, 1, float(got.spoil), q, en)
	var who := [e.id] if holder == e else [e.id, holder.id]
	var data := {"spell": spell, "item": item, "until": int(en.until)}
	if q > 0:
		data["q"] = q
	if holder != e:
		data["holder"] = int(holder.id)
	e.ai["enchanted"] = Clock.day(world.time)
	world.record("enchanted", who, data, e.id == world.pc or holder.id == world.pc)
	return true


# --- fading, and Dispel ---------------------------------------------------------------------

## The day's turn: every enchantment whose time is up fades, on people and in stores. One pass
## over packs and stores a day; nothing is drawn.
static func day(world, defs) -> void:
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.inventory.is_empty():
			continue
		var i: int = e.inventory.size() - 1
		while i >= 0:
			var s: Dictionary = e.inventory[i]
			if s.has("en") and int(s.en.get("until", 0)) <= world.time:
				_end(world, defs, e, e.inventory, i, "faded", -1)
			i -= 1
	for st in world.structures:
		var stacks = st.get("storage")
		if not stacks is Array or stacks.is_empty():
			continue
		var j: int = stacks.size() - 1
		while j >= 0:
			var s2: Dictionary = stacks[j]
			if s2.has("en") and int(s2.en.get("until", 0)) <= world.time:
				_end(world, defs, null, stacks, j, "faded", -1)
			j -= 1


## Ends the enchantment on `stacks[i]`: it loses `en` and merges back with its like. Told to the
## holder (a person) as `enchant_faded` {item, spell, q, why ("faded" / "dispelled"), by}.
static func _end(world, defs, holder, stacks: Array, i: int, why: String, by: int) -> void:
	var s: Dictionary = stacks[i]
	var spell := String(s.en.get("id", ""))
	stacks.remove_at(i)
	Inventory.add(stacks, String(s.item), int(s.qty), float(s.spoil), int(s.get("q", 0)))
	if holder == null:
		return
	var data := {"item": String(s.item), "spell": spell, "why": why}
	if int(s.get("q", 0)) > 0:
		data["q"] = int(s.q)
	if by >= 0:
		data["by"] = by
	var who := [holder.id] if by < 0 or by == holder.id else [holder.id, by]
	world.record("enchant_faded", who, data, holder.id == world.pc or by == world.pc)


## For Dispel (another system's spell): ends the enchantments on what `holder` holds (a person's
## pack, or a structure's storage), every one or only those on `item`, `spell` too if named; `by`
## the dispeller's id (-1 none). Returns [[item, spell], ...] of those ended, in pack order.
static func dispel(world, defs, holder, item := "", by := -1, spell := "") -> Array:
	var out := []
	var stacks = null
	var person = null
	if holder is Dictionary:
		stacks = holder.get("storage")
	elif holder != null:
		stacks = holder.inventory
		person = holder
	if not stacks is Array:
		return out
	var i: int = 0
	while i < stacks.size():
		var s: Dictionary = stacks[i]
		if s.has("en") and (item == "" or String(s.item) == item) and (spell == "" or String(s.en.get("id", "")) == spell):
			out.append([String(s.item), String(s.en.get("id", ""))])
			_end(world, defs, person, stacks, i, "dispelled", by)
			continue   # (the stack at i is the next now; a merged one went back on an earlier stack)
		i += 1
	return out


# --- villagers ------------------------------------------------------------------------------

## The worn stack in each slot (slot -> stack), as Needs.worn ranks them.
static func worn_stacks(defs, e) -> Dictionary:
	return Lazy.l("res://sim/systems/needs.gd").worn_stacks(defs, e)


## Wolves about this season or the next, word of a threat near home, or a village given to
## arms: Priorities' reasons for arms.
static func danger(world, defs, home_id: String, people: Array) -> bool:
	var News = Lazy.l("res://sim/systems/news.gd")
	for o in people:
		if News.threat_near(world, o):
			return true
	var Pri = Lazy.l("res://sim/systems/priorities.gd")
	var cal: Dictionary = defs.config.calendar
	var season := Clock.season(world.time, cal)
	if Pri._wolf_season(defs, season) or Pri._wolf_season(defs, Pri._next_season(cal, season)):
		return true
	return home_id != "" and Lazy.l("res://sim/systems/bent.gd").effect(world, defs, home_id, "arms") >= 0.5


static func _fighter(e) -> bool:
	return e.kind == "person" and e.alive and String((e.stance if e.stance is Dictionary else NONE).get("intent", "defensive")) != "flee"


## What `e` (never the player) would lay now, or {}: {spell, item, q, holder, score}. Cheap for
## someone who knows no enchantment (most people): one look at their spells.
static func job(world, defs, e) -> Dictionary:
	if e == null or e.id == world.pc or e.kind != "person" or not e.alive:
		return NONE
	var mine := known(defs, e)
	if mine.is_empty():
		return NONE
	if int(e.ai.get("enchanted", -1)) == Clock.day(world.time):
		return NONE   # one a day
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	if Strain.holds_back(world, defs, e):
		return NONE
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var P = Lazy.l("res://sim/systems/places.gd")
	var home := String(P.home_id(world, e))
	var mates: Array = [e]
	if home != "":
		for o in P.members(world, home):
			if o == e or o.kind != "person" or not o.alive or o.id == world.pc or o.ai.has("undead"):
				continue
			if e.tier == 1 and (o.tier != 1 or o.pos == null or e.pos == null or maxi(absi(o.pos.x - e.pos.x), absi(o.pos.y - e.pos.y)) > MATES_WITHIN):
				continue   # (in the bubble: a housemate near enough to walk to; away, anyone of the home)
			mates.append(o)
	var pays := {}
	for sp in mine:
		pays[sp] = Magic.affordable(defs, e, sp)
	var season := Clock.season(world.time, defs.config.calendar)
	var guards := false
	for sp in mine:
		guards = guards or (pays[sp] and String(effect(defs, sp).get("on", "")) in ["armour", "weapon"])
	var guard: bool = guards and danger(world, defs, home, mates)
	for sp in mine:
		if not pays[sp]:
			continue
		var fx := effect(defs, sp)
		var on := String(fx.get("on", ""))
		if guard and (on == "armour" or on == "weapon"):
			for f in mates:
				if not _fighter(f):
					continue
				var j := _guard_job(defs, sp, on, f)
				if not j.is_empty():
					j["score"] = SCORE_GUARD
					return j
	for sp in mine:
		if not pays[sp] or String(effect(defs, sp).get("on", "")) != "clothing" or not season in ["autumn", "winter"]:
			continue
		var on_e := worn_stacks(defs, e)
		for slot in SLOTS:
			var s = on_e.get(slot)
			if s != null and not s.has("en") and fits(defs, sp, String(s.item)) == "":
				return {"spell": sp, "item": String(s.item), "q": int(s.get("q", 0)), "holder": int(e.id), "score": SCORE_WARM}
	for sp in mine:
		if not pays[sp] or String(effect(defs, sp).get("on", "")) != "tool":
			continue
		var Tools = Lazy.l("res://sim/systems/tools.gd")
		for t in mates:
			var held := String(Tools.held(defs, t))
			if held == "" or fits(defs, sp, held) != "" or tool_mult(defs, t, held) < 1.0:
				continue
			for s in t.inventory:
				if String(s.item) == held and not s.has("en"):
					return {"spell": sp, "item": held, "q": int(s.get("q", 0)), "holder": int(t.id), "score": SCORE_TOOL}
	return NONE


## A fighter's piece for Warding (the worn armour, then a shield) or Flame edge (the weapon in hand).
static func _guard_job(defs, sp: String, on: String, f) -> Dictionary:
	if on == "armour":
		var on_f := worn_stacks(defs, f)
		for slot in SLOTS:
			var s = on_f.get(slot)
			if s != null and not s.has("en") and int(defs.get_def("items", String(s.item)).get("armour", 0)) > 0:
				return {"spell": sp, "item": String(s.item), "q": int(s.get("q", 0)), "holder": int(f.id)}
		var sh: Dictionary = Lazy.l("res://sim/systems/arms.gd").shield(defs, f)
		if not sh.is_empty() and not sh.has("en"):
			for s in f.inventory:
				if String(s.item) == String(sh.item) and not s.has("en"):
					return {"spell": sp, "item": String(s.item), "q": int(s.get("q", 0)), "holder": int(f.id)}
		return NONE
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	for kind in ["melee", "ranged"]:
		var h: Dictionary = Arms.hand(defs, f, kind)
		if h.is_empty() or String(h.get("item", "")) == "" or h.has("edge") or fits(defs, sp, String(h.item)) != "":
			continue
		if Inventory.count_exact(f.inventory, String(h.item), int(h.q), NONE) > 0:
			return {"spell": sp, "item": String(h.item), "q": int(h.q), "holder": int(f.id)}
	return NONE


## The bubble (AI goal `enchant`): beside the holder, then the hour's working (through the cast
## command, as the player's). A working under way goes on.
static func act(world, defs, e, j: Dictionary) -> void:
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var AI = Lazy.l("res://sim/systems/ai.gd")
	if Magic.channeling(e):
		return
	var holder = world.entities.get(int(j.get("holder", e.id)))
	if holder == null or not holder.alive:
		AI._idle(world, defs, e)
		return
	if holder != e and holder.pos != null and e.pos != null and not _near(world, e, holder):
		AI._walk(world, defs, e, AI._free_beside(world, Rect2i(holder.pos, Vector2i.ONE), e.pos))
		return
	var why: String = AI._do(world, defs, e, {"type": "cast", "spell": String(j.spell), "item": String(j.item), "q": int(j.q), "holder": int(holder.id)})
	if why != "":
		AI._idle(world, defs, e)


## Away from the player (tier 2's hour): the working cast whole in the hour. True if it took.
static func now(world, defs, e, j: Dictionary) -> bool:
	if j.is_empty():
		return false
	var holder = world.entities.get(int(j.get("holder", e.id)))
	if holder == null or refusal(world, defs, e, String(j.spell), String(j.item), int(j.q), holder, true) != "":
		return false
	return lay(world, defs, e, String(j.spell), String(j.item), int(j.q), holder)


## The day step and tier 3 (Chronicle._member_day): a member with something to lay gives an hour
## of their day to it. Returns the hours used.
static func member_day(world, defs, e, hours: float) -> float:
	if hours < 1.0 or known(defs, e).is_empty():
		return 0.0
	var j := job(world, defs, e)
	if j.is_empty():
		return 0.0
	var need: float = float(effect(defs, String(j.spell)).get("minutes", 60)) / 60.0
	if hours < need:
		return 0.0
	return need if now(world, defs, e, j) else 0.0


# --- words ----------------------------------------------------------------------------------

## What an enchantment does, in a phrase: "+4 warmth on the piece, for 30 days".
static func gives_words(defs, spell: String) -> String:
	var fx := effect(defs, spell)
	var bits := PackedStringArray()
	if fx.has("blow"):
		bits.append("each blow it lands burns for %s more, straight through armour (only a ward turns it)" % String(fx.blow))
	if fx.has("armour"):
		bits.append("+%d armour from it while worn or held (%d at most in all)" % [int(fx.armour), int(Lazy.l("res://sim/systems/needs.gd").ARMOUR_MAX)])
	if fx.has("insulation"):
		bits.append("+%d warmth while worn" % int(fx.insulation))
	if fx.has("work_pace"):
		bits.append("the work it's held for goes %d%% quicker" % roundi(float(fx.work_pace) * 100.0))
	return ", ".join(bits)


## The Magic tab's and Help's sentence for an enchantment.
static func effect_words(defs, spell: String) -> String:
	var fx := effect(defs, spell)
	return "Laid on %s in an hour's working: %s, for %d days." % [ON_WORDS.get(String(fx.get("on", "")), "a thing"), gives_words(defs, spell), roundi(float(fx.get("days", 0.0)))]


## An enchanted thing's card line: "Warded: +1 armour from it while worn or held. 12 days left."
static func card_words(world, defs, en: Dictionary) -> String:
	if en.is_empty():
		return ""
	var sp := String(en.get("id", ""))
	var n := days_left(world, en)
	return "%s: %s. %s." % [_cap(mark(defs, sp)), gives_words(defs, sp), ("%d days left" % n) if n > 1 else "It fades tonight"]


## The word a row is marked with: the spell's `mark` in the data ("warded").
static func mark(defs, spell: String) -> String:
	var d: Dictionary = defs.get_def("spells", spell)
	return String(d.get("mark", String(d.get("label", spell)).to_lower()))


static func _cap(t: String) -> String:
	return t if t == "" else t[0].to_upper() + t.substr(1)
