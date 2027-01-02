extends RefCounted
## Item quality, and materials saved by skill (0.30, after Albion Online; playtest: "improves
## with the skill of the crafter, incentive to improve crafting").
##
## **Quality.** A made thing that is used rather than used up (an item with a `weapon`
## block, a clothing `slot` or the `tool` tag, and not one a light burns away) is plain,
## good or fine: `q` 0, 1, 2 on its stack (systems/inventory.gd). The grade is rolled when
## a craft makes it, from the maker's level in the process's skill, and the chance of better
## than plain falls as the maker's capacity falls below 1 (hungry, cold, worn out, hurt, sick:
## nobody does their best work in a bad state: the first base mechanic, needs), to none at
## PLAIN_AT (0.86: a slide; it was a switch at 1). A grade is +1
## damage (a weapon), +1 insulation (clothing), and a quarter more worth in trade and as
## a gift (the third base mechanic, bonds). No new meter: it is a word on the item.
##
## **One piece is one piece** (1.6, fewer_free_extras; the designer: "the whole chance-to-make-two
## thing for crafting"): a round of a craft that makes a garment, a weapon, a tool, a pack, or a hanging
## never gives a second for skill, luck, or a blessing (`piece`, read by Work.yield_of): skill
## makes it finer, above. What is made by the batch (charcoal, rope, thread, torches, food, a
## remedy) still comes out larger from better hands.
##
## **Materials saved.** A round of a craft that turns materials into something else has a
## chance, 1% a level of its skill, that one unit of one input is not used up. Food being
## cooked or dried is not a material (the input is the thing itself), nor are seed sown or
## fodder fed. The same rule wherever a craft completes: Work._complete (the bubble and the
## hourly tier's forge and clothes arms), Smithing._forge_day and Chronicle._clothes (the
## day step).
##
## Every draw is `world.rng`'s, and a draw is made only when it could matter (a gradable
## output and a chance above nothing; a craft with materials and a skill above 0).

const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Why := preload("res://sim/core/why.gd")   # 1.3 (report_parity): the debug tally of work done

const PLAIN := 0
const GOOD := 1
const FINE := 2
const WORDS := ["", "good", "fine"]

# The chance of good-or-better work: nothing up to GOOD_FROM, then GOOD_PER_LEVEL a level, to
# GOOD_MAX; the chance of fine work: nothing up to FINE_FROM, then FINE_PER_LEVEL a level, to FINE_MAX.
# 1.3 (smith_quality_rate, skill_pace; the designer: "My smithing is level 21, I shouldn't be smithing
# fine and good items as often as I am", and master is 50, the second step 75): keyed to that scale.
# Plain / good / fine: at 21 about 76 / 23 / 1%; at 50 32 / 43 / 24%; at 75 10 / 50 / 40% (what 21
# gave before: then good from 3 at 8% a level to 90% by 14, fine from 10 at 4% to 40% by 20).
const GOOD_FROM := 5.0
const GOOD_PER_LEVEL := 0.015
const GOOD_MAX := 0.9
const FINE_FROM := 20.0
const FINE_PER_LEVEL := 0.008
const FINE_MAX := 0.4
## Below this capacity the work is not all it could be (Quality.fit: the Craft and Do rows' warning).
const NEEDS_CAPACITY := 1.0
## 0.86 (playtest: "anything below full capacity makes everything plain" was a hard switch): the
## chance of good work slides down with capacity, from all of it at full to none at PLAIN_AT and
## below; fine work's falls faster (the slide squared). Exhausted (0.7) keeps 40% of the chance
## of good and 16% of fine; starving or frozen, plain. Ties and cost: the first base mechanic (needs);
## one multiply in the roll, and still no draw when it can only be plain.
const PLAIN_AT := 0.5

const DAMAGE_PER_GRADE := 1
const INSULATION_PER_GRADE := 1.0
const WORTH_PER_GRADE := 0.25      # trade worth and a gift's warmth

const RETURN_PER_LEVEL := 0.01     # the chance a round of a craft saves one unit of one input (1.6, fewer_free_extras: half the 0.02 it was)
const PILE := 10                   # 1.6 (fewer_free_extras): a thing that stacks at least this high is a stuff made by the batch; lower, a piece (`piece`)


# --- which things have a grade ------------------------------------------------------------

static var _gradable := {}
static var _gradable_defs = null


## Whether an item carries a grade: a weapon, slotted clothing, a tool, or a shield (1.7: whatever has a `block`), and not something
## a light burns away (a torch is spent like food is eaten).
static func gradable(defs, item: String) -> bool:
	if _gradable_defs != defs:
		_gradable_defs = defs
		_gradable = {}
	if not _gradable.has(item):
		var d: Dictionary = defs.get_def("items", item)
		var yes: bool = d.has("weapon") or String(d.get("slot", "")) != "" or "tool" in d.get("tags", []) or d.has("remedy") or int(d.get("block", 0)) > 0   # 1.7 (fine_shields): and whatever blocks, a shield (Arms.block_of); 0.46: a remedy, good or fine, works better (Remedies.potency)
		if yes and d.has("light") and bool(d.light.get("consumed", true)) and String(d.light.get("fuel", "")) == "":
			yes = false
		if int(d.get("pouch", 0)) > 0:   # 0.68: a coin pouch holds what it holds, plain (its slot is no warmth)
			yes = false
		_gradable[item] = yes
	return _gradable[item]


## Whether a stack of it may carry a grade at all: made gear, and (1.5, systems/seeds.gd) seed: it is
## bred, not made, so nothing that rolls a maker's grade asks this.
static func graded(defs, item: String) -> bool:
	return gradable(defs, item) or Lazy.l("res://sim/systems/farming.gd")._is_seed(defs, item)


## Whether a process makes something that carries a grade.
static func makes_gear(defs, d: Dictionary) -> bool:
	if String(d.get("kind", "")) != "craft":
		return false
	for o in d.get("outputs", []):
		if gradable(defs, String(o.item)):
			return true
	return false


# --- the grade ----------------------------------------------------------------------------

## The chance of good work or better at a skill level.
static func chance_good(level: float) -> float:
	return clampf((level - GOOD_FROM) * GOOD_PER_LEVEL, 0.0, GOOD_MAX)


## The chance of fine work at a skill level.
static func chance_fine(level: float) -> float:
	return clampf((level - FINE_FROM) * FINE_PER_LEVEL, 0.0, FINE_MAX)


## Whether someone is in a state to do their best work (at full capacity).
static func fit(defs, e) -> bool:
	return Needs.capacity(defs, e) >= NEEDS_CAPACITY - 1e-9


## 0.96 (the designer: "'Tired: crafted items likely plain' shows when sick or injured, not tired"):
## what most holds `e` below full capacity, in a word: "Tired" (rest), "Hungry", "Thirsty", "Cold",
## "Hurt" (injuries), "Sick" (a disease), else that need's stage; "" when fit.
const UNFIT_WORDS := {"rest": "Tired", "food": "Hungry", "water": "Thirsty", "warmth": "Cold"}

static func unfit_word(defs, e) -> String:
	if fit(defs, e):
		return ""
	var worst := 1.0
	var word := ""
	for id in defs.ids("needs"):
		var st: Dictionary = Needs.stage_of(defs, e, id)
		var c := float(st.get("effects", {}).get("capacity", 1.0))
		if c < worst - 1e-9:
			worst = c
			word = String(UNFIT_WORDS.get(id, String(st.get("label", id))))
	var inj: float = Lazy.l("res://sim/systems/injuries.gd").capacity_mult(defs, e)
	if inj < worst - 1e-9:
		worst = inj
		word = "Hurt"
	var dis: float = Lazy.l("res://sim/systems/disease.gd").capacity_mult(defs, e)
	if dis < worst - 1e-9:
		word = "Sick"
	return word if word != "" else "Worn out"


## 0.86: how much of the chance of good work `e`'s state leaves, 0..1 (fine work's: this squared).
static func state_mult(defs, e) -> float:
	var cap: float = Needs.capacity(defs, e)
	if cap >= NEEDS_CAPACITY - 1e-9:
		return 1.0
	return clampf((cap - PLAIN_AT) / (NEEDS_CAPACITY - PLAIN_AT), 0.0, 1.0)


## The grade of one thing made now by `e` with the skill. One draw, and none when the
## answer can only be plain.
static func roll(world, defs, e, skill: String) -> int:
	var level: float = e.skills.get(skill, 0.0)
	level += Lazy.l("res://sim/systems/buildings.gd").beside(world, defs, e, "craft_levels", skill)   # 0.40: a workshop beside them
	level += Lazy.l("res://sim/systems/bent.gd").craft(world, defs, e, "craft_levels", skill)   # 0.60: a village given to stone and iron works finer
	var m := state_mult(defs, e)   # 0.86: a slide, not a switch
	var good := chance_good(level) * m
	if good <= 0.0:
		return PLAIN
	var r: float = world.rng.randf()
	if r < chance_fine(level) * m * m:
		return FINE
	return GOOD if r < good else PLAIN


## Adds `n` made things to `stacks`, each with its own grade when the item carries one.
## Returns the best grade made (0 for anything that has none). The ledger is the caller's.
## 0.69.1 (playtest: "2x fine staves" when one was fine and one good): with `mix`, made things of
## more than one grade are counted there, item -> [plain, good, fine] (`made_data`'s "qn").
## 1.3.2: `least`, the grade it can't come out below (a thing made over: `over_grade`).
static func add_made(world, defs, e, d: Dictionary, stacks: Array, item: String, n: int, mix = null, least := PLAIN) -> int:
	if Why.on:   # 1.3 (report_parity, debug builds only)
		Why.by(world, e, d)
	if n <= 0:
		return PLAIN
	if not gradable(defs, item) or String(d.get("kind", "")) != "craft":
		Inventory.add(stacks, item, n)
		return PLAIN
	var best := PLAIN
	var by := [0, 0, 0]
	for i in n:
		var q := maxi(least, roll(world, defs, e, String(d.get("skill", ""))))
		Inventory.add(stacks, item, 1, 0.0, q)
		best = maxi(best, q)
		by[clampi(q, 0, 2)] += 1
	if mix is Dictionary and by.count(0) < 2:   # (more than one grade among them)
		mix[item] = by
	return best


static func worth_mult(q: int) -> float:
	return 1.0 + WORTH_PER_GRADE * q


## "fine spear", "spear".
static func words(defs, item: String, q: int, n := -1) -> String:   # 0.59: `n`, the label for that many (Defs.item_words)
	var label: String = String(defs.get_def("items", item).get("label", item)).to_lower() if n < 0 else defs.item_words(item, n)
	return label if q <= 0 or q >= WORDS.size() else "%s %s" % [WORDS[q], label]


# --- one piece or a batch (1.6, fewer_free_extras) -------------------------------------------

static var _pieces := {}
static var _pieces_defs = null

## Whether `item` is a piece, made one at a time, and not a stuff made by the batch. Read off the item,
## so a new one falls on its side by itself: a thing worn, wielded, or worked with (`gradable`) is a
## piece, a remedy aside (it is brewed by the dose); anything else is by how it stacks: rope, charcoal,
## torches, and food pile up by the ten and more (PILE), a shield, a tent, or a purse doesn't.
static func piece(defs, item: String) -> bool:
	if _pieces_defs != defs:
		_pieces_defs = defs
		_pieces = {}
	if not _pieces.has(item):
		var it: Dictionary = defs.get_def("items", item)
		_pieces[item] = (gradable(defs, item) and not it.has("remedy")) or int(it.get("stack", 1)) < PILE
	return _pieces[item]


## Whether a round of craft `d` makes a piece: exactly what the recipe says, whoever's hands it is in.
static func makes_piece(defs, d: Dictionary) -> bool:
	return String(d.get("kind", "")) == "craft" and not d.get("outputs", []).is_empty() and piece(defs, String(d.outputs[0].item))


# --- made over (1.3.2; playtest: "dyeing my tunic created two new tunics") ------------------

## The finished thing a craft makes over into another ("" for none): an input that is itself worn
## or wielded (a tunic dyed, a cloak lined, a jerkin studded). It is that very thing changed, so
## skill never saves it (it was both kept and dyed), one comes out for one (never the yield's
## second), and it comes out no plainer than it went in. Cloth and iron are materials, as before.
static func made_over(defs, d: Dictionary) -> String:
	if String(d.get("kind", "")) != "craft" or d.get("outputs", []).is_empty():
		return ""
	for inp in d.get("inputs", []):
		if gradable(defs, String(inp.item)):
			return String(inp.item)
	return ""


## The grade the thing about to be made over has in `stacks` (the plainest goes first, as `take` has it).
static func over_grade(defs, d: Dictionary, stacks: Array) -> int:
	var item := made_over(defs, d)
	var least := -1
	if item != "":
		for st in stacks:
			if String(st.item) == item and int(st.qty) > 0:
				least = int(st.get("q", 0)) if least < 0 else mini(least, int(st.get("q", 0)))
	return maxi(PLAIN, least)


# --- materials saved ----------------------------------------------------------------------

## The inputs of a process that skill can save: those of a craft with inputs and outputs
## that is not sowing, field or animal work, less any input that is food or drink (that is
## the thing being cooked or dried, not a material). Item ids, in the data's order.
static func saveable(defs, d: Dictionary) -> Array:
	var out := []
	if String(d.get("kind", "")) != "craft" or d.get("outputs", []).is_empty():
		return out
	if d.has("plants") or d.has("crop_work") or d.has("animal_work") or d.get("mints", false):   # (0.97: a strike spends its ingot, always)
		return out
	for inp in d.get("inputs", []):
		if gradable(defs, String(inp.item)):   # 1.3.2: the thing being made over isn't a material (`made_over`)
			continue
		var it: Dictionary = defs.get_def("items", String(inp.item))
		var props: Dictionary = it.get("properties", {})
		if "food" in it.get("tags", []) or float(props.get("nutrition", 0.0)) > 0.0 or float(props.get("hydration", 0.0)) > 0.0:
			continue
		if not String(inp.item) in out:
			out.append(String(inp.item))
	return out


static func chance_saved(level: float) -> float:
	return clampf(level * RETURN_PER_LEVEL, 0.0, 1.0)


## 0.93 (playtest: "eight belts off the last piece of leather"): a save of the same input
## round after round grows unlikely: each save in a row of that item takes the chance down to
## STREAK_MULT of what it was, so the last piece is spent within a couple of rounds. Kept as
## `ai.saved_run` [item, saves in a row]; a round that saves nothing (or another item) ends it.
const STREAK_MULT := 0.25

static func streak_mult(e, item: String) -> float:
	var run = e.ai.get("saved_run", null)
	if run is Array and run.size() == 2 and String(run[0]) == item:
		return pow(STREAK_MULT, int(run[1]))
	return 1.0


static func _note_streak(e, saved: String) -> void:
	if saved == "":
		e.ai.erase("saved_run")
		return
	var run = e.ai.get("saved_run", null)
	var n := int(run[1]) + 1 if run is Array and run.size() == 2 and String(run[0]) == saved else 1
	e.ai["saved_run"] = [saved, n]


## Uses up one round's inputs from `stacks` (the plainest first; 1.5: the best seed), through the ledger, less
## the one unit skill saved. Returns the item saved, or "".
static func spend_inputs(world, defs, e, d: Dictionary, stacks: Array) -> String:
	if Why.on:   # 1.3 (report_parity, debug builds only)
		Why.by(world, e, d)
	var saved := ""
	var can := saveable(defs, d)
	var chance := chance_saved(Lazy.l("res://sim/systems/work.gd").effective_level(defs, float(e.skills.get(String(d.get("skill", "")), 0.0))))   # 0.35
	if not can.is_empty() and chance > 0.0:
		# (the roll first, the pick only under the plain chance, then the streak: the same odds, and with
		# no streak the very draws of before; picking first drew a number every round and moved the
		# world's stream: a mover in check_paths053, a stand-in's word and a patrol in check_trip067)
		var r: float = world.rng.randf()
		if r < chance:
			var pick: String = can[0] if can.size() == 1 else can[world.rng.randi_range(0, can.size() - 1)]
			if r < chance * streak_mult(e, pick):
				saved = pick
	_note_streak(e, saved)
	for inp in d.inputs:
		var n := int(inp.qty)
		if String(inp.item) == saved:
			n -= 1
			saved += "!"  # one unit only, even if the item is listed twice
		if n > 0:
			world.ledger_change(inp.item, -int(Inventory.take(stacks, inp.item, n, Inventory.BEST if d.has("plants") else Inventory.LOWEST).qty))
	return saved.trim_suffix("!")


# --- words (the screen) ---------------------------------------------------------------------

## A `made` event as words: ["+1 fine spear", "1 pole saved"].
static func made_bits(defs, data: Dictionary) -> PackedStringArray:
	var bits := PackedStringArray()
	var grades: Dictionary = data.get("q", {})
	var mix: Dictionary = data.get("qn", {})   # 0.69.1: each grade's count when they were mixed
	for k in data.get("made", {}):
		var by = mix.get(k)
		if by is Array and by.size() == 3:
			for g in [FINE, GOOD, PLAIN]:
				if int(by[g]) > 0:
					bits.append("+%d %s" % [int(by[g]), words(defs, String(k), g, int(by[g]))])
			continue
		if int(data.made[k]) <= 0:
			continue   # 1.3 (zero_harvest): never "+0"
		var told: String = Lazy.l("res://sim/systems/work.gd").find_told(defs, String(data.get("process", "")), String(k))   # 1.3 (charcoal_seams): "+3 charcoal from a seam of coal"
		bits.append("+%d %s%s" % [int(data.made[k]), words(defs, String(k), int(grades.get(k, 0)), int(data.made[k])), (" " + told) if told != "" else ""])
	var saved := String(data.get("saved", ""))
	if saved != "" and defs.has("items", saved):
		bits.append("%s saved" % defs.count_words(saved, 1))
	return bits


## What a grade gives a thing, for its description: "" for things that carry none.
## `q` is the grade of the one being read about.
static func gives(defs, item: String, q := 0) -> String:
	if not gradable(defs, item):
		return ""
	var d: Dictionary = defs.get_def("items", item)
	var per := PackedStringArray()
	if d.has("weapon"):
		per.append("+%d damage" % DAMAGE_PER_GRADE)
	if String(d.get("slot", "")) != "":
		per.append("+%d warmth" % int(INSULATION_PER_GRADE))
	if int(d.get("block", 0)) > 0:   # 1.7
		per.append("more shots stopped, and for a fine one +1 armour")
	if d.has("remedy"):   # 0.46
		per.append("works %d%% better" % roundi(Lazy.l("res://sim/systems/remedies.gd").GRADE_POTENCY * 100.0))
	per.append("worth %d%% more in trade and as a gift" % roundi(WORTH_PER_GRADE * 100.0))
	var out := "Made plain, good, or fine, by the maker's skill and only when nothing ails them. Each grade: %s." % ", ".join(per)
	if q > 0:
		var now := PackedStringArray()
		if d.has("weapon"):
			now.append("%s+%d" % [String(d.weapon.damage), DAMAGE_PER_GRADE * q])
		if String(d.get("slot", "")) != "":
			now.append("warmth +%d" % int(float(d.get("properties", {}).get("insulation", 0.0)) + INSULATION_PER_GRADE * q))
		if int(d.get("block", 0)) > 0:
			now.append("armour %d" % Lazy.l("res://sim/systems/arms.gd").block_of(defs, item, q))
		out = "This one is %s%s.\n%s" % [WORDS[q], (": " + ", ".join(now)) if not now.is_empty() else "", out]
	return out


## The Skills card's lines for a skill at a level: the chance of good and fine work, if
## any craft of the skill makes gear, and of saving materials, if any uses them.
static func skill_lines(defs, skill: String, level: float) -> PackedStringArray:
	var out := PackedStringArray()
	var gear := false
	var saves := false
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("skill", "")) != skill:
			continue
		gear = gear or makes_gear(defs, d)
		saves = saves or not saveable(defs, d).is_empty()
	if gear:
		var fine := chance_fine(level)
		var good := chance_good(level) - fine
		if chance_good(level) <= 0.0:
			out.append("Gear you make is plain. Good work starts at level %d, fine at %d." % [int(GOOD_FROM) + 1, int(FINE_FROM) + 1])
		else:
			out.append("Gear you make: %d%% good, %d%% fine (when nothing ails you)." % [roundi(good * 100.0), roundi(fine * 100.0)])
	if saves:
		out.append("Materials: a %d%% chance a round to save one (%d%% a level)." % [roundi(chance_saved(Lazy.l("res://sim/systems/work.gd").effective_level(defs, level)) * 100.0), roundi(RETURN_PER_LEVEL * 100.0)])
	return out
