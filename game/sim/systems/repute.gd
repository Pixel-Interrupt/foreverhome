extends RefCounted
## Reputation (0.59). Playtest: "if I go around other villages healing people, I should get a
## reputation for healing people. People I haven't met should know of me as a healer, and come to
## my village for healing. Similarly, if I steal shit, I get a reputation for stealing... Tie it
## into base game mechanics as much as possible so we aren't layering more and more standalone
## features on."
##
## There is no new meter. A reputation is word of deeds, carried as news (systems/news.gd):
##  - What someone does is read from the event log with the rest of the news (`from_event`, from
##    News._from_event, an hour at a time): each `sources` entry of config `repute` maps an event
##    already written (treated, built for another village, a gift, a theft seen...) to a kind of
##    deed (`deeds`: healer, helper, thief...). The doer's name for it grows (`ai.deeds` {kind:
##    [tenths, when]}, n += points x (1 - n/full)) and fades to nothing over `fade_days` (weak) to
##    `fade_days_full` (full) from the last deed unless renewed: worked out when read, nothing daily.
##  - From `least` it is a standing news piece, one per person and kind {k: "repute", a, nm, p: their
##    village, s: the kind, n: its strength then, t: the last deed}: those who saw it or were done
##    it learn it first (the beneficiary, the place it was done for or at, anyone within
##    `see_tiles`), and it travels as news does (chats, evenings, traders, calling friends). Each
##    person carries at most `carried` names besides their news (News._trim).
##  - **The one new rule, hearsay sets first regard** (`heard`, from News.learn): someone who has
##    never met the doer starts from what they've heard of them (every name they know, each weighed
##    by the listener's village: `value`), within `first_most`, worked out again as they hear more
##    until they talk (`met`, from Social.chatted; kept as `ai.hs` {id: tenths}); someone who knows
##    them is nudged a point or two once a piece. Everything else already runs on regard: doors,
##    prices, yes and honour, friends and moving in, who is asked for help (Asks), a far place's
##    standing (its trader's regard), the esteem need.
##  - Strangers who have heard ill of someone shun them (`shuns`): no talk or trade (Requests,
##    Trade), the door shut (Doors), their stores watched (Theft.watchers: `wary`), and a village
##    that shuns them is no place to move to (Moving). Nobody attacks on hearsay: only the wronged
##    and their kin act, through grudges, as before.
##  - People seek a name out: a household asking for healing or food reaches a healer or provider
##    it has heard of from anywhere and weighs them x(1 + n/full) (Asks._candidates), and one asking
##    the player from beyond sight walks over to ask in person (`seek`, the calling-friend machinery
##    of Kindness); a village whose plan wants hands sends to a helper it knows of (`morning`).
##
## Cheap: only events that map to a deed cost anything, a name is a few whole numbers on the doer,
## and nothing runs in a skip or the day step (news is live talk). No save-format change: `ai.deeds`,
## `ai.hs`, news pieces, opinions, the homestead entity's `repute_v` stamp.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Prof := preload("res://sim/core/prof.gd")   # (tools only: a bool test when off)

const KIND := "repute"        # the news piece's kind
const DEEDS := "deeds"        # the doer's ai: {kind: [tenths of n, when]}
const HS := "hs"              # a listener's ai: {"<id>": tenths of regard from hearsay}, until they meet
const STAMP := "repute_v"     # the homestead entity's ai: the log has been read once (`recover`)
const NONE := {}
const SEEK_NEAR := 30         # tiles: an asker this close to the player walks over anyway (Asks._walk_over)

static var _tdefs = null
static var _by_event := {}    # event kind -> [source]
static var _deed := {}        # kind -> its definition
static var _bad := {}         # kind -> true for an ill name
static var _beast := {}       # animal kind -> true when it is a danger (hostile, or turns at bay)


static func cfg(defs) -> Dictionary:
	return defs.config.get("repute", NONE) if defs != null else NONE


static func _tables(defs) -> void:
	if _tdefs == defs:
		return
	_tdefs = defs
	_by_event = {}
	_deed = {}
	_bad = {}
	_beast = {}
	var c := cfg(defs)
	for d in c.get("deeds", []):
		_deed[String(d.id)] = d
		if not bool(d.good):
			_bad[String(d.id)] = true
	for s in c.get("sources", []):
		var k := String(s.event)
		if not _by_event.has(k):
			_by_event[k] = []
		_by_event[k].append(s)
	for id in defs.ids("animals"):
		var a: Dictionary = defs.get_def("animals", id)
		if bool(a.get("hostile", false)) or bool(a.get("at_bay", false)):
			_beast[id] = true


static func deed_def(defs, kind: String) -> Dictionary:
	_tables(defs)
	return _deed.get(kind, NONE)


static func is_bad(defs, kind: String) -> bool:
	_tables(defs)
	return _bad.has(kind)


## The kinds, as the data lists them.
static func kinds(defs) -> Array:
	return cfg(defs).get("deeds", []).map(func(d): return String(d.id))


# --- strength -------------------------------------------------------------------------------------

## A name of strength `n` last renewed at `t`, at `now`: down a straight line to nothing over
## fade_days (weak) to fade_days_full (full).
static func n_now(c: Dictionary, n: float, t: int, now: int) -> float:
	if n <= 0.0 or c.is_empty():
		return 0.0
	var full := float(c.full)
	var days := float(c.fade_days) + (float(c.fade_days_full) - float(c.fade_days)) * clampf(n / full, 0.0, 1.0)
	var age := float(maxi(0, now - t)) / float(Clock.DAY)
	return maxf(0.0, n * (1.0 - age / days))


## What `e`'s name for `kind` is now (0..full).
static func strength(world, defs, e, kind: String) -> float:
	var row = e.ai.get(DEEDS, NONE).get(kind) if e != null else null
	if row == null:
		return 0.0
	return n_now(cfg(defs), float(row[0]) / 10.0, int(row[1]), world.time)


## A piece's strength now.
static func piece_n(world, it: Dictionary) -> float:
	var c := cfg(world._defs)
	if c.is_empty():
		return float(it.get("n", 0))   # (no definitions to hand: as it was told)
	return n_now(c, float(it.get("n", 0)), int(it.t), world.time)


## News.fresh for a name: its subject alive and the name not yet faded to nothing.
static func fresh(world, it: Dictionary) -> bool:
	var e = world.entities.get(int(it.get("a", -1)))
	if e == null or not e.alive:
		return false
	# 0.68: a deed with its own `least` (teaching) is word only while the name is that strong, so
	# the many small names told before the bar was raised stop going round at once
	if world._defs != null:
		_tables(world._defs)
		var own = _deed.get(String(it.get("s", "")), NONE).get("least")
		if own != null:
			return piece_n(world, it) >= float(own)
	return piece_n(world, it) > 0.0


## Whether `e` has an ill name (a quick test before anything asks who shuns them).
static func bad_name(defs, e) -> bool:
	_tables(defs)
	var d = e.ai.get(DEEDS) if e != null else null
	if not d is Dictionary or d.is_empty():
		return false
	for k in d:
		if _bad.has(k):
			return true
	return false


# --- deeds ----------------------------------------------------------------------------------------

## One event (News._from_event, live; `recover`, once, for what the log held before 0.59). True if
## it was a deed.
static func from_event(world, defs, ev: Dictionary, seeding := false) -> bool:
	_tables(defs)
	var list = _by_event.get(String(ev.kind))
	if list == null:
		return false
	if String(ev.kind) == "built" and Places.makeshift(defs, String(ev.get("data", NONE).get("type", ""))):
		return false   # 1.1 (camp_no_border): a tent, a campfire, a lean-to... makes nobody a name (Places.makeshift)
	var t := Prof.t()
	var any := false
	for s in list:
		if String(s.by) == "who:*":   # 0.60: each of those the event names (the day of prayer kept together)
			for i in ev.get("who", []).size():
				var each: Dictionary = s.duplicate()
				each["by"] = "who:%d" % i
				if _source(world, defs, ev, each, seeding):
					any = true
		elif _source(world, defs, ev, s, seeding):
			any = true
	Prof.lap("repute deed" if any else "repute not a deed", t)
	return any


static func _person(world, id):
	if id == null or not (id is int or id is float):
		return null
	var e = world.entities.get(int(id))
	return e if e != null and e.kind == "person" else null


static func _role(world, ev: Dictionary, role: String):
	if role == "":
		return null
	if role.begins_with("who:"):
		var who: Array = ev.get("who", [])
		var i := int(role.substr(4))
		return _person(world, who[i]) if i < who.size() else null
	if role.begins_with("data:"):
		return _person(world, ev.get("data", NONE).get(role.substr(5)))
	return null


static func _source(world, defs, ev: Dictionary, s: Dictionary, seeding: bool) -> bool:
	var c := cfg(defs)
	var d: Dictionary = ev.get("data", NONE)
	var by = _role(world, ev, String(s.by))
	if by == null or not by.alive or by.ai.has("undead"):
		return false
	var for_e = _role(world, ev, String(s.get("for", "")))
	if for_e == by:
		return false   # (seeing to oneself is no deed)
	if s.has("match") and not _matches(d, s.match):
		return false
	var home := Places.home_id(world, by)
	var at := _at(world, defs, ev, s, by, for_e, seeding)
	if bool(s.get("away", false)):   # (done for another village, or for someone of no village of the doer's: a trader, a traveller)
		if at == home or (at == "" and (for_e == null or Places.home_id(world, for_e) == home)):
			return false
	if s.has("victim") and not _victim(world, defs, ev, String(s.victim), for_e):
		return false
	if s.has("gives") and not _gives(defs, String(ev.kind), d, s.gives):
		return false
	if s.has("trade") and not _trade(world, defs, d, String(s.trade), for_e):
		return false
	var points := float(s.points)
	if String(s.get("scale", "")) == "labour":
		var sd: Dictionary = defs.get_def("structures", String(d.get("type", "")))
		points *= clampf(float(sd.get("build", NONE).get("labour_hours", 4.0)) / 12.0, 0.3, 3.0)
	var pos = _spot(d, by, seeding)
	deed(world, defs, by, String(s.deed), points, at, for_e, bool(s.get("seen", false)), int(ev.t), pos, seeding)
	return true


## A source's `match`: each key of the event's data reads as one of the words ("a|b"; "x*" a prefix).
static func _matches(d: Dictionary, m: Dictionary) -> bool:
	for k in m:
		var v = d.get(k)
		if v == null:
			return false
		if v is float and v == floorf(v):
			v = int(v)
		var have := str(v)
		var ok := false
		for w in String(m[k]).split("|"):
			if w.ends_with("*") and have.begins_with(w.trim_suffix("*")) or w == have:
				ok = true
				break
		if not ok:
			return false
	return true


## Where a deed was done, as the village whose people know of it first ("" for nowhere).
static func _at(world, defs, ev: Dictionary, s: Dictionary, by, for_e, seeding: bool) -> String:
	var at := String(s.get("at", ""))
	var d: Dictionary = ev.get("data", NONE)
	var out := ""
	if at.begins_with("data:"):
		out = String(d.get(at.substr(5), ""))
	elif at == "plan":
		var pid := int(d.get("plan", -1))
		for pl in world.plans:
			if int(pl.id) == pid:
				out = String(world.map.place_at(Vector2i(int(pl.pos[0]), int(pl.pos[1]))).get("id", ""))
				break
	elif at == "near":
		var spot = _spot(d, by, seeding)
		if spot != null:
			out = near_place(world, defs, spot)
	elif at == "home:by":
		out = Places.home_id(world, by)
	elif for_e != null:
		out = Places.home_id(world, for_e)
	if out == "" or not world.place_ids.has(out) or Places.is_group_home(out):
		return ""
	return out


## The spot a deed was done at: the event's own x, y, else where the doer stands (live only: a
## doer's place now is not where they stood when the log was written).
static func _spot(d: Dictionary, by, seeding: bool):
	if d.has("x") and d.has("y"):
		return Vector2i(int(d.x), int(d.y))
	if seeding or by == null or by.pos == null:
		return null
	return by.pos


## The village whose land a spot is (its area, grown by near_tiles), nearest first; "" in the wilds.
static func near_place(world, defs, at: Vector2i) -> String:
	var reach := int(cfg(defs).get("near_tiles", 30))
	var best := ""
	var best_d := 1 << 30
	for p in world.map.places:
		var r: Rect2i = p.area
		if not world.place_ids.has(String(p.id)) or not r.grow(reach).has_point(at):
			continue
		var dd := (r.get_center() - at).length_squared()
		if dd < best_d:
			best_d = dd
			best = String(p.id)
	return best


static func _victim(world, defs, ev: Dictionary, what: String, for_e) -> bool:
	var d: Dictionary = ev.get("data", NONE)
	match what:
		"beast":
			return _beast.has(String(d.get("animal", "")))
		"foe":
			return String(d.get("animal", "")) == "" and _foe(world, defs, _person(world, d.get("victim")))
		"murdered":
			var v = _person(world, d.get("victim"))
			if v == null or String(d.get("animal", "")) != "" or _foe(world, defs, v):
				return false
			var killer := int(ev.who[0])
			var t := int(ev.t)
			var i: int = world.events.size() - 1
			while i >= 0 and int(world.events[i].t) >= t - Clock.DAY:   # (an unprovoked attack on them, the day before at most)
				var x: Dictionary = world.events[i]
				if String(x.kind) == "assaulted" and int(x.t) <= t and x.who.size() > 1 and int(x.who[0]) == killer and int(x.who[1]) == v.id:
					return true
				i -= 1
			return false
		"peaceful":
			return for_e != null and not _foe(world, defs, for_e)
	return false


## Someone it is no shame to fight: hostile, raiding, risen, or of a band.
static func _foe(world, defs, v) -> bool:
	if v == null:
		return false
	if v.hostile or v.ai.has("raid") or v.ai.has("undead") or v.ai.has("restless"):
		return true
	var h := Places.home_id(world, v)
	if h != "" and Places.is_group_home(h):
		var g = Lazy.l("res://sim/systems/groups.gd").group_of(world, v)
		return g != null   # (a band's: a camp is its home)
	return false


static func _given(kind: String, d: Dictionary) -> Dictionary:
	match kind:
		"traded":
			return d.get("give", NONE)
		"gift":
			return {(String(d.item) + ("+%d" % int(d.q) if int(d.get("q", 0)) > 0 else "")): 1} if d.has("item") else NONE
		_:
			return d.get("items", NONE)


static func _gives(defs, kind: String, d: Dictionary, g: Dictionary) -> bool:
	var given := _given(kind, d)
	for key in given:
		var k := String(key)
		var item := k.get_slice("+", 0)
		if bool(g.get("graded", false)) and k.contains("+"):
			return true
		if item in g.get("items", []):
			return true
		var tags: Array = defs.get_def("items", item).get("tags", []) if defs.has("items", item) else []
		for t in g.get("tags", []):
			if t in tags:
				return true
	return false


static func _worth(defs, items: Dictionary) -> float:
	var Trade = Lazy.l("res://sim/systems/trade.gd")
	var w := 0.0
	for key in items:
		var k := String(key)
		var q := int(k.get_slice("+", 1)) if k.contains("+") else 0
		w += Trade.base_worth(defs, k.get_slice("+", 0)) * (1.0 + 0.25 * q) * int(items[key])
	return w


## A trade fair at plenty's worth (each side within the other's 0.8 to 1.6: more is a gift), or a
## squeeze (taking 1.6x what was given from someone whose village is short of food).
static func _trade(world, defs, d: Dictionary, what: String, partner) -> bool:
	var give := _worth(defs, d.get("give", NONE))
	var take := _worth(defs, d.get("take", NONE))
	if give + take < 5.0 or give <= 0.0 or take <= 0.0:
		return false
	if what == "fair":
		return give >= 0.8 * take and give <= 1.6 * take
	if partner == null:
		return false
	return take >= 1.6 * give and shortness(world, defs, Places.home_id(world, partner)) >= 0.25


## How short of food a village is, 0 (plenty) .. 1 (nothing), from the hour's prices (News.prices_of).
static func shortness(world, defs, place_id: String) -> float:
	if place_id == "" or Places.is_group_home(place_id) or not world.place_ids.has(place_id):
		return 0.0
	var pr: Dictionary = Lazy.l("res://sim/systems/news.gd").prices_of(world, defs, place_id)
	if pr.is_empty():
		return 0.0
	var k := float(defs.config.trade.scarcity)
	return clampf((float(pr.get("f", 10)) / 10.0 - 1.0) / maxf(0.01, k), 0.0, 1.0)


## `by` did a deed of `kind` worth `points`: their name grows, and those who saw it or were done it
## learn of it (the beneficiary, the people of `at`, those near; `seen` only those near).
static func deed(world, defs, by, kind: String, points: float, at: String, for_e, seen: bool, t: int, pos, seeding := false) -> void:
	_tables(defs)
	var c := cfg(defs)
	if c.is_empty() or not _deed.has(kind):
		return
	var full := float(c.full)
	var deeds: Dictionary = by.ai.get(DEEDS, {})
	var row: Array = deeds.get(kind, [0, t])
	var n := n_now(c, float(row[0]) / 10.0, int(row[1]), t)
	n = minf(full, n + points * (1.0 - n / full))
	deeds[kind] = [roundi(n * 10.0), t]
	by.ai[DEEDS] = deeds
	# 0.68 (playtest: "lots of news of different people teaching what they know... raise the bar"):
	# a deed may set its own `least` (teaching: a name only after many lessons)
	if n < float(_deed[kind].get("least", c.least)) or seeding and world.time - t > int(c.fade_days_full) * Clock.DAY:
		return
	var home := Places.home_id(world, by)
	var it := {"k": KIND, "p": home if home != "" and not Places.is_group_home(home) else "", "t": t, "a": by.id, "nm": by.name, "s": kind, "n": roundi(n)}
	if pos != null:
		it["x"] = pos.x
		it["y"] = pos.y
	var News = Lazy.l("res://sim/systems/news.gd")
	var told := {by.id: true}
	if for_e != null and not told.has(for_e.id):
		told[for_e.id] = true
		News.learn(world, for_e, it)
	if not seen and at != "":
		for o in Places.members(world, at):
			if not told.has(o.id):
				told[o.id] = true
				News.learn(world, o, it)
	if seeding:
		if at == "" and for_e == null and home != "" and not Places.is_group_home(home):
			for o in Places.members(world, home):   # (where it was is lost: their own folk know what they did)
				if not told.has(o.id):
					told[o.id] = true
					News.learn(world, o, it)
		return
	if by.tier == 1 and by.pos != null:
		var see := int(c.see_tiles)
		for o in world.living_people():
			if told.has(o.id) or o.tier != 1 or o.pos == null or o.in_break or (o.action != null and o.action.type == "sleep"):
				continue
			if maxi(absi(o.pos.x - by.pos.x), absi(o.pos.y - by.pos.y)) <= see:
				told[o.id] = true
				News.learn(world, o, it)
	elif seen and home != "" and not Places.is_group_home(home):
		for o in Places.members(world, home):   # (away from the player: their household knows what they do)
			if not told.has(o.id):
				told[o.id] = true
				News.learn(world, o, it)


# --- hearing of someone ---------------------------------------------------------------------------

## What a name is worth to `listener`: its kind's regard + each theme's strength at their village x
## its bent (`short`: how short of food the village is), x sqrt(n / full).
static func value(world, defs, listener, kind: String, n: float) -> float:
	var d := deed_def(defs, kind)
	if d.is_empty() or n <= 0.0:
		return 0.0
	var v := float(d.regard)
	var bents: Dictionary = d.get("bents", NONE)
	if not bents.is_empty():
		var home := Places.home_id(world, listener)
		if home != "" and not Places.is_group_home(home):
			var st: Dictionary = Lazy.l("res://sim/systems/bent.gd").strengths(world, defs, home)
			for th in bents:
				if th == "short":
					v += float(bents[th]) * shortness(world, defs, home)
				else:
					v += float(bents[th]) * float(st.get(th, 0.0))
	return v * sqrt(clampf(n / float(cfg(defs).full), 0.0, 1.0))


## Everything `listener` has heard of `x`, summed (unclamped).
static func hearsay(world, defs, listener, x_id: int) -> float:
	var v := 0.0
	for it in listener.ai.get("news", []):
		if String(it.k) == KIND and int(it.get("a", -1)) == x_id:
			v += value(world, defs, listener, String(it.s), piece_n(world, it))
	return v


## `listener` has just learned (or heard a fresher word of) the name `it` (News.learn).
static func heard(world, listener, it: Dictionary, was_new: bool) -> void:
	var defs = world._defs
	if defs == null or listener.id == world.pc or cfg(defs).is_empty():
		return   # (the player makes up their own mind)
	var xid := int(it.get("a", -1))
	if xid == listener.id or xid < 0:
		return
	var x = world.entities.get(xid)
	if x == null or not x.alive:
		return
	var t := Prof.t()
	var c := cfg(defs)
	var key := Vector2i(listener.id, xid)
	var hs: Dictionary = listener.ai.get(HS, {})
	var sk := str(xid)
	if not world.opinions.has(key) or hs.has(sk):
		var most := float(c.first_most)
		var v := clampf(hearsay(world, defs, listener, xid), -most, most)
		var old := float(hs.get(sk, 0)) / 10.0
		Social.shift(world, listener.id, xid, v - old)   # (never met: from nothing; heard more since: by what changed)
		hs[sk] = roundi(v * 10.0)
		listener.ai[HS] = hs
	elif was_new:
		var nudge := value(world, defs, listener, String(it.s), piece_n(world, it)) / float(c.nudge_per)
		Social.shift(world, listener.id, xid, clampf(nudge, -float(c.nudge_most), float(c.nudge_most)))
	Prof.lap("repute heard", t)


## Two people have talked (Social.chatted): neither knows the other by hearsay alone any more.
static func met(world, a: int, b: int) -> void:
	for pair in [[a, b], [b, a]]:
		var e = world.entities.get(pair[0])
		if e != null and e.ai.has(HS):
			var hs: Dictionary = e.ai[HS]
			hs.erase(str(pair[1]))
			if hs.is_empty():
				e.ai.erase(HS)


## Whether `o` knows `x` only by hearsay.
static func by_hearsay(o, x_id: int) -> bool:
	var hs = o.ai.get(HS) if o != null else null
	return hs is Dictionary and hs.has(str(x_id))


## The strength of `o`'s word of `x`'s name for `kind` (0 when they've heard nothing of it).
static func heard_as(world, o, x_id: int, kind: String) -> float:
	if o == null:
		return 0.0
	for it in o.ai.get("news", []):
		if String(it.k) == KIND and int(it.get("a", -1)) == x_id and String(it.get("s", "")) == kind:
			return piece_n(world, it)
	return 0.0


## The names `o` has heard of `x`: [[kind, n]], strongest first.
static func names_heard(world, o, x_id: int) -> Array:
	var out := []
	for it in o.ai.get("news", []):
		if String(it.k) == KIND and int(it.get("a", -1)) == x_id:
			var n := piece_n(world, it)
			if n > 0.0:
				out.append([String(it.s), n])
	out.sort_custom(func(a, b): return float(a[1]) > float(b[1]) or (float(a[1]) == float(b[1]) and String(a[0]) < String(b[0])))
	return out


## A chat (News.chatted): besides the news, `chat_tells` names each way, the strongest the other
## hasn't heard (or has heard less fresh). 0.99 (chat_wears): x `w`, what the chat counts for; a
## chat worth less than half passes no names.
static func chatted(world, defs, a, b, w := 1.0) -> void:
	var n: int = roundi(int(cfg(defs).get("chat_tells", 0)) * w) if w >= 0.5 else 0
	if n <= 0:
		return
	var t := Prof.t()
	_tell_names(world, defs, a, b, n)
	_tell_names(world, defs, b, a, n)
	Prof.lap("repute chat", t)


static func _tell_names(world, defs, from, to, most: int) -> void:
	var News = Lazy.l("res://sim/systems/news.gd")
	var have := {}
	for it in to.ai.get("news", []):
		if String(it.k) == KIND:
			have[String(News.key(it))] = int(it.t)
	var mine := []
	for it in from.ai.get("news", []):
		if String(it.k) == KIND and int(it.get("a", -1)) != to.id and News.fresh(world, it):
			var k: String = News.key(it)
			if not have.has(k) or int(have[k]) < int(it.t):
				mine.append(it)
	if mine.is_empty():
		return
	mine.sort_custom(func(x, y): return piece_n(world, x) > piece_n(world, y) or (piece_n(world, x) == piece_n(world, y) and String(News.key(x)) < String(News.key(y))))
	for i in mini(most, mine.size()):
		News.learn(world, to, mine[i], from.id)


## The order a full head keeps names in (News._trim): the living and fresh first, then the strongest.
static func keep_before(world, a: Dictionary, b: Dictionary) -> bool:
	var na := piece_n(world, a) if fresh(world, a) else -1.0
	var nb := piece_n(world, b) if fresh(world, b) else -1.0
	if na != nb:
		return na > nb
	return String(a.get("id", "")) < String(b.get("id", ""))


# --- shunned --------------------------------------------------------------------------------------

## Whether `o`, who knows `x` only by hearsay, has heard ill enough of them to shun them.
static func shuns(world, defs, o, x) -> bool:
	if o == null or x == null or o == x or not by_hearsay(o, x.id):
		return false
	return Social.opinion(world, o.id, x.id) <= float(cfg(defs).get("shun_at", -15.0))


## What `o` says to `x` when they shun them ("" when they don't): every request's answer.
static func shun_words(world, defs, o, x) -> String:
	if not shuns(world, defs, o, x):
		return ""
	return "%s: \"We've heard about you. Go on, get out of here.\"" % o.name


## Whether a household (its members `ms`) shuts its door on `e` for what it has heard (Doors).
static func shut_out(world, defs, ms: Array, e) -> bool:
	if not bad_name(defs, e):
		return false
	for m in ms:
		if shuns(world, defs, m, e):
			return true
	return false


## Whether half or more of a village's grown people shun `e` (Moving: no place to go).
static func shunned_at(world, defs, e, place_id: String, people: Array) -> bool:
	if not bad_name(defs, e) or people.is_empty():
		return false
	var n := 0
	for o in people:
		if shuns(world, defs, o, e):
			n += 1
	return n * 2 >= people.size()


## Whether `o` has heard `thief_id` steals (Theft.watchers: they keep an eye on their stores).
static func wary(world, defs, o, thief_id: int) -> bool:
	return heard_as(world, o, thief_id, "thief") >= float(cfg(defs).get("least", 5))


## The tiles from which someone who has heard of a thief sees them at it.
static func watch_tiles(defs) -> int:
	return int(cfg(defs).get("watch_tiles", 16))


# --- sought out -----------------------------------------------------------------------------------

## The name a household's need calls for: a healer for the sick and hurt, a provider for hunger.
static func deed_for_case(k: String) -> String:
	if k in ["sick", "hurt", "wounded"]:
		return "healer"
	if k in ["hungry", "thirsty", "short_food"]:
		return "provider"
	return ""


## Asks' reach for someone heard of by name: from anywhere they've heard of them, at `seek.from`.
static func seek_from(defs) -> float:
	return float(cfg(defs).get("seek", NONE).get("from", 15.0))


## Asks._ask_player: an asker from beyond sight who chose the player by their name walks over to ask
## in person (the one in need themself, if they can walk), rather than sending word. True when they
## set out (the petition comes with them).
static func seek(world, defs, asker, c: Dictionary, p: Dictionary) -> bool:
	var sk: Dictionary = cfg(defs).get("seek", NONE)
	if sk.is_empty():
		return false
	var pc = world.pc_entity()
	if pc == null or pc.pos == null or not Social.bonds_between(world, asker.id, pc.id).is_empty():
		return false
	if heard_as(world, asker, pc.id, deed_for_case(String(c.k))) < float(sk.from):
		return false
	if asker.tier == 1 and asker.pos != null and maxi(absi(asker.pos.x - pc.pos.x), absi(asker.pos.y - pc.pos.y)) <= SEEK_NEAR:
		return false
	if not _pc_home(world):
		return false   # (the player is away from home: word is sent instead)
	var who = world.entities.get(int(c.get("who", -1)))
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var seeker = asker
	if who != null and who.alive and who.id != world.pc and not who.in_break and _free(who) and Needs.capacity(defs, who) >= 0.5:
		seeker = who
	if not _free(seeker):
		return false
	seeker.ai["calling"] = {"from": world.time, "until": world.time + int(sk.hours) * Clock.HOUR, "met": false, "seek": p}
	seeker.ai["called_at"] = world.time
	seeker.ai["next_think"] = 0
	world.record("set_out_to_ask", [seeker.id, pc.id], {"place": String(c.home), "need": String(c.k), "for": int(c.get("who", -1))}, false)
	return true


## Whether the player is at home (as a calling friend finds them: Kindness.CALL_HOME_REACH).
static func _pc_home(world) -> bool:
	var Kindness = Lazy.l("res://sim/systems/kindness.gd")
	var pc = world.pc_entity()
	if pc == null or pc.pos == null:
		return false
	var home: Vector2i = Kindness._home_middle(world, pc)
	return home.x >= 0 and Vector2(home).distance_to(Vector2(pc.pos)) <= Kindness.CALL_HOME_REACH


static func _free(e) -> bool:
	for k in ["calling", "commit", "raid", "trader", "wandering", "visit", "cure"]:
		if e.ai.has(k):
			return false
	return e.alive and not e.in_break


## Kindness._greet for someone come to ask (`seek` on the call): the petition or the offer they bring.
const STAY_HOURS := 4         # someone come to ask stays about this long (to be seen to), then goes home

static func arrived(world, defs, e, pc, c: Dictionary) -> void:
	c["met"] = true
	c["until"] = mini(int(c.until), world.time + STAY_HOURS * Clock.HOUR)
	var p: Dictionary = c.seek
	var what := String(p.get("kind", ""))
	var data := {"what": what, "need": String(p.get("need", "")), "place": Places.home_id(world, e)}
	if what == "help_me":
		var Offers = Lazy.l("res://sim/systems/offers.gd")
		if pc.ai.has("offer") or pc.ai.has("promise") or Offers.player_busy(world, pc):   # (1.0.1: not mid-lesson, nor straight after another)
			data["missed"] = 1
		elif Offers.stale(world, defs, {"what": "help_me", "from": e.id, "plan": int(p.plan)}) != "":
			data["passed"] = 1   # 0.72: the work was done before they got here: nothing to ask
		else:
			Offers.make(world, defs, e, {"what": "help_me", "plan": int(p.plan)})
	elif pc.ai.has("petition") or pc.ai.has("pledge"):
		data["missed"] = 1
	elif not Lazy.l("res://sim/systems/petitions.gd").arrive(world, defs, p):
		data["passed"] = 1   # 0.72: the need passed on the way (Asks.stale): nothing brought
	world.record("sought_out", [e.id, pc.id], data, true)


## Kindness.calling, a call given up because the player isn't home: a petition goes as word instead.
static func gave_up(world, defs, e, c: Dictionary) -> void:
	var p: Dictionary = c.get("seek", NONE)
	var pc = world.pc_entity()
	if p.is_empty() or String(p.get("kind", "")) == "help_me" or pc.ai.has("petition") or pc.ai.has("pledge"):
		return
	Lazy.l("res://sim/systems/petitions.gd").arrive(world, defs, p)


## The asking hour's turn (Asks.morning): a village whose plan wants hands may send someone who has
## heard of the player as a helper to ask them in person (one at a time; a draw only when there is
## such a village).
static func morning(world, defs) -> void:
	var sk: Dictionary = cfg(defs).get("seek", NONE)
	var pc = world.pc_entity()
	if sk.is_empty() or pc == null or not pc.alive or pc.pos == null or pc.ai.has("offer") or pc.ai.has("promise") or pc.ai.has("petition"):
		return
	var Kindness = Lazy.l("res://sim/systems/kindness.gd")
	if not _pc_home(world):
		return
	var Building = Lazy.l("res://sim/systems/building.gd")
	var Offers = Lazy.l("res://sim/systems/offers.gd")
	var home := Places.home_id(world, pc)
	var best = null
	var best_n := 0.0
	var best_plan := -1
	for p in world.map.places:
		var pid := String(p.id)
		if pid == home or not world.place_ids.has(pid):
			continue
		var ms: Array = Places.members(world, pid)
		if ms.is_empty():
			continue
		var plan = null
		for pl in world.plans:
			if Building.of_home(world, pl, p.area) and Building.hours_left(defs, pl) >= float(sk.help_hours) and Offers.could_help(world, defs, pc, pl):
				plan = pl
				break
		if plan == null:
			continue
		for m in ms:
			if m.id == pc.id or not _free(m) or Kindness.calling(world, m):
				continue
			var n := heard_as(world, m, pc.id, "helper")
			if n >= float(sk.help_from) and n > best_n:
				best = m
				best_n = n
				best_plan = int(plan.id)
	if best == null:
		return
	for o in world.living_people():
		if o.ai.has("calling"):
			return   # (one caller at a time, as friends call)
	if world.rng.randf() >= float(sk.help_chance) * sqrt(best_n / float(cfg(defs).full)):
		return
	best.ai["calling"] = {"from": world.time, "until": world.time + int(sk.hours) * Clock.HOUR, "met": false,
			"seek": {"kind": "help_me", "plan": best_plan}}
	best.ai["called_at"] = world.time
	best.ai["next_think"] = 0
	world.record("set_out_to_ask", [best.id, pc.id], {"place": Places.home_id(world, best), "need": "help_me", "plan": best_plan}, false)


# --- what the log already held --------------------------------------------------------------------

## Once on load (Codec.from_dict; stamped at founding too): the deeds the event log still holds are
## read as they would have been, the names faded by their age, and learned by those who were done
## them and the people of where they were done. What can't be placed (a deed seen only by whoever
## stood near) isn't seeded.
static func recover(world, defs) -> void:
	var home = world.entities.get(world.homestead)
	if home == null or cfg(defs).is_empty() or home.ai.has(STAMP):
		return
	home.ai[STAMP] = 1
	world._defs = defs
	var since: int = world.time - int(cfg(defs).fade_days_full) * Clock.DAY
	for ev in world.events.duplicate():
		if int(ev.t) >= since:
			from_event(world, defs, ev, true)


## A new world has nothing to read (World.found).
static func stamp(world) -> void:
	var home = world.entities.get(world.homestead)
	if home != null:
		home.ai[STAMP] = 1
		home.ai[TEACH_STAMP] = 1


## 0.68 (playtest: "lots of news of different people teaching what they know... raise the bar"):
## names for teaching were earned at 4 a lesson, a housemate's too, so most adults had one. Once,
## on load, every teaching name is cut to TEACH_KEEP of itself; from now on only lessons given
## beyond one's own village count (the sources' `away`), and the name is told from the deed's own
## `least` (40). The hermit, who teaches strangers, earns hers back.
const TEACH_STAMP := "teach068"
const TEACH_KEEP := 0.5
static func rescale_teachers(world, defs) -> void:
	var home = world.entities.get(world.homestead)
	if home == null or home.ai.has(TEACH_STAMP):
		return
	home.ai[TEACH_STAMP] = 1
	for id in world.entity_ids():
		var e = world.entities[id]
		var deeds = e.ai.get(DEEDS)
		if deeds is Dictionary and deeds.has("teacher"):
			var row: Array = deeds.teacher
			deeds["teacher"] = [roundi(float(row[0]) * TEACH_KEEP), int(row[1])]
