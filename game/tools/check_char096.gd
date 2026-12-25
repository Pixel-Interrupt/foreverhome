extends SceneTree
## 0.96: gods at character creation, the covenant expulsion card, "tell to leave", and the Almanac's
## treatments (sim side; the screens are tools/ui_char096_check.gd). tests/test_char096.py runs it.
## PASS/FAIL per scenario, then "ALL PASS" or "FAILED n". `-- --only <name> ...` runs just those;
## `--playtest <world.json>` the designer's world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Snapshot := preload("res://sim/save/snapshot.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Expel := preload("res://sim/systems/expel.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Commands := preload("res://sim/core/commands.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Trouble := preload("res://sim/systems/trouble.gd")

const UTC := "2026-12-20T00:00:00Z"
const P := "brackenford"

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only: Array = Array(OS.get_cmdline_user_args())
	var i := only.find("--playtest")
	if i >= 0 and i + 1 < only.size():
		playtest = only[i + 1]
		only = only.slice(0, i) + only.slice(i + 2)
	only = only.filter(func(a): return a != "--only")
	for name in ["the_teller_is_never_the_player", "the_head_gets_a_card", "telling_from_the_card", "letting_it_go",
			"a_card_waits_its_turn", "a_cast_in_the_players_village", "a_head_tells_someone_to_leave", "who_cannot_be_told",
			"a_god_chosen_at_creation", "leaving_a_god_stings", "pros_and_cons_from_the_data", "the_almanac_says_how_to_treat",
			"a_reload_goes_on_the_same", "the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7, opts := {}) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, opts)
	w._defs = defs
	var cal: Dictionary = defs.config.calendar
	while Clock.season(w.time, cal) != "spring":
		w.time += Clock.DAY
	w.time = Clock.day(w.time) * Clock.DAY + 11 * Clock.HOUR
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 30 * Clock.DAY
	return w


func _pe(w: World, pid: String):
	return w.entities[int(w.place_ids[pid])]


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _folk(w: World, pid: String, n: int, tag := "Folk") -> Array:
	var out := []
	var y := Clock.year_seconds(defs.config.calendar)
	for i in n:
		out.append(Chronicle._new_adult(w, defs, "%s %d" % [tag, i], w.time - (30 + i % 7) * y, pid))
	return out


## The player lives at P and heads it.
func _pc_heads(w: World):
	var pc = w.pc_entity()
	pc.born = w.time - 25 * Clock.year_seconds(defs.config.calendar)
	Moving.move(w, defs, pc, P, "check")
	_pe(w, P).ai["head"] = pc.id
	return pc


func _place_beside(w: World, a, b) -> void:
	a.tier = 1
	b.tier = 1
	var at := Places.area(w, P).get_center()
	for dx in range(-6, 7):
		var p := at + Vector2i(dx, 0)
		var q := p + Vector2i(1, 0)
		if w.map.walkable(p) and w.map.walkable(q) and w.dwelling_at(p) == null and w.dwelling_at(q) == null:
			a.pos = p
			b.pos = q
			return
	a.pos = at
	b.pos = at + Vector2i(1, 0)


func _break(w: World, e, times: int) -> void:
	for k in times:
		Covenant.act(w, defs, e, "fell")


# --- the covenant card ---------------------------------------------------------------------------

func the_teller_is_never_the_player() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.born = w.time - 25 * Clock.year_seconds(defs.config.calendar)
	Moving.move(w, defs, pc, P, "check")
	var head = Trouble.decider(w, defs, P)
	if head == null or head == pc:
		return "Brackenford should be headed by a villager"
	_pe(w, P).ai[Covenant.KEY] = {"id": "no_felling", "by": head.id}
	var breaker = _folk(w, P, 1, "Breaker")[0]
	_place_beside(w, breaker, pc)   # the player the only one beside them: seen first
	for o in Places.members(w, P):
		if o != pc and o != breaker:
			o.tier = 2
			o.pos = null
	_break(w, breaker, Covenant.TOLD_AT)
	var told := _events(w, "told_to_leave")
	if told.is_empty():
		return "told to leave after %d breakings" % Covenant.TOLD_AT
	if int(told[-1].who[0]) == pc.id:
		return "the player was made the teller: %s" % [told[-1].who]
	if int(told[-1].who[1]) != breaker.id:
		return "the one told is who[1]"
	print("  (\"%s\")" % load("res://view/event_text.gd").sentence(told[-1], w, defs))
	if not Petitions.pending(w).is_empty():
		return "no card when a villager heads it"
	return ""


func _card_world() -> Array:
	var w := _world()
	var pc = _pc_heads(w)
	_pe(w, P).ai[Covenant.KEY] = {"id": "no_felling", "by": pc.id}
	var breaker = _folk(w, P, 1, "Mabel")[0]
	_place_beside(w, breaker, pc)
	pc.ai.erase("petition")
	return [w, pc, breaker]


func the_head_gets_a_card() -> String:
	var r := _card_world()
	var w: World = r[0]
	var pc = r[1]
	var breaker = r[2]
	if Trouble.decider(w, defs, P) != pc:
		return "the player should head it"
	_break(w, breaker, Covenant.TOLD_AT)
	if not _events(w, "told_to_leave").is_empty():
		return "nobody tells them for the player"
	if breaker.ai.has(Bent.UNWELCOME):
		return "not told yet: %s" % [breaker.ai[Bent.UNWELCOME]]
	var p := Petitions.pending(w)
	if String(p.get("kind", "")) != "expel" or int(p.get("who", -1)) != breaker.id:
		return "the head is asked: %s" % [p]
	var words := Petitions.words(w, defs, p)
	print("  (\"%s\")" % words)
	if not words.begins_with("%s has broken" % breaker.name) or not words.contains("three times"):
		return "the card's words: %s" % words
	var opts := Petitions.options(w, defs, p).map(func(o): return String(o.label))
	if opts != ["Tell them to leave", "Let it go"]:
		return "the card's answers: %s" % [opts]
	_break(w, breaker, 1)
	if Petitions.pending(w).get("who", -1) != breaker.id or pc.ai.has(Expel.HELD):
		return "asked once, not again while it waits"
	return ""


func telling_from_the_card() -> String:
	var r := _card_world()
	var w: World = r[0]
	var pc = r[1]
	var breaker = r[2]
	_break(w, breaker, Covenant.TOLD_AT)
	var why := Petitions.answer(w, defs, "tell")
	if why != "":
		return "answered: %s" % why
	var u: Dictionary = breaker.ai.get(Bent.UNWELCOME, {})
	if not u.has("cov") or u.has("out") or String(u.get("p", "")) != P:
		return "told to leave, given their days: %s" % [u]
	var told := _events(w, "told_to_leave")
	if told.is_empty() or int(told[-1].who[0]) != pc.id or int(told[-1].who[1]) != breaker.id:
		return "the player told them, and it says so: %s" % [told]
	w.time += (int(Bent.cfg(defs).hostile.leave_days) + 1) * Clock.DAY
	Bent._unwelcome_day(w, defs)
	if Places.home_id(w, breaker) == P:
		return "past their days, they're gone"
	return _problems(w)


func letting_it_go() -> String:
	var r := _card_world()
	var w: World = r[0]
	var pc = r[1]
	var breaker = r[2]
	var other = _folk(w, P, 1, "Neighbour")[0]
	_break(w, breaker, Covenant.TOLD_AT)
	var r0 := Social.opinion(w, breaker.id, pc.id)
	var o0 := Social.opinion(w, other.id, pc.id)
	if Petitions.answer(w, defs, "let_go") != "":
		return "let it go"
	if int(breaker.ai.get(Covenant.BROKE, {}).get("n", -1)) != 0:
		return "their count starts again: %s" % [breaker.ai.get(Covenant.BROKE)]
	if breaker.ai.has(Bent.UNWELCOME):
		return "not told"
	if Social.opinion(w, breaker.id, pc.id) <= r0 or Social.opinion(w, other.id, pc.id) >= o0:
		return "the let-off thinks better, the rest a little less"
	if _events(w, "let_go").is_empty():
		return "recorded"
	_break(w, breaker, Covenant.TOLD_AT - 1)
	if not Petitions.pending(w).is_empty():
		return "counted from nothing again"
	_break(w, breaker, 1)
	if String(Petitions.pending(w).get("kind", "")) != "expel":
		return "the third time again: asked again"
	# left unanswered: let go, with no thanks
	var r1 := Social.opinion(w, breaker.id, pc.id)
	w.time = int(Petitions.pending(w).until) + 1
	Petitions.hour(w, defs)
	if not Petitions.pending(w).is_empty() or breaker.ai.has(Bent.UNWELCOME) or int(breaker.ai[Covenant.BROKE].n) != 0:
		return "a lapse lets it go"
	if Social.opinion(w, breaker.id, pc.id) != r1:
		return "a lapse earns no thanks"
	return ""


func a_card_waits_its_turn() -> String:
	var r := _card_world()
	var w: World = r[0]
	var pc = r[1]
	var breaker = r[2]
	pc.ai["petition"] = {"kind": "fugitive", "nm": "A stranger", "from": -1, "t": w.time, "until": w.time + 10 * Clock.HOUR}
	_break(w, breaker, Covenant.TOLD_AT)
	if String(Petitions.pending(w).kind) != "fugitive" or not pc.ai.has(Expel.HELD):
		return "held while another petition waits"
	pc.ai.erase("petition")
	Petitions.hour(w, defs)
	if String(Petitions.pending(w).get("kind", "")) != "expel" or pc.ai.has(Expel.HELD):
		return "asked once the slot is free: %s" % [Petitions.pending(w)]
	# gone stale: they left before it was answered
	Moving.move(w, defs, breaker, "homestead", "check")
	Petitions.hour(w, defs)
	if not Petitions.pending(w).is_empty():
		return "stale once they've gone"
	return ""


func a_cast_in_the_players_village() -> String:
	var w := _world()
	var pc = _pc_heads(w)
	var out := {}
	for th in Bent.ids(defs):
		out[th] = 0.4 if th == "anti_magic" else 0.6 / float(Bent.ids(defs).size() - 1)
	_pe(w, P).ai[Bent.KEY] = Bent._thousandths(out)
	Bent._rev += 1
	if Bent.hostility(w, defs, P) <= 0.0:
		return "the village should be against magic"
	var caster = _folk(w, P, 1, "Caster")[0]
	caster.skills["magic"] = 3.0
	caster.spells.append("hearthglow")
	caster.needs["rest"] = 100.0
	caster.needs["water"] = 100.0
	_place_beside(w, caster, pc)
	pc.ai.erase("petition")
	for o in Places.members(w, P):
		Social.shift(w, o.id, caster.id, -200.0)
	Bent.on_cast(w, defs, caster, "hearthglow", P)
	if not _events(w, "told_to_leave").is_empty() or caster.ai.has(Bent.UNWELCOME):
		return "nobody tells a caster for the player"
	var p := Petitions.pending(w)
	if String(p.get("kind", "")) != "expel" or not p.has("spell"):
		return "the head is asked: %s" % [p]
	print("  (\"%s\")" % Petitions.words(w, defs, p))
	Petitions.answer(w, defs, "tell")
	var told := _events(w, "told_to_leave")
	if told.is_empty() or int(told[-1].who[0]) != pc.id or not caster.ai.has(Bent.UNWELCOME):
		return "told by the player's own word"
	# the player casting in a village a villager heads: never the player telling themself
	var w2 := _world()
	var pc2 = w2.pc_entity()
	pc2.born = w2.time - 25 * Clock.year_seconds(defs.config.calendar)
	_pe(w2, P).ai[Bent.KEY] = Bent._thousandths(out)
	Bent._rev += 1
	var watcher = _folk(w2, P, 1, "Watcher")[0]
	_place_beside(w2, pc2, watcher)
	Social.shift(w2, watcher.id, pc2.id, -200.0)
	Bent.on_cast(w2, defs, pc2, "hearthglow", P)
	var t2 := _events(w2, "told_to_leave")
	if t2.is_empty() or int(t2[-1].who[1]) != pc2.id or int(t2[-1].who[0]) == pc2.id:
		return "the player is told by a villager: %s" % [t2]
	return ""


# --- a head tells someone to leave ----------------------------------------------------------------

func a_head_tells_someone_to_leave() -> String:
	var w := _world()
	var pc = _pc_heads(w)
	var folk := _folk(w, P, 2, "Ylva")
	var e = folk[0]
	var friend = folk[1]
	Social.form(w, "friend", e.id, friend.id, {}, true)
	var r0 := Social.opinion(w, e.id, pc.id)
	var f0 := Social.opinion(w, friend.id, pc.id)
	var why := Commands.apply(w, defs, {"type": "expel", "of": e.id})
	if why != "":
		return "told: %s" % why
	var u: Dictionary = e.ai.get(Bent.UNWELCOME, {})
	if not u.has("hd") or u.has("out") or String(u.get("p", "")) != P:
		return "UNWELCOME with hd: %s" % [u]
	if absf(r0 - Expel.TOLD_REGARD - Social.opinion(w, e.id, pc.id)) > 0.01:
		return "the one told thinks %d less" % int(Expel.TOLD_REGARD)
	if absf(f0 - Expel.KIN_REGARD - Social.opinion(w, friend.id, pc.id)) > 0.01:
		return "their friend thinks %d less" % int(Expel.KIN_REGARD)
	print("  (\"%s\")" % load("res://view/event_text.gd").sentence(_events(w, "told_to_leave")[-1], w, defs))
	if Commands.apply(w, defs, {"type": "expel", "of": e.id}) == "":
		return "told twice"
	w.time += (int(Bent.cfg(defs).hostile.leave_days) - 1) * Clock.DAY
	Bent._unwelcome_day(w, defs)
	if Places.home_id(w, e) != P:
		return "gone before their days are out"
	w.time += 2 * Clock.DAY
	Bent._unwelcome_day(w, defs)
	if Places.home_id(w, e) == P:
		return "past their days, they move out"
	var dv := _events(w, "driven_out")
	if dv.is_empty() or not dv[-1].data.has("hd") or int(dv[-1].who[0]) == pc.id:
		return "seen off, recorded, not by the player: %s" % [dv]
	print("  (\"%s\")" % load("res://view/event_text.gd").sentence(dv[-1], w, defs))
	# the grudge fades as any does
	var r1 := Social.opinion(w, e.id, pc.id)
	for k in 10:
		Social.drift(w, defs)
	if Social.opinion(w, e.id, pc.id) <= r1:
		return "the grudge fades"
	return _problems(w)


func who_cannot_be_told() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.born = w.time - 25 * Clock.year_seconds(defs.config.calendar)
	Moving.move(w, defs, pc, P, "check")
	var e = _folk(w, P, 1, "Odd")[0]
	if Expel.refusal(w, defs, pc, e) == "":
		return "only the head may"
	_pe(w, P).ai["head"] = pc.id
	if Expel.refusal(w, defs, pc, e) != "":
		return "the head may: %s" % Expel.refusal(w, defs, pc, e)
	var away = _folk(w, "homestead", 1, "Elsewhere")[0]
	if Expel.refusal(w, defs, pc, away) == "":
		return "not one of another village"
	e.born = w.time - 5 * Clock.year_seconds(defs.config.calendar)
	if Expel.refusal(w, defs, pc, e) == "":
		return "not a child"
	if Expel.refusal(w, defs, pc, pc) == "":
		return "not yourself"
	return ""


# --- gods ------------------------------------------------------------------------------------------

func a_god_chosen_at_creation() -> String:
	var w := World.new()
	w.found(defs, 11, UTC, true, {"pc": {"name": "Ash", "god": "sower"}})
	w._defs = defs
	if Gods.of(w.pc_entity()) != "sower" or Gods.favour(w.pc_entity()) != 0:
		return "the Sower chosen: %s" % [w.pc_entity().ai.get(Gods.KEY)]
	var w0 := World.new()
	w0.found(defs, 11, UTC, true, {"pc": {"name": "Ash"}})
	if w.rng.state != w0.rng.state:
		return "a god chosen moves no draw"
	var w2 := World.new()
	w2.found(defs, 11, UTC, true, {"pc": {"name": "Ash", "god": ""}})
	if not w2.pc_entity().ai.has(Gods.KEY) or Gods.of(w2.pc_entity()) != "":
		return "no god chosen is a choice: %s" % [w2.pc_entity().ai.get(Gods.KEY)]
	var w3 := World.new()
	w3.found(defs, 11, UTC, true, {"pc": {"name": "Ash", "god": "nobody"}})
	if Gods.of(w3.pc_entity()) != "":
		return "an unknown god is none"
	w._defs = defs
	var e = Newcomer.make(w, defs, "Bryn", true, {"name": "Bryn", "god": "anvil"})
	if Gods.of(e) != "anvil":
		return "a new character's god: %s" % [e.ai.get(Gods.KEY)]
	return ""


func leaving_a_god_stings() -> String:
	var w := _world()
	var pc = w.pc_entity()
	Gods.chosen(w, defs, pc, "sower")
	pc.ai[Gods.KEY]["f"] = 40
	var folk := _folk(w, P, 3, "Follower")
	for o in folk:
		o.ai[Gods.KEY] = {"g": "sower", "f": 0, "d": 0}
	Social.shift(w, folk[0].id, pc.id, 20.0)
	Social.shift(w, folk[1].id, pc.id, -5.0)
	w.opinions.erase(Vector2i(folk[2].id, pc.id))   # a stranger to them
	var other = _folk(w, P, 1, "Green")[0]
	other.ai[Gods.KEY] = {"g": "green", "f": 0, "d": 0}
	Social.shift(w, other.id, pc.id, 10.0)
	var before := [Social.opinion(w, folk[0].id, pc.id), Social.opinion(w, folk[1].id, pc.id), Social.opinion(w, other.id, pc.id)]
	var stung: Array = Gods.stung_by(w, pc, "sower")
	if folk[2] in stung or not folk[0] in stung or not folk[1] in stung or other in stung:
		return "who it stings: those of the Sower who know you"
	var words := Gods.leave_words(w, defs, pc)
	print("  (\"%s\")" % words)
	if not words.contains("%d who follow" % stung.size()) or not words.contains("favour is lost"):
		return "said before: %s" % words
	if Commands.apply(w, defs, {"type": "set_god", "god": "green"}) != "":
		return "turned"
	if absf(before[0] - Gods.LEAVE_REGARD - Social.opinion(w, folk[0].id, pc.id)) > 0.01 or absf(before[1] - Gods.LEAVE_REGARD - Social.opinion(w, folk[1].id, pc.id)) > 0.01:
		return "each follower who knows you thinks 15 less"
	if w.opinions.has(Vector2i(folk[2].id, pc.id)):
		return "one who doesn't know you doesn't mind"
	if Social.opinion(w, other.id, pc.id) != before[2]:
		return "another god's followers don't mind"
	if Gods.favour(pc) != 0:
		return "the favour is lost"
	if int(_events(w, "turned_to")[-1].data.get("stung", 0)) != stung.size():
		return "the turn records the sting"
	# a villager turning stings too (parity); a god who left them (the hollow art) doesn't
	var v = folk[0]
	Social.shift(w, folk[1].id, v.id, 5.0)
	var b1 := Social.opinion(w, folk[1].id, v.id)
	Gods.turn(w, defs, v, "")
	if absf(b1 - Gods.LEAVE_REGARD - Social.opinion(w, folk[1].id, v.id)) > 0.01:
		return "a villager leaving stings as the player does"
	var b2 := Social.opinion(w, other.id, pc.id)
	Gods.turn(w, defs, pc, "", true)
	if Social.opinion(w, other.id, pc.id) != b2:
		return "cast out by their god: no sting"
	return ""


func pros_and_cons_from_the_data() -> String:
	for gid in [""] + Gods.ids(defs):
		var pc: Dictionary = Gods.pros_cons(defs, gid)
		if pc.pros.is_empty() or pc.cons.is_empty():
			return "%s: pros and cons" % gid
		if gid != "":
			var all := " ".join(pc.pros + pc.cons)
			if not all.contains(String(Gods.god(defs, gid).answer_words)) or not all.contains(String(Gods.god(defs, gid).taboo_words)):
				return "%s: from its data: %s" % [gid, all]
	print("  (the Sower: %s)" % " / ".join(Gods.pros_cons(defs, "sower").pros + Gods.pros_cons(defs, "sower").cons))
	return ""


# --- the almanac ------------------------------------------------------------------------------------

func the_almanac_says_how_to_treat() -> String:
	for id in defs.ids("diseases"):
		var lines := Disease.treatment_lines(defs, id)
		if lines.is_empty():
			return "%s: nothing said" % id
		var d: Dictionary = defs.get_def("diseases", id)
		if not lines[0].contains("%d days" % roundi(float(d.treat_within_days))) and not lines[0].contains("first day"):
			return "%s: the healer's window: %s" % [id, lines[0]]
	var fever := "\n".join(Disease.treatment_lines(defs, "fever"))
	print("  (the fever:\n    %s)" % fever.replace("\n", "\n    "))
	for want in ["Medicine", "abed", "fever draught", "Mender", "Mend"]:
		if not fever.contains(want):
			return "the fever's page lacks %s: %s" % [want, fever]
	var poison := "\n".join(Disease.treatment_lines(defs, "poisoned"))
	if not poison.contains("charcoal draught purges it"):
		return "a charcoal draught purges poison: %s" % poison
	var gripe := "\n".join(Disease.treatment_lines(defs, "gripe"))
	if gripe.contains("abed"):
		return "a sickness that never breaks has no rest line: %s" % gripe
	return ""


# --- saves -----------------------------------------------------------------------------------------

func a_reload_goes_on_the_same() -> String:
	var r := _card_world()
	var w: World = r[0]
	var pc = r[1]
	var breaker = r[2]
	var e = _folk(w, P, 1, "Told")[0]
	Commands.apply(w, defs, {"type": "expel", "of": e.id})
	_break(w, breaker, Covenant.TOLD_AT)
	pc.ai[Expel.HELD] = {"kind": "expel", "who": breaker.id, "place": P, "cov": "no_felling", "lives": true, "n": 3, "nm": breaker.name}
	var d1: Dictionary = Codec.to_dict(w, defs, "check")
	var lr := Codec.from_dict(JSON.parse_string(JSON.stringify(d1)), defs)
	if lr.world == null:
		return "didn't load: %s" % [lr.error]
	var w2: World = lr.world
	w2._defs = defs
	if String(Petitions.pending(w2).get("kind", "")) != "expel" or not w2.pc_entity().ai.has(Expel.HELD):
		return "the card and the held ask come back"
	if not w2.entities[e.id].ai.get(Bent.UNWELCOME, {}).has("hd"):
		return "the head's word comes back"
	for k in 3:
		Sim.run(w, defs, Clock.HOUR)
		Sim.run(w2, defs, Clock.HOUR)
	var da := Codec.to_dict(w, defs, "check")
	var db := Codec.to_dict(w2, defs, "check")
	for key in ["saved_at_utc", "save_seq"]:
		da.erase(key)
		db.erase(key)
	if JSON.stringify(da) != JSON.stringify(db):
		return "a reload went on differently"
	return ""


# --- the designer's world --------------------------------------------------------------------------

func the_designers_world() -> String:
	if playtest == "":
		print("  (no --playtest world given: skipped)")
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read " + playtest
	var r := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if r.world == null:
		return "didn't load: %s" % [r.error]
	var w: World = r.world
	w._defs = defs
	var before := Invariants.check(w, defs).size()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var dec = Trouble.decider(w, defs, home) if home != "" and w.place_ids.has(home) else null
	print("  (%s of %s, its head %s, its covenant %s; follows %s)" % [pc.name, Places.label(w, home) if home != "" else "nowhere",
			dec.name if dec != null else "nobody", Covenant.of(w, home) if home != "" else "-", Gods.label(defs, Gods.of(pc))])
	Sim.run(w, defs, 2 * Clock.HOUR)
	if home != "" and dec == pc and Covenant.of(w, home) != "":
		var cid := Covenant.of(w, home)
		var someone = null
		for o in Places.members(w, home):
			if o != pc and o.kind == "person" and o.alive and Trouble._grown(w, defs, o) and not o.ai.has(Bent.UNWELCOME):
				someone = o
				break
		if someone != null:
			pc.ai.erase("petition")
			someone.ai.erase(Covenant.BROKE)
			var at := Places.area(w, home).get_center()
			var pos = at
			for dx in range(-8, 9):
				var a := at + Vector2i(dx, 0)
				var b := a + Vector2i(1, 0)
				if w.map.walkable(a) and w.map.walkable(b) and w.dwelling_at(a) == null and w.dwelling_at(b) == null:
					pos = a
					break
			if someone.tier == 1 and pc.tier == 1:   # (seen by the player, awake beside them)
				someone.pos = pos
				pc.pos = pos + Vector2i(1, 0)
				pc.action = null
			for k in Covenant.TOLD_AT:
				Covenant.act(w, defs, someone, String(Covenant.LIST[cid].act), pos)
			var told := _events(w, "told_to_leave").filter(func(ev): return int(ev.who[1]) == someone.id and ev.t >= w.time)
			var p := Petitions.pending(w)
			print("  (%s, tier %d, broke it %d times (counted %s): card %s)" % [someone.name, someone.tier, Covenant.TOLD_AT, someone.ai.get(Covenant.BROKE, {}), Petitions.words(w, defs, p) if not p.is_empty() else "none (held: %s)" % [pc.ai.get(Expel.HELD, {})]])
			if someone.ai.has(Covenant.BROKE) and int(someone.ai[Covenant.BROKE].n) >= Covenant.TOLD_AT and p.is_empty() and not pc.ai.has(Expel.HELD):
				return "the player heads it and wasn't asked"
			if not told.is_empty():
				return "the head's village told %s without asking the player" % someone.name
	var after := Invariants.check(w, defs).size()
	if after > before:
		return "new invariant problems: %s" % [Invariants.check(w, defs)]
	return ""


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]
