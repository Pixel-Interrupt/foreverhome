extends SceneTree
## Trade (Slice 5, piece T): need-driven, scarcity-adjusted valuation; barter accepted,
## refused with words, eased for a friend; coin; the price rumour; a save round trip; an
## older world. tests/test_trade.py runs it.
##   godot --headless --path game --script res://tools/check_trade.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Trade := preload("res://sim/systems/trade.gd")
const News := preload("res://sim/systems/news.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	fixtures = Args.parse().get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["coin_is_scarce_and_the_same_to_everyone", "a_hungry_villager_values_food_over_hides", "a_full_store_makes_food_cheap",
			"trade_is_offered_to_anyone_not_hostile", "a_fair_offer_is_accepted_and_items_move", "a_stingy_offer_is_refused_with_words",
			"a_friend_accepts_a_little_less", "coin_balances", "a_gift_is_taken", "away_from_home_they_trade_from_the_pack",
			"an_offer_needs_to_be_near_and_well_formed", "the_price_rumour_comes_when_the_store_runs_low",
			"a_trade_round_trips_a_save", "a_v10_world_loads_and_trades", "nearly_rotten_is_worth_less"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## Keeps the player character fed and watered, standing where they are.
func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		seconds -= s


func _beside(w: World, a, b) -> void:
	a.pos = b.pos + Vector2i(1, 0) if w.map.walkable(b.pos + Vector2i(1, 0)) else b.pos + Vector2i(-1, 0)
	a.action = null
	b.action = null
	a.tier = 1
	b.tier = 1


## Items into a pack or store, entered in the ledger (they appear from nowhere).
func _give(w: World, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)


func _drain_food(w: World, stacks: Array, keep := {}) -> void:
	for s in stacks.duplicate():
		if float(defs.get_def("items", s.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			var left: int = int(keep.get(s.item, 0))
			w.ledger_change(s.item, -(int(s.qty) - left))
			if left > 0:
				s.qty = left
			else:
				stacks.erase(s)


## The `trade` command, and the other side's words (`give`/`take` untyped: a malformed
## table must reach the command to be refused there).
func _offer(w: World, of, give, take) -> Dictionary:
	var err := Commands.apply(w, defs, {"type": "trade", "of": of.id, "give": give, "take": take})
	var reply: Dictionary = w.events[-1] if not w.events.is_empty() and w.events[-1].kind == "reply" else {}
	return {"err": err, "kind": reply.get("data", {}).get("kind", ""), "text": reply.get("data", {}).get("text", "")}


func _store_of(w: World, e) -> Dictionary:
	return Places.store(w, defs, e, Places.home_area(w, e))


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(e): return e.kind == kind)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


# --- scenarios ------------------------------------------------------------------------

func coin_is_scarce_and_the_same_to_everyone() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	if Inventory.count(_store_of(w, orrin).storage, "coin") != 20:
		return "Orrin's store should start with 20 coin"
	for name in ["Hale", "Maud"]:
		if Inventory.count(_store_of(w, _who(w, name)).storage, "coin") != 0:
			return "%s's store should have no coin" % name
	var hungry = _who(w, "Bree")
	hungry.needs["food"] = 10.0
	var v: float = defs.config.trade.coin_value
	for e in [orrin, hungry, w.pc_entity()]:
		if absf(Trade.value(w, defs, e, "coin") - v) > 1e-9:
			return "coin should be worth %s to %s, not %s" % [v, e.name, Trade.value(w, defs, e, "coin")]
	return ""


func a_hungry_villager_values_food_over_hides() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var fed := Trade.value(w, defs, orrin, "roots")
	orrin.needs["food"] = 20.0
	var hungry := Trade.value(w, defs, orrin, "roots")
	if hungry < 2.0 * fed:
		return "roots to a hungry man should be worth at least twice what they are to a fed one: %.2f vs %.2f" % [hungry, fed]
	if hungry <= Trade.value(w, defs, orrin, "hide"):
		return "hungry, roots (%.2f) should beat a hide (%.2f)" % [hungry, Trade.value(w, defs, orrin, "hide")]
	if Trade.value(w, defs, orrin, "hide") != Trade.value(w, defs, w.pc_entity(), "hide"):
		return "a hide is worth the same hungry or not"
	return ""


func a_full_store_makes_food_cheap() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var store := _store_of(w, orrin)
	_give(w, store.storage, "dried_berries", 2000)
	var cheap := Trade.value(w, defs, orrin, "roots")
	if Trade.scarcity(w, defs, orrin, "nutrition") > 1.1:
		return "a store with years of food in it should make food nearly free of scarcity: %.2f" % Trade.scarcity(w, defs, orrin, "nutrition")
	_drain_food(w, store.storage)
	_drain_food(w, _store_of(w, _who(w, "Bree")).storage)
	var dear := Trade.value(w, defs, orrin, "roots")
	if dear < 2.0 * cheap:
		return "food with the stores empty (%.2f) should cost at least twice what it does with them full (%.2f)" % [dear, cheap]
	if Trade.value(w, defs, orrin, "hide") != Trade.value(w, defs, orrin, "poles") * 3.5 / 2.0:
		return "materials are valued by the config's table (hide 3.5, poles 2)"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func trade_is_offered_to_anyone_not_hostile() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_beside(w, pc, orrin)
	var opts := Requests.options(w, defs, pc, orrin)
	var line := []
	for o in opts:
		if o[0] == "trade":
			line = o
	if line.is_empty() or line[2] != "":
		return "Orrin should offer to trade: %s" % [opts]
	var r := _offer(w, orrin, {}, {})
	if r.err != "Nothing on the table.":
		return "an empty table isn't a trade: %s" % [r]
	if Commands.apply(w, defs, {"type": "ask", "of": orrin.id, "request": "trade"}) != "" or w.events[-1].data.kind != "agreed":
		return "asking to trade should be agreed: %s" % [w.events[-1]]
	w.opinions[Vector2i(orrin.id, pc.id)] = -30.0
	if Trade.refusal(w, defs, pc, orrin) == "" or _offer(w, orrin, {"water": 1}, {}).err == "":
		return "someone who dislikes you won't trade"
	w.opinions[Vector2i(orrin.id, pc.id)] = 0.0
	orrin.hostile = true
	if Requests.options(w, defs, pc, orrin).any(func(o): return o[0] == "trade"):
		return "a hostile shouldn't offer to trade"
	if _offer(w, orrin, {"water": 1}, {}).err == "":
		return "a hostile won't trade"
	orrin.hostile = false
	orrin.action = {"type": "sleep", "since": w.time, "forced": false}
	return "" if _offer(w, orrin, {"water": 1}, {}).err.contains("asleep") else "a sleeper won't trade"


func a_fair_offer_is_accepted_and_items_move() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_beside(w, pc, orrin)
	_give(w, pc.inventory, "roots", 6)
	orrin.ai["ate"] = {"roots": Clock.day(w.time)}   # 0.71: roots no change of food for him (systems/pricing.gd's variety), so the plain price
	var store := _store_of(w, orrin)
	var berries_before := Inventory.count(store.storage, "dried_berries")
	var op_before := Social.opinion(w, orrin.id, pc.id)
	var ap := Trade.appraise(w, defs, pc, orrin, {"roots": 5}, {"dried_berries": 8})
	if not ap.ok or ap.verdict != "fair":
		return "5 roots for 8 dried berries should be fair to Orrin: %s" % [ap]
	var r := _offer(w, orrin, {"roots": 5}, {"dried_berries": 8})
	if r.err != "" or r.kind != "agreed":
		return "a fair offer should be accepted: %s" % [r]
	if Inventory.count(pc.inventory, "dried_berries") != 8 or Inventory.count(pc.inventory, "roots") != 1:
		return "Wren should hold 8 dried berries and 1 roots: %s" % [pc.inventory]
	if Inventory.count(store.storage, "dried_berries") != berries_before - 8 or Inventory.count(store.storage, "roots") != 5:
		return "the roots should be in Orrin's store and the berries out of it: %s" % [store.storage]
	if Social.opinion(w, orrin.id, pc.id) != op_before + defs.config.trade.trade_opinion or Social.opinion(w, pc.id, orrin.id) != defs.config.trade.trade_opinion:
		return "a trade warms both sides"
	var t := _events(w, "traded")
	if t.size() != 1 or t[0].data.give.roots != 5 or t[0].data.take.dried_berries != 8 or not w.events.any(func(e): return e.kind == "traded"):
		return "the trade should be recorded, in the history too: %s" % [t]
	if not EventText.sentence(t[0], w, defs).contains("traded 5 roots to Orrin for 8 dried berries"):
		return "the sentence: %s" % EventText.sentence(t[0], w, defs)
	if not r.text.contains("takes 5 roots and hands over 8 dried berries"):
		return "the reply: %s" % r.text
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "the ledger should be untouched by a move: %s" % p


func a_stingy_offer_is_refused_with_words() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_beside(w, pc, orrin)
	_give(w, pc.inventory, "roots", 12)
	var r := _offer(w, orrin, {"roots": 1}, {"dried_berries": 20})
	if r.err != "" or r.kind != "declined":
		return "a stingy offer should be declined: %s" % [r]
	if not r.text.begins_with("Orrin wants more: about ") or not r.text.contains("more roots"):
		return "the refusal should say what more he'd want: %s" % r.text
	if Inventory.count(pc.inventory, "roots") != 12 or Inventory.count(pc.inventory, "dried_berries") != 0:
		return "nothing should move on a refusal"
	if not _events(w, "traded").is_empty():
		return "a refusal isn't a trade"
	# The number he names is about right: that many more roots is accepted.
	var n := int(r.text.get_slice("about ", 1).get_slice(" ", 0))
	var ap := Trade.appraise(w, defs, pc, orrin, {"roots": 1 + n}, {"dried_berries": 20})
	if not ap.ok:
		return "%d more roots should satisfy him: %s" % [n, ap]
	pc.inventory = []
	w.ledger_change("roots", -12)
	r = _offer(w, orrin, {}, {"dried_berries": 2})
	return "" if r.kind == "declined" and r.text.contains("more than you have to offer") else "empty-handed, the words differ: %s" % [r]


func a_friend_accepts_a_little_less() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_beside(w, pc, orrin)
	_give(w, pc.inventory, "roots", 20)
	var least := {}
	for opinion in [0.0, 100.0]:
		w.opinions[Vector2i(orrin.id, pc.id)] = opinion
		for n in range(1, 21):
			if Trade.appraise(w, defs, pc, orrin, {"roots": n}, {"dried_berries": 20}).ok:
				least[opinion] = n
				break
	if not least.has(0.0) or not least.has(100.0):
		return "20 dried berries should be had for 20 roots or fewer: %s" % [least]
	if least[100.0] >= least[0.0]:
		return "a friend should take fewer roots for the same berries: %s" % [least]
	w.opinions[Vector2i(orrin.id, pc.id)] = 0.0
	if _offer(w, orrin, {"roots": least[100.0]}, {"dried_berries": 20}).kind != "declined":
		return "a stranger shouldn't take the friend's price"
	w.opinions[Vector2i(orrin.id, pc.id)] = 100.0
	return "" if _offer(w, orrin, {"roots": least[100.0]}, {"dried_berries": 20}).kind == "agreed" else "the friend should"


func coin_balances() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_beside(w, pc, orrin)
	_give(w, pc.inventory, "coin", 10)
	var per: float = Trade.value(w, defs, orrin, "dried_berries") * 8 / float(defs.config.trade.coin_value)
	var enough := int(ceil(per - 1e-9))
	var r := _offer(w, orrin, {"coin": enough - 1}, {"dried_berries": 8})
	if r.kind != "declined" or not r.text.contains("more coin"):
		return "a coin short should be refused in coin: %s" % [r]
	r = _offer(w, orrin, {"coin": enough}, {"dried_berries": 8})
	if r.kind != "agreed" or Inventory.count(pc.inventory, "coin") != 10 - enough or Inventory.count(pc.inventory, "dried_berries") != 8:
		return "coin should buy the berries: %s %s" % [r, pc.inventory]
	if Inventory.count(_store_of(w, orrin).storage, "coin") != 20 + enough:
		return "the coin should be in the store"
	# And coin can be bought: roots for all of the store's coin (0.50.3: coin is worth 8, so it takes
	# some forty roots, not under twenty).
	# 0.71 (systems/pricing.gd): the roots are a lot, each worth a little less to him than the one
	# before: the least that buys it is found by asking, and is still some forty or more
	var roots := 0
	for n in range(1, 201):
		if Trade.appraise(w, defs, pc, orrin, {"roots": n}, {"coin": 20 + enough}).ok:
			roots = n
			break
	if roots < 35:
		return "all of Orrin's coin should cost some forty roots or more: %d" % roots
	_give(w, pc.inventory, "roots", roots)
	r = _offer(w, orrin, {"roots": roots}, {"coin": 20 + enough})
	if r.kind != "agreed" or Inventory.count(pc.inventory, "coin") != 30:
		return "roots should buy the coin: %s (%d roots)" % [r, roots]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func a_gift_is_taken() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_beside(w, pc, orrin)
	_give(w, pc.inventory, "roots", 2)
	var ap := Trade.appraise(w, defs, pc, orrin, {"roots": 2}, {})
	if ap.verdict != "gift":
		return "a gift has its own verdict: %s" % [ap]
	var r := _offer(w, orrin, {"roots": 2}, {})
	if r.kind != "agreed" or not r.text.contains("with thanks") or Inventory.count(pc.inventory, "roots") != 0:
		return "a gift should be taken: %s" % [r]
	return "" if Social.opinion(w, orrin.id, pc.id) == defs.config.trade.trade_opinion else "and warm him"


func away_from_home_they_trade_from_the_pack() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	if not Trade.at_home(w, orrin):
		return "Orrin starts at home"
	_beside(w, orrin, pc)  # at the homestead
	if Trade.at_home(w, orrin):
		return "the homestead isn't Orrin's home"
	if Trade.on_offer(w, defs, orrin).any(func(l): return l.item == "dried_berries"):
		return "away from home, the village store isn't his to trade: %s" % [Trade.on_offer(w, defs, orrin)]
	_give(w, pc.inventory, "roots", 4)
	var r := _offer(w, orrin, {"roots": 4}, {"dried_berries": 2})
	if not r.err.begins_with("Orrin doesn't have"):
		return "asking for what he hasn't got: %s" % [r]
	r = _offer(w, orrin, {"roots": 4}, {"water": 1})
	if r.kind != "agreed" or Inventory.count(orrin.inventory, "roots") != 4:
		return "what he's given goes into his pack when he's away: %s %s" % [r, orrin.inventory]
	return ""


func an_offer_needs_to_be_near_and_well_formed() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_give(w, pc.inventory, "roots", 4)
	var r := _offer(w, orrin, {"roots": 1}, {})
	if not r.err.begins_with("Go up to"):
		return "from across the map: %s" % [r]
	_beside(w, pc, orrin)
	for bad in [{"give": {"roots": 0}, "take": {}}, {"give": {"gold": 1}, "take": {}}, {"give": [], "take": {}}, {"give": {"roots": 1.5}, "take": {}}]:
		if not _offer(w, orrin, bad.give, bad.take).err.begins_with("trade: give and take"):
			return "a malformed table should be refused: %s" % [bad]
	if not _offer(w, orrin, {"roots": 5}, {}).err.begins_with("You don't have 5"):
		return "offering more than you carry"
	if Commands.apply(w, defs, {"type": "trade", "of": -1}) != "Trade with whom?":
		return "trading with nobody"
	return ""


func the_price_rumour_comes_when_the_store_runs_low() -> String:
	# 0.38 (systems/news.gd): each place's people know its prices; asked, they say what
	# things cost, and dear food is said aloud before the store is empty.
	var w := _world()
	w._defs = defs
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	News.day(w, defs)
	var dear := News.dear_at(w)
	var pr: Array = orrin.ai.get("news", []).filter(func(it): return it.k == "prices")
	if pr.is_empty() or int(pr[0].f) >= dear:
		return "a well-stocked village's food isn't dear (%.2f): %s" % [Trade.food_scarcity(w, defs, "brackenford"), pr]
	w = _world()
	w._defs = defs
	pc = w.pc_entity()
	orrin = _who(w, "Orrin")
	_drain_food(w, _store_of(w, orrin).storage, {"dried_berries": 20})
	_drain_food(w, _store_of(w, _who(w, "Bree")).storage)
	var at: float = defs.config.trade.rumour_at
	if Trade.food_scarcity(w, defs, "brackenford") < at:
		return "with a day of food left prices should have doubled: %.2f" % Trade.food_scarcity(w, defs, "brackenford")
	News.day(w, defs)
	if orrin.ai.get("news", []).any(func(it): return it.k == "store_empty"):
		return "a day of food left isn't an empty store yet"
	News.ask(w, defs, pc, orrin)
	var r: Array = _events(w, "heard").filter(func(e): return e.data.k == "prices" and e.data.p == "brackenford")
	if r.is_empty():
		return "asked, Orrin says what things cost: %s" % [_events(w, "heard")]
	if not bool(r[0].data.loud):
		return "dear food is said aloud"
	if not EventText.sentence(r[0], w, defs).contains("food is dear") and not EventText.sentence(r[0], w, defs).contains("food is very dear"):
		return "the sentence: %s" % EventText.sentence(r[0], w, defs)
	return ""


func a_trade_round_trips_a_save() -> String:
	var dir := ProjectSettings.globalize_path("user://check_trade_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world(11)
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_beside(w, pc, orrin)
	_give(w, pc.inventory, "roots", 10)
	var r := _offer(w, orrin, {"roots": 6}, {"dried_berries": 8, "coin": 1})   # (0.50.3: a coin is worth 8 now)
	if r.kind != "agreed":
		return "the trade: %s" % [r]
	Sim.run(w, defs, Clock.HOUR)
	s.save(w, defs, "t")
	var w2: World = s.load_world(defs).world
	if w2 == null:
		return "the world didn't load back"
	if Inventory.count(w2.pc_entity().inventory, "coin") != 1 or Inventory.count(w2.pc_entity().inventory, "dried_berries") != 8:
		return "the traded goods should be in the loaded pack: %s" % [w2.pc_entity().inventory]
	if not w2.events.any(func(e): return e.kind == "traded"):
		return "the history should carry the trade"
	for x in [w, w2]:
		Sim.run(x, defs, 6 * Clock.HOUR)
	s.wipe()
	return "" if _form(w) == _form(w2) else "the world went differently after a reload"


func a_v10_world_loads_and_trades() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v10_magic.json"), defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	if orrin == null:
		return "Orrin should be in a v10 world"
	Sim.run(w, defs, Clock.HOUR)
	_beside(w, pc, orrin)
	_give(w, pc.inventory, "roots", 4)
	var out := _offer(w, orrin, {"roots": 4}, {"water": 1})
	if out.err != "" or out.kind != "agreed":
		return "a v10 world should trade: %s" % [out]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


## 0.53 (playtest: "'nearly rotten' goods should be worth less, AFAIK I can sell them for the same as
## new ones"): what spoils is worth what is left of it, on the stacks that would change hands,
## both ways; what doesn't spoil is as it was.
func nearly_rotten_is_worth_less() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_beside(w, pc, orrin)
	var item := "berries"
	var sp: Dictionary = defs.get_def("items", item).get("spoilage", {})
	if sp.is_empty():
		return "berries should spoil"
	_give(w, pc.inventory, item, 6)
	var fresh := Trade.appraise(w, defs, pc, orrin, {item: 6}, {})
	pc.inventory.filter(func(st): return st.item == item)[0]["spoil"] = float(sp.fresh_for_hours) * 0.9   # nearly rotten
	var rotten := Trade.appraise(w, defs, pc, orrin, {item: 6}, {})
	var floor_v := float(defs.config.trade.fresh_floor)
	var want := floor_v + (1.0 - floor_v) * 0.1
	if absf(rotten.give / fresh.give - want) > 0.01:
		return "six nearly rotten berries should be worth %.2f of fresh ones: %.2f against %.2f" % [want, rotten.give, fresh.give]
	# what they sell goes by its freshness too
	var store := _store_of(w, orrin)
	_give(w, store.storage, "roots", 10)
	var v1: float = Trade.appraise(w, defs, pc, orrin, {}, {"roots": 4}).take
	for st in store.storage:
		if st.item == "roots":
			st["spoil"] = float(defs.get_def("items", "roots").spoilage.fresh_for_hours) * 0.9
	var v2: float = Trade.appraise(w, defs, pc, orrin, {}, {"roots": 4}).take
	if not (v2 < v1 * 0.5):
		return "Orrin's nearly rotten roots should cost less: %.2f against %.2f" % [v2, v1]
	# coin doesn't spoil
	if Trade.fresh_mult(defs, [pc.inventory], "coin", 1) != 1.0:
		return "coin keeps its worth"
	return ""
