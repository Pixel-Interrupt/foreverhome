extends SceneTree
## 0.56: partners from far away (sim/systems/settling.gd). Playtest: "I partnered up with Brida the
## trader and she didn't stick around... I didn't have the option of asking her to stay at the
## homestead. Maybe that should be an option but make it more difficult for people who come from
## distant villages... Please also decide how to handle me having a partner that might never
## come back."
## tests/test_partner056.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Far := preload("res://sim/systems/far.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Settling := preload("res://sim/systems/settling.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const EventText := preload("res://view/event_text.gd")
const Help := preload("res://view/help.gd")

const PLAYTEST := "user://playtest/world3.json"

const Tiers := preload("res://sim/systems/tiers.gd")
var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["how_far_from_home", "a_trader_can_be_asked_to_stay", "the_chance_follows_the_world",
			"settling_in_well_or_badly", "a_partner_goes_home_and_comes_back", "apart_too_long_it_fades",
			"let_go_without_blame", "a_partner_elsewhere_calls", "villagers_do_the_same", "a_villager_and_a_trader",
			"the_words", "the_help", "playtest_brida", "a_partner_waits_at_home"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w.checks = true
	w._defs = defs
	Far.ensure(w, defs)
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


## A trader from far place `p` on the map, standing beside the player.
func _trader(w: World, p: Dictionary):
	p["people"] = maxi(6, int(p.get("people", 6)))
	w.far.trader = {}
	w.far.due = {}
	Far._arrive(w, defs, p)
	var tr = Far.trader(w)
	if tr == null:
		return null
	var pc := w.pc_entity()
	tr.pos = pc.pos + Vector2i(1, 0)
	tr.tier = 1
	tr.action = null
	return tr


func _partners(w: World, a, b, regard := 85.0) -> void:
	if Social.bonds_between(w, a.id, b.id, "friend").is_empty():
		Social.form(w, "friend", a.id, b.id)
	if Social.bonds_between(w, a.id, b.id, "partner").is_empty():
		Social.form(w, "partner", a.id, b.id)
	w.opinions[Vector2i(a.id, b.id)] = regard
	w.opinions[Vector2i(b.id, a.id)] = regard


## A free bed at the player's home (a hut put up beside it when there is none).
func _bed_at_home(w: World, e) -> bool:
	var area := Places.home_area(w, e)
	if Places.free_bed(w, defs, area).x >= 0:
		return true
	for y in range(area.position.y, area.end.y - 2):
		for x in range(area.position.x, area.end.x - 2):
			var ok := true
			for dy in 3:
				for dx in 3:
					var q := Vector2i(x + dx, y + dy)
					if not w.map.walkable(q) or w.structure_at(q) != null:
						ok = false
			if ok:
				w.add_structure(defs, "hut", Vector2i(x, y))
				return Places.free_bed(w, defs, area).x >= 0
	return false


func _ask(w: World, target, request := "move_in") -> String:
	var pc := w.pc_entity()
	pc.pos = target.pos + Vector2i(1, 0) if target.pos != null else pc.pos
	pc.action = null
	target.action = null
	return Commands.apply(w, defs, {"type": "ask", "of": target.id, "request": request})


func _last_reply(w: World) -> String:
	for i in range(w.events.size() - 1, -1, -1):
		if w.events[i].kind == "reply":
			return String(w.events[i].data.get("text", ""))
	return ""


func _days(w: World, n: int) -> void:
	for i in n:
		w.time += Clock.DAY
		Settling.day(w, defs)


# --- scenarios ------------------------------------------------------------------------------

func how_far_from_home() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var s_b := Settling.strangeness(w, defs, orrin, "homestead")
	var far_p: Dictionary = w.far.places[0]
	var tr = _trader(w, far_p)
	if tr == null:
		return "a trader came"
	var s_t := Settling.strangeness(w, defs, tr, "homestead")
	print("  Brackenford to the homestead: %.1f days, strangeness %.2f (regard %d); a trader from %s, %d days: %.2f (regard %d)" % [
			Settling.days_from(w, defs, orrin, "homestead"), s_b, roundi(Settling.regard_needed(w, defs, orrin, "homestead")),
			far_p.name, int(far_p.days), s_t, roundi(Settling.regard_needed(w, defs, tr, "homestead"))])
	if s_b != 0.0:
		return "Brackenford is country the homestead's neighbours know: 0, not %.2f" % s_b
	if s_t < 0.3 or s_t > 0.9:
		return "a trader's home days off is strange country: %.2f" % s_t
	# Continuous in the days: a further place is stranger.
	var last := -1.0
	for d in [1, 2, 4, 6, 10]:
		far_p["days"] = d
		var s := Settling.strangeness(w, defs, tr, "homestead")
		if s <= last:
			return "stranger the further: %d days %.2f after %.2f" % [d, s, last]
		last = s
	return _problems(w)


func a_trader_can_be_asked_to_stay() -> String:
	var w := _world(8)
	var pc := w.pc_entity()
	var p: Dictionary = w.far.places[0]
	var tr = _trader(w, p)
	if tr == null:
		return "a trader came"
	if not _bed_at_home(w, pc):
		return "a bed at home"
	_partners(w, pc, tr, 40.0)
	var rows: Array = Requests.options(w, defs, pc, tr).filter(func(o): return o[0] == "move_in")
	if rows.is_empty():
		return "a trader can be asked to stay"
	print("  the row: %s | %s" % [rows[0][1], rows[0][2]])
	if not String(rows[0][1]).contains("stay") or not String(rows[0][2]).contains("doesn't know these parts"):
		return "it says why it's harder: %s" % [rows[0]]
	w.opinions[Vector2i(tr.id, pc.id)] = 95.0
	var people_before := int(p.people)
	var said := ""
	for i in 40:
		tr.ai.erase("asked_move")
		said = _ask(w, tr)
		if Places.home_id(w, tr) == Places.home_id(w, pc):
			break
	print("  asked until yes: %s" % _last_reply(w))
	if Places.home_id(w, tr) != Places.home_id(w, pc):
		return "a partner thinking the world of you, with a bed free, stays in the end: %s" % said
	if tr.ai.has("trader") or not w.far.trader.is_empty() or not tr.persistent:
		return "the round is given up"
	if int(p.people) != people_before - 1 or String(tr.ai.get("from_far", "")) != String(p.name):
		return "their place has one fewer, and they are from it"
	if not tr.ai.has(Settling.KEY) or tr.bed == null:
		return "a bed, and settling in: %s" % [tr.ai.get(Settling.KEY)]
	var ev: Array = w.events.filter(func(e): return e.kind == "moved_in")
	if ev.is_empty() or String(ev[-1].data.get("far", "")) != String(p.name):
		return "said, with where from"
	# A new trader can come now.
	w.far.due = {"from": int(w.far.places[1].id), "at": w.time}
	Far.hour(w, defs)
	if Far.trader(w) == null or Far.trader(w) == tr:
		return "another trader can come once this one has stayed"
	return _problems(w)


## The yes is a continuous function of the world: nearer, more loved, a hungrier home, a bed
## and a full store here all make it likelier.
func the_chance_follows_the_world() -> String:
	var w := _world(9)
	var pc := w.pc_entity()
	var p: Dictionary = w.far.places[0]
	var tr = _trader(w, p)
	if tr == null:
		return "a trader came"
	_bed_at_home(w, pc)
	_partners(w, pc, tr, 85.0)
	var base := Settling.chance(w, defs, pc, tr)
	p["food"] = 0
	var hungry := Settling.chance(w, defs, pc, tr)
	p["food"] = int(p.people) * 30 * Far.UNIT
	var fed := Settling.chance(w, defs, pc, tr)
	for b in Social.bonds_between(w, pc.id, tr.id, "partner"):
		w.bonds.erase(b)
	w.touch_bonds()
	var friend := Settling.chance(w, defs, pc, tr)
	_partners(w, pc, tr, 85.0)
	w.opinions[Vector2i(tr.id, pc.id)] = 60.0
	var cooler := Settling.chance(w, defs, pc, tr)
	w.opinions[Vector2i(tr.id, pc.id)] = 85.0
	var days := int(p.days)
	p["days"] = 2
	var near := Settling.chance(w, defs, pc, tr)
	p["days"] = days
	print("  a partner at 85: %.2f; their home starving %.2f, well fed %.2f; a friend %.2f; at 60 %.2f; two days off %.2f" % [base, hungry, fed, friend, cooler, near])
	if not (hungry > fed and base > friend and base > cooler and near > base):
		return "likelier hungry at home, a partner, more loved, nearer"
	# A neighbour from Brackenford asked as before (no strangeness): honour and the pull of homes.
	var orrin = _who(w, "Orrin")
	w.opinions[Vector2i(orrin.id, pc.id)] = 100.0
	var o := Settling.chance(w, defs, pc, orrin)
	print("  Orrin of Brackenford at 100: %.2f (the honour chance alone %.2f)" % [o, Social.honour_chance(w, orrin.id, pc.id)])
	if o < 0.5:
		return "a neighbour who thinks the world of you is likely to come"
	return ""


## Homesick a while: kept company and well, nearly all stay; neglected, a real share go home.
func settling_in_well_or_badly() -> String:
	var w := _world(10)
	var pc := w.pc_entity()
	var p: Dictionary = w.far.places[0]
	var tr = _trader(w, p)
	if tr == null:
		return "a trader came"
	_bed_at_home(w, pc)
	_partners(w, pc, tr, 90.0)
	Settling.settle(w, defs, pc, tr)
	var st: Dictionary = tr.ai[Settling.KEY].duplicate(true)
	var period := int(ceil(Settling._f(defs, "settle_days") * float(st.s) / 1000.0))
	var home := Places.home_id(w, tr)
	var out := {}
	for kind in ["cared", "neglected"]:
		var left := 0
		var n := 200
		for i in n:
			tr.ai[Settling.KEY] = st.duplicate(true)
			tr.ai[Settling.KEY]["at"] = w.time
			for b in Social.bonds_of(w, tr.id, "home"):
				w.bonds.erase(b)
			Social.form(w, "home", tr.id, w.place_ids[home], {}, true)
			tr.ai.erase("trader")
			w.opinions[Vector2i(tr.id, pc.id)] = 90.0 if kind == "cared" else 50.0
			var t0 := w.time
			for d in period + 1:
				tr.needs["belonging"] = 85.0 if kind == "cared" else 25.0
				w.time += Clock.DAY
				Settling._settling_in(w, defs)
				if not tr.ai.has(Settling.KEY):
					break
			if tr.ai.has("trader"):
				left += 1
				if String(tr.ai.trader.stage) != "leaving":
					return "a far one who can't settle walks back to their gate"
			w.time = t0
		out[kind] = float(left) / n
	print("  homesick for %d days: of 200 kept company and well %.0f%% went home; of 200 neglected %.0f%%" % [period, out.cared * 100.0, out.neglected * 100.0])
	if out.cared > 0.12 or out.neglected < 0.2 or out.neglected <= out.cared:
		return "most stay when it goes well; a real share leave when it goes badly"
	# A neighbour from Brackenford has nothing to be homesick for.
	var orrin = _who(w, "Orrin")
	w.opinions[Vector2i(orrin.id, pc.id)] = 100.0
	Settling.settle(w, defs, pc, orrin)
	if orrin.ai.has(Settling.KEY):
		return "no settling in from a village they know"
	return ""


func a_partner_goes_home_and_comes_back() -> String:
	var w := _world(11)
	var pc := w.pc_entity()
	var p: Dictionary = w.far.places[0]
	var tr = _trader(w, p)
	if tr == null:
		return "a trader came"
	var id: int = tr.id
	var name: String = tr.name
	_partners(w, pc, tr, 80.0)
	tr.ai.trader.stage = "gone"
	Far._depart(w, defs, tr)
	var e = w.entities.get(id)
	if e == null or e.alive or not Settling.abroad(e):
		return "kept beyond the map, not forgotten"
	if Social.bonds_between(w, pc.id, id, "partner").is_empty():
		return "still partners"
	if w.events.filter(func(ev): return ev.kind == "partner_away").is_empty():
		return "the player is told she has gone home"
	if Settling.partner_away(w, pc) != e:
		return "the player's partner away"
	# 0.85 (more than one partner: "the player is free"): one away bars nobody else; Hale's own regard decides
	if String(Requests.partner_refusal(w, defs, pc, _who(w, "Hale"))).contains("still"):
		return "a partner away still bars a new one: %s" % Requests.partner_refusal(w, defs, pc, _who(w, "Hale"))
	# A reload: still away, not set down on the map.
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null:
		return "reload: %s" % [r]
	var w2: World = r.world
	var e2 = w2.entities.get(id)
	if e2 == null or e2.alive or e2.pos != null or not Settling.abroad(e2):
		return "after a reload still away"
	if Settling.trader_mult(w2, defs, w2.far.places[0]) <= 1.0:
		return "her place sends traders oftener"
	# Her place's next trader is her.
	w2.time += 5 * Clock.DAY
	w2.far.due = {"from": int(p.id), "at": w2.time}
	w2.far.places[0]["people"] = maxi(6, int(w2.far.places[0].people))
	Far.hour(w2, defs)
	var back = Far.trader(w2)
	if back == null or back.id != id or not back.alive or back.name != name:
		return "she comes back as her place's trader: %s" % [back.name if back != null else "nobody"]
	if w2.events.filter(func(ev): return ev.kind == "partner_back").is_empty():
		return "her coming back is said"
	if Settling.days_apart(w2, Social.bonds_between(w2, pc.id, id, "partner")[0]) != 0:
		return "the meeting counted"
	return _problems(w2)


func apart_too_long_it_fades() -> String:
	var w := _world(12)
	var pc := w.pc_entity()
	var tr = _trader(w, w.far.places[0])
	if tr == null:
		return "a trader came"
	var id: int = tr.id
	_partners(w, pc, tr, 80.0)
	tr.ai.trader.stage = "gone"
	Far._depart(w, defs, tr)
	var cool := int(Settling._f(defs, "cool_days"))
	var lapse := int(Settling._f(defs, "lapse_days"))
	_days(w, cool - 1)
	if not w.events.filter(func(ev): return ev.kind == "bond_cooling").is_empty():
		return "not cooling before %d days" % cool
	var before := Social.opinion(w, pc.id, id)
	_days(w, 3)
	var cooling: Array = w.events.filter(func(ev): return ev.kind == "bond_cooling")
	if cooling.size() != 1:
		return "told once that it cools: %d" % cooling.size()
	if Social.opinion(w, pc.id, id) >= before:
		return "regard cools"
	_days(w, lapse - cool - 2)
	var ended: Array = w.events.filter(func(ev): return ev.kind == "bond_ended" and String(ev.data.get("type", "")) == "partner")
	if ended.size() != 1 or String(ended[0].data.why) != "faded":
		return "after %d days apart it fades: %s" % [lapse, ended]
	print("  cooled from day %d, faded on day %d: \"%s\"" % [cool, lapse, EventText.sentence(ended[0], w, defs)])
	if Settling.partner_away(w, pc) != null or Requests.partner_refusal(w, defs, pc, _who(w, "Hale")).contains("still"):
		return "free to partner again"
	if not Social.bonds_of(w, id).is_empty() or w.opinions.has(Vector2i(pc.id, id)):
		return "the one beyond the map is let go by the map"
	return _problems(w)


func let_go_without_blame() -> String:
	var w := _world(13)
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_partners(w, pc, orrin, 70.0)
	var hale = _who(w, "Hale")
	if Commands.apply(w, defs, {"type": "end_partner", "of": hale.id}) == "":
		return "only a partner can be let go"
	var before := [Social.opinion(w, pc.id, orrin.id), Social.opinion(w, orrin.id, pc.id)]
	var why := Commands.apply(w, defs, {"type": "end_partner", "of": orrin.id})
	if why != "":
		return "a partner who lives elsewhere can be let go: %s" % why
	if not Social.bonds_between(w, pc.id, orrin.id, "partner").is_empty():
		return "it ended"
	if [Social.opinion(w, pc.id, orrin.id), Social.opinion(w, orrin.id, pc.id)] != before:
		return "without blame: regard unchanged"
	if Social.bonds_between(w, pc.id, orrin.id, "friend").is_empty():
		return "still friends"
	# A partner at home is no one to let go.
	_partners(w, pc, hale, 70.0)
	if Commands.apply(w, defs, {"type": "end_partner", "of": hale.id}) == "":
		return "living together, there's nobody to let go"
	return _problems(w)


## A partner at another village calls oftener than a friend.
func a_partner_elsewhere_calls() -> String:
	var counts := {}
	for kind in ["friend", "partner"]:
		var w := _world(14)
		var pc := w.pc_entity()
		var orrin = _who(w, "Orrin")
		if kind == "partner":
			_partners(w, pc, orrin, 80.0)
		else:
			Social.form(w, "friend", pc.id, orrin.id)
			w.opinions[Vector2i(orrin.id, pc.id)] = 80.0
		var others := w.living_people().filter(func(e): return e != orrin and e != pc)
		for o in others:
			for b in Social.bonds_between(w, pc.id, o.id, "friend"):
				w.bonds.erase(b)
		w.touch_bonds()
		var n := 0
		var t0 := w.time
		for d in 60:
			w.time = t0 + d * Clock.DAY
			orrin.ai.erase("calling")
			Kindness.day(w, defs)
			if orrin.ai.has("calling"):
				n += 1
		counts[kind] = n
	print("  60 days: a friend at Brackenford set out to call %d times, a partner %d" % [counts.friend, counts.partner])
	if counts.partner <= counts.friend:
		return "a partner calls oftener"
	return ""


## Villagers who are partners and live apart see each other and, in time, one comes to live
## with the other, by the player's rule.
func villagers_do_the_same() -> String:
	var moved := 0
	var asked := 0
	for p_seed in [21, 22, 23, 24]:
		var w := _world(p_seed)
		var hale = _who(w, "Hale")
		var orrin = _who(w, "Orrin")
		for o in [hale, orrin]:
			for b in Social.bonds_of(w, o.id, "partner"):
				w.bonds.erase(b)
		w.touch_bonds()
		_partners(w, hale, orrin, 90.0)
		var b: Dictionary = Social.bonds_between(w, hale.id, orrin.id, "partner")[0]
		var homes := [Places.home_id(w, hale), Places.home_id(w, orrin)]
		for d in 30:
			w.time += Clock.DAY
			Settling.day(w, defs)
			if Places.home_id(w, hale) == Places.home_id(w, orrin):
				moved += 1
				break
		asked += 1 if hale.ai.has("asked_move") or orrin.ai.has("asked_move") or Places.home_id(w, hale) == Places.home_id(w, orrin) else 0
		var p := _problems(w)
		if p != "":
			return p
	print("  four pairs of partners, Hale of the homestead and Orrin of Brackenford: %d came to live together within 30 days, %d asked" % [moved, asked])
	if asked == 0 or moved == 0:
		return "villagers apart ask each other, and some come together"
	return ""


## A villager whose partner is a trader asks them to stay, by the same chance as the player.
func a_villager_and_a_trader() -> String:
	var stayed := 0
	for p_seed in [31, 32, 33, 34, 35, 36, 37, 38]:
		var w := _world(p_seed)
		var hale = _who(w, "Hale")
		var tr = _trader(w, w.far.places[0])
		if tr == null:
			return "a trader came"
		w.far.places[0]["food"] = 0   # (their home is going hungry: the likelier yes)
		_bed_at_home(w, hale)
		_partners(w, hale, tr, 95.0)
		if p_seed == 31:
			print("  Hale asks by the player's rule: refusal '%s', the same chance as the player's would be: %.2f" % [Requests.move_in_refusal(w, defs, hale, tr), Settling.chance(w, defs, hale, tr)])
		for d in 4:
			w.time += Clock.DAY
			Settling.day(w, defs)
			if Places.home_id(w, tr) == Places.home_id(w, hale):
				stayed += 1
				break
		var p := _problems(w)
		if p != "":
			return p
	print("  eight traders partnered with Hale, their homes hungry: %d stayed within four days" % stayed)
	if stayed == 0:
		return "a villager's trader partner can stay too"
	return ""


func the_words() -> String:
	var w := _world(15)
	var pc := w.pc_entity()
	var tr = _trader(w, w.far.places[0])
	if tr == null:
		return "a trader came"
	_partners(w, pc, tr, 80.0)
	tr.ai.trader.stage = "gone"
	Far._depart(w, defs, tr)
	var lines := []
	for k in ["partner_away"]:
		for ev in w.events.filter(func(e): return e.kind == k):
			lines.append(EventText.sentence(ev, w, defs))
	_days(w, int(Settling._f(defs, "cool_days")) + 1)
	for ev in w.events.filter(func(e): return e.kind == "bond_cooling"):
		lines.append(EventText.sentence(ev, w, defs))
	for l in lines:
		print("  " + l)
		if l == "" or l.contains("%") or l.begins_with("?"):
			return "a sentence for each: %s" % l
	if lines.size() < 2:
		return "away and cooling said"
	return ""


func the_help() -> String:
	for t in ["talking", "fighting"]:
		var h: String = Help.text(t, defs)
		if h.contains("%d") or h.contains("%s") or h.length() < 200:
			return "Help %s reads whole" % t
	if not Help.text("talking", defs).contains("From far away"):
		return "Talking says how it works"
	return ""


## The player's world (0.55.0, day 130): Brida of Marrowdale, partnered with Yara on day 126, gone
## home on day 127 and forgotten. On load she is put back, beyond the map, still his partner.
func playtest_brida() -> String:
	if not FileAccess.file_exists(PLAYTEST):
		print("  (the player's world isn't on this machine: skipped)")
		return ""
	var r := Codec.from_dict(JSON.parse_string(FileAccess.get_file_as_string(PLAYTEST)), defs)
	if r.world == null:
		return "load: %s" % [r]
	var w: World = r.world
	var pc := w.pc_entity()
	var brida = w.entities.get(1129)
	if brida == null or brida.name != "Brida" or not Settling.abroad(brida):
		return "Brida is put back beyond the map: %s" % [brida]
	if Settling.partner_away(w, pc) != brida:
		return "still Yara's partner"
	var b: Dictionary = Social.bonds_between(w, pc.id, brida.id, "partner")[0]
	var p = Far.place_by_id(w, int(brida.ai.left.far))
	print("  Brida of %s (%d days' road, %s), away %d days; she thinks %d of Yara, Yara %d of her; Marrowdale's food %.1f days a head" % [
			p.name, int(p.days), p.gate, Settling.days_apart(w, b), roundi(Social.opinion(w, brida.id, pc.id)), roundi(Social.opinion(w, pc.id, brida.id)), Far.food_days(p)])
	var told: Array = w.events.filter(func(e): return e.kind == "partner_away")
	if told.is_empty():
		return "The player is told where she is"
	print("  told: \"%s\"" % EventText.sentence(told[-1], w, defs))
	print("  a new partner: \"%s\"" % Requests.partner_refusal(w, defs, pc, w.entities.get(43)))
	# The reload is the same world.
	var r2 := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if r2.world == null or not Settling.abroad(r2.world.entities.get(1129)) or r2.world.events.filter(func(e): return e.kind == "partner_away").size() != told.size():
		return "recovered once, and a reload keeps her as she is"
	# Marrowdale's next trader is Brida; Yara asks her to stay.
	print("  Marrowdale sends traders x%.1f as often while she lives there" % Settling.trader_mult(w, defs, p))
	w.far.trader = {}
	w.far.due = {"from": int(p.id), "at": w.time}
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.alive and o.ai.has("trader"):
			o.ai.erase("trader")   # (the trader on the road when he saved goes quietly, for the check)
	Far.hour(w, defs)
	var back = Far.trader(w)
	if back != brida:
		return "Marrowdale's next trader is Brida: %s" % [back.name if back != null else "nobody"]
	back.pos = pc.pos + Vector2i(1, 0)
	back.tier = 1
	if not _bed_at_home(w, pc):
		return "a bed at Yara's home"
	var row: Array = Requests.options(w, defs, pc, back).filter(func(o): return o[0] == "move_in")
	if row.is_empty():
		return "Yara can ask her to stay"
	print("  \"%s\": %s; the chance %.0f%%" % [row[0][1], row[0][2] if String(row[0][2]) != "" else "askable", Settling.chance(w, defs, pc, back) * 100.0])
	var said := ""
	var fond := Social.opinion(w, back.id, pc.id)
	for i in 20:
		back.ai.erase("asked_move")
		Social.shift(w, back.id, pc.id, fond - Social.opinion(w, back.id, pc.id))   # (a "not yet" costs regard: each ask is the first, an 80% roll; which roll comes first turns on every draw before it)
		said = _ask(w, back)
		if Places.home_id(w, back) == Places.home_id(w, pc):
			break
	print("  %s" % _last_reply(w))
	if Places.home_id(w, back) != Places.home_id(w, pc):
		return "she stays in the end"
	return _problems(w)


## 0.57 (playtest: Brida came "when I was a day's walk away and by the time I got home she wasn't
## there"): a partner calling with a trader's round waits at home for the player (up to
## `wait_hours`), then stays `stay_after_hours` (or the usual stay) once they are back.
func a_partner_waits_at_home() -> String:
	var w := _world(11)
	var pc := w.pc_entity()
	var p: Dictionary = w.far.places[0]
	var tr = _trader(w, p)
	if tr == null:
		return "a trader came"
	_partners(w, pc, tr, 80.0)
	var home := String(Places.home_id(w, pc))
	var idx: int = tr.ai.trader.stops.find(home)
	if idx < 0:
		return "the round calls at the player's home: %s" % [tr.ai.trader.stops]
	var away: Vector2i = pc.pos
	var area: Rect2i = Places.area(w, home)
	for r in range(40, 140):   # somewhere a day's walk off, out of the bubble
		var q := Vector2i(area.get_center()) + Vector2i(r, 0)
		if w.map.in_bounds(q) and w.map.walkable(q):
			away = q
	pc.pos = away
	tr.ai.trader.at = idx
	tr.pos = Vector2i(area.get_center()) + Vector2i(0, 1)
	Far._reach(w, defs, tr)
	var waits := w.events.filter(func(ev): return ev.kind == "partner_waits")
	if waits.is_empty():
		return "her waiting is said"
	var wait_h: int = int(defs.config.partners.wait_hours)
	if int(tr.ai.trader.until) < w.time + (wait_h - 1) * Clock.HOUR:
		return "she means to wait %d h: %d h" % [wait_h, (int(tr.ai.trader.until) - w.time) / Clock.HOUR]
	if not EventText.sentence(waits[-1], w, defs).contains("wait"):
		return "the words: %s" % EventText.sentence(waits[-1], w, defs)
	Tiers.update(w, defs)
	Sim.run(w, defs, 30 * Clock.HOUR)
	var t = Far.trader(w)
	if t == null or t.id != tr.id or String(t.ai.trader.stage) != "staying" or int(t.ai.trader.at) != idx:
		return "still waiting a day and more after, the player away: %s" % [t.ai.trader if t != null else "gone"]
	pc.pos = Vector2i(area.get_center()) + Vector2i(1, 1)
	Tiers.update(w, defs)
	Sim.run(w, defs, 2 * Clock.HOUR)
	if w.events.filter(func(ev): return ev.kind == "partner_met").is_empty():
		return "meeting her once home is said"
	var stay: int = maxi(int(defs.config.far.trader.stay_hours), int(defs.config.partners.stay_after_hours))
	if int(t.ai.trader.until) > w.time + stay * Clock.HOUR:
		return "once met she stays the usual while: %d h left" % [(int(t.ai.trader.until) - w.time) / Clock.HOUR]
	Sim.run(w, defs, (stay + 4) * Clock.HOUR)
	t = Far.trader(w)
	if t != null and String(t.ai.trader.stage) == "staying" and int(t.ai.trader.at) == idx:
		return "and then goes on"
	return _problems(w)

