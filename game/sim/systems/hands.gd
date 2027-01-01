extends RefCounted
## 1.6 (hands_by_gap, no_empty_errands): who gathers food, and when there is any use in it. The designer,
## 2026-12-28, on a mining village whose people gathered all autumn and idled all winter: only as many
## people gather as the gap and the days left call for, the best at it first, and the rest keep to their
## own work (systems/longing.gd); and nobody is sent where there is none to be had.
##
##  - **How many** (`called`): the food a day the household must bring in is what its people eat, and
##    the gap up to the winter's store shared over the days left: until winter comes, or as many days
##    as its food would last if those are fewer (a thin store is never left to the last week); more
##    when the store has fallen behind the year's even climb (Priorities.winter_share), made good in a
##    few days (that climb starts from a standing few days' food: Priorities.climb). Its people are counted
##    off, whoever would bring in most first, until their days' gathering comes to that: each food only
##    as far as the land gives it in a day and the stores have room for it fresh, so a second fisher is
##    reckoned at what is left to gather, on the ground as it is worked, at the strength they have.
##    The best of them goes and isn't counted on: anyone can fall ill, be hurt, or be sent for, and the
##    others' days must close the gap without them. So a home of one or two sends whoever it has, a home of
##    three nearly always all, and a big village one more than it reckons it needs. (It is for the want of
##    slack, not a cure for thin stores: over two skipped years as many villages emptied with it as without.)
##    The player isn't counted on while they are played, and in skipped days they are, like anyone: left
##    out there too, they never gathered at all, and their village went hungry three times as often as in 1.5.
##    (Reckoned at the best food for everyone, spring sent too few, and small villages went hungry.)
##    As the gap grows so do the hands, up to everyone; as it closes they go back to their work.
##  - **Whether there is any** (`to_be_had`): a gathering of food this season that they hold the tool
##    for, that home has room for, and that the land in the village's reach has at all. With none, the
##    want stays a want, and trade is what meets it (Rounds: `winter_food_by_trade`).
##
## Both are asked by the hour's think in both live tiers and by the day step. What was found when it was
## measured: the empty errands came from the household's own food want, which sent people out in winter
## with nothing in season (every hour of them in a fed village's five days), not from the idle being
## asked to do their share, which was only the smaller second way in.
##
## Driven by: the household's food want (Priorities) and the needs behind it.
## Over-optimised: a village that frees every hand it can lives by a thin margin, and a bad harvest or
## a sick forager finds it with few people used to the work.
## Ties and cost: Priorities, Surplus's people who are away, Land, the day step's supply of the land.
## Once a home a game hour (forgotten on a save, as the wants are); a multiplication a person a food.
## Nothing is saved and no draw is made.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Needs := preload("res://sim/systems/needs.gd")

const PRIORITIES := "res://sim/systems/priorities.gd"
const AI := "res://sim/systems/ai.gd"
const DAY_SHARE := 0.5   # of a working day, what a gatherer spends gathering (the rest walks, carries, and does other chores)
const ROT := 0.1         # of what is eaten, what spoils
const CATCH_UP := 3.0    # days to make good a store behind the year's even climb
const NONE := {}

static var _cache := {}


static func forget(world) -> void:
	var me := "%d|" % world.get_instance_id()
	for k in _cache.keys():
		if String(k).begins_with(me):
			_cache.erase(k)


static func _memo(world, home_id: String) -> Dictionary:
	var hour: int = world.time / Clock.HOUR
	var key := "%d|%s" % [world.get_instance_id(), home_id]
	var got = _cache.get(key)
	if got == null or int(got.hour) != hour:
		if _cache.size() > 256:
			_cache.clear()
		got = {"hour": hour, "had": {}}
		_cache[key] = got
	return got


## What the land in `home_id`'s reach gives of food now: {process: nutrition an hour in a plain hand}.
static func _table(world, defs, home_id: String, memo: Dictionary) -> Dictionary:
	if memo.has("table"):
		return memo.table
	var out := {}
	var most := {}
	var ground := {}
	var place = null
	for p in world.map.places:
		if String(p.id) == home_id:
			place = p
			break
	if place != null:
		var Farming = Lazy.l("res://sim/systems/farming.gd")
		var Land = Lazy.l("res://sim/systems/land.gd")
		var Bent = Lazy.l("res://sim/systems/bent.gd")
		var A = Lazy.l(AI)
		var supply: Dictionary = Lazy.l("res://sim/systems/chronicle.gd")._supply_for(world, defs, place)
		var c: Vector2i = (place.area as Rect2i).get_center()
		var step: int = Land.cell_size(defs)
		for pid in A.food_processes(world, defs):
			if int(supply.get(pid, 0)) <= 0 or not Farming.in_season(world, defs, pid):
				continue
			var best := 0.0
			for dy in [-step, 0, step]:
				for dx in [-step, 0, step]:
					best = maxf(best, float(Land.mult_at(world, defs, String(pid), Vector2i(clampi(c.x + dx, 0, world.map.width - 1), clampi(c.y + dy, 0, world.map.height - 1)))))
			var plain: float = float(A._food_rate(defs, pid)) * 60.0 * float(Bent.food_work_mult(world, defs, home_id, pid))
			var d: Dictionary = defs.get_def("processes", pid)
			out[String(pid)] = plain * best
			ground[String(pid)] = best
			var items := 0
			for o in d.outputs:
				items += int(o.qty)
			most[String(pid)] = plain * float(d.labour_minutes) / 60.0 * ceilf(float(supply[pid]) / maxf(1.0, items))
	memo["table"] = out
	memo["most"] = most       # what the land gives of it in a day, in nutrition, on untouched ground
	memo["ground"] = ground   # how good the ground is, against untouched
	return out


## The best ground for wild food in `home_id`'s reach now, against untouched ground (Rounds.forage).
static func best_wild(world, defs, home_id: String) -> float:
	var memo := _memo(world, home_id)
	_table(world, defs, home_id, memo)
	var Land = Lazy.l("res://sim/systems/land.gd")
	var best := 0.0
	for pid in memo.get("ground", NONE):
		if Land.wild(defs, pid):
			best = maxf(best, float(memo.ground[pid]))
	return best


## The foods `e` could gather now, [[nutrition an hour, process]], in the order they go for them.
static func _foods(world, defs, e, h: String) -> Array:
	var memo := _memo(world, h)
	if memo.had.has(e.id):
		return memo.had[e.id]
	var table := _table(world, defs, h, memo)
	var out := []
	if not table.is_empty():
		var Work = Lazy.l("res://sim/systems/work.gd")
		for pid in Lazy.l(AI).household_foods(world, defs, e):   # (their tool for it, and home's room for it)
			if float(table.get(pid, 0.0)) > 0.0:
				out.append([float(table[pid]) * float(Work.yield_mult(defs, e, defs.get_def("processes", pid))), String(pid)])
		if not Lazy.l(AI).preparing(world, defs):   # (before winter they go for what keeps longest first, as household_foods has them)
			out.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	memo.had[e.id] = out
	return out


## The most food an hour's gathering gives `e` now, in nutrition (0: there is none for them to gather).
static func rate(world, defs, e, home_id := "") -> float:
	var h: String = home_id if home_id != "" else Places.home_id(world, e)
	if h == "" or Places.is_group_home(h) or not world.place_ids.has(h):
		return 0.0
	var foods := _foods(world, defs, e, h)
	return foods.reduce(func(m, f): return maxf(m, float(f[0])), 0.0)


## Whether there is any food for `e` to gather now. Someone with no village to gather about looks for
## it as they always did.
static func to_be_had(world, defs, e) -> bool:
	var h := Places.home_id(world, e)
	return h == "" or Places.is_group_home(h) or not world.place_ids.has(h) or rate(world, defs, e, h) > 0.0


## Those of `home_id` the gap calls on to gather food today, {id: true}: food in store `have` against
## `want` by winter (or, in winter, for what is left of it), both in nutrition.
## `ctx`: the day step's (its ground's yield today, and its room for what won't keep).
static func called(world, defs, home_id: String, have: float, want: float, ctx := NONE) -> Dictionary:
	var out := {}
	var P = Lazy.l(PRIORITIES)
	var folk: Array = P.members(world, home_id)
	if folk.is_empty() or have >= want:
		return out
	var cal: Dictionary = defs.config.calendar
	var eats: float = float(P._per_day(defs, "nutrition")) * folk.size()
	var left := maxf(1.0, minf(float(days_left(world.time, cal)), have / maxf(eats, 0.01)))
	var share: float = float(P.winter_share(world.time, cal)) if Clock.season(world.time, cal) != "winter" else 1.0
	var by_now: float = minf(want, P.climb(share, want, float(P.STANDING_DAYS) * eats))
	var need: float = eats * (1.0 + ROT) + maxf((want - have) / left, (by_now - have) / CATCH_UP)
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	var Surplus = Lazy.l("res://sim/systems/surplus.gd")
	var rows := []
	for e in folk:
		if e.id == world.pc and ctx.is_empty():   # (while they are played, what they do is theirs to say; in a skipped day they gather like anyone)
			continue
		var r := rate(world, defs, e, home_id)
		if r > 0.0:
			# somebody in a break, on an errand, or not grown isn't counted on, but goes when the rest aren't enough
			# (left out, one alone and hungry broke, and starved at home all summer with food in reach)
			var sure: bool = not (e.in_break or Surplus.BUSY.any(func(k): return e.ai.has(k)) or not Trouble._grown(world, defs, e))
			rows.append([r if sure else 0.0, int(e.id), e])
	if rows.is_empty():
		return out
	rows.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var memo := _memo(world, home_id)
	var room := _room(world, defs, home_id, folk.size(), memo, ctx)   # nutrition left to gather of each today
	var first := true
	var worked := {}   # (the day step's: the ground as it is worked today, asked only of what they'd gather)
	for row in rows:
		if need <= 0.0:
			break
		out[row[1]] = true
		if float(row[0]) <= 0.0:
			continue
		if first:   # (the best of them goes, and the rest must do without: anyone can fall ill)
			first = false
			continue
		var hours: float = float(defs.config.chronicle.work_hours_per_day) * DAY_SHARE * float(Needs.capacity(defs, row[2]))
		for f in _foods(world, defs, row[2], home_id):
			if not ctx.is_empty() and not worked.has(f[1]):
				worked[f[1]] = float(Lazy.l("res://sim/systems/land.gd").abstract_yield(world, defs, home_id, f[1])) / maxf(0.01, float(memo.ground[f[1]]))
			var an_hour: float = float(f[0]) * float(worked.get(f[1], 1.0))
			var got: float = minf(an_hour * hours, float(room.get(f[1], 0.0)))
			if got <= 0.0:
				continue
			room[f[1]] = float(room[f[1]]) - got
			hours -= got / an_hour
			need -= got
			if hours <= 0.01:
				break
	return out


## Of each food, what there is to gather in a day: what the land gives, and no more of what won't keep
## than the stores have room for (Chronicle's `fresh`, items).
static func _room(world, defs, home_id: String, people: int, memo: Dictionary, ctx: Dictionary) -> Dictionary:
	var C = Lazy.l("res://sim/systems/chronicle.gd")
	var fresh: Dictionary = ctx.fresh if ctx.has("fresh") else C._fresh_rooms(world, defs, Places.area(world, home_id), people, memo.table.keys())
	var out := {}
	for pid in memo.table:
		var most := float(memo.most[pid])
		var items: int = C._fresh_cap(defs, pid, fresh)
		if items < 1 << 29:
			var nut := 0.0
			for o in defs.get_def("processes", pid).outputs:
				nut = maxf(nut, float(defs.get_def("items", o.item).get("properties", {}).get("nutrition", 0.0)))
			most = minf(most, nut * items)
		out[pid] = most
	return out


## Days until winter comes, or in winter until it ends.
static func days_left(t: int, cal: Dictionary) -> int:
	var days: int = int(cal.season_days)
	var into: int = posmod(Clock.day(t) - cal.seasons.find("winter") * days, days * cal.seasons.size())
	return days - into if into < days else days * cal.seasons.size() - into


## The live tiers: whether `e` is one of those their household's food want (`food`, Priorities' {have,
## want}) calls on this hour.
static func goes(world, defs, e, food: Dictionary) -> bool:
	var h := Places.home_id(world, e)
	var memo := _memo(world, h)
	if not memo.has("called"):
		var P = Lazy.l(PRIORITIES)
		var cal: Dictionary = defs.config.calendar
		var want := float(food.want)
		if Clock.season(world.time, cal) != "winter":
			want = maxf(want, P.winter_food(world, defs, h, float(P.members(world, h).size())))   # (what it comes to by winter: today's is as far as the climb has got)
		memo["called"] = called(world, defs, h, float(food.have), want)
	return memo.called.has(int(e.id))


## The day step and tier 3: whether `e` gathers in today's food round (`ctx`: the household's day).
static func goes_today(world, defs, e, home: Rect2i, ctx: Dictionary) -> bool:
	if not ctx.has("called"):
		ctx["called"] = called(world, defs, Places.home_id(world, e), Places.food_at(world, defs, home), float(ctx.target), ctx)
	return ctx.called.has(int(e.id))
