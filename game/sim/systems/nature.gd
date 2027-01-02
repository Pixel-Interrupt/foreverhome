extends RefCounted
## The player's nature, earned (0.54.2). The player, head of their village on 0.54.0, read on its sheet
## "you, who head it, are lazy and timid": the player's two traits were never chosen, only hashed
## from their id as anyone's are (Traits.of). Asked what the player should have: "Traits come from
## what you actually do: fight a lot and you become bold, work little and you become lazy. Shown on
## the Character sheet as they form."
##
## So the player starts with no traits and earns them from what they do. Each deed (vocab
## NATURE_DEEDS; points in config `nature.deeds`) adds to a trait's tally, `ai.trait_marks`
## {trait: hundredths of a point, whole numbers}, read from what already happens:
##  - the event log, an hour at a time (`hour`): fights stood, run from (`ran_from_fight`, written
##    by Combat._end for the player alone), beasts hunted, raids turned
##    back, tribute paid or refused; the sick tended, food and gifts given, guests put up, strangers
##    taken in, promises kept or let lapse; ruins searched, plans, spells, lore and skills learned,
##    experiments; buildings raised, aims reached, big trades; being asked to do one's share;
##  - new ground seen (`explored`, from Explore.look), work for the household (`worked`, from
##    Share.credit), skills passing a milestone (the day's turn);
##  - an idle hour (`hour`): by day, awake, standing in one place with nothing done while the
##    household wants something; and a steady day (`day`): `steady.hours` of work, in a row.
## Points fade `decay_season` a season (laid at the day's turn by the days gone, so a skip catches
## up) and stop at `cap`: who you are now counts most. A trait is held (in `ai.traits`, where every
## reader of traits finds it: Stances, Purpose, Leanings, Bent's view, Share, Team...) once it has
## `hold` points and leads its opposite by `margin`; held, it stays while it has `keep` and its
## opposite hasn't overtaken it. At most `max_held`, the strongest. Holding one and losing one are
## each an event (`nature` {trait, held 1|0}), in the history.
##
## Who: the player (`begin` at founding, succession, a newcomer; `ensure` on load and hourly for a
## player without it). A player whose traits were only hashed has them cleared once (the tally's
## presence is the mark); traits from map.json are kept, as points at `hold`. Someone who steps back
## from being the player (a newcomer, a skip) keeps what they held (`step_back`), and Traits.of fills
## the rest from their id as for anyone. NPCs are untouched.
## 1.6 (pick_your_traits; the designer: "so if I want to do a hermit run I don't have to hope for that
## personality roll... if the villagers have two, let players pick up to two, but one or none. Traits the
## player picks are there for life, same as villagers"): the traits picked as a character is made
## (`choose`, `ai.trait_chosen`, at most `max_held`, never two opposites) are held first and for good,
## whatever the tally says; a place left empty is earned as above, and never by a picked one's opposite.
## No draws on world.rng. No format change: `ai.trait_marks` and `ai.nature` are free-form whole
## numbers.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const MARKS := "trait_marks"   # {trait: hundredths}
const KEY := "nature"          # {c: events before this time are counted, d: the day decay was laid, w/wh: work today / at the last hour (hundredths of hours),
                               #  i: idle run (hours), ip: [x, y] at the last hour, id/in: the day and idle points that day, s: steady run (days),
                               #  x: cells seen not yet a point, sk: {skill: milestones}, n: {deed: times}, ran: when they last ran from a fight}
const CHOSEN := "trait_chosen" # 1.6: [trait]: picked as the character was made, held for life
const NONE := {}
const FIGHT_ACTS := ["joined", "struck", "wounded", "killed", "covered"]


static func cfg(defs) -> Dictionary:
	return defs.config.get("nature", NONE)


static func earned(e) -> bool:
	return e != null and e.ai.has(MARKS)


## Someone becomes the player with a nature still to earn (a new world, an heir, a newcomer).
static func begin(world, e) -> void:
	if e == null:
		return
	if not e.ai.has(MARKS):
		e.ai[MARKS] = {}
	e.ai[KEY] = {"c": world.time, "d": Clock.day(world.time)}


## Whether two traits can't be held together (either names the other its opposite).
static func clash(defs, a: String, b: String) -> bool:
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	return a != b and (String(Traits.def_of(defs, a).get("opposite", "")) == b or String(Traits.def_of(defs, b).get("opposite", "")) == a)


## What of `picks` a character can be made with, in order: traits there are, each once, none with its
## opposite, `max_held` at most.
static func allowed(defs, picks) -> Array:
	var out := []
	if not picks is Array:
		return out
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	for t in picks:
		if not t is String or t in out or Traits.def_of(defs, t).is_empty() or out.size() >= int(cfg(defs).get("max_held", 2)):
			continue
		if out.any(func(o): return clash(defs, o, t)):
			continue
		out.append(t)
	return out


## The traits the player picked for a character being made (World._apply_pc_opts, Newcomer.make).
static func choose(defs, e, picks) -> void:
	var got := allowed(defs, picks)
	if got.is_empty():
		return
	e.ai[CHOSEN] = got
	e.ai["traits"] = got.duplicate()


static func chosen(e) -> Array:
	return e.ai.get(CHOSEN, [])


## The player as they should be: a player from before 0.54.2 (or one set by a tool) has the traits
## hashed for them cleared, once; map.json's are kept as earned points.
static func ensure(world, defs) -> void:
	var pc = world.entities.get(world.pc)
	if pc == null or pc.kind != "person" or pc.ai.has(MARKS):
		return
	var marks := {}
	if pc.ai.get("traits_from_map", false):
		for t in pc.ai.get("traits", []):
			marks[String(t)] = roundi(float(cfg(defs).get("hold", 15)) * 100.0)
	elif chosen(pc).is_empty():
		pc.ai.erase("traits")
	pc.ai[MARKS] = marks
	pc.ai[KEY] = {"c": world.time, "d": Clock.day(world.time)}


## On load (Codec.from_dict).
static func on_load(world, defs) -> void:
	ensure(world, defs)


## What `e` holds now (before they step back from being the player; after a skip they are
## already one of the world's people, with what they kept).
static func held(e) -> Array:
	return e.ai.get("traits", []).duplicate()


## `e` was the player and is one of the world's people now (their `ai` just wiped): they keep what
## they had come to be; Traits.of draws the rest from their id.
static func step_back(e, kept: Array) -> void:
	if not kept.is_empty():
		e.ai["traits"] = kept.duplicate()


# --- the tally ---------------------------------------------------------------------------------

static func _state(e) -> Dictionary:
	if not e.ai.has(KEY):
		e.ai[KEY] = {}
	return e.ai[KEY]


## A deed done: its traits' points x `times`, counted `count` times on the sheet.
static func add(world, defs, e, deed: String, times := 1.0, count := 1) -> void:
	var c := cfg(defs)
	var d: Dictionary = c.get("deeds", NONE).get(deed, NONE)
	if d.is_empty() or times <= 0.0 or not earned(e):
		return
	var marks: Dictionary = e.ai[MARKS]
	var top := roundi(float(c.cap) * 100.0)
	for t in d.traits:
		marks[t] = mini(top, int(marks.get(t, 0)) + roundi(float(d.traits[t]) * times * 100.0))
	var st := _state(e)
	var n: Dictionary = st.get("n", {})
	n[deed] = int(n.get(deed, 0)) + count
	st["n"] = n


## Hours of work for the household (Share.credit): the steady day and the idle hour read it.
static func worked(world, e, hours: float) -> void:
	if e == null or e.id != world.pc or not earned(e):
		return
	var st := _state(e)
	st["w"] = int(st.get("w", 0)) + roundi(hours * 100.0)


## New ground seen (Explore.look): a point of curious every `explore_cells` cells.
static func explored(world, defs, cells: int) -> void:
	var pc = world.entities.get(world.pc)
	if cells <= 0 or not earned(pc) or world.skipping:
		return
	var st := _state(pc)
	var per := maxi(1, int(cfg(defs).get("explore_cells", 150)))
	var x := int(st.get("x", 0)) + cells
	if x >= per:
		add(world, defs, pc, "explored", float(x / per), x / per)
		x = x % per
	st["x"] = x


## Once a game hour (Sim.step): the hour's events, and whether it was idled away.
static func hour(world, defs) -> void:
	if cfg(defs).is_empty() or world.skipping:
		return
	ensure(world, defs)
	var pc = world.pc_entity()
	if pc == null or not pc.alive:
		return
	var st := _state(pc)
	var since := int(st.get("c", world.time))
	var evs := []
	var i: int = world.events.size() - 1
	while i >= 0 and int(world.events[i].t) >= since:
		if int(world.events[i].t) < world.time:
			evs.append(world.events[i])
		i -= 1
	st["c"] = world.time
	for k in range(evs.size() - 1, -1, -1):
		_read(world, defs, pc, evs[k])
	_idle_hour(world, defs, pc, st)
	update(world, defs, pc)


## Once a day (Sim's day turn, before the household's reckoning): the steady run, skill
## milestones, and the fading.
static func day(world, defs) -> void:
	var c := cfg(defs)
	if c.is_empty():
		return
	ensure(world, defs)
	var pc = world.pc_entity()
	if pc == null or not pc.alive:
		return
	var st := _state(pc)
	if not world.skipping:
		var sc: Dictionary = c.get("steady", NONE)
		var hours := float(st.get("w", 0)) / 100.0
		var Share = Lazy.l("res://sim/systems/share.gd")
		var off: bool = Share.expect(world, defs, pc) < 0.5 or Share.away(world, pc)
		if hours >= float(sc.get("hours", 4)):
			var s := int(st.get("s", 0)) + 1
			st["s"] = s
			if s >= int(sc.get("from_days", 3)):
				add(world, defs, pc, "steady_day", 2.0 if s >= int(sc.get("more_from", 10)) else 1.0)
		elif not off:
			st["s"] = 0
		_milestones(world, defs, pc, st)
	st["w"] = 0
	st["wh"] = 0
	_fade(world, defs, pc, st)
	update(world, defs, pc)


static func _milestones(world, defs, pc, st: Dictionary) -> void:
	var every := maxi(1, int(cfg(defs).get("milestone_every", 5)))
	var sk: Dictionary = st.get("sk", {})
	var first := not st.has("sk")
	var ids: Array = pc.skills.keys()
	ids.sort()
	for s in ids:
		var m := int(floorf(float(pc.skills[s]) / float(every)))
		if not sk.has(s):
			sk[s] = m   # (the first sight of a skill counts from where it stands)
			continue
		if m > int(sk[s]):
			if not first:
				add(world, defs, pc, "skill_milestone", float(m - int(sk[s])), m - int(sk[s]))
			sk[s] = m
	st["sk"] = sk


static func _fade(world, defs, pc, st: Dictionary) -> void:
	var today := Clock.day(world.time)
	var last := int(st.get("d", today))
	st["d"] = today
	if today <= last:
		return
	var per_season: float = float(cfg(defs).get("decay_season", 0.08))
	var f: float = pow(1.0 - per_season, float(today - last) / float(maxi(1, int(defs.config.calendar.season_days))))
	var marks: Dictionary = pc.ai[MARKS]
	for t in marks.keys():
		var v := floori(float(marks[t]) * f)
		if v <= 0:
			marks.erase(t)
		else:
			marks[t] = v


## An idle hour: by day, awake, in one place, nothing done for the household, no fight, while
## the household wants something; past the `grace` hours of a run, each is a point of lazy.
static func _idle_hour(world, defs, pc, st: Dictionary) -> void:
	var ic: Dictionary = cfg(defs).get("idle", NONE)
	var w := int(st.get("w", 0))
	var here: Array = [pc.pos.x, pc.pos.y] if pc.pos != null else []
	var idle := false
	if pc.tier == 1 and pc.pos != null and pc.action == null and not pc.in_break and (not pc.combat is Dictionary or pc.combat.is_empty()) \
			and w == int(st.get("wh", -1)) and here == st.get("ip", []):
		var dl: Array = Clock.daylight_hours(world.time, defs.config.calendar)
		var h := float(world.time % Clock.DAY) / float(Clock.HOUR)
		var Share = Lazy.l("res://sim/systems/share.gd")
		idle = h - 1.0 >= float(dl[0]) and h <= float(dl[1]) and Share.expect(world, defs, pc) >= 0.5 and not Share.away(world, pc)
	st["wh"] = w
	st["ip"] = here
	if not idle:
		st["i"] = 0
		return
	var run := int(st.get("i", 0)) + 1
	st["i"] = run
	if run <= int(ic.get("grace", 3)):
		return
	var today := Clock.day(world.time)
	if int(st.get("id", -1)) != today:
		st["id"] = today
		st["in"] = 0
	if int(st.get("in", 0)) >= int(ic.get("most_a_day", 4)):
		return
	if Lazy.l("res://sim/systems/priorities.gd").of(world, defs, pc).is_empty():
		return   # nothing wanting doing at home (or no home): idle, not lazy
	st["in"] = int(st.get("in", 0)) + 1
	add(world, defs, pc, "idle_hour")


# --- the event log ------------------------------------------------------------------------------

static func _danger(defs, kind) -> bool:
	var k := String(kind) if kind != null else ""
	if k == "" or not defs.has("animals", k):
		return false
	var d: Dictionary = defs.get_def("animals", k)
	return bool(d.get("hostile", false)) or bool(d.get("at_bay", false))


static func _at(who: Array, i: int) -> int:
	return int(who[i]) if who.size() > i else -1


## What one event says the player did.
static func _read(world, defs, pc, ev: Dictionary) -> void:
	var who: Array = ev.get("who", [])
	if who.is_empty():
		return
	var me: int = pc.id
	var first := _at(who, 0)
	var second := _at(who, 1)
	var d: Dictionary = ev.get("data", NONE)
	var k := String(ev.kind)
	match k:
		"ran_from_fight":   # (Combat._end: the player left a fight on Flee by choice)
			if first == me:
				_state(pc)["ran"] = int(ev.t)
				add(world, defs, pc, "fled")
		"fight":
			if not who.has(me):
				return
			var ran := int(_state(pc).get("ran", -1))
			if ran >= int(d.get("start", 0)) and ran <= int(d.get("end", 0)) + 1800:   # (Fights.GAP: a flight takes a while to get clear)
				return   # (a fight run from is not a fight stood)
			var acted := false
			for line in d.get("lines", []):
				if line.size() < 2 or not (line[1] is int or line[1] is float) or int(line[1]) != me:   # (0.58: an "idle" line holds a list of ids: on the player's day-158 world it stopped the reading with a script error)
					continue
				if String(line[0]) == "fled":
					return   # (running is told by `fled`)
				if String(line[0]) in FIGHT_ACTS:
					acted = true
			if acted:
				add(world, defs, pc, "fight_stood")
		"engaged":
			if first == me and _danger(defs, d.get("victim_animal", "")):
				add(world, defs, pc, "fight_started")
		"hunted":
			if first == me and _danger(defs, d.get("animal", "")):
				add(world, defs, pc, "hunted_danger")
		"raid_foiled":
			if who.has(me):
				add(world, defs, pc, "raid_foiled")
		"tribute_refused", "demand_refused":
			if first == me and not bool(d.get("lapsed", false)):
				add(world, defs, pc, "stood_firm")
		"rallied", "fled", "morale_broke", "gave_ground", "paid_tribute", "handed_over", "searched_ruin", "learned_plan", "learned_spell", "learned_lore", \
				"pledge_kept", "lent_a_hand", "plea_given", "asked_share":
			if first == me:
				add(world, defs, pc, k)
		"learned_recipe":   # 0.68: a recipe or a building's plan learned (systems/knowledge.gd): the deed a plan learned was
			if first == me:
				add(world, defs, pc, "learned_plan")
		"treated", "knitted":
			if second == me and first != me:
				add(world, defs, pc, "treated")
		"dosed":
			if second == me and first != me:
				add(world, defs, pc, "dosed")
		"mended":
			if first == me and int(d.get("thanked", 0)) > 0:
				add(world, defs, pc, "mended_theirs")
		"raided":   # 1.5 (the greedy trait): goods taken from a village by the player, or a band they led
			if first == me:
				add(world, defs, pc, "robbed")
		"given_food":
			if first == me and second != me:
				add(world, defs, pc, "gave_food")
		"sent_food":
			if first == me:
				add(world, defs, pc, "gave_food")
		"gift":
			if first == me and second != me:
				add(world, defs, pc, "gift")
		"traded":
			if first != me:
				return
			var give: Dictionary = d.get("give", NONE)
			var take: Dictionary = d.get("take", NONE)
			if take.is_empty() and not give.is_empty():
				add(world, defs, pc, "gift")
			elif _worth(defs, give) + _worth(defs, take) >= float(cfg(defs).get("big_trade", 20)):
				add(world, defs, pc, "big_trade")
		"help_answered":
			if first != me:
				return
			match String(d.get("choice", "")):
				"give", "little":
					add(world, defs, pc, "gave_food")
				"no":
					add(world, defs, pc, "refused_ask")
				"lapse":
					add(world, defs, pc, "ask_lapsed")
		"petition_lapsed":
			if first == me:
				add(world, defs, pc, "ask_lapsed")
		"hosted":
			if second == me and first != me and String(d.get("what", "")) == "bed":
				add(world, defs, pc, "hosted")
		"fostered":
			if first == me and int(d.get("yes", 0)) > 0:
				add(world, defs, pc, "fostered")
		"took_in":
			if first == me:
				add(world, defs, pc, "took_in")
		"taken_in":
			if second == me and first != me:
				add(world, defs, pc, "took_in")
		"kept_word":
			if first == me:
				add(world, defs, pc, "kept_word")
		"pledge_broken", "promise_broken":
			if first == me:
				add(world, defs, pc, "let_down")
		"discovered":
			if first == me:
				var n := mini(int(cfg(defs).get("discovered_most", 2)), d.get("keys", []).size())
				add(world, defs, pc, "discovered", float(n), n)
		"learned":
			if first == me:
				add(world, defs, pc, "learned_skill")
		"taught":
			if second == me:
				add(world, defs, pc, "lesson")
		"experiment_failed":
			if first == me:
				add(world, defs, pc, "experimented")
		"built":
			if first == me and not bool(defs.get_def("structures", String(d.get("type", ""))).get("makeshift", false)):   # (1.1: a camp thing is no building raised)
				var c := cfg(defs)
				var hrs := _labour(defs, d)
				var pts := minf(float(c.get("built_most", 6)), hrs / maxf(0.1, float(c.get("built_hours", 10))))
				add(world, defs, pc, "built", pts)
		"achieved":
			if first == me:
				add(world, defs, pc, "aim_achieved")


static func _worth(defs, items: Dictionary) -> float:
	var Trade = Lazy.l("res://sim/systems/trade.gd")
	var w := 0.0
	for it in items:
		w += float(Trade.base_worth(defs, String(it))) * float(items[it])
	return w


static func _labour(defs, d: Dictionary) -> float:
	var to := String(d.get("type", ""))
	if not defs.has("structures", to):
		return 0.0
	if String(d.get("from", "")) != "":
		return float(Lazy.l("res://sim/systems/upgrades.gd").labour_hours(defs, String(d.from), to))
	return float(defs.get_def("structures", to).get("build", NONE).get("labour_hours", 0.0))


# --- holding ------------------------------------------------------------------------------------

static func opposite(defs, t: String) -> String:
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	var o := String(Traits.def_of(defs, t).get("opposite", ""))
	if o != "":
		return o
	for x in Traits.list(defs):
		if String(x.get("opposite", "")) == t:
			return String(x.id)
	return ""


## The traits the tally says `e` holds, strongest first.
static func holding(defs, e) -> Array:
	var c := cfg(defs)
	var marks: Dictionary = e.ai.get(MARKS, NONE)
	var was: Array = e.ai.get("traits", [])
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	var cands := []
	var idx := 0
	for td in Traits.list(defs):
		var t := String(td.id)
		idx += 1
		var p := float(marks.get(t, 0)) / 100.0
		if p <= 0.0:
			continue
		var opp := opposite(defs, t)
		var po := float(marks.get(opp, 0)) / 100.0 if opp != "" else 0.0
		var had: bool = t in was
		var ok: bool = (p >= float(c.keep) and p >= po) if had else (p >= float(c.hold) and p - po >= float(c.margin))
		if ok:
			cands.append([p + (float(c.stick) if had else 0.0), idx, t])
	cands.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array = chosen(e).duplicate()
	for cd in cands:
		if out.size() >= int(c.max_held):
			break
		if cd[2] in out or out.any(func(o): return clash(defs, o, cd[2])):
			continue
		out.append(cd[2])
	return out


## The traits held set from the tally; each one gained or lost told once.
static func update(world, defs, e) -> void:
	if not earned(e) or cfg(defs).is_empty():
		return
	var was: Array = e.ai.get("traits", [])
	var now := holding(defs, e)
	for t in now:
		if not t in was:
			world.record("nature", [e.id], {"trait": t, "held": 1}, true)
	for t in was:
		if not t in now:
			world.record("nature", [e.id], {"trait": String(t), "held": 0}, true)
	e.ai["traits"] = now


# --- for the screen -----------------------------------------------------------------------------

## Each trait with points, strongest first: {id, label, pts, held, chosen, forming, of, deeds: [[n, words]]}. 1.6: one
## that can never be held is left out (a picked one's opposite; any other, once both places are picked).
static func standing(defs, e) -> Array:
	var c := cfg(defs)
	var out := []
	if not earned(e) or c.is_empty():
		return out
	var marks: Dictionary = e.ai[MARKS]
	var held_now: Array = e.ai.get("traits", [])
	var mine := chosen(e)
	var n: Dictionary = e.ai.get(KEY, NONE).get("n", NONE)
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	for td in Traits.list(defs):
		var t := String(td.id)
		var p := float(marks.get(t, 0)) / 100.0
		if p < 0.5 and not t in held_now:
			continue
		if not t in held_now and (mine.size() >= int(c.max_held) or mine.any(func(o): return clash(defs, o, t))):
			continue
		var deeds := []
		for dk in c.deeds:
			if c.deeds[dk].traits.has(t) and int(n.get(dk, 0)) > 0:
				var cnt := int(n[dk])
				deeds.append([cnt, "%d %s" % [cnt, String(c.deeds[dk].one if cnt == 1 else c.deeds[dk].many)]])
		deeds.sort_custom(func(a, b): return a[0] > b[0])
		out.append({"id": t, "label": String(td.get("label", t)), "pts": p, "held": t in held_now, "chosen": t in mine,
				"forming": p >= float(c.forming), "of": float(c.hold), "deeds": deeds.map(func(x): return x[1])})
	out.sort_custom(func(a, b): return (a.held and not b.held) or (a.held == b.held and a.pts > b.pts))
	return out
