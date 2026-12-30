extends RefCounted
## Caster weapons (0.58; playtest: "staves and idols with an imbuement that reduces one spell's
## cast cost... recipes only from written finds... expensive and difficult to make, and can
## break on use... imbuing drains the caster's matching need").
##
## The rules, each one a thing a player can read off the item:
##  - **Making.** A staff (`carve_staff`, crafting 10 at a fire: two poles, a hide, an iron) or
##    an idol (`carve_idol`, crafting 8: two stone, an iron) is made only by someone who knows
##    its lore (vocab LORES: `staffcraft`, `idolcraft`, on `ai.lore` as the poisoner's is). The
##    lore comes from writing alone (a staff-maker's or an idol-carver's, found in ruins and
##    sites or sold by a market town's traders), read by someone who knows magic. Maud doesn't
##    know it, so nobody teaches it. A made one is graded like any gear (Quality).
##  - **Imbuing** (command `imbue {item, spell}`): a staff or idol carried, for a spell the
##    caster knows that the data has an imbued form of (`caster.blank` + `caster.spell`): the
##    item becomes that spell's staff or idol (one leaves the ledger, the other enters it, the
##    grade kept). It drains the spell's own needs, IMBUE_CASTS times one casting's price
##    (firebolt's staff: 50 warmth), never to a need's deadly stage. An imbued one can be imbued
##    again for another spell, at that spell's price.
##  - **Holding.** While held, its spell costs x `caster.mult` (a staff 0.7, an idol 0.8; a grade
##    MULT_PER_GRADE less each): `mult`, read by Magic.costs / survivable / affordable / pay.
##    Out of a fight the best one carried for the spell is held. In a fight one is held, the
##    grip's pick (`held`): what the saving is worth to their intent (grip `caster` x
##    CASTER_WORTH x the share saved) against a shield's block, which a staff (two hands)
##    leaves no hand for and an idol (one) does. So a staff and a shield are never held together
##    (Arms.shield_held reads `held` for the Magic method); a bolt alone or with an idol is
##    still thrown with one hand (0.42's rule).
##  - **Breaking.** Each cast paid through one (`used`, after Magic.pay) cracks it with chance
##    `caster.breaks` (staff 0.03, idol 0.04) x (1 - BREAK_PER_GRADE x grade): it leaves the
##    ledger, and the event is `focus_broke`. Nothing is drawn for a cast with none held.
##  - **Villagers** (parity, `day`): someone who knows magic reads a lore's writing they carry
##    or their home store holds; a caster who carries a blank, or one imbued for a spell they
##    don't know, imbues it for the spell they'd lean on (`lean_spell`) when they can pay above
##    the weak stage; and a caster who fights by Magic and knows a lore wants a staff or idol
##    by their grip (Arms.want -> `want`), made like any arms.
## State: none new. The imbuement is the item (data/items/casters.json), the lore `ai.lore`.

const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")

const LORE_BLANK := {"staffcraft": "staff", "idolcraft": "idol"}
const IMBUE_CASTS := 2.0
const IMBUE_PRACTICE := 1.0      # hours of magic an imbuing counts as
const CASTER_WORTH := 10.0       # grip value of a held focus that saves its whole price
const MULT_PER_GRADE := 0.05
const MULT_LEAST := 0.3
const BREAK_PER_GRADE := 0.25
const CASTER_GRIP := 0.75        # an intent whose grip says nothing of a focus
const NONE := {}
const NO_LIST := []


# --- the data ----------------------------------------------------------------------------

static var _defs = null
static var _block := {}     # item -> its caster block
static var _forms := {}     # blank -> {spell: item}


static func _index(defs) -> void:
	if is_same(_defs, defs):
		return
	_defs = defs
	_block = {}
	_forms = {}
	for id in defs.listed("items"):
		var c: Dictionary = defs.get_def("items", id).get("caster", NONE)
		if c.is_empty():
			continue
		_block[String(id)] = c
		var blank := String(c.get("blank", id))
		if not _forms.has(blank):
			_forms[blank] = {}
		if c.has("spell"):
			_forms[blank][String(c.spell)] = String(id)


static func is_caster(defs, item: String) -> bool:
	_index(defs)
	return _block.has(item)


static func block(defs, item: String) -> Dictionary:
	_index(defs)
	return _block.get(item, NONE)


## The blank a staff or idol was made as (itself for a blank), "" for anything else.
static func blank_of(defs, item: String) -> String:
	var c := block(defs, item)
	return "" if c.is_empty() else String(c.get("blank", item))


## The item a blank becomes imbued for `spell` ("" if the data has none).
static func item_for(defs, blank: String, spell: String) -> String:
	_index(defs)
	return String(_forms.get(blank, NONE).get(spell, ""))


## The spells a blank can be imbued for, in the data's order.
static func imbuable(defs, blank: String) -> Array:
	_index(defs)
	var out := []
	for id in defs.listed("spells"):
		if _forms.get(blank, NONE).has(String(id)):
			out.append(String(id))
	return out


static func mult_of(c: Dictionary, q: int) -> float:
	return clampf(float(c.get("mult", 1.0)) - MULT_PER_GRADE * q, MULT_LEAST, 1.0)


static func break_chance(c: Dictionary, q: int) -> float:
	return float(c.get("breaks", 0.0)) * maxf(0.0, 1.0 - BREAK_PER_GRADE * q)


# --- what is held ----------------------------------------------------------------------------

## Every staff and idol carried, a stack each: [{item, q, spell ("" a blank), mult, hands, breaks}].
static func carried(defs, e) -> Array:
	_index(defs)
	var out := []
	if e == null or e.kind != "person":
		return out
	for s in e.inventory:
		var c: Dictionary = _block.get(String(s.item), NONE)
		if c.is_empty() or int(s.qty) <= 0:
			continue
		var q := int(s.get("q", 0))
		out.append({"item": String(s.item), "q": q, "spell": String(c.get("spell", "")), "mult": mult_of(c, q),
				"hands": int(c.get("hands", 1)), "breaks": break_chance(c, q)})
	return out


static func _fighting(e) -> bool:
	return e.combat is Dictionary and not e.combat.is_empty()


## The spells a focus is worth holding for in a fight: the bolts they know, and the spell
## their intent casts under Magic (Protect's ward, Subdue's calm).
static func _fight_spell(defs, e, spell: String) -> bool:
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	if spell == "" or not Magic.knows(e, spell):
		return false
	var d: Dictionary = defs.get_def("spells", spell)
	if String(d.get("kind", "")) == "combat":
		return true
	var casts := String(defs.get_def("intents", String(e.stance.get("intent", "defensive"))).get("magic_casts", "")) if e.stance is Dictionary else ""
	return casts != "" and String(d.get("effect", NONE).get("type", "")) == casts


## The focus held in a fight (and what the screen shows in hand for Magic): of those carried,
## the one worth most by the grip against a shield's block (a staff leaves no hand for one, an
## idol does), or {} when the shield (or bare hands) is worth more. A tie keeps the cheaper
## cast, then the item id.
static func held(defs, e) -> Dictionary:
	var list := carried(defs, e)
	if list.is_empty():
		return NONE
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	var g: Dictionary = Arms.grip_of(defs, e)
	var w := float(g.get("caster", CASTER_GRIP))
	var shield_v := float(g.get("block", 0.0)) * int(Arms.shield(defs, e).get("block", 0))
	var best := NONE
	var best_v := shield_v
	for f in list:
		if not _fight_spell(defs, e, String(f.spell)):
			continue
		var v: float = w * CASTER_WORTH * (1.0 - float(f.mult)) + (shield_v if int(f.hands) == 1 else 0.0)
		if v > best_v + 1e-9 or (not best.is_empty() and absf(v - best_v) <= 1e-9 and (float(f.mult) < float(best.mult) or (float(f.mult) == float(best.mult) and String(f.item) < String(best.item)))):
			best = f
			best_v = v
	return best


## The focus that counts for a cast of `spell` now: in a fight the one held (if it is that
## spell's), else the cheapest carried for it. {} for none.
static func focus(defs, e, spell: String) -> Dictionary:
	if e == null or e.kind != "person":
		return NONE
	if _fighting(e):
		var h := held(defs, e)
		return h if String(h.get("spell", "")) == spell else NONE
	var best := NONE
	for f in carried(defs, e):
		if String(f.spell) == spell and (best.is_empty() or float(f.mult) < float(best.mult)):
			best = f
	return best


## What a cast of `spell` costs `e` now, as a share of its price (1 without a focus).
static func mult(defs, e, spell: String) -> float:
	if e == null:
		return 1.0
	_index(defs)
	if _block.is_empty():
		return 1.0
	return float(focus(defs, e, spell).get("mult", 1.0))


## After a cast is paid (Magic.pay): the focus it went through may crack. Draws only when one
## was used.
static func used(world, defs, e, spell: String) -> void:
	var f := focus(defs, e, spell)
	if f.is_empty() or float(f.breaks) <= 0.0:
		return
	if world.rng.randf() >= float(f.breaks):
		return
	var got := Inventory.take(e.inventory, String(f.item), 1, int(f.q))
	if int(got.qty) <= 0:
		return
	world.ledger_change(String(f.item), -1)
	world.record("focus_broke", [e.id], {"item": String(f.item), "spell": spell, "q": int(f.q)}, e.id == world.pc)


# --- imbuing ---------------------------------------------------------------------------------

## What imbuing for `spell` drains: [{need, drain}], IMBUE_CASTS castings' price (no focus).
static func imbue_costs(defs, spell: String) -> Array:
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	return Magic.costs(defs, spell).map(func(p): return {"need": String(p.need), "drain": float(p.drain) * IMBUE_CASTS})


## "" if `e` can imbue a carried `item` for `spell` now, else why not.
static func imbue_refusal(world, defs, e, item: String, spell: String) -> String:
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var blank := blank_of(defs, item)
	if blank == "":
		return "Only a staff or an idol takes an imbuing."
	if Inventory.count(e.inventory, item) <= 0:
		return "You have no %s to hand." % String(defs.get_def("items", item).label).to_lower()
	if not defs.has("spells", spell) or not Magic.knows(e, spell):
		return "%s doesn't know that spell." % e.name
	var label: String = String(defs.get_def("spells", spell).label).to_lower()
	if item_for(defs, blank, spell) == "":
		return "A %s can't be imbued for %s." % [String(defs.get_def("items", blank).label).to_lower(), label]
	if String(block(defs, item).get("spell", "")) == spell:
		return "It is imbued for %s already." % label
	if e.action != null and e.action.type == "sleep":
		return "%s is asleep." % e.name
	if _fighting(e):
		return "Not in the middle of a fight."
	for p in imbue_costs(defs, spell):
		var nd: Dictionary = defs.get_def("needs", String(p.need))
		if float(e.needs.get(String(p.need), 100.0)) - float(p.drain) <= Magic.deadly_floor(nd):
			return "Imbuing it for %s takes %d %s: more than %s has to give now." % [label, roundi(float(p.drain)), String(nd.label).to_lower(), e.name]
	return ""


## Imbues it: "" or why not. The old form leaves the ledger, the new enters it, the grade kept.
static func imbue(world, defs, e, item: String, spell: String) -> String:
	var why := imbue_refusal(world, defs, e, item, spell)
	if why != "":
		return why
	var into := item_for(defs, blank_of(defs, item), spell)
	var got := Inventory.take(e.inventory, item, 1, Inventory.BEST)
	if int(got.qty) <= 0:
		return "You have no %s to hand." % String(defs.get_def("items", item).label).to_lower()
	var q := int(got.parts[0][0])
	world.ledger_change(item, -1)
	Inventory.add(e.inventory, into, 1, 0.0, q, got.parts[0][3] if got.parts[0].size() > 3 else Inventory.NO_EN)   # 0.64: an enchantment on it goes with it
	world.ledger_change(into, 1)
	for p in imbue_costs(defs, spell):
		var need := String(p.need)
		var nd: Dictionary = defs.get_def("needs", need)
		var before: float = float(e.needs.get(need, 100.0))
		var level := clampf(before - float(p.drain), 0.0, 100.0)
		e.needs[need] = level
		var was := Needs.stage(nd, before)
		var now := Needs.stage(nd, level)
		if now.get("id", "") != was.get("id", ""):
			Needs._record_stage(world, e, need, was, now, nd)
	Lazy.l("res://sim/systems/work.gd").grow_skill(defs, e, "magic", IMBUE_PRACTICE)
	world.record("imbued", [e.id], {"item": into, "from": item, "spell": spell, "q": q}, e.id == world.pc)
	return ""


## The imbuings `e` could make now with what they carry: [[item, spell, why]], why "" when
## they can (every blank or imbued one, for every spell they know it takes but its own).
static func imbue_options(world, defs, e) -> Array:
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var out := []
	var seen := {}
	for f in carried(defs, e):
		if seen.has(f.item):
			continue
		seen[f.item] = true
		for sp in imbuable(defs, blank_of(defs, String(f.item))):
			if Magic.knows(e, sp) and sp != String(f.spell):
				out.append([String(f.item), sp, imbue_refusal(world, defs, e, String(f.item), sp)])
	return out


# --- the lore --------------------------------------------------------------------------------

static func knows(e, lore: String) -> bool:
	return lore in e.ai.get("lore", NO_LIST)


static func is_lore(lore: String) -> bool:
	return LORE_BLANK.has(lore)


## Why `e` can't learn a caster's lore ("" if they can): it's a caster's craft.
static func learn_refusal(defs, e, lore: String) -> String:
	if knows(e, lore):
		return "%s knows it already." % e.name
	if not Lazy.l("res://sim/systems/work.gd").knows_skill(defs, e, "magic"):
		return "It would mean nothing to %s without magic." % e.name
	return ""


## A caster's writing carried: read, and used up (1.2). "" or why not.
static func read(world, defs, e, item: String) -> String:
	var lore := String(defs.get_def("items", item).get("teaches_lore", ""))
	if not is_lore(lore):
		return "That teaches nothing."
	if Inventory.count(e.inventory, item) <= 0:
		return "You have no %s to hand." % String(defs.get_def("items", item).label).to_lower()
	var why := learn_refusal(defs, e, lore)
	if why != "":
		return why
	Lazy.l("res://sim/systems/poison.gd").learn(world, e, lore, "read")
	Lazy.l("res://sim/systems/poison.gd").use_up(world, e.inventory, item)   # 1.2 (writings_used_up): read, it's gone
	return ""


# --- villagers -------------------------------------------------------------------------------

## The spell a caster leans on, the one to imbue for: under Magic the hardest bolt they know,
## else their intent's cast (Protect's ward), else the first they know a focus takes (the
## data's order), "" for none.
static func lean_spell(defs, e) -> String:
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var own: Array = imbuable(defs, "staff") + imbuable(defs, "idol")
	if e.stance is Dictionary and String(e.stance.get("method", "")) == "magic":
		for b in Magic.bolts(defs, e):
			if String(b.id) in own:
				return String(b.id)
	var casts := String(defs.get_def("intents", String(e.stance.get("intent", "defensive"))).get("magic_casts", "")) if e.stance is Dictionary else ""
	if casts != "":
		var sp: String = Magic.spell_with(defs, e, casts)
		if sp != "" and sp in own:
			return sp
	for sp in defs.listed("spells"):
		if Magic.knows(e, String(sp)) and String(sp) in own:
			return String(sp)
	return ""


## Once a day (Sim's life day, the night's parts): everyone but the player who knows magic
## reads a caster's writing they carry or their home store holds, and imbues a blank (or one
## for a spell they don't know) for the spell they lean on, if they can pay above the weak stage.
static func day(world, defs) -> void:
	_index(defs)
	if _block.is_empty():
		return
	var Night = Lazy.l("res://sim/systems/night.gd")
	var Work = Lazy.l("res://sim/systems/work.gd")
	for e in world.living_people():
		if e.id == world.pc or not Night.mine(e) or e.ai.has("undead") or e.ai.has("trader") or not e.skills.has("magic"):
			continue
		if not Work.knows_skill(defs, e, "magic"):
			continue
		_read_day(world, defs, e)
		_imbue_day(world, defs, e)


static func _read_day(world, defs, e) -> void:
	var sources := [e.inventory]
	var store = Lazy.l("res://sim/systems/places.gd").store(world, defs, e, Lazy.l("res://sim/systems/places.gd").home_area(world, e))
	if store != null and store.has("storage"):
		sources.append(store.storage)
	for src in sources:
		for st in (src as Array).duplicate():
			var lore := String(defs.get_def("items", String(st.item)).get("teaches_lore", ""))
			if is_lore(lore) and not knows(e, lore):
				Lazy.l("res://sim/systems/poison.gd").learn(world, e, lore, "read")
				Lazy.l("res://sim/systems/poison.gd").use_up(world, src, String(st.item))   # 1.2 (writings_used_up): a villager's reading uses it up too


static func _imbue_day(world, defs, e) -> void:
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var sp := lean_spell(defs, e)
	if sp == "":
		return
	for f in carried(defs, e):
		var cur := String(f.spell)
		if cur == sp or (cur != "" and Magic.knows(e, cur)):
			continue   # (one for a spell they know is theirs to keep as it is)
		if item_for(defs, blank_of(defs, String(f.item)), sp) == "":
			continue
		var can := true
		for p in imbue_costs(defs, sp):
			var nd: Dictionary = defs.get_def("needs", String(p.need))
			if float(e.needs.get(String(p.need), 100.0)) - float(p.drain) <= Magic.weak_floor(nd):
				can = false
		if can:
			imbue(world, defs, e, String(f.item), sp)
		return


## Arms.want's caster part: a caster who fights by Magic, knows a lore and carries no focus
## wants the one their grip would hold (a staff when the saving is worth more to them than a
## shield's block, else an idol), made if they can (Arms.can_make: the lore, the level, the
## inputs). {item, pid, lesser} or {}.
static func want(defs, e, avail: Array, season := "") -> Dictionary:
	_index(defs)
	if _block.is_empty() or not (e.stance is Dictionary) or String(e.stance.get("method", "")) != "magic":
		return NONE
	if not carried(defs, e).is_empty():
		return NONE
	if lean_spell(defs, e) == "":
		return NONE
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	var g: Dictionary = Arms.grip_of(defs, e)
	var w := float(g.get("caster", CASTER_GRIP))
	var shield_v := float(g.get("block", 0.0)) * maxi(1, int(Arms.shield(defs, e).get("block", 0)))
	var order := []
	for lore in LORE_BLANK:
		var blank: String = LORE_BLANK[lore]
		if not knows(e, lore) or not defs.has("items", blank):
			continue
		var c := block(defs, blank)
		var v: float = w * CASTER_WORTH * (1.0 - mult_of(c, 0)) + (shield_v if int(c.get("hands", 1)) == 1 else 0.0)
		order.append([v, blank])
	order.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and String(a[1]) < String(b[1])))
	for o in order:
		var item: String = o[1]
		if Inventory.count(avail, item) > 0:
			return {"item": item, "pid": "", "lesser": true}
		var pid: String = Arms.can_make(defs, e, item, avail, season)
		if pid != "":
			return {"item": item, "pid": pid, "lesser": true}
	return NONE


# --- words -----------------------------------------------------------------------------------

## "Firebolt costs 0.7 of its price while held; both hands; may crack (3 in 100 a cast)".
static func words(defs, item: String, q := 0) -> String:
	var c := block(defs, item)
	if c.is_empty():
		return ""
	var parts := PackedStringArray()
	var m := mult_of(c, q)
	if c.has("spell"):
		parts.append("held, %s costs %d%% of its price" % [String(defs.get_def("spells", String(c.spell)).label), roundi(m * 100.0)])
	else:
		parts.append("not imbued yet: imbue it for a spell you know (Magic), and held it costs %d%% of its price" % roundi(m * 100.0))
	parts.append("two-handed: no shield with it" if int(c.get("hands", 1)) == 2 else "one-handed: a shield counts with it")
	parts.append("each cast through it may crack it (%s in 100)" % _num(break_chance(c, q) * 100.0))
	return "; ".join(parts)


static func _num(x: float) -> String:
	return str(roundi(x)) if absf(x - roundf(x)) < 0.05 else "%.1f" % x
