extends RefCounted
## Purpose: life goals (0.31+; design 4.3 tier 5, self-actualisation: "every character has
## personal life goals... NPC goals are generated; the PC picks from options. Goal types are
## data.").
##
## A person's goal is `ai.aim` (not `ai.goal`, which is the AI's goal of the moment) {"id": goal id, "skill": for skill goals, "since": t}. Its
## progress (0..1) is read off the world by the goal's `kind` (GOAL_KINDS): a skill's level,
## bonds of a type, children, buildings raised, spells known. Reached, it is recorded
## (`achieved`, in the history), lifts mood for a while (a moodlet), earns a little regard
## from those who think well of them, and is remembered (`ai.achieved` [{id, t}]); then a
## new goal is taken up. The Purpose need (driver `from_goal`) settles toward a base plus
## progress, and high for `achieved_days` after one is reached. Villagers pick by the data's
## weights (`world.rng`); the player chooses on the Character sheet (command `set_goal`) and
## starts with none ("Choose what you're living for").
## Built on the other systems throughout: needs (Purpose), intents (what they aim at), bonds.
##
## 0.76 Alchemist (systems/aims.gd): a goal is a step on a path of tiers (`tier`, `next`); only a
## path's start is drawn fresh or offered fresh (`choices`), with the steps after those reached
## (`Aims.continuations`) offered first. Reaching one gives its reward (`Aims.reached`: regard,
## boons; the title is read off `ai.achieved`, which now keeps the aim's skill) and goes straight on
## to the next step if there is one (a fork: the player's choice on the Character sheet, a
## villager's draw). Once a day, the universe conspires (`Aims.daily`), and an explorer villager
## roams (`Maps.day`).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Aims := preload("res://sim/systems/aims.gd")

const LONGING := "res://sim/systems/longing.gd"
const ACHIEVED_MOOD := 10.0
const ACHIEVED_HOURS := 24.0 * 10.0
const ADMIRED := 3.0            # what those who think well of them think more, on hearing of it
const ADMIRED_AT := 20.0


static func goal_of(e) -> Dictionary:
	return e.ai.get("aim", {})


## Progress 0..1 toward a goal (`g` an ai.aim dict).
static func progress(world, defs, e, g: Dictionary) -> float:
	if g.is_empty() or not defs.has("goals", String(g.get("id", ""))):
		return 0.0
	var d: Dictionary = defs.get_def("goals", String(g.id))
	var count: float = float(d.get("count", 1))
	match String(d.kind):
		"skill_level":
			var sk := String(g.get("skill", ""))
			return clampf(float(e.skills.get(sk, 0.0)) / float(d.level), 0.0, 1.0) if sk != "" else 0.0
		"bond":
			var n := 0
			for b in Social.bonds_of(world, e.id, String(d.bond)):
				var o = world.entities.get(Social.other(b, e.id))
				if o != null and o.alive:
					n += 1
			return clampf(float(n) / count, 0.0, 1.0)
		"child":
			var n := 0
			for c in world.pending:
				if e.id in c.get("parents", []):
					n += 1
			for b in Social.bonds_of(world, e.id, "parent"):
				if int(b.a) == e.id:
					n += 1
			return clampf(float(n) / count, 0.0, 1.0)
		"built":
			return clampf(float(int(e.ai.get("built_count", 0))) / count, 0.0, 1.0)
		"spell":
			return clampf(float(e.spells.size()) / count, 0.0, 1.0)
		"skill":   # 0.54: the aim's skill (one of the goal's `skills`, chosen when taken up) to its level
			var sk2 := String(g.get("skill", ""))
			if sk2 == "":
				sk2 = theme_skill(defs, e, d)
			return clampf(float(e.skills.get(sk2, 0.0)) / float(d.level), 0.0, 1.0) if sk2 != "" else 0.0
		"wealth":   # 0.54: coin of their own: carried, and their share of what the household's stores hold
			return clampf(coin_of(world, defs, e) / count, 0.0, 1.0)
		"regard":   # 0.54: people who think warmly of them: of their village, and those bound to them
			var seen := {}
			var n2 := 0
			var Places = Lazy.l("res://sim/systems/places.gd")
			var near: Array = Places.members(world, Places.home_id(world, e)).duplicate()
			for b in world.bond_index().get(e.id, []):
				var o3 = world.entities.get(Social.other(b, e.id))
				if o3 != null and o3.kind == "person":
					near.append(o3)
			for o2 in near:
				if o2 == e or seen.has(o2.id) or not o2.alive:
					continue
				seen[o2.id] = true
				if float(world.opinions.get(Vector2i(o2.id, e.id), 0.0)) >= WARM_REGARD:
					n2 += 1
			return clampf(float(n2) / count, 0.0, 1.0)
		"worship":   # 0.60: days of prayer kept, in quarters (a prayer alone is one; systems/worship.gd)
			return clampf(float(Lazy.l("res://sim/systems/worship.gd").quarters(e)) / (4.0 * count), 0.0, 1.0)
		"no_magic":   # 0.54: their village turned against magic, wholly (systems/bent.gd)
			var Bent = Lazy.l("res://sim/systems/bent.gd")
			return Bent.hostility(world, defs, Lazy.l("res://sim/systems/places.gd").home_id(world, e))
		"skills_at":   # 0.76: `count` skills at `level` or more
			var n3 := 0
			for sk3 in e.skills:
				# (1.6: not those split from another skill, or a master builder of an old world would be master of three)
				if float(e.skills[sk3]) >= float(d.level) and Lazy.l("res://sim/systems/skill_split.gd").EVERYONES.get(String(sk3), []).is_empty():
					n3 += 1
			return clampf(float(n3) / count, 0.0, 1.0)
		"spells_of":   # 0.76: `count` of the goal's spells known
			var n4 := 0
			for sp in d.get("spells", []):
				if e.spells.has(String(sp)):
					n4 += 1
			return clampf(float(n4) / count, 0.0, 1.0)
		"explored":   # 0.76 (systems/maps.gd): `count` per cent of the land seen
			return clampf(Lazy.l("res://sim/systems/maps.gd").share(world, defs, e) * 100.0 / count, 0.0, 1.0)
		"villages":   # 0.76: `count` per cent of the villages seen
			return clampf(Lazy.l("res://sim/systems/maps.gd").villages_share(world, defs, e) * 100.0 / count, 0.0, 1.0)
		"caches":   # 0.76: hidden caches found
			return clampf(float(e.ai.get("caches_found", []).size()) / count, 0.0, 1.0)
		"almanac":   # 0.76: `count` per cent of the almanac filled (the household's book: the player's)
			if e.id != world.pc:
				return 0.0
			var Almanac = Lazy.l("res://sim/systems/almanac.gd")
			return clampf(float(Almanac.known(world).size()) * 100.0 / maxf(1.0, float(Almanac.all_keys(defs).size())) / count, 0.0, 1.0)
	return 0.0


const WARM_REGARD := 40.0   # 0.54: "care for others": someone who thinks this well of them counts


## 0.54: whether a goal is an aim at a skill (a craft to master, or a theme's skill aim).
static func is_skill_aim(defs, goal_id: String) -> bool:
	if not defs.has("goals", goal_id):
		return false
	var k := String(defs.get_def("goals", goal_id).kind)
	return k == "skill_level" or k == "skill"


## 0.54: the skill of a theme's skill aim someone would take: of the goal's `skills`, one they can
## grow (a taught skill only once taught), the one they're best at ("" if none).
static func theme_skill(defs, e, d: Dictionary) -> String:
	var best := ""
	var lv := -1.0
	for sk in d.get("skills", []):
		var s := String(sk)
		if not defs.has("skills", s) or (bool(defs.get_def("skills", s).get("taught_gated", false)) and not e.skills.has(s)):
			continue
		if float(e.skills.get(s, 0.0)) > lv:
			best = s
			lv = float(e.skills.get(s, 0.0))
	return best


## 0.54: coin of their own: what they carry, and a share (by the household's head count) of the
## coin in the stores at home.
static func coin_of(world, defs, e) -> float:
	var Inventory = Lazy.l("res://sim/systems/inventory.gd")
	var Places = Lazy.l("res://sim/systems/places.gd")
	var n := float(Inventory.count(e.inventory, "coin"))
	var h: String = Places.home_id(world, e)
	if h != "" and not Places.is_group_home(h):
		var mem: Array = Places.members(world, h)
		if mem.size() > 0:
			n += float(Inventory.count(Places.stock(world, defs, Places.area(world, h)), "coin")) / float(mem.size())
	return n


## The goals someone could take up now (not one already reached; a bond goal not already met).
## 0.76: the next steps on the paths they've walked first (Aims.continuations), then the paths'
## starts; a later step is never taken up fresh.
static func choices(world, defs, e) -> Array:
	var done: Array = e.ai.get("achieved", []).map(func(a): return String(a.get("id", "")))
	var out := []
	out.append_array(Aims.continuations(world, defs, e))   # (one already met is reached at the next day's turn, and the path goes on)
	for id in defs.ids("goals"):
		if id in done or Aims.tier(defs, id) > 1 or id in out or not Aims.open_to(world, defs, e, id):
			continue
		var gd: Dictionary = defs.get_def("goals", id)
		if String(gd.kind) == "skill_level" and e.id != world.pc:
			# 0.46 (learning): a villager sets out to master a craft they lean to, not the one
			# they're already best at (everyone's best was foraging, long past the mark): open
			# while there's a skill under the mark they could grow (Leanings.could_master).
			if Lazy.l("res://sim/systems/leanings.gd").could_master(defs, e, float(gd.level)):
				out.append(id)
			continue
		if String(gd.kind) == "no_magic" and not e.spells.is_empty():
			continue   # 0.54: a caster doesn't live for an end to magic
		if String(gd.kind) == "skill" and theme_skill(defs, e, gd) == "":
			continue
		var g := {"id": id, "skill": best_skill(e) if String(gd.kind) == "skill_level" else ""}
		if progress(world, defs, e, g) >= 1.0:
			continue
		out.append(id)
	return out


## 0.93 (playtest: "master melee and a fighter of note are the same goal"): mastering a craft
## is never a way of fighting; fighting has its own road (warrior: Be a fighter of note). A
## master-a-craft aim held in one of these is moved onto that road (`merge_fighting`).
const NOT_CRAFTS := ["melee", "ranged"]

static func is_craft(sk: String) -> bool:
	return not sk in NOT_CRAFTS


static func best_skill(e) -> String:
	var best := ""
	var lv := -1.0
	var keys: Array = e.skills.keys()
	keys.sort()
	for sk in keys:
		if not is_craft(String(sk)):
			continue
		if float(e.skills[sk]) > lv:
			best = sk
			lv = float(e.skills[sk])
	return best


## Takes up a goal (the player's choice, or a villager's draw).
static func take_up(world, defs, e, id: String, skill := "") -> String:
	if not defs.has("goals", id):
		return "There's no such purpose."
	if not id in choices(world, defs, e):
		return "That isn't open to %s now." % e.name
	var d: Dictionary = defs.get_def("goals", id)
	skill = _skill_for(world, defs, e, id, skill)
	if String(d.kind) == "skill_level":
		if not is_craft(skill):
			skill = ""
		if (skill == "" or not defs.has("skills", skill)) and e.id != world.pc:   # 0.46: by their leanings and the household's lack (world.rng)
			skill = Lazy.l("res://sim/systems/leanings.gd").aim_skill(world, defs, e, float(d.level))
		if skill == "" or not defs.has("skills", skill):
			skill = best_skill(e)
		if skill == "":
			return "Name a skill."
	elif String(d.kind) == "skill":   # 0.54: one of the aim's skills, the one they're best at
		if skill == "" or not skill in d.get("skills", []):
			skill = theme_skill(defs, e, d)
	e.ai["aim"] = {"id": id, "skill": skill, "since": world.time}
	e.ai["luck"] = {"k": "yield", "sk": Aims.aim_skill(defs, e.ai.aim), "b": 1}   # 0.76: beginner's luck
	world.record("goal_set", [e.id], {"goal": id, "skill": skill, "tier": Aims.tier(defs, id)}, false)
	return ""


## 0.76: a later step's skill is the one carried from the step before it (the craft mastered goes on).
static func _skill_for(world, defs, e, id: String, skill: String) -> String:
	if skill != "" or Aims.tier(defs, id) <= 1:
		return skill
	var d: Dictionary = defs.get_def("goals", id)
	var carried := Aims.carried_skill(defs, e, id)
	if String(d.kind) == "skill_level" or (String(d.kind) == "skill" and carried in d.get("skills", [])):
		return carried
	return skill


## 1.3 (personal_news_first; a newcomer's playtest: "Purpose 'Know your way: 3/3' sat in the panel
## all day before it was marked done"): the player's aim is done the moment its progress is whole,
## read every ten game minutes (Sim's almanac look), not only at the day's turn. Villagers' aims are
## still read at the day's turn: nobody watches theirs fill, and reading everyone's every ten minutes
## would cost the step. Ties and cost: Purpose.progress and _reached, as the day's turn uses them;
## one person's progress every ten game minutes (a bond or child count at most). Not while skipping.
static func reached_now(world, defs) -> void:
	if world.skipping or defs.ids("goals").is_empty():
		return
	var e = world.entities.get(world.pc)
	if e == null or not e.alive or e.kind != "person":
		return
	var g := goal_of(e)
	if g.is_empty() or progress(world, defs, e, g) < 1.0:
		return
	_reached(world, defs, e, g)


## Once a day for everyone (live and the day step): a villager without a goal takes one up;
## anyone whose goal is reached is recorded and moves on.
static func day(world, defs) -> void:
	if defs.ids("goals").is_empty():
		return
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own only)
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		var id: int = e.id
		if e.kind != "person" or not e.alive or e.ai.has("trader") or e.ai.has("undead") or not Night.mine(e):
			continue
		Lazy.l("res://sim/systems/maps.gd").day(world, defs, e)   # 0.76: an explorer villager roams (nothing for anyone else)
		var g := goal_of(e)
		if not g.is_empty() and not is_craft(String(g.get("skill", ""))):
			merge_fighting(world, defs, e)
			g = goal_of(e)
		var p := progress(world, defs, e, g) if not g.is_empty() else 0.0
		if not g.is_empty() and p >= 1.0:
			_reached(world, defs, e, g)
			g = goal_of(e)
			p = progress(world, defs, e, g) if not g.is_empty() else 0.0
		if g.is_empty() and id != world.pc:
			_draw(world, defs, e)
			g = goal_of(e)
			p = progress(world, defs, e, g) if not g.is_empty() else 0.0
		Aims.daily(world, defs, e, g, p)   # 0.76: the universe conspires
		Lazy.l(LONGING).fade(e)   # 1.6: the hours lately at what they live for


static func _draw(world, defs, e) -> void:
	var on := Aims.continuations(world, defs, e)   # 0.76: an old save's reached aim, or a fork, goes on along its path
	if not on.is_empty():
		var nx := Aims.pick(world, defs, e, on)
		if take_up(world, defs, e, nx) == "":
			return
	var open := choices(world, defs, e).filter(func(gid): return Aims.tier(defs, gid) <= 1)
	if open.is_empty():
		return
	var Traits = Lazy.l("res://sim/systems/traits.gd")   # 0.41: what they live for leans on who they are
	var Bent = Lazy.l("res://sim/systems/bent.gd")       # 0.54: and on what their village is given to
	var total := 0.0
	var ws := []
	for id in open:
		var w: float = float(defs.get_def("goals", id).weight) * Traits.goal_mult(defs, e, id) * Bent.aim_mult(world, defs, e, id)
		ws.append(w)
		total += w
	var r: float = world.rng.randf() * total
	for i in open.size():
		var id: String = open[i]
		r -= float(ws[i])
		if r <= 0.0:
			take_up(world, defs, e, id)
			return
	take_up(world, defs, e, open[-1])


static func _reached(world, defs, e, g: Dictionary) -> void:
	var done: Array = e.ai.get("achieved", [])
	done.append({"id": String(g.id), "t": world.time, "skill": String(g.get("skill", ""))})   # (0.76: the skill, for a title and the boons)
	e.ai["achieved"] = done
	e.ai.erase("aim")
	Social.add_moodlet(world, e, ACHIEVED_MOOD, ACHIEVED_HOURS, "a purpose in life reached")
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o.kind == "person" and o.alive and o != e and Social.opinion(world, o.id, e.id) >= ADMIRED_AT:
			Social.shift(world, o.id, e.id, ADMIRED)
	world.record("achieved", [e.id], {"goal": String(g.id), "skill": String(g.get("skill", "")), "tier": Aims.tier(defs, String(g.id))}, true)
	Aims.reached(world, defs, e, String(g.id))   # 0.76: the reward
	var nx: Array = Aims.next_of(defs, String(g.id)).filter(func(n): return Aims.open_to(world, defs, e, String(n)) and not String(n) in Aims.done_ids(e))
	if nx.size() == 1 or (not nx.is_empty() and e.id != world.pc):   # straight on along the path (a fork: the player's choice)
		take_up(world, defs, e, Aims.pick(world, defs, e, nx))


## What the Purpose need settles toward.
static func target(world, defs, e, c: Dictionary) -> float:
	var done: Array = e.ai.get("achieved", [])
	if not done.is_empty() and world.time - int(done[-1].get("t", -9999999999)) < int(float(c.achieved_days) * Clock.DAY):
		return clampf(float(c.base) + float(c.achieved), 0.0, 100.0)
	return clampf(float(c.base) + float(c.per_progress) * progress(world, defs, e, goal_of(e)) + float(Lazy.l(LONGING).eased(e, c, "p")), 0.0, 100.0)   # (1.6: and the work itself, lately)


## 0.93: a master-a-craft aim (kind skill_level) held in a way of fighting (NOT_CRAFTS) becomes the
## fighting road's step of the same tier (a goal of kind "skill" listing that skill), its skill
## kept. Once, the day's turn after loading; nothing for anyone else.
static func merge_fighting(world, defs, e) -> void:
	var g := goal_of(e)
	var id := String(g.get("id", ""))
	if not defs.has("goals", id) or String(defs.get_def("goals", id).kind) != "skill_level":
		return
	var sk := String(g.get("skill", ""))
	var t := Aims.tier(defs, id)
	for gid in defs.ids("goals"):
		var gd: Dictionary = defs.get_def("goals", gid)
		if String(gd.kind) == "skill" and Aims.tier(defs, gid) == t and sk in gd.get("skills", []):
			var a: Dictionary = g.duplicate()
			a["id"] = gid
			e.ai["aim"] = a
			return
