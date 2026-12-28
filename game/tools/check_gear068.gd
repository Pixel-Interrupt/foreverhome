extends SceneTree
## 0.68: coin pouches, equipment slots and the playtest's fixes (CLAUDE.md "## 0.68 gear"), headless.
##  - With no pouch, coin stays in the pack exactly as before: the player's Put away (its list held
##    against a copy of the 0.67 rule, pack by pack), the villagers' putting away and the hourly
##    tier's leave the same as before, and Put away stores the coin.
##  - With a pouch: the coin in it (up to its size) and the pouch stay; the rest is put away.
##    Paying takes from it first and the pack's coin fills it again. The biggest is worn unless one
##    is chosen; Unequip leaves it bare. Villagers take one from the stores at home, a household
##    keeps one made, traders carry one; they are made, priced and drawn.
##  - The slots read from the data; an empty one's card says what goes there and how it is made.
##  - Cut hay goes quicker with a sickle; the long press names every tool and its pace.
##  - The fire's row names the fuel it takes next; every lore is called by its own name; a meal of
##    little pieces says what each gives; a plan's materials are green where they are covered.
##  - Cats roam: no pen holds one, in any tier; an old world's penned cat (world17's) is let out on
##    load and the world goes on.
## tests/test_gear068.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_gear068.gd -- [--playtest /abs/world17.json] [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const AI := preload("res://sim/systems/ai.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Work := preload("res://sim/systems/work.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Pouch := preload("res://sim/systems/pouch.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const HomeCrafts := preload("res://sim/systems/home_crafts.gd")
const Far := preload("res://sim/systems/far.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Vocab := preload("res://sim/defs/vocab.gd")
const EventText := preload("res://view/event_text.gd")
const ToolWords := preload("res://view/tool_words.gd")
const SlotArt := preload("res://view/slot_art.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-30T00:00:00Z"

var defs: Defs
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["no_pouch_put_away_is_as_before", "no_pouch_villagers_put_away_as_before", "no_pouch_the_coin_is_stored",
			"a_pouch_keeps_its_coin", "the_pouch_worn", "paying_takes_from_the_pouch_first", "villagers_and_traders_use_pouches",
			"pouches_are_made_priced_and_drawn", "the_slots_from_the_data", "cut_hay_takes_a_sickle", "the_long_press_names_the_tools",
			"the_fuel_row_names_the_fuel", "every_lore_by_its_own_name", "a_meal_of_little_pieces_says_each",
			"a_plans_materials_go_green", "a_cat_roams_out_of_a_pen", "no_tier_pens_a_cat", "the_help_says_so",
			"world17_lets_its_cat_out"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, stacks: Array, item: String, n: int, q := 0) -> void:
	Inventory.add(stacks, item, n, 0.0, q)
	w.ledger_change(item, n)


## The 0.67 rule for the player's Put away, copied as it stood (Buildings.put_away_list at 1654ca0):
## what the new one must give whenever no pouch is worn.
func _old_put_away_list(e) -> Array:
	var keep := {}
	for kind in ["melee", "ranged"]:
		var h: Dictionary = Arms.hand(defs, e, kind)
		if not h.is_empty() and String(h.get("item", "")) != "":
			keep[String(h.item)] = 1
	var sh: Dictionary = Arms.shield(defs, e)
	if not sh.is_empty():
		keep[String(sh.item)] = 1
	var on: Dictionary = Needs.worn(defs, e)
	for slot in on:
		if slot != "" and String(on[slot]) != "":
			keep[String(on[slot])] = int(keep.get(String(on[slot]), 0)) + 1
	var tool: String = Tools.held(defs, e)
	if tool != "":
		keep[tool] = maxi(1, int(keep.get(tool, 0)))
	var light_kept := false
	var out := []
	var stacks: Array = e.inventory.duplicate()
	stacks.sort_custom(func(a, b): return int(a.get("q", 0)) > int(b.get("q", 0)))
	for st in stacks:
		var item := String(st.item)
		var d: Dictionary = defs.get_def("items", item)
		var n := int(st.qty)
		if float(d.get("carry_mult", 0.0)) > 1.0:
			continue
		if d.has("light") and not light_kept:
			light_kept = true
			n -= 1
		var k: int = mini(n, int(keep.get(item, 0)))
		if k > 0:
			keep[item] = int(keep[item]) - k
			n -= k
		if n > 0:
			out.append([item, n, int(st.get("q", 0))])
	return out


## Packs to try the rules on: coin with clothes, gear, food, tools, a light, a cart; a chosen piece.
func _packs() -> Array:
	return [
		[["coin", 30], ["berries", 12], ["firewood", 6]],
		[["coin", 500], ["spear", 2], ["hide_cloak", 1], ["wool_cloak", 2], ["torch", 2], ["stone_axe", 1], ["axe", 1]],
		[["coin", 1], ["roots", 40], ["hide", 3], ["iron", 2], ["handcart", 1], ["herbs", 0]],
		[["coin", 75], ["sling", 1], ["shield", 1], ["club", 1], ["peasant_clothes", 2], ["felt_boots", 1], ["wool_mittens", 1], ["iron_cap", 1], ["sickle", 1]],
		[["coin", 12]],
	]


func _set_pack(w: World, e, pack: Array) -> void:
	var had := {}
	for st in e.inventory:
		had[String(st.item)] = int(had.get(String(st.item), 0)) + int(st.qty)
	for item in had:
		var got: int = int(Inventory.take(e.inventory, item, int(had[item])).qty)
		w.ledger_change(item, -got)
	for p in pack:
		if defs.has("items", String(p[0])) and int(p[1]) > 0:
			_give(w, e.inventory, String(p[0]), int(p[1]))


func _home_store(w: World, e):
	var home := Places.home_area(w, e)
	return Places.store(w, defs, e, home)


# --- the rule with no pouch: today's exactly ------------------------------------------------------

## The player's Put away list, pack by pack, is the 0.67 list exactly with no pouch carried (and a
## pouch carried but unequipped is put away as anything else).
func no_pouch_put_away_is_as_before() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var i := 0
	for pack in _packs():
		_set_pack(w, pc, pack)
		var now: Array = Buildings.put_away_list(defs, pc)
		var was: Array = _old_put_away_list(pc)
		print("  pack %d: %s" % [i, str(now)])
		if str(now) != str(was):
			return "pack %d: %s, against 0.67's %s" % [i, str(now), str(was)]
		if Pouch.worn(defs, pc) != "" or Pouch.held_count(defs, pc) != 0:
			return "a pouch is worn with none carried"
		i += 1
	# chosen clothes, and choices on the hands: the same
	_set_pack(w, pc, _packs()[3])
	Commands.apply(w, defs, {"type": "wear", "item": "peasant_clothes", "q": 0})
	Commands.apply(w, defs, {"type": "wield", "kind": "melee", "none": true})
	if str(Buildings.put_away_list(defs, pc)) != str(_old_put_away_list(pc)):
		return "with chosen gear: %s, against %s" % [Buildings.put_away_list(defs, pc), _old_put_away_list(pc)]
	# a pouch carried but left bare: put away like anything (and its coin with it)
	_give(w, pc.inventory, "hide_purse", 1)
	Commands.apply(w, defs, {"type": "wear", "slot": "pouch", "none": true})
	if Pouch.worn(defs, pc) != "" or str(Buildings.put_away_list(defs, pc)) != str(_old_put_away_list(pc)):
		return "a bare pouch: %s, against %s" % [Buildings.put_away_list(defs, pc), _old_put_away_list(pc)]
	return ""


## The villagers' putting away (AI._to_put_away) and the hourly tier's deposit give what they gave
## with no pouch: each item's keep_back is what it was handed, and the deposit leaves the coin.
func no_pouch_villagers_put_away_as_before() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	if hale == null:
		return "no Hale"
	for pack in _packs():
		_set_pack(w, hale, pack)
		for st in hale.inventory:
			for n in [0, 1, int(st.qty)]:
				if Pouch.keep_back(defs, hale, String(st.item), n) != n:
					return "keep_back(%s, %d) with no pouch is %d" % [st.item, n, Pouch.keep_back(defs, hale, String(st.item), n)]
	_set_pack(w, hale, [["coin", 40], ["berries", 30], ["firewood", 20]])
	var list: Array = AI._to_put_away(w, defs, hale)
	print("  Hale's putting away: %s" % str(list))
	for row in list:
		if String(row[0]) == "coin":
			return "a villager puts coin away (they never did): %s" % str(list)
	var home := Places.home_area(w, hale)
	Tiers._deposit(w, defs, hale, home)
	if Inventory.count(hale.inventory, "coin") != 40:
		return "the hourly tier's deposit moved coin: %d left" % Inventory.count(hale.inventory, "coin")
	if Inventory.count(hale.inventory, "berries") > 4:
		return "the deposit kept more food than a little: %d" % Inventory.count(hale.inventory, "berries")
	return ""


## With no pouch, the player's Put away stores the coin, as it did.
func no_pouch_the_coin_is_stored() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var store = _home_store(w, pc)
	if store == null:
		return "no store at home"
	pc.pos = Places.free_beside(w, Rect2i(Vector2i(int(store.pos[0]), int(store.pos[1])), Vector2i(2, 2)), Vector2i(int(store.pos[0]), int(store.pos[1])))
	_set_pack(w, pc, [["coin", 30], ["berries", 10]])
	var before := Inventory.count(store.storage, "coin")
	var why := Commands.apply(w, defs, {"type": "put_away"})
	print("  put away: '%s'; coin carried %d, in the store %d (was %d)" % [why, Inventory.count(pc.inventory, "coin"), Inventory.count(store.storage, "coin"), before])
	if Inventory.count(pc.inventory, "coin") != 0:
		return "coin left in the pack with no pouch: %d" % Inventory.count(pc.inventory, "coin")
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


# --- with a pouch ---------------------------------------------------------------------------------

func a_pouch_keeps_its_coin() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var store = _home_store(w, pc)
	pc.pos = Places.free_beside(w, Rect2i(Vector2i(int(store.pos[0]), int(store.pos[1])), Vector2i(2, 2)), Vector2i(int(store.pos[0]), int(store.pos[1])))
	_set_pack(w, pc, [["coin", 80], ["berries", 10], ["hide_purse", 1]])
	var list: Array = Buildings.put_away_list(defs, pc)
	print("  with a hide purse and 80 coin: %s" % str(list))
	var coin_row := list.filter(func(r): return String(r[0]) == "coin")
	if coin_row.is_empty() or int(coin_row[0][1]) != 20:
		return "the list should put away 20 coin (80 less the purse's 60): %s" % str(list)
	if list.any(func(r): return String(r[0]) == "hide_purse"):
		return "the worn purse is on the list"
	Commands.apply(w, defs, {"type": "put_away"})
	print("  after Put away: %d coin carried, the purse %d" % [Inventory.count(pc.inventory, "coin"), Inventory.count(pc.inventory, "hide_purse")])
	if Inventory.count(pc.inventory, "coin") != 60 or Inventory.count(pc.inventory, "hide_purse") != 1:
		return "Put away should leave 60 coin and the purse: %d, %d" % [Inventory.count(pc.inventory, "coin"), Inventory.count(pc.inventory, "hide_purse")]
	# a villager's: the same
	var hale = _who(w, "Hale")
	_set_pack(w, hale, [["coin", 30], ["hide_purse", 1], ["berries", 30]])
	var hl: Array = AI._to_put_away(w, defs, hale)
	if hl.any(func(r): return String(r[0]) in ["coin", "hide_purse"]):
		return "Hale would put away his purse or coin: %s" % str(hl)
	Tiers._deposit(w, defs, hale, Places.home_area(w, hale))
	if Inventory.count(hale.inventory, "coin") != 30 or Inventory.count(hale.inventory, "hide_purse") != 1:
		return "the hourly tier put away the purse or its coin"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func the_pouch_worn() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var sizes := [Pouch.size_of(defs, "linen_pouch"), Pouch.size_of(defs, "hide_purse"), Pouch.size_of(defs, "iron_bound_purse")]
	print("  linen %d, hide %d, iron-bound %d" % sizes)
	if not (sizes[0] > 0 and sizes[0] < sizes[1] and sizes[1] < sizes[2]):
		return "the pouches should hold more by material: %s" % str(sizes)
	_set_pack(w, pc, [["coin", 100], ["linen_pouch", 1], ["hide_purse", 1]])
	if Pouch.worn(defs, pc) != "hide_purse" or Pouch.held_count(defs, pc) != 60:
		return "the biggest should be worn: %s holding %d" % [Pouch.worn(defs, pc), Pouch.held_count(defs, pc)]
	var why := Commands.apply(w, defs, {"type": "wear", "item": "linen_pouch", "q": 0})
	if why != "" or Pouch.worn(defs, pc) != "linen_pouch" or Pouch.held_count(defs, pc) != 20:
		return "a chosen pouch: '%s', %s holding %d" % [why, Pouch.worn(defs, pc), Pouch.held_count(defs, pc)]
	Commands.apply(w, defs, {"type": "wear", "slot": "pouch", "none": true})
	if Pouch.worn(defs, pc) != "" or Pouch.held_count(defs, pc) != 0:
		return "unequipped, no pouch should be worn"
	Commands.apply(w, defs, {"type": "wear", "slot": "pouch", "auto": true})
	if Pouch.worn(defs, pc) != "hide_purse":
		return "back to the biggest: %s" % Pouch.worn(defs, pc)
	if Needs.worn(defs, pc).has("pouch"):
		return "a pouch is no clothing (Needs.worn names it)"
	return ""


## Paying takes from the pouch first; the pack's coin fills it again (the pouch is as full as the coin
## carried lets it be). A trade paid in coin, a founding fee: the same count.
func paying_takes_from_the_pouch_first() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_set_pack(w, pc, [["coin", 70], ["hide_purse", 1]])
	var steps := []
	for pay in [5, 10, 30, 20]:
		Inventory.take(pc.inventory, "coin", pay)
		w.ledger_change("coin", -pay)
		var c := Inventory.count(pc.inventory, "coin")
		steps.append("%d -> pouch %d, pack %d" % [pay, Pouch.held_count(defs, pc), c - Pouch.held_count(defs, pc)])
		if Pouch.held_count(defs, pc) != mini(60, c):
			return "after paying %d, the pouch holds %d of %d" % [pay, Pouch.held_count(defs, pc), c]
	print("  paid: " + "; ".join(steps))
	return ""


func villagers_and_traders_use_pouches() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var store = _home_store(w, hale)
	_set_pack(w, hale, [["coin", 12]])
	_give(w, store.storage, "hide_purse", 1)
	if not Pouch.wants_one(w, defs, hale):
		return "Hale with coin and no pouch should want one"
	if Pouch.wants_one(w, defs, w.pc_entity()):
		return "the player's hands are their own"
	var cmd := Pouch.take_cmd(w, defs, hale, store)
	if cmd.is_empty() or String(cmd.item) != "hide_purse":
		return "the bubble's take: %s" % str(cmd)
	Pouch.take_from(w, defs, hale, store)
	if Inventory.count(hale.inventory, "hide_purse") != 1 or Pouch.worn(defs, hale) != "hide_purse":
		return "Hale didn't take the purse from the store"
	# the household keeps one made
	var kept := HomeCrafts.crafts(defs).filter(func(c): return String(c[1]) == "hide_purse")
	if kept.is_empty() or int(kept[0][2]) < 1:
		return "no household keeps a hide purse made: %s" % str(HomeCrafts.crafts(defs))
	# a trader sets out with one
	var kit: Array = defs.config.far.trader.kit
	if not kit.any(func(s): return String(s.item) == "iron_bound_purse"):
		return "the trader's kit has no purse"
	var sold := []
	for k in defs.config.far.kinds:
		for mk in defs.config.far.kinds[k].makes:
			if Pouch.is_pouch(defs, String(mk.item)):
				sold.append("%s: %s" % [k, mk.item])
	print("  far places sell: %s" % ", ".join(sold))
	if sold.size() < 3:
		return "every pouch should be on sale somewhere far: %s" % str(sold)
	# a trade can't take the purse off them for nothing: it is a kept thing
	if not Trade.is_kept_thing(defs, "hide_purse"):
		return "a purse is a thing kept"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func pouches_are_made_priced_and_drawn() -> String:
	var lines := []
	for p in Pouch.pouches(defs):
		var made := ""
		for pid in defs.ids("processes"):
			if defs.get_def("processes", pid).outputs.any(func(o): return String(o.item) == p):
				made = pid
		var worth := Trade.base_worth(defs, p)
		var icon := String(defs.get_def("items", p).get("icon", ""))
		lines.append("%s: %s, worth %.1f, %s" % [p, made, worth, icon])
		if made == "" or worth <= 0.0 or not ResourceLoader.exists("res://art/icons/%s.png" % icon):
			return "%s isn't made, priced and drawn: %s" % [p, lines[-1]]
		if String(defs.get_def("items", p).get("slot", "")) != "pouch":
			return "%s isn't worn in the pouch slot" % p
	print("  " + "; ".join(lines))
	return ""


# --- the slots ----------------------------------------------------------------------------------

func the_slots_from_the_data() -> String:
	var slots: Array = SlotArt.slots(defs)
	print("  slots: %s" % ", ".join(slots))
	var data_slots := {}
	for id in defs.ids("items"):
		var s := String(defs.get_def("items", id).get("slot", ""))
		if s != "":
			data_slots[s] = true
	for s in data_slots:
		if not s in slots:
			return "the data's slot %s isn't shown" % s
	for s in ["melee", "ranged", "shield", "tool", "pouch"]:
		if not s in slots:
			return "no %s slot" % s
	for s in slots:
		if SlotArt.goes_in(defs, s).is_empty():
			return "nothing goes in %s" % s
		var card := SlotArt.card(defs, s, func(p): return "%s from %s" % [p.label, ", ".join(p.inputs.map(func(i): return String(i.item)))])
		if not card.begins_with("Empty. Goes here:") or card.count("\n") < 1:
			return "%s's card: %s" % [s, card]
	var c := SlotArt.card(defs, "pouch", func(p): return String(p.label))
	print("  the pouch's card: " + c.replace("\n", " / "))
	if not (c.contains("Sew a linen pouch") and c.contains("holds 200 coin")):
		return "the pouch's card should say how each is made and what it holds"
	return ""


# --- tools ----------------------------------------------------------------------------------------

func cut_hay_takes_a_sickle() -> String:
	var d: Dictionary = defs.get_def("processes", "cut_hay")
	var help: Dictionary = Tools.helping(defs, d)
	print("  cut_hay's tools: %s" % str(help))
	if absf(float(help.get("sickle", 0.0)) - 0.6) > 1e-6 or absf(float(help.get("stone_sickle", 0.0)) - 0.8) > 1e-6:
		return "cut_hay should go at 0.6 with an iron sickle and 0.8 with a stone one"
	var w := _world()
	var pc := w.pc_entity()
	_set_pack(w, pc, [["sickle", 1]])
	if absf(Tools.mult(defs, pc, d) - 0.6) > 1e-6:
		return "carrying a sickle, cut hay's pace is %.2f" % Tools.mult(defs, pc, d)
	return ""


func the_long_press_names_the_tools() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var dur := func(m): return "%d min" % int(m)
	var bad := []
	var shown := 0
	for pid in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var line := ToolWords.tools_line(defs, pc, pid, float(d.labour_minutes), dur)
		var named: Dictionary = Tools.helping(defs, d)
		if named.is_empty() and d.get("aided_by", {}).is_empty():
			if line != "":
				bad.append("%s says '%s' with no tool" % [pid, line])
			continue
		shown += 1
		for k in named:
			if not line.contains(String(defs.get_def("items", k).label).to_lower()):
				bad.append("%s doesn't name %s: %s" % [pid, k, line])
	var hay := ToolWords.tools_line(defs, pc, "cut_hay", 60.0, dur)
	var mine := ToolWords.tools_line(defs, pc, "mine_ore", 60.0, dur) if defs.has("processes", "mine_ore") else ""
	print("  %d processes name their tools. cut_hay: %s" % [shown, hay])
	print("  mine_ore: %s" % mine)
	if not (hay.contains("sickle 36 min (60%)") and hay.contains("stone sickle 48 min (80%)") and hay.contains("by hand 60 min")):
		bad.append("cut_hay's line: " + hay)
	if mine != "" and not mine.contains("one needed"):
		bad.append("mine_ore's line: " + mine)
	return "" if bad.is_empty() else "; ".join(bad.slice(0, 4))


# --- the small fixes --------------------------------------------------------------------------------

func the_fuel_row_names_the_fuel() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_set_pack(w, pc, [["charcoal", 3], ["firewood", 2]])
	var a := Fire.next_fuel(defs, pc)
	_set_pack(w, pc, [["firewood", 2]])
	var b := Fire.next_fuel(defs, pc)
	_set_pack(w, pc, [])
	var c := Fire.next_fuel(defs, pc)
	print("  charcoal and firewood: %s; firewood: %s; none: '%s'" % [a, b, c])
	if a != "firewood" or b != "firewood" or c != "":   # (1.3: charcoal is no fire's fuel)
		return "the fuel taken next"
	# and it is the one feed_fire burns
	_set_pack(w, pc, [["charcoal", 3], ["firewood", 2]])
	var f = null
	for s in w.structures:
		if defs.get_def("structures", s.type).has("burns"):
			f = s
			break
	pc.pos = Places.free_beside(w, Rect2i(Vector2i(int(f.pos[0]), int(f.pos[1])), Vector2i.ONE), Vector2i(int(f.pos[0]), int(f.pos[1])))
	Commands.apply(w, defs, {"type": "feed_fire", "qty": 1, "fire": int(f.id)})
	if Inventory.count(pc.inventory, "charcoal") != 3 or Inventory.count(pc.inventory, "firewood") != 1:
		return "feed_fire burned something else first"
	return ""


func every_lore_by_its_own_name() -> String:
	var w := _world()
	var pc := w.pc_entity()
	for lore in Vocab.LORES:
		var ev := {"kind": "learned_lore", "who": [pc.id], "data": {"lore": lore, "how": "read"}, "t": w.time}
		var said := EventText.told(ev, w, defs)
		var toast := EventText.lore_toast(lore)
		print("  %s: '%s' / '%s'" % [lore, said, toast])
		if not said.contains(EventText.lore_words(lore)) or not toast.contains(EventText.lore_words(lore)):
			return "%s isn't called by its name" % lore
		if lore != "poison" and (said.contains("poison") or toast.contains("poison")):
			return "%s is called poisoning" % lore
	return ""


func a_meal_of_little_pieces_says_each() -> String:
	var w := _world()
	var m = load("res://view/main.gd").new()
	m.defs = defs
	m.world = w
	var a: String = m._little_words("nutrition", {"turnip": 10})
	var b: String = m._little_words("nutrition", {"turnip": 6, "berries": 6})
	var c: String = m._little_words("nutrition", {"cooked_meat": 2})
	m.free()
	print("  10 turnips '%s'; turnips and berries '%s'; meat '%s'" % [a, b, c])
	if a.contains("mouthful") or not a.contains("food each") or not a.contains("+"):
		return "the words should be the number a piece"
	if not (b.contains("turnip") and b.contains("berries")) or c != "":
		return "two kinds each by name, and a good meal says nothing"
	return ""


func a_plans_materials_go_green() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_set_pack(w, pc, [])
	var kind := "nest" if defs.has("structures", "nest") else "pen"
	var spot := Vector2i(-1, -1)
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			if spot.x < 0 and Building.placement_problem(w, defs, kind, pc.pos + Vector2i(dx, dy)) == "":
				spot = pc.pos + Vector2i(dx, dy)
	if spot.x < 0:
		return "nowhere to lay a %s" % kind
	var why = Building.place(w, defs, kind, spot, pc.id)
	var plan = null
	for p in w.plans:
		if Vector2i(int(p.pos[0]), int(p.pos[1])) == spot:
			plan = p
	if plan == null:
		return "no plan laid (%s)" % str(why)
	pc.pos = Places.free_beside(w, Rect2i(spot, Vector2i.ONE), spot)
	var mats: Dictionary = Building.inputs_of(defs, plan)
	var item := String(mats.keys()[0])
	var m = load("res://view/main.gd").new()
	m.defs = defs
	m.world = w
	var tone := func(): return String(m._plan_chips(pc, plan).filter(func(c): return true)[0].tone)
	var t0: String = tone.call()
	_give(w, pc.inventory, item, int(mats[item]))
	var t1: String = tone.call()
	Building.deliver(w, defs, pc, plan)
	var t2: String = tone.call()
	var chip: Dictionary = m._plan_chips(pc, plan)[0]
	m.free()
	print("  %s's %s: none carried %s, enough carried %s, delivered %s (%s)" % [kind, item, t0, t1, t2, chip.text])
	if t0 != "bad" or t1 != "good" or t2 != "good" or int(chip.text) != int(mats[item]):
		return "the chip should go red, green carried, green delivered"
	return ""


# --- cats -------------------------------------------------------------------------------------------

func _cat_in_pen(w: World):
	var home := Places.area(w, "homestead")
	var pen = Livestock.nearest_pen(w, defs, home, home.get_center())
	if pen == null:
		for p in [Vector2i(3, 6), Vector2i(-6, 4), Vector2i(6, -5)]:
			var at: Vector2i = home.get_center() + p
			if Building.placement_problem(w, defs, "pen", at) == "":
				pen = w.add_structure(defs, "pen", at)
				break
	if pen == null:
		return null
	var tile := Vector2i(int(pen.pos[0]) + 1, int(pen.pos[1]) + 1)
	var cat = Livestock.keep(w, defs, "cat", "homestead", tile, 1)
	return cat


func a_cat_roams_out_of_a_pen() -> String:
	var w := _world()
	var cat = _cat_in_pen(w)
	if cat == null:
		return "no pen to put a cat in"
	w.time = (w.time / Clock.DAY + 1) * Clock.DAY + 9 * 3600   # (by day: a cat sleeps in a hut at night)
	var out_at := -1
	for i in 24:
		Sim.run(w, defs, 600)
		if cat.pos != null and Livestock.pen_at(w, defs, cat.pos) == null:
			out_at = (i + 1) * 10
			break
	print("  a cat set down in a pen is out of it after %d minutes" % out_at)
	if out_at < 0:
		return "the cat is still in the pen after four hours"
	if Livestock.penned_now(w, defs, cat):
		return "penned_now holds a cat"
	return ""


func no_tier_pens_a_cat() -> String:
	var w := _world()
	var cat = _cat_in_pen(w)
	if cat == null:
		return "no pen"
	Tiers.demote_animal(w, defs, cat)
	if bool(cat.t2.get("penned", true)):
		return "demoted in a pen, the cat is remembered as penned"
	Tiers.promote_animal(w, defs, cat)
	var at_pen = Livestock.pen_at(w, defs, cat.pos)
	# (promotion leaves it where the hours left it: in the pen still, as it stood; the minute lets it out)
	if Livestock.herd_spot(w, defs, "homestead", cat.pos, "cat") != Vector2i(-1, -1) and Livestock.pen_at(w, defs, Livestock.herd_spot(w, defs, "homestead", cat.pos, "cat")) != null:
		return "a kitten's spot is in a pen"
	# the load fix lets it out
	var n := Livestock.free_roamers(w, defs)
	print("  in a pen after promotion: %s; let out on load: %d, now at %s" % [at_pen != null, n, cat.pos])
	if Livestock.pen_at(w, defs, cat.pos) != null:
		return "free_roamers left it in the pen"
	if not w.map.walkable(cat.pos):
		return "let out onto an unwalkable tile"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func the_help_says_so() -> String:
	var pack := Help.text("pack", defs)
	var live := Help.text("livestock", defs)
	if not (pack.contains("Coin pouches") and pack.contains("holds 60") and pack.contains("grey outline")):
		return "the Pack page should tell of pouches and empty places"
	if not live.contains("Cats and dogs roam"):
		return "the Livestock page should say cats and dogs roam"
	return ""


## world17 (the playtest world, its cat Nibbles stuck in a pen): loaded, the cat is out and not
## remembered as penned; the world goes on an hour (and a reload) with every invariant holding.
func world17_lets_its_cat_out() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no world given: --playtest)")
		return ""
	var raw := FileAccess.get_file_as_string(playtest)
	var d0 = JSON.parse_string(raw)
	var stuck := []
	for e in d0.entities:
		if String(e.get("kind", "")) == "animal" and String(e.get("animal", "")) == "cat" and bool(e.get("alive", false)) and int(e.get("owner", -1)) >= 0:
			stuck.append([int(e.id), String(e.name), e.pos, e.get("t2", {})])
	print("  cats in the file: %s" % str(stuck))
	var r := Store.read_world_file(playtest, defs)
	var w = r.world
	if w == null:
		return "world17 didn't load: %s" % str(r)
	w.checks = false
	var bad := []
	for c in stuck:
		var cat = w.entities.get(int(c[0]))
		if cat == null:
			continue
		print("  %s: was at %s (%s), now at %s, penned %s" % [cat.name, str(c[2]), str(c[3]), cat.pos, cat.t2.get("penned", false)])
		if cat.pos != null and Livestock.pen_at(w, defs, cat.pos) != null:
			bad.append("%s still in a pen" % cat.name)
		if bool(cat.t2.get("penned", false)):
			bad.append("%s remembered as penned" % cat.name)
	if not bad.is_empty():
		return ", ".join(bad)
	var pc = w.pc_entity()
	print("  the player: %s, coin %d, pouch '%s'" % [pc.name, Inventory.count(pc.inventory, "coin"), Pouch.worn(defs, pc)])
	var before := Inventory.count(pc.inventory, "coin")
	var t0 := Time.get_ticks_msec()
	Sim.run(w, defs, 3600)
	print("  an hour on (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	for c in stuck:
		var cat = w.entities.get(int(c[0]))
		if cat != null and cat.alive and cat.pos != null and cat.tier == 1 and Livestock.pen_at(w, defs, cat.pos) != null:
			return "%s went back into a pen" % cat.name
	if Inventory.count(pc.inventory, "coin") != before:
		return "the player's coin changed in an hour of nothing: %d -> %d" % [before, Inventory.count(pc.inventory, "coin")]
	var d := Codec.to_dict(w, defs, "check")
	var again := Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs)
	if again.world == null:
		return "it didn't reload"
	# (the world comes with two complaints of its own, there before 0.68: the workshop at [45, 120]
	# holding a quilted jerkin and a wool tunic it doesn't take; discounted, as check_arena0671 does)
	var p := Array(Invariants.check(w, defs)).filter(func(x): return not String(x).begins_with("the workshop at [45, 120] holds"))
	return "" if p.is_empty() else "invariants: %s" % str(p.slice(0, 4))
