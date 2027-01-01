extends RefCounted
## Services (0.59; playtest: "offer yourself to a village as healer, hunter, builder, smith or
## caster; paid mostly in regard, sometimes goods"). It sits with reputation: a name for healing
## brings villages to you (systems/asks.gd already asks the able and the respected oftener), and
## offering a service is how that name is earned on purpose.
##
## Offering. At a village not your own, anyone grown of it hears an offer (`offer_service {of,
## kind}`, Talk → Offer your services). What you can offer follows your skills (medicine or a
## mending spell, hunting, construction, smithing, magic). What the village says it needs is read
## off it as it stands, never made up (`needs`): its sick and hurt that nobody of its own could see
## to (the asks' own test, `Asks._can_itself`); food under `hunt_days` a head, or a band or beasts
## near (the reading's own `Sight._threat`); a plan with its materials in and labour left; its
## unarmed with nothing in the stores, or a tool its work lacks (`Tools.wants`); its land strained
## and known to be (`Strain.known_severity`). Nothing needed, it says so.
##
## Doing it. Agreed, the offer is the player's pledge (`pc.ai.pledge` with `svc`: the asks'
## machinery, so the Need you tab shows it and no ask reaches you while you're at it), kept by the
## real work within `hours_<kind>`: the patient treated, dosed or mended (`Asks._pledge_kept`);
## game handed over to anyone of theirs (`serve_hand`); hours put into the plan
## (`Building.add_labour` counts them); arms or the tool handed over; the land tended there
## (`tended_land`); a hostile near them killed or subdued. Released if the need passes first.
##
## Payment. Mostly regard: the one you agreed it with thinks `regard_asked` x w better of you and
## each of the household `regard_house` x w, w = urgency x worth (the goods' worth to them by
## `Trade.value`, the hours, a healing 1, a tending by how strained). Sometimes goods: with chance
## `goods_chance` x how much food they have to spare, coin or their most plentiful food, from their
## own stores (moved, never made). Then `served {place, kind, by}` (who = [the one who served]):
## the one event reputation reads.
##
## Parity. Villagers with `npc_skill_least` of a craft and their own home provided serve
## neighbours by the same needs, pay and event, once a day a place at `serve_hour` (a place at its
## minute: nothing at night), off the map as the asks are: game from their stores, hours on the
## plan, a spare weapon or tool, the land tended at once. Healing is the asks' (a household sends
## for a healer; `Asks` records `served` when one comes from another village).
##
## State: only `pc.ai.pledge` (whole numbers and words). No format change.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Sight := preload("res://sim/systems/sight.gd")

const KINDS := ["healer", "hunter", "builder", "smith", "caster"]
const SKILL := {"healer": "medicine", "hunter": "hunting", "builder": "construction", "smith": "smithing", "caster": "magic"}
const DISLIKE := -10.0          # nobody takes an offer from someone they think this little of
const WARM_YES := 2.0           # what the one asked thinks of an offer agreed
const LET_DOWN_FORGIVEN := 30.0 # a household you let down lately takes your word again at this regard
const NONE := {}

static var off := false          # older checks and benchmarks that want the world without villagers' services
static var _game := {}           # defs instance id -> {item: true}: hunting's outputs and what is made of them
static var _coin := {}


static func cfg(defs) -> Dictionary:
	return defs.config.get("services", NONE)


static func _asks():
	return Lazy.l("res://sim/systems/asks.gd")


static func _members(world, pid: String) -> Array:
	return Lazy.l("res://sim/systems/priorities.gd").members(world, pid)


# --- what counts --------------------------------------------------------------------------------

## Game: what hunting brings in (its processes' outputs) and what is made of that (cooked, dried,
## smoked), from the data.
static func game_items(defs) -> Dictionary:
	var k: int = defs.get_instance_id()
	if _game.has(k):
		return _game[k]
	var out := {}
	for pid in defs.ids("processes"):
		var p: Dictionary = defs.get_def("processes", pid)
		if String(p.get("skill", "")) in ["hunting", "fishing"]:
			for o in p.get("outputs", []):
				if float(defs.get_def("items", String(o.item)).get("properties", NONE).get("nutrition", 0.0)) > 0.0:
					out[String(o.item)] = true
	for _round in 2:
		for pid in defs.ids("processes"):
			var p: Dictionary = defs.get_def("processes", pid)
			var from_game := false
			for i in p.get("inputs", []):
				from_game = from_game or out.has(String(i.item))
			if from_game:
				for o in p.get("outputs", []):
					if float(defs.get_def("items", String(o.item)).get("properties", NONE).get("nutrition", 0.0)) > 0.0:
						out[String(o.item)] = true
	_game[k] = out
	return out


## Arms a smith brings: anything with a weapon block that is not a light (a torch).
static func is_arm(defs, item: String) -> bool:
	var d: Dictionary = defs.get_def("items", item)
	return d.has("weapon") and not d.has("light")


static func _coin_item(defs) -> String:
	var k: int = defs.get_instance_id()
	if not _coin.has(k):
		_coin[k] = ""
		for id in defs.ids("items"):
			if "coin" in defs.get_def("items", id).get("tags", []):
				_coin[k] = String(id)
				break
	return String(_coin[k])


# --- who can offer what ------------------------------------------------------------------------

## "" if `e` has the skill to offer `kind` (at `least`), else why not.
static func skill_refusal(defs, e, kind: String, least := -1.0) -> String:
	var c := cfg(defs)
	if least < 0.0:
		least = float(c.get("skill_least", 1.0))
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var lvl := float(e.skills.get(String(SKILL.get(kind, "")), 0.0))
	match kind:
		"healer":
			if lvl >= least or Magic.spell_with(defs, e, "mend") != "" or Magic.spell_with(defs, e, "knit") != "":
				return ""
			return "You'd need some medicine, or a mending spell."
		"hunter":
			return "" if lvl >= least else "You'd need some hunting."
		"builder":
			return "" if lvl >= least else "You'd need some construction."
		"smith":
			return "" if Lazy.l("res://sim/systems/work.gd").knows_skill(defs, e, "smithing") and lvl >= least else "You'd need to know smithing."
		"caster":
			return "" if e.skills.has("magic") and lvl >= minf(least, 1.0) else "You'd need to know magic."
	return "Offer what?"


# --- what a village needs -----------------------------------------------------------------------

## What `pid` says it needs now, read off the village as it stands: [{kind, task, u, ...}], the most
## urgent first (one healer row a person, at most one of each other task). `by`: whoever is asking
## (what they can read themselves counts: a strained land). `npc`: only what a villager can do off
## the map (no healing, which the asks do, and no driving anything off).
static func needs(world, defs, pid: String, by = null, npc := false) -> Array:
	var out := []
	var c := cfg(defs)
	if c.is_empty() or not world.place_ids.has(pid) or Places.is_group_home(pid):
		return out
	var members: Array = _members(world, pid)
	if members.is_empty():
		return out
	var area := Places.area(world, pid)
	if not npc:
		_healer_needs(world, defs, pid, members, out)
	_hunter_needs(world, defs, pid, members, area, c, out, npc)
	_builder_needs(world, defs, members, area, c, out)
	_smith_needs(world, defs, pid, members, area, c, out)
	_caster_needs(world, defs, pid, members, by, out)
	out.sort_custom(func(a, b): return float(a.u) > float(b.u) if float(a.u) != float(b.u) else (String(a.kind) + String(a.task) + str(a.get("who", -1))) < (String(b.kind) + String(b.task) + str(b.get("who", -1))))
	return out


static func _healer_needs(world, defs, pid: String, members: Array, out: Array) -> void:
	var own: bool = Sight.memo == null
	if own:
		Sight.memo = {}
	var seen := {}
	for cs in Sight.household_cases(world, defs, pid, members):   # (best first: each person's worst)
		var k := String(cs.k)
		if not k in ["sick", "hurt", "wounded"] or int(cs.who) == world.pc or seen.has(int(cs.who)):
			continue
		if _asks()._can_itself(world, defs, members, cs):
			continue
		seen[int(cs.who)] = true
		out.append({"kind": "healer", "task": "heal", "need": k, "who": int(cs.who), "what": String(cs.get("what", "")), "u": float(cs.u),
				"deadly": int(cs.get("deadly", 0)), "treatable": int(cs.get("treatable", 0))})
	if own:
		Sight.memo = null


static func _hunter_needs(world, defs, pid: String, members: Array, area: Rect2i, c: Dictionary, out: Array, npc: bool) -> void:
	var per: float = Sight._per_day(defs)
	var food: float = Places.food_at(world, defs, area)
	for m in members:
		food += Sight._food_in(defs, m.inventory)
	var days: float = food / maxf(0.001, per * float(members.size()))
	var cold: bool = Clock.season(world.time, defs.config.calendar) in ["autumn", "winter"]
	var target := float(c.hunt_days_cold if cold else c.hunt_days)
	if target > 0.0 and days < target:
		var each := _game_nutrition(defs)
		var n: int = clampi(ceili((target - days) * per * float(members.size()) / maxf(1.0, each)), int(c.bring_least), int(c.bring_most))
		out.append({"kind": "hunter", "task": "bring", "u": 0.3 + 0.6 * (1.0 - days / target), "want": n, "days": roundi(days * 10.0)})
	if npc:
		return
	var th: Dictionary = Sight._threat(area, Sight._dangers(world))
	if not th.is_empty():
		out.append({"kind": "hunter", "task": "guard", "u": Sight.U_THREAT, "what": String(th.what), "n": int(th.n), "x": int(th.x), "y": int(th.y)})


## A game item's nutrition, the mean over what hunting brings in raw (how many to ask for).
static func _game_nutrition(defs) -> float:
	var sum := 0.0
	var n := 0
	for item in game_items(defs):
		sum += float(defs.get_def("items", item).get("properties", NONE).get("nutrition", 0.0))
		n += 1
	return sum / n if n > 0 else 5.0


static func _builder_needs(world, defs, members: Array, area: Rect2i, c: Dictionary, out: Array) -> void:
	var Building = Lazy.l("res://sim/systems/building.gd")
	var bedless: float = float(members.filter(func(m): return m.bed == null).size()) / float(members.size())
	var best = null
	var best_u := 0.0
	for pl in world.plans:
		if not Building.of_home(world, pl, area) or pl.has("of"):
			continue   # (a grave is the household's to raise)
		var sd: Dictionary = defs.get_def("structures", String(pl.type))
		if bool(sd.get("grave", false)) or Building.season_refusal(world, defs, String(pl.type)) != "" or not Building.missing(defs, pl).is_empty():
			continue   # (a builder's hours want the materials in)
		var left: float = Building.hours_left(defs, pl)
		if left < 0.5:
			continue
		var u: float = 0.3 + 0.3 * minf(1.0, left / maxf(1.0, Building.labour_of(defs, pl)))
		if int(sd.get("capacity", 0)) > 0:
			u += 0.2 * bedless   # (a roof for those without a bed, by how many)
		if best == null or u > best_u or (u == best_u and int(pl.id) < int(best.id)):
			best = pl
			best_u = u
	if best != null:
		out.append({"kind": "builder", "task": "labour", "plan": int(best.id), "type": String(best.type), "u": best_u,
				"want": mini(int(c.labour_most), ceili(Building.hours_left(defs, best)))})


static func _smith_needs(world, defs, pid: String, members: Array, area: Rect2i, c: Dictionary, out: Array) -> void:
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var stacks: Array = Places.stock(world, defs, area)
	var unarmed := []
	for m in members:
		if m.id != world.pc and Needs.carried_weapon(defs, m, "melee").is_empty() and Needs.carried_weapon(defs, m, "ranged").is_empty():
			unarmed.append(m)
	if not unarmed.is_empty() and not stacks.any(func(st): return is_arm(defs, String(st.item))):
		var Priorities = Lazy.l("res://sim/systems/priorities.gd")
		var season := Clock.season(world.time, defs.config.calendar)
		var wolves: bool = Priorities._wolf_season(defs, season)
		out.append({"kind": "smith", "task": "forge", "goods": "arms", "want": mini(int(c.forge_most), unarmed.size()), "who": int(unarmed[0].id),
				"u": 0.3 + 0.3 * float(unarmed.size()) / float(members.size()) + (0.15 if wolves else 0.0), "n": unarmed.size()})
		return
	for x in Lazy.l("res://sim/systems/tools.gd").wants(world, defs, pid, members):
		if String(x.kind) == "missing":
			out.append({"kind": "smith", "task": "forge", "goods": "tool", "fam": Lazy.l("res://sim/systems/tools.gd").plain_head(x.fam), "items": Array(x.fam.order).map(func(i): return String(i)),
					"want": 1, "u": float(x.u)})
			return


static func _caster_needs(world, defs, pid: String, members: Array, by, out: Array) -> void:
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	if Strain.strain_of(world, pid) <= 0.0 or Strain.tended_today(world, pid):
		return
	var known := 0.0
	for m in members:
		known = maxf(known, Strain.known_severity(world, defs, m, pid))
	if by != null:
		known = maxf(known, Strain.known_severity(world, defs, by, pid))
	if known > 0.0:
		out.append({"kind": "caster", "task": "tend", "u": 0.3 + 0.6 * known, "sev": roundi(known * 100.0)})


# --- offering -------------------------------------------------------------------------------------

## The need `e` would take on for `target`'s village as `kind` ({} and why not): the most urgent of
## that kind they could meet (a healing they could give; driving off only for one who can fight).
## `task`/`who` pick one.
static func pick(world, defs, e, target, kind: String, task := "", who := -1) -> Array:
	var pid := Places.home_id(world, target)
	var c := cfg(defs)
	var why := ""
	for n in needs(world, defs, pid, e):
		if String(n.kind) != kind or (task != "" and String(n.task) != task) or (who >= 0 and int(n.get("who", -1)) != who):
			continue
		var w := _meet_refusal(world, defs, e, n, c)
		if w == "":
			return [n, ""]
		if why == "":
			why = w
	return [NONE, why if why != "" else nothing_words(world, kind, pid)]


static func _meet_refusal(world, defs, e, n: Dictionary, c: Dictionary) -> String:
	match String(n.task):
		"heal":
			var cs: Dictionary = _asks()._case_now(world, defs, {"need": String(n.need), "who": int(n.who), "place": ""})
			var a: Dictionary = Sight.able(world, defs, e, cs) if not cs.is_empty() else {"can": 0.0}
			if float(a.can) < Sight.ABLE or String(a.get("how", "")) in ["nurse", "company"]:
				var p = world.entities.get(int(n.who))
				return "You couldn't do enough for %s: %s." % [p.name if p != null else "them", "it wants a mending spell" if String(n.need) == "wounded" else "you'd need more medicine, a remedy or a mending spell"]
		"guard":
			if fight_of(defs, e) < float(c.guard_fighter):
				return "You'd want to be armed to drive anything off."
	return ""


## What `e` would bring to a fight, as `Threat.fighter` reckons it (the weapon's die, or the best
## bolt, over a club's; armour), without its age bar: anyone grown enough to offer may.
static func fight_of(defs, e) -> float:
	var Threat = Lazy.l("res://sim/systems/threat.gd")
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var die: float = Threat.UNARMED
	for kind in ["melee", "ranged"]:
		var w: Dictionary = Needs.carried_weapon(defs, e, kind)
		if not w.is_empty() and w.has("weapon"):
			die = maxf(die, Threat._avg(String(w.weapon.damage)))
	var bolt: Dictionary = Lazy.l("res://sim/systems/magic.gd").best_bolt(defs, e)
	if not bolt.is_empty():
		die = maxf(die, Threat._avg(String(bolt.effect.get("damage", "1d4"))))
	return die / Threat.BASE_DIE + Threat.ARMOUR_WORTH * float(Needs.carried_armour(defs, e))


## "" if `e` could offer anything to `target`'s village now, else why not (before the kind).
static func offer_refusal(world, defs, e, target) -> String:
	if cfg(defs).is_empty():
		return "Nobody here takes on help that way."
	if target == null or target.kind != "person" or not target.alive or target == e or target.hostile or target.ai.has("undead") or target.ai.has("trader"):
		return "Offer it to whom?"
	var pid := Places.home_id(world, target)
	if pid == "" or not world.place_ids.has(pid) or Places.is_group_home(pid):
		return "%s has no village to speak for." % target.name
	if pid == Places.home_id(world, e):
		return "That's your own village: the work there is your share, not a service."
	if not _grown(world, defs, target):
		return "%s is too young to speak for %s." % [target.name, Places.mid(world, pid)]
	if e.ai.has("pledge"):
		return "You've given your word already: see to that first."
	if e.ai.has("petition"):
		return "Someone is waiting on your answer first."
	var regard: float = Social.opinion(world, target.id, e.id)
	if regard <= DISLIKE:
		return "%s won't hear of it from you." % target.name
	if regard < LET_DOWN_FORGIVEN:
		for it in e.ai.get("let_down", []):
			if String(it.get("place", "")) == pid:
				return "%s remembers being let down: %s won't take your word yet." % [Places.label(world, pid), target.name]
	return ""


static func _grown(world, defs, e) -> bool:
	var years := float(world.time - int(e.born)) / float(Clock.year_seconds(defs.config.calendar))
	return years >= float(defs.config.chronicle.get("come_of_age_years", 18))


## The `offer_service` command: `e` offers themself to `target`'s village as `kind`. "" agreed,
## else why not.
static func offer(world, defs, e, target, kind: String, task := "", who := -1) -> String:
	if not kind in KINDS:
		return "Offer what? (healer, hunter, builder, smith, or caster)"
	var why := offer_refusal(world, defs, e, target)
	if why != "":
		return why
	if e.pos == null or target.pos == null or (target.pos - e.pos).length() > 1.5:
		return "Walk over to %s first." % target.name
	why = skill_refusal(defs, e, kind)
	if why != "":
		return why
	var got: Array = pick(world, defs, e, target, kind, task, who)
	if got[0].is_empty():
		return String(got[1])
	var n: Dictionary = got[0]
	var c := cfg(defs)
	var pid := Places.home_id(world, target)
	var pl := {"svc": kind, "task": String(n.task), "kind": String(n.get("need", "service")), "for": target.id, "who": int(n.get("who", -1)), "place": pid,
			"t": world.time, "until": world.time + int(c.get("hours_" + kind, 24)) * Clock.HOUR, "u": roundi(float(n.u) * 1000.0), "want": int(n.get("want", 0)), "done": 0}
	for k in ["plan", "type", "goods", "fam", "items", "what", "sev", "x", "y", "deadly"]:
		if n.has(k):
			pl[k] = n[k]
	e.ai["pledge"] = pl
	Social.shift(world, target.id, e.id, WARM_YES)
	world.record("service_agreed", [e.id, target.id], {"kind": kind, "task": String(n.task), "place": pid, "for": int(n.get("who", -1))})
	return ""


# --- doing it ---------------------------------------------------------------------------------------

## What of `e`'s pack counts toward their pledge's hand-over: [[item, qty]].
static func handable(defs, e) -> Array:
	var pl: Dictionary = e.ai.get("pledge", NONE)
	var out := []
	if not pl.has("svc") or not String(pl.get("task", "")) in ["bring", "forge"]:
		return out
	var game := game_items(defs)
	var counts := {}
	for st in e.inventory:
		var item := String(st.item)
		var ok := false
		match String(pl.task):
			"bring":
				ok = game.has(item)
			"forge":
				ok = is_arm(defs, item) if String(pl.get("goods", "")) == "arms" else item in pl.get("items", [])
		if ok:
			counts[item] = int(counts.get(item, 0)) + int(st.qty)
	var keys := counts.keys()
	keys.sort()
	for k in keys:
		out.append([k, int(counts[k])])
	return out


## "" if `e` could hand what they carry for their pledge to `target`, else why not.
static func hand_refusal(world, defs, e, target) -> String:
	var pl: Dictionary = e.ai.get("pledge", NONE)
	if not pl.has("svc") or not String(pl.get("task", "")) in ["bring", "forge"]:
		return "You've nothing promised to hand over."
	if target == null or not target.alive or Places.home_id(world, target) != String(pl.place):
		return "Hand it to someone of %s." % Places.mid(world, String(pl.place))
	if handable(defs, e).is_empty():
		return "You carry nothing of what you promised: %s." % _goods_words(defs, pl)
	return ""


## The `serve_hand` command: what `e` carries toward their pledge goes to `target`'s village (game
## into its stores; arms to the unarmed, else the stores; a tool to the stores). Kept once enough.
static func hand_over(world, defs, e, target) -> String:
	var why := hand_refusal(world, defs, e, target)
	if why != "":
		return why
	if e.pos == null or target.pos == null or (target.pos - e.pos).length() > 1.5:
		return "Walk over to %s first." % target.name
	var pl: Dictionary = e.ai.pledge
	var moved := _deliver(world, defs, e.inventory, String(pl.place), String(pl.task), pl, target, int(pl.want) - int(pl.done))
	if moved.is_empty():
		return "Nothing to hand over."
	world.record("service_handed", [e.id, target.id], {"place": String(pl.place), "items": moved[0]}, e.id == world.pc)
	if int(pl.done) >= int(pl.want):
		_keep(world, defs, e, pl)
	return ""


## Moves up to `left` things that count from `src` to `pid`'s people and stores: [{item: qty}],
## and adds to `pl`'s done and worth (by `Trade.value` to `target`). [] if nothing moved.
static func _deliver(world, defs, src: Array, pid: String, task: String, pl: Dictionary, target, left: int) -> Array:
	var Trade = Lazy.l("res://sim/systems/trade.gd")
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var game := game_items(defs)
	var area := Places.area(world, pid)
	var members: Array = _members(world, pid)
	var moved := {}
	var worth := 0.0
	for st in src.duplicate():
		if left <= 0:
			break
		var item := String(st.item)
		var ok: bool = game.has(item) if task == "bring" else (is_arm(defs, item) if String(pl.get("goods", "")) == "arms" else item in pl.get("items", []))
		if not ok:
			continue
		var n: int = mini(int(st.qty), left)
		for _i in n:
			var to = null   # (an Array: the unarmed one's pack, else a store at their home, else the hand it's given into)
			if task == "forge" and String(pl.get("goods", "")) == "arms":
				for m in members:
					if m.id != world.pc and Needs.carried_weapon(defs, m, "melee").is_empty() and Needs.carried_weapon(defs, m, "ranged").is_empty():
						to = m.inventory
						break
			if to == null:
				var into = Places.store_for(world, defs, members[0] if not members.is_empty() else null, area, item)
				to = into.storage if into != null else (target.inventory if target != null else null)
			if to == null:
				break
			var v: float = Trade.value(world, defs, target if target != null else (members[0] if not members.is_empty() else null), item)
			var got: Dictionary = Inventory.move(src, to, item, 1)
			if int(got.qty) <= 0:
				break
			moved[item] = int(moved.get(item, 0)) + 1
			worth += v
			left -= 1
	if moved.is_empty():
		return []
	var total := 0
	for k in moved:
		total += int(moved[k])
	pl["done"] = int(pl.get("done", 0)) + total
	pl["val"] = int(pl.get("val", 0)) + roundi(worth)
	return [moved]


## Building.add_labour: hours the player puts into the plan they pledged (seconds of labour).
static func labour(world, e, plan: Dictionary, seconds: int) -> void:
	if e.id != world.pc:
		return
	var pl: Dictionary = e.ai.get("pledge", NONE)
	if String(pl.get("task", "")) == "labour" and int(pl.get("plan", -1)) == int(plan.id):
		pl["done"] = int(pl.get("done", 0)) + seconds


## Once an hour (Asks.hour, live only): the player's service pledge kept, released or broken.
static func pledge_hour(world, defs, pc, pl: Dictionary) -> void:
	var task := String(pl.get("task", ""))
	var kept := false
	var passed := false
	var since := int(pl.get("t", 0))
	var pid := String(pl.get("place", ""))
	match task:
		"heal":
			kept = _asks()._pledge_kept(world, defs, pl)
			passed = not kept and _asks()._case_now(world, defs, {"need": String(pl.kind), "who": int(pl.who), "place": pid}).is_empty() and _alive(world, int(pl.who))
		"bring", "forge":
			kept = int(pl.done) >= int(pl.want)
		"labour":
			var plan = Lazy.l("res://sim/systems/building.gd").get_plan(world, int(pl.get("plan", -1)))
			kept = int(pl.done) >= int(pl.want) * Clock.HOUR or (plan == null and int(pl.done) * 2 >= int(pl.want) * Clock.HOUR)
			passed = not kept and plan == null
		"tend", "guard":
			kept = _done_since(world, pc, pid, task, since)
			if task == "tend":
				passed = not kept and Lazy.l("res://sim/systems/strain.gd").strain_of(world, pid) <= 0.0
			else:
				passed = not kept and Sight._threat(Places.area(world, pid), Sight._dangers(world)).is_empty()
	if kept:
		_keep(world, defs, pc, pl)
		return
	if passed:
		pc.ai.erase("pledge")
		world.record("pledge_released", [pc.id, int(pl.get("for", -1))], {"kind": String(pl.kind), "for": int(pl.get("who", -1)), "svc": String(pl.svc), "task": task, "place": pid})
		return
	if world.time >= int(pl.until) or (task == "heal" and not _alive(world, int(pl.who))):
		_break(world, defs, pc, pl)


## Whether `pc` has, since `since`, tended `pid`'s land ("tend") or killed or subdued something
## hostile, or one of a band, near it ("guard"), by the event log.
static func _done_since(world, pc, pid: String, task: String, since: int) -> bool:
	var near := Places.area(world, pid).grow(Sight.THREAT_NEAR)
	var i: int = world.events.size() - 1
	while i >= 0 and int(world.events[i].t) >= since:
		var ev: Dictionary = world.events[i]
		i -= 1
		if ev.who.is_empty() or int(ev.who[0]) != pc.id:
			continue
		var k := String(ev.kind)
		if task == "tend" and k == "tended_land" and String(ev.data.get("place", "")) == pid:
			return true
		if task == "guard" and k in ["killed", "subdued"] and ev.who.size() > 1 and _guarded(world, ev, i + 2, near):
			return true
	return false


## A killing or subduing `ev` (at `after` - 1 in the log) that guarded the ground `near`: one hostile,
## or of a band, beaten there. 0.83.2 (guard0832, playtest: the Redbank band's two killed at their
## camp by Southdale, and the guard never kept): by where the deed was done (Combat._deed writes it),
## not where the one beaten is now (the dead have no `pos`). Older events, without it: the one
## beaten where they stand (subdued, alive), else the band they died of (the `died` event that
## follows names it) by its camp.
static func _guarded(world, ev: Dictionary, after: int, near: Rect2i) -> bool:
	var d: Dictionary = ev.data
	var vid := int(ev.who[1])
	if d.has("x"):
		return (int(d.get("foe", 0)) == 1 or d.has("band")) and near.has_point(Vector2i(int(d.x), int(d.y)))
	var v = world.entities.get(vid)
	if v != null and v.hostile and v.pos != null and near.has_point(v.pos):
		return true
	if String(ev.kind) != "killed":
		return false
	var band := ""
	for j in range(after, mini(world.events.size(), after + 40)):
		var x: Dictionary = world.events[j]
		if int(x.t) != int(ev.t):
			break
		if String(x.kind) == "died" and not x.who.is_empty() and int(x.who[0]) == vid:
			band = String(x.data.get("band", ""))
			break
	if band == "":
		return false
	for id in world.entity_ids():
		var g = world.entities[id]
		if g.kind == "group" and g.name == band and g.pos != null and near.intersects(Places.camp_rect(g)):
			return true
	return false


static func _alive(world, id: int) -> bool:
	var e = world.entities.get(id)
	return e != null and e.alive


## How much the pledge mattered: urgency x worth.
static func weight(defs, pl: Dictionary) -> float:
	var c := cfg(defs)
	var u: float = float(pl.get("u", 500)) / 1000.0
	var worth := 1.0
	match String(pl.get("task", "")):
		"bring", "forge":
			worth = float(pl.get("val", 0)) / float(c.worth_ref)
		"labour":
			worth = float(pl.get("want", 0)) / float(c.labour_most)
		"tend":
			worth = 0.5 + float(pl.get("sev", 0)) / 100.0
	return u * clampf(worth, float(c.worth_least), float(c.worth_most))


static func _keep(world, defs, by, pl: Dictionary) -> void:
	if by.ai.get("pledge", NONE) == pl:
		by.ai.erase("pledge")
	var pid := String(pl.place)
	var got := pay(world, defs, by, pid, int(pl.get("for", -1)), weight(defs, pl), String(pl.task) != "heal")   # (a healing is thanked as any healing is: Injuries.thank_healer)
	world.record("pledge_kept", [by.id, int(pl.get("for", -1))], {"kind": String(pl.get("kind", "service")), "for": int(pl.get("who", -1)), "svc": String(pl.svc),
			"task": String(pl.task), "place": pid, "gift": got}, by.id == world.pc)
	served(world, by, pid, String(pl.svc))


static func _break(world, defs, pc, pl: Dictionary) -> void:
	var c := cfg(defs)
	pc.ai.erase("pledge")
	var aid := int(pl.get("for", -1))
	var pid := String(pl.place)
	if world.entities.has(aid):
		Social.shift(world, aid, pc.id, -float(c.broken_asked))
	for m in _members(world, pid):
		if m.id != aid:
			Social.shift(world, m.id, pc.id, -float(c.broken_house))
	world.record("pledge_broken", [pc.id, aid], {"kind": String(pl.get("kind", "service")), "for": int(pl.get("who", -1)), "svc": String(pl.svc), "task": String(pl.task), "place": pid}, true)
	if String(pl.task) in ["heal", "bring"]:   # (someone who needed it dying, or the household losing one of its own, after: remembered)
		_asks()._remember_let_down(world, pc, {"who": int(pl.get("who", -1)), "place": pid, "need": String(pl.kind), "from": aid})
	_asks()._test_bonds(world, defs, pc, aid)


## The village pays `by` for a service that mattered `w`: regard from the one it was agreed with and
## each of the household; with `goods`, sometimes a share of what it can spare. {item: qty} given.
static func pay(world, defs, by, pid: String, asked_id: int, w: float, goods: bool) -> Dictionary:
	var c := cfg(defs)
	if asked_id >= 0 and world.entities.has(asked_id):
		Social.shift(world, asked_id, by.id, float(c.regard_asked) * w)
	for m in _members(world, pid):
		if m.id != asked_id and m.id != by.id:
			Social.shift(world, m.id, by.id, float(c.regard_house) * w)
	if not goods:
		return {}
	var spare := spare_of(world, defs, pid)
	if spare <= 0.0 or world.rng.randf() >= float(c.goods_chance) * spare:
		return {}
	var got := _goods(world, defs, by, pid, float(c.goods_worth) * w)
	if not got.is_empty():
		world.record("service_paid", [by.id], {"place": pid, "items": got}, by.id == world.pc)
	return got


## How much a village has to spare, 0..1: its food a head past `spare_from_days`, full at twice it.
static func spare_of(world, defs, pid: String) -> float:
	var members: Array = _members(world, pid)
	if members.is_empty():
		return 0.0
	var from := float(cfg(defs).spare_from_days)
	var days: float = Places.food_at(world, defs, Places.area(world, pid)) / maxf(0.001, Sight._per_day(defs) * float(members.size()))
	return clampf((days - from) / from, 0.0, 1.0)


## Goods worth about `value` (plentiful worth) from `pid`'s stores into `by`'s pack: coin first (no
## more than a quarter of it), else their most plentiful food (a quarter of the stack at most).
static func _goods(world, defs, by, pid: String, value: float) -> Dictionary:
	var Trade = Lazy.l("res://sim/systems/trade.gd")
	var stores: Array = Places.stores(world, defs, Places.area(world, pid))
	var coin := _coin_item(defs)
	if coin != "":
		var have := 0
		for s in stores:
			have += Inventory.count(s.storage, coin)
		var n: int = mini(have / 4, ceili(value / maxf(0.01, Trade.base_worth(defs, coin))))
		if n > 0:
			var got := 0
			for s in stores:
				if got < n:
					got += int(Inventory.move(s.storage, by.inventory, coin, n - got).qty)
			if got > 0:
				return {coin: got}
	var best = null
	var best_s = null
	for s in stores:
		for st in s.storage:
			var d: Dictionary = defs.get_def("items", String(st.item))
			if float(d.get("properties", NONE).get("nutrition", 0.0)) <= 0.0 or "seed" in d.get("tags", []) or String(st.item).ends_with("_seed"):
				continue
			if best == null or int(st.qty) > int(best.qty):
				best = st
				best_s = s
	if best == null:
		return {}
	var item := String(best.item)
	var n: int = mini(int(best.qty) / 4, ceili(value / maxf(0.01, Trade.base_worth(defs, item))))
	if n <= 0:
		return {}
	var moved: Dictionary = Inventory.move(best_s.storage, by.inventory, item, n)
	return {item: int(moved.qty)} if int(moved.qty) > 0 else {}


## The one event reputation reads: `by` did a `kind` of service for the village `place`.
static func served(world, by, place: String, kind: String) -> void:
	world.record("served", [by.id], {"place": place, "kind": kind, "by": by.id})   # (the history has the pledge kept)


# --- villagers serve their neighbours (parity) -----------------------------------------------------

## Once a game minute (Sim.step, live only): in `serve_hour`, each place at its own minute.
static func minute(world, defs) -> void:
	if off or world.skipping:
		return
	var c := cfg(defs)
	if c.is_empty() or Clock.hour(world.time) != int(c.serve_hour):
		return
	var m := Clock.minute(world.time)
	for p in world.map.places:
		var pid := String(p.id)
		if world.place_ids.has(pid) and minute_of(pid) == m:
			place_day(world, defs, pid)


## A place's minute of the serving hour, 1..59, from its id (another hash than the asks').
static func minute_of(pid: String) -> int:
	return _asks().minute_of("serve:" + pid)


## The day's offer to one village: its most urgent need a villager could meet off the map, and
## among those able, near and with their own home provided, one may come.
static func place_day(world, defs, pid: String) -> void:
	Lazy.l("res://sim/systems/kindness.gd").neighbourly(world, defs, pid)   # 0.99 (chores_regard): a neighbour's load of firewood or food, unasked
	var ns := needs(world, defs, pid, null, true)
	if ns.is_empty():
		return
	var need: Dictionary = ns[0]
	var cands := candidates(world, defs, pid, need)
	if cands.is_empty():
		return
	if world.rng.randf() >= float(cfg(defs).npc_chance) * float(need.u):
		return
	var total := 0.0
	for r in cands:
		total += float(r[1])
	var roll: float = world.rng.randf() * total
	var helper = cands[-1][0]
	for r in cands:
		roll -= float(r[1])
		if roll < 0.0:
			helper = r[0]
			break
	npc_serve(world, defs, helper, pid, need)


## Villagers who could meet `need` for `pid`: [[person, weight]] in id order. Of another village
## within `npc_reach`, at `npc_skill_least`, free, liked well enough, and their own home provided
## for the thing they'd give.
static func candidates(world, defs, pid: String, need: Dictionary) -> Array:
	var c := cfg(defs)
	var out := []
	var kind := String(need.kind)
	var members: Array = _members(world, pid)
	if members.is_empty():
		return out
	var asker = members[0]
	var at: Vector2i = Places.area(world, pid).get_center()
	for o in world.living_people():
		if o.kind != "person" or not o.alive or o.id == world.pc or o.hostile or o.in_break or o.ai.has("undead") or o.ai.has("trader"):
			continue
		if o.ai.has("raid") or o.ai.has("calling") or o.ai.has("commit") or o.ai.has("visit") or o.ai.has("wandering"):
			continue
		var oh := Places.home_id(world, o)
		if oh == "" or oh == pid or not world.place_ids.has(oh) or Places.is_group_home(oh):
			continue
		if skill_refusal(defs, o, kind, float(c.npc_skill_least)) != "" or float(o.skills.get(String(SKILL[kind]), 0.0)) < float(c.npc_skill_least):
			continue
		var d: int = Sight._dist(at, Places.area(world, oh).get_center())
		if d > int(c.npc_reach):
			continue
		var regard: float = Social.opinion(world, asker.id, o.id)
		if regard <= DISLIKE or not _can_spare(world, defs, o, oh, need):
			continue
		var trust: float = clampf(1.0 + regard / 25.0, 0.2, 4.0)
		out.append([o, float(o.skills.get(String(SKILL[kind]), 0.0)) * trust / (1.0 + float(d) / 50.0)])
	return out


static func _can_spare(world, defs, o, oh: String, need: Dictionary) -> bool:
	var stacks: Array = Places.stock(world, defs, Places.area(world, oh))
	match String(need.task):
		"bring":
			var game := game_items(defs)
			var n := 0
			for st in stacks:
				if game.has(String(st.item)):
					n += int(st.qty)
			return n >= int(cfg(defs).bring_least) and Sight._home_spare(world, defs, o, "nutrition")
		"labour":
			var ns: Array = []
			_builder_needs(world, defs, _members(world, oh), Places.area(world, oh), cfg(defs), ns)
			return ns.is_empty()   # (their own plan first)
		"forge":
			var n := 0
			for st in stacks:
				if (is_arm(defs, String(st.item)) if String(need.get("goods", "")) == "arms" else String(st.item) in need.get("items", [])):
					n += int(st.qty)
			return n >= (1 if String(need.get("goods", "")) == "arms" else 2)   # (a tool: they keep one)
		"tend":
			var Strain = Lazy.l("res://sim/systems/strain.gd")
			return Strain.strain_of(world, oh) <= 0.0 and Lazy.l("res://sim/systems/magic.gd").affordable(defs, o, Strain.TEND)
	return false


## A villager does the service off the map, at once (as the asks' helpers do), and is paid.
static func npc_serve(world, defs, o, pid: String, need: Dictionary) -> bool:
	var c := cfg(defs)
	var oh := Places.home_id(world, o)
	var members: Array = _members(world, pid)
	var pl := {"task": String(need.task), "u": roundi(float(need.u) * 1000.0), "want": int(need.get("want", 0)), "done": 0}
	for k in ["goods", "items", "sev"]:
		if need.has(k):
			pl[k] = need[k]
	var done := false
	match String(need.task):
		"bring", "forge":
			for s in Places.stores(world, defs, Places.area(world, oh)):
				var left: int = int(pl.want) - int(pl.done)
				if left <= 0:
					break
				_deliver(world, defs, s.storage, pid, String(need.task), pl, members[0], left)
			done = int(pl.done) > 0
			pl["want"] = int(pl.done)
		"labour":
			var Building = Lazy.l("res://sim/systems/building.gd")
			var plan = Building.get_plan(world, int(need.plan))
			if plan != null:
				var hours: float = minf(float(need.want), Building.hours_left(defs, plan))
				Building.add_labour(world, defs, o, plan, roundi(hours * Clock.HOUR))
				pl["want"] = int(ceil(hours))
				done = hours > 0.0
		"tend":
			var Strain = Lazy.l("res://sim/systems/strain.gd")
			var Magic = Lazy.l("res://sim/systems/magic.gd")
			if Magic.pay(world, defs, o, Strain.TEND, o.id):
				Strain.rite_at(world, defs, o, pid)
				done = true
	if not done:
		return false
	pay(world, defs, o, pid, int(members[0].id), weight(defs, pl), true)
	served(world, o, pid, String(need.kind))
	return true


# --- words ------------------------------------------------------------------------------------------

static func kind_words(kind: String) -> String:
	return {"healer": "a healer", "hunter": "a hunter", "builder": "a builder", "smith": "a smith", "caster": "a caster"}.get(kind, "help")


## What a need asks, in words: "Heal Hjalmar: sick with fever, and may not live".
static func need_words(world, defs, n: Dictionary) -> String:
	match String(n.get("task", "")):
		"heal":
			var p = world.entities.get(int(n.who))
			var nm: String = p.name if p != null else "someone"
			if String(n.need) == "sick":
				var what := String(defs.get_def("diseases", String(n.get("what", ""))).get("label", "sickness")).to_lower()
				return "Heal %s: sick with %s%s" % [nm, what, ", and may not live" if int(n.get("deadly", 0)) == 1 else ""]
			if String(n.need) == "wounded":
				return "Mend %s: badly wounded" % nm
			return "See to %s: hurt%s" % [nm, "" if int(n.get("treatable", 1)) == 1 else ", and it has set"]
		"bring":
			return "Bring them %d game (meat or fish): %s" % [int(n.want), "about %.1f days' food a head put by" % (float(n.get("days", 0)) / 10.0) if n.has("days") else "they're short"]
		"guard":
			return "Drive off the %s near them" % ("band camped" if String(n.get("what", "")) == "band" else "beasts prowling")
		"labour":
			return "Put %d hours into their %s" % [int(n.want), String(defs.get_def("structures", String(n.get("type", ""))).get("label", "plan")).to_lower()]
		"forge":
			if String(n.get("goods", "")) == "arms":
				return "Bring them %s: %d of theirs go unarmed" % ["a weapon" if int(n.want) == 1 else "%d weapons" % int(n.want), int(n.get("n", n.want))]
			return "Bring them %s: their work wants one" % _article(String(defs.get_def("items", String(n.get("fam", ""))).get("label", "a tool")).to_lower())
		"tend":
			return "Tend their land: %d%% strained" % int(n.get("sev", 0))
	return "Help them"


static func _article(s: String) -> String:
	return ("an " if s.substr(0, 1) in ["a", "e", "i", "o", "u"] else "a ") + s


static func _goods_words(defs, pl: Dictionary) -> String:
	if String(pl.task) == "bring":
		return "meat or fish"
	if String(pl.get("goods", "")) == "arms":
		return "a weapon"
	return String(defs.get_def("items", String(pl.get("fam", ""))).get("label", "the tool")).to_lower()


## Nothing of that kind needed: said plainly.
static func nothing_words(world, kind: String, pid: String) -> String:
	var nm := Places.label(world, pid) if pid != "" and world.place_ids.has(pid) else "That village"   # 0.91: a subject for "has" (it was "They has")
	match kind:
		"healer":
			return "%s has no need of a healer: nobody sick or hurt that they can't see to themselves." % nm
		"hunter":
			return "%s has no need of a hunter: food enough put by, and nothing prowling near." % nm
		"builder":
			return "%s has no need of a builder: no plan of theirs with its materials in and work left." % nm
		"smith":
			return "%s has no need of a smith: everyone armed, and their work has its tools." % nm
		"caster":
			return "%s has no need of a caster: their land is at rest, as far as anyone there knows." % nm
	return "%s needs nothing of the kind just now." % nm


## The pledge in words, for the Need you tab.
static func pledge_words(world, defs, pl: Dictionary) -> String:
	var place := Places.mid(world, String(pl.get("place", ""))) if world.place_ids.has(String(pl.get("place", ""))) else "them"
	var left: int = maxi(0, (int(pl.get("until", 0)) - world.time) / Clock.HOUR)
	var lw := "%d hours left" % left
	match String(pl.get("task", "")):
		"heal":
			var p = world.entities.get(int(pl.get("who", -1)))
			return "You offered to heal %s at %s (%s)." % [p.name if p != null else "them", place, lw]
		"bring":
			return "You offered %s %d game: %d handed over (%s). Hand it to anyone of theirs." % [place, int(pl.want), int(pl.done), lw]
		"forge":
			return "You offered %s %s: %d of %d handed over (%s). Hand it to anyone of theirs." % [place, _goods_words(defs, pl), int(pl.done), int(pl.want), lw]
		"labour":
			return "You offered %d hours on %s's %s: %.1f done (%s)." % [int(pl.want), place, String(defs.get_def("structures", String(pl.get("type", ""))).get("label", "plan")).to_lower(), float(pl.done) / Clock.HOUR, lw]
		"tend":
			return "You offered to tend %s's land (%s)." % [place, lw]
		"guard":
			return "You offered to drive off what threatens %s (%s)." % [place, lw]
	return "You offered %s your help (%s)." % [place, lw]


## What a kept service of this weight would bring, roughly, for the offer's row.
static func pay_words(world, defs, n: Dictionary, target) -> String:
	var c := cfg(defs)
	var pl := {"task": String(n.task), "u": roundi(float(n.u) * 1000.0), "want": int(n.get("want", 0)), "sev": int(n.get("sev", 0))}
	if String(n.task) in ["bring", "forge"]:
		pl["val"] = roundi(float(c.worth_ref))   # (about what such goods are worth)
	var w := weight(defs, pl)
	var pid := Places.home_id(world, target)
	var bits := "%s would think about %d better of you, the rest of %s about %d" % [target.name, roundi(float(c.regard_asked) * w), Places.mid(world, pid), roundi(float(c.regard_house) * w)]
	if String(n.task) == "heal":
		return bits + ", and the healing is thanked besides."
	if spare_of(world, defs, pid) > 0.0:
		return bits + "; they have food to spare, and may press something on you."
	return bits + "."
