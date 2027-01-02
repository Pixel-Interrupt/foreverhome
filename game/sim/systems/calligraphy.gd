extends RefCounted
## Calligraphy and written plans (0.68; the designer's round D and E: "If you know how to make
## something (e.g. a stone bridge), calligraphy writes a plan of it that others can learn from.
## Plans are CONSUMABLE... Low calligraphy skill means the plan may fail to work. Plans need PAPER
## and INK"; "BAD PLANS: RUINED WHILE WRITING"; "PLAN TRADE: villagers with Calligraphy who know
## something WRITE PLANS when they have paper and ink, keep a few, and SELL them in trade and to
## traders, who carry them between places. A plan is worth what the thing is hard to make; teaching
## a friend in person stays free").
##
## A written plan is one item, `written_plan`, with what it teaches on its stack (`plan`, a
## knowledge key: "structure:stone_bridge", "process:make_pike"; Inventory carries it as it carries
## an enchantment). Its words are "Plan: stone bridge" (`label`).
##  - Writing (command `write_plan {plan}`, action "write", WRITE_HOURS anywhere): only what the
##    writer knows (Knowledge.knows) and has to be learned (Knowledge.learnable); a sheet of paper
##    and an ink pot carried, both used at the end either way. The roll at the end (`chance`, by
##    the writer's calligraphy and how hard the thing is to make): the plan, or a spoiled sheet,
##    and the writer knows which at once (`wrote_plan` / `plan_ruined`). Practice either way.
##  - Reading (command `read {item: written_plan, plan}`): carried, or in a store beside you that
##    is yours to use; Knowledge.learn(how "plan"), and the plan is used up (the ledger).
##  - Worth (`worth`, `value_to`): what the thing is hard to make (its level, its materials and
##    labour, how few know it), more to someone who doesn't know it than to one who does.
##  - Villagers (every tier): a scribe (calligraphy SCRIBE_LEVEL+, not the player) with paper and
##    ink at home and fewer than KEEP plans put by writes one of what they know (AI goal
##    `write_plan`: the bubble through Commands, the hourly tier and the day step at once). Once a
##    day (`day`) a household holding a plan of something none of them knows has the one best
##    placed to use it read it. Traders buy plans from where they were written and sell them
##    where they aren't known (`trader_deal`, from Far._deal_at).
##  - Scribes on the map (`populate`): a few villages leaning to trade, magic or faith have one
##    (their villager who knows the most worth writing), with paper, ink, a paper frame and hemp
##    seed in their store. Once a world (`ai.scribes` on the homestead entity), at founding and
##    on an older world's first load.
##  - Old writings (the per-building `written_plan_<x>` of 0.35-0.58, `teaches_plan`) become
##    `written_plan` stacks of "structure:<x>" on load (`convert_old`) and wherever they are made
##    (`normal`: a far trader's pack, a ruin's find): one kind of plan, used up when read. Their
##    items stay in the data so older saves and exports load.
##
## 0.69.1 Spell scrolls (playtest: "ruin spells on paper: don't auto-learn spells from ruins; give the
## spell as writing, consumed when learned. Calligraphy can write spells down too, but super hard:
## high calligraphy AND high magic, and very valuable to trade"). A second kind of writing, the
## item `spell_scroll`, its spell on the stack as a key "spell:<id>" (`plan`, as a plan's): every
## function here takes it by its key's kind (`item_for`: a spell key is a scroll, anything else a
## plan). "Scroll: firebolt". A ruin's spell find is a scroll (systems/ruins.gd), never learned on
## the spot. Reading one (`read {item: spell_scroll, plan}`) is Magic.learn at the spell's price,
## refused as a lesson would be (Magic.can_learn: magic taught, the spells it builds on, the
## magic it asks), and uses it up. Writing one (`write_plan {plan: "spell:<id>"}`): a spell you know
## (not the dark art, not an innate one), paper and ink, SCROLL_HOURS; the chance (`scroll_chance`)
## is SCROLL_LOW at best below SCROLL_AT in both calligraphy and magic (by the lower of the two's
## share of it, squared: 1% at nothing, 2% at half, 5% just short), and from there SCROLL_FROM rising
## SCROLL_PER a level of the lower to SCROLL_MOST. Worth (`worth`): paper and ink, S_BASE, S_LEVEL a
## level of magic the spell asks and S_TREE for each spell it builds on: 83-103 (10-13 coin; the dearest
## plan is 61); to a
## mage who doesn't know it x UNKNOWN_MULT, to anyone else as it is (to sell on), known x KNOWN_MULT.
## Villagers: a household's mage who could learn it reads it (`day`, at most Fellowship.MAX_SPELLS
## learn costs, as lessons); a scribe tries one only at SCRIBE_SCROLL_LEAST or better (rare: both
## skills high), so NPC scribes seldom write one. Far traders don't carry scrolls. Old worlds: the
## spells already learned stay; nothing to convert.
##
## Knowledge (sim/systems/knowledge.gd, the knowledge model's) answers what someone knows; until
## it is there, `knows`/`learn`/`learnable` fall back to building plans (systems/plans.gd) and
## every craft known to all.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const ITEM := "written_plan"
const SCROLL := "spell_scroll"   # 0.69.1: a spell in writing
const MAP := "written_map"       # 0.76: a map of the land seen (systems/maps.gd)
const MAP_KIND := "map"          # a map's key kind: "map:<a|w>:<place>:<w>x<h>:<hex>[:c..]"
const MAPS := "res://sim/systems/maps.gd"
const MAP_HERE := "map:here"     # 0.76: the commands' words for a map to be written now (`resolve`)
const MAP_ALL := "map:all"
const SPELL := "spell"           # a scroll's key kind: "spell:<id>"
const MAGIC := "magic"
const SCROLL_HOURS := 6.0        # twice a plan's: every stroke of it matters
const SCROLL_AT := 30.0          # calligraphy AND magic this high for a fair chance
const SCROLL_LOW := 0.05         # the best chance below it (just short)
const SCROLL_FLOOR := 0.01       # the chance at nothing
const SCROLL_FROM := 0.25        # at SCROLL_AT in both
const SCROLL_PER := 0.01         # a level of the lower past it
const SCROLL_MOST := 0.65
const S_BASE := 80.0
const S_LEVEL := 1.5
const S_TREE := 10.0
const SCRIBE_SCROLL_LEAST := 0.25   # a villager scribe tries a scroll only at this chance or better
const SCROLL_READ_MOST := 2         # a villager reads a scroll only knowing fewer spells than this (Fellowship.MAX_SPELLS)
const SKILL := "calligraphy"
const PAPER := "paper"
const INK := "ink"
const KNOWLEDGE := "res://sim/systems/knowledge.gd"
const WRITE_HOURS := 3.0        # a plan's writing, anywhere (a lap board and a steady hand)
const SITTING := 0.5            # 1.7: no less than this is worth getting the ink out for
const PRACTICE := 1.0           # hours of calligraphy a writing counts as, an hour (spoiled or not)
## The success curve: BASE + PER_LEVEL x the writer's effective calligraphy - PER_DIFFICULTY x the
## thing's level (its building's or craft's skill level), held to [LEAST, MOST].
const BASE := 0.40
const PER_LEVEL := 0.02
const PER_DIFFICULTY := 0.005
const LEAST := 0.10
const MOST := 0.98
## Villagers
const SCRIBE_LEVEL := 5.0       # a villager writes at this much calligraphy (the player at any)
const KEEP := 3                 # plans a scribe's household keeps by (for sale), all kinds
const GOAL := "write_plan"
const SCORE := 0.3              # a scribe's trade: above raising a building at home (0.29), below putting away (0.32)
const DAY_PLANS := 1            # the day step: a plan a day at most, a scribe
## Worth (Trade's units; a coin is config trade.coin_value)
const W_BASE := 4.0
const W_LEVEL := 0.5
const W_INPUTS := 0.1
const W_HOURS := 0.25
const KNOWN_MULT := 0.4         # to someone who knows it already: something to sell on
const UNKNOWN_MULT := 1.5       # to someone who doesn't: a thing they could make now
const RARE_MOST := 0.3          # worth x(1 + this) when nobody living knows it, falling to x1 at RARE_AT knowers
const RARE_AT := 10
## Scribes on the map
const SCRIBES := "scribes"      # the homestead entity's stamp (`ai.scribes`: 1)
const SCRIBE_THEMES := {"mercantile": 1.0, "magic": 1.0, "pious": 0.6}
const SCRIBE_VILLAGES := 3
const SCRIBE_SKILL := 18.0
const SCRIBE_KIT := [["paper", 6], ["ink", 3], ["paper_frame", 1], ["hemp_seed", 8]]
const SCRIBE_KNOWS := ["process:beat_hemp", "process:form_paper", "process:make_paper_frame", "process:make_ink"]

const NONE := {}
const NO_LIST := []


# --- knowledge ----------------------------------------------------------------------------------

static var _k_looked := false
static var _K = null


## The knowledge model, when the game has it (else null: the fallbacks below).
static func K():
	if not _k_looked:
		_k_looked = true
		if ResourceLoader.exists(KNOWLEDGE):
			_K = load(KNOWLEDGE)
	return _K


## 0.69.1: the item a key is written on: a spell's a scroll, anything else a plan.
static func item_for(key: String) -> String:
	if kind_of(key) == MAP_KIND:   # 0.76
		return MAP
	return SCROLL if kind_of(key) == SPELL else ITEM


## 0.69.1: whether `item` is writing with a key on its stack (a plan or a scroll).
static func is_writing(item: String) -> bool:
	return item == ITEM or item == SCROLL or item == MAP


## 0.69.1: a spell that can be put in writing: not the dark art (never passed on quietly), not
## one that comes with magic itself (innate), not one that wants the art first.
static func scroll_spell(defs, sp: String) -> bool:
	if not defs.has("spells", sp):
		return false
	var d: Dictionary = defs.get_def("spells", sp)
	return String(d.get("kind", "")) != "art" and not bool(d.get("innate", false)) and not bool(d.get("requires_art", false))


static func kind_of(key: String) -> String:
	return key.get_slice(":", 0) if key.contains(":") else ""


static func id_of(key: String) -> String:
	if key.begins_with("process:") and K() != null:
		key = K().normal(key)   # 1.6 (dyes_by_colour): writing of one of the old dye recipes is of its colour
	return key.substr(key.find(":") + 1) if key.contains(":") else ""


## Whether `key` names something in the data a plan could teach.
static func valid_key(defs, key: String) -> bool:
	match kind_of(key):
		"structure":
			return defs.has("structures", id_of(key))
		"process":
			return defs.has("processes", id_of(key))
		SPELL:   # 0.69.1
			return scroll_spell(defs, id_of(key))
		MAP_KIND:   # 0.76
			return defs.has("items", MAP) and Lazy.l(MAPS).valid(key)
	return false


static func knows(world, defs, e, key: String) -> bool:
	if kind_of(key) == SPELL:   # 0.69.1
		return e.spells.has(id_of(key))
	if kind_of(key) == MAP_KIND:   # 0.76: a map shows them nothing they haven't seen
		return Lazy.l(MAPS).adds_nothing(world, defs, e, key)
	var k = K()
	if k != null:
		return bool(k.knows(world, defs, e, key))
	if kind_of(key) == "structure":
		var Plans = Lazy.l("res://sim/systems/plans.gd")
		return not Plans.needs_plan(defs, id_of(key)) or Plans.knows(e, id_of(key))
	return true


static func learn(world, defs, e, key: String, how: String) -> void:
	if kind_of(key) == SPELL:   # 0.69.1: at its price, as any spell (magic needs balance)
		Lazy.l("res://sim/systems/magic.gd").learn(world, defs, e, id_of(key))
		return
	if kind_of(key) == MAP_KIND:   # 0.76: its land and caches into theirs
		Lazy.l(MAPS).read_into(world, defs, e, key)
		return
	var k = K()
	if k != null:
		k.learn(world, defs, e, key, how)
	elif kind_of(key) == "structure":
		Lazy.l("res://sim/systems/plans.gd").learn(world, defs, e, id_of(key), how)


static var _learnable_defs = null
static var _learnable := []

## Every key that has to be learned (what a plan can be written of), in the data's order.
static func learnable(defs) -> Array:
	if is_same(_learnable_defs, defs):
		return _learnable
	_learnable_defs = defs
	var k = K()
	if k != null:
		_learnable = k.learnable(defs).duplicate()
	else:
		_learnable = Lazy.l("res://sim/systems/plans.gd").planned(defs).map(func(id): return "structure:" + String(id))
	_learnable = _learnable.filter(func(key): return valid_key(defs, String(key)))
	return _learnable


# --- words ---------------------------------------------------------------------------------------

## What a key's plan is of: "stone bridge", "pike" (a craft by what it makes).
static func thing_words(defs, key: String) -> String:
	match kind_of(key):
		"structure":
			return String(defs.get_def("structures", id_of(key)).get("label", id_of(key))).to_lower()
		"process":
			if K() != null:
				return K().label(defs, key)
			var d: Dictionary = defs.get_def("processes", id_of(key))
			var outs: Array = d.get("outputs", NO_LIST)
			if not outs.is_empty():
				return String(defs.get_def("items", String(outs[0].item)).get("label", outs[0].item)).to_lower()
			return String(d.get("label", id_of(key))).to_lower()
		SPELL:   # 0.69.1
			return String(defs.get_def("spells", id_of(key)).get("label", id_of(key))).to_lower()
		MAP_KIND:   # 0.76
			return Lazy.l(MAPS).words(key)
	return "something"


## 1.3.2 (map_words; the designer: "Writing the plan of a all the land seen from aardbak"): the writing
## itself, in words: "a map of all the land seen from Ardbakk", "a scroll of firebolt", "a plan of an
## infirmary". Every line that says what is written goes through here.
static func written(defs, key: String) -> String:
	var t := thing_words(defs, key)
	match kind_of(key):
		MAP_KIND:
			return "a map of " + t
		SPELL:
			return "a scroll of " + t
	if kind_of(key) == "process" and K() != null and K().named(key):   # 1.6: "a plan of blue dye"
		return "a plan of " + t
	return "a plan of %s %s" % ["an" if t.left(1) in ["a", "e", "i", "o", "u"] else "a", t]


static func _a(key: String, t: String) -> String:
	return t if K() != null and K().named(key) else "a " + t


## "Plan: stone bridge" (one or many: "Plans: stone bridge").
static func label(defs, key: String, n := 1) -> String:
	if kind_of(key) == SPELL:   # 0.69.1: "Scroll: firebolt"
		return "%s: %s" % ["Scroll" if n == 1 else "Scrolls", thing_words(defs, key)]
	if kind_of(key) == MAP_KIND:   # 0.76: "Map: the land about Brackenford"
		return "%s: %s" % ["Map" if n == 1 else "Maps", thing_words(defs, key)]
	return "%s: %s" % ["Plan" if n == 1 else "Plans", thing_words(defs, key)]


## A stack's words for lists: a written plan's by its key, anything else by its item.
static func stack_label(defs, st: Dictionary) -> String:
	if is_writing(String(st.get("item", ""))) and Inventory.plan_of(st) != "":
		return label(defs, Inventory.plan_of(st), int(st.get("qty", 1)))
	return String(defs.get_def("items", String(st.get("item", ""))).get("label", st.get("item", "")))


## The skill a key's thing is made with, and the level it asks.
static func skill_of(defs, key: String) -> String:
	match kind_of(key):
		"structure":
			return String(defs.get_def("structures", id_of(key)).get("build", NONE).get("skill", "construction"))
		"process":
			return String(defs.get_def("processes", id_of(key)).get("skill", ""))
		SPELL:
			return MAGIC
		MAP_KIND:
			return SKILL
	return ""


static func difficulty(defs, key: String) -> float:
	match kind_of(key):
		"structure":
			var b: Dictionary = defs.get_def("structures", id_of(key)).get("build", NONE)
			return maxf(float(b.get("min_level", 0.0)), float(b.get("study_level", 0.0)))
		"process":
			return float(defs.get_def("processes", id_of(key)).get("requires", NONE).get("skill_level", 0.0))
		SPELL:
			return float(defs.get_def("spells", id_of(key)).get("min_magic", 0))
	return 0.0


static func _inputs(defs, key: String) -> Array:
	match kind_of(key):
		"structure":
			return defs.get_def("structures", id_of(key)).get("build", NONE).get("inputs", NO_LIST)
		"process":
			return defs.get_def("processes", id_of(key)).get("inputs", NO_LIST)
	return NO_LIST


static func _hours(defs, key: String) -> float:
	match kind_of(key):
		"structure":
			return float(defs.get_def("structures", id_of(key)).get("build", NONE).get("labour_hours", 0.0))
		"process":
			return float(defs.get_def("processes", id_of(key)).get("labour_minutes", 0.0)) / 60.0
	return 0.0


# --- worth ---------------------------------------------------------------------------------------

static var _worth_defs = null
static var _worths := {}

## What a plan of `key` is worth to anyone, plentiful: the paper and ink, and then how hard the
## thing is to make: W_BASE + W_LEVEL x its level + W_INPUTS x what goes into it + W_HOURS x its
## labour. (The old written plans were 16.)
static func worth(defs, key: String) -> float:
	if kind_of(key) == MAP_KIND:   # 0.76: by the land it shows
		return Lazy.l(MAPS).worth(defs, key)
	if not is_same(_worth_defs, defs):
		_worth_defs = defs
		_worths = {}
	if _worths.has(key):
		return float(_worths[key])
	var Trade = Lazy.l("res://sim/systems/trade.gd")
	var v: float = Trade.base_worth(defs, PAPER) + Trade.base_worth(defs, INK) + W_BASE + W_LEVEL * difficulty(defs, key) + W_HOURS * _hours(defs, key)
	if kind_of(key) == SPELL:   # 0.69.1: a scroll: very valuable
		v = Trade.base_worth(defs, PAPER) + Trade.base_worth(defs, INK) + S_BASE + S_LEVEL * difficulty(defs, key) \
				+ S_TREE * defs.get_def("spells", id_of(key)).get("requires_spells", NO_LIST).size()
	for inp in _inputs(defs, key):
		v += W_INPUTS * Trade.base_worth(defs, String(inp.item)) * int(inp.qty)
	v = snappedf(v, 0.1)
	_worths[key] = v
	return v


static var _rare_day := -1
static var _rare := {}

## How many of the living know `key` (worked out once a day a key).
static func knowers(world, defs, key: String) -> int:
	if kind_of(key) == MAP_KIND:
		return RARE_AT   # (a map isn't rare by who knows it)
	var d := Clock.day(world.time)
	if d != _rare_day:
		_rare_day = d
		_rare = {}
	if _rare.has(key):
		return int(_rare[key])
	var n := 0
	for e in world.living_people():
		if not e.ai.has("trader") and knows(world, defs, e, key):
			n += 1
	_rare[key] = n
	return n


## Its worth with how few know it: x(1 + RARE_MOST) when nobody does, x1 at RARE_AT.
static func worth_in(world, defs, key: String) -> float:
	var n := knowers(world, defs, key)
	return worth(defs, key) * (1.0 + RARE_MOST * clampf(1.0 - float(n) / float(RARE_AT), 0.0, 1.0))


## What a plan is worth to `e` now (Trade.value's, for a "written_plan#<key>" line): a trader
## its worth (to carry and sell); someone who knows it already KNOWN_MULT of it; anyone else
## UNKNOWN_MULT of it. Teaching in person is free: this is the writing's price.
## 0.71 (playtest: "The second copy of the same plan is worth less"): `copies` is how many their
## household holds already (-1: counted, `copies_held`). Only the first copy to someone who doesn't
## know it is a thing they could make; every other is one to sell on (KNOWN_MULT; an unreadable
## scroll its worth), divided by 1 + the spares already held: a second spare half, a third a third.
## The same for a buyer and a seller (systems/pricing.gd prices each copy of a lot by it).
static func value_to(world, defs, e, key: String, copies := -1) -> float:
	if not valid_key(defs, key):
		return 0.0
	if kind_of(key) == MAP_KIND:   # 0.76: by how much of it is new to them; a spare copy halves it, as a plan's
		var held: int = copies if copies >= 0 else copies_held(world, defs, e, key)
		return Lazy.l(MAPS).value_to(world, defs, e, key) / (1.0 + float(held))
	var w := worth_in(world, defs, key)
	if e == null or e.ai.has("trader"):
		return w
	var k: int = copies if copies >= 0 else copies_held(world, defs, e, key)
	var known: bool = knows(world, defs, e, key)
	if kind_of(key) == SPELL and not known and not e.skills.has(MAGIC):
		return w / (1.0 + k)   # 0.69.1: a scroll nobody of them could read: something to sell on
	if not known and k == 0:
		return w * UNKNOWN_MULT
	return w * KNOWN_MULT / (1.0 + (k if known else k - 1))


## 0.71: how many copies of `key` `e`'s household holds: their pack and every store at home.
static func copies_held(world, defs, e, key: String) -> int:
	var item := item_for(key)
	var n: int = Inventory.count_plan(e.inventory, item, key)
	var home := Places.home_id(world, e)
	if home != "" and not Places.is_group_home(home) and world.place_ids.has(home):
		for s in Places.stores(world, defs, Places.area(world, home)):
			n += Inventory.count_plan(s.storage, item, key)
	return n


# --- writing -------------------------------------------------------------------------------------

static func level(defs, e) -> float:
	return Lazy.l("res://sim/systems/work.gd").effective_level(defs, float(e.skills.get(SKILL, 0.0)))


## The chance a writing comes out a plan, not a spoiled sheet.
static func chance(defs, e, key: String) -> float:
	if kind_of(key) == SPELL:
		return scroll_chance(e)
	if kind_of(key) == MAP_KIND:   # 0.76: a map is easier than a plan
		return Lazy.l(MAPS).chance(defs, e)
	return clampf(BASE + PER_LEVEL * level(defs, e) - PER_DIFFICULTY * difficulty(defs, key), LEAST, MOST)


## 0.69.1: a scroll's chance, by the lower of the writer's calligraphy and magic (the levels
## themselves): below SCROLL_AT, SCROLL_FLOOR rising as its share squared to SCROLL_LOW; from it,
## SCROLL_FROM + SCROLL_PER a level past it, to SCROLL_MOST. Calligraphy 30 / magic 30: 25%;
## 50 / 40: 35%; 70 / 70: 65%; 18 / 40 (a map scribe who knows magic): 2.8%; 40 / 10: 1.4%.
static func scroll_chance(e) -> float:
	var lo := minf(float(e.skills.get(SKILL, 0.0)), float(e.skills.get(MAGIC, 0.0)))
	if lo < SCROLL_AT:
		var f := clampf(lo / SCROLL_AT, 0.0, 1.0)
		return SCROLL_FLOOR + (SCROLL_LOW - SCROLL_FLOOR) * f * f
	return minf(SCROLL_MOST, SCROLL_FROM + SCROLL_PER * (lo - SCROLL_AT))


## 0.69.1: how long writing `key` takes.
static func hours_for(key: String) -> float:
	if kind_of(key) == MAP_KIND:
		return float(Lazy.l(MAPS).HOURS)
	return SCROLL_HOURS if kind_of(key) == SPELL else WRITE_HOURS


## 0.76: a map to be written now ("map:here", "map:all") as the map itself ("" if nothing seen).
static func resolve(world, defs, e, key: String) -> String:
	if key == MAP_HERE or key == MAP_ALL:
		return Lazy.l(MAPS).key_for(world, defs, e, key == MAP_HERE)
	return key


## 0.69.1: the spells `e` could write a scroll of (those they know that can go in writing), by words.
static func scroll_writable(world, defs, e) -> Array:
	var out := []
	for sp in e.spells:
		if scroll_spell(defs, String(sp)):
			out.append(SPELL + ":" + String(sp))
	out.sort_custom(func(a, b): return thing_words(defs, a) < thing_words(defs, b))
	return out


## What `e` could write a plan of: what they know of what has to be learned, by its words.
static func writable(world, defs, e) -> Array:
	var out := []
	for key in learnable(defs):
		if knows(world, defs, e, String(key)):
			out.append(String(key))
	out.sort_custom(func(a, b): return thing_words(defs, a) < thing_words(defs, b))
	return out


## "" if `e` could start writing `key` now, else why not.
static func refusal(world, defs, e, key: String) -> String:
	if key == MAP_HERE or key == MAP_ALL:   # 0.76: what they'd map is worked out when they begin (`begin`), not on asking
		if not defs.has("items", MAP):
			return "There's no such thing to write a plan of."
		key = MAP_KIND + ":"
	elif not valid_key(defs, key):
		return "There's no such thing to write a plan of."
	if kind_of(key) == MAP_KIND:
		pass
	elif kind_of(key) == SPELL:   # 0.69.1: a spell you know
		if not knows(world, defs, e, key):
			return "You don't know %s yourself." % thing_words(defs, key)
	elif not key in learnable(defs):
		return "Everyone knows how to make that: there's nothing to write down."
	elif not knows(world, defs, e, key):
		return "You don't know how to make %s yourself." % _a(key, thing_words(defs, key))
	if Inventory.count(e.inventory, PAPER) < 1 and Inventory.count(e.inventory, INK) < 1:
		return "You need a sheet of paper and an ink pot."
	if Inventory.count(e.inventory, PAPER) < 1:
		return "You need a sheet of paper."
	if Inventory.count(e.inventory, INK) < 1:
		return "You need an ink pot."
	if e.action != null and e.action.type == "sleep":
		return "%s is asleep." % e.name
	if not e.combat.is_empty():
		return "Not in the middle of a fight."
	return ""


## Command `write_plan`: the writing begins (an action; the paper and ink go at its end).
static func begin(world, defs, e, key: String) -> String:
	var why := refusal(world, defs, e, key)
	if why == "" and (key == MAP_HERE or key == MAP_ALL):   # 0.76: a map: what they've seen now
		var here := key == MAP_HERE
		key = resolve(world, defs, e, key)
		if key == "":
			return "You haven't seen enough of the land here to map it." if here else "You haven't seen enough of the land to map it."
	if why != "":
		return why
	e.action = {"type": "write", "plan": key}
	# 0.84: a writing put down part way (a more pressing want, the night) is taken up where it was
	# left, not begun again: a scribe called away each afternoon never finished one
	var done := clampi(roundi(hours_done(e, key) * Clock.HOUR), 0, int(hours_for(key) * Clock.HOUR) - 1)   # (1.7: in whichever tier)
	e.t2.erase("write")
	e.ai["write"] = {"plan": key, "since": world.time - done, "until": world.time - done + int(hours_for(key) * Clock.HOUR)}
	return ""


## Each step of a writing (Sim): at its end, the roll.
static func tick(world, defs, e) -> void:
	var x: Dictionary = e.ai.get("write", NONE)
	if x.is_empty():
		e.action = null
		return
	if world.time < int(x.until):
		x["at"] = world.time   # (0.84: how far it got, should it be put down)
		return
	e.action = null
	e.ai.erase("write")
	finish(world, defs, e, String(x.plan), [e.inventory])


static func progress(world, e) -> float:
	var x: Dictionary = e.ai.get("write", NONE)
	if x.is_empty():
		return -1.0
	return clampf(float(world.time - int(x.since)) / maxf(1.0, float(int(x.until) - int(x.since))), 0.0, 1.0)


## The end of a writing: a sheet and a pot from `sources` (the pack first), out of the ledger;
## the roll; the plan into `e`'s pack, or nothing. 1 written, 0 spoiled, -1 nothing to write on.
static func finish(world, defs, e, key: String, sources: Array) -> int:
	for item in [PAPER, INK]:
		var have := 0
		for src in sources:
			have += Inventory.count(src, item)
		if have < 1:
			return -1
	for item in [PAPER, INK]:
		for src in sources:
			if int(Inventory.take(src, item, 1).qty) > 0:
				world.ledger_change(item, -1)
				break
	var p := chance(defs, e, key)
	Lazy.l("res://sim/systems/work.gd").grow_skill(defs, e, SKILL, PRACTICE * hours_for(key))
	if world.rng.randf() < p:
		Inventory.add(e.inventory, item_for(key), 1, 0.0, 0, Inventory.NO_EN, key)
		world.ledger_change(item_for(key), 1)
		world.record("wrote_plan", [e.id], {"plan": key})
		return 1
	world.record("plan_ruined", [e.id], {"plan": key})
	return 0


# --- reading -------------------------------------------------------------------------------------

## The stacks `e` could read from now: their pack, and a store beside them that is theirs to use.
static func _sources(world, defs, e) -> Array:
	var out := [e.inventory]
	if e.pos == null:
		return out
	var store = Lazy.l("res://sim/core/commands.gd").store_near(world, defs, e.pos)
	if store != null and store.has("storage") and Lazy.l("res://sim/systems/theft.gd").owner(world, defs, store, e) == "":
		out.append(store.storage)
	return out


## The plans `e` could read now and doesn't know (keys, by their words).
static func readable(world, defs, e) -> Array:
	var out := []
	for src in _sources(world, defs, e):
		for st in src:
			if not is_writing(String(st.item)):   # (0.69.1: a scroll too)
				continue
			var key := Inventory.plan_of(st)
			if key != "" and valid_key(defs, key) and not key in out and not knows(world, defs, e, key):
				out.append(key)
	out.sort_custom(func(a, b): return thing_words(defs, a) < thing_words(defs, b))
	return out


## Command `read {item: written_plan, plan}`: learned, and the plan used up.
static func read(world, defs, e, key: String) -> String:
	if not valid_key(defs, key):
		return "That isn't a plan of anything."
	if kind_of(key) == SPELL:   # 0.69.1: a scroll is read as a lesson is taken (Magic.can_learn)
		var why: String = read_refusal(defs, e, key)
		if why != "":
			return why
	elif kind_of(key) == MAP_KIND:   # 0.76
		if knows(world, defs, e, key):
			return "That map shows nothing you haven't seen."
	elif knows(world, defs, e, key):
		return "You know how to make %s already." % _a(key, thing_words(defs, key))
	for src in _sources(world, defs, e):
		if Inventory.count_plan(src, item_for(key), key) > 0:
			return read_from(world, defs, e, key, src)
	if kind_of(key) == MAP_KIND:
		return "You have no such map to hand."
	return "You have no %s to hand." % written(defs, key).trim_prefix("a ")


## 0.69.1: why `e` can't read a scroll of `key` ("" if they can): Magic.can_learn's words.
static func read_refusal(defs, e, key: String) -> String:
	if kind_of(key) != SPELL:
		return ""
	return String(Lazy.l("res://sim/systems/magic.gd").can_learn(defs, e, id_of(key)))


## Reads one plan of `key` out of `src` (its stacks): learned, used up. Every tier's reading.
static func read_from(world, defs, e, key: String, src: Array) -> String:
	if int(Inventory.take(src, item_for(key), 1, Inventory.LOWEST, null, key).qty) < 1:
		return "There's no such plan here."
	world.ledger_change(item_for(key), -1)
	learn(world, defs, e, key, "plan")
	world.record("read_plan", [e.id], {"plan": key})
	return ""


# --- old writings ---------------------------------------------------------------------------------

## An item and the plan it becomes: an old per-building writing (`teaches_plan`) is a
## written_plan of "structure:<x>"; anything else is itself (plan "").
static func normal(defs, item: String) -> Array:
	var t := String(defs.get_def("items", item).get("teaches_plan", ""))
	if t != "" and defs.has("items", ITEM):
		return [ITEM, "structure:" + t]
	return [item, ""]


static func _convert_stacks(world, defs, stacks: Array) -> int:
	var n := 0
	var i := 0
	while i < stacks.size():
		var st: Dictionary = stacks[i]
		var to := normal(defs, String(st.item))
		if String(to[1]) == "":
			i += 1
			continue
		stacks.remove_at(i)
		world.ledger_change(String(st.item), -int(st.qty))
		world.ledger_change(ITEM, int(st.qty))
		Inventory.add(stacks, ITEM, int(st.qty), float(st.spoil), 0, Inventory.NO_EN, String(to[1]))
		n += int(st.qty)
	return n


## On load: every old writing anywhere (packs, stores, what a fallen building holds) is a plan.
static func convert_old(world, defs) -> int:
	if not defs.has("items", ITEM):
		return 0
	var n := 0
	for id in world.entity_ids():
		n += _convert_stacks(world, defs, world.entities[id].inventory)
	for s in world.structures:
		if s.has("storage"):
			n += _convert_stacks(world, defs, s.storage)
		if s.get("left") is Array:
			n += _convert_stacks(world, defs, s.left)
		if s.get("kept") is Dictionary:   # (what outsiders left in it, "<id>:<item>": the item's new name)
			var kept: Dictionary = s.kept
			for k in kept.keys():
				var it := String(k).get_slice(":", 1)
				if String(normal(defs, it)[1]) != "":
					var nk := "%s:%s" % [String(k).get_slice(":", 0), ITEM]
					kept[nk] = int(kept.get(nk, 0)) + int(kept[k])
					kept.erase(k)
	return n


# --- villagers --------------------------------------------------------------------------------

static func is_scribe(defs, e) -> bool:
	return float(e.skills.get(SKILL, 0.0)) >= SCRIBE_LEVEL and not e.ai.has("trader") and not e.ai.has("undead") and e.kind == "person"


static func _held_plans(stacks: Array) -> int:
	return Inventory.count(stacks, ITEM)


## What a scribe would write now (every tier): {plan} when paper and ink are at home (`stacks`,
## the stores' stacks) or carried, the household keeps fewer than KEEP plans, and there is
## something they know and haven't a copy of (the most worth first); else {}.
static func _job_for(world, defs, e, stacks: Array, held: int) -> Dictionary:
	if e.id == world.pc or e.in_break or not is_scribe(defs, e):
		return NONE
	for item in [PAPER, INK]:
		if Inventory.count(stacks, item) + Inventory.count(e.inventory, item) < 1:
			return NONE
	if held >= KEEP:
		return NONE
	var best := ""
	var bw := -1.0
	for key in writable(world, defs, e):
		if Inventory.count_plan(stacks, ITEM, key) + Inventory.count_plan(e.inventory, ITEM, key) > 0:
			continue
		var w := worth(defs, key)
		if w > bw:
			best = key
			bw = w
	if best == "" and scroll_chance(e) >= SCRIBE_SCROLL_LEAST:   # 0.69.1: a scroll, only at a fair chance (rare)
		for key in scroll_writable(world, defs, e):
			if Inventory.count_plan(stacks, SCROLL, key) + Inventory.count_plan(e.inventory, SCROLL, key) > 0:
				continue
			var w := worth(defs, key)
			if w > bw:
				best = key
				bw = w
	return NONE if best == "" else {"plan": best}


## Priorities' "write" for a home: {by, plan, u} for its first scribe (by id) with something to
## write; else {}.
static func want(world, defs, home: Rect2i, people: Array, stacks: Array) -> Dictionary:
	if home.size == Vector2i.ZERO or not defs.has("skills", SKILL):
		return NONE
	var scribes := people.filter(func(o): return o.id != world.pc and is_scribe(defs, o))
	if scribes.is_empty():
		return NONE
	var held := _held_plans(stacks)
	for o in people:
		held += _held_plans(o.inventory)
	for o in scribes:
		var j := _job_for(world, defs, o, stacks, held)
		if not j.is_empty():
			return {"by": int(o.id), "plan": String(j.plan), "u": 0.5}
	return NONE


## The AI's job for `e` (every tier), from the household's want: {plan} when it is theirs to write
## and still could be; else {}.
static func job(world, defs, e, pri: Dictionary) -> Dictionary:
	if not pri.has("write") or int(pri.write.get("by", -1)) != int(e.id):
		return NONE
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return NONE
	var stacks: Array = Places.stock(world, defs, home)
	var held := _held_plans(stacks) + _held_plans(e.inventory)
	return _job_for(world, defs, e, stacks, held)


## The bubble: the paper and ink fetched from the stores at home, then the writing (Commands).
static func act(world, defs, e, j: Dictionary) -> void:
	if e.action != null and e.action.type == "write":
		return   # (writing: let it run)
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var home: Rect2i = Places.home_area(world, e)
	for item in [PAPER, INK]:
		if Inventory.count(e.inventory, item) < 1:
			if not AI._fetch_home(world, defs, e, home, null, item, 1):
				AI._bench(world, e, GOAL)
			return
	if AI._do(world, defs, e, {"type": "write_plan", "plan": String(j.get("plan", ""))}) != "":
		AI._bench(world, e, GOAL)


## The written plan out of the scribe's pack into the store at home (away from the player).
static func _put_by(world, defs, e, home: Rect2i) -> void:
	for item in [ITEM, SCROLL]:   # (0.69.1: a scroll too)
		var n := Inventory.count(e.inventory, item)
		if n > 0:
			Places.put_away_from(world, defs, e, home, e.inventory, item, n)


## The hourly tier's arm: an hour's writing (`t2.write` {plan, h}), finished at once from the pack
## and the stores at home when its hours are in.
static func act_away(world, defs, e, j: Dictionary) -> void:
	var home: Rect2i = Places.home_area(world, e)
	var key := String(j.get("plan", ""))
	if key == "" or home.size == Vector2i.ZERO:
		return
	var h: float = hours_done(e, key) + 1.0
	if h >= hours_for(key):
		put_down(e)
		finish(world, defs, e, key, [e.inventory] + Places.stores(world, defs, home).map(func(s): return s.storage))
		_put_by(world, defs, e, home)
		return
	e.t2["write"] = {"plan": key, "h": _kept_hours(h)}


## 1.7 (writing_gets_finished): the hours `e` has put into writing `key` so far, in whichever tier they were put in: a
## writing begun in sight goes on away from it, and the other way.
static func hours_done(e, key: String) -> float:
	var h := 0.0
	var w = e.t2.get("write")
	if w is Dictionary and String(w.get("plan", "")) == key:
		h = float(w.get("h", 0.0))
	var x: Dictionary = e.ai.get("write", NONE)
	if String(x.get("plan", "")) == key and x.has("at"):
		h = maxf(h, float(int(x.at) - int(x.since)) / Clock.HOUR)
	return h


static func put_down(e) -> void:
	e.t2.erase("write")
	if e.action == null or String(e.action.type) != "write":
		e.ai.erase("write")


## The day step and tier 3 (Chronicle._member_work): what hours the day leaves them go into the plan, and it is written
## when they come to enough (1.7: it took three left in one day, which a scribe called to the firewood every day never
## had), DAY_PLANS a day at most, while the job holds. Hours used.
static func member_day(world, defs, e, home: Rect2i, hours: float) -> float:
	if hours < SITTING or not is_scribe(defs, e):
		return 0.0
	var used := 0.0
	var stacks: Array = Places.stock(world, defs, home)
	for i in DAY_PLANS:
		var j := _job_for(world, defs, e, stacks, _held_plans(stacks) + _held_plans(e.inventory))
		if j.is_empty():
			break
		var key := String(j.plan)
		var done := hours_done(e, key)
		var left: float = maxf(0.0, hours_for(key) - done)
		if used + left > hours + 1e-6:
			e.t2["write"] = {"plan": key, "h": _kept_hours(done + hours - used)}
			used = hours
			break
		put_down(e)
		if finish(world, defs, e, key, [e.inventory] + Places.stores(world, defs, home).map(func(s): return s.storage)) < 0:
			break
		used += left
		_put_by(world, defs, e, home)
	return used


## Once a day: each household (never the player's own reading: theirs is the player's to do)
## holding a plan of something none of them knows has the one best placed to use it (the
## highest in its skill) read it, from the store or the pack it is in.
static func day(world, defs) -> void:
	if not defs.has("items", ITEM):
		return
	var Night = Lazy.l("res://sim/systems/night.gd")
	var P = Lazy.l("res://sim/systems/priorities.gd")
	var pc_home := Places.home_id(world, world.pc_entity()) if world.pc_entity() != null else ""
	for place in world.map.places:
		var hid := String(place.id)
		if hid == pc_home or not Night.mine_place(hid):
			continue
		var folk: Array = P.members(world, hid).filter(func(o): return o.id != world.pc and o.alive and not o.ai.has("trader") and not o.ai.has("undead"))
		if folk.is_empty():
			continue
		var home: Rect2i = Places.area(world, hid)
		var lists: Array = Places.stores(world, defs, home).map(func(s): return s.storage)
		for o in folk:
			lists.append(o.inventory)
		var keys := []
		for src in lists:
			for st in src:
				if is_writing(String(st.item)) and Inventory.plan_of(st) != "" and not Inventory.plan_of(st) in keys:
					keys.append(Inventory.plan_of(st))
		keys.sort()
		for key in keys:
			if kind_of(key) == MAP_KIND:
				continue   # 0.76: maps are read by explorers (systems/maps.gd)
			if not valid_key(defs, key) or folk.any(func(o): return knows(world, defs, o, key)):
				continue
			var sk := skill_of(defs, key)
			var by = null
			for o in folk:
				if kind_of(key) == SPELL and (read_refusal(defs, o, key) != "" or o.spells.size() >= SCROLL_READ_MOST):
					continue   # 0.69.1: a scroll: only a mage who could take it on (as a lesson's MAX_SPELLS)
				if by == null or float(o.skills.get(sk, 0.0)) > float(by.skills.get(sk, 0.0)):
					by = o
			if by == null:
				continue   # (kept: to sell)
			for src in lists:
				if Inventory.count_plan(src, item_for(key), key) > 0:
					read_from(world, defs, by, key, src)
					break


# --- traders ----------------------------------------------------------------------------------------

## A trader at a settlement (Far._deal_at, every tier): plans bought from its stores and its
## people's packs, one of each kind left with them, where the trader's worth is above the
## place's by the margin; then the trader's plans sold into its store where the place's worth is
## above theirs (one of each kind, of something nobody there knows). Each price whole coin
## between the two worths (Far._price). `worth_fn` (key -> the trader's worth) else the plain
## worth. Returns {sold: {key: n}, bought: {key: n}}.
static func trader_deal(world, defs, pack: Array, place_id: String, store, rep, coin: String, margin: float, cv: float, worth_fn := Callable()) -> Dictionary:
	var out := {"sold": {}, "bought": {}}
	if store == null or rep == null or coin == "" or not defs.has("items", ITEM):
		return out
	var Far = Lazy.l("res://sim/systems/far.gd")
	var P = Lazy.l("res://sim/systems/priorities.gd")
	var home: Rect2i = Places.area(world, place_id)
	var folk: Array = P.members(world, place_id).filter(func(o): return o.id != world.pc and o.alive)
	if Inventory.count(pack, ITEM) == 0 and Places.count_at(world, defs, home, ITEM) == 0 and not folk.any(func(o): return Inventory.count(o.inventory, ITEM) > 0):
		return out   # (no plans on either side: nothing to deal)
	var lists: Array = Places.stores(world, defs, home).map(func(s): return s.storage)
	for o in folk:
		lists.append(o.inventory)
	var tw := func(key: String) -> float:
		return float(worth_fn.call(key)) if worth_fn.is_valid() else worth_in(world, defs, key)
	# Bought: what the place holds beyond one of each.
	var keys := []
	for src in lists:
		for st in src:
			if String(st.item) == ITEM and Inventory.plan_of(st) != "" and not Inventory.plan_of(st) in keys:
				keys.append(Inventory.plan_of(st))
	keys.sort()
	for key in keys:
		var have := 0
		for src in lists:
			have += Inventory.count_plan(src, ITEM, key)
		var n := have - 1
		var purse := Inventory.count(pack, coin)
		if n <= 0 or purse <= 0 or not valid_key(defs, key):
			continue
		var t: float = tw.call(key)
		# 0.71 (systems/pricing.gd): each spare at what the village would think it, as it parts with them
		var vu: Array = Lazy.l("res://sim/systems/pricing.gd").lot(world, defs, rep, Inventory.key(item_for(key), 0, Inventory.NO_EN, key), n, false, lists).units
		var tu := []
		for i in n:
			tu.append(t)
		n = Far._worth_while(tu, vu, margin)
		if n <= 0:
			continue
		var pay: int = Far._lot_price(n, vu, tu, cv)
		while pay > purse and n > 1:
			n -= 1
			pay = Far._lot_price(n, vu, tu, cv)
		if pay < 0 or pay > purse:
			continue
		var left := n
		for src in lists:
			if left <= 0:
				break
			left -= int(Inventory.move(src, pack, ITEM, left, Inventory.LOWEST, null, key).qty)
		Far._move(pack, Far._into(world, defs, rep, home, store, coin).storage, coin, pay)
		out.bought[key] = n
	# Sold: one of each they carry that nobody there knows.
	var budget: int = (Places.count_at(world, defs, home, coin) + 1) / 2
	var carried := []
	for st in pack:
		if String(st.item) == ITEM and Inventory.plan_of(st) != "" and not Inventory.plan_of(st) in carried and not out.bought.has(Inventory.plan_of(st)):
			carried.append(Inventory.plan_of(st))
	carried.sort()
	for key in carried:
		if budget <= 0 or not valid_key(defs, key) or folk.any(func(o): return knows(world, defs, o, key)):
			continue
		var t: float = tw.call(key)
		var v := value_to(world, defs, rep, key)   # (0.71: the first copy, or one more beside those they hold)
		if v < t * margin:
			continue
		var pay: int = Far._price(1, t, v, cv)
		if pay < 0 or pay > budget:
			continue
		var into = Places.store_for(world, defs, rep, home, ITEM)
		if into == null:
			into = store
		if int(Inventory.move(pack, into.storage, ITEM, 1, Inventory.LOWEST, null, key).qty) < 1:
			continue
		Places.fetch_at(world, defs, home, coin, pay, pack, store)
		budget -= pay
		out.sold[key] = 1
	return out


# --- scribes on the map --------------------------------------------------------------------------

## How much a village leans to the writing trades (its bent: trade, magic, faith).
static func lean(world, defs, place_id: String) -> float:
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var v := 0.0
	for th in SCRIBE_THEMES:
		if defs.config.has("themes") and Bent.theme(defs, th).is_empty():
			continue
		v += float(SCRIBE_THEMES[th]) * float(Bent.strength(world, defs, place_id, th))
	return v


## Once a world (at founding and on an older world's first load): the SCRIBE_VILLAGES villages
## (two people or more and a store; never the player's home) where someone knows something worth
## writing, those leaning most to trade, magic or faith first (then by id), each have a scribe: the one of
## them (not the player) who knows the most worth writing, the best at crafting between equals,
## raised to SCRIBE_SKILL calligraphy, with SCRIBE_KIT in the store at home (through the ledger).
## No draw on the world's rng. Returns the scribes' ids.
static func populate(world, defs, _founding := false) -> Array:
	var hs = world.entities.get(world.homestead)
	var made := []
	if hs == null or hs.ai.has(SCRIBES) or not defs.has("skills", SKILL):
		return made
	hs.ai[SCRIBES] = 1
	var P = Lazy.l("res://sim/systems/priorities.gd")
	var pc_home := Places.home_id(world, world.pc_entity()) if world.pc_entity() != null else ""
	var ranked := []
	for p in world.map.places:
		var hid := String(p.id)
		if hid == pc_home:   # 0.97: the player's home only (the map's first clearing was skipped too: no village is special)
			continue
		var folk: Array = P.members(world, hid).filter(func(o): return o.id != world.pc and o.alive and not o.ai.has("trader") and not o.ai.has("undead"))
		if folk.size() < 2 or Places.store(world, defs, null, Places.area(world, hid)) == null:
			continue
		var knows_some := 1 if folk.any(func(o): return not writable(world, defs, o).is_empty()) else 0
		ranked.append([lean(world, defs, hid) + 10.0 * knows_some, hid, folk])
	ranked.sort_custom(func(a, b): return float(a[0]) > float(b[0]) or (float(a[0]) == float(b[0]) and String(a[1]) < String(b[1])))
	for r in ranked.slice(0, SCRIBE_VILLAGES):
		var best = null
		var bn := -1
		for o in r[2]:
			if float(o.skills.get(SKILL, 0.0)) >= SCRIBE_LEVEL:
				best = null
				break   # (one there already)
			var n := writable(world, defs, o).size()
			if best == null or n > bn or (n == bn and float(o.skills.get("crafting", 0.0)) > float(best.skills.get("crafting", 0.0))):
				best = o
				bn = n
		if best == null:
			continue
		best.skills[SKILL] = maxf(float(best.skills.get(SKILL, 0.0)), SCRIBE_SKILL)
		for key in SCRIBE_KNOWS:   # (the paper and ink trades, where they have to be learned: a scribe knows them)
			if valid_key(defs, key) and key in learnable(defs) and not knows(world, defs, best, key):
				learn(world, defs, best, key, "history")
		var st = Places.store(world, defs, best, Places.area(world, String(r[1])))
		for kit in SCRIBE_KIT:
			if defs.has("items", String(kit[0])):
				Inventory.add(st.storage, String(kit[0]), int(kit[1]))
				world.ledger_change(String(kit[0]), int(kit[1]))
		made.append(best.id)
		world.record("scribe_came", [best.id], {"place": String(r[1])}, true)
	return made


## 0.80: hours kept in `t2` as a save reads them back (rule 7: a whole number is an int after a
## reload, so 1.0 kept as 1.0 made a saved world differ from the one that went on).
static func _kept_hours(h: float):
	var v := snappedf(h, 0.001)
	return int(v) if v == floorf(v) else v
