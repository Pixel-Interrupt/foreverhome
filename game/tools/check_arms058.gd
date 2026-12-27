extends SceneTree
## 0.58: caster weapons and two hands (sim/systems/casting.gd, sim/systems/arms.gd; the player's
## decisions: staves and idols imbued to cut one spell's price, made only from writing, dear,
## breakable, imbued at the price of the spell's own needs; two-handed staves, bows, pike,
## greatsword, maul; no staff with a shield, no shield with a bow out, the sling one-handed
## with a shield; the stance leaning the choice, for villagers and the player alike).
## tests/test_arms058.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_arms058.gd [-- --playtest /abs/world5.json] [only names...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Casting := preload("res://sim/systems/casting.gd")
const Smithing := preload("res://sim/systems/smithing.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Work := preload("res://sim/systems/work.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

const PLAYTEST := "user://playtest/world5.json"
## The player's world at day 159 (0.57.0): the raid in which Yara, Aggressive · Magic with a longbow,
## walked toward firebolt's reach and never struck (fight recorded at 13741950).
const PLAYTEST6 := "user://playtest/world6.json"
const RAIDERS6 := [1558, 1559, 1562, 1563, 1565, 1566]
const PAD := 200

var defs: Defs
var playtest := PLAYTEST
var playtest6 := PLAYTEST6


func _initialize() -> void:
	var args: Dictionary = Args.parse()
	playtest = String(args.get("playtest", PLAYTEST))
	playtest6 = String(args.get("playtest6", PLAYTEST6))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := Array(OS.get_cmdline_user_args()).filter(func(a): return not String(a).begins_with("--") and not String(a).begins_with("/"))
	var failed := 0
	for name in ["the_data_holds_together", "two_hands_by_the_data", "melee_leans_with_the_stance", "ranged_leans_with_the_stance",
			"a_staff_and_a_shield_never_together", "held_it_costs_less", "imbuing_drains_the_matching_need",
			"it_breaks_and_leaves_the_ledger", "only_writing_teaches_it", "a_fight_through_a_staff",
			"villagers_imbue_and_make_them", "villagers_lean_by_their_stance", "the_smith_forges_two_handers",
			"a_world_with_casters_survives_a_save", "a_bolt_out_of_reach_shoots_the_bow", "playtest_raiders_are_shot",
			"playtest_world_loads"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	return Duel.world(defs, p_seed)


func _give(w: World, e, items: Array, q := 0) -> void:
	for it in items:
		Inventory.add(e.inventory, String(it), 1, 0.0, q)
		w.ledger_change(String(it), 1)


func _strip(w: World, e) -> void:
	for s in e.inventory:
		w.ledger_change(s.item, -int(s.qty))
	e.inventory = []


func _full(e) -> void:
	for n in defs.ids("needs"):
		e.needs[n] = 100.0


func _magic(w: World, e, spells: Array) -> void:
	e.skills["magic"] = maxf(1.0, float(e.skills.get("magic", 0.0)))
	for sp in spells:
		if not Magic.knows(e, sp):
			Magic.learn(w, defs, e, sp)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func _held_item(e, kind: String) -> String:
	return String(Arms.hand(defs, e, kind).get("item", ""))


# --- scenarios -------------------------------------------------------------------------------

## Every staff and idol names a blank that is one, every imbued one a spell with a need price;
## the writings teach the lores, the lores gate the crafts, and the finds and traders carry them.
func the_data_holds_together() -> String:
	var blanks := 0
	var imbued := 0
	for id in defs.listed("items"):
		var c: Dictionary = defs.get_def("items", id).get("caster", {})
		if c.is_empty():
			continue
		if not c.has("spell"):
			blanks += 1
			if Casting.imbuable(defs, id).is_empty():
				return "%s can be imbued for nothing" % id
			continue
		imbued += 1
		var b := String(c.get("blank", ""))
		if b == "" or defs.get_def("items", b).get("caster", {}).has("spell"):
			return "%s: its blank %s isn't a blank" % [id, b]
		if String(defs.get_def("spells", String(c.spell)).get("cast_cost", {}).get("need", "")) == "":
			return "%s: %s has no need price to cut" % [id, c.spell]
		if float(c.mult) != float(defs.get_def("items", b).caster.mult) or int(c.hands) != int(defs.get_def("items", b).caster.hands):
			return "%s should cut and hold as its blank does" % id
	if blanks != 2 or imbued < 8:
		return "two blanks and their spells (%d blanks, %d imbued)" % [blanks, imbued]
	for pair in [["staff_writing", "staffcraft", "carve_staff"], ["idol_writing", "idolcraft", "carve_idol"]]:
		if String(defs.get_def("items", pair[0]).get("teaches_lore", "")) != pair[1]:
			return "%s should teach %s" % [pair[0], pair[1]]
		if String(defs.get_def("processes", pair[2]).get("requires", {}).get("lore", "")) != pair[1]:
			return "%s should want %s" % [pair[2], pair[1]]
	var found := {}
	for sid in ["ruin", "healers_hut", "cave"]:
		for f in defs.get_def("structures", sid).get("finds", []):
			for it in f.get("items", []):
				found[String(it)] = true
	var market: Array = defs.config.far.kinds.market.makes.map(func(m): return String(m.item))
	for wr in ["staff_writing", "idol_writing"]:
		if not found.has(wr) or not wr in market:
			return "%s should be found in ruins and sold by a market town (found %s, market %s)" % [wr, found.has(wr), wr in market]
	# Nobody on the map knows a caster's lore (Maud included): only writing teaches it.
	for mp in defs.maps.values().map(func(m): return m.meta).reduce(func(acc, m): return acc + m.get("people", []), []):
		for lr in mp.get("lore", []):
			if Casting.is_lore(String(lr)):
				return "%s knows %s from the map: only writing should teach it" % [mp.name, lr]
	print("  %d blanks, %d imbued; staff x%.2f two hands, idol x%.2f one hand" % [blanks, imbued, float(defs.get_def("items", "staff").caster.mult), float(defs.get_def("items", "idol").caster.mult)])
	return ""


## Two hands: every bow, the staff, the axe, pike, greatsword and maul; one: the spears, the club,
## the knife and the sling.
func two_hands_by_the_data() -> String:
	for it in ["bow", "longbow", "staff", "axe", "pike", "greatsword", "maul"]:
		if Arms.hands(defs.get_def("items", it).weapon) != 2:
			return "%s should take both hands" % it
	for it in ["spear", "iron_spear", "club", "knife", "sling"]:
		if Arms.hands(defs.get_def("items", it).weapon) != 1:
			return "%s should take one hand" % it
	if int(defs.get_def("items", "idol").caster.hands) != 1:
		return "an idol is held in one hand"
	var p: Dictionary = defs.get_def("items", "pike").weapon
	var g: Dictionary = defs.get_def("items", "greatsword").weapon
	var m: Dictionary = defs.get_def("items", "maul").weapon
	if int(p.range) != 3 or not Arms.has_trait(g, "cleave") or not Arms.has_trait(m, "stun"):
		return "pike reach 3, greatsword cleave, maul stun"
	if String(defs.get_def("processes", "make_pike_haft").skill) != "crafting" or String(defs.get_def("processes", "forge_pike").requires.station) != "forge":
		return "the haft is crafted, the pike forged"
	print("  pike %s r%d, greatsword %s cleave, maul %s stun, staff %s; all two hands" % [p.damage, int(p.range), g.damage, m.damage, defs.get_def("items", "staff").weapon.damage])
	return ""


## Melee: the same pack, taken up by the stance. Aggressive the two-hander, Defensive and
## Protect a one-hander and the shield, Subdue the maul.
func melee_leans_with_the_stance() -> String:
	var w := _world(3)
	var pc := w.pc_entity()
	_strip(w, pc)
	_give(w, pc, ["iron_spear", "shield", "greatsword", "pike", "axe", "club", "maul"])
	var want := {"aggressive": ["greatsword", false], "defensive": ["iron_spear", true], "protect": ["iron_spear", true], "subdue": ["maul", false]}
	for intent in want:
		pc.stance = {"intent": intent, "method": "melee"}
		var got := _held_item(pc, "melee")
		var sh: bool = not Arms.shield_held(defs, pc, "melee").is_empty()
		print("  %s: %s%s, armour %d" % [intent, got, " + shield" if sh else "", Arms.armour(defs, pc, "melee")])
		if got != String(want[intent][0]) or sh != bool(want[intent][1]):
			return "%s should take up %s%s (took %s, shield %s)" % [intent, want[intent][0], " and the shield" if want[intent][1] else "", got, sh]
	# No shield, Defensive: the pike's reach beats the spear's when no hand is wanted for a shield.
	_strip(w, pc)
	_give(w, pc, ["iron_spear", "pike"])
	pc.stance = {"intent": "defensive", "method": "melee"}
	if _held_item(pc, "melee") != "pike":
		return "Defensive with no shield should hold the pike over the spear (%s)" % _held_item(pc, "melee")
	return ""


## Ranged: Aggressive the longbow (and no shield with it out), Defensive and Protect the sling and
## shield; with no shield, Defensive still shoots the longbow.
func ranged_leans_with_the_stance() -> String:
	var w := _world(3)
	var pc := w.pc_entity()
	_strip(w, pc)
	_give(w, pc, ["longbow", "sling", "shield", "spear"])
	for row in [["aggressive", "longbow", false], ["defensive", "sling", true], ["protect", "sling", true]]:
		pc.stance = {"intent": row[0], "method": "ranged"}
		var got := _held_item(pc, "ranged")
		var sh: bool = not Arms.shield_held(defs, pc, "ranged").is_empty()
		print("  %s · ranged: %s%s" % [row[0], got, " + shield" if sh else ""])
		if got != String(row[1]) or sh != bool(row[2]):
			return "%s should shoot %s%s (%s, shield %s)" % [row[0], row[1], " with the shield" if row[2] else " (no shield)", got, sh]
	pc.stance = {"intent": "aggressive", "method": "ranged"}
	if Arms.armour(defs, pc, "ranged") != Needs.carried_armour(defs, pc):
		return "with a bow out the shield gives nothing"
	_strip(w, pc)
	_give(w, pc, ["longbow", "sling"])
	pc.stance = {"intent": "defensive", "method": "ranged"}
	if _held_item(pc, "ranged") != "longbow":
		return "Defensive with no shield should shoot the longbow"
	return ""


## A staff and a shield are never held together; an idol and a shield are. A bolt alone is still
## thrown with one hand, so the shield counts (0.42's rule).
func a_staff_and_a_shield_never_together() -> String:
	var w := _world(4)
	var pc := w.pc_entity()
	_strip(w, pc)
	_magic(w, pc, ["firebolt", "ward"])
	_give(w, pc, ["shield"])
	pc.stance = {"intent": "aggressive", "method": "magic"}
	if Arms.shield_held(defs, pc, "magic").is_empty():
		return "a bolt alone is thrown with one hand: the shield counts"
	_give(w, pc, ["staff_firebolt"])
	for row in [["aggressive", "staff_firebolt", false], ["defensive", "staff_firebolt", false], ["protect", "", true]]:
		pc.stance = {"intent": row[0], "method": "magic"}
		var h := Casting.held(defs, pc)
		var sh: bool = not Arms.shield_held(defs, pc, "magic").is_empty()
		print("  %s · magic, staff and shield: holds %s%s" % [row[0], String(h.get("item", "nothing")), " + shield" if sh else ""])
		if String(h.get("item", "")) != String(row[1]) or sh != bool(row[2]):
			return "%s should hold %s%s (%s, shield %s)" % [row[0], row[1] if row[1] != "" else "the shield", "" if row[2] else ", no shield", h, sh]
		if not h.is_empty() and sh:
			return "a staff and a shield together"
	_give(w, pc, ["idol_ward"])
	pc.stance = {"intent": "protect", "method": "magic"}
	var hi := Casting.held(defs, pc)
	if String(hi.get("item", "")) != "idol_ward" or Arms.shield_held(defs, pc, "magic").is_empty():
		return "Protect should hold the ward idol and the shield (%s)" % [hi]
	print("  protect · magic, with a ward idol too: idol_ward + shield")
	return ""


## The price: a staff held for firebolt 0.7 of it, an idol 0.8, a good staff 0.65; bolts from full
## warmth before the stance stops short of freezing: 2 bare, 3 with an idol, 4 with a staff.
func held_it_costs_less() -> String:
	var w := _world(5)
	var pc := w.pc_entity()
	_strip(w, pc)
	_magic(w, pc, ["firebolt"])
	var base := float(Magic.costs(defs, "firebolt")[0].drain)
	# 0.68: how many bolts from full warmth comes from the data (the price, the deadly stage's line):
	# a cast must leave a second's price above it, so n bolts while 100 - (n + 2) x price > the
	# line. At 0.58's price of 25 that was 2 bare, 3 with an idol, 4 with a staff; at 15, 5, 7, 8.
	# What the check holds is that a focus held for it gives more bolts than bare hands.
	var line := Magic.deadly_floor(defs.get_def("needs", "warmth"))
	var rows := [["", 0, 1.0], ["idol_firebolt", 0, 0.8], ["staff_firebolt", 0, 0.7], ["staff_firebolt", 1, 0.65]]
	var bare_n := -1
	for row in rows:
		_strip(w, pc)
		if row[0] != "":
			_give(w, pc, [row[0]], int(row[1]))
		var got := float(Magic.costs(defs, "firebolt", pc)[0].drain)
		if absf(got - base * float(row[2])) > 1e-6:
			return "%s (grade %d): firebolt should cost %.2f warmth, costs %.2f" % [row[0], row[1], base * float(row[2]), got]
		_full(pc)
		var n := 0
		while Magic.survivable(defs, pc, "firebolt") and n < 20:
			var c := float(Magic.costs(defs, "firebolt", pc)[0].drain)
			pc.needs["warmth"] = float(pc.needs.warmth) - c
			n += 1
		print("  %s: firebolt %.2f warmth; from full warmth %d bolts before the stance stops" % [row[0] if row[0] != "" else "bare", got, n])
		var want := maxi(0, int(ceil((100.0 - line) / got - 2.0 - 1e-9)))
		if row[1] == 0 and n != want:
			return "%s: %d bolts from full warmth (want %d at %.2f a bolt)" % [row[0], n, want, got]
		if row[0] == "":
			bare_n = n
		elif n <= bare_n:
			return "%s: %d bolts from full warmth, no more than bare hands' %d" % [row[0], n, bare_n]
	# Only the spell it is imbued for.
	_strip(w, pc)
	_magic(w, pc, ["mend"])
	_give(w, pc, ["staff_firebolt"])
	if absf(float(Magic.costs(defs, "mend", pc)[0].drain) - float(Magic.costs(defs, "mend")[0].drain)) > 1e-6:
		return "a firebolt staff cuts only firebolt"
	# Paid through pay: the event says so and the need takes the lesser price.
	_full(pc)
	pc.needs["rest"] = 100.0
	_strip(w, pc)
	_give(w, pc, ["staff_mend"])
	Magic.pay(w, defs, pc, "mend", pc.id)
	var ev: Dictionary = w.events[-1] if String(w.events[-1].kind) == "cast" else {}
	for i in range(w.events.size() - 1, maxi(0, w.events.size() - 4), -1):
		if String(w.events[i].kind) == "cast":
			ev = w.events[i]
			break
	if absf(float(pc.needs.rest) - (100.0 - 30.0 * 0.7)) > 0.01 or int(ev.get("data", {}).get("focus", 0)) != 70:
		return "mend through a staff should drain 21 rest and say so (rest %.2f, %s)" % [float(pc.needs.rest), ev]
	return _problems(w)


## Imbuing: a blank becomes the spell's staff, the grade kept, the ledger exact; it drains the
## spell's own needs at twice a cast; refused for a spell unknown, too little to give, in a fight.
func imbuing_drains_the_matching_need() -> String:
	var w := _world(6)
	var pc := w.pc_entity()
	_strip(w, pc)
	_magic(w, pc, ["firebolt", "mend"])
	_give(w, pc, ["staff"], 1)
	_full(pc)
	var why := Commands.apply(w, defs, {"type": "imbue", "item": "staff", "spell": "frost_shard"})
	if why == "":
		return "imbued for a spell not known"
	var price := float(Casting.imbue_costs(defs, "firebolt")[0].drain)   # (0.68: twice a cast, from the data: 30 at 15 a bolt; it was 50)
	var short := Magic.deadly_floor(defs.get_def("needs", "warmth")) + price - 5.0
	pc.needs["warmth"] = short
	why = Commands.apply(w, defs, {"type": "imbue", "item": "staff", "spell": "firebolt"})
	if why == "":
		return "imbued with too little warmth to give (%.0f, the price %.0f)" % [short, price]
	print("  at %.0f warmth: \"%s\"" % [short, why])
	_full(pc)
	why = Commands.apply(w, defs, {"type": "imbue", "item": "staff", "spell": "firebolt"})
	if why != "":
		return why
	if Inventory.count(pc.inventory, "staff") != 0 or Inventory.count_grade(pc.inventory, "staff_firebolt", 1) != 1:
		return "the good staff should now be a good firebolt staff: %s" % [pc.inventory]
	if absf(float(pc.needs.warmth) - (100.0 - price)) > 0.01:
		return "imbuing for firebolt should drain %.0f warmth (%.1f left)" % [price, float(pc.needs.warmth)]
	_full(pc)
	why = Commands.apply(w, defs, {"type": "imbue", "item": "staff_firebolt", "spell": "mend"})
	if why != "" or Inventory.count(pc.inventory, "staff_mend") != 1 or absf(float(pc.needs.rest) - 40.0) > 0.01:
		return "imbued again for mend: 60 rest (%s, rest %.1f)" % [why, float(pc.needs.rest)]
	print("  a good staff imbued for firebolt (warmth 100 -> %.0f), then for mend (rest 100 -> 40)" % (100.0 - price))
	return _problems(w)


## Each cast through one may crack it: the staff about 3 in 100, the idol 4, a fine staff half
## the staff's; broken, it leaves the ledger.
func it_breaks_and_leaves_the_ledger() -> String:
	var w := _world(8)
	var pc := w.pc_entity()
	_strip(w, pc)
	_magic(w, pc, ["mend"])
	for row in [["staff_mend", 0, 0.03], ["idol_mend", 0, 0.04], ["staff_mend", 2, 0.015]]:
		var casts := 0
		var broke := 0
		while casts < 3000:
			if Inventory.count(pc.inventory, String(row[0])) == 0:
				_give(w, pc, [row[0]], int(row[1]))
			pc.needs["rest"] = 100.0
			pc.needs["warmth"] = 100.0
			var before := Inventory.count(pc.inventory, String(row[0]))
			Magic.pay(w, defs, pc, "mend", pc.id)
			casts += 1
			if Inventory.count(pc.inventory, String(row[0])) < before:
				broke += 1
		var rate := float(broke) / casts
		print("  %s grade %d: %d broke in %d casts (%.3f; data %.3f)" % [row[0], row[1], broke, casts, rate, row[2]])
		if absf(rate - float(row[2])) > 0.012:
			return "%s grade %d broke %.3f a cast, want about %.3f" % [row[0], row[1], rate, row[2]]
		_strip(w, pc)
	var broke_ev := w.events.filter(func(ev): return String(ev.kind) == "focus_broke")
	if broke_ev.is_empty():
		return "no focus_broke events"
	return _problems(w)


## The lore is read from writing by someone who knows magic; without it the craft isn't offered;
## nobody teaches it.
func only_writing_teaches_it() -> String:
	var w := _world(9)
	var pc := w.pc_entity()
	_strip(w, pc)
	_give(w, pc, ["staff_writing", "poles", "poles", "hide", "iron"])
	pc.skills["crafting"] = 12.0
	pc.skills.erase("magic")
	var why := Commands.apply(w, defs, {"type": "read", "item": "staff_writing"})
	if why == "" or Casting.knows(pc, "staffcraft"):
		return "read without magic"
	print("  without magic: \"%s\"" % why)
	if Work.check(w, defs, pc, "carve_staff").why == "":
		return "carve_staff offered without the lore"
	_magic(w, pc, ["firebolt"])
	why = Commands.apply(w, defs, {"type": "read", "item": "staff_writing"})
	if why != "" or not Casting.knows(pc, "staffcraft") or Inventory.count(pc.inventory, "staff_writing") != 0:
		return "read with magic: the lore, the writing used up (1.2) (%s)" % why
	var chk: Dictionary = Work.check(w, defs, pc, "carve_staff")
	if String(chk.why).contains("doesn't know"):
		return "the lore known, carve_staff still wants it: %s" % chk.why
	# Poison's asking is the poisoner's craft only: no request teaches a caster's lore.
	var Poison = load("res://sim/systems/poison.gd")
	if Poison.LORE != "poison":
		return "asking teaches only the poison"
	print("  read with magic: staffcraft known; carve_staff: %s" % ("ready" if chk.why == "" else chk.why))
	return _problems(w)


## Yara's way: Aggressive · Magic, firebolt, a longbow and an axe; with a firebolt staff the
## stance throws four bolts from full warmth instead of two, still one blow a strike and every
## bolt in a blow (0.56's guarantees), the staff in both hands and no shield.
func a_fight_through_a_staff() -> String:
	var Stance056 = load("res://tools/check_stance056.gd").new()
	Stance056.defs = defs
	var counts := {}
	for kit in [[], ["staff_firebolt"]]:
		var total := 0
		for p_seed in [6, 7, 8]:
			var s: Array = Stance056._arena(p_seed)
			var w: World = s[0]
			var at: Vector2i = s[1]
			var pc := w.pc_entity()
			Stance056._caster(w, pc, at)
			_give(w, pc, kit + ["shield"])
			pc.needs["warmth"] = 100.0
			var band: Array = Stance056._band(w, at, 4, 6)
			Combat.engage(w, defs, pc, band[0])
			for b in band:
				Combat.engage(w, defs, b, pc)
			if not kit.is_empty() and not Arms.shield_held(defs, pc, "magic").is_empty():
				return "Aggressive with a firebolt staff and a shield should hold the staff, not the shield"
			Stance056._fight(w, 30, [pc], false)
			var res: Dictionary = Stance056._audit(w.events, [], Stance056._strike(), Stance056._round_s(), Stance056._names(w))
			if res.why != "":
				return res.why
			var m: Dictionary = Stance056._methods(res, w.pc)
			total += int(m.get("magic", 0))
			var p := _problems(w)
			if p != "":
				return p
		counts[str(kit)] = total
		print("  %s: %d bolts over three fights from full warmth" % ["a firebolt staff" if not kit.is_empty() else "bare-handed", total])
	Stance056.free()
	if int(counts[str(["staff_firebolt"])]) < int(counts[str([])]) + 3:
		return "a staff should let the stance throw more bolts (%s)" % [counts]
	return ""


## Parity: a villager who knows magic reads a staff-maker's writing in the home store; a caster
## by Magic then wants a staff (made like any arms); given a blank, they imbue it for their bolt
## at the day's turn.
func villagers_imbue_and_make_them() -> String:
	var w := World.new()
	w.found(defs, 11, "2026-01-01T00:00:00Z", true)
	w.checks = true
	var v = null
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and o.id != w.pc and Places.home_id(w, o) != "" and Places.home_id(w, o) != Places.home_id(w, w.pc_entity()):
			v = o
			break
	if v == null:
		return "no villager"
	_magic(w, v, ["firebolt"])
	v.stance = {"intent": "aggressive", "method": "magic"}
	v.skills["crafting"] = 12.0
	_full(v)
	var store = Places.store(w, defs, v, Places.home_area(w, v))
	if store == null:
		return "no home store for %s" % v.name
	for it in ["staff_writing", "poles", "poles", "hide", "iron"]:
		Inventory.add(store.storage, it, 1)
		w.ledger_change(it, 1)
	Casting.day(w, defs)
	if not Casting.knows(v, "staffcraft"):
		return "%s should read the writing in the home store" % v.name
	var want: Dictionary = Arms.want(defs, v, store.storage)
	print("  %s read the staff-maker's writing; wants %s" % [v.name, want])
	if String(want.get("item", "")) != "staff" or String(want.get("pid", "")) != "carve_staff":
		return "%s (Aggressive · Magic, the lore, the inputs at home) should want to make a staff: %s" % [v.name, want]
	_give(w, v, ["staff"])
	_full(v)
	Casting.day(w, defs)
	var price := float(Casting.imbue_costs(defs, "firebolt")[0].drain)   # (0.68: from the data: 30 at 15 a bolt; it was 50)
	if Inventory.count(v.inventory, "staff_firebolt") != 1 or float(v.needs.warmth) > 100.0 - price + 0.01:
		return "%s should imbue the staff for firebolt at the day's turn (%s, warmth %.1f)" % [v.name, v.inventory.map(func(s): return s.item), float(v.needs.warmth)]
	if not Arms.want(defs, v, store.storage).get("item", "") in ["", "shield", "iron_cap", "knife"] and String(Arms.want(defs, v, store.storage).get("item", "")).begins_with("staff"):
		return "a second staff wanted"
	# Too cold to pay above the weak stage: not today.
	_strip(w, v)
	_give(w, v, ["idol"])
	_full(v)
	var cold := Magic.weak_floor(defs.get_def("needs", "warmth")) + price - 5.0   # (it was 55 at 50)
	v.needs["warmth"] = cold
	Casting.day(w, defs)
	if Inventory.count(v.inventory, "idol") != 1:
		return "imbued below the weak stage"
	print("  given a staff: imbued for firebolt (warmth 100 -> %.0f); an idol at %.0f warmth: left till they can pay" % [100.0 - price, cold])
	return _problems(w)


## Villagers' wants follow the stance: a Defensive archer with a longbow wants a sling and a
## shield; an Aggressive one doesn't; a Defensive spearman wants a shield; an Aggressive one with
## a greatsword in the store takes it.
func villagers_lean_by_their_stance() -> String:
	var w := _world(12)
	var at := Duel.wild_tile(w, w.pc_entity().pos, 10, 4)
	var archer = Duel.person(w, defs, "Archer", at, ["longbow"], "defensive", "ranged", {"dexterity": 15, "strength": 8}, 3.0)
	archer.skills["crafting"] = 4.0
	archer.ai["recipes"] = ["make_shield"]   # 0.68: they know how (systems/knowledge.gd)
	var got: Dictionary = Arms.want(defs, archer, [])
	print("  Defensive archer with a longbow wants %s" % [got])
	if String(got.get("item", "")) != "sling":
		return "a Defensive archer with a longbow should want a sling (for a shield): %s" % [got]
	_give(w, archer, ["sling"])
	got = Arms.want(defs, archer, [])
	if String(got.get("item", "")) != "shield":
		return "then a shield: %s" % [got]
	archer.stance = {"intent": "aggressive", "method": "ranged"}
	_strip(w, archer)
	_give(w, archer, ["longbow"])
	got = Arms.want(defs, archer, [])
	if String(got.get("item", "")) in ["sling", "shield"]:
		return "an Aggressive archer should keep to the bow: %s" % [got]
	var spear = Duel.person(w, defs, "Spear", at + Vector2i(1, 0), ["spear"], "defensive", "melee", {"strength": 13})
	spear.ai["recipes"] = ["make_shield"]   # 0.68
	got = Arms.want(defs, spear, [])
	if String(got.get("item", "")) != "shield":
		return "a Defensive spearman should want a shield: %s" % [got]
	var bold = Duel.person(w, defs, "Bold", at + Vector2i(2, 0), ["spear", "shield"], "aggressive", "melee", {"strength": 13})
	got = Arms.want(defs, bold, [{"item": "greatsword", "qty": 1, "spoil": 0.0}, {"item": "iron_spear", "qty": 1, "spoil": 0.0}])
	if String(got.get("item", "")) != "greatsword":
		return "an Aggressive fighter should take the greatsword from the store: %s" % [got]
	print("  then a shield; Aggressive keeps the bow; Defensive spear wants a shield; Aggressive takes the greatsword")
	return ""


## The smith forges by the grip: a greatsword for the Aggressive (two iron and a hide, smithing
## 5), a pike by way of a haft made by hand when there's one iron, an iron spear for the Defensive.
func the_smith_forges_two_handers() -> String:
	var w := World.new()
	w.found(defs, 13, "2026-01-01T00:00:00Z", true)
	w.checks = true
	var smith = null
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and o.id != w.pc and Work.knows_skill(defs, o, "smithing") and Smithing.forge_at(w, defs, Places.home_area(w, o)) != null:
			smith = o
			break
	if smith == null:
		return "no smith with a forge"
	var home := Places.home_area(w, smith)
	var store = Places.store(w, defs, smith, home)
	var others: Array = Places.members(w, Places.home_id(w, smith)).filter(func(o): return o != smith and o.id != w.pc)
	for o in [smith] + others:
		_strip(w, o)
		o.stance = {"intent": "aggressive", "method": "melee"}
		o.attributes["strength"] = 14
		o.attributes["dexterity"] = 8
		o.skills["ranged"] = 0.0
		o.skills["hunting"] = 0.0
		o.skills["melee"] = 3.0
	for s in store.storage:
		w.ledger_change(s.item, -int(s.qty))
	store.storage.clear()
	for it in ["iron", "iron", "hide", "poles"]:
		Inventory.add(store.storage, it, 1)
		w.ledger_change(it, 1)
	smith.skills["smithing"] = 6.0
	smith.skills["crafting"] = 4.0
	for k in ["process:make_pike_haft", "process:forge_greatsword", "process:forge_pike", "process:forge_spear", "process:forge_maul"]:
		load("res://sim/systems/knowledge.gd")._add(smith, k)   # 0.68: a smith who knows the great arms (systems/knowledge.gd)
	var job := Smithing.arms_job(w, defs, smith, home, store)
	print("  two iron and a hide, Aggressive household: %s" % job)
	if job != "forge_greatsword":
		return "should forge a greatsword (%s)" % job
	smith.skills["smithing"] = 3.0
	job = Smithing.arms_job(w, defs, smith, home, store)
	print("  at smithing 3: %s" % job)
	# 0.97 (the designer: blunt weapons crush): the maul ignores armour, so a strong, aggressive
	# household is better served by it than by a pike; a smith who doesn't know it makes the pike
	if job != "forge_maul":
		return "below smithing 5, for a strong aggressive household, the crushing maul (%s)" % job
	var Knowledge = load("res://sim/systems/knowledge.gd")
	smith.ai[Knowledge.RECIPES] = (smith.ai.get(Knowledge.RECIPES, []) as Array).filter(func(r): return String(r) != "forge_maul")
	job = Smithing.arms_job(w, defs, smith, home, store)
	print("  at smithing 3, not knowing the maul: %s" % job)
	if job != "make_pike_haft":
		return "below smithing 5 a pike, by way of a haft made by hand (%s)" % job
	Inventory.add(store.storage, "pike_haft", 1)
	w.ledger_change("pike_haft", 1)
	job = Smithing.arms_job(w, defs, smith, home, store)
	if job != "forge_pike":
		return "with the haft at home, forge the pike (%s)" % job
	for o in [smith] + others:
		o.stance = {"intent": "defensive", "method": "melee"}
	job = Smithing.arms_job(w, defs, smith, home, store)
	print("  then forge_pike; a Defensive household: %s" % job)
	if job != "forge_spear":
		return "a Defensive household gets an iron spear (%s)" % job
	return ""


## A staff, an idol, a pike and the lores survive a save and load unchanged.
func a_world_with_casters_survives_a_save() -> String:
	var w := _world(14)
	var pc := w.pc_entity()
	_magic(w, pc, ["firebolt"])
	_give(w, pc, ["staff_firebolt", "idol", "pike", "greatsword"], 1)
	Poison_learn(w, pc, "idolcraft")
	var d := Codec.to_dict(w, defs, "0.58-check")
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs)
	if r.get("world") == null:
		return "didn't load: %s" % r.get("error", "")
	var w2: World = r.world
	var p2 = w2.pc_entity()
	for it in ["staff_firebolt", "idol", "pike", "greatsword"]:
		if Inventory.count_grade(p2.inventory, it, 1) != 1:
			return "%s lost in the save" % it
	if not Casting.knows(p2, "idolcraft"):
		return "the lore lost in the save"
	if absf(float(Magic.costs(defs, "firebolt", p2)[0].drain) - 15.0 * 0.65) > 1e-6:
		return "the good staff's cut lost in the save"
	return _problems(w2)


func Poison_learn(w: World, e, lore: String) -> void:
	load("res://sim/systems/poison.gd").learn(w, e, lore, "read")


## The player's world (day 158): Yara's longbow, axe and spells work as before; her stance's fallback
## from a spent firebolt is the longbow then the axe; nobody's gear goes missing; a day runs.
func playtest_world_loads() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (the player's world isn't on this machine: skipped)")
		return ""
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	var y = w.pc_entity()
	var ranged := _held_item(y, "ranged")
	var melee := _held_item(y, "melee")
	var bolt := Magic.bolt_weapon(defs, y)
	print("  %s (%s · %s): ranged %s, melee %s, bolt %s at %.0f warmth, armour %d" % [y.name, y.stance.intent, y.stance.method, ranged, melee, bolt.get("spell", ""), float(Magic.costs(defs, "firebolt", y)[0].drain), Arms.armour(defs, y, "magic")])
	if ranged != "longbow" or melee != "axe" or String(bolt.get("spell", "")) != "firebolt":
		return "Yara should fight with firebolt, the longbow, then the axe"
	if absf(float(Magic.costs(defs, "firebolt", y)[0].drain) - 15.0) > 1e-6:
		return "with no staff, firebolt costs what it did"
	# Everyone's gear: what each would fight with now, against what the 0.57 rules would say
	# (only the grip's two_hands is new): count anyone who'd now be bare-handed with a weapon carried.
	var bare := 0
	var changed := []
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind != "person" or not o.alive:
			continue
		var has_weapon: bool = o.inventory.any(func(s): return defs.get_def("items", s.item).has("weapon") and String(defs.get_def("items", s.item).weapon.kind) == "melee" \
				and Arms.avg(String(defs.get_def("items", s.item).weapon.damage)) > Arms.avg("d4"))   # (a torch is no better than fists: as before)
		if has_weapon and _held_item(o, "melee") == "":
			bare += 1
			changed.append("%s %s" % [o.name, o.inventory.map(func(s): return s.item)])
	if bare > 0:
		return "%d people bare-handed with a weapon carried: %s" % [bare, changed]
	var p := _problems(w)
	if p != "":
		return p
	var end: int = w.time + 86400
	while w.time < end:
		Sim.step(w, defs)
	p = _problems(w)
	if p != "":
		return "after a day: " + p
	print("  a day on: %s still has %s; invariants hold" % [y.name, ", ".join(["longbow", "axe"].filter(func(it): return Inventory.count(y.inventory, it) > 0))])
	return ""


## The lead's 0.58 note (the player's raid, world6): a magic-stance fighter with a ranged weapon
## shoots while the foe is past the bolt's reach and within the weapon's, keeps closing as they
## shoot, and casts once within the bolt's reach; one blow a strike, one method a round (0.56).
## The player and a villager; a foe holding its ground 7 tiles off.
func a_bolt_out_of_reach_shoots_the_bow() -> String:
	var Stance056 = load("res://tools/check_stance056.gd").new()
	Stance056.defs = defs
	for who in ["player", "villager"]:
		for p_seed in [3, 4]:
			var s: Array = Stance056._arena(p_seed)
			var w: World = s[0]
			var at: Vector2i = s[1]
			var f = w.pc_entity()
			if who == "villager":
				f = Duel.person(w, defs, "Caster", at, [], "aggressive", "magic")
			Stance056._caster(w, f, at)
			var foe = Duel.person(w, defs, "Holder", at + Vector2i(7, 0), ["spear"], "defensive", "melee")
			foe.hostile = true
			foe.hp_max = 60
			foe.hp = 60
			foe.attributes["willpower"] = 30
			Combat.engage(w, defs, f, foe)
			Combat.engage(w, defs, foe, f)
			Stance056._fight(w, 20, [f], true)
			var res: Dictionary = Stance056._audit(w.events, [f.id], Stance056._strike(), Stance056._round_s(), Stance056._names(w))
			if res.why != "":
				return res.why
			var mine: Array = res.blows.get(f.id, [])
			if mine.is_empty():
				return "%s (seed %d) never struck a foe 7 tiles off" % [who, p_seed]
			var first: Array = mine[0]
			var engaged_at := -1
			for ev in w.events:
				if String(ev.kind) == "engaged" and int(ev.who[0]) == f.id:
					engaged_at = int(ev.t)
					break
			var order := PackedStringArray()
			for b in mine:
				if order.is_empty() or order[-1] != String(b[1]):
					order.append(String(b[1]))
			print("  %s seed %d: first blow %s %d s after engaging; %s" % [who, p_seed, first[1], int(first[0]) - engaged_at, " -> ".join(order)])
			if String(first[1]) != "ranged" or int(first[0]) - engaged_at > 3 * Stance056._round_s():
				return "%s should shoot within three rounds while the foe is past firebolt's reach (%s)" % [who, first]
			if not mine.any(func(b): return String(b[1]) == "magic"):
				return "%s should close as they shoot and cast once within reach: %s" % [who, order]
			var said := w.events.filter(func(ev): return String(ev.kind) == "took_up" and int(ev.who[0]) == f.id and String(ev.data.get("why", "")) == "beyond")
			if said.is_empty():
				return "the switch to the bow should be said as out of a bolt's reach"
			var p := _problems(w)
			if p != "":
				return p
	Stance056.free()
	return ""


## The player's raid rebuilt from world6: the six raiders back on their feet where they fell, hostile,
## on their raid ("going"), HP full, at 02:00; Yara at (47,125), Aggressive · Magic with her
## longbow. She shoots within the first few rounds (in 0.57 she walked and never struck).
func playtest_raiders_are_shot() -> String:
	if playtest6 == "" or not FileAccess.file_exists(playtest6):
		print("  (the player's world6 isn't on this machine: skipped)")
		return ""
	var r := Store.read_world_file(playtest6, defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	var y = w.pc_entity()
	var day_start: int = (w.time / 86400) * 86400
	if w.time > day_start + 2 * 3600:
		pass   # (saved at 02:00:45 of day 159: as near 02:00 as the world can be set without running it back)
	y.pos = Vector2i(47, 125)
	y.action = null
	y.combat = {}
	y.stance = {"intent": "aggressive", "method": "magic"}
	_full(y)
	var raiders := []
	for id in RAIDERS6:
		var x = w.entities.get(id)
		if x == null:
			return "raider %d isn't in the world" % id
		x.alive = true
		x.died = 0
		x.cause = ""
		x.hostile = true
		x.hp = int(x.hp_max)
		x.attributes["strength"] = maxi(8, int(x.attributes.get("strength", 10)))
		x.wounds = 0
		x.injuries = []
		x.combat = {}
		x.action = null
		x.tier = 1
		var raid: Dictionary = x.ai.get("raid", {})
		raid["stage"] = "going"
		raid.erase("clash")
		x.ai["raid"] = raid
		_full(x)
		raiders.append(x)
	w.index_structures(defs)
	var near = raiders[0]
	for x in raiders:
		if Combat.dist(x.pos, y.pos) < Combat.dist(near.pos, y.pos):
			near = x
	print("  raiders %s tiles off; Yara at (47,125) with %s" % [raiders.map(func(x): return Combat.dist(x.pos, y.pos)), _held_item(y, "ranged")])
	if RAIDERS6.any(func(i): return i < y.id):
		return "the shot's reach is read with Yara's turn first in a step (ids): a raider's id is below hers"
	var t0: int = w.time
	Combat.engage(w, defs, y, near)   # Fight pressed
	var shot := -1
	while w.time < t0 + 24 * Stance056_round():
		# 0.70: where the raiders stood before the step: one may close a tile in the same step,
		# after her shot (the 0.70 world: shot at 6, read after the step as 5). The step goes by id
		# and hers (36) is below theirs, so her turn (a step closer, then the blow) comes first.
		var before := {}
		for id in w.entity_ids():
			var o = w.entities[id]
			if o.alive and o.pos != null:
				before[id] = o.pos
		var cooling_before: bool = Magic.bolts_cooling(defs, y, false)   # 0.82: a bolt just cast cools for some rounds (Combat.blow_method's "cooling")
		Sim.step(w, defs)
		if OS.get_environment("ARMS058_DEBUG") != "" and w.time % 10 == 0:
			var tt = w.entities.get(int(y.combat.get("target", -1)))
			print("    t+%d yara %s combat %s target %s at %s; bm %s" % [w.time - t0, y.pos, y.combat.keys(), tt.name if tt != null else "-", tt.pos if tt != null else "-", Combat.blow_method(w, defs, y)])
		for i in range(w.events.size() - 1, -1, -1):
			var ev = w.events[i]
			if int(ev.t) < t0:
				break
			if String(ev.kind) == "attacked" and int(ev.who[0]) == y.id and int(ev.t) == w.time and not ev.data.has("at"):
				var tgt = w.entities[int(ev.data.target)]
				ev.data["cooling"] = cooling_before
				ev.data["at"] = Combat.dist(before.get(tgt.id, tgt.pos), before.get(y.id, y.pos))   # (the check's own note: how far the shot was, from where both stood when she chose it: 0.72, slower blows past old age moved her shot to the round she also steps in)
				shot = int(ev.t)
		if y.combat.is_empty() and shot < 0 and w.time > t0 + 60:
			break
	var mine := w.events.filter(func(ev): return int(ev.t) >= t0 and String(ev.kind) == "attacked" and int(ev.who[0]) == y.id and not bool(ev.data.get("cleave", false)))
	if mine.is_empty():
		return "Yara never struck in %d s (as in 0.57)" % (w.time - t0)
	var f0: Dictionary = mine[0]
	print("  Yara's first blow %d s after Fight (%s, %s at %s)" % [int(f0.t) - t0, f0.data.get("method", ""), f0.data.get("item", f0.data.get("spell", "")), Combat.dist(w.entities[int(f0.data.target)].pos, y.pos)])
	# The nearest raider starts 9 tiles off, the longbow reaches 8: one tile closed at her own pace
	# (unchanged: faster charges are the Arena release's) and she shoots.
	if int(f0.t) - t0 > 8 * Stance056_round() or String(f0.data.get("method", "")) != "ranged":
		return "Yara should shoot within the first few rounds (first blow at +%d s, %s)" % [int(f0.t) - t0, f0.data.get("method", "")]
	print("  %d blows in %d s: %s" % [mine.size(), w.time - t0, ", ".join(mine.map(func(ev): return "%s@+%d (%s tiles)" % [ev.data.get("method", ""), int(ev.t) - t0, ev.data.get("at", "?")]))])
	# Within the bolt's reach she casts; the bow only while the bolt cools (0.82: firebolt's
	# cooldown, after which the world6 raid shows her shooting at 4 tiles the round after a cast).
	var reach := int(Magic.bolt_weapon(defs, y).get("range", 5))
	for ev in mine:
		if String(ev.data.get("method", "")) == "ranged" and int(ev.data.get("at", 99)) <= reach and not bool(ev.data.get("cooling", false)):
			return "warm enough for firebolt, Yara shot the longbow at %s tiles: within the bolt's reach she casts" % ev.data.at
	if mine.any(func(ev): return int(ev.data.get("at", 99)) <= reach) and not mine.any(func(ev): return String(ev.data.get("method", "")) == "magic"):
		return "within the bolt's reach Yara never cast"
	var times := mine.map(func(ev): return int(ev.t))
	for i in range(1, times.size()):
		if times[i] - times[i - 1] < Combat.strike_seconds(defs):
			return "two blows %d s apart" % (times[i] - times[i - 1])
	return ""


func Stance056_round() -> int:
	return int(defs.config.combat.round_seconds)
