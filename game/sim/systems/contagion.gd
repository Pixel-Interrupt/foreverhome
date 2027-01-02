extends RefCounted
## 0.50: sickness passes along real contact (the player, after the century: "there's a bunch of food
## for everyone... what I do is inconsequential"; "make sure it scales nicely"). Once a day, from
## Disease.day (live for everyone in every tier, and in the day step of a skip), for each
## sickness that passes on (`contagious`), as continuous functions of how the world is lived in:
##
## * **Exposure** of each well person, summed over the sick (config `contagion`, data/config/
##   plague.json): sleeping under one roof (`dwelling`), the same home (`home`, spread over `mix`
##   of its people a day: a big village isn't one room), a partner, parent, child or friend at
##   home sitting with them (`bond`: they come whether the sick are kept apart or not), the
##   healer who nurses them (`tend`), every meeting today with a sick person of another home (the
##   day's events: chats, trades, lessons, feasts, calls, a trader at the store: `met`), and sick
##   friends elsewhere (`friend_away`: calls back and forth, the same in every tier and the skip).
##   Roof and home exposure x the season (`season`: winter is indoors). A case passes on less
##   once treated (`treated`), kept apart (`apart`) or laid up in an infirmary (`infirmary`).
##   The chance of catching it is 1 - e^(-contact_per_day x exposure), x the frail (`frailty` by
##   age, square-rooted), the hungry and the cold.
## * **First cases** (`spark_per_day`): a person's daily chance, x how many share their home and
##   roof (`crowd`), x the season; `outside_per_meeting` for each meeting with someone from beyond
##   (a far trader, a traveller, a band); `animals_per_day` for each kept animal at home a head.
##   Three people on a homestead rarely see one; sixty in villages that trade see one now and then.
## * **Recovered people resist** it for the disease's `resist_days` (`ai.resist` {id: day}),
##   or for life (`immune_after`).
## * **Keeping the sick apart** (`ai.apart`): a household whose best healer has `apart_medicine`
##   Medicine, or that has an infirmary, keeps its contagious sick apart (lonely: `apart_mood`);
##   the player asks it of someone, or does it themself (command `keep_apart`). **Staying away**
##   (`ai.shun`, or by nature: the timid): roof and home exposure x `shun`, a cost in mood
##   (`shun_mood`) while someone at home is sick, and a healer staying away tends nobody.
##
## One draw from world.rng per person per contagious sickness a day, in the people's order; the
## work is the sick times their contacts (the kept roster and bond index), never all pairs.

const Clock := preload("res://sim/core/clock.gd")
const Prof := preload("res://sim/core/prof.gd")   # (tools only: a bool test when off)
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")

const MEET_KINDS_SKIPPED := ["theft", "theft_found", "boat_taken", "heard_of", "suspects", "witnessed_dark", "witnessed_raising", "raided", "bond_ended"]
const MAX_MEETING := 16       # a feast's guests: the first this many meet one another
const BONDS_CLOSE := ["partner", "parent", "friend"]
const NONE := {}


## Ages in years -> the config's frailty (1 for a grown adult).
static func frailty(world, defs, e) -> float:
	return frailty_at(defs.config.contagion.frailty, float(world.time - int(e.born)) / float(Clock.year_seconds(defs.config.calendar)))


static func frailty_at(pts: Array, age: float) -> float:
	if pts.is_empty():
		return 1.0
	if age <= float(pts[0][0]):
		return float(pts[0][1])
	for i in range(1, pts.size()):
		if age <= float(pts[i][0]):
			return lerpf(float(pts[i - 1][1]), float(pts[i][1]), (age - float(pts[i - 1][0])) / maxf(0.001, float(pts[i][0]) - float(pts[i - 1][0])))
	return float(pts[-1][1])


static func resisting(world, e, disease_id: String) -> bool:
	return Clock.day(world.time) < int(e.ai.get("resist", NONE).get(disease_id, -1))


## Over it: resisted for its resist_days (systems/disease.gd calls it at recovery).
static func recovered(world, defs, e, disease_id: String) -> void:
	var days := float(defs.get_def("diseases", disease_id).get("resist_days", 0.0))
	if days <= 0.0:
		return
	var r: Dictionary = e.ai.get("resist", {})
	r[disease_id] = Clock.day(world.time) + int(ceil(days))
	e.ai["resist"] = r


## Passes it on now: a contagious case in a stage that spreads.
static func infectious(defs, c: Dictionary) -> bool:
	var d: Dictionary = defs.get_def("diseases", String(c.id))
	if not bool(d.get("contagious", false)):
		return false
	return bool(Lazy.l("res://sim/systems/disease.gd").stage_def(defs, c).get("spreads", true))


static func carrying(defs, e) -> bool:
	for c in e.conditions:
		if infectious(defs, c):
			return true
	return false


static func kept_apart(world, e) -> bool:
	return e.ai.has("apart")


static func shunning(world, defs, e) -> bool:
	if int(e.ai.get("shun", 0)) > world.time:
		return true
	return e.id != world.pc and Lazy.l("res://sim/systems/traits.gd").has(defs, e, "timid")


## The day's part: who keeps apart, then who catches what. `people`: the living, in id order.
## 0.55: `only` (the night's parts: a part's own people, households whole) are those whose
## household chooses and who may fall ill today; the exposure is from everyone's sick.
static func day(world, defs, people: Array, only = null) -> void:
	var pt := Prof.t()
	var ctx := context(world, defs, people)
	pt = Prof.lap("contagion context", pt)
	var mine: Array = people if only == null else only
	_choices(world, defs, mine, ctx)
	pt = Prof.lap("contagion choices", pt)
	var Disease = Lazy.l("res://sim/systems/disease.gd")
	var kinds := []
	var rates := []
	var exposures := []
	for id in defs.listed("diseases"):
		if bool(defs.get_def("diseases", id).get("contagious", false)):
			kinds.append(id)
			rates.append(_rates(defs, id))
			exposures.append(_exposure(world, defs, people, id, ctx))
	pt = Prof.lap("contagion exposure", pt)
	# One draw a person a day (0.50 speed): the day's chances of each sickness side by side
	# (small, so their sum is the chance of any), the roll falling in one of them names it.
	for e in mine:
		if not e.alive or e.ai.has("undead"):
			continue
		var opts := []
		var total := 0.0
		for k in kinds.size():
			var id: String = kinds[k]
			if not e.conditions.is_empty() and Disease.has(e, id):
				continue
			if e.ai.has("immune") and Disease.immune(e, id):
				continue
			if e.ai.has("resist") and resisting(world, e, id):
				continue
			var ch := _chance(e, rates[k], ctx, exposures[k])
			if float(ch[0]) > 0.0:
				ch.append(id)
				opts.append(ch)
				total += float(ch[0])
		if total <= 0.0:
			continue
		var roll: float = world.rng.randf()
		if roll >= minf(1.0, total):
			continue
		for ch in opts:
			if roll < float(ch[0]):
				var source = int(ch[2]) if roll < float(ch[1]) and int(ch[2]) >= 0 else String(ch[3])
				Disease.fall_ill(world, defs, e, String(ch[4]), {"from": source})
				break
			roll -= float(ch[0])


## What the day's catching reads, worked out once a day (0.50 speed: never per pair): who
## sleeps under which roof (the dwelling their bed is in) and how many, the day's meetings, each
## one's home, each home's people, its best healer who isn't keeping away (`nurse`) and best
## healer of all (`healer`), who is keeping away (`shun`), and per person (`per`): the crowding
## a first case goes by (x the season), travellers met, beasts at home a head, and their
## susceptibility (sqrt frailty x hungry x cold).
static func context(world, defs, people: Array) -> Dictionary:
	var cfg: Dictionary = defs.config.contagion
	var Disease = Lazy.l("res://sim/systems/disease.gd")
	var indoor := float(cfg.season.get(Clock.season(world.time, defs.config.calendar), 1.0))
	var pts: Array = cfg.frailty
	var year := float(Clock.year_seconds(defs.config.calendar))
	var hungry := float(cfg.hungry)
	var cold := float(cfg.cold)
	var roof := {}
	var under := {}
	var homes := {}
	var members := {}
	var shun := {}
	var sus := {}
	var nurse := {}
	var healer := {}
	for e in people:
		if e.bed != null:
			var dw = world.dwelling_at(e.bed)
			if dw != null:
				roof[e.id] = int(dw.id)
				under[int(dw.id)] = int(under.get(int(dw.id), 0)) + 1
		var h := Places.home_id(world, e)
		if e.ai.has("cure"):   # 1.7: gone to be healed: of the village they lie in, and of none on the road
			h = Lazy.l("res://sim/systems/cure.gd").at(e)
		homes[e.id] = h
		if h != "" and not members.has(h):
			members[h] = Places.members(world, h)
		var shuns := shunning(world, defs, e)
		if shuns:
			shun[e.id] = true
		sus[e.id] = sqrt(frailty_at(pts, float(world.time - int(e.born)) / year)) * (hungry if Disease.is_hungry(defs, e) else 1.0) * (cold if Disease.is_cold(world, defs, e) else 1.0)
		var med := float(e.skills.get("medicine", 0.0))
		if h != "" and med >= 1.0:
			if not shuns and (not nurse.has(h) or med > float(nurse[h].skills.medicine)):
				nurse[h] = e
			if not healer.has(h) or med > float(healer[h].skills.medicine):
				healer[h] = e
	var animals := {}
	var home_n := {}
	var Livestock = Lazy.l("res://sim/systems/livestock.gd")
	for h in members:
		home_n[h] = members[h].size()
		if not Places.is_group_home(h):
			animals[h] = Livestock.owned(world, h).size()
	var meets := _meetings(world, defs)
	var outside: Dictionary = meets.get("_outside", NONE)
	var ctx := {"cfg": cfg, "indoor": indoor, "roof": roof, "under": under, "meets": meets, "outside": outside, "homes": homes,
			"animals": animals, "home_n": home_n, "members": members, "shun": shun, "sus": sus, "nurse": nurse, "healer": healer}
	_per(ctx, people)
	return ctx


## ctx.per: id -> [crowding x season, travellers met, beasts at home a head, susceptibility]
## (worked out again by the tests after they change the context).
static func _per(ctx: Dictionary, people: Array) -> void:
	var per := {}
	var crowd := float(ctx.cfg.crowd)
	for e in people:
		var h: String = ctx.homes.get(e.id, "")
		var at_home: int = maxi(1, int(ctx.home_n.get(h, 1))) if h != "" else 1
		per[e.id] = [float(ctx.indoor) * float(at_home + int(ctx.under.get(ctx.roof.get(e.id, -1), 1))) / crowd,
				float(ctx.outside.get(e.id, 0)), float(ctx.animals.get(h, 0)) / float(at_home), float(ctx.sus.get(e.id, 1.0))]
	ctx["per"] = per


## A sickness's rates: [spark_per_day, outside_per_meeting, animals_per_day, contact_per_day].
static func _rates(defs, disease_id: String) -> Array:
	var c: Dictionary = defs.get_def("diseases", disease_id).catch
	return [float(c.get("spark_per_day", 0.0)), float(c.get("outside_per_meeting", 0.0)), float(c.get("animals_per_day", 0.0)), float(c.get("contact_per_day", 0.0))]


## [chance, of it from contact, who gave most (-1), how a first case came] for one person.
static func _chance(e, r: Array, ctx: Dictionary, exposure: Dictionary) -> Array:
	var pp: Array = ctx.per.get(e.id, NO_PER)
	var from_crowd: float = float(r[0]) * float(pp[0])
	var from_outside: float = float(r[1]) * float(pp[1])
	var from_beasts: float = float(r[2]) * float(pp[2])
	var first: float = minf(1.0, from_crowd + from_outside + from_beasts)
	var ex = exposure.get(e.id)
	var contact := 0.0
	var from := -1
	if ex != null and float(r[3]) > 0.0:
		contact = 1.0 - exp(-float(r[3]) * float(ex[0]))
		from = int(ex[1])
	var chance: float = 1.0 - (1.0 - contact) * (1.0 - first)
	if chance > 0.0:
		chance = minf(1.0, chance * float(pp[3]))
		contact = minf(1.0, contact * float(pp[3]))
	var how := "outside" if from_outside > 0.0 and from_outside >= maxf(from_crowd, from_beasts) else ("animals" if from_beasts > from_crowd else "spark")
	return [chance, contact, from, how]

const NO_PER := [0.0, 0.0, 0.0, 1.0]


## {chance, contact, from, first, first_how} that `e` falls ill of `disease_id` today (the tests,
## the screen): contact by the exposure; a first case by the crowding, the travellers met and the
## beasts kept close; x the frail, the hungry, the cold.
static func chances(_world, defs, e, disease_id: String, ctx: Dictionary, exposure: Dictionary) -> Dictionary:
	_per(ctx, [e])
	var r := _rates(defs, disease_id)
	var ch := _chance(e, r, ctx, exposure)
	var pp: Array = ctx.per[e.id]
	return {"chance": ch[0], "contact": ch[1], "from": ch[2], "first_how": ch[3],
			"first": minf(1.0, float(r[0]) * float(pp[0]) + float(r[1]) * float(pp[1]) + float(r[2]) * float(pp[2]))}

const NO_EXPOSURE := [0.0, -1, 0.0]


## id -> [exposure, the id of whoever gave the most of it, that most] for one sickness.
static func exposure(world, defs, people: Array, disease_id: String, ctx: Dictionary) -> Dictionary:
	return _exposure(world, defs, people, disease_id, ctx)


static func _exposure(world, defs, people: Array, disease_id: String, ctx: Dictionary) -> Dictionary:
	var cfg: Dictionary = ctx.cfg
	var indoor: float = ctx.indoor
	var roof: Dictionary = ctx.roof
	var homes: Dictionary = ctx.homes
	var meets: Dictionary = ctx.meets
	var shun: Dictionary = ctx.shun
	var shun_x := float(cfg.shun)
	var out := {}
	var Buildings = Lazy.l("res://sim/systems/buildings.gd")
	for s in people:
		if not s.alive or s.conditions.is_empty():
			continue
		var c := {}
		for x in s.conditions:
			if String(x.id) == disease_id:
				c = x
		if c.is_empty() or not infectious(defs, c):
			continue
		var shed := float(cfg.treated) if bool(c.get("treated", false)) else 1.0
		var away := shed
		if kept_apart(world, s):
			away *= float(cfg.apart)
		elif Buildings.lying_in(world, defs, s, "recovery") > 1.0:
			away *= float(cfg.infirmary)
		var h: String = homes.get(s.id, "")
		var my_roof: int = int(roof.get(s.id, -1))
		if h != "":
			var members: Array = ctx.members.get(h, NO_PEOPLE)
			var per_pair: float = float(cfg.home) * minf(1.0, float(cfg.mix) / float(maxi(1, members.size() - 1))) * indoor * away
			var under_roof: float = float(cfg.dwelling) * indoor * away
			for o in members:
				if o == s:
					continue
				var w: float = under_roof if my_roof >= 0 and int(roof.get(o.id, -2)) == my_roof else per_pair
				if shun.has(o.id):
					w *= shun_x
				_add(out, o.id, w, s.id)
			var nurse = ctx.nurse.get(h)   # their nurse: the best healer at home who isn't keeping away
			if nurse != null and nurse != s:
				_add(out, nurse.id, float(cfg.tend) * shed, s.id)
		for b in Social.bonds_of(world, s.id):
			if not b.type in BONDS_CLOSE:
				continue
			var oid := Social.other(b, s.id)
			if not homes.has(oid):
				continue   # (not among the living people)
			if h != "" and homes[oid] == h:
				_add(out, oid, float(cfg.bond) * shed, s.id)
			elif String(b.type) == "friend":
				_add(out, oid, float(cfg.friend_away) * shed, s.id)
		for oid in meets.get(s.id, NO_PEOPLE):
			if homes.get(oid, "") != h or h == "":
				_add(out, oid, float(cfg.met) * away, s.id)
	return out

const NO_PEOPLE := []


## The households' choices for the day: their contagious sick kept apart (or let back), what
## being kept apart and keeping away cost in mood.
static func _choices(world, defs, people: Array, ctx: Dictionary) -> void:
	var cfg: Dictionary = ctx.cfg
	var Buildings = Lazy.l("res://sim/systems/buildings.gd")
	var sick_at := {}
	var infirmary := {}
	for s in people:
		if not s.alive or (s.conditions.is_empty() and not s.ai.has("apart")):
			continue
		if not carrying(defs, s):
			s.ai.erase("apart")
			continue
		var h: String = ctx.homes.get(s.id, "")
		sick_at[h] = true
		if s.ai.has("apart"):
			Social.add_moodlet(world, s, float(cfg.apart_mood), 24.0, "kept apart")
			continue
		if s.id == world.pc and not world.skipping:
			continue   # the player's own call (command keep_apart)
		if h == "" or Places.is_group_home(h):
			continue
		var who = ctx.healer.get(h)
		if who == s:
			who = null
			for o in ctx.members.get(h, NO_PEOPLE):
				if o != s and float(o.skills.get("medicine", 0.0)) > (0.0 if who == null else float(who.skills.medicine)):
					who = o
		if not infirmary.has(h):
			infirmary[h] = not Buildings.at_home(world, defs, Places.area(world, h), "recovery").is_empty()
		if (who != null and float(who.skills.get("medicine", 0.0)) >= float(cfg.apart_medicine)) or bool(infirmary[h]):
			s.ai["apart"] = 1
			world.record("kept_apart", [s.id] + ([who.id] if who != null else []), {"place": h}, s.id == world.pc)
			Social.add_moodlet(world, s, float(cfg.apart_mood), 24.0, "kept apart")
	if sick_at.is_empty():
		return
	for e in people:
		if e.alive and int(e.ai.get("shun", 0)) > world.time and sick_at.has(ctx.homes.get(e.id, "")):
			Social.add_moodlet(world, e, float(cfg.shun_mood), 24.0, "keeping away from the sick")


static func _add(out: Dictionary, id: int, amount: float, from: int) -> void:
	var cur = out.get(id)
	if cur == null:
		out[id] = [amount, from, amount]
		return
	cur[0] = float(cur[0]) + amount
	if amount > float(cur[2]):
		cur[1] = from
		cur[2] = amount


## The day's meetings from the event log: id -> [ids met] (both ways, repeats kept), and
## "_outside": id -> meetings with someone from beyond (a far trader, a traveller, a band).
static func _meetings(world, defs) -> Dictionary:
	var out := {}
	var outside := {}
	var since: int = world.time - Clock.DAY
	var start: int = world.events.size()
	while start > 0 and int(world.events[start - 1].t) > since:
		start -= 1
	for i in range(start, world.events.size()):
		var ev: Dictionary = world.events[i]
		var kind := String(ev.kind)
		if kind in MEET_KINDS_SKIPPED:
			continue
		var who: Array = ev.who
		if kind == "trader_at":
			var pid := String(ev.data.get("place", ""))
			who = [who[0]] if not who.is_empty() else []
			for o in Places.members(world, pid):
				who.append(o.id)
		if who.size() < 2:
			continue
		var n: int = mini(who.size(), MAX_MEETING)
		for a in n:
			for b in range(a + 1, n):
				var ia := int(who[a])
				var ib := int(who[b])
				if ia == ib:
					continue
				var ea = world.entities.get(ia)
				var eb = world.entities.get(ib)
				if ea == null or eb == null or ea.kind != "person" or eb.kind != "person":
					continue
				if not out.has(ia):
					out[ia] = []
				if not out.has(ib):
					out[ib] = []
				out[ia].append(ib)
				out[ib].append(ia)
				if _from_beyond(world, eb):
					outside[ia] = int(outside.get(ia, 0)) + 1
				if _from_beyond(world, ea):
					outside[ib] = int(outside.get(ib, 0)) + 1
	out["_outside"] = outside
	return out


static func _from_beyond(world, e) -> bool:
	if e.ai.has("trader"):
		return true
	var h := Places.home_id(world, e)
	return h == "" or Places.is_group_home(h)




# --- the player's choices (commands keep_apart, keep_away) ----------------------------------

## "" when `who` may ask `target` (or themself) to keep apart, else why not.
static func apart_refusal(world, defs, who, target) -> String:
	if target == null or target.kind != "person" or not target.alive:
		return "Nobody to ask."
	if not carrying(defs, target):
		return "%s has nothing that passes on." % ("You have" if target == who else target.name + " has")
	if kept_apart(world, target):
		return "%s already keeping apart." % ("You're" if target == who else target.name + " is")
	if target != who:
		if who.pos == null or target.pos == null or maxi(absi(who.pos.x - target.pos.x), absi(who.pos.y - target.pos.y)) > 2:
			return "You'd need to be beside %s." % target.name
	return ""


## Keeps `target` apart until they're over it: themself, or someone who agrees (by regard,
## the honour chance: a stranger may well say no). "" when done, else why not.
static func keep_apart(world, defs, who, target) -> String:
	var why := apart_refusal(world, defs, who, target)
	if why != "":
		return why
	if target != who and Places.home_id(world, target) != Places.home_id(world, who):
		if world.rng.randf() >= Social.honour_chance(world, target.id, who.id):
			world.record("apart_refused", [target.id, who.id], {}, true)
			return "%s won't be shut away on your word." % target.name
	target.ai["apart"] = 1
	world.record("kept_apart", [target.id, who.id], {"place": Places.home_id(world, target), "asked": true}, who.id == world.pc or target.id == world.pc)
	return ""


## Staying away from the sick for `days` (0 ends it): fewer of them catch you, a cost in mood.
static func keep_away(world, e, days: float) -> void:
	if days <= 0.0:
		e.ai.erase("shun")
	else:
		e.ai["shun"] = world.time + int(days * Clock.DAY)
