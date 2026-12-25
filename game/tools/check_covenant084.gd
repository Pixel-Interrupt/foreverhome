extends SceneTree
## 0.84 (covenants): a village's covenant, leaving a village, challenging its head
## (sim/systems/covenant.gd).
##   godot --headless --path game --script res://tools/check_covenant084.gd [-- --only NAME]
## - a_head_picks_by_their_view: a head given to the woods keeps one of the woods' covenants, by a
##   hash (no draw); a new head given to the hearth keeps one of the hearth's (event covenant_set).
## - the_words_never_name_the_way: no covenant's words carry its theme's label or folk.
## - the_player_sets_one_as_head: the player heading their village sets any covenant, or none; the
##   day's turn leaves theirs alone; one who doesn't head it is refused.
## - breaking_it_is_seen: a breaking seen by one of the village costs SEEN_REGARD of their regard;
##   unseen it costs nothing; the TOLD_AT'th time a stranger is told to go (banned); a villager who
##   keeps breaking it is told to leave, then driven out, their home lost.
## - covenants_keep_their_season: hunting only in spring; sleeping out only in winter and only out
##   of doors.
## - villagers_mostly_keep_it: `keeps` holds on about KEEP of days; Work.check refuses a villager a
##   process their covenant forbids on such a day; the player is never refused.
## - leaving_the_village: the player leaves (no home bond, no bed, left_home in the history); a
##   bold villager who thinks nothing of their head leaves in time, a content one never.
## - a_test_of_wisdom: a caring village's head challenged: its people side by regard; won, the
##   challenger heads it; lost, the village and the head think less of them; the rest between.
## - a_test_of_skill: a village of the woods: the better hunter wins.
## - a_fight_to_the_death: a warlike village: the player and the head fight, nobody else joins,
##   neither breaks, the dead one loses; away from the player the loser dies at once.
## - villagers_challenge_rarely: a bold villager thinking ill of their head challenges a few times
##   in ten years, each kept in the history; never the player as head to a fight.
## - it_saves_and_costs_little: a world with a covenant, a breaking and a challenge round-trips; the
##   day's turn for covenants costs little.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Work := preload("res://sim/systems/work.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-11T00:00:00Z"
const P := "brackenford"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var names := ["a_head_picks_by_their_view", "the_words_never_name_the_way", "the_player_sets_one_as_head",
			"breaking_it_is_seen", "covenants_keep_their_season", "villagers_mostly_keep_it", "leaving_the_village",
			"a_test_of_wisdom", "a_test_of_skill", "a_fight_to_the_death", "villagers_challenge_rarely",
			"it_saves_and_costs_little", "the_banished_are_driven_off", "a_fight_says_why_it_began"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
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

func _world(p_seed := 7, season := "spring") -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	var cal: Dictionary = defs.config.calendar
	while Clock.season(w.time, cal) != season:
		w.time += Clock.DAY
	w.time = Clock.day(w.time) * Clock.DAY + 11 * Clock.HOUR   # (late morning: awake)
	return w


func _pe(w: World, pid: String):
	return w.entities[int(w.place_ids[pid])]


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].kind == "person" and w.entities[id].name == name:
			return w.entities[id]
	return null


func _folk(w: World, pid: String, n: int, traits: Array, tag := "Folk") -> Array:
	var out := []
	var y := Clock.year_seconds(defs.config.calendar)
	for i in n:
		var e = Chronicle._new_adult(w, defs, "%s %s %d" % [tag, pid, i], w.time - (30 + i % 7) * y, pid)
		e.ai["traits"] = traits.duplicate()
		out.append(e)
	return out


func _set_bent(w: World, pid: String, mix: Dictionary) -> void:
	var out := {}
	var rest := 1.0
	for th in mix:
		rest -= float(mix[th])
	var others: Array = Bent.ids(defs).filter(func(t): return not mix.has(t))
	for th in Bent.ids(defs):
		out[th] = float(mix[th]) if mix.has(th) else rest / float(maxi(1, others.size()))
	_pe(w, pid).ai[Bent.KEY] = Bent._thousandths(out)
	Bent._rev += 1


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _opinion(w: World, a, b, v: float) -> void:
	w.opinions[Vector2i(a.id, b.id)] = v


## A village headed by `head` (its founder's pick set aside) with the player living there.
func _pc_at(w: World, pid: String):
	var pc = w.pc_entity()
	pc.born = w.time - 25 * Clock.year_seconds(defs.config.calendar)   # (grown: a new world's player is 17)
	Moving.move(w, defs, pc, pid, "check")
	var head = Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, pid)
	return head


func _beside(w: World, a, b) -> void:
	a.tier = 1
	b.tier = 1
	var area := Places.area(w, P)
	var at := area.get_center()
	for dx in range(-6, 7):
		var p := at + Vector2i(dx, 0)
		var q := p + Vector2i(1, 0)
		if w.map.walkable(p) and w.map.walkable(q) and w.dwelling_at(p) == null and w.dwelling_at(q) == null:
			a.pos = p
			b.pos = q
			return
	a.pos = at
	b.pos = at + Vector2i(1, 0)


# --- the checks -------------------------------------------------------------------------------

func a_head_picks_by_their_view() -> String:
	var w := _world()
	var head = Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, P)
	if head == null:
		return "Brackenford should have a head"
	_pe(w, P).ai[Bent.DECLARED] = {"theme": "hunting", "by": head.id}
	var dice: int = w.rng.state
	Covenant.day(w, defs)
	if w.rng.state != dice:
		return "picking a covenant should draw nothing"
	var c := Covenant.of(w, P)
	if not c in Covenant.of_theme("hunting"):
		return "a head given to the woods should keep one of its covenants: %s" % c
	if Covenant.words(w, P) == "" or not Covenant.words(w, P).begins_with("Here, "):
		return "its words: %s" % Covenant.words(w, P)
	var again := Covenant.pick(w, defs, P, head)
	if again != c:
		return "the same head should pick the same: %s, %s" % [c, again]
	var nh = _folk(w, P, 1, ["caring", "steady"], "Head")[0]
	_pe(w, P).ai["head"] = nh.id
	_pe(w, P).ai[Bent.DECLARED] = {"theme": "hearth", "by": nh.id}
	Covenant.day(w, defs)
	if not Covenant.of(w, P) in Covenant.of_theme("hearth"):
		return "a new head given to the hearth should keep one of its: %s" % Covenant.of(w, P)
	if _events(w, "covenant_set").size() < 2:
		return "each pick should be recorded: %d" % _events(w, "covenant_set").size()
	for th in Bent.ids(defs):
		if Covenant.of_theme(th).size() < 2:
			return "every way should have a few covenants: %s has %d" % [th, Covenant.of_theme(th).size()]
	return ""


func the_words_never_name_the_way() -> String:
	for cid in Covenant.ORDER:
		var t: Dictionary = Bent.theme(defs, String(Covenant.LIST[cid].theme))
		var low := Covenant.line(cid).to_lower()
		for k in ["label", "folk"]:
			var word := String(t.get(k, "")).to_lower()
			if word != "" and low.contains(word):
				return "%s names its way (%s): %s" % [cid, word, low]
	if Covenant.LIST.size() != Covenant.ORDER.size():
		return "every covenant in ORDER"
	return ""


func the_player_sets_one_as_head() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var was = Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, home)
	if was != pc:
		_pe(w, home).ai["head"] = pc.id
	if Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, home) != pc:
		return "the player should head the homestead for this"
	var why := Commands.apply(w, defs, {"type": "set_covenant", "covenant": "no_iron"})
	if why != "" or Covenant.of(w, home) != "no_iron":
		return "the head sets it: %s %s" % [why, Covenant.of(w, home)]
	Covenant.day(w, defs)
	if Covenant.of(w, home) != "no_iron":
		return "the day's turn should leave the player's covenant: %s" % Covenant.of(w, home)
	Commands.apply(w, defs, {"type": "set_covenant", "covenant": ""})
	Covenant.day(w, defs)
	if Covenant.of(w, home) != "":
		return "keeping none should stand: %s" % Covenant.of(w, home)
	# not the head: refused
	var other = _folk(w, home, 1, ["bold", "steady"], "Rival")[0]
	_pe(w, home).ai["head"] = other.id
	if Commands.apply(w, defs, {"type": "set_covenant", "covenant": "no_iron"}) == "":
		return "one who doesn't head it should be refused"
	return ""


func breaking_it_is_seen() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var head = Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, P)
	_pe(w, P).ai[Covenant.KEY] = {"id": "no_felling", "by": head.id}
	var wit = _folk(w, P, 1, ["steady", "caring"], "Witness")[0]
	_beside(w, pc, wit)
	var r0 := Social.opinion(w, wit.id, pc.id)
	Covenant.act(w, defs, pc, "fell")
	var r1 := Social.opinion(w, wit.id, pc.id)
	if absf(r0 - Covenant.SEEN_REGARD - r1) > 0.01:
		return "seen, it should cost %d: %.1f -> %.1f" % [Covenant.SEEN_REGARD, r0, r1]
	if _events(w, "covenant_broken").size() != 1:
		return "a breaking seen is recorded"
	Covenant.act(w, defs, pc, "grub")
	if Social.opinion(w, wit.id, pc.id) != r1:
		return "another act isn't this covenant's"
	wit.pos = pc.pos + Vector2i(Covenant.SEE + 5, 0)
	Covenant.act(w, defs, pc, "fell")
	if Social.opinion(w, wit.id, pc.id) != r1:
		return "unseen, it should cost nothing"
	wit.pos = pc.pos + Vector2i(1, 0)
	Covenant.act(w, defs, pc, "fell")
	Covenant.act(w, defs, pc, "fell")
	var u: Dictionary = pc.ai.get(Bent.UNWELCOME, {})
	if not u.has("cov") or not u.has("out") or String(u.get("p", "")) != P:
		return "a stranger who keeps breaking it is banned: %s" % [u]
	if not Bent.banned_from(w, pc, P):
		return "banned"
	if _events(w, "told_to_leave").is_empty():
		return "told to leave, recorded"
	# a villager away (their household knows): told to leave, then driven out
	var v = _folk(w, P, 1, ["bold", "curious"], "Breaker")[0]
	v.tier = 2
	v.pos = null
	for i in Covenant.TOLD_AT:
		Covenant.act(w, defs, v, "fell")
	var uv: Dictionary = v.ai.get(Bent.UNWELCOME, {})
	if not uv.has("cov") or uv.has("out") or Places.home_id(w, v) != P:
		return "a villager is told to leave first: %s" % [uv]
	Covenant.act(w, defs, v, "fell")
	if Places.home_id(w, v) == P:
		return "breaking it again, they're driven out"
	var dv := _events(w, "driven_out")
	if dv.is_empty() or not dv[-1].data.has("cov"):
		return "driven out for the covenant: %s" % [dv]
	# the head breaking their own: the regard only
	head = Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, P)
	for o in Covenant._people(w, P):
		if o != head:
			_opinion(w, o, head, 80.0)   # (well thought of: four breakings don't cost them the headship)
	head.tier = 2
	head.pos = null
	for i in Covenant.TOLD_AT + 1:
		Covenant.act(w, defs, head, "fell")
	if Places.home_id(w, head) != P or head.ai.has(Bent.UNWELCOME):
		return "the head answers to nobody but the regard: %s %s" % [Places.home_id(w, head), head.ai.get(Bent.UNWELCOME)]
	return ""


func covenants_keep_their_season() -> String:
	var w := _world(7, "summer")
	var pc = w.pc_entity()
	var head = Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, P)
	var wit = _folk(w, P, 1, ["steady", "caring"], "Witness")[0]
	_beside(w, pc, wit)
	_pe(w, P).ai[Covenant.KEY] = {"id": "spring_hunt", "by": head.id}
	Covenant.act(w, defs, pc, "hunt")
	if not _events(w, "covenant_broken").is_empty():
		return "hunting in summer breaks nothing"
	while Clock.season(w.time, defs.config.calendar) != "spring":
		w.time += Clock.DAY
	Covenant.act(w, defs, pc, "hunt")
	if _events(w, "covenant_broken").size() != 1:
		return "hunting in spring breaks it"
	_pe(w, P).ai[Covenant.KEY] = {"id": "winter_roof", "by": head.id}
	Covenant.on_sleep(w, defs, pc)
	if _events(w, "covenant_broken").size() != 1:
		return "sleeping out in spring breaks nothing"
	while Clock.season(w.time, defs.config.calendar) != "winter":
		w.time += Clock.DAY
	Covenant.on_sleep(w, defs, pc)
	if _events(w, "covenant_broken").size() != 2:
		return "sleeping out in winter breaks it"
	var ar := Places.area(w, P).grow(2)
	var found := false
	for y in range(ar.position.y, ar.end.y):
		for x in range(ar.position.x, ar.end.x):
			if not found and w.dwelling_at(Vector2i(x, y)) != null and w.map.walkable(Vector2i(x, y)):
				pc.pos = Vector2i(x, y)
				found = true
	if w.dwelling_at(pc.pos) == null:
		return "found no dwelling at Brackenford to sleep in"
	wit.pos = pc.pos + Vector2i(0, 1)
	Covenant.on_sleep(w, defs, pc)
	if _events(w, "covenant_broken").size() != 2:
		return "sleeping under a roof breaks nothing"
	return ""


func villagers_mostly_keep_it() -> String:
	var w := _world()
	var head = Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, P)
	_pe(w, P).ai[Covenant.KEY] = {"id": "no_iron", "by": head.id}
	var folk := _folk(w, P, 20, ["steady", "caring"])
	for e in folk:
		e.ai["fit"] = 50
	var kept := 0
	var n := 0
	var t0 := w.time
	for d in 100:
		w.time = t0 + d * Clock.DAY
		for e in folk:
			n += 1
			if Covenant.keeps(w, defs, e, "smith"):
				kept += 1
	var share := float(kept) / float(n)
	if absf(share - Covenant.KEEP) > 0.03:
		return "kept on %.3f of days (KEEP %.2f)" % [share, Covenant.KEEP]
	if Covenant.keeps(w, defs, folk[0], "fell"):
		return "kept only against its own act"
	# Work.check: a villager on a day they keep it is refused smelting; the player never
	w.time = t0
	var keeper = null
	for e in folk:
		if Covenant.keeps(w, defs, e, "smith"):
			keeper = e
			break
	var why: String = Work.check(w, defs, keeper, "smelt_iron").why
	if not why.contains("covenant"):
		return "Work.check should give the covenant: %s" % why
	if Covenant.process_refusal(w, defs, w.pc_entity(), "smelt_iron") != "":
		return "the player is never held to it by the sim"
	# a misfit keeps it less
	for e in folk:
		e.ai["fit"] = -60
	kept = 0
	n = 0
	for d in 100:
		w.time = t0 + d * Clock.DAY
		for e in folk:
			n += 1
			if Covenant.keeps(w, defs, e, "smith"):
				kept += 1
	if absf(float(kept) / float(n) - Covenant.KEEP_MISFIT) > 0.05:
		return "a misfit keeps it on %.3f of days" % (float(kept) / float(n))
	return ""


func leaving_the_village() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	if Commands.apply(w, defs, {"type": "leave_village"}) != "":
		return "the player may leave"
	if Places.home_id(w, pc) != "" or pc.bed != null:
		return "left, no home and no bed: %s %s" % [Places.home_id(w, pc), pc.bed]
	if _events(w, "left_home").is_empty() or not w.homestead_history.any(func(ev): return ev.kind == "left_home"):
		return "left_home in the history"
	if Commands.apply(w, defs, {"type": "leave_village"}) == "":
		return "no village to leave a second time"
	# a bold villager who thinks nothing of their head leaves in time; a content one never
	var head = Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, P)
	var sour = _folk(w, P, 1, ["bold", "ambitious"], "Sour")[0]
	var glad = _folk(w, P, 1, ["steady", "caring"], "Glad")[0]
	_opinion(w, sour, head, -90.0)
	_opinion(w, glad, head, 40.0)
	glad.ai["fit"] = 40
	sour.ai[Covenant.CHALLENGED] = 1 << 20   # (no challenges here: villagers_challenge_rarely)
	var t0 := w.time
	var gone := -1
	for d in 400:
		w.time = t0 + d * Clock.DAY
		Covenant._npc_day(w, defs, P, Covenant._people(w, P), head)
		if gone < 0 and Places.home_id(w, sour) != P:
			gone = d
	if gone < 0:
		return "a bold villager thinking nothing of their head should leave in 400 days"
	if Places.home_id(w, glad) != P:
		return "a content villager never leaves"
	if not sour.ai.has("wandering"):
		return "the one who left wanders"
	print("  the sour one left on day %d" % gone)
	return ""


func a_test_of_wisdom() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var head = _pc_at(w, P)
	_set_bent(w, P, {"hearth": 0.6})
	if String(Covenant.test_of(w, defs, P).kind) != "wisdom":
		return "a caring village tests wisdom: %s" % [Covenant.test_of(w, defs, P)]
	var folk := _folk(w, P, 6, ["steady", "caring"])
	_pe(w, P).ai["head"] = head.id
	for e in folk:
		_opinion(w, e, pc, 40.0)
		_opinion(w, e, head, 0.0)
	_beside(w, pc, head)
	var why := Commands.apply(w, defs, {"type": "challenge_head", "of": head.id})
	if why != "":
		return "the challenge: %s" % why
	var ev: Array = _events(w, "challenged")
	if ev.is_empty() or not bool(ev[-1].data.won) or String(ev[-1].data.test) != "wisdom":
		return "liked better, the player wins: %s" % [ev]
	if int(_pe(w, P).ai.get("head", -1)) != pc.id or Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, P) != pc:
		return "won, the player heads it"
	if not w.homestead_history.any(func(x): return x.kind == "challenged"):
		return "kept in the history"
	if Commands.apply(w, defs, {"type": "challenge_head", "of": head.id}) == "":
		return "the head can't be challenged by one who isn't... (and the player heads it now)"
	# lost: the village thinks less of them
	_pe(w, P).ai["head"] = head.id
	pc.ai.erase(Covenant.CHALLENGED)
	for e in folk:
		_opinion(w, e, pc, -40.0)
		_opinion(w, e, head, 20.0)
	var hr := Social.opinion(w, head.id, pc.id)
	why = Commands.apply(w, defs, {"type": "challenge_head", "of": head.id})
	ev = _events(w, "challenged")
	if why != "" or bool(ev[-1].data.won):
		return "disliked, the player loses: %s %s" % [why, ev[-1]]
	if absf(Social.opinion(w, folk[0].id, pc.id) - (-40.0 - Covenant.LOSE_REGARD)) > 0.01:
		return "lost, the village thinks less of them: %.1f" % Social.opinion(w, folk[0].id, pc.id)
	if absf(Social.opinion(w, head.id, pc.id) - (hr - Covenant.HEAD_REGARD)) > 0.01:
		return "lost, the head thinks less of them"
	if Commands.apply(w, defs, {"type": "challenge_head", "of": head.id}) == "":
		return "a rest between challenges"
	return ""


func a_test_of_skill() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var head = _pc_at(w, P)
	_set_bent(w, P, {"hunting": 0.6})
	var t := Covenant.test_of(w, defs, P)
	if String(t.kind) != "skill" or String(t.skill) != "hunting":
		return "the woods test hunting: %s" % [t]
	if not Covenant.test_words(defs, t).contains("hunting"):
		return "words: %s" % Covenant.test_words(defs, t)
	_pe(w, P).ai["head"] = head.id
	_beside(w, pc, head)
	pc.skills["hunting"] = 0.0
	head.skills["hunting"] = 60.0
	Commands.apply(w, defs, {"type": "challenge_head", "of": head.id})
	var ev: Array = _events(w, "challenged")
	if ev.is_empty() or bool(ev[-1].data.won) or String(ev[-1].data.get("skill", "")) != "hunting":
		return "the worse hunter loses: %s" % [ev]
	pc.ai.erase(Covenant.CHALLENGED)
	pc.skills["hunting"] = 60.0
	head.skills["hunting"] = 0.0
	Commands.apply(w, defs, {"type": "challenge_head", "of": head.id})
	ev = _events(w, "challenged")
	if not bool(ev[-1].data.won) or int(_pe(w, P).ai.get("head", -1)) != pc.id:
		return "the better hunter wins and heads it: %s" % [ev[-1]]
	return ""


func a_fight_to_the_death() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var head = _pc_at(w, P)
	_set_bent(w, P, {"warlike": 0.6})
	if String(Covenant.test_of(w, defs, P).kind) != "fight":
		return "fighters fight"
	_pe(w, P).ai["head"] = head.id
	var by = _folk(w, P, 1, ["bold", "steady"], "Bystander")[0]
	Inventory.add(pc.inventory, "iron_spear", 1)
	w.ledger_change("iron_spear", 1)
	pc.attributes["strength"] = 16
	pc.hp = 12
	pc.hp_max = 12
	head.hp = 1
	head.attributes["strength"] = 3
	_beside(w, pc, head)
	by.tier = 1
	by.pos = head.pos + Vector2i(0, 1) if w.map.walkable(head.pos + Vector2i(0, 1)) else head.pos + Vector2i(0, -1)
	_opinion(w, by, head, 80.0)
	Combat.set_stance(w, defs, pc, "aggressive", "melee")
	var why := Commands.apply(w, defs, {"type": "challenge_head", "of": head.id})
	if why != "":
		return "the challenge: %s" % why
	if not Covenant.pair(w, pc, head) or not Covenant.pair(w, head, pc):
		return "both in the fight to the death"
	var joined := false
	for i in 2000:
		Sim.step(w, defs)
		if not by.combat.is_empty() and int(by.combat.get("target", -1)) == pc.id:
			joined = true
		if not _events(w, "challenged").is_empty():
			break
	var ev: Array = _events(w, "challenged")
	if ev.is_empty():
		return "the fight should be settled (head alive %s, pc alive %s, pc combat %s)" % [head.alive, pc.alive, pc.combat]
	if joined:
		return "nobody else joins a fight to the death"
	if not bool(ev[-1].data.won) or head.alive or int(_pe(w, P).ai.get("head", -1)) != pc.id:
		return "the head should lie dead and the player head it: %s alive %s" % [ev[-1], head.alive]
	if pc.ai.has(Covenant.DUEL):
		return "the mark is cleared"
	if not _events(w, "morale_broke").filter(func(x): return int(x.who[0]) == head.id).is_empty():
		return "neither breaks"
	# away from the player: settled at once, the loser dead
	var w2 := _world()
	var h2 = Lazy.l("res://sim/systems/trouble.gd").decider(w2, defs, "eastmere")
	_set_bent(w2, "eastmere", {"warlike": 0.6})
	var c2 = _folk(w2, "eastmere", 1, ["bold", "ambitious"], "Rival")[0]
	c2.tier = 2
	h2.tier = 2
	var r := Covenant.challenge(w2, defs, c2, h2, false)
	if r != "":
		return "away: %s" % r
	var e2: Array = _events(w2, "challenged")
	if e2.is_empty() or (c2.alive == h2.alive):
		return "away, one of them dies: %s %s %s" % [e2, c2.alive, h2.alive]
	return ""


func villagers_challenge_rarely() -> String:
	var w := _world()
	var head = Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, P)
	_set_bent(w, P, {"hearth": 0.6})
	var rivals := _folk(w, P, 2, ["bold", "ambitious"], "Rival")
	var meek := _folk(w, P, 4, ["timid", "caring"], "Meek")
	for e in rivals + meek:
		_opinion(w, e, head, -60.0)
		e.ai["fit"] = 50   # (and no leaving: they fit)
	for e in rivals + meek:
		_opinion(w, e, head, -25.0)   # (above the leaving push)
	var t0 := w.time
	var year := Clock.year_seconds(defs.config.calendar) / Clock.DAY
	for d in 10 * year:
		w.time = t0 + d * Clock.DAY
		var h = Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, P)
		Covenant._npc_day(w, defs, P, Covenant._people(w, P), h)
	var ev := _events(w, "challenged")
	print("  %d challenges in ten years" % ev.size())
	if ev.is_empty() or ev.size() > 20:
		return "a few challenges in ten years: %d" % ev.size()
	for x in ev:
		var who = w.entities.get(int(x.who[0]))
		if who == null or not who.name.begins_with("Rival"):
			return "only the bold and ambitious challenge: %s" % [x]
	if w.homestead_history.filter(func(x): return x.kind == "challenged").size() != ev.size():
		return "each kept in the history"
	# never the player, as head, to a fight
	var w2 := _world()
	var pc = w2.pc_entity()
	var home := Places.home_id(w2, pc)
	_pe(w2, home).ai["head"] = pc.id
	_set_bent(w2, home, {"warlike": 0.6})
	var r2 := _folk(w2, home, 2, ["bold", "ambitious"], "Rival")
	for e in r2:
		_opinion(w2, e, pc, -80.0)
		e.ai["fit"] = 50
	for d in 10 * year:
		w2.time = t0 + d * Clock.DAY
		Covenant._npc_day(w2, defs, home, Covenant._people(w2, home), pc)
	if not _events(w2, "challenged").is_empty() or not pc.alive:
		return "the player, heading a warlike village, is never challenged to a fight"
	return ""


func it_saves_and_costs_little() -> String:
	var w := _world()
	var head = Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, P)
	_pe(w, P).ai[Bent.DECLARED] = {"theme": "warlike", "by": head.id}
	Covenant.day(w, defs)
	var c := Covenant.of(w, P)
	var pc = w.pc_entity()
	pc.ai[Covenant.BROKE] = {"p": P, "n": 2, "t": w.time}
	pc.ai[Covenant.CHALLENGED] = Clock.day(w.time)
	var d := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "check"))), defs)
	if d.world == null:
		return "loads"
	var w2 = d.world
	if Covenant.of(w2, P) != c or c == "":
		return "the covenant round-trips: %s %s" % [c, Covenant.of(w2, P)]
	if int(w2.pc_entity().ai.get(Covenant.BROKE, {}).get("n", 0)) != 2:
		return "the breakings round-trip"
	var t0 := Time.get_ticks_usec()
	for i in 50:
		Covenant.day(w, defs)
	var per := float(Time.get_ticks_usec() - t0) / 50.0
	print("  Covenant.day: %.2f ms a day (%d places)" % [per / 1000.0, w.map.places.size()])
	if per > 20000.0:
		return "the day's turn should cost little: %.1f ms" % (per / 1000.0)
	t0 = Time.get_ticks_usec()
	for i in 2000:
		Covenant.act(w, defs, pc, "smith")
		Covenant.on_work(w, defs, pc, "gather_berries")
	var per_act := float(Time.get_ticks_usec() - t0) / 4000.0
	print("  an act asked: %.1f µs" % per_act)
	return ""


## 0.99 (banished_driven_off; the designer: "a village should set on a banished person to drive them
## off, not fight to the death"): set upon inside the village, they are beaten and run, and live.
func the_banished_are_driven_off() -> String:
	var w := _world()
	var folk := _folk(w, P, 2, ["bold", "steady"], "Guard")
	var f = folk[0]
	var v = folk[1]
	for e in folk:
		e.attributes["strength"] = 14 if e == f else 8
	Inventory.add(f.inventory, "spear", 1)
	w.ledger_change("spear", 1)
	f.stance = {"intent": "aggressive", "method": "melee"}
	_beside(w, f, v)
	v.hp = 0   # (worn down already: the first blows go into Strength, where a full blow would kill)
	v.attributes["strength"] = 4
	Lazy.l("res://sim/systems/bent.gd").drive_out(w, defs, v, P, f)
	if _events(w, "set_upon").is_empty():
		return "set upon, found in the village by day"
	var t_end := w.time + 2 * Clock.HOUR
	while w.time < t_end and (not f.combat.is_empty() or not v.combat.is_empty()):
		Sim.run(w, defs, Clock.MINUTE)
	if not v.alive:
		return "driven off, not killed: %s" % [w.events.filter(func(ev): return ev.kind in ["killed", "died"]).map(func(ev): return ev.data)]
	if _events(w, "subdued").is_empty() and _events(w, "fled").is_empty():
		return "beaten and run: %d blows" % _events(w, "attacked").size()
	return ""


## 0.99 (playtest: "Caireann turns up, Verity attacks Caireann to drive her out of the village, Fintan
## attacks Verity, I protect Verity... most players will just be confused"): each fight's start says
## why (Combat.why_engaged), in words the screen toasts (EventText.fight_why); someone the village
## drove out taken back in says so too (EventText.taken_back).
func a_fight_says_why_it_began() -> String:
	var ET = load("res://view/event_text.gd")
	var w := _world()
	var folk := _folk(w, P, 3, ["bold", "steady"], "Folk")
	var verity = folk[0]
	var cair = folk[1]
	var fintan = folk[2]
	var pc = w.pc_entity()
	_beside(w, verity, cair)
	_beside(w, fintan, cair)
	_beside(w, pc, verity)
	Lazy.l("res://sim/systems/bent.gd").drive_out(w, defs, cair, P, verity)
	var su := _events(w, "set_upon")
	if su.is_empty():
		return "set upon"
	verity = w.entities[int(su[-1].who[0])]   # (whichever fighter of the village went for her)
	_beside(w, fintan, cair)
	_beside(w, pc, verity)
	var ev = _engaged(w, verity, cair)
	if ev == null or String(ev.data.get("why", "")) != "drive_out":
		return "driving out: %s" % [ev]
	var line: String = ET.fight_why(ev, w, defs)
	if line != "%s drives %s out of %s." % [verity.name, cair.name, ET._place(w, P)]:
		return "driving out, in words: %s" % line
	Combat.engage(w, defs, fintan, verity)
	ev = _engaged(w, fintan, verity)
	if ev == null or String(ev.data.get("why", "")) != "defend" or int(ev.data.get("ally", -1)) != cair.id:
		return "defending an ally: %s" % [ev]
	line = ET.fight_why(ev, w, defs)
	if line != "%s protects %s, and attacks %s." % [fintan.name, cair.name, verity.name]:
		return "defending, in words: %s" % line
	Combat.engage(w, defs, pc, fintan)
	ev = _engaged(w, pc, fintan)
	line = ET.fight_why(ev, w, defs) if ev != null else ""
	if line != "You protect %s, and attack %s." % [verity.name, fintan.name]:
		return "the player defending, in words: %s (%s)" % [line, ev]
	var w2 := _world()
	var two := _folk(w2, P, 2, ["bold", "steady"], "Raid")
	var pc2 = w2.pc_entity()
	two[1].ai["raid"] = {"stage": "going", "place": P}
	_beside(w2, pc2, two[1])
	Combat.engage(w2, defs, pc2, two[1])
	ev = _engaged(w2, pc2, two[1])
	line = ET.fight_why(ev, w2, defs) if ev != null else ""
	if line != "You attack %s, who is raiding %s." % [two[1].name, ET._place(w2, P)]:
		return "attacking a raider, in words: %s (%s)" % [line, ev]
	Combat.engage(w2, defs, two[0], pc2)
	ev = _engaged(w2, two[0], pc2)
	if ev != null and ev.data.has("why") and String(ev.data.why) != "defend":
		return "a plain fight has no reason given: %s" % [ev.data]
	var back := {"kind": "moved_in", "who": [cair.id, fintan.id], "data": {"from": "", "to": P, "far": "", "s": 0, "banned": 1}}
	line = ET.taken_back(back, w, defs)
	if line != "%s has taken %s back into %s, though the village drove them out." % [fintan.name, cair.name, ET._place(w, P)]:
		return "taken back in, in words: %s" % line
	if ET.taken_back({"kind": "moved_in", "who": [cair.id, fintan.id], "data": {"to": P}}, w, defs) != "":
		return "nothing said of an ordinary move"
	print("  " + " / ".join(PackedStringArray([ET.fight_why(_engaged(w, verity, cair), w, defs), ET.fight_why(_engaged(w, fintan, verity), w, defs),
			ET.fight_why(_engaged(w, pc, fintan), w, defs), line])))
	return ""


func _engaged(w: World, a, t):
	for i in range(w.events.size() - 1, -1, -1):
		var ev: Dictionary = w.events[i]
		if ev.kind == "engaged" and int(ev.who[0]) == a.id and int(ev.who[1]) == t.id:
			return ev
	return null
