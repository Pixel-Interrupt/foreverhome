extends SceneTree
## 0.50: trouble that keeps pace, and grudges (sim/systems/trouble.gd, story.gd, grudges.gd).
## Every place draws its own trouble by what it has, with no ceiling; bands are sized by the
## place's fighters and greed; each place's head answers (the player only at a place they head);
## a raid nobody sees is settled by the numbers (guards, walls, wards, neighbours) with losses
## on both sides; a watch turns thieves back; stout stores keep some; grudges form, are acted
## on and end; a band beaten off comes back stronger; a save mid-trouble goes on exactly.
## tests/test_raids050.py runs it (`--slow` adds a ten-year skip). Prints PASS/FAIL per scenario,
## then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Story := preload("res://sim/systems/story.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Grudges := preload("res://sim/systems/grudges.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Threat := preload("res://sim/systems/threat.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Social := preload("res://sim/systems/social.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Codec := preload("res://sim/save/codec.gd")
const Entity := preload("res://sim/state/entity.gd")
const EventText := preload("res://view/event_text.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	Raids.always_dare = true   # (0.84 folk: these are the raid's mechanics; how often the desperate dare is check_folk084's)
	var names := ["trouble_grows_with_what_a_place_has", "bands_are_sized_by_fighters_and_greed", "the_head_answers",
			"a_village_answers_for_itself", "a_clash_goes_by_the_numbers", "a_watch_turns_thieves_back", "stout_stores_keep_some",
			"a_raid_away_is_fought", "grudges_form_and_end", "making_peace", "a_band_beaten_off_comes_back",
			"a_village_under_attack_sends_for_help", "a_palisade_is_wanted_when_warned", "a_save_mid_trouble_goes_on_exactly",
			"the_words_for_it", "a_beaten_band_goes_home_awake", "a_looter_is_fought_not_chased"]
	if Args.parse().has("slow"):
		names.append("ten_years_skipped_bring_trouble_and_living_villages")
	var only := String(Args.parse().get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"founds": true})
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	var Tiers = load("res://sim/systems/tiers.gd")
	Tiers.update(w, defs)   # (everyone in their tier, as after the first minute)
	return w


func _give_store(w: World, place: String, item: String, qty: int) -> void:
	var st = Places.stores(w, defs, Places.area(w, place))[0]
	Inventory.add(st.storage, item, qty)
	w.ledger_change(item, qty)
	Prosperity._memo = {}


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _run(w: World, hours: int, until := Callable()) -> bool:
	var pc := w.pc_entity()
	for h in hours:
		Sim.run(w, defs, Clock.HOUR)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		pc.health = 100.0
		pc.hp = pc.hp_max
		if until.is_valid() and until.call():
			return true
	return false


## A grown stranger at a place (its newest member: never its head).
func _settler(w: World, place: String, nm: String, weapon := "") -> Entity:
	var e: Entity = Chronicle._new_adult(w, defs, nm, w.time - 25 * Clock.year_seconds(defs.config.calendar), place)
	if place != Places.home_id(w, w.pc_entity()):
		e.tier = 2   # (away from the player, as Tiers would have them by the next minute)
		e.action = null
	if weapon != "":
		Inventory.add(e.inventory, weapon, 1)
		w.ledger_change(weapon, 1)
	return e


# --- the rules --------------------------------------------------------------------------------

func trouble_grows_with_what_a_place_has() -> String:
	var w := _world()
	var a: Array = []
	for k in [0, 500, 4000, 32000, 256000]:
		a.append(Trouble.accrual(w, defs, "brackenford", {"known": k}))
	for i in range(1, a.size()):
		if not a[i] > a[i - 1]:
			return "more known to be there should mean more trouble, every step (%s)" % [a]
	if a[4] < a[2] * 4.0:
		return "no ceiling: sixty-four times the goods should draw far more (%s)" % [a]
	var few: float = Trouble.accrual(w, defs, "eastmere", {"known": 4000})
	for i in 12:
		_settler(w, "eastmere", "Settler %d" % i)
	var many: float = Trouble.accrual(w, defs, "eastmere", {"known": 4000})
	if not many > few:
		return "more people should draw more (%.3f vs %.3f)" % [many, few]
	var s := {}
	Trouble.note_day(w, defs, "brackenford", s)
	var g0: int = int(s.known)
	_give_store(w, "brackenford", "coin", 2000)
	Trouble.note_day(w, defs, "brackenford", s)
	if not (int(s.known) > g0 and int(s.known) < g0 + 2000):
		return "word of new wealth should spread over days, not at once (%d -> %d)" % [g0, int(s.known)]
	print("  (accrual by known goods 0..256000: %s)" % [a.map(func(x): return snappedf(x, 0.01))])
	return ""


func bands_are_sized_by_fighters_and_greed() -> String:
	var w := _world()
	var least: int = int(defs.config.trouble.band.least)
	var n0 := Trouble.band_size(w, defs, "eastmere")
	if n0 < least:
		return "never fewer than %d (%d)" % [least, n0]
	for i in 14:
		_settler(w, "eastmere", "Spear %d" % i, "spear")
	var n1 := Trouble.band_size(w, defs, "eastmere")
	if not n1 > n0 + 3:
		return "a village with many more armed fighters should meet a much bigger band (%d -> %d)" % [n0, n1]
	_give_store(w, "eastmere", "coin", 20000)
	var n2 := Trouble.band_size(w, defs, "eastmere")
	if not n2 > n1:
		return "a richer village (per head) should meet a bigger band (%d -> %d)" % [n1, n2]
	if n2 > int(defs.config.trouble.band.most):
		return "never more than band.most"
	if not Trouble.spears_against(w, defs, "eastmere"):
		return "a village armed with spears is come against with spears"
	print("  (Eastmere: %d, with 14 spears %d, and rich %d)" % [n0, n1, n2])
	return ""


func the_head_answers() -> String:
	var w := _world()
	var d = Trouble.decider(w, defs, "homestead")
	if d == null or d.id != w.pc:
		return "the player, there from the first, heads the homestead (%s)" % [d.name if d != null else "nobody"]
	var b = Trouble.decider(w, defs, "brackenford")
	if b == null or b.name != "Orrin":
		return "Brackenford's head should be the first settled there (%s)" % [b.name if b != null else "nobody"]
	var n := _settler(w, "brackenford", "Newcomer")
	if Trouble.decider(w, defs, "brackenford") != b:
		return "a newcomer doesn't head a village"
	# A head everyone dislikes, and one well thought of: the head changes.
	var c := _settler(w, "brackenford", "Respected")
	for o in Places.members(w, "brackenford"):
		if o != b:
			w.opinions[Vector2i(o.id, b.id)] = -40.0
		if o != c:
			w.opinions[Vector2i(o.id, c.id)] = 40.0
	var now = Trouble.decider(w, defs, "brackenford")
	if now != c or _events(w, "new_head").is_empty():
		return "a despised head gives way to one far better thought of (%s)" % [now.name if now != null else "nobody"]
	if Trouble.player_decides(w, defs, "brackenford"):
		return "the player doesn't answer for a village they don't head"
	return ""


## Brackenford (far from the player at the homestead) meets a greedy band of its own: told of,
## not seen; its head answers by their lights; the night's raid is fought out by the numbers.
func a_village_answers_for_itself() -> String:
	var outcomes := {}
	for seed in [3, 5, 8]:
		var w := _world(seed)
		_give_store(w, "brackenford", "coin", 800)
		_give_store(w, "brackenford", "dried_meat", 150)
		w.time += 25 * Clock.DAY
		var s := Story.state(w, "brackenford")
		if s.is_empty():
			return "Brackenford should keep its own storyteller state"
		s.b = 3000
		if not "greedy" in Story.candidates(w, defs, "brackenford"):
			return "a well-stocked village should be worth a greedy band (%s)" % [Story.candidates(w, defs, "brackenford")]
		if not Story.fire(w, defs, "greedy", "brackenford"):
			return "the band should come for Brackenford"
		var on: Dictionary = Story._active(w, "brackenford", ["greedy"])[0]
		if not bool(on.get("told", false)) or on.has("g"):
			return "a band at a village out of the player's sight is told of, not made (%s)" % [on]
		if w.pc_entity().ai.has("petition"):
			return "the player doesn't get Brackenford's petition"
		_run(w, 48, func(): return Story._active(w, "brackenford", ["greedy"]).is_empty())
		var decided := _events(w, "decided")
		if decided.is_empty() or String(decided[0].data.place) != "brackenford":
			return "Brackenford's head should decide (%s)" % [decided]
		var choice := String(decided[0].data.choice)
		var paid := _events(w, "paid_off")
		if choice == "pay" and (paid.is_empty() or int(paid[0].data.worth) <= 0):
			return "a decision to pay should pay out of the stores (%s)" % [paid]
		# (0.84 folk: or the head went out to them by day first, Sally.away: with villagers cooking their
		# meals, seed 3's Brackenford now sallies, and the band's raid is over before night)
		var sallied := not _events(w, "sally_over").is_empty()
		if choice == "refuse" and _events(w, "clash").is_empty() and not sallied:
			return "a refusal should end in a clash at night (or a sally)"
		if choice == "refuse" and not sallied and not bool(_events(w, "clash")[0].data.held) and _events(w, "raided").is_empty():
			return "a clash lost should be a raid"
		outcomes[choice] = int(outcomes.get(choice, 0)) + 1
		var msg := _problems(w)
		if msg != "":
			return msg
	print("  (three villages' answers: %s)" % [outcomes])
	return ""


func a_clash_goes_by_the_numbers() -> String:
	var strength := {}
	var held := 0
	var dead := {"def": 0, "raid": 0}
	for setup in ["plain", "palisade", "watch", "warned"]:
		var w := _world(100)
		for i in 6:
			_settler(w, "eastmere", "Guard %d" % i, "spear")
		if setup == "palisade":
			var area := Places.area(w, "eastmere")
			for k in 2:
				w.add_structure(defs, "palisade", Vector2i(area.position.x + 1 + k * 4, area.position.y + 1))
		if setup == "watch":
			Trouble.set_watch(w, defs, "eastmere")
			w.time = (Clock.day(w.time) * Clock.DAY) + int(defs.config.trouble.watch.from_hour) * Clock.HOUR
			Trouble.hour(w, defs)
		strength[setup] = snappedf(Trouble.night_strength(w, defs, "eastmere", setup == "warned"), 0.01)
	if not (strength.palisade > strength.plain and strength.watch > strength.plain and strength.warned > strength.plain):
		return "walls, a watch and warning should each make a place stronger at night (%s)" % [strength]
	for seed in 16:
		var w := _world(100 + seed)
		for i in 6:
			_settler(w, "eastmere", "Guard %d" % i, "spear")
		var rows := []
		for i in 8:
			rows.append({"worth": Trouble.RAIDER_WORTH, "e": null})
		var r := Trouble.clash(w, defs, "eastmere", rows, {"by": "the test band", "warned": true})
		if bool(r.held):
			held += 1
		dead.def += r.def_dead.size()
		dead.raid += int(r.raid_dead)
	print("  (Eastmere with 6 more spears at night: %s; 8 raiders on a warned Eastmere, 16 nights: held %d, dead %s)" % [strength, held, dead])
	if dead.def == 0 or dead.raid == 0:
		return "people should die on both sides (%s)" % [dead]
	if held == 0 or held == 16:
		return "an even-ish fight should go either way (%d of 16 held)" % held
	var w2 := _world(1)
	# 0.72 (sliding age penalty): Maud, 61, counts now (for less), so the hermitage is emptied of her
	# to stand for a home with nobody to hold it
	for m in Places.members(w2, "hermitage"):
		m.alive = false
	var none := Trouble.clash(w2, defs, "hermitage", [{"worth": 1.0, "e": null}], {})
	if bool(none.held):
		return "nobody at home holds nothing"
	return ""


func a_watch_turns_thieves_back() -> String:
	var foiled := 0
	var robbed := 0
	for seed in 10:
		var w := _world(200 + seed)
		# 0.85: a thief weighs the odds, and a watch makes Brackenford the harder target: this is the
		# watch's catching, so Brackenford is the only food to be had
		for p in w.map.places:
			if String(p.id) == "brackenford":
				continue
			for sto in Places.stores(w, defs, Places.area(w, String(p.id))):
				for stack in sto.storage.duplicate():
					if float(defs.get_def("items", stack.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
						Inventory.take(sto.storage, stack.item, int(stack.qty))
						w.ledger_change(stack.item, -int(stack.qty))
		_give_store(w, "brackenford", "dried_meat", 60)
		Trouble.set_watch(w, defs, "brackenford")
		var thief := _settler(w, "eastmere", "Hungry")
		thief.t2["hungry_days"] = 5
		for st in thief.inventory.duplicate():
			if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				Inventory.take(thief.inventory, st.item, 999)
				w.ledger_change(st.item, -int(st.qty))
		var t := Raids.target_for(w, defs, thief)
		if t.is_empty() or String(t.place) != "brackenford":
			continue
		w.skipping = true
		Raids.day(w, defs, {"id": "eastmere"}, [thief])
		w.skipping = false
		if not _events(w, "raid_foiled").is_empty():
			foiled += 1
		elif not _events(w, "raided").is_empty():
			robbed += 1
	print("  (a watch kept: %d turned back, %d robbed)" % [foiled, robbed])
	if foiled < robbed or foiled == 0:
		return "a watch should turn most thieves back (%d vs %d)" % [foiled, robbed]
	return ""


func stout_stores_keep_some() -> String:
	var hut := Trouble.kept_share(defs, {"type": "hut"})
	var stone := Trouble.kept_share(defs, {"type": "stone_storehouse"}) if defs.has("structures", "stone_storehouse") else 0.0
	var pile := Trouble.kept_share(defs, {"type": "pile"})
	if not (stone > hut and hut >= pile and pile == 0.0):
		return "a stone store keeps more than a hut, a pile nothing (%.2f, %.2f, %.2f)" % [stone, hut, pile]
	var w := _world()
	var st = Places.stores(w, defs, Places.area(w, "brackenford"))[0]
	var keep := Trouble.kept_share(defs, st)
	_give_store(w, "brackenford", "dried_meat", 100)
	var had := Inventory.count(st.storage, "dried_meat")
	var got := Trouble.plunder(w, defs, "brackenford", 1e9, null)
	var left := Inventory.count(st.storage, "dried_meat")
	if keep > 0.0 and left < ceili(had * keep) - 1:
		return "the store should keep its share (%d of %d, %.2f)" % [left, had, keep]
	if got.is_empty():
		return "raiders should still carry off the rest"
	return _problems(w)


## A hungry band's bold raid on a village away from the player meets its people (Raids.hour_away).
func a_raid_away_is_fought() -> String:
	var clashes := 0
	for seed in 3:
		var w := _world(300 + seed)
		_give_store(w, "eastmere", "dried_meat", 80)
		for i in 3:
			_settler(w, "eastmere", "Spear %d" % i, "spear")
		var party := []
		for i in 4:
			var e := Story._stranger(w, defs, "Raider %d" % i, w.time - 25 * Clock.year_seconds(defs.config.calendar), Vector2i(330, 130), "", true)
			party.append(e)
		var store = Places.fullest_store(w, defs, Places.area(w, "eastmere"))
		for e in party:
			e.pos = Places.beside(w, defs, store, Vector2i(330, 130))
			Raids.start(w, defs, e, {"place": "eastmere", "store": store}, true)
		for e in party:
			if e.alive:
				Raids.hour_away(w, defs, e)
		var cl := _events(w, "clash")
		if cl.size() != 1:
			return "one clash for the whole band, not one each (%d)" % cl.size()
		clashes += 1
		var held: bool = bool(cl[0].data.held)
		var raided := not _events(w, "raided").is_empty()
		if held and raided:
			return "a band beaten off takes nothing"
		var msg := _problems(w)
		if msg != "":
			return msg
	return "" if clashes == 3 else "every raid should be fought"


func grudges_form_and_end() -> String:
	var w := _world()
	var hale = Places.map_person(w, "Hale", "homestead")
	var tamsin = Places.map_person(w, "Tamsin", "homestead")
	var killer := _settler(w, "eastmere", "Killer", "spear")
	Social.form(w, "partner", hale.id, tamsin.id)
	tamsin.hp = 0
	tamsin.attributes["strength"] = 1
	var Combat = load("res://sim/systems/combat.gd")
	Combat._kill(w, defs, killer, tamsin)
	var g := Grudges.between(w, hale.id, killer.id)
	if g.is_empty() or Grudges.heat(g) < 50.0:
		return "the partner of the slain should hold it against the killer (%s)" % [g]
	Grudges.day(w, defs)
	if Social.opinion(w, hale.id, killer.id) > -Grudges.heat(g) / 2.0 + 0.01:
		return "a hot grudge holds regard down"
	var h0 := Grudges.heat(g)
	Grudges.day(w, defs)
	if not Grudges.heat(g) < h0:
		return "a grudge cools by the day"
	# Humbled by the one they hold it against: a beaten holder lets some of it go.
	Grudges.on_subdued(w, defs, killer, hale)
	if not w.bonds.has(g) and Grudges.heat(g) > 0.0:
		pass
	if w.bonds.has(g) and Grudges.heat(g) >= h0 - 10.0:
		return "a holder humbled by the target should cool"
	# The killer killed: the holder's grudge goes with them.
	g = Grudges.between(w, hale.id, killer.id)
	if g.is_empty():
		Grudges.hold(w, defs, hale, killer, "kin", 80.0)
		g = Grudges.between(w, hale.id, killer.id)
	killer.alive = false
	Grudges.day(w, defs)
	if w.bonds.has(g):
		return "a grudge against the dead ends"
	# A thief caught: the thief holds it against whoever caught them; the robbed head against the thief.
	var thief := _settler(w, "eastmere", "Thief")
	var orrin = Places.map_person(w, "Orrin", "brackenford")
	var bree = Places.map_person(w, "Bree", "brackenford")
	Grudges.on_caught(w, defs, thief, bree, "brackenford")
	if Grudges.between(w, thief.id, bree.id).is_empty() or Grudges.between(w, orrin.id, thief.id).is_empty():
		return "a caught thief and the robbed head should each hold one"
	# Cooling to nothing.
	var gb := Grudges.between(w, thief.id, bree.id)
	gb.state["h"] = 50
	Grudges.day(w, defs)
	if w.bonds.has(gb):
		return "a grudge cooled to nothing ends"
	var ended := _events(w, "bond_ended").filter(func(ev): return String(ev.data.type) == "grudge")
	if ended.is_empty():
		return "endings should be recorded"
	return _problems(w)


func making_peace() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var bree = Places.map_person(w, "Bree", "brackenford")
	Grudges.hold(w, defs, bree, pc, "robbed", 60.0)
	var opts := []
	for o in Load.requests().options(w, defs, pc, bree):
		opts.append(String(o[0]))
	if not "make_peace" in opts:
		return "the Talk sheet should offer to make it right (%s)" % [opts]
	var why := Grudges.peace_refusal(w, defs, pc, bree)
	if why != "" and not why.contains("haven't"):
		return "an unexpected refusal: " + why
	Inventory.add(pc.inventory, "coin", 400)
	w.ledger_change("coin", 400)
	pc.pos = bree.pos + Vector2i(1, 0)
	var tries := 0
	while not Grudges.between(w, bree.id, pc.id).is_empty() and tries < 8:
		bree.ai.erase("peace_asked")
		Grudges.make_peace(w, defs, pc, bree)
		tries += 1
	if not Grudges.between(w, bree.id, pc.id).is_empty():
		return "peace should be made in the end"
	if Inventory.count(bree.inventory, "coin") <= 0:
		return "the price should be in their hands"
	return _problems(w)


class Load:
	static func requests():
		return load("res://sim/systems/requests.gd")


func a_band_beaten_off_comes_back() -> String:
	var w := _world(21)
	for i in 8:
		_settler(w, "eastmere", "Spear %d" % i, "spear")
	_give_store(w, "eastmere", "coin", 600)
	w.time += 25 * Clock.DAY
	var s := Story.state(w, "eastmere")
	var on := {"id": 99, "k": "greedy", "told": 1, "n": 7, "since": w.time, "stage": "leaving", "want": 50, "place": "eastmere",
			"nm": "the test band", "lead_name": "Grimbald", "raid_at": w.time, "took": 0, "alive": 3}
	s.on.append(on)
	Story._told_end(w, defs, "eastmere", on)
	if s.get("foes", []).is_empty():
		return "a band beaten off with men lost should leave as a foe"
	var f: Dictionary = s.foes[0]
	if int(f.n) != 3 or String(f.lead) != "Grimbald" or float(f.h) / 100.0 < float(defs.config.trouble.grudge.return_at):
		return "the foe should be the survivors under their leader, hot enough to come back (%s)" % [f]
	var n0: int = int(f.n)
	while w.time < int(f.back):
		w.time += Clock.DAY
		Grudges.foes_day(w, defs, "eastmere", s)
	if not int(f.n) > n0:
		return "a foe gathers men over the days (%d -> %d)" % [n0, int(f.n)]
	s.b = 3000
	s.quiet = 0
	if not "revenge" in Story.candidates(w, defs, "eastmere"):
		return "a hot foe, rested, should come back (%s, %s)" % [Story.candidates(w, defs, "eastmere"), f]
	if not Story.fire(w, defs, "revenge", "eastmere"):
		return "the revenge should come"
	var back: Dictionary = Story._active(w, "eastmere", ["revenge"])[0]
	var ln := String(back.get("lead_name", w.entities[int(back.lead)].name if back.has("lead") and w.entities.has(int(back.lead)) else ""))
	if int(back.n) != int(f.n) or ln != "Grimbald":
		return "they come back as many as they are, under the same leader (%s)" % [back]
	# Paid: it's over.
	var p := {"kind": "revenge", "on": int(back.id), "want": int(back.want), "n": int(back.n), "place": "eastmere"}
	Story.answered(w, defs, p, "pay")
	if not s.get("foes", []).is_empty():
		return "a blood price paid ends the grudge"
	if _events(w, "grudge_ended").is_empty():
		return "its end should be recorded"
	return _problems(w)


func a_village_under_attack_sends_for_help() -> String:
	var w := _world(4)
	_give_store(w, "brackenford", "coin", 800)
	w.time += 25 * Clock.DAY
	Story.state(w, "brackenford").b = 3000
	Story.fire(w, defs, "greedy", "brackenford")
	var pe = Trouble.place_entity(w, "brackenford")
	if not pe.ai.has("trouble") or String(pe.ai.trouble.k) != "band":
		return "a village with a band camped against it is marked (ai.trouble) for whoever asks help"
	if _events(w, "help_asked").is_empty():
		return "it should send for help"
	# Neighbours who think well of it send fighters.
	var hd = Trouble.decider(w, defs, "homestead")
	var bd = Trouble.decider(w, defs, "brackenford")
	for e in Places.members(w, "eastmere"):
		w.opinions[Vector2i(Trouble.decider(w, defs, "eastmere").id, bd.id)] = 50.0
	for i in 4:
		_settler(w, "eastmere", "Friend %d" % i, "spear")
	var r := Trouble.clash(w, defs, "brackenford", [{"worth": 3.0, "e": null}], {})
	if int(r.help) <= 0 or _events(w, "help_sent").is_empty():
		return "a neighbour that thinks well of it should send help (%s)" % [r]
	return _problems(w)


func a_palisade_is_wanted_when_warned() -> String:
	var w := _world()
	var B = load("res://sim/systems/buildings.gd")
	var people := Places.members(w, "brackenford")
	var want: Dictionary = B.want(w, defs, "brackenford", Places.area(w, "brackenford"), people, true)
	if String(want.get("type", "")) != "palisade":
		return "a household warned of a band wants a palisade (%s)" % [want]
	var calm: Dictionary = B.want(w, defs, "brackenford", Places.area(w, "brackenford"), people, false)
	if String(calm.get("type", "")) == "palisade":
		return "not when nothing threatens"
	if Trouble.walls(w, defs, "brackenford") != 0.0:
		return "no walls yet"
	var area := Places.area(w, "brackenford")
	for k in 5:
		w.add_structure(defs, "palisade", Vector2i(area.position.x + 1 + k * 4, area.position.y + 1))
	if Trouble.walls(w, defs, "brackenford") > float(defs.config.trouble.clash.wall_most) + 0.001:
		return "walls count for no more than wall_most"
	if Trouble.deterrence(w, defs, "brackenford") <= 0.0:
		return "walls deter"
	return ""


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func a_save_mid_trouble_goes_on_exactly() -> String:
	var w := _world(9)
	_give_store(w, "brackenford", "coin", 800)
	_give_store(w, "eastmere", "coin", 600)
	w.time += 25 * Clock.DAY
	Story.state(w, "brackenford").b = 3000
	Story.fire(w, defs, "greedy", "brackenford")
	Grudges.hold(w, defs, Places.map_person(w, "Bree", "brackenford"), w.pc_entity(), "robbed", 70.0)
	Story.state(w, "eastmere")["foes"] = [{"id": 50, "nm": "the old band", "lead": "Ulf", "folk": "", "far": -1, "n": 3, "r": 40, "h": 6000,
			"why": "greedy", "at": -1, "t": w.time, "back": w.time + Clock.DAY}]
	_run(w, 6)
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	if _json(w) != _json(w2):
		return "the save should round-trip exactly"
	_run(w, 40)
	_run(w2, 40)
	if _json(w) != _json(w2):
		return "the loaded world should go on exactly"
	return _problems(w2)


func the_words_for_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var evs := [
		{"t": 0, "kind": "clash", "who": [], "data": {"place": "eastmere", "raiders": 8, "defenders": 6, "held": true, "def_dead": 1, "def_hurt": 2, "raid_dead": 3, "help": 2, "by": "Ulf's band"}},
		{"t": 0, "kind": "help_asked", "who": [], "data": {"place": "eastmere", "k": "band", "n": 8}},
		{"t": 0, "kind": "help_sent", "who": [pc.id], "data": {"place": "homestead", "to": "eastmere", "n": 2}},
		{"t": 0, "kind": "decided", "who": [pc.id], "data": {"place": "homestead", "kind": "greedy", "choice": "refuse", "nm": "Ulf"}},
		{"t": 0, "kind": "watch_kept", "who": [pc.id], "data": {"place": "homestead"}},
		{"t": 0, "kind": "grudge_formed", "who": [pc.id], "data": {"place": "homestead", "foe": true, "nm": "Ulf's band", "lead": "Ulf", "n": 3, "heat": 50}},
		{"t": 0, "kind": "grudge_ended", "who": [], "data": {"place": "homestead", "foe": true, "nm": "Ulf's band", "lead": "Ulf", "why": "slain"}},
		{"t": 0, "kind": "raided", "who": [], "data": {"place": "", "from": "eastmere", "taken": {"coin": 4}, "band": 6, "told": true, "nm": "Ulf's band"}},
		{"t": 0, "kind": "new_head", "who": [pc.id, pc.id], "data": {"place": "homestead"}},
	]
	for ev in evs:
		var t := EventText.sentence(ev, w, defs)
		if t.begins_with(ev.kind) or t.contains("%") or t.length() < 15:
			return "no words for %s: %s" % [ev.kind, t]
	var p := {"kind": "revenge", "nm": "Ulf", "n": 5, "want": 120, "place": "homestead", "on": -1}
	var said := Petitions.words(w, defs, p)
	if said.contains("%") or said.length() < 30:
		return "the revenge petition's words: " + said
	for o in Petitions.options(w, defs, p):
		if String(o.label) == "" or String(o.sub) == "":
			return "an option without words (%s)" % [o]
	var help := Help.text("trouble", defs)
	if help.contains("%d") or help.contains("%s") or not help.contains("Grudges") or not help.contains("blood price"):
		return "the help should have the topic, grudges and the blood price"
	return ""


## --slow: ten years skipped on a fresh world bring trouble to every village, and they live.
func ten_years_skipped_bring_trouble_and_living_villages() -> String:
	var w := _world(int(Args.parse().get("seed", 11)))   # (`--seed N` to try another world)
	Skip.begin(w, defs)
	var per := {}
	var t0 := Time.get_ticks_msec()
	Chronicle.run_days(w, defs, 10 * Clock.year_days(defs.config.calendar))
	for p in w.map.places:
		var s := Story.state(w, String(p.id))
		per[String(p.id)] = [Places.members(w, String(p.id)).size(), int(s.get("n", 0))]
	var told := _events(w, "raided").filter(func(ev): return bool(ev.data.get("told", false))).size()   # ("raided" is kept; "clash" goes with the purge)
	# 0.83.3: a band's raid that came to the stores, held off or not (each place's log: "raided",
	# "beaten", "turned_back"). Whether one of them got away with goods is the clash's draw: seed 11
	# on 0.83.3 brought 11 told raids and the villages held all 11, as 0.83.2 held all 13 on seed 7;
	# 0.83.3's seeds 5 and 7 and 0.83.2's 5 and 11 were robbed at least once.
	var came := 0
	var outcomes := {}   # (what came of each place's incidents and bands, as far as its log keeps)
	for p in w.map.places:
		for row in Story.state(w, String(p.id)).get("log", []):
			var o := String(row.get("o", ""))
			var k := "%s:%s" % [String(row.get("k", "")), o]
			outcomes[k] = int(outcomes.get(k, 0)) + 1
			if o.contains("raided") or o.contains("beaten") or o.contains("turned_back"):
				came += 1
	if told + came == 0:
		return "ten years should bring bands' raids (%s; outcomes %s)" % [per, outcomes]
	print("  (ten years in %.0f s: place -> [living, incidents and bands]: %s; bands' raids %d, %d of them robbed)" % [(Time.get_ticks_msec() - t0) / 1000.0, per, maxi(came, told), told])
	var lived := 0
	for k in per:
		if int(per[k][0]) > 0:
			lived += 1
	if lived < 2:
		return "villages should still be lived in (%s)" % [per]
	return _problems(w)


## 0.58 (the player's day-170 night: the Thornside band "had come for the stores at night but been
## beaten back... when I actually got there, the bandits were all asleep next to my granary";
## "if the raiders lose the clash they should fuck off, and if they don't fuck off we should chase
## them off"): a raider set out from their bed is awake; a clash lost turns the whole party for
## home at once; one still hanging about the village with someone of it awake near is chased off.
func a_beaten_band_goes_home_awake() -> String:
	var w := _world()
	var home := Places.home_id(w, w.pc_entity())
	var store: Variant = Raids.store_in(w, Places.area(w, home))
	if store == null:
		return "a store at home to raid"
	# Defenders who will hold: the household armed; two raiders with nothing.
	for o in Places.members(w, home):
		Inventory.add(o.inventory, "iron_spear", 1)
		w.ledger_change("iron_spear", 1)
		if o.id != w.pc:
			o.tier = 2   # (the clash is had away from the player: the household out of the bubble)
			o.action = null
	w.pc_entity().pos = Places.area(w, "brackenford").get_center()   # the player away, as the player was
	for nm in ["Ada", "Bran", "Cole"]:   # and three more of them, armed
		var d := _settler(w, home, nm, "iron_spear")
		d.tier = 2
		d.action = null
	var party := []
	for nm in ["Dickon", "Hob"]:
		var r := _settler(w, "brackenford", nm)
		r.attributes["strength"] = 5   # half-starved and bare-handed, as a band is
		r.hp = 2
		r.action = {"type": "sleep", "since": w.time - 3600}   # asleep at their camp when the band sets out
		Raids.start(w, defs, r, {"place": home, "store": store}, true)
		party.append(r)
	for r in party:
		if r.action != null and r.action.type == "sleep":
			return "%s sets out awake" % r.name
	if _events(w, "woke").filter(func(ev): return String(ev.data.get("reason", "")) == "raid").size() != 2:
		return "their waking is recorded"
	# The first reaches the store: the clash, the whole party in it.
	var first = party[0]
	first.pos = Vector2i(int(first.ai.raid.spot[0]), int(first.ai.raid.spot[1]))
	var took: bool = Raids._away_at_store(w, defs, first, first.ai.raid)
	var clash := _events(w, "clash")
	if clash.is_empty():
		return "the band meets the household"
	if not bool(clash[-1].data.held):
		return "armed and many, the household holds (the scenario wants a beaten band): %s" % [clash[-1].data]
	if took:
		return "beaten, the first takes nothing"
	var second = party[1]
	if second.alive and String(second.ai.raid.get("stage", "")) != "returning":
		return "beaten back, the rest of the party goes home at once, not on reaching the store: %s" % [second.ai.raid]
	# One hangs about the village in sight of the household: chased off.
	var lingering = second if second.alive else first
	if not lingering.alive:
		return ""   # (both fell: nobody left to chase)
	if not lingering.ai.has("raid"):
		Raids.start(w, defs, lingering, {"place": home, "store": store}, true)
		Raids._turn_back(w, lingering, lingering.ai.raid)
	var watcher = null
	for o in Places.members(w, home):
		if o.alive and o.id != w.pc:
			watcher = o
			break
	if watcher == null:
		return "someone at home to see them"
	lingering.tier = 1
	watcher.tier = 1
	lingering.pos = Vector2i(store.pos[0], store.pos[1]) + Vector2i(0, 2)
	watcher.pos = lingering.pos + Vector2i(2, 0)
	watcher.action = null
	Raids.act(w, defs, lingering)
	if _events(w, "chased_off").is_empty():
		return "a beaten raider in sight of the household is chased off"
	if String(lingering.stance.get("intent", "")) != "flee":
		return "chased, they run: %s" % [lingering.stance]
	return _problems(w)



## 0.70 (the player's day-312 raid: five of the Barrowdown band took the homestead's turnips
## mid-fight, were chased off and walked home with them; "should I just go kill them?"): a raider
## going off with the place's goods is a foe while in reach of it, not chased off; out of reach,
## let go; one who falls drops what they took where they fall.
func a_looter_is_fought_not_chased() -> String:
	var w := _world()
	var home := Places.home_id(w, w.pc_entity())
	var store: Variant = Raids.store_in(w, Places.area(w, home))
	if store == null:
		return "a store at home to raid"
	Inventory.add(store.storage, "turnip", 30)
	w.ledger_change("turnip", 30)
	var r := _settler(w, "brackenford", "Hob")
	r.tier = 1
	Raids.start(w, defs, r, {"place": home, "store": store}, true)
	r.pos = Vector2i(int(r.ai.raid.spot[0]), int(r.ai.raid.spot[1]))
	for o in Places.members(w, home):
		o.tier = 2   # (nobody near: they reach the store)
		o.pos = Places.area(w, "brackenford").get_center()
	Raids.act(w, defs, r)
	if _events(w, "raided").is_empty():
		return "the raider takes from the store"
	if String(r.ai.raid.get("stage", "")) != "returning" or (r.ai.raid.get("taken", {}) as Dictionary).is_empty():
		return "laden, they turn for home with what they took noted: %s" % [r.ai.raid]
	if not r.hostile or not Raids.laden(w, r):
		return "going off with the place's goods, still a foe"
	var watcher = Places.members(w, home)[0]
	watcher.tier = 1
	watcher.pos = r.pos + Vector2i(2, 0)
	watcher.action = null
	Raids.act(w, defs, r)
	if not _events(w, "chased_off").is_empty():
		return "a looter in sight is fought, not chased off"
	Raids.refresh_hostile(w)
	if not r.hostile:
		return "still in reach of the place, still a foe"
	# Out of reach of the place: let go.
	var far_pos: Vector2i = r.pos
	var area := Places.area(w, home).grow(Raids.CHASE_GROW)
	while area.has_point(far_pos):
		far_pos += Vector2i(1, 0)
	var back: Vector2i = r.pos
	r.pos = far_pos
	Raids.refresh_hostile(w)
	if r.hostile:
		return "out of reach of the place, the looter is let go"
	# Back in reach, and struck down: the goods go down where they fall.
	r.pos = back
	Raids.refresh_hostile(w)
	if not r.hostile:
		return "back in reach, a foe again"
	# Live: an armed housemate in sight goes for them (the household's own combat rules).
	var w2 := _world()
	var st2: Variant = Raids.store_in(w2, Places.area(w2, home))
	Inventory.add(st2.storage, "turnip", 30)
	w2.ledger_change("turnip", 30)
	var r2 := _settler(w2, "brackenford", "Hob")
	r2.tier = 1
	Raids.start(w2, defs, r2, {"place": home, "store": st2}, true)
	r2.pos = Vector2i(int(r2.ai.raid.spot[0]), int(r2.ai.raid.spot[1]))
	var guard = null
	for o in Places.members(w2, home):
		if guard == null and o.id != w2.pc:
			guard = o   # (a bold band presses on past those at home: they reach the store)
	if guard == null:
		return "a housemate to stand guard"
	Raids.act(w2, defs, r2)
	Inventory.add(guard.inventory, "iron_spear", 1)
	w2.ledger_change("iron_spear", 1)
	guard.pos = r2.pos + Vector2i(3, 0)
	guard.action = null
	Sim.run(w2, defs, 600)
	if _events(w2, "chased_off").size() > 0 or _events(w2, "attacked").filter(func(ev): return int(ev.data.get("target", -1)) == r2.id).is_empty():
		return "an armed housemate goes for a looter in sight, not chases them off: %s" % [w2.events.slice(-20).map(func(ev): return [ev.kind, ev.who])]
	if r2.alive or Inventory.count(st2.storage, "turnip") < 30:
		return "struck down, the looter's take goes back in the store: %s, %d" % [r2.alive, Inventory.count(st2.storage, "turnip")]
	var taken: Dictionary = (r.ai.raid.taken as Dictionary).duplicate()
	Needs.die(w, defs, r, "wounds")
	var pile = Commands.pile_at(w, defs, back)
	if pile == null:
		return "a fallen looter leaves a pile where they fell"
	for item in taken:
		if Inventory.count(pile.storage, String(item)) != int(taken[item]):
			return "the pile holds what they took: %s of %s" % [Inventory.count(pile.storage, String(item)), taken]
		if Inventory.count(r.inventory, String(item)) != 0:
			return "and the body none of it"
	return _problems(w)
