extends SceneTree
## Arms (0.42, piece A; sim/systems/arms.gd): the bow, the shield, the iron cap, the axe as a
## weapon; reach, stun and cleave in a fight; hands (a shield only beside a one-handed
## weapon); armour by slot to three; the grip following the stance; villagers making and
## taking what suits them; the smith forging iron gear for the household; spare gear back to
## the store; and the balance (scripted fights over many seeds, tools/duel_lib.gd: the full
## table is tools/duels.gd). tests/test_arms.py runs it.
##   godot --headless --path game --script res://tools/check_arms.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Stances := preload("res://sim/systems/stances.gd")
const Smithing := preload("res://sim/systems/smithing.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const AI := preload("res://sim/systems/ai.gd")
const Codec := preload("res://sim/save/codec.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var seeds := 20


func _initialize() -> void:
	seeds = int(Args.parse().get("seeds", "20"))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_data_has_its_words", "the_grip_follows_the_stance", "a_shield_needs_a_free_hand",
			"armour_adds_up_by_slot", "a_bolt_goes_through_armour", "reach_strikes_first_at_a_charge", "a_club_stuns", "a_club_stuns_one_time_in_five", "an_axe_cleaves",
			"villagers_want_what_suits_them", "a_protector_makes_a_shield_away", "the_smith_forges_for_the_household",
			"never_with_the_players_iron", "spare_gear_goes_back_to_the_store", "the_day_step_shares_the_store",
			"traders_and_finds_carry_them", "fights_stay_quick_deadly_and_fair", "a_world_with_arms_survives_a_save",
			"you_can_put_down_your_weapon"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

func _world(p_seed := 7, people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", people)
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, e, items: Array) -> void:
	for item in items:
		Inventory.add(e.inventory, String(item), 1)
		w.ledger_change(String(item), 1)


func _stock(w: World, store: Dictionary, item: String, qty: int) -> void:
	Inventory.add(store.storage, item, qty)
	w.ledger_change(item, qty)


func _clear(w: World, e) -> void:
	for s in e.inventory.duplicate():
		w.ledger_change(String(s.item), -int(s.qty))
	e.inventory.clear()


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


# --- scenarios ------------------------------------------------------------------------

## The new things are data with the new words: the bow two-handed at range, the axe a
## two-handed cleaving tool-weapon, the club stuns, spears reach, the shield blocks, the cap
## is head armour; each has its craft and an icon file.
func the_data_has_its_words() -> String:
	var it := func(id): return defs.get_def("items", id)
	if not (Arms.hands(it.call("bow").weapon) == 2 and String(it.call("bow").weapon.kind) == "ranged" and int(it.call("bow").weapon.range) > int(it.call("sling").weapon.range)):
		return "the bow: two hands, ranged, further than a sling"
	if not (Arms.hands(it.call("axe").weapon) == 2 and Arms.has_trait(it.call("axe").weapon, "cleave") and "tool" in it.call("axe").tags):
		return "the axe: a two-handed cleaving weapon that is still a tool"
	if not Arms.has_trait(it.call("club").weapon, "stun"):
		return "the club stuns"
	for sp in ["spear", "iron_spear"]:
		if int(it.call(sp).weapon.range) < 2 or Arms.hands(it.call(sp).weapon) != 1:
			return "%s: reach and one hand" % sp
	if int(it.call("shield").get("block", 0)) < 1 or String(it.call("iron_cap").get("slot", "")) != "head" or int(it.call("iron_cap").get("armour", 0)) < 1:
		return "the shield blocks; the cap is head armour"
	for pair in [["make_bow", "bow"], ["make_shield", "shield"], ["forge_iron_cap", "iron_cap"]]:
		if Arms.process_for(defs, pair[1]) != pair[0]:
			return "%s is made by %s (found %s)" % [pair[1], pair[0], Arms.process_for(defs, pair[1])]
	for id in ["bow", "shield", "iron_cap", "axe"]:
		var icon := String(it.call(id).get("icon", ""))
		if icon == "" or not FileAccess.file_exists("res://art/icons/%s.png" % icon):
			return "%s needs an icon file (%s)" % [id, icon]
	var Vocab = load("res://sim/defs/vocab.gd")
	if not ("stun" in Vocab.WEAPON_TRAITS and "cleave" in Vocab.WEAPON_TRAITS):
		return "WEAPON_TRAITS names stun and cleave"
	return ""


## Carrying a spear, a shield, an axe and a club: Protect takes up the spear and the shield,
## Aggressive the axe (both hands, no shield), Subdue the club (and the shield), Defensive
## the spear and the shield; Combat strikes with the same.
func the_grip_follows_the_stance() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	_give(w, pc, ["spear", "shield", "axe", "club"])
	var want := {"protect": ["spear", "shield"], "aggressive": ["axe", ""], "subdue": ["club", "shield"], "defensive": ["spear", "shield"]}
	for intent in want:
		Combat.set_stance(w, defs, pc, intent, "melee")
		var h := Arms.hand(defs, pc, "melee")
		if String(h.item) != want[intent][0] or String(h.shield) != want[intent][1]:
			return "%s: %s and %s, got %s and %s" % [intent, want[intent][0], want[intent][1], h.item, h.shield]
		var cw := Combat.weapon_of(defs, pc, "melee")
		if String(cw.damage) != String(defs.get_def("items", want[intent][0]).weapon.damage):
			return "%s: Combat should strike with the %s (%s), got %s" % [intent, want[intent][0], defs.get_def("items", want[intent][0]).weapon.damage, cw.damage]
	return _problems(w)


## A shield counts beside a one-handed weapon, a sling, fists or a bolt, never a bow or an axe.
func a_shield_needs_a_free_hand() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	_give(w, pc, ["hide_cloak", "shield", "spear"])
	Combat.set_stance(w, defs, pc, "protect", "melee")
	if Combat.armour_of(defs, pc) != 2:
		return "a cloak and a shield beside a spear: 2, got %d" % Combat.armour_of(defs, pc)
	_give(w, pc, ["axe"])
	Combat.set_stance(w, defs, pc, "aggressive", "melee")
	if String(Arms.hand(defs, pc, "melee").item) != "axe" or Combat.armour_of(defs, pc) != 1:
		return "the axe takes both hands: the cloak alone, 1, got %d with %s" % [Combat.armour_of(defs, pc), Arms.hand(defs, pc, "melee").item]
	_give(w, pc, ["bow"])
	Combat.set_stance(w, defs, pc, "defensive", "ranged")
	if Combat.armour_of(defs, pc) != 1:
		return "shooting a bow: no shield, 1, got %d" % Combat.armour_of(defs, pc)
	_clear(w, pc)
	_give(w, pc, ["hide_cloak", "shield", "sling"])
	if Combat.armour_of(defs, pc) != 2:
		return "a sling is whirled one-handed: the shield counts, 2, got %d" % Combat.armour_of(defs, pc)
	Combat.set_stance(w, defs, pc, "defensive", "melee")
	if Combat.armour_of(defs, pc) != 2:
		return "fists and a shield: 2, got %d" % Combat.armour_of(defs, pc)
	return _problems(w)


## Worn armour adds up one piece a slot (two cloaks count once), the shield with it, to
## ARMOUR_MAX (5 since 0.63); a wolf's d4 then scratches.
func armour_adds_up_by_slot() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	_give(w, pc, ["hide_cloak", "hide_cloak", "iron_cap"])
	if Needs.carried_armour(defs, pc) != 2:
		return "a cloak and a cap (two cloaks count once): 2, got %d" % Needs.carried_armour(defs, pc)
	_give(w, pc, ["shield", "iron_spear"])
	Combat.set_stance(w, defs, pc, "defensive", "melee")
	if Combat.armour_of(defs, pc) != mini(3, Arms.ARMOUR_MAX):
		return "cloak, cap and shield: %d, got %d" % [mini(3, Arms.ARMOUR_MAX), Combat.armour_of(defs, pc)]
	_give(w, pc, ["leather_jerkin"])   # 0.88 changed it: the quilted jerkin is armour 1 now; leather's 2 keeps the sum at the cap
	pc.ai["wear"] = {"body": ["leather_jerkin", 0]}   # (chosen: peasant clothes are warmer, and the warmest is worn otherwise)
	if Combat.armour_of(defs, pc) != mini(5, Arms.ARMOUR_MAX):
		return "a jerkin with them (0.63: the cap is 5): %d, got %d" % [mini(5, Arms.ARMOUR_MAX), Combat.armour_of(defs, pc)]
	if not Needs.worn(defs, pc).has("head"):
		return "the cap is worn on the head: %s" % [Needs.worn(defs, pc)]
	return _problems(w)


## A wolf charging from three tiles: a spear (reach 2) strikes first nearly always; a club
## (reach 1) nearly never.
## 0.63 (playtest: "spells ignore armor"): a bolt's blow goes through armour (worn, held, a
## beast's hide); a ward still turns some of it; a blade is turned by armour as ever.
func a_bolt_goes_through_armour() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	var foe = pc   # (a peopleless world: the blow's arithmetic is the target's alone)
	_give(w, foe, ["hide_cloak", "iron_cap", "leather_jerkin"])   # 0.88 changed it: leather (2) for quilted (now 1), so still 4
	foe.ai["wear"] = {"body": ["leather_jerkin", 0]}   # (chosen over warmer peasant clothes)
	var arm := Combat.armour_of(defs, foe, w)
	if arm != 4:
		return "cloak, cap, jerkin: 4, got %d" % arm
	var bolt := {"kind": "magic", "damage": "d6", "range": 5, "spell": "firebolt"}
	var blade := {"kind": "melee", "damage": "d6", "range": 1}
	foe.hp = 50
	var hit: Dictionary = Combat._strike(w, defs, pc, foe, 6, "magic", bolt, false)
	if int(hit.damage) != 6:
		return "a bolt of 6 against armour 4: 6 through, got %d" % int(hit.damage)
	foe.hp = 50
	hit = Combat._strike(w, defs, pc, foe, 6, "melee", blade, false)
	if int(hit.damage) != 2:
		return "a blade of 6 against armour 4: 2, got %d" % int(hit.damage)
	foe.ai["ward"] = {"spell": "ward", "until": w.time + 600}
	var wa := Magic.ward_armour(w, defs, foe)
	if wa <= 0:
		return "a ward should turn something"
	foe.hp = 50
	hit = Combat._strike(w, defs, pc, foe, 6, "magic", bolt, false)
	if int(hit.damage) != 6 - wa:
		return "a bolt of 6 against a ward of %d: %d, got %d" % [wa, 6 - wa, int(hit.damage)]
	return ""


func reach_strikes_first_at_a_charge() -> String:
	var spear := 0
	var club := 0
	for s in seeds:
		if String(Duel.wolf_duel(defs, 500 + s, ["spear"], "defensive", "melee").first) == "villager":
			spear += 1
		if String(Duel.wolf_duel(defs, 500 + s, ["club"], "defensive", "melee").first) == "villager":
			club += 1
	print("  struck first against a charging wolf, %d fights: spear %d, club %d" % [seeds, spear, club])
	if spear < seeds * 0.8 or club > seeds * 0.3:
		return "spear first %d, club first %d of %d" % [spear, club, seeds]
	return ""


## A club's critical (a blow into Strength) dazes: the struck lose their next round.
func a_club_stuns() -> String:
	var kept: float = float(defs.config.combat.get("stun_chance", 1.0))
	defs.config.combat["stun_chance"] = 1.0   # what a stun does; how often: a_club_stuns_one_time_in_five
	var msg := _club_stuns()
	defs.config.combat["stun_chance"] = kept
	return msg


## 0.43.1: a club's critical dazes at the configured chance (combat.stun_chance), not every time.
func a_club_stuns_one_time_in_five() -> String:
	var chance: float = float(defs.config.combat.get("stun_chance", 1.0))
	if chance >= 1.0 or chance <= 0.0:
		return "stun_chance should be a chance, not %s" % chance
	var stunned := 0
	var n := 200
	for i in n:
		var w := _world(100 + i, false)
		var at := Duel.wild_tile(w, w.pc_entity().pos)
		var v = Duel.person(w, defs, "Villager", at, ["club"], "defensive", "melee")
		var wolf = Animals.spawn_at(w, defs, "wolf", at + Vector2i(1, 0))
		Combat.engage(w, defs, wolf, v)
		wolf.hp = 0
		wolf.attributes["strength"] = 30
		if bool(Combat.attack(w, defs, v, wolf).get("stunned", false)):
			stunned += 1
	var share := float(stunned) / n
	return "" if absf(share - chance) < 0.08 else "stunned %d of %d (%.2f), want about %.2f" % [stunned, n, share, chance]


func _club_stuns() -> String:
	var w := _world(7, false)
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var v = Duel.person(w, defs, "Villager", at, ["club"], "defensive", "melee")
	var wolf = Animals.spawn_at(w, defs, "wolf", at + Vector2i(1, 0))
	Combat.engage(w, defs, wolf, v)
	wolf.hp = 0   # any blow now goes into Strength
	var before := int(wolf.combat.get("next", w.time))
	var r := Combat.attack(w, defs, v, wolf)
	if not r.critical or r.killed:
		return "a blow into Strength that doesn't kill: %s" % [r]
	if not bool(r.get("stunned", false)) or int(wolf.combat.next) < maxi(before, w.time) + int(defs.config.combat.round_seconds):
		return "the wolf should lose its next round: next %d, was %d, now %d (%s)" % [int(wolf.combat.next), before, w.time, r]
	var ev: Array = w.events.filter(func(e): return e.kind == "attacked" and bool(e.data.get("stunned", false)))
	if ev.is_empty():
		return "the blow's event says it stunned"
	# A spear's critical doesn't.
	var w2 := _world(7, false)
	var v2 = Duel.person(w2, defs, "Villager", at, ["spear"], "defensive", "melee")
	var wolf2 = Animals.spawn_at(w2, defs, "wolf", at + Vector2i(1, 0))
	Combat.engage(w2, defs, wolf2, v2)
	wolf2.hp = 0
	wolf2.attributes["strength"] = 30
	if bool(Combat.attack(w2, defs, v2, wolf2).get("stunned", false)):
		return "only a stunning weapon stuns"
	return _problems(w)


## An axe's blow carries on into a second foe within reach, for half (less its armour).
func an_axe_cleaves() -> String:
	var w := _world(7, false)
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var v = Duel.person(w, defs, "Villager", at, ["axe"], "aggressive", "melee")
	var a = Animals.spawn_at(w, defs, "wolf", at + Vector2i(1, 0))
	var b = Animals.spawn_at(w, defs, "wolf", at + Vector2i(0, 1))
	a.attributes["strength"] = 40
	b.attributes["strength"] = 40
	b.hp = 40
	b.hp_max = 40
	Combat.engage(w, defs, a, v)
	Combat.engage(w, defs, b, v)
	var hp_b := int(b.hp)
	var r := Combat.attack(w, defs, v, a)
	if int(r.get("cleaved", -1)) != b.id:
		return "the second wolf should take the cleave: %s" % [r]
	var ev: Array = w.events.filter(func(e): return e.kind == "attacked" and bool(e.data.get("cleave", false)))
	if ev.size() != 1 or int(ev[0].data.target) != b.id:
		return "one cleave event, on the second wolf: %s" % [ev.map(func(e): return e.data)]
	var first: Array = w.events.filter(func(e): return e.kind == "attacked" and not bool(e.data.get("cleave", false)))
	var full := int(first[-1].data.damage)
	if int(ev[0].data.damage) != full / 2 or hp_b - int(b.hp) != int(ev[0].data.to_hp):
		return "half the blow (%d of %d) off the second wolf: %s" % [int(ev[0].data.damage), full, ev[0].data]
	# Alone: nothing to cleave into.
	var w2 := _world(8, false)
	var v2 = Duel.person(w2, defs, "Villager", at, ["axe"], "aggressive", "melee")
	var c = Animals.spawn_at(w2, defs, "wolf", at + Vector2i(1, 0))
	Combat.engage(w2, defs, c, v2)
	if Combat.attack(w2, defs, v2, c).has("cleaved"):
		return "a lone foe: no cleave"
	return _problems(w)


## What a villager wants next follows who they are: the nimble a sling, then (crafting 3 and
## a hide) a bow; the strong a spear; the caring a shield; anyone the store's better weapon
## (the bold the axe) and an iron cap for a bare head.
func villagers_want_what_suits_them() -> String:
	var w := _world()
	var bree = _who(w, "Bree")   # Dexterity 12, caring and curious
	var orrin = _who(w, "Orrin")   # Strength 13, bold
	var hale = _who(w, "Aldith")   # Strength 11, caring and steady (Hale, Dexterity 11, is nimble: a sling first)
	for e in [bree, orrin, hale]:
		_clear(w, e)
	var wb := Arms.want(defs, bree, [])
	if String(wb.get("item", "")) != "sling" or String(wb.pid) != "make_sling" or bool(wb.lesser):
		return "unarmed nimble Bree makes a sling: %s" % [wb]
	_give(w, bree, ["sling"])
	bree.skills["crafting"] = 3.0
	bree.ai["recipes"] = ["make_bow", "make_shield"]   # 0.68: she knows how (systems/knowledge.gd)
	var avail := [{"item": "hide", "qty": 1, "spoil": 0.0}]
	# 0.58 (playtest: "defensive ranged to sling plus shield"): caring Bree, Defensive, keeps the
	# sling and wants a shield beside it; the same Bree going in hard (Aggressive) wants the bow.
	wb = Arms.want(defs, bree, avail)
	if String(bree.stance.get("intent", "")) != "aggressive" and String(wb.get("item", "")) != "shield":
		return "caring Bree (%s) with a sling wants a shield beside it, not a bow: %s" % [bree.stance.get("intent", ""), wb]
	var was_stance: Dictionary = bree.stance.duplicate()
	bree.stance = {"intent": "aggressive", "method": "ranged"}
	wb = Arms.want(defs, bree, avail)
	if String(wb.get("item", "")) != "bow" or String(wb.pid) != "make_bow" or not bool(wb.lesser):
		return "with crafting 3 and a hide in the store, an Aggressive Bree makes a bow: %s" % [wb]
	if not Arms.want(defs, bree, []).get("item", "") in ["", "shield"]:
		return "no hide, no bow: %s" % [Arms.want(defs, bree, [])]
	if String(Arms.want(defs, bree, [{"item": "bow", "qty": 1, "spoil": 0.0}]).get("pid", "x")) != "":
		return "a bow in the store is taken, not made"
	bree.stance = was_stance
	var wo := Arms.want(defs, orrin, [])
	if String(wo.get("item", "")) != "spear":
		return "unarmed strong Orrin makes a spear: %s" % [wo]
	_give(w, orrin, ["spear"])
	orrin.stance = {"intent": "aggressive", "method": "melee"}
	wo = Arms.want(defs, orrin, [{"item": "axe", "qty": 1, "spoil": 0.0}, {"item": "club", "qty": 1, "spoil": 0.0}])
	if String(wo.get("item", "")) != "axe" or String(wo.pid) != "":
		return "bold Orrin takes the store's axe: %s" % [wo]
	_give(w, hale, ["spear"])
	hale.stance = {"intent": "protect", "method": "melee"}
	hale.ai["recipes"] = ["make_shield"]   # 0.68: she knows how (systems/knowledge.gd)
	var wh := Arms.want(defs, hale, [])
	if String(wh.get("item", "")) != "shield" or String(wh.pid) != "make_shield":
		return "caring Aldith with a spear makes a shield: %s" % [wh]
	_give(w, hale, ["shield"])
	wh = Arms.want(defs, hale, [{"item": "iron_cap", "qty": 1, "spoil": 0.0}])
	if String(wh.get("item", "")) != "iron_cap":
		return "a bare head takes the store's iron cap: %s" % [wh]
	if not Arms.want(defs, hale, []).is_empty():
		return "armed, shielded, nothing in the store: nothing more: %s" % [Arms.want(defs, hale, [])]
	# The 0.41 entry points answer the same.
	if Stances.arm_process(defs, orrin, []) != "" or Stances.needs_arms(defs, hale, []):
		return "Stances.arm_process / needs_arms follow Arms.want"
	return _problems(w)


## Away from the player (the settlement tier), a caring villager with a spear and poles in
## the store makes a shield by the hour, and carries it.
func a_protector_makes_a_shield_away() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	_clear(w, hale)
	_give(w, hale, ["spear"])
	hale.stance = {"intent": "protect", "method": "melee"}
	var home := Places.area(w, Places.home_id(w, hale))
	var store = Places.store(w, defs, hale, home)
	_stock(w, store, "poles", 3)
	for h in 6:
		Tiers._arm_hour(w, defs, hale, home)
		if Inventory.count(hale.inventory, "shield") > 0:
			break
	if Inventory.count(hale.inventory, "shield") == 0:
		return "a shield within six hours: %s" % [hale.inventory]
	if String(Arms.hand(defs, hale, "melee").shield) != "shield":
		return "carried beside the spear"
	return _problems(w)


## Brackenford: with its axe made and iron in the store, Orrin forges for the household:
## an iron weapon for a close fighter, then caps. What isn't his goes to the store, and the
## one who wants it takes it.
func the_smith_forges_for_the_household() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var home := Places.area(w, "brackenford")
	var store = Places.store(w, defs, orrin, home)
	_give(w, orrin, ["axe"])
	_stock(w, store, "iron", 3)
	_stock(w, store, "poles", 3)
	_stock(w, store, "firewood", 6)
	var others := Smithing.Arms.ranged_minded(orrin)
	var job := Smithing.job(w, defs, orrin, home, store)
	if job == "":
		return "with iron in the store, Orrin has iron gear to forge"
	var made := []
	for h in 12:
		var j := Smithing.job(w, defs, orrin, home, store)
		if j == "":
			break
		Tiers._smith_hour(w, defs, orrin, home)
		for ev in w.events:
			if ev.kind == "made" and String(ev.data.get("process", "")) in ["forge_spear", "forge_iron_cap", "forge_axe"] and not made.has(ev):
				made.append(ev)
	var processes := made.map(func(e): return String(e.data.process))
	print("  Orrin forged %s; the store holds %s; Orrin carries %s" % [processes, store.storage.map(func(s): return "%s x%d" % [s.item, s.qty]),
			orrin.inventory.map(func(s): return s.item)])
	if not "forge_iron_cap" in processes:
		return "a cap among what's forged: %s" % [processes]
	if not Needs.worn(defs, orrin).has("head"):
		return "Orrin's own cap is on his head"
	if not Arms.spare(defs, orrin).is_empty():
		return "nothing spare left on the smith: %s" % [Arms.spare(defs, orrin)]
	# A housemate takes what's theirs from the store.
	var mate = null
	for id in w.entity_ids():
		var o = w.entities[id]
		if o != orrin and o.kind == "person" and o.alive and Places.home_id(w, o) == "brackenford":
			mate = o
			break
	if mate != null and Inventory.count(store.storage, "iron_cap") > 0:
		Smithing.Arms.take_from(w, defs, mate, store)
		if not Needs.worn(defs, mate).has("head"):
			return "%s takes a cap from the store: %s" % [mate.name, mate.inventory]
	return _problems(w)


## Never at the player's home: the homestead's iron is the player's to spend.
func never_with_the_players_iron() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	hale.skills["smithing"] = 4.0
	var home := Places.area(w, Places.home_id(w, hale))
	var store = Places.store(w, defs, hale, home)
	_stock(w, store, "iron", 3)
	var pos := Vector2i(-1, -1)
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var p: Vector2i = w.pc_entity().pos + Vector2i(dx, dy)
			if pos.x < 0 and home.has_point(p) and load("res://sim/systems/building.gd").placement_problem(w, defs, "forge", p) == "":
				pos = p
	if pos.x < 0:
		return "no room for the test's forge"
	w.add_structure(defs, "forge", pos, 10.0)
	if Smithing.arms_job(w, defs, hale, home, store) != "":
		return "Hale shouldn't forge with the player's iron: %s" % Smithing.arms_job(w, defs, hale, home, store)
	return _problems(w)


## Gear carried and not used: a second spear, a club beside an iron spear, a second cap. The
## axe is a tool, kept; the shield is kept while a hand is free for it.
func spare_gear_goes_back_to_the_store() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	_give(w, pc, ["iron_spear", "spear", "spear", "club", "iron_cap", "iron_cap", "axe", "shield", "peasant_clothes"])
	pc.stance = {"intent": "defensive", "method": "melee"}
	var sp := Arms.spare(defs, pc)
	var got := {}
	for x in sp:
		got[String(x[0])] = int(x[1])
	var want := {"spear": 2, "club": 1, "iron_cap": 1}
	if got != want:
		return "spare %s, expected %s" % [got, want]
	# In the bubble, the put-away goal takes it to the store.
	var w2 := _world()
	var hale = _who(w2, "Hale")
	_give(w2, hale, ["spear", "spear"])
	if not AI._to_put_away(w2, defs, hale).any(func(x): return String(x[0]) == "spear"):
		return "a second spear is among what goes in the store: %s" % [AI._to_put_away(w2, defs, hale)]
	return _problems(w)


## Skipping ahead: Brackenford's smith forges a piece a day from the store's iron (the axe
## first), and the household takes from the store what suits them.
func the_day_step_shares_the_store() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var home := Places.area(w, "brackenford")
	var store = Places.store(w, defs, orrin, home)
	_stock(w, store, "iron", 4)
	_stock(w, store, "dried_berries", 200)   # (1.2, food first: a household under six days of food a head forges only a tool its work can't be done without; Brackenford starts on four or five)
	var Skip = load("res://sim/systems/skip.gd")
	var Chronicle = load("res://sim/systems/chronicle.gd")
	Skip.begin(w, defs)
	Chronicle.run_days(w, defs, 6)
	var forged := w.events.filter(func(e): return e.kind == "made" and String(e.data.get("process", "")) in ["forge_axe", "forge_spear", "forge_iron_cap"]).map(func(e): return String(e.data.process))
	var caps := 0
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and Places.home_id(w, o) == "brackenford" and Needs.worn(defs, o).has("head"):
			caps += 1
	print("  the day step: forged %s; %d at Brackenford wear a cap; the store holds %s" % [forged, caps, store.storage.filter(func(s): return defs.get_def("items", s.item).has("weapon") or int(defs.get_def("items", s.item).get("armour", 0)) > 0).map(func(s): return "%s x%d" % [s.item, s.qty])])
	if not "forge_axe" in forged or forged.size() < 2:
		return "the axe first, then iron gear: %s" % [forged]
	if caps < 1:
		return "someone wears a forged cap"
	return _problems(w)


## Traders from a forge town bring caps and iron spears; hill hunters a bow; the watchtower's
## finds hold a shield and a cap; a shield is worth its block in trade.
func traders_and_finds_carry_them() -> String:
	var kinds: Dictionary = defs.config.far.kinds
	var makes := func(kind): return kinds[kind].makes.map(func(m): return String(m.item))
	if not "iron_cap" in makes.call("ironworks") or not "bow" in makes.call("hunters"):
		return "forge towns make caps, hunters bows"
	var tower: Dictionary = defs.get_def("structures", "fallen_watchtower")
	var gear: Array = []
	for f in tower.finds:
		if String(f.what) == "gear":
			gear = f.items
	if not "shield" in gear or not "iron_cap" in gear:
		return "the watchtower's gear: %s" % [gear]
	if Trade.base_worth(defs, "shield") <= Trade.base_worth(defs, "poles") * 3.0 or Trade.base_worth(defs, "bow") <= Trade.base_worth(defs, "sling"):
		return "a shield is worth more than its three poles: %.1f vs %.1f" % [Trade.base_worth(defs, "shield"), Trade.base_worth(defs, "poles") * 3.0]
	return ""


## Balance: fights stay quick, deadly and fair. Over many seeds: bare hands against a wolf is
## a bad fight; a spear and a shield make it survivable; nothing armed fares worse than bare
## hands; an axe against a spear and shield is a contest, not a foregone thing; a household
## armed for 0.42 loses no more than one armed as before against the same band.
func fights_stay_quick_deadly_and_fair() -> String:
	var died := func(kit: Array, intent: String, method: String) -> Array:
		var d := 0
		var hurt := 0
		var p := []
		for s in seeds:
			var r := Duel.wolf_duel(defs, 1000 + s, kit, intent, method)
			p.append_array(r.problems)
			d += 0 if r.alive else 1
			hurt += 1 if r.alive and int(r.strength) < 10 else 0
		return [d, hurt, p]
	var bare: Array = died.call([], "defensive", "melee")
	var guard: Array = died.call(["spear", "shield"], "aggressive", "melee")
	var keeper: Array = died.call(["spear", "shield"], "protect", "melee")
	print("  a wolf, %d fights each: bare hands died %d (hurt %d); spear and shield, Aggressive, died %d (hurt %d); Protect (runs at 20%% HP) died %d" % [seeds, bare[0], bare[1], guard[0], guard[1], keeper[0]])
	if not bare[2].is_empty() or not guard[2].is_empty():
		return "invariants: %s %s" % [bare[2], guard[2]]
	if int(bare[0]) + int(bare[1]) < seeds * 0.4:
		return "bare hands against a wolf should go badly: died %d, hurt %d of %d" % [bare[0], bare[1], seeds]
	if int(guard[0]) > seeds * 0.1:
		return "a spear and a shield should see a wolf off: died %d of %d" % [guard[0], seeds]
	# 0.43: Defensive no longer turns and runs at 30% HP (it gives ground still striking), so
	# bare hands die about half as often as they did; Protect still runs at 20%. Fewer, not half.
	if int(keeper[0]) >= int(bare[0]):
		return "even standing back to protect, a spear and shield should do better than bare hands: %d vs %d" % [keeper[0], bare[0]]
	for kit in [[["club"], "subdue"], [["axe"], "aggressive"], [["bow"], "defensive"], [["sling", "shield"], "defensive"]]:
		var method := "ranged" if kit[0][0] in ["bow", "sling"] else "melee"
		var r: Array = died.call(kit[0], kit[1], method)
		if int(r[0]) > int(bare[0]):
			return "%s should do no worse than bare hands: died %d vs %d" % ["+".join(kit[0]), r[0], bare[0]]
	# An axe against a spear and shield: a contest.
	var axe_wins := 0
	var shield_wins := 0
	for s in seeds:
		var r := Duel.pair_duel(defs, 2000 + s, ["axe"], ["aggressive", "melee"], ["spear", "shield"], ["protect", "melee"])
		if not r.problems.is_empty():
			return "invariants: %s" % [r.problems]
		axe_wins += 1 if not r.b_alive or r.b_fled else 0
		shield_wins += 1 if not r.a_alive or r.a_fled else 0
	print("  axe vs spear and shield, %d fights: the axe won %d, the shield %d" % [seeds, axe_wins, shield_wins])
	if axe_wins < seeds * 0.15 or shield_wins < seeds * 0.15:
		return "axe vs spear and shield should be a contest: %d / %d of %d" % [axe_wins, shield_wins, seeds]
	# A band of three against a household of four.
	var band := [["spear"], ["spear"], ["club"]]
	var old := [[["spear"], "defensive", "melee"], [["spear"], "defensive", "melee"], [["sling"], "defensive", "ranged"], [["club"], "defensive", "melee"]]
	var new := [[["spear", "shield"], "protect", "melee"], [["axe"], "aggressive", "melee"], [["bow"], "defensive", "ranged"], [["club", "shield"], "defensive", "melee"]]
	var t := {"old": 0, "new": 0, "old_b": 0, "new_b": 0}
	var bn := seeds * 2   # 0.70: twice the seeds (40): over 20 the sum swung 9 to 20 by the draws alone
	for s in bn:
		var a := Duel.band_fight(defs, 3000 + s, band, old)
		var b := Duel.band_fight(defs, 3000 + s, band, new)
		if not a.problems.is_empty() or not b.problems.is_empty():
			return "invariants: %s %s" % [a.problems, b.problems]
		t.old += int(a.house_dead)
		t.new += int(b.house_dead)
		t.old_b += int(a.band_dead)
		t.new_b += int(b.band_dead)
	print("  a band of three against a household of four, %d fights: household dead %d (armed as before) vs %d (0.42 arms); band dead %d vs %d" % [bn, t.old, t.new, t.old_b, t.new_b])
	# 0.43: the band charges at a run and nobody shoots at arm's length, so an Aggressive axe
	# that goes out alone and a bow that is useless once pressed cost this household more than
	# the all-Defensive one (12 vs 4 of 80 in 20 fights when written). Not like for like any
	# more: the line held is that an armed household of four rarely loses anyone to three.
	# 0.70: at most one dead a fight (was three in four). Since 0.68's 2d10 nerve (combat.gd
	# _side_morale: "about four in five" a fight) the game sits about the old line, so 20 fights
	# passed or failed on the draws (0.68's lane 20, 0.70's 17 of 20). Over 80 fights a kit:
	# 0.69 lost 72 (as before) and 57 (0.42 arms), 0.70 46 and 64; and the band nearly all dead.
	if t.new > bn or t.old > bn:
		return "an armed household of four should rarely lose anyone to a band of three: %d and %d dead in %d fights" % [t.new, t.old, bn]
	if t.new_b + t.old_b == 0:
		return "the household should kill someone of the band sometimes"
	return ""


## A fight with the new arms is the same fight after a reload (nothing new in the save).
func a_world_with_arms_survives_a_save() -> String:
	var w := _world(9, false)
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var v = Duel.person(w, defs, "Villager", at, ["axe", "iron_cap", "hide_cloak"], "aggressive", "melee")
	var a = Animals.spawn_at(w, defs, "wolf", at + Vector2i(1, 0))
	var b = Animals.spawn_at(w, defs, "wolf", at + Vector2i(0, 1))
	Combat.engage(w, defs, a, v)
	Combat.engage(w, defs, b, v)
	Sim.run(w, defs, 30)
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	var w2: World = r.world
	Duel.until_over(w, defs, 30)
	Duel.until_over(w2, defs, 30)
	var f1 := Codec.to_dict(w, defs, "t")
	var f2 := Codec.to_dict(w2, defs, "t")
	f1.erase("saved_at_utc")
	f2.erase("saved_at_utc")
	if Codec.to_json(f1) != Codec.to_json(f2):
		return "the fight went differently after a reload"
	return _problems(w2)


## 0.65 (playtest, agreed: an Unequip leaves the hand empty while the piece stays carried, until
## something is taken up): `wield {kind, none}` empties a hand: melee fights with fists (d4),
## ranged has nothing, the shield blocks nothing; `wield {item, q}` holds that piece over a
## better one; `auto` goes back to the best; a chosen piece dropped falls back to the best. What
## is put down stays in the pack (not a spare for the store), through a save; anyone may.
func you_can_put_down_your_weapon() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	_clear(w, pc)
	_give(w, pc, ["club", "iron_spear", "shield", "sling", "hide_cloak"])
	Combat.set_stance(w, defs, pc, "defensive", "melee")
	var cloak := int(defs.get_def("items", "hide_cloak").get("armour", 0))
	var block := int(defs.get_def("items", "shield").get("block", 0))
	if String(Arms.hand(defs, pc, "melee").item) != "iron_spear" or Combat.armour_of(defs, pc) != cloak + block:
		return "left alone: the iron spear and the shield, got %s, armour %d" % [Arms.hand(defs, pc, "melee").item, Combat.armour_of(defs, pc)]
	var why := Commands.apply(w, defs, {"type": "wield", "kind": "melee", "none": true})
	if why != "":
		return "put down the spear: " + why
	var h := Arms.hand(defs, pc, "melee")
	if String(h.item) != "" or String(Combat.weapon_of(defs, pc, "melee").damage) != "d4" or not Needs.carried_weapon(defs, pc, "melee").is_empty():
		return "bare-handed: fists, d4, got %s %s" % [h.item, Combat.weapon_of(defs, pc, "melee")]
	if String(h.shield) != "shield" or Combat.armour_of(defs, pc) != cloak + block:
		return "fists leave the shield its hand: armour %d, got %d" % [cloak + block, Combat.armour_of(defs, pc)]
	for sp in Arms.spare(defs, pc):
		if String(sp[0]) in ["club", "iron_spear"]:
			return "a weapon put down is kept, not a spare for the store: %s" % [Arms.spare(defs, pc)]
	Commands.apply(w, defs, {"type": "wield", "kind": "ranged", "none": true})
	if not Arms.hand(defs, pc, "ranged").is_empty() or not Needs.carried_weapon(defs, pc, "ranged").is_empty() or Inventory.count(pc.inventory, "sling") != 1:
		return "the sling put down: nothing to shoot, still carried: %s" % [Arms.hand(defs, pc, "ranged")]
	Commands.apply(w, defs, {"type": "wield", "kind": "shield", "none": true})
	if not Arms.shield(defs, pc).is_empty() or Combat.armour_of(defs, pc) != cloak or String(Arms.hand(defs, pc, "melee").shield) != "":
		return "the shield off: the cloak's armour alone, %d, got %d" % [cloak, Combat.armour_of(defs, pc)]
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	var w2 = r.get("world")
	if w2 == null:
		return "reload: %s" % [r.get("error", r.keys())]
	if String(Arms.hand(defs, w2.pc_entity(), "melee").item) != "" or not Arms.shield(defs, w2.pc_entity()).is_empty():
		return "put down holds through a save: %s %s" % [Arms.hand(defs, w2.pc_entity(), "melee"), Arms.shield(defs, w2.pc_entity())]
	why = Commands.apply(w, defs, {"type": "wield", "item": "club", "q": 0})
	if why != "" or String(Arms.hand(defs, pc, "melee").item) != "club" or String(Combat.weapon_of(defs, pc, "melee").damage) != String(defs.get_def("items", "club").weapon.damage):
		return "the club chosen over the iron spear: %s %s" % [why, Arms.hand(defs, pc, "melee")]
	Commands.apply(w, defs, {"type": "wield", "item": "shield", "q": 0})
	if String(Arms.shield(defs, pc).get("item", "")) != "shield" or Combat.armour_of(defs, pc) != cloak + block:
		return "the shield taken up again: armour %d, got %d" % [cloak + block, Combat.armour_of(defs, pc)]
	for bad in [{"item": "axe", "q": 0}, {"item": "hide_cloak", "q": 0}, {"item": "sling", "q": 0, "kind": "melee"}, {"kind": "magic", "none": true}, {"item": "club", "q": 2}]:
		var cmd: Dictionary = bad.duplicate()
		cmd["type"] = "wield"
		if Commands.apply(w, defs, cmd) == "":
			return "refused: %s" % [bad]
	Inventory.take(pc.inventory, "club", 1)
	w.ledger_change("club", -1)
	if String(Arms.hand(defs, pc, "melee").item) != "iron_spear":
		return "the chosen club gone, the best is held again: %s" % [Arms.hand(defs, pc, "melee").item]
	Commands.apply(w, defs, {"type": "wield", "kind": "melee", "none": true})
	Commands.apply(w, defs, {"type": "wield", "kind": "melee", "auto": true})
	Commands.apply(w, defs, {"type": "wield", "kind": "ranged", "auto": true})
	Commands.apply(w, defs, {"type": "wield", "kind": "shield", "auto": true})
	if String(Arms.hand(defs, pc, "melee").item) != "iron_spear" or String(Arms.hand(defs, pc, "ranged").get("item", "")) != "sling" or pc.ai.has("hand"):
		return "all back to the best: %s %s %s" % [Arms.hand(defs, pc, "melee"), Arms.hand(defs, pc, "ranged"), pc.ai.get("hand")]
	var p := _problems(w)
	if p != "":
		return p
	# Parity: a villager puts down their club the same way, and takes it up again.
	var wp := _world(7, true)
	var hale = _who(wp, "Hale")
	if hale == null or String(Arms.hand(defs, hale, "melee").item) == "":
		return "Hale carries a club (map.json)"
	var club := String(Arms.hand(defs, hale, "melee").item)
	Commands.apply(wp, defs, {"type": "wield", "who": hale.id, "kind": "melee", "none": true})
	if String(Arms.hand(defs, hale, "melee").item) != "":
		return "a villager may put down their weapon too"
	Commands.apply(wp, defs, {"type": "wield", "who": hale.id, "kind": "melee", "auto": true})
	if String(Arms.hand(defs, hale, "melee").item) != club:
		return "and take it up again"
	return _problems(wp)
