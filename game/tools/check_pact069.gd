extends SceneTree
## Pacts and fealty (0.69 "Fealty", sim/systems/pacts.gd). Both kinds, any village, made each way:
## the player (heading home) offers protection, asks it, allies, demands a tithe; a head asks the
## player's village under threat, having heard of it, and in thanks for being saved (a petition); NPC
## heads make pacts among themselves over a skip. The tithe: a week's share walked by one of theirs
## to the protector's stores (in the bubble, away from it, and at once in a skip), through the ledger;
## a light one builds regard, a heavy one resentment. Coercion yielded to or refused by strength, with
## the demander's name (tyrant) and grudges. Each ending: honest, under threat, broken word (twice,
## or a tithe withheld), revolt, poached by better terms. A save mid-pact (a tithe on the road) goes
## on exactly; the player's world (`--playtest <world18>`) loads, takes a pact and goes on. Ledger and
## invariants after each. tests/test_pact069.py runs it. Prints PASS/FAIL per scenario, then
## "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Pacts := preload("res://sim/systems/pacts.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Social := preload("res://sim/systems/social.gd")
const Grudges := preload("res://sim/systems/grudges.gd")
const Repute := preload("res://sim/systems/repute.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var only := []
	var i := 0
	while i < args.size():
		if args[i] == "--playtest" and i + 1 < args.size():
			playtest = args[i + 1]
			i += 2
			continue
		only.append(args[i])
		i += 1
	var failed := 0
	for name in ["only_heads_make_pacts", "the_player_offers_protection", "the_player_asks_protection", "the_player_offers_an_alliance",
			"they_ask_under_threat", "they_ask_having_heard_of_you", "they_offer_in_thanks", "an_npc_protects_the_players_village",
			"npc_heads_make_pacts_over_a_skip", "a_weeks_tithe_walked_and_paid", "a_tithe_away_from_the_eyes_and_in_a_skip",
			"light_tithe_regard_heavy_resentment", "coercion_yielded_to", "coercion_refused", "no_demands_in_the_first_week", "ended_honestly_or_under_threat",
			"broken_word_twice_or_a_tithe_withheld", "a_revolt_throws_it_off", "poached_with_better_terms", "a_save_mid_pact_goes_on_exactly",
			"the_players_world_loads_and_goes_on", "the_words_for_it"]:
		if not only.is_empty() and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	Trouble.place_entity(w, "homestead").ai["head"] = w.pc
	return w


func _past_grace(w: World) -> void:
	w.time += Pacts.DEMAND_GRACE_DAYS * Clock.DAY
	w.entities[w.homestead].ai["news_seen"] = w.time - 1   # (the news reads on from here, as if the week was lived)


func no_demands_in_the_first_week() -> String:
	# a new world's strong, bold, ambitious head demands nothing in the first week (the player neither)
	var w := _world()
	var dh = _head(w, "eastmere", ["bold", "ambitious"], 10)
	_head(w, "brackenford", ["timid"])
	if Pacts.ask_refusal(w, defs, dh, "demand", "brackenford", 15) == "":
		return "a demand on day 0 is refused"
	_strong_home(w, 10)
	if _go(w, {"type": "pact", "do": "demand", "to": "brackenford", "tithe": 15}) == "":
		return "the player can't demand in the first week either"
	if Pacts.ask_refusal(w, defs, dh, "offer", "brackenford", 10) != "":
		return "an offer is fine: %s" % Pacts.ask_refusal(w, defs, dh, "offer", "brackenford", 10)
	w.time = Pacts.DEMAND_GRACE_DAYS * Clock.DAY
	if Pacts.ask_refusal(w, defs, dh, "demand", "brackenford", 15) != "":
		return "after the week: %s" % Pacts.ask_refusal(w, defs, dh, "demand", "brackenford", 15)
	return _problems(w)


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _last(w: World, kind: String) -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if w.events[i].kind == kind:
			return w.events[i]
	return {}


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


## A grown villager of `place`, armed: `traits`.
func _person(w: World, name: String, place: String, traits: Array) -> Variant:
	var e = Chronicle._new_adult(w, defs, name, w.time - 28 * Clock.year_seconds(defs.config.calendar), place)
	e.ai["traits"] = traits
	e.ai["offered_at"] = 1 << 40
	if Inventory.count(e.inventory, "spear") == 0:
		_give(w, e.inventory, "spear", 1)
	return e


## The place's head made `traits` (a new one, made head), and `more` armed folk beside them.
func _head(w: World, place: String, traits: Array, more := 0):
	var h = _person(w, "Head of " + place, place, traits)
	Trouble.place_entity(w, place).ai["head"] = h.id
	for i in more:
		_person(w, "%s %d" % [place, i], place, ["steady"])
	return h


func _strong_home(w: World, n := 8) -> void:
	for i in n:
		_person(w, "Guard %d" % i, "homestead", ["bold"])


func _store(w: World, place: String):
	var sts: Array = Places.stores(w, defs, Places.area(w, place))
	return sts[0] if not sts.is_empty() else null


func _goods(w: World, place: String) -> int:
	var n := 0
	for st in Places.stores(w, defs, Places.area(w, place)):
		for sk in st.storage:
			n += int(sk.qty)
	return n


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _keep_well(w: World) -> void:
	var pc = w.pc_entity()
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.hp = pc.hp_max


func _answer(w: World, choice: String) -> String:
	return _go(w, {"type": "petition", "choice": choice})


# --- scenarios ----------------------------------------------------------------------------------

func only_heads_make_pacts() -> String:
	var w := _world()
	_head(w, "brackenford", ["timid"])
	var m = _person(w, "Not the head", "homestead", ["bold"])
	if _go(w, {"type": "pact", "do": "offer", "to": "brackenford", "tithe": 10, "who": m.id, "ai": true}) == "":
		return "someone who doesn't head their village can't make a pact"
	Trouble.place_entity(w, "homestead").ai["head"] = m.id
	if _go(w, {"type": "pact", "do": "offer", "to": "brackenford", "tithe": 10}) == "":
		return "the player, no longer head, can't make one either"
	Trouble.place_entity(w, "homestead").ai["head"] = w.pc
	if _go(w, {"type": "pact", "do": "offer", "to": "brackenford", "tithe": 30}) == "":
		return "a tithe is 5 to 25"
	if _go(w, {"type": "pact", "do": "offer", "to": "homestead", "tithe": 10}) == "":
		return "not with your own village"
	return _problems(w)


func the_player_offers_protection() -> String:
	var w := _world()
	_strong_home(w)
	var bh = _head(w, "brackenford", ["timid", "caring"])
	Trouble.place_entity(w, "brackenford").ai["trouble"] = {"k": "greedy", "until": w.time + Clock.DAY}   # (a band at the door)
	var why := _go(w, {"type": "pact", "do": "offer", "to": "brackenford", "tithe": 10})
	if why != "":
		return "offering should be allowed: %s" % why
	var ans := _last(w, "pact_answered")
	if ans.is_empty() or int(ans.data.yes) != 1:
		return "a timid head in danger takes a strong village's protection: %s" % [ans]
	if Pacts.protector_of(w, "brackenford") != "homestead" or Pacts.protected_by(w, "homestead") != ["brackenford"]:
		return "home protects Brackenford now: %s" % [Pacts.all(w)]
	var p: Dictionary = Pacts.all(w)[0]
	if String(p.kind) != "protection" or int(p.tithe) != 10 or bool(p.coerced) or int(p.next_due) <= w.time or String(p.how) != "offered":
		return "the pact's shape: %s" % [p]
	if Pacts.defenders_of(w, "brackenford") != ["homestead"]:
		return "the protector owes defence: %s" % [Pacts.defenders_of(w, "brackenford")]
	if _last(w, "pact_made").is_empty():
		return "pact_made is recorded"
	if _go(w, {"type": "pact", "do": "offer", "to": "brackenford", "tithe": 10}) == "":
		return "a second time is refused (there is a pact)"
	# a bold, proud head, safe, refuses
	var w2 := _world()
	_head(w2, "eastmere", ["bold", "ambitious"], 3)
	_go(w2, {"type": "pact", "do": "offer", "to": "eastmere", "tithe": 20})
	var a2 := _last(w2, "pact_answered")
	if a2.is_empty() or int(a2.data.yes) != 0 or String(a2.data.why) == "":
		return "a bold, safe head with fighters turns a weak offer down, and says why: %s" % [a2]
	if not Pacts.all(w2).is_empty():
		return "no pact on a no"
	return _problems(w)


func the_player_asks_protection() -> String:
	var w := _world()
	_head(w, "eastmere", ["ambitious", "caring"], 6)
	var why := _go(w, {"type": "pact", "do": "ask", "to": "eastmere", "tithe": 15})
	if why != "":
		return why
	var ans := _last(w, "pact_answered")
	if ans.is_empty() or int(ans.data.yes) != 1:
		return "a strong, ambitious head takes a weak village under protection for a tithe: %s" % [ans]
	if Pacts.protector_of(w, "homestead") != "eastmere":
		return "Eastmere protects home: %s" % [Pacts.all(w)]
	if String(Pacts.all(w)[0].how) != "asked":
		return "how: asked"
	return _problems(w)


func the_player_offers_an_alliance() -> String:
	var w := _world()
	var bh = _head(w, "brackenford", ["caring", "steady"])
	_person(w, "Home fighter", "homestead", ["steady"])
	Social.shift(w, bh.id, w.pc, 50.0)
	_go(w, {"type": "pact", "do": "ally", "to": "brackenford"})
	var ans := _last(w, "pact_answered")
	if ans.is_empty() or int(ans.data.yes) != 1:
		return "a caring head who thinks well of you, well matched, allies: %s (strengths %.1f, %.1f)" % [ans, Pacts.strength(w, defs, "homestead"), Pacts.strength(w, defs, "brackenford")]
	if Pacts.allies_of(w, "homestead") != ["brackenford"] or Pacts.allies_of(w, "brackenford") != ["homestead"] or int(Pacts.all(w)[0].tithe) != 0:
		return "allies both ways, no tithe: %s" % [Pacts.all(w)]
	if Pacts.defenders_of(w, "homestead") != ["brackenford"]:
		return "an ally owes defence"
	return _problems(w)


func they_ask_under_threat() -> String:
	var w := _world()
	_strong_home(w)
	var bh = _head(w, "brackenford", ["timid"])
	Social.shift(w, bh.id, w.pc, 30.0)
	Trouble.place_entity(w, "brackenford").ai["trouble"] = {"k": "greedy", "until": w.time + Clock.DAY}
	Pacts.consider(w, defs, "brackenford", false)
	var pet := Petitions.pending(w)
	if pet.is_empty() or String(pet.kind) != "pact" or String(pet.k) != "ask" or String(pet.other) != "brackenford":
		return "a head under threat asks the player's strong village, as a petition: %s" % [pet]
	if Petitions.options(w, defs, pet).size() != 2 or Petitions.words(w, defs, pet) == "":
		return "the petition has its answers and words"
	var why := _answer(w, "accept")
	if why != "":
		return why
	if Pacts.protector_of(w, "brackenford") != "homestead":
		return "taking them in makes the pact"
	if int(Pacts.all(w)[0].tithe) < 5:
		return "with a tithe"
	# a second village asked and refused: the asker thinks less of you; no pact
	var w2 := _world()
	_strong_home(w2)
	var eh = _head(w2, "brackenford", ["timid"])
	Trouble.place_entity(w2, "brackenford").ai["trouble"] = {"k": "greedy", "until": w2.time + Clock.DAY}
	Pacts.consider(w2, defs, "brackenford", false)
	var before := Social.opinion(w2, eh.id, w2.pc)
	_answer(w2, "refuse")
	if not Pacts.all(w2).is_empty() or Social.opinion(w2, eh.id, w2.pc) >= before:
		return "refused: no pact, and they think less of you"
	return _problems(w)


func they_ask_having_heard_of_you() -> String:
	var w := _world()
	_strong_home(w)
	var bh = _head(w, "brackenford", ["steady"])
	var pc = w.pc_entity()
	for i in 6:   # (the player's name as a protector, heard of at Brackenford)
		Repute.deed(w, defs, pc, "protector", 20.0, "brackenford", null, false, w.time, null)
	if Pacts._name_of(w, defs, bh, pc) < Pacts.HEARD_ASK:
		return "Brackenford's head has heard of the player: %.2f" % Pacts._name_of(w, defs, bh, pc)
	Pacts.consider(w, defs, "brackenford", true)
	var pet := Petitions.pending(w)
	if pet.is_empty() or String(pet.kind) != "pact" or String(pet.k) != "ask":
		return "a head who has heard you're strong and fair asks, unthreatened: %s" % [pet]
	_answer(w, "accept")
	if Pacts.protector_of(w, "brackenford") != "homestead":
		return "taken under protection"
	return _problems(w)


func they_offer_in_thanks() -> String:
	var w := _world()
	_strong_home(w)
	var bh = _head(w, "brackenford", ["steady"])
	# home sent help to Brackenford's clash, and it held
	w.record("help_sent", [w.pc], {"place": "homestead", "to": "brackenford", "n": 3})
	w.record("clash", [], {"place": "brackenford", "held": true})
	Pacts.hour(w, defs)
	var pe = Trouble.place_entity(w, "brackenford")
	if String(pe.ai.get("thanks", {}).get("p", "")) != "homestead" or _last(w, "grateful").is_empty():
		return "Brackenford is grateful to home: %s" % [pe.ai.get("thanks", {})]
	Pacts.consider(w, defs, "brackenford", false)
	var pet := Petitions.pending(w)
	if pet.is_empty() or String(pet.kind) != "pact" or not String(pet.k) in ["ask", "ally"]:
		return "their head offers itself in thanks: %s" % [pet]
	if not Petitions.words(w, defs, pet).contains("thanks"):
		return "the words say it's thanks: %s" % Petitions.words(w, defs, pet)
	_answer(w, "accept")
	if Pacts.all(w).is_empty() or String(Pacts.all(w)[0].how) != "grateful":
		return "made in gratitude: %s" % [Pacts.all(w)]
	return _problems(w)


func an_npc_protects_the_players_village() -> String:
	var w := _world()
	var eh = _head(w, "eastmere", ["bold", "ambitious"], 8)
	Social.shift(w, eh.id, w.pc, 20.0)
	var pet := {}
	for i in 5:   # (it may come to the nearer, weaker villages first)
		Trouble.place_entity(w, "eastmere").ai.get("pact_rest", {}).erase("_")
		Pacts.consider(w, defs, "eastmere", true)
		pet = Petitions.pending(w)
		if not pet.is_empty():
			break
	if pet.is_empty() or String(pet.kind) != "pact" or not String(pet.k) in ["offer", "demand"]:
		return "a strong, ambitious head offers (or demands) to protect the player's weak village: %s" % [pet]
	var opts := Petitions.options(w, defs, pet)
	if opts.size() != 2:
		return "accept or refuse"
	_answer(w, "accept")
	if Pacts.protector_of(w, "homestead") != "eastmere":
		return "the player's village can be the protected one (parity): %s" % [Pacts.all(w)]
	return _problems(w)


func npc_heads_make_pacts_over_a_skip() -> String:
	var w := _world()
	Trouble.place_entity(w, "homestead").ai.erase("head")
	var he = _head(w, "eastmere", ["ambitious", "steady"], 6)   # (0.87: ambitious, not bold too: it offers protection rather than demanding it)
	var hb = _head(w, "brackenford", ["timid", "caring"])
	for h in [he, hb]:   # (the heads stay at home for the two months: a head moving away is a new head, of another nature)
		h.ai["moved_at"] = w.time + 90 * Clock.DAY
	# 0.87: the scenario's own pair know and like each other, and Eastmere's head offers rather than
	# demands (which village the skip founds nearest Eastmere, and how it stands, is the world's
	# course: in 0.87's an orc village answered Eastmere with a war party and a grudge, the pact the
	# check counted on was never made, and a bold head's demand of Brackenford is refused as too proud)
	Social.shift(w, he.id, hb.id, 50.0)
	Social.shift(w, hb.id, he.id, 50.0)
	for place in ["brackenford", "eastmere"]:   # (fed: on 0.86 too the scenario's Brackenford head left hungry on day 12, and Orrin, bold and ambitious, took over)
		var st = _store(w, place)
		if st != null:
			_give(w, st.storage, "dried_berries", 300)
	Trouble.heads_stay = true   # (0.85: heads may step down; these two are the scenario)
	Skip.begin(w, defs)
	Skip.run(w, defs, 60)
	Trouble.heads_stay = false
	var made := _events(w, "pact_made")
	if made.is_empty():
		return "over two months of a skip, NPC heads make pacts among themselves: none (%s)" % [_events(w, "pact_answered").map(func(e): return e.data)]
	if _events(w, "tithe_paid").is_empty() and Pacts.all(w).any(func(p): return String(p.kind) == "protection"):
		return "a protection in a skip pays its tithes: %s" % [Pacts.all(w)]
	Skip.finish(w, defs, 0)
	return _problems(w)


func _protect(w: World, a: String, b: String, tithe: int, coerced := false) -> Dictionary:
	return Pacts.make(w, defs, "protection", a, b, tithe, coerced, "offered")


func a_weeks_tithe_walked_and_paid() -> String:
	var w := _world()
	_head(w, "brackenford", ["steady"], 1)
	var st = _store(w, "brackenford")
	if st == null:
		return "Brackenford has a store"
	_give(w, st.storage, "stone", 40)
	_give(w, st.storage, "poles", 20)
	var p := _protect(w, "homestead", "brackenford", 20)
	if p.is_empty():
		return "a pact made"
	# the player stands at Brackenford: its people are in the bubble, and the carrier walks
	var pc = w.pc_entity()
	pc.pos = Places.free_beside(w, Places.area(w, "brackenford"), Places.area(w, "brackenford").get_center())
	Tiers.update(w, defs)
	var home_before := _goods(w, "homestead")
	var b_before := _goods(w, "brackenford")
	w.time = int(p.next_due) - Clock.HOUR - w.time % Clock.HOUR + w.time % Clock.HOUR   # (to the hour before it's due)
	w.time -= w.time % Clock.HOUR
	Sim.run(w, defs, Clock.HOUR + 60)
	var sent := _last(w, "tithe_sent")
	if sent.is_empty():
		return "a tithe is packed and sent when due: %s" % [p]
	var carrier = w.entities[int(sent.who[0])]
	if not carrier.ai.has("tithe") or Places.home_id(w, carrier) != "brackenford":
		return "one of Brackenford carries it"
	if _goods(w, "brackenford") >= b_before:
		return "it left Brackenford's stores"
	var walked := false
	for i in 72:
		Sim.run(w, defs, 30 * 60)
		_keep_well(w)
		if carrier.tier == 1 and carrier.ai.get("goal", "") == "tithe" or carrier.action != null and carrier.action.type == "walk":
			walked = true
		if not carrier.ai.has("tithe"):
			break
	if carrier.ai.has("tithe"):
		return "the carrier gets there within the deadline: at %s, %s" % [carrier.pos, carrier.ai.tithe]
	var paid := _last(w, "tithe_paid")
	if paid.is_empty() or int(paid.data.worth) <= 0 or (paid.data.items as Dictionary).is_empty():
		return "tithe_paid with what was carried: %s" % [paid]
	if _goods(w, "homestead") <= home_before:
		return "the protector's stores hold it now"
	if not walked:
		return "the carrier walked it in the bubble"
	if int(p.next_due) <= w.time:
		return "the next is due a week on"
	return _problems(w)


func a_tithe_away_from_the_eyes_and_in_a_skip() -> String:
	var w := _world()
	_head(w, "eastmere", ["steady"], 1)
	var st = _store(w, "eastmere")
	_give(w, st.storage, "stone", 30)
	var p := _protect(w, "homestead", "eastmere", 15)
	w.time = int(p.next_due) - Clock.HOUR
	w.time -= w.time % Clock.HOUR
	for i in 60:
		Sim.run(w, defs, Clock.HOUR)
		_keep_well(w)
		if not _last(w, "tithe_paid").is_empty():
			break
	if _last(w, "tithe_paid").is_empty():
		return "away from the player, the tithe walks the road an hour at a time and is paid: %s" % [_last(w, "tithe_sent")]
	var n := _events(w, "tithe_paid").size()
	Skip.begin(w, defs)
	Skip.run(w, defs, 15)
	if _events(w, "tithe_paid").size() < n + 2:
		return "in a skip each week's is paid at once: %d" % (_events(w, "tithe_paid").size() - n)
	Skip.finish(w, defs, 0)
	return _problems(w)


func light_tithe_regard_heavy_resentment() -> String:
	var w := _world()
	var bh = _head(w, "brackenford", ["steady"])
	var eh = _head(w, "eastmere", ["steady"])
	for pl in ["brackenford", "eastmere"]:
		_give(w, _store(w, pl).storage, "stone", 200)
	var light := _protect(w, "homestead", "brackenford", 5)
	var heavy := _protect(w, "homestead", "eastmere", 25)
	var r_b := Social.opinion(w, bh.id, w.pc)
	var r_e := Social.opinion(w, eh.id, w.pc)
	for i in 4:
		Pacts._due(w, defs, light, true)
		Pacts._due(w, defs, heavy, true)
	if int(light.standing) <= 0 or int(heavy.standing) >= 0:
		return "a light tithe builds standing, a heavy one sours it: %d, %d" % [int(light.standing), int(heavy.standing)]
	if Social.opinion(w, eh.id, w.pc) >= r_e:
		return "a heavy tithe sours their head on yours: %.1f -> %.1f" % [r_e, Social.opinion(w, eh.id, w.pc)]
	if Social.opinion(w, bh.id, w.pc) < r_b:
		return "a light one doesn't: %.1f -> %.1f" % [r_b, Social.opinion(w, bh.id, w.pc)]
	if _events(w, "tithe_paid").size() != 8:
		return "eight paid"
	return _problems(w)


func coercion_yielded_to() -> String:
	var w := _world()
	_past_grace(w)
	_strong_home(w, 10)
	var bh = _head(w, "brackenford", ["timid"])
	var why := _go(w, {"type": "pact", "do": "demand", "to": "brackenford", "tithe": 15})
	if why != "":
		return why
	var ans := _last(w, "pact_answered")
	if ans.is_empty() or int(ans.data.yes) != 1:
		return "a timid head, far the weaker, yields: %s (%.1f v %.1f)" % [ans, Pacts.strength_with(w, defs, "homestead"), Pacts.strength_with(w, defs, "brackenford")]
	var p: Dictionary = Pacts.all(w)[0]
	if not bool(p.coerced) or int(p.standing) >= 0 or String(p.how) != "demanded":
		return "a coerced pact, resented from the start: %s" % [p]
	var g := Grudges.between(w, bh.id, w.pc)
	if g.is_empty() or String(g.state.why) != "coerced":
		return "their head holds it against you"
	Sim.run(w, defs, Clock.HOUR)   # (the hour's news: word of it goes round)
	if Repute.strength(w, defs, w.pc_entity(), "tyrant") <= 0.0:
		return "word goes round: a name as a tyrant"
	return _problems(w)


func coercion_refused() -> String:
	var w := _world()
	_past_grace(w)
	var bh = _head(w, "eastmere", ["bold"], 6)
	_go(w, {"type": "pact", "do": "demand", "to": "eastmere", "tithe": 20})
	var ans := _last(w, "pact_answered")
	if ans.is_empty() or int(ans.data.yes) != 0:
		return "a bold head, the stronger, refuses: %s" % [ans]
	if not Pacts.all(w).is_empty():
		return "no pact"
	if Grudges.between(w, bh.id, w.pc).is_empty():
		return "threatened, they hold it against you anyway"
	Sim.run(w, defs, Clock.HOUR)
	if Repute.strength(w, defs, w.pc_entity(), "tyrant") <= 0.0:
		return "the demand alone gives you the name"
	# an NPC demander refused, bold and far the stronger, means to come for it (a hot grudge)
	var w2 := _world()
	_past_grace(w2)
	var dh = _head(w2, "eastmere", ["bold", "ambitious"], 10)
	var th = _head(w2, "brackenford", ["bold"])
	Pacts.ask(w2, defs, dh, "demand", "brackenford", 15)
	if int(_last(w2, "pact_answered").data.yes) == 1:
		return "(the bold head should have refused)"
	var hot := Grudges.between(w2, dh.id, th.id)
	if hot.is_empty() or Grudges.heat(hot) < float(defs.config.trouble.grudge.act_at):
		return "the refused demander holds a grudge hot enough to act on: %s" % [hot]
	return _problems(w)


func ended_honestly_or_under_threat() -> String:
	var w := _world()
	var bh = _head(w, "brackenford", ["steady"])
	var p := _protect(w, "homestead", "brackenford", 10)
	var r0 := Social.opinion(w, bh.id, w.pc)
	if _go(w, {"type": "pact", "do": "end", "pact": int(p.id)}) != "":
		return "the head can end it"
	var e := _last(w, "pact_ended")
	if not Pacts.all(w).is_empty() or String(e.data.why) != "honest":
		return "ended honestly: %s" % [e]
	var honest_cost := r0 - Social.opinion(w, bh.id, w.pc)
	var w2 := _world()
	var bh2 = _head(w2, "brackenford", ["steady"])
	var p2 := _protect(w2, "homestead", "brackenford", 10)
	Trouble.place_entity(w2, "brackenford").ai["trouble"] = {"k": "greedy", "until": w2.time + Clock.DAY}
	var r1 := Social.opinion(w2, bh2.id, w2.pc)
	_go(w2, {"type": "pact", "do": "end", "pact": int(p2.id)})
	if String(_last(w2, "pact_ended").data.why) != "under_threat":
		return "ended while they're under threat"
	var threat_cost := r1 - Social.opinion(w2, bh2.id, w2.pc)
	if honest_cost <= 0.0 or threat_cost <= 2.0 * honest_cost:
		return "honestly costs a little regard, under threat a lot: %.1f, %.1f" % [honest_cost, threat_cost]
	if Grudges.between(w2, bh2.id, w2.pc).is_empty():
		return "left in danger, they hold it against you"
	return _problems(w)


func broken_word_twice_or_a_tithe_withheld() -> String:
	var w := _world()
	var bh = _head(w, "brackenford", ["steady"])
	var p := _protect(w, "homestead", "brackenford", 10)
	Pacts.broke_word(w, defs, p, "homestead", "defend")
	if Pacts.all(w).is_empty():
		return "one broken word doesn't end it"
	if int(p.broken) != 1 or int(p.standing) >= 0:
		return "it counts, and sours it"
	Pacts.broke_word(w, defs, p, "homestead", "defend")
	if not Pacts.all(w).is_empty() or String(_last(w, "pact_ended").data.why) != "broken":
		return "twice ends it, broken"
	var g := Grudges.between(w, bh.id, w.pc)
	if g.is_empty():
		return "with a grudge"
	if _events(w, "word_broken").size() != 2:
		return "word_broken each time"
	Sim.run(w, defs, Clock.HOUR)
	if Repute.strength(w, defs, w.pc_entity(), "faithless") <= 0.0:
		return "word goes round: faithless"
	# the protected side withholds its tithe: missed, broken, ended at once
	var w2 := _world()
	var eh = _head(w2, "eastmere", ["steady"])
	var p2 := Pacts.make(w2, defs, "protection", "eastmere", "homestead", 10, false, "asked")
	if _go(w2, {"type": "pact", "do": "withhold", "pact": int(p2.id)}) != "":
		return "the player, heading the protected village, can withhold"
	if _last(w2, "tithe_missed").is_empty() or not Pacts.all(w2).is_empty() or String(_last(w2, "pact_ended").data.why) != "broken":
		return "a tithe withheld is missed, a broken word, and ends it"
	if Grudges.between(w2, eh.id, w2.pc).is_empty():
		return "the protector holds it against you"
	# kept word
	var w3 := _world()
	var kh = _head(w3, "brackenford", ["steady"])
	var p3 := _protect(w3, "homestead", "brackenford", 10)
	var r := Social.opinion(w3, kh.id, w3.pc)
	Pacts.kept_word(w3, defs, p3, "homestead")
	if int(p3.standing) <= 0 or Social.opinion(w3, kh.id, w3.pc) <= r or _last(w3, "word_kept").is_empty():
		return "kept word: standing and regard up"
	return _problems(w)


func a_revolt_throws_it_off() -> String:
	var w := _world()
	var bh = _head(w, "eastmere", ["bold"], 4)
	var p := _protect(w, "homestead", "eastmere", 25, true)
	p["standing"] = -40
	Pacts._place_day(w, defs, "eastmere", false)
	if not Pacts.all(w).is_empty():
		return "a coerced, over-taxed village with a weak protector throws it off: score %.2f" % Pacts._revolt_score(w, defs, p, bh)
	var e := _last(w, "pact_ended")
	if String(e.data.why) != "revolt" or String(e.data.by) != "eastmere":
		return "a revolt: %s" % [e]
	var g := Grudges.between(w, bh.id, w.pc)
	if g.is_empty() or Grudges.heat(g) < float(defs.config.trouble.grudge.act_at):
		return "a bold head with the strength may raid you: a hot grudge: %s" % [g]
	# a new head reconsiders: the same pact, a content old head keeps it; a new one counts more
	var w2 := _world()
	var oh = _head(w2, "brackenford", ["steady"])
	var p2 := _protect(w2, "homestead", "brackenford", 15)
	var s_old := Pacts._revolt_score(w2, defs, p2, oh)
	var nh = _head(w2, "brackenford", ["steady"])
	if Pacts._revolt_score(w2, defs, p2, nh) <= s_old:
		return "a new head counts toward a revolt"
	# a light, fair pact with a strong protector stands
	var w3 := _world()
	_strong_home(w3)
	_head(w3, "brackenford", ["timid"])
	_protect(w3, "homestead", "brackenford", 5)
	Pacts._place_day(w3, defs, "brackenford", false)
	if Pacts.all(w3).is_empty():
		return "a light pact with a strong protector stands"
	return _problems(w)


func poached_with_better_terms() -> String:
	var w := _world()
	_head(w, "brackenford", ["timid"])
	_head(w, "eastmere", ["steady"])
	_strong_home(w, 10)
	var old := Pacts.make(w, defs, "protection", "eastmere", "brackenford", 25, false, "offered")
	old["standing"] = -10
	_go(w, {"type": "pact", "do": "offer", "to": "brackenford", "tithe": 5})
	var ans := _last(w, "pact_answered")
	if int(ans.data.yes) != 1:
		return "a stronger protector with better terms poaches them: %s" % [ans]
	if Pacts.protector_of(w, "brackenford") != "homestead":
		return "home protects them now: %s" % [Pacts.all(w)]
	var e := _last(w, "pact_ended")
	if String(e.data.why) != "poached" or String(e.data.a) != "eastmere":
		return "the old pact ended, poached: %s" % [e]
	if String(Pacts.all(w)[0].how) != "poached":
		return "how: poached"
	# worse terms from a weaker one: they keep faith
	var w2 := _world()
	_head(w2, "brackenford", ["timid"])
	_head(w2, "eastmere", ["steady"], 6)
	var o2 := Pacts.make(w2, defs, "protection", "eastmere", "brackenford", 10, false, "offered")
	o2["standing"] = 30
	_go(w2, {"type": "pact", "do": "offer", "to": "brackenford", "tithe": 20})
	if Pacts.protector_of(w2, "brackenford") != "eastmere":
		return "worse terms from the weaker: they keep faith"
	return _problems(w)


func a_save_mid_pact_goes_on_exactly() -> String:
	var w := _world()
	_head(w, "eastmere", ["steady"], 1)
	_give(w, _store(w, "eastmere").storage, "stone", 30)
	var p := _protect(w, "homestead", "eastmere", 15)
	_head(w, "brackenford", ["caring"])
	Pacts.make(w, defs, "alliance", "homestead", "brackenford", 0, false, "allied")
	w.time = int(p.next_due) - Clock.HOUR
	w.time -= w.time % Clock.HOUR
	Sim.run(w, defs, 2 * Clock.HOUR)
	if not p.has("run"):
		return "a tithe on the road: %s" % [p]
	var d := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if d.world == null:
		return str(d.error)
	var w2: World = d.world
	w2._defs = defs
	w2.checks = true
	if _json(w) != _json(w2):
		return "the save round-trips exactly mid-pact"
	if Pacts.all(w2).size() != 2 or Pacts.protector_of(w2, "eastmere") != "homestead" or not w2.entities[int(Pacts.all(w2)[0].run)].ai.has("tithe"):
		return "the pacts and the carrier are in the save"
	for wx in [w, w2]:
		for i in 30:
			Sim.run(wx, defs, Clock.HOUR)
			_keep_well(wx)
	if _json(w) != _json(w2):
		return "the loaded world goes on exactly as the one that wasn't saved"
	return _problems(w2)


func the_players_world_loads_and_goes_on() -> String:
	if playtest == "":
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read %s" % playtest
	var d := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if d.world == null:
		return str(d.error)
	var w: World = d.world
	w._defs = defs
	var already := {}
	for p in Invariants.check(w, defs):
		already[String(p)] = true
	if not Pacts.all(w).is_empty():
		return "an old world has no pacts"
	var before := _json(w)
	if _json(Codec.from_dict(JSON.parse_string(before), defs).world) != before:
		return "the old world round-trips"
	var home := Places.home_id(w, w.pc_entity())
	if not Pacts.player_heads(w, defs, home):
		return "the player heads their village in their world"
	var best := ""
	for pl in w.map.places:
		var pid := String(pl.id)
		if pid != home and Pacts._lived(w, pid) and (best == "" or Pacts._dist(w, home, pid) < Pacts._dist(w, home, best)):
			best = pid
	if _go(w, {"type": "pact", "do": "offer", "to": best, "tithe": 10}) != "":
		return "an offer can be made in the old world"
	print("  (%s answers: %s)" % [best, _last(w, "pact_answered").data])
	if Pacts.all(w).is_empty():
		Pacts.make(w, defs, "protection", home, best, 10, false, "offered")
	Pacts.all(w)[0]["next_due"] = w.time + Clock.HOUR
	for i in 30:
		Sim.run(w, defs, Clock.HOUR)
		_keep_well(w)
	if _last(w, "tithe_sent").is_empty() and _last(w, "tithe_paid").is_empty():
		return "a week's tithe goes in the old world"
	var fresh := []
	for p in Invariants.check(w, defs):
		if not already.has(String(p)):
			fresh.append(p)
	return "" if fresh.is_empty() else "invariants: %s" % [fresh]


func the_words_for_it() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var evs := [
		{"t": 0, "kind": "pact_made", "who": [pc.id], "data": {"pact": 1, "kind": "protection", "a": "homestead", "b": "brackenford", "tithe": 10, "coerced": 0, "how": "offered"}},
		{"t": 0, "kind": "pact_made", "who": [pc.id], "data": {"pact": 1, "kind": "alliance", "a": "homestead", "b": "brackenford", "tithe": 0, "coerced": 0, "how": "allied"}},
		{"t": 0, "kind": "pact_made", "who": [pc.id], "data": {"pact": 1, "kind": "protection", "a": "homestead", "b": "brackenford", "tithe": 15, "coerced": 1, "how": "demanded"}},
		{"t": 0, "kind": "pact_answered", "who": [pc.id, 2], "data": {"do": "offer", "yes": 0, "why": "too proud", "from": "homestead", "to": "brackenford", "tithe": 10}},
		{"t": 0, "kind": "pact_ended", "who": [pc.id], "data": {"pact": 1, "kind": "protection", "a": "homestead", "b": "brackenford", "why": "revolt", "by": "brackenford", "tithe": 10}},
		{"t": 0, "kind": "pact_ended", "who": [pc.id], "data": {"pact": 1, "kind": "protection", "a": "homestead", "b": "brackenford", "why": "poached", "by": "brackenford", "tithe": 10}},
		{"t": 0, "kind": "word_broken", "who": [pc.id], "data": {"pact": 1, "by": "homestead", "to": "brackenford", "why": "defend", "n": 1}},
		{"t": 0, "kind": "word_kept", "who": [pc.id], "data": {"pact": 1, "by": "homestead", "to": "brackenford", "kind": "protection"}},
		{"t": 0, "kind": "tithe_sent", "who": [pc.id], "data": {"pact": 1, "from": "brackenford", "to": "homestead", "worth": 20}},
		{"t": 0, "kind": "tithe_paid", "who": [pc.id], "data": {"pact": 1, "from": "brackenford", "to": "homestead", "worth": 20, "items": {"stone": 4}, "tithe": 10}},
		{"t": 0, "kind": "tithe_missed", "who": [pc.id], "data": {"pact": 1, "from": "brackenford", "to": "homestead", "why": "withheld"}},
		{"t": 0, "kind": "grateful", "who": [], "data": {"place": "brackenford", "to": "homestead"}},
	]
	for ev in evs:
		var s: String = EventText.sentence(ev, w, defs)
		if s == "" or s.contains("Someone did") or s.begins_with("Something") or s.contains("%s") or s.contains("%d"):
			return "%s has words: %s" % [ev.kind, s]
	return ""
