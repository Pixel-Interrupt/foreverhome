extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## Themed villages (0.54; playtest: "Themed villages based on the personality of the person
## running it. Farming-focused, magic-focused, anti-magic, warlike, mercantile, etc. ... at the
## moment every village is everything").
##
## A village's **bent** is a mix of themes (config `themes.list`: farming, trade, war, magic,
## against magic, hearth, stone and iron, the woods, and (0.60) faith), never one label. Worked out once a day for
## every village (`day`: Sim's day turn, so live, tier 2 and tier 3 alike, and the day step):
##  - each person's **view** (`view`, kept on `ai.view` in thousandths): their two traits
##    (`traits` per theme), their life aim and the aims they have reached (a goal's `theme`; a
##    craft to master by its skill's theme), and their skills above `skill_floor`;
##  - the village's target: `leader` (0.4) of its head's view (Trouble.decider; or the bent the
##    head has declared, `declare`), the rest the mean of its adults' views, plus `land` of what
##    its land is (meadow, forest, rock round it; magic's strain on it turns people against
##    magic);
##  - the bent moves toward that target with a half-life of `half_life_days` (about a season),
##    so a new head turns a village gradually. Kept on the place entity's `ai.bent` {theme:
##    thousandths}. A village nobody lives in keeps the bent it had.
## A theme's **strength** is how far its share stands above an even one (0..2, `strengths`).
## Everything a bent does is a continuous function of those strengths, through the systems
## that were there (no new switches): `effect` sums the themes' `effects` by strength
## (Priorities' food and fields and arms, Trouble's watch, Trade's prices, Fellowship's
## spells, Strain's guard, Disease's care, Doors' welcome, the day step's choice of food work),
## `skill_mult` weighs a theme's skills (Leanings: lessons, a spare hour's focus, a craft to
## master, a child's leanings, so it carries through generations), `aim_mult` its aims
## (Purpose), `against` rules out a building of an opposed theme (Priorities.plan and the
## building wants), `building_want` raises a theme's own buildings, `goods_mult` lowers what a
## village's own goods are worth to it (they sell what they make).
## 0.60 (every bent its place; playtest: "make sure each type can hold its own against the others"):
## each theme has something of its own that tells over the years, never named as such: faith
## its day of prayer (systems/worship.gd: belonging that needs no friends, a tie to home), the
## woods living off the land (`frugal`: food and warmth run down slower, `_frugal_sync`), stone
## and iron finer and quicker work at its crafts (`craft`: Quality.roll, Work.workshop_pace).
## **Fit** (`fit_vec`): the centred views' correlation, less what is opposed (`opposed`), -1..1.
## A person's fit to their home (`ai.fit`, hundredths: the village's bent and those under their
## roof) feeds Belonging (Needs), Moving, Exodus (misfits leave, and go where people think as
## they do) and the regard people come to rest at (Social.drift, Social.chatted).
## **Against magic** (`hostile`): a caster seen casting in its land is thought much less of,
## told to leave, and driven out if they stay or cast again (`on_cast`, `drive_out`); for a
## while after, the door is shut and a fighter of the village sets on them when they are found
## there by day (`hour`). Its land takes less of magic's strain and spells at its people go awry
## more often (Strain.on_cast, Magic.pay).

const Prof := preload("res://sim/core/prof.gd")   # (tools only: a bool test when off)
const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Vocab := preload("res://sim/defs/vocab.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const KEY := "bent"            # a place entity's ai: {theme: thousandths}
const DAY := "bent_day"        # ...the day it was last worked out
const LEAD := "bent_lead"      # ...whose view led it that day (an id)
const DECLARED := "declared"   # ...{theme, by}: the bent its head said it is about
const VIEW := "view"           # a person's ai: {theme: thousandths}
const FIT := "fit"             # a person's ai: their fit to home, hundredths -100..100
const UNWELCOME := "unwelcome" # a person's ai: {p: place, n: casts seen, t, until, out: 1 once driven out, set: last set upon}
const MOST := 2.0              # a theme's strength at most
const SHOWN_FROM := 0.25       # a theme this strong is named among the village's ways
const SPELL_LEVELS := 2.0      # a spell known counts as this many levels of magic in a view
const NONE := {}

static var _rev := 0           # bumped whenever a bent is written: the memos are keyed by it
static var _memo := {}


static func cfg(defs) -> Dictionary:
	return defs.config.get("themes", NONE)


static var _ids_defs = null
static var _ids := []
static var _tdefs := {}
static var _opp := {}          # theme -> {theme: weight}, both ways
static var _skill_theme := {}  # skill -> the theme that lists it most

static func ids(defs) -> Array:
	if not is_same(_ids_defs, defs):
		_ids = []
		_tdefs = {}
		_opp = {}
		_skill_theme = {}
		for t in cfg(defs).get("list", []):
			_ids.append(String(t.id))
			_tdefs[String(t.id)] = t
		for o in cfg(defs).get("opposed", []):
			for pair in [[String(o.a), String(o.b)], [String(o.b), String(o.a)]]:
				if not _opp.has(pair[0]):
					_opp[pair[0]] = {}
				_opp[pair[0]][pair[1]] = float(o.w)
		var best := {}
		for th in _ids:
			for sk in _tdefs[th].get("skills", NONE):
				if float(_tdefs[th].skills[sk]) > float(best.get(sk, 0.0)):
					best[sk] = float(_tdefs[th].skills[sk])
					_skill_theme[sk] = th
		_ids_defs = defs
	return _ids


static func theme(defs, id: String) -> Dictionary:
	ids(defs)
	return _tdefs.get(id, NONE)


static func opposite(defs, id: String) -> Dictionary:
	ids(defs)
	return _opp.get(id, NONE)


## The theme a life aim belongs to ("" for none): the goal's `theme`, or a craft's by its skill.
static func aim_theme(defs, g: Dictionary) -> String:
	if g.is_empty() or not defs.has("goals", String(g.get("id", ""))):
		return ""
	var d: Dictionary = defs.get_def("goals", String(g.id))
	if d.has("theme"):
		return String(d.theme)
	if String(d.kind) == "skill_level":
		ids(defs)
		return String(_skill_theme.get(String(g.get("skill", "")), ""))
	return ""


# --- views ------------------------------------------------------------------------------------
# (0.54, speed: a view and a bent are worked as arrays in `ids` order inside the day's turn and the
# fits; dictionaries {theme: share} outside. The tables below are fixed by the data.)

static var _tab_defs = null
static var _trait_w := {}     # trait -> PackedFloat64Array (by theme)
static var _skill_w := {}     # skill -> [[theme index, weight]]
static var _opp_rows := []    # [i, j, w], both ways

static func _tables(defs) -> void:
	if is_same(_tab_defs, defs):
		return
	var tids := ids(defs)
	var n := tids.size()
	_trait_w = {}
	_skill_w = {}
	_opp_rows = []
	for i in n:
		var t: Dictionary = _tdefs[tids[i]]
		for tr in t.traits:
			if not _trait_w.has(tr):
				var z := PackedFloat64Array()
				z.resize(n)
				_trait_w[tr] = z
			_trait_w[tr][i] = float(t.traits[tr])
		for sk in t.get("skills", NONE):
			if not _skill_w.has(sk):
				_skill_w[sk] = []
			_skill_w[sk].append([i, float(t.skills[sk])])
	for i in n:
		var opp: Dictionary = _opp.get(tids[i], NONE)
		for o in opp:
			_opp_rows.append([i, tids.find(o), float(opp[o])])
	_tab_defs = defs


static func _zero(defs) -> Dictionary:
	var out := {}
	for th in ids(defs):
		out[th] = 0.0
	return out


static func _normal(v: Dictionary) -> Dictionary:
	var s := 0.0
	for k in v:
		s += float(v[k])
	if s <= 0.0:
		return {}
	var out := {}
	for k in v:
		out[k] = float(v[k]) / s
	return out


static func _arr_sum(a: PackedFloat64Array) -> float:
	var s := 0.0
	for x in a:
		s += x
	return s


## Someone's view now: {theme: share}, the shares adding to 1 ({} when nothing points anywhere).
static func view(world, defs, e) -> Dictionary:
	var a := view_arr(world, defs, e)
	return {} if a.is_empty() else _dict(defs, a)


static func view_arr(world, defs, e) -> PackedFloat64Array:
	var c := cfg(defs)
	if c.is_empty() or e == null or e.kind != "person":
		return PackedFloat64Array()
	_tables(defs)
	var tids := ids(defs)
	var n := tids.size()
	var tr := PackedFloat64Array()
	tr.resize(n)
	for t in Lazy.l("res://sim/systems/traits.gd").of(defs, e):
		var row = _trait_w.get(String(t))
		if row != null:
			for i in n:
				tr[i] += row[i]
	var am := PackedFloat64Array()
	am.resize(n)
	var ti := tids.find(aim_theme(defs, e.ai.get("aim", NONE)))
	if ti >= 0:
		am[ti] += 1.0
	var done: Array = e.ai.get("achieved", [])
	for a in done.slice(maxi(0, done.size() - 3)):
		var ta := tids.find(aim_theme(defs, {"id": String(a.get("id", "")), "skill": String(a.get("skill", ""))}))
		if ta >= 0:
			am[ta] += float(c.achieved_weight)
	if e.ai.has("worship"):   # 0.60 (systems/worship.gd): the day of prayer kept lately counts toward faith, as an aim does
		var Worship = Lazy.l("res://sim/systems/worship.gd")
		var wi: int = Worship.theme_index(defs)
		if wi >= 0:
			am[wi] += float(Worship.cfg(defs).get("view", 0.0)) * minf(1.0, Worship.kept(world, defs, e))
	var sk := PackedFloat64Array()
	sk.resize(n)
	var floor_at := float(c.skill_floor)
	for s in e.skills:
		var rows = _skill_w.get(s)
		if rows == null:
			continue
		var lv := float(e.skills[s]) - floor_at
		if String(s) == "magic":
			lv += SPELL_LEVELS * float(e.spells.size())   # (a spell known counts as levels of magic)
		if lv <= 0.0:
			continue
		for r in rows:
			sk[r[0]] += lv * float(r[1])
	var out := PackedFloat64Array()
	out.resize(n)
	var any := false
	for part in [[tr, float(c.view.traits)], [am, float(c.view.aims)], [sk, float(c.view.skills)]]:
		var v: PackedFloat64Array = part[0]
		var s := _arr_sum(v)
		if s <= 0.0:
			continue
		any = true
		var w: float = float(part[1]) / s
		for i in n:
			out[i] += v[i] * w
	if not any:
		return PackedFloat64Array()
	var t := _arr_sum(out)
	for i in n:
		out[i] /= t
	return out


static func _dict(defs, a: PackedFloat64Array) -> Dictionary:
	var out := {}
	var tids := ids(defs)
	for i in tids.size():
		out[tids[i]] = a[i]
	return out


static func _arr(defs, d: Dictionary) -> PackedFloat64Array:
	var tids := ids(defs)
	var out := PackedFloat64Array()
	out.resize(tids.size())
	for i in tids.size():
		out[i] = float(d.get(tids[i], 0.0))
	return out


## The view kept from the day's turn (ai.view), as shares; worked out (not kept) if none yet.
static func view_of(world, defs, e) -> Dictionary:
	var v = e.ai.get(VIEW)
	if v is Dictionary and not v.is_empty():
		return _from_thousandths(v)
	return view(world, defs, e)


static func _thousandths(v: Dictionary) -> Dictionary:
	var out := {}
	for k in v:
		var n := roundi(float(v[k]) * 1000.0)
		if n > 0:
			out[k] = n
	return out


static func _from_thousandths(v: Dictionary) -> Dictionary:
	var out := {}
	for k in v:
		out[String(k)] = float(v[k]) / 1000.0
	return out


# --- fit --------------------------------------------------------------------------------------

## How well two mixes agree, -1..1: the centred shares' dot product, less what is opposed (a
## caster's view against a hater of magic's), over their spreads (each at least `da` / `db`, so
## a mix barely off even agrees or disagrees with nothing much).
static func fit_vec(defs, a: Dictionary, b: Dictionary, da: float, db: float) -> float:
	if a.is_empty() or b.is_empty():
		return 0.0
	return fit_arr(defs, _arr(defs, a), _arr(defs, b), da, db)


static func fit_arr(defs, a: PackedFloat64Array, b: PackedFloat64Array, da: float, db: float) -> float:
	var n := a.size()
	if n == 0 or b.size() != n:
		return 0.0
	_tables(defs)
	var even := 1.0 / float(n)
	var dot := 0.0
	var na := 0.0
	var nb := 0.0
	for i in n:
		var x: float = a[i] - even
		var y: float = b[i] - even
		dot += x * y
		na += x * x
		nb += y * y
	for r in _opp_rows:
		dot -= float(r[2]) * (a[r[0]] - even) * (b[r[1]] - even)
	return clampf(dot / (maxf(sqrt(na), da) * maxf(sqrt(nb), db)), -1.0, 1.0)


## `e`'s fit to a village's bent (0 where it has none).
static func fit_to(world, defs, e, place_id: String) -> float:
	var b := shares(world, place_id)
	if b.is_empty():
		return 0.0
	var c := cfg(defs)
	return fit_vec(defs, view_of(world, defs, e), b, float(c.distinct_person), float(c.distinct_village))


## Two people's fit, each to the other.
static func fit_people(world, defs, a, b) -> float:
	var c := cfg(defs)
	if c.is_empty():
		return 0.0
	return fit_vec(defs, view_of(world, defs, a), view_of(world, defs, b), float(c.distinct_person), float(c.distinct_person))


## The fit kept from the day's turn (ai.fit), -1..1: home's bent and those under their roof.
static func fit_home(e) -> float:
	return float(e.ai.get(FIT, 0)) / 100.0

# --- a village's bent -------------------------------------------------------------------------

static func _pe(world, place_id: String):
	return world.entities.get(int(world.place_ids.get(place_id, -1)))


## A village's bent as shares ({} for none yet).
static func shares(world, place_id: String) -> Dictionary:
	var pe = _pe(world, place_id)
	if pe == null:
		return {}
	var b = pe.ai.get(KEY)
	if not b is Dictionary or b.is_empty():
		return {}
	var key := "s|%d|%d|%s" % [world.get_instance_id(), _rev, place_id]
	var got = _memo.get(key)
	if got == null:
		got = _from_thousandths(b)
		_remember(key, got)
	return got


static func _remember(key: String, v) -> void:
	if _memo.size() > 512:
		_memo.clear()
	_memo[key] = v


## Each theme's strength in a village: how far its share stands above an even one, 0..MOST.
static func strengths(world, defs, place_id: String) -> Dictionary:
	var b := shares(world, place_id)
	if b.is_empty():
		return NONE
	var key := "t|%d|%d|%s" % [world.get_instance_id(), _rev, place_id]
	var got = _memo.get(key)
	if got == null:
		got = {}
		var n := float(ids(defs).size())
		for th in ids(defs):
			got[th] = clampf(float(b.get(th, 0.0)) * n - 1.0, 0.0, MOST)
		_remember(key, got)
	return got


static func strength(world, defs, place_id: String, th: String) -> float:
	return float(strengths(world, defs, place_id).get(th, 0.0))


## What a village's themes come to for one effect (vocab THEME_EFFECTS): each theme's strength
## x its `effects[key]`, summed (may be negative: magic's hostility is anti-magic's undone).
static func effect(world, defs, place_id: String, key: String) -> float:
	if place_id == "":
		return 0.0
	var st := strengths(world, defs, place_id)
	if st.is_empty():
		return 0.0
	var mk := "e|%d|%d|%s|%s" % [world.get_instance_id(), _rev, place_id, key]
	var got = _memo.get(mk)
	if got == null:
		var v := 0.0
		for th in st:
			v += float(st[th]) * float(_tdefs[th].get("effects", NONE).get(key, 0.0))
		got = v
		_remember(mk, got)
	return float(got)


## `effect` at `e`'s home.
static func effect_of(world, defs, e, key: String) -> float:
	if e == null:
		return 0.0
	var h := Places.home_id(world, e)
	return effect(world, defs, h, key) if h != "" and not Places.is_group_home(h) else 0.0


## 0.60 (every bent its place): a village's way with its own crafts (each theme's `crafts`):
## `key` craft_levels (made as this many levels better: Quality.roll) or craft_pace (this share
## faster: Work.workshop_pace, the day step), for a craft of `skill` made by someone of it.
static func craft(world, defs, e, key: String, skill: String) -> float:
	if e == null or skill == "" or cfg(defs).is_empty():
		return 0.0
	var h := Places.home_id(world, e)
	if h == "" or Places.is_group_home(h):
		return 0.0
	var st := strengths(world, defs, h)
	if st.is_empty():
		return 0.0
	var mk := "c|%d|%d|%s|%s|%s" % [world.get_instance_id(), _rev, h, key, skill]
	var got = _memo.get(mk)
	if got == null:
		var v := 0.0
		for th in st:
			var t: Dictionary = _tdefs[th]
			if skill in t.get("crafts", []):
				v += float(st[th]) * float(t.get("effects", NONE).get(key, 0.0))
		got = maxf(0.0, v)
		_remember(mk, got)
	return float(got)


const FRUGAL := "ways"     # 0.60: the source of a need modifier from home's ways (living off the land)
const FRUGAL_MOST := 0.4   # at most this share slower

## 0.60 (every bent its place; playtest: "hunting/woods: needs little, lives off the land"): the
## needs `frugal_needs` of someone at home in a village whose `frugal` effect is above 0 run down
## that share slower: a `modifiers` entry {need, rate_mult, source: "ways"}, set at the day's turn
## (Bent.day, in its loop over people) and dropped when it is nothing, so every tier and the day
## step read it as they read hardening's.
static func _frugal_sync(world, defs, e, h: String) -> void:
	var c := cfg(defs)
	var needs: Array = c.get("frugal_needs", [])
	if needs.is_empty():
		return
	var v := 0.0
	if h != "" and not Places.is_group_home(h):
		v = clampf(effect(world, defs, h, "frugal"), 0.0, FRUGAL_MOST)
	var mult := snappedf(1.0 - v, 0.001)
	for n in needs:
		var found = null
		for m in e.modifiers:
			if String(m.get("source", "")) == FRUGAL and String(m.get("need", "")) == String(n):
				found = m
				break
		if mult >= 1.0:
			if found != null:
				e.modifiers.erase(found)
		elif found == null:
			e.modifiers.append({"need": String(n), "rate_mult": mult, "source": FRUGAL})
		elif absf(float(found.rate_mult) - mult) > 0.0005:
			found["rate_mult"] = mult


## Anti-magic's hostility to casters, 0..1.
static func hostility(world, defs, place_id: String) -> float:
	return clampf(effect(world, defs, place_id, "hostile"), 0.0, 1.0)


## A skill's weight at `e`'s home: x 1 + learn x the strength of each theme that lists it (a
## hater of magic's village wants none of magic's: x as little as 0.1).
static func skill_mult(world, defs, e, sk: String) -> float:
	var c := cfg(defs)
	if c.is_empty() or e == null:
		return 1.0
	var h := Places.home_id(world, e)
	if h == "" or Places.is_group_home(h):
		return 1.0
	var st := strengths(world, defs, h)
	if st.is_empty():
		return 1.0
	var m := 1.0
	for th in st:
		m += float(c.learn) * float(st[th]) * float(_tdefs[th].get("skills", NONE).get(sk, 0.0))
	if sk == "magic":
		m += float(c.learn) * minf(0.0, effect(world, defs, h, "spells"))
	return clampf(m, 0.1, 3.0)


## A life aim's weight at `e`'s home: x 1 + aims x the strength of its theme.
static func aim_mult(world, defs, e, goal_id: String) -> float:
	var c := cfg(defs)
	if c.is_empty():
		return 1.0
	var th := aim_theme(defs, {"id": goal_id, "skill": ""})
	if th == "":
		return 1.0
	return 1.0 + float(c.aims) * strength(world, defs, Places.home_id(world, e), th)


# --- the day's turn ---------------------------------------------------------------------------

## Once a day (Sim's day turn, for every tier; the day step): everyone's view, every village's
## bent moved toward what its head, its people and its land make it, and each person's fit.
## `weekly` (1.7, village_stutter; the designer agreed): only the villages whose turn it is (`_due`), for the days
## since their last; ways and fits move over a season, and working them all out was a pause every night.
static func day(world, defs, weekly := false) -> void:
	var c := cfg(defs)
	if c.is_empty():
		return
	world._defs = defs
	var due := _due(world, defs) if weekly else {}   # place id -> the days since it was last worked out
	_rev += 1
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts: a part's own people's views and fit, its own village's bent
	var pt := Prof.t()
	var va := {}   # id -> the view as an array, today
	for e in world.living_people():
		if e.kind == "person" and e.alive and not e.ai.has("undead") and not e.ai.has("trader") and Night.mine(e) and not (weekly and _waits(world, e, due)):
			var a := view_arr(world, defs, e)
			if a.is_empty():
				e.ai.erase(VIEW)
			else:
				va[e.id] = a
				e.ai[VIEW] = _thousandths(_dict(defs, a))
	pt = Prof.lap("bent views", pt)
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	var ba := {}   # place id -> its bent as an array, today
	for place in world.map.places:
		var pid := String(place.id)
		if not Night.mine_place(pid) or (weekly and not due.has(pid)):
			continue
		var pe = _pe(world, pid)
		if pe == null:
			continue
		var k: float = 1.0 - pow(0.5, float(due.get(pid, 1)) / float(c.half_life_days))
		var people := _people(world, pid)
		if people.is_empty():
			if pe.ai.get(KEY) is Dictionary:
				ba[pid] = _arr(defs, _from_thousandths(pe.ai[KEY]))
			continue
		pt = Prof.lap("bent people", pt)
		var t := target(world, defs, pid, people, va)
		pt = Prof.lap("bent target", pt)
		var mix: PackedFloat64Array = t.arr
		var old = pe.ai.get(KEY)
		if old is Dictionary and not old.is_empty():
			var was := _arr(defs, _from_thousandths(old))
			for i in mix.size():
				mix[i] = was[i] + (mix[i] - was[i]) * k
			var s := _arr_sum(mix)
			for i in mix.size():
				mix[i] /= s
		ba[pid] = mix
		pt = Prof.lap("bent mix", pt)
		var env := env_of(world, defs, pid)   # 0.54: what the land about it is, once a day
		pt = Prof.lap("bent env", pt)
		if not env.is_empty():
			var ek := {}
			for kf in env:
				ek[kf] = roundi(float(env[kf]) * 100.0)
			pe.ai[ENV] = ek
		pe.ai[KEY] = _thousandths(_dict(defs, mix))
		pe.ai[DAY] = Clock.day(world.time)
		if int(t.lead) >= 0:
			pe.ai[LEAD] = int(t.lead)
		_rev += 1
		if effect(world, defs, pid, "watch") >= 0.5:
			Trouble.set_watch(world, defs, pid, 2)   # a village given to arms keeps a watch, always
	pt = Prof.lap("bent places", pt)
	var roofs := {}   # dwelling id -> [ids under it]
	for e in world.living_people():
		if e.kind == "person" and e.alive and e.bed != null and va.has(e.id):
			var dw = world.dwelling_at(e.bed)
			if dw != null:
				if not roofs.has(int(dw.id)):
					roofs[int(dw.id)] = []
				roofs[int(dw.id)].append(e.id)
	var dp := float(c.distinct_person)
	var dv := float(c.distinct_village)
	var wv := float(c.belonging.village)
	var wr := float(c.belonging.roof)
	for e in world.living_people():
		if e.kind != "person" or not e.alive or not Night.mine(e) or (weekly and _waits(world, e, due)):
			continue
		var h := Places.home_id(world, e)
		_frugal_sync(world, defs, e, h if ba.has(h) else "")   # 0.60: living off the land, by home's ways
		if h == "" or Places.is_group_home(h) or not ba.has(h) or not va.has(e.id):
			e.ai.erase(FIT)
			continue
		var f := fit_arr(defs, va[e.id], ba[h], dp, dv)
		var dw = world.dwelling_at(e.bed) if e.bed != null else null
		if dw != null:
			var sum := 0.0
			var n := 0
			for o in roofs.get(int(dw.id), []):
				if o != e.id:
					sum += fit_arr(defs, va[e.id], va[o], dp, dp)
					n += 1
			if n > 0:
				f = (wv * f + wr * sum / float(n)) / maxf(0.01, wv + wr)
		e.ai[FIT] = roundi(100.0 * f)
		var env_h := env_kept(world, h)
		if env_h.is_empty():
			e.ai.erase(LAND_FIT)
		else:
			e.ai[LAND_FIT] = roundi(100.0 * float(env_fit_parts(defs, va[e.id], env_h).fit))
	pt = Prof.lap("bent fit", pt)
	_say_day(world, defs, va, ba, weekly, due)   # grumbles and contentments, and where they push the village's work
	pt = Prof.lap("bent say", pt)
	Lazy.l("res://sim/systems/covenant.gd").day(world, defs)   # 0.84 (covenants): heads keep one; villagers leave or challenge, rarely
	pt = Prof.lap("bent covenant", pt)
	_unwelcome_day(world, defs)
	pt = Prof.lap("bent unwelcome", pt)
	_rev += 1


const FIT_DAYS := 7           # 1.7: days between a village's turns
const BY := "bent_by"         # a place entity's ai: who lived there, and who led, when it was last worked out

## The villages worked out today, {place id: days since the last}: each on its own day of seven, and one whose
## people or head are not who they were.
static func _due(world, defs) -> Dictionary:
	var out := {}
	var today := Clock.day(world.time)
	var Night = Lazy.l("res://sim/systems/night.gd")
	for i in world.map.places.size():
		var pid := String(world.map.places[i].id)
		var pe = _pe(world, pid) if Night.mine_place(pid) else null
		if pe == null:
			continue
		var head = Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, pid)
		var who := hash("%s|%d" % [",".join(PackedStringArray(_people(world, pid).map(func(e): return str(e.id)))), head.id if head != null else -1])
		if (today + i) % FIT_DAYS == 0 or int(pe.ai.get(BY, -1)) != who or not pe.ai.has(DAY):
			pe.ai[BY] = who
			out[pid] = clampi(today - int(pe.ai.get(DAY, today - 1)), 1, FIT_DAYS)
	return out


## Whether `e` is of a village whose turn it isn't.
static func _waits(world, e, due: Dictionary) -> bool:
	var h := Places.home_id(world, e)
	return h != "" and not due.has(h) and not Places.is_group_home(h) and world.place_ids.has(h)


static func _people(world, pid: String) -> Array:
	return Places.members(world, pid).filter(func(m): return m.kind == "person" and m.alive and not m.ai.has("undead") and not m.ai.has("trader"))


## What a village's people, its head and its land make its bent: {mix, arr (the same, an array),
## lead (an id or -1), mean, land}. `va` the day's views by id (else each one's kept view).
static func target(world, defs, pid: String, people: Array, va := {}) -> Dictionary:
	var c := cfg(defs)
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	var tids := ids(defs)
	var nt := tids.size()
	var mean := PackedFloat64Array()
	mean.resize(nt)
	var n := 0
	for e in people:
		if not Trouble._grown(world, defs, e):
			continue
		var v = va.get(e.id)
		if v == null:
			var d := view_of(world, defs, e)
			v = _arr(defs, d) if not d.is_empty() else null
		if v == null:
			continue
		n += 1
		for i in nt:
			mean[i] += v[i]
	if n > 0:
		for i in nt:
			mean[i] /= float(n)
	var lead = Trouble.decider(world, defs, pid)
	var away = Trouble.away_head(world, defs, pid, lead)   # 1.0: a stand-in doesn't tilt the bent: the head out with the band still leads it
	if away != null:
		lead = away
	var lv := PackedFloat64Array()
	if lead != null:
		var d := lead_view(world, defs, pid, lead)
		if not d.is_empty():
			lv = va.get(lead.id) if va.has(lead.id) and not _declared_by(world, pid, lead) else _arr(defs, d)
	var mix := PackedFloat64Array()
	mix.resize(nt)
	var lw := float(c.leader) if not lv.is_empty() else 0.0
	for i in nt:
		mix[i] = (lw * (lv[i] if not lv.is_empty() else 0.0) + (1.0 - lw) * mean[i]) if n > 0 else (lv[i] if not lv.is_empty() else 0.0)
	var land := land_of(world, defs, pid)
	for th in land:
		mix[tids.find(th)] += float(c.land) * float(land[th])
	var sc: Dictionary = c.get("sayings", NONE)
	if not sc.is_empty():   # what its people say turns its ways too
		var push := push_of(world, pid)
		for th in push:
			mix[tids.find(th)] += float(sc.drift) * maxf(0.0, float(push[th]))
	var s := _arr_sum(mix)
	if s <= 0.0:
		for i in nt:
			mix[i] = 1.0 / float(nt)
	else:
		for i in nt:
			mix[i] /= s
	return {"mix": _dict(defs, mix), "arr": mix, "lead": lead.id if lead != null else -1, "mean": _dict(defs, mean), "land": land}


static func _declared_by(world, pid: String, lead) -> bool:
	var pe = _pe(world, pid)
	var d = pe.ai.get(DECLARED) if pe != null else null
	return d is Dictionary and int(d.get("by", -1)) == lead.id


## What the head's part of a village's bent is: the bent they declared it to be (a theme, all
## of it), else their own view.
static func lead_view(world, defs, pid: String, lead) -> Dictionary:
	var pe = _pe(world, pid)
	var d = pe.ai.get(DECLARED) if pe != null else null
	if d is Dictionary and int(d.get("by", -1)) == lead.id and ids(defs).has(String(d.get("theme", ""))):
		return {String(d.theme): 1.0}
	return view_of(world, defs, lead)


## What a village's land leans to: each theme's `land` words, by the share of the tiles round its
## middle that carry the tag (`land_radius`), and magic's strain on it.
static var _land_memo := {}

static func land_of(world, defs, pid: String) -> Dictionary:
	var c := cfg(defs)
	var out := {}
	var area := Places.base_area(world, pid)   # (0.72: the land round its middle as the map has it, however the place has grown)
	if area.size == Vector2i.ZERO:
		return out
	var key := "%s|%s|%s" % [world.map.id, pid, area]   # (terrain: rock worked out to rubble keeps its tag)
	var tags = _land_memo.get(key)
	if tags == null:
		tags = {}
		var r := int(c.land_radius)
		var mid := area.get_center()
		var m = world.map
		var x0 := maxi(0, mid.x - r)
		var x1 := mini(m.width - 1, mid.x + r)
		var y0 := maxi(0, mid.y - r)
		var y1 := mini(m.height - 1, mid.y + r)
		var total := float((x1 - x0 + 1) * (y1 - y0 + 1))
		for tag in Vocab.THEME_LAND:
			if tag == "strain":
				continue
			var mask: PackedByteArray = m.tag_mask(tag)
			var cnt := 0
			for y in range(y0, y1 + 1):
				var row: int = y * m.width
				for x in range(x0, x1 + 1):
					if mask[row + x] != 0:
						cnt += 1
			tags[tag] = float(cnt) / maxf(1.0, total)
		if _land_memo.size() > 64:
			_land_memo.clear()
		_land_memo[key] = tags
	var sev: float = Lazy.l("res://sim/systems/strain.gd").severity(world, defs, pid)
	for th in ids(defs):
		var v := 0.0
		var lw: Dictionary = _tdefs[th].get("land", NONE)
		for w in lw:
			v += float(lw[w]) * (sev if String(w) == "strain" else float(tags.get(String(w), 0.0)))
		if v > 0.0:
			out[th] = v
	return out


## Their fit to home now: `belonging.village` of the village's bent and `belonging.roof` of those
## they sleep under one roof with (the day's turn works out the same with its arrays).
static func home_fit_now(world, defs, e) -> float:
	var c := cfg(defs)
	var h := Places.home_id(world, e)
	var fv := fit_to(world, defs, e, h)
	if e.bed == null:
		return fv
	var dw = world.dwelling_at(e.bed)
	if dw == null:
		return fv
	var sum := 0.0
	var n := 0
	for o in Places.members(world, h):
		if o == e or o.bed == null or o.kind != "person" or not o.alive:
			continue
		if world.dwelling_at(o.bed) == dw:
			sum += fit_people(world, defs, e, o)
			n += 1
	if n == 0:
		return fv
	var wv := float(c.belonging.village)
	var wr := float(c.belonging.roof)
	return (wv * fv + wr * sum / float(n)) / maxf(0.01, wv + wr)

# --- declaring ------------------------------------------------------------------------------

## The `declare_bent` command: the head of a village (the player as anyone) says what it is about
## ("We are farmers"); `theme` "" takes it back. Their part of its bent becomes that theme; the
## rest is still its people's.
static func declare_refusal(world, defs, e, theme_id: String) -> String:
	var h := Places.home_id(world, e)
	if h == "" or Places.is_group_home(h) or not world.place_ids.has(h):
		return "You'd need a village to speak for."
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	if Trouble.decider(world, defs, h) != e:
		return "Only whoever heads %s can say what it is about." % Places.mid(world, h)
	var standin: String = Trouble.setting_refusal(world, defs, h, e, "What %s is about" % Places.mid(world, h))   # 1.0: a stand-in decides, but sets nothing
	if standin != "":
		return standin
	if theme_id != "" and not ids(defs).has(theme_id):
		return "There's no such way of life."
	return ""


static func declare(world, defs, e, theme_id: String) -> String:
	var why := declare_refusal(world, defs, e, theme_id)
	if why != "":
		return why
	var h := Places.home_id(world, e)
	var pe = _pe(world, h)
	if theme_id == "":
		pe.ai.erase(DECLARED)
	else:
		pe.ai[DECLARED] = {"theme": theme_id, "by": e.id}
	world.record("declared_bent", [e.id], {"place": h, "theme": theme_id}, true)
	return ""


static func declared(world, place_id: String) -> String:
	var pe = _pe(world, place_id)
	var d = pe.ai.get(DECLARED) if pe != null else null
	return String(d.get("theme", "")) if d is Dictionary else ""


# --- what a bent does to the systems ------------------------------------------------------------

## Whether a village would never raise `type`: a theme that lists it has its opposite `against`
## stronger (a hunting village's stone, a hater of magic's standing stones).
static func against(world, defs, place_id: String, type: String) -> bool:
	var c := cfg(defs)
	if c.is_empty() or place_id == "":
		return false
	var st := pushed(world, defs, place_id)   # (with what its people say)
	if st.is_empty():
		return false
	for th in ids(defs):
		if type in _tdefs[th].get("buildings", []) and _set_against(st, th, float(c.against)):
			return true
	return false


static func _set_against(st: Dictionary, th: String, from: float) -> bool:
	var opp: Dictionary = _opp.get(th, NONE)
	for o in opp:
		if float(st.get(o, 0.0)) * float(opp[o]) - float(st.get(th, 0.0)) >= from:
			return true
	return false


## 1.6 (teaching_regard): whether a village's people are set against a theme, by the measure `against` has for a building.
static func theme_against(world, defs, place_id: String, th: String) -> bool:
	var c := cfg(defs)
	if c.is_empty() or place_id == "":
		return false
	var st := strengths(world, defs, place_id)
	return not st.is_empty() and _set_against(st, th, float(c.against))


## A building the village's strongest themes call for that it hasn't, that someone knows how to
## raise (`known` {type: by id}; or no plan needed): {u, type, by} or {}.
static func building_want(world, defs, place_id: String, people: Array, known: Dictionary, have: Dictionary) -> Dictionary:
	var c := cfg(defs)
	var st := pushed(world, defs, place_id)   # (with what its people say: "where are all the stone buildings?")
	if c.is_empty() or st.is_empty() or people.is_empty():
		return {}
	var Plans = Lazy.l("res://sim/systems/plans.gd")
	var order := []
	for th in ids(defs):
		if float(st[th]) >= float(c.want_from):
			order.append([float(st[th]), th])
	order.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and String(a[1]) < String(b[1])))
	for o in order:
		for t in _tdefs[o[1]].get("buildings", []):
			if have.has(t) or not defs.has("structures", t) or against(world, defs, place_id, t) or _kin_stands(defs, have, t):
				continue
			if not defs.get_def("structures", t).get("works_on", []).is_empty() \
					and Lazy.l("res://sim/systems/priorities.gd").site_for(world, defs, Places.area(world, place_id), t).x < 0:
				continue   # 0.83.3: a quarry only where there's stone to stand it on
			if int(defs.get_def("structures", t).get("god_shrine", 0)) > 0:
				var sw: Dictionary = _shrine_by(world, defs, place_id, people, have)
				if not sw.is_empty():
					sw["theme"] = String(o[1])
					return sw
				continue
			var by := -1
			if known.has(t):
				by = int(known[t])
			elif not Plans.needs_plan(defs, t):
				by = int(people[0].id)
				for p in people:
					if float(p.skills.get("construction", 0.0)) > float(world.entities[by].skills.get("construction", 0.0)):
						by = int(p.id)
			if by >= 0:
				return {"u": 0.4, "type": t, "by": by, "theme": String(o[1])}
	return {}


## 0.87 (the chapel taken out; the faithful's building is a god's shrine): a village given to faith
## with no shrine of any god standing or planned raises sticks, laid by a follower of the god most
## of its people follow (Building.place gives the plan their god; Gods.shrine_want raises it as
## its followers grow). {} with a shrine already, or nobody following a god. Ties and cost: the
## gods' shrines and favour, worship's house of prayer; a look over `have` and the plans, at the
## hourly building want, only for a village whose ways call for it.
static func _shrine_by(world, defs, place_id: String, people: Array, have: Dictionary) -> Dictionary:
	var Gods = Lazy.l("res://sim/systems/gods.gd")
	if Gods.cfg(defs).is_empty():
		return {}
	for k in have:
		if int(defs.get_def("structures", String(k)).get("god_shrine", 0)) > 0:
			return {}
	var Building = Lazy.l("res://sim/systems/building.gd")
	var area := Places.area(world, place_id)
	for pl in world.plans:
		if int(defs.get_def("structures", pl.type).get("god_shrine", 0)) > 0 and Building.of_home(world, pl, area):
			return {}
	var n := {}
	for p in people:
		var g: String = Gods.of(p)
		if g != "" and p.id != world.pc:
			n[g] = int(n.get(g, 0)) + 1
	var best := ""
	for g in Gods.ids(defs):   # (the most followers; ties in the data's order)
		if n.has(g) and (best == "" or int(n[g]) > int(n[best])):
			best = g
	if best == "":
		return {}
	var by = null
	for p in people:
		if Gods.of(p) == best and p.id != world.pc and (by == null or float(p.skills.get("construction", 0.0)) > float(by.skills.get("construction", 0.0))):
			by = p
	return {"u": 0.4, "type": String(Gods.cfg(defs).shrines[0]), "by": int(by.id)}


## 0.72 (the stone watchtower): a building of one per home, neither store nor dwelling nor bridge
## (a watchtower), counts as standing when its lesser or better kind (`upgrades_to`) stands:
## a war village with a timber tower raises it to stone where it stands (Upgrades), and one
## with a stone tower raises no timber one beside it. Stores and dwellings are wanted for room.
static func _kin_stands(defs, have: Dictionary, t: String) -> bool:
	var d: Dictionary = defs.get_def("structures", t)
	if d.has("storage") or int(d.get("capacity", 0)) > 0 or d.has("bridge"):
		return false
	var up := String(d.get("upgrades_to", ""))
	if up != "" and have.has(up):
		return true
	for k in have:
		if String(defs.get_def("structures", String(k)).get("upgrades_to", "")) == t:
			return true
	return false


## What one of `item` is worth to `e` against plenty: a village's own goods (its themes'
## `goods`) x 1 - surplus x the theme's strength (they have it to spare).
static var _goods_defs = null
static var _goods := {}   # item -> {theme: 1}

static func goods_mult(world, defs, e, item: String) -> float:
	var c := cfg(defs)
	if c.is_empty() or e == null:
		return 1.0
	if not is_same(_goods_defs, defs):
		_goods = {}
		for th in ids(defs):
			var g: Dictionary = _tdefs[th].get("goods", NONE)
			for id in defs.listed("items"):
				var tags: Array = defs.get_def("items", id).get("tags", [])
				if String(id) in g.get("items", []) or g.get("tags", []).any(func(t): return t in tags):
					if not _goods.has(id):
						_goods[id] = []
					_goods[id].append(th)
		_goods_defs = defs
	var ths = _goods.get(item)
	if ths == null:
		return 1.0
	var h := Places.home_id(world, e)
	var s := 0.0
	for th in ths:
		s = maxf(s, strength(world, defs, h, th))
	return clampf(1.0 - float(c.surplus) * s, 0.3, 1.0)


## A food-work process's weight at a home: its skill's themes (`hunt`: hunting and fishing).
static func food_work_mult(world, defs, place_id: String, pid: String) -> float:
	if place_id == "":
		return 1.0
	var sk := String(defs.get_def("processes", pid).get("skill", ""))
	if sk in ["hunting", "fishing"]:
		return 1.0 + maxf(0.0, effect(world, defs, place_id, "hunt"))
	return 1.0


## How many beds stand free in an area.
static func free_beds(world, defs, area: Rect2i) -> int:
	var taken: Dictionary = Places.roster(world).taken
	var n := 0
	for dw in Places._dwellings(world, defs, area):
		var s: Dictionary = dw[0]
		var fp: Array = dw[2]
		var used := 0
		for dy in fp[1]:
			for dx in fp[0]:
				if taken.has(Vector2i(s.pos[0] + dx, s.pos[1] + dy)):
					used += 1
		n += maxi(0, int(dw[1]) - used)
	return n


# --- exodus and moving --------------------------------------------------------------------------

## What not fitting in adds to `e`'s wish to leave a day (Exodus): misfit x how far below 0.
static func misfit(world, defs, e) -> float:
	var c := cfg(defs)
	if c.is_empty() or not e.ai.has(FIT):
		return 0.0
	var press: float = float(c.get("env", NONE).get("press", 0.0))
	return (float(c.exodus.misfit) * maxf(0.0, -(fit_home(e) + press * land_fit(e))) + grumble_press(world, defs, e)) * (1.0 - content_hold(defs, e)) * (1.0 - _kept_hold(world, defs, e))   # (the land about home counts less than its people; a long grumble presses; contentment holds; 0.60: so does the day of prayer kept)


## 0.60 (systems/worship.gd): how much keeping the day of prayer eases the wish to leave, 0..1.
static func _kept_hold(world, defs, e) -> float:
	if not e.ai.has("worship"):
		return 0.0
	var Worship = Lazy.l("res://sim/systems/worship.gd")
	return clampf(float(Worship.cfg(defs).get("hold", 0.0)) * Worship.kept(world, defs, e), 0.0, 0.9)


## A village that thinks as a leaving group does: its mean fit there at least `join_fit` and
## `join_by` better than at the home they leave, a bed for each of them, people living there, not
## a founding still camping. "" if none; the best fit first.
static func like_minded(world, defs, from: Dictionary, group: Array) -> String:
	var c := cfg(defs)
	if c.is_empty() or group.is_empty():
		return ""
	var Exodus = Lazy.l("res://sim/systems/exodus.gd")
	var here := 0.0
	for e in group:
		here += fit_to(world, defs, e, String(from.id))
	here /= float(group.size())
	var best := ""
	var best_f := -INF
	for p in world.map.places:
		var pid := String(p.id)
		if pid == String(from.id) or not world.place_ids.has(pid) or Exodus.founding(world, pid) or _people(world, pid).is_empty():
			continue
		if free_beds(world, defs, p.area) < group.size():
			continue
		var f := 0.0
		var ans := 0.0
		for e in group:
			f += fit_to(world, defs, e, pid)
			ans += answers(world, defs, e, pid)
		f /= float(group.size())
		f += float(c.get("sayings", NONE).get("answer", 0.0)) * ans / float(group.size())   # a place that answers their grumbles
		if f >= float(c.exodus.join_fit) and f - here >= float(c.exodus.join_by) and f > best_f:
			best_f = f
			best = pid
	return best


## Moving's weighing: `moving` x the fit (a tie at home, a pull elsewhere; negative for a misfit).
static func moving_term(world, defs, e, place_id: String) -> float:
	var c := cfg(defs)
	if c.is_empty():
		return 0.0
	var t: float = float(c.exodus.moving) * fit_to(world, defs, e, place_id)
	if place_id != Places.home_id(world, e):   # a village content with what they like draws them
		t += float(c.get("sayings", NONE).get("pull", 0.0)) * appeal(world, defs, e, place_id)
	elif e.ai.has("worship"):   # 0.60 (systems/worship.gd): those they keep the day of prayer with hold them
		var Worship = Lazy.l("res://sim/systems/worship.gd")
		t += float(Worship.cfg(defs).get("tie", 0.0)) * minf(1.0, Worship.kept(world, defs, e))
	return t


static func moving_most(defs) -> float:
	var c := cfg(defs)
	return float(c.exodus.moving) if not c.is_empty() else 0.0


# --- regard -------------------------------------------------------------------------------------

## Where an opinion of `a` for `b` comes to rest (Social.drift): `regard.rest` x the average of
## a's fit to b's village and b's fit to a's (0 without bents). `fits` is the drift's memo
## {Vector2i(person id, place entity id): fit}; `home` the drift's person -> place entity id.
static func rest_of(world, defs, a: int, b: int, home: Dictionary, fits: Dictionary) -> float:
	var c := cfg(defs)
	if c.is_empty():
		return 0.0
	var ha = home.get(a)
	var hb = home.get(b)
	if ha == null or hb == null:
		return 0.0
	var f := (_fit_memo(world, defs, a, int(hb), fits) + _fit_memo(world, defs, b, int(ha), fits)) * 0.5
	return float(c.regard.rest) * f - _strip_memo(world, defs, a, int(hb), fits)


## 1.6 (regard_why): what `rest_of` is made of, for `a`'s regard of `b`: {theirs: what a thinks of b's
## village's ways, yours: how b's ways sit with a's village, woods: what a holds against b's village
## for its cleared woods}. The three add up to rest_of (tools/check_small160.gd holds it): worked out
## by the same functions, so a reason shown is always one that counts.
static func rest_parts(world, defs, a: int, b: int, home: Dictionary, fits: Dictionary) -> Dictionary:
	var c := cfg(defs)
	var ha = home.get(a)
	var hb = home.get(b)
	if c.is_empty() or ha == null or hb == null:
		return {"theirs": 0.0, "yours": 0.0, "woods": 0.0}
	var half := float(c.regard.rest) * 0.5
	return {"theirs": half * _fit_memo(world, defs, a, int(hb), fits), "yours": half * _fit_memo(world, defs, b, int(ha), fits),
			"woods": -_strip_memo(world, defs, a, int(hb), fits)}


## What someone of the woods holds against a village that has stripped its woods (rest_of):
## strip_regard x how much they are of the woods (their view's share of it above an even one, to
## twice it) x how far it has gone (tiles cleared about it over strip_full, to 1).
static func _strip_memo(world, defs, id: int, pe_id: int, fits: Dictionary) -> float:
	var cl: Dictionary = cfg(defs).get("clearing", NONE)
	if cl.is_empty():
		return 0.0
	var key := "s%d" % pe_id
	if not fits.has(key):
		var n := 0
		var pe = world.entities.get(pe_id)
		if pe != null and pe.kind == "place":
			for p in world.map.places:
				if int(world.place_ids.get(String(p.id), -1)) == pe_id:
					n = stripped(world, defs, String(p.id))
					break
		fits[key] = clampf(float(n) / float(cl.strip_full), 0.0, 1.0)
	var how: float = fits[key]
	if how <= 0.0:
		return 0.0
	var pa = _memo_arr(world, defs, id, false, fits)
	if pa == null:
		return 0.0
	var wi := ids(defs).find("hunting")
	if wi < 0:
		return 0.0
	var woods := clampf(float(pa[wi]) * float(ids(defs).size()) - 1.0, 0.0, 1.0)
	return float(cl.strip_regard) * woods * how


# --- clearing the woods (0.53's grubbing out stumps) -------------------------------------------

## How keen a village is to clear the woods about it: its `clear` effect, 0..1 (stone and iron
## for it; the woods and the hearth against it, so they never do).
static func clears(world, defs, place_id: String) -> float:
	var st := pushed(world, defs, place_id)   # (with what its people say: don't grub the woods four of them love)
	var v := 0.0
	for th in st:
		v += float(st[th]) * float(_tdefs[th].get("effects", NONE).get("clear", 0.0))
	return clampf(v, 0.0, 1.0)


## Tiles cleared for good (the clearing's `clears_to`) about a village: counted from the world's
## worked ground (Work.work_out keeps every change), memoised while that list is the same length.
static var _strip_seen := {}

static func stripped(world, defs, place_id: String) -> int:
	var cl: Dictionary = cfg(defs).get("clearing", NONE)
	if cl.is_empty() or not defs.has("processes", String(cl.process)):
		return 0
	var to := String(defs.get_def("processes", String(cl.process)).get("clears_to", ""))
	var home = world.entities.get(world.homestead)
	var list: Array = home.ai.get("worked", []) if home != null else []
	var key := "%d|%d|%s" % [world.get_instance_id(), list.size(), place_id]
	if _strip_seen.has(key):
		return int(_strip_seen[key])
	var area := Places.area(world, place_id).grow(int(cl.reach))
	var n := 0
	for w in list:
		var bits := String(w).split(",")
		if bits.size() == 3 and bits[2] == to and area.has_point(Vector2i(int(bits[0]), int(bits[1]))):
			n += 1
	if _strip_seen.size() > 128:
		_strip_seen.clear()
	_strip_seen[key] = n
	return n


## The clearing to do for `e`'s village now: {pid, spot} (grub out the stumps of a felled tree
## within `reach` of home, the nearest; else, carrying the axe it needs, fell one), or {}.
static func clear_job(world, defs, e) -> Dictionary:
	var cl: Dictionary = cfg(defs).get("clearing", NONE)
	if cl.is_empty() or e == null or e.id == world.pc or e.pos == null:
		return {}
	var grub := String(cl.process)
	if not defs.has("processes", grub):
		return {}
	var h := Places.home_id(world, e)
	if h == "" or Places.is_group_home(h) or clears(world, defs, h) <= 0.0:
		return {}
	var area := Places.area(world, h).grow(int(cl.reach))
	var tag := String(defs.get_def("processes", grub).get("requires", NONE).get("terrain_tag", "forest"))
	var fell := String(cl.fell)
	var Work = Lazy.l("res://sim/systems/work.gd")
	var best := Vector2i(-1, -1)
	var bd := INF
	var felled: Dictionary = world.depleted.get(fell, NONE)
	var keys: Array = felled.keys()
	keys.sort()
	for p in keys:
		var t: Vector2i = p
		if not area.has_point(t) or not world.map.has_tag(t, tag) or Work.depleted(world, t, grub):
			continue
		var d: float = (Vector2(t) - Vector2(e.pos)).length()
		if d < bd:
			bd = d
			best = t
	if best.x >= 0:
		return {"pid": grub, "spot": best}
	if not defs.has("processes", fell):
		return {}
	var Tools = Lazy.l("res://sim/systems/tools.gd")   # 0.54.2: an axe of any kind, carried or free at home
	if not Tools.available(world, defs, e, defs.get_def("processes", fell)):
		return {}
	var spot: Vector2i = Lazy.l("res://sim/systems/ai.gd")._nearest_tag_spot(world, defs, e.pos, tag, fell, e)
	if spot.x < 0 or not area.has_point(spot):
		return {}
	return {"pid": fell, "spot": spot}


const CLEAR_SCORE := 0.2      # a chore: above idling and a spare hour's aim...
const CLEAR_KEEN := 0.09      # ...this much more at full keenness (below the household's wants: 0.84, 0.1 tied a scribe's writing, 0.3, and won it for days)
const CLEAR_HOURS := 3.0      # the day step: at most this many spare hours a day, x keenness

## The AI's option (by day, villagers only): {name: "clear_land", job, score} or {}.
static func clear_option(world, defs, e) -> Dictionary:
	var h := Places.home_id(world, e)
	var v := clears(world, defs, h) if h != "" else 0.0
	if v <= 0.0:
		return {}
	var job := clear_job(world, defs, e)
	if job.is_empty():
		return {}
	if Lazy.l("res://sim/systems/covenant.gd").process_refusal(world, defs, e, String(job.get("pid", ""))) != "":
		return {}   # 0.84: they keep their village's covenant (no felling, no grubbing out)
	var others_at := int(Lazy.l("res://sim/systems/ai.gd")._household_goals(world, e).get("clear_land", 0))   # (shared out, as the wants are)
	return {"name": "clear_land", "job": job, "score": CLEAR_SCORE + CLEAR_KEEN * v - 0.06 * float(others_at)}


## The bubble: to the stumps (or the tree), and a round's work there.
static func act_clear(world, defs, e, goal: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var job: Dictionary = goal.get("job", NONE)
	if job.is_empty():
		job = clear_job(world, defs, e)
	if job.is_empty():
		return
	var Work = Lazy.l("res://sim/systems/work.gd")
	var pid := String(job.pid)
	if Lazy.l("res://sim/systems/tools.gd").fetch_step(world, defs, e, pid):
		return   # 0.54.2: the household's axe from the store first
	if Work.check(world, defs, e, pid).why == "" and (e.pos - Vector2i(job.spot)).length() <= 1.5:
		AI._do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
	else:
		AI._walk(world, defs, e, Vector2i(job.spot))


## The hourly tier: an hour at it, what it gives home.
static func clear_hour(world, defs, e) -> void:
	var job := clear_job(world, defs, e)
	if job.is_empty():
		return
	var Tiers = Lazy.l("res://sim/systems/tiers.gd")
	Tiers._work_hour(world, defs, e, String(job.pid), Vector2i(job.spot))
	Tiers._deposit(world, defs, e, Places.home_area(world, e))


## The day step and tier 3: up to CLEAR_HOURS x keenness of the spare hours at it, an hour at a
## time, as the hourly tier does it. Returns the hours used.
static func clear_day(world, defs, e, hours: float) -> float:
	var h := Places.home_id(world, e)
	var v := clears(world, defs, h) if h != "" else 0.0
	if v <= 0.0 or hours <= 0.0:
		return 0.0
	var was = e.pos
	var used := 0.0
	var Tiers = Lazy.l("res://sim/systems/tiers.gd")
	while used + 1.0 <= minf(hours, CLEAR_HOURS * v) + 0.001:
		var job := clear_job(world, defs, e)
		if job.is_empty():
			break
		Tiers._work_hour(world, defs, e, String(job.pid), Vector2i(job.spot))
		used += 1.0
	if used > 0.0:
		Tiers._deposit(world, defs, e, Places.home_area(world, e))
	e.pos = was
	return used


static func _fit_memo(world, defs, id: int, pe_id: int, fits: Dictionary) -> float:
	var k := Vector2i(id, pe_id)
	var got = fits.get(k)
	if got != null:
		return got
	var v := 0.0
	var pa = _memo_arr(world, defs, id, false, fits)
	var pb = _memo_arr(world, defs, pe_id, true, fits)
	if pa != null and pb != null:
		var c := cfg(defs)
		v = fit_arr(defs, pa, pb, float(c.distinct_person), float(c.distinct_village))
	fits[k] = v
	return v


## A person's kept view, or a place entity's bent, as an array (memoised in `fits` for the drift).
static func _memo_arr(world, defs, id: int, place: bool, fits: Dictionary):
	var key := ("b%d" if place else "p%d") % id
	if fits.has(key):
		return fits[key]
	var out = null
	var o = world.entities.get(id)
	if o != null:
		var d = o.ai.get(KEY if place else VIEW) if (o.kind == "place") == place else null
		if d is Dictionary and not d.is_empty():
			out = _arr(defs, _from_thousandths(d))
	fits[key] = out
	return out


## A chat's warmth x this (Social.chatted): 1 + chat x their fit, at least chat_least.
static func chat_mult(world, defs, a, b) -> float:
	var c := cfg(defs)
	if c.is_empty() or a == null or b == null or not a.ai.has(VIEW) or not b.ai.has(VIEW):
		return 1.0
	return maxf(float(c.regard.chat_least), 1.0 + float(c.regard.chat) * fit_people(world, defs, a, b))


# --- against magic ------------------------------------------------------------------------------

## Whether a caster at home in a village hostile to magic holds back from casting (Strain.holds_back).
static func holds_back(world, defs, e) -> bool:
	var c := cfg(defs)
	return not c.is_empty() and e.id != world.pc and hostility(world, defs, Places.home_id(world, e)) >= float(c.hostile.holds_back_from)


## Whether spells are taught at all at `e`'s home (Fellowship).
static func teaches_spells(world, defs, e) -> bool:
	var c := cfg(defs)
	return c.is_empty() or hostility(world, defs, Places.home_id(world, e)) < float(c.hostile.no_spells_from)


## The share less of magic's strain a village's land takes (Strain.on_cast), 0..1.
static func strain_guard(world, defs, place_id: String) -> float:
	return clampf(effect(world, defs, place_id, "strain_guard"), 0.0, 1.0)


## How often a spell at one of a village's people goes awry (Magic.pay), 0..0.9.
static func ward(world, defs, e) -> float:
	if e == null or e.kind != "person":
		return 0.0
	return clampf(effect_of(world, defs, e, "ward"), 0.0, 0.9)


## A cast in a village's land, seen by its people (Magic.pay, after it is paid): where it is
## hostile to magic, each who saw it thinks `cast_regard` x hostility less of the caster; the
## first time they are told to leave, the second time (or staying on, `_unwelcome_day`) driven out.
static func on_cast(world, defs, e, spell: String, place_id: String) -> void:
	var c := cfg(defs)
	if c.is_empty() or e == null or e.kind != "person":
		return
	var where := place_id
	if where == "" and e.pos == null:
		where = Places.home_id(world, e)
	if where == "" or not world.place_ids.has(where):
		return
	var h := hostility(world, defs, where)
	if h <= 0.0:
		return
	var seen := []
	var lives_there: bool = Places.home_id(world, e) == where
	var see := int(c.hostile.see_within)
	for o in _people(world, where):
		if o == e:
			continue
		if e.tier == 1 and e.pos != null:
			if o.tier != 1 or o.pos == null or (o.action != null and o.action.type == "sleep"):
				continue
			if maxi(absi(o.pos.x - e.pos.x), absi(o.pos.y - e.pos.y)) > see:
				continue
		elif not lives_there:
			continue
		seen.append(o)
	if seen.is_empty():
		return
	for o in seen:
		Social.shift(world, o.id, e.id, -float(c.hostile.cast_regard) * h)
	var Expel = Lazy.l("res://sim/systems/expel.gd")
	var by = Expel.teller(world, defs, where, e, seen)   # 0.96: never the player, unasked
	var pc = world.pc_entity()
	var mine: bool = e.id == world.pc or (pc != null and Places.home_id(world, pc) == where)
	world.record("cast_seen", [e.id] + seen.map(func(o): return o.id), {"place": where, "spell": spell}, false)
	var u: Dictionary = e.ai.get(UNWELCOME, {})
	if String(u.get("p", "")) != where:
		u = {}
	if u.is_empty():
		# told to go once the village as a whole thinks ill enough of them (a little hostility takes
		# many casts seen; a village wholly against magic, the first)
		if regard_of_village(world, defs, where, e) > float(c.hostile.leave_regard):
			return
		if Expel.player_decides(world, defs, where, e):   # 0.96: the player heads it: theirs to say (a card)
			Expel.ask(world, defs, e, where, {"spell": spell, "lives": lives_there})
			return
		tell(world, defs, e, where, spell, by, lives_there, mine)
		return
	u["n"] = int(u.get("n", 0)) + 1
	if not u.has("out"):
		drive_out(world, defs, e, where, by)
	elif e.tier == 1:
		_set_on(world, defs, e, where)


## `e` is told to leave `where` (by `by`) for casting there: UNWELCOME (one living there given
## leave_days, a stranger banned). 0.96: split out of `on_cast` for the player's card (systems/expel.gd).
static func tell(world, defs, e, where: String, spell: String, by, lives_there: bool, mine: bool) -> void:
	var c := cfg(defs)
	var u := {"p": where, "n": 1, "t": world.time}
	if lives_there:
		u["until"] = world.time + int(c.hostile.leave_days) * Clock.DAY
	else:
		u["out"] = 1
		u["until"] = world.time + int(c.hostile.banished_days) * Clock.DAY
	e.ai[UNWELCOME] = u
	world.record("told_to_leave", [by.id if by != null else -1, e.id], {"place": where, "spell": spell, "lives": lives_there}, mine)


## What a village's grown people (not `e`) think of `e`, on average (0 with nobody else there).
static func regard_of_village(world, defs, place_id: String, e) -> float:
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	var sum := 0.0
	var n := 0
	for o in _people(world, place_id):
		if o == e or not Trouble._grown(world, defs, o):
			continue
		sum += Social.opinion(world, o.id, e.id)
		n += 1
	return sum / float(n) if n > 0 else 0.0


## `e` is driven out of `place_id` (by `by`): their home and bed there lost (a villager goes where
## they fit best with a bed, else wanders), and for `banished_days` the door shut and, found there
## by day, a fighter of the village sets on them.
static func drive_out(world, defs, e, place_id: String, by) -> void:
	var c := cfg(defs)
	var u: Dictionary = e.ai.get(UNWELCOME, {"p": place_id, "n": 1, "t": world.time})
	u["p"] = place_id
	u["out"] = 1
	u["until"] = world.time + int(c.hostile.banished_days) * Clock.DAY
	e.ai[UNWELCOME] = u
	var dd := {"place": place_id}
	if u.has("cov"):
		dd["cov"] = 1   # (0.84: for a covenant broken)
	if u.has("hd"):
		dd["hd"] = 1    # (0.96: sent away by the head)
	world.record("driven_out", [by.id if by != null else -1, e.id], dd, true)
	if Places.home_id(world, e) == place_id:
		if e.id == world.pc:
			for b in Social.bonds_of(world, e.id, "home"):
				Social.end(world, b, "driven_out")
			e.bed = null
			world._home_cache = {}
		else:
			var to := "" if Lazy.l("res://sim/systems/outlaws.gd").takes_road(world, defs, e, place_id) else refuge(world, defs, e, place_id)   # 1.5: or to the band camped near
			if to != "":
				Lazy.l("res://sim/systems/moving.gd").move(world, defs, e, to, "driven_out")
			else:
				Lazy.l("res://sim/systems/groups.gd").leave(world, e, place_id)
	if e.tier == 1:
		_set_on(world, defs, e, place_id)


## Where someone driven out goes: a village with a bed free and people living there, the one they
## fit best (Moving's provision breaking ties). "" if none.
static func refuge(world, defs, e, from: String) -> String:
	var Moving = Lazy.l("res://sim/systems/moving.gd")
	var best := ""
	var best_v := -INF
	var seen := {}
	for p in world.map.places:
		var pid := String(p.id)
		if pid == from or not world.place_ids.has(pid) or _people(world, pid).is_empty() or free_beds(world, defs, p.area) <= 0:
			continue
		if hostility(world, defs, pid) > 0.0 and not e.spells.is_empty():
			continue
		var v: float = fit_to(world, defs, e, pid) + 0.1 * float(Moving.provision(world, defs, pid, e, false, seen).score)
		if v > best_v:
			best_v = v
			best = pid
	return best


## Whether `e` is under a village's ban now (driven out, or a stranger told to go).
static func banned_from(world, e, place_id: String) -> bool:
	var u = e.ai.get(UNWELCOME)
	return u is Dictionary and u.has("out") and String(u.get("p", "")) == place_id and world.time < int(u.get("until", 0))


## Whether `attacker` sets on `target` as one of a village that has banned them (Combat: not an
## unprovoked attack).
static func driving_out(world, attacker, target) -> bool:
	var u = target.ai.get(UNWELCOME)
	if not u is Dictionary or not u.has("out"):
		return false
	return Places.home_id(world, attacker) == String(u.get("p", "")) and world.time < int(u.get("until", 0))


## A fighter of the village sets on someone it has banned, found there (in the bubble, awake, by
## day), once an hour at most.
static func _set_on(world, defs, e, place_id: String) -> void:
	if e.tier != 1 or e.pos == null or not e.alive or not e.combat.is_empty():
		return
	var area := Places.area(world, place_id)
	if area.size == Vector2i.ZERO or not area.grow(2).has_point(e.pos):
		return
	var u: Dictionary = e.ai.get(UNWELCOME, {})
	if world.time - int(u.get("set", -Clock.DAY)) < Clock.HOUR or not Lazy.l("res://sim/systems/unease.gd").sets_on(world, defs, place_id, u):   # 1.6: a stranger sent off for prying, by some villages only
		return
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	for q in Trouble.fighters(world, defs, place_id):
		var f = q[1]
		if f == e or f.id == world.pc or f.tier != 1 or f.pos == null or f.in_break or not f.combat.is_empty() \
				or (f.action != null and f.action.type == "sleep") or (Vector2(f.pos) - Vector2(e.pos)).length() > 25.0:
			continue
		u["set"] = world.time
		world.record("set_upon", [f.id, e.id], {"place": place_id}, true)
		Lazy.l("res://sim/systems/combat.gd").engage(world, defs, f, e)
		return


## Once a game hour (Sim.step): anyone a village has banned, found inside it by day, is set upon.
static func hour(world, defs) -> void:
	if cfg(defs).is_empty() or Clock.daylight(world.time, defs.config.calendar) <= 0.0:
		return
	for e in world.living_people():
		if e.tier != 1 or e.kind != "person":
			continue
		var u = e.ai.get(UNWELCOME)
		if u is Dictionary and u.has("out") and world.time < int(u.get("until", 0)):
			_set_on(world, defs, e, String(u.p))


## At the day's turn: one told to leave who still lives there is driven out; a ban runs out.
static func _unwelcome_day(world, defs) -> void:
	var Night = Lazy.l("res://sim/systems/night.gd")
	for e in world.living_people().duplicate():
		var u = e.ai.get(UNWELCOME)
		if not u is Dictionary or not Night.mine(e):
			continue
		var pid := String(u.get("p", ""))
		if world.time < int(u.get("until", 0)):
			continue
		if not u.has("out") and Places.home_id(world, e) == pid and (hostility(world, defs, pid) > 0.0 or u.has("cov") or u.has("hd")):   # (0.84: or a covenant broken too often; 0.96: or the head told them to go)
			drive_out(world, defs, e, pid, Lazy.l("res://sim/systems/expel.gd").teller(world, defs, pid, e))
		else:
			e.ai.erase(UNWELCOME)


# --- words --------------------------------------------------------------------------------------

## The themes named among a village's ways: strength SHOWN_FROM or more, strongest first, two at most.
static func top(world, defs, place_id: String, n := 2) -> Array:
	var st := strengths(world, defs, place_id)
	var rows := []
	for th in ids(defs):
		if float(st.get(th, 0.0)) >= SHOWN_FROM:
			rows.append([float(st[th]), th])
	rows.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and String(a[1]) < String(b[1])))
	return rows.slice(0, n).map(func(r): return r[1])


## "farmers and traders", or "" when no way of life stands out.
static func folk_words(world, defs, place_id: String) -> String:
	var t := top(world, defs, place_id)
	return Words.and_list(PackedStringArray(t.map(func(th): return String(theme(defs, th).folk))))


## A village's ways, a line: "Brackenford: farmers and traders."
static func words(world, defs, place_id: String) -> String:
	var nm := Places.label(world, place_id)
	if shares(world, place_id).is_empty():
		return ""
	nm = nm.substr(0, 1).to_upper() + nm.substr(1)
	var f := folk_words(world, defs, place_id)
	if f == "":
		return "%s: no one way of life above the rest." % nm
	return "%s: %s." % [nm, f]


## Why a village leans as it does: "Orrin, who heads it, is ambitious and steady and lives to grow
## rich in trade; most here lean to living off the land; its land is good meadow."
static func why_words(world, defs, place_id: String) -> String:
	var pe = _pe(world, place_id)
	if pe == null or shares(world, place_id).is_empty():
		return ""
	var bits := PackedStringArray()
	var lead = world.entities.get(int(pe.ai.get(LEAD, -1)))
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	if lead != null and lead.alive:
		var d := declared(world, place_id)
		var lw: String = "you" if lead.id == world.pc else String(lead.name)
		if d != "" and int(pe.ai.get(DECLARED, NONE).get("by", -1)) == lead.id:
			bits.append("%s, who head%s it, %s said it is for %s" % [lw, "" if lead.id == world.pc else "s", "have" if lead.id == world.pc else "has", String(theme(defs, d).ways)])
		else:
			var aim: Dictionary = lead.ai.get("aim", NONE)
			var goal := ""
			if not aim.is_empty() and defs.has("goals", String(aim.get("id", ""))):
				goal = String(defs.get_def("goals", String(aim.id)).label).to_lower()
			var you: bool = lead.id == world.pc
			var tw: String = Traits.words(defs, lead)   # 0.54.2: the player's are only those they have earned (systems/nature.gd)
			if tw != "":
				bits.append("%s, who head%s it, %s %s%s" % [lw, "" if you else "s", "are" if you else "is", tw, (" (living to %s)" % goal) if goal != "" else ""])
			elif goal != "":
				bits.append("%s, who head%s it, live%s to %s" % [lw, "" if you else "s", "" if you else "s", goal])
	var t := target(world, defs, place_id, _people(world, place_id))
	var best := ""
	var bv := 0.0
	for th in t.mean:
		if float(t.mean[th]) > bv:
			bv = float(t.mean[th])
			best = th
	if best != "":
		bits.append("most here lean to %s" % String(theme(defs, best).ways))
	var land: Dictionary = t.land
	var lbest := ""
	var lv := 0.05
	for th in land:
		if float(land[th]) > lv:
			lv = float(land[th])
			lbest = th
	if lbest != "":
		bits.append("its land is given to %s" % String(theme(defs, lbest).ways) if lbest != "anti_magic" else "magic's strain on its land has turned people against it")
	var cut := stripped(world, defs, place_id)
	if cut > 0:
		bits.append("they have grubbed out %d %s of the woods about it" % [cut, "stretch" if cut == 1 else "stretches"])
	if bits.is_empty():
		return ""
	var s := "; ".join(bits) + "."
	return s.substr(0, 1).to_upper() + s.substr(1)


## How `e` fits their village, a line ("" when neither way).
static func fit_words(world, defs, e) -> String:
	if not e.ai.has(FIT):
		return ""
	var f := fit_home(e)
	var nm := Places.label(world, Places.home_id(world, e))
	var you: bool = e.id == world.pc
	if f >= 0.3:
		return "%s %s %s's ways." % ["You" if you else String(e.name), "share" if you else "shares", nm]
	if f <= -0.3:
		return "%s at odds with %s's ways." % ["You are" if you else String(e.name) + " is", nm]
	return ""


## The `theme`'s label for the screen.
static func label(defs, th: String) -> String:
	return String(theme(defs, th).get("label", th))


# --- the land about home (playtest: "maybe people get belonging from their environment? If they are a nature-y kinda person in a chaos dwarf village their belonging will suffer?") ---

const ENV := "env"            # a place entity's ai: {woods, open, water, stone, cleared}, hundredths, the day's reading
const LAND_FIT := "land_fit"  # a person's ai: how well the land about home suits them, hundredths -100..100

## What the land about a village is, 0..1 each, read from what is there (`env` config): the
## share of woods (forest and thicket), open meadow (and fields), water within `land_radius` of
## its middle, each over its `full` share; stone (rubble from quarrying, stone paths, stone
## buildings and forges, `stone_building` each) over its `full`; and the woods cleared about it
## (Bent.stripped, over clearing.strip_full).
static func env_of(world, defs, pid: String) -> Dictionary:
	var c := cfg(defs)
	var ec: Dictionary = c.get("env", NONE)
	var out := {}
	var area := Places.base_area(world, pid)   # (0.72: land_of's own key)
	if ec.is_empty() or area.size == Vector2i.ZERO:
		return out
	land_of(world, defs, pid)   # (fills the tag shares' memo)
	var tags: Dictionary = _land_memo.get("%s|%s|%s" % [world.map.id, pid, area], NONE)
	var full: Dictionary = ec.full
	out["woods"] = clampf(float(tags.get("forest", 0.0)) / float(full.woods), 0.0, 1.0)
	var fields := 0
	var stone := 0.0
	var r := int(c.land_radius)
	var box := Rect2i(area.get_center() - Vector2i(r, r), Vector2i(2 * r + 1, 2 * r + 1))
	for s in Places.in_area(world, area.grow(8)):
		var d: Dictionary = defs.get_def("structures", String(s.type))
		if String(s.type) == "field":
			fields += 1
		var st := 0
		for i in d.get("build", NONE).get("inputs", []):
			if String(i.item) == "stone":
				st += int(i.qty)
		if st >= int(ec.stone_from) or "forge" in d.get("station_tags", []):
			stone += float(ec.stone_building)
	out["open"] = clampf(float(tags.get("meadow", 0.0)) / float(full.open) + float(ec.per_field) * float(fields), 0.0, 1.0)
	out["water"] = clampf(float(tags.get("water", 0.0)) / float(full.water), 0.0, 1.0)
	var home = world.entities.get(world.homestead)
	for w in (home.ai.get("worked", []) if home != null else []):
		var bits := String(w).split(",")
		if bits.size() == 3 and bits[2] == "rubble" and box.has_point(Vector2i(int(bits[0]), int(bits[1]))):
			stone += 1.0
	for i in world.paths:
		if String(world.paths[i]) == "stone_path" and box.has_point(Vector2i(int(i) % world.map.width, int(i) / world.map.width)):
			stone += 1.0
	out["stone"] = clampf(stone / float(full.stone), 0.0, 1.0)
	var cl: Dictionary = c.get("clearing", NONE)
	out["cleared"] = clampf(float(stripped(world, defs, pid)) / float(cl.get("strip_full", 30)), 0.0, 1.0) if not cl.is_empty() else 0.0
	return out


## The day's reading kept on the place (ai.env), as 0..1s.
static func env_kept(world, pid: String) -> Dictionary:
	var pe = _pe(world, pid)
	var d = pe.ai.get(ENV) if pe != null else null
	if not d is Dictionary:
		return NONE
	var out := {}
	for k in d:
		out[String(k)] = float(d[k]) / 100.0
	return out


## How well a land suits a view, -1..1, and each feature's part: {fit, parts: {feature: part}}.
## Each theme's `env` weights the features (centred on an ordinary country, `env.base`); a view
## leans to a theme by how far its share stands from an even one, and the fit is the leanings'
## weighted mean of what the land is to each theme.
static func env_fit_parts(defs, view_a: PackedFloat64Array, env: Dictionary) -> Dictionary:
	var c := cfg(defs)
	var ec: Dictionary = c.get("env", NONE)
	if ec.is_empty() or env.is_empty() or view_a.is_empty():
		return {"fit": 0.0, "parts": {}}
	var tids := ids(defs)
	var n := float(tids.size())
	var base: Dictionary = ec.base
	var parts := {}
	var sum_l := 0.0
	var fit := 0.0
	for i in tids.size():
		var lean: float = (view_a[i] - 1.0 / n) * n
		var ew: Dictionary = _tdefs[tids[i]].get("env", NONE)
		sum_l += absf(lean)
		for f in ew:
			var p: float = lean * float(ew[f]) * (float(env.get(f, 0.0)) - float(base.get(f, 0.0)))
			parts[f] = float(parts.get(f, 0.0)) + p
			fit += p
	if sum_l <= 0.0:
		return {"fit": 0.0, "parts": {}}
	for f in parts:
		parts[f] = float(parts[f]) / sum_l
	return {"fit": clampf(fit / sum_l, -1.0, 1.0), "parts": parts}


## The land fit kept from the day's turn (ai.land_fit), -1..1.
static func land_fit(e) -> float:
	return float(e.ai.get(LAND_FIT, 0)) / 100.0


## Words for the Belonging sheet: why the land about home suits them or doesn't ("" if neither).
static func land_words(world, defs, e) -> String:
	if not e.ai.has(LAND_FIT):
		return ""
	var h := Places.home_id(world, e)
	var env := env_kept(world, h)
	var v := view_of(world, defs, e)
	if env.is_empty() or v.is_empty():
		return ""
	var fp := env_fit_parts(defs, _arr(defs, v), env)
	var f := float(fp.fit)
	if absf(f) < 0.15:
		return ""
	var worst := ""
	var wv := 0.0
	for k in fp.parts:
		var p := float(fp.parts[k])
		if (f < 0.0 and p < wv) or (f > 0.0 and p > wv):
			wv = p
			worst = k
	var nm := Places.label(world, h)
	var high: bool = float(env.get(worst, 0.0)) > float(cfg(defs).env.base.get(worst, 0.0))
	if f < 0.0:
		match worst:
			"woods":
				return ("Too deep in the woods at %s." if high else ("The woods about %s are gone." if float(env.get("cleared", 0.0)) > 0.0 else "No woods about %s.")) % nm
			"cleared":
				return "The woods about %s have been grubbed out." % nm
			"stone":
				return "Too much stone and smoke at %s." % nm
			"open":
				return ("Too much open ground about %s." if high else "No open fields about %s.") % nm
			"water":
				return "No water near %s." % nm
		return "The land about %s doesn't suit them." % nm
	match worst:
		"woods":
			return "The woods about %s." % nm
		"cleared":
			return "The cleared ground about %s." % nm
		"stone":
			return "The stone and the forges of %s." % nm
		"open":
			return "The open fields about %s." % nm
		"water":
			return "The water about %s." % nm
	return "The land about %s suits them." % nm


# --- grumbles and contentments (playtest: "'dissatisfied with lack of trees' or 'too many trees!' ... 'don't like stone buildings' 'where are all the stone buildings?'"; "the inverse too") ---

const SAY := "say"     # a person's ai: {g, gn, gs, c, cn, cs}: their grumble and contentment keys, belonging points, the day first said
const SAID := "said"   # a place entity's ai: {g: {key: n}, c: {key: n}, push: {theme: thousandths}}

## Each part of someone's belonging from the two terms, in belonging points: [[key, points]] (keys
## "v:<theme>:<more|less>" for the shared view, "l:<feature>:<more|less|love_more|love_less>" for
## the land; points below 0 a shortfall, above a surplus). `bent_a` the village's bent as an array.
static func belonging_parts(defs, view_a: PackedFloat64Array, bent_a: PackedFloat64Array, env: Dictionary) -> Array:
	var c := cfg(defs)
	var out := []
	if c.is_empty() or view_a.is_empty():
		return out
	_tables(defs)
	var bel: Dictionary = defs.get_def("needs", "belonging").get("change", NONE) if defs.has("needs", "belonging") else NONE
	var pv := float(bel.get("per_shared_view", 0.0))
	var pl := float(bel.get("per_shared_land", 0.0))
	var tids := ids(defs)
	var n := tids.size()
	var even := 1.0 / float(n)
	if not bent_a.is_empty() and pv > 0.0:
		var desire := PackedFloat64Array()
		desire.resize(n)
		var na := 0.0
		var nb := 0.0
		for i in n:
			desire[i] = view_a[i] - even
			na += (view_a[i] - even) * (view_a[i] - even)
			nb += (bent_a[i] - even) * (bent_a[i] - even)
		for r in _opp_rows:
			desire[r[1]] -= float(r[2]) * (view_a[r[0]] - even)
		var den := maxf(sqrt(na), float(c.distinct_person)) * maxf(sqrt(nb), float(c.distinct_village))
		for j in n:
			var y: float = bent_a[j] - even
			var p: float = pv * y * desire[j] / den
			if absf(p) < 0.01:
				continue
			var dir := ("more" if desire[j] > 0.0 else "less") if p < 0.0 else ("more" if y > 0.0 else "less")
			out.append(["v:%s:%s" % [tids[j], dir], p])
	if not env.is_empty() and pl > 0.0:
		var fp := env_fit_parts(defs, view_a, env)
		var base: Dictionary = c.env.base
		for f in fp.parts:
			var p: float = pl * float(fp.parts[f])
			if absf(p) < 0.01:
				continue
			var d: float = float(env.get(f, 0.0)) - float(base.get(f, 0.0))
			var dir := ("more" if d < 0.0 else "less") if p < 0.0 else ("love_more" if d > 0.0 else "love_less")
			out.append(["l:%s:%s" % [f, dir], p])
	return out


## Their grumble and contentment from the parts: {g: [key, points], c: [key, points]} (either may be missing).
static func sayings_from(defs, parts: Array) -> Dictionary:
	var sc: Dictionary = cfg(defs).get("sayings", NONE)
	var out := {}
	if sc.is_empty():
		return out
	var lo := 0.0
	var hi := 0.0
	for r in parts:
		var p := float(r[1])
		if p < lo:
			lo = p
			out["g"] = r
		if p > hi:
			hi = p
			out["c"] = r
	if out.has("g") and -lo < float(sc.from):
		out.erase("g")
	if out.has("c") and hi < float(sc.content_from):
		out.erase("c")
	return out


## A saying's words: `form` 0 one says it ("misses the trees"), 1 several ("miss the trees"), 2 its
## folk say it, for news ("say the woods are going"). `kind` "g" or "c".
static func said_words(defs, kind: String, key: String, form := 0) -> String:
	var bits := key.split(":")
	if bits.size() != 3:
		return ""
	var words: Array = []
	if bits[0] == "v":
		words = theme(defs, bits[1]).get("grumble" if kind == "g" else "content", NONE).get(bits[2], [])
	else:
		words = cfg(defs).get("env", NONE).get("words", NONE).get(bits[1], NONE).get(bits[2], [])
	return String(words[form]) if words.size() > form else ""


## The theme a saying calls the village's work toward (+) or away from (-): {theme: sign}.
static func _calls_for(defs, kind: String, key: String) -> Dictionary:
	var bits := key.split(":")
	if bits.size() != 3:
		return {}
	var keep := 1.0 if kind == "g" else 0.5   # (content: keep what is; a grumble: change it)
	if bits[0] == "v":
		return {bits[1]: keep if bits[2] == "more" else -keep}
	var w: Dictionary = cfg(defs).get("env", NONE).get("words", NONE).get(bits[1], NONE)
	var more := String(w.get("theme_more", ""))
	var less := String(w.get("theme_less", ""))
	var up: bool = bits[2] == "more" or bits[2] == "love_more"
	var out := {}
	if up and more != "":
		out[more] = keep
	elif not up:
		if less != "":
			out[less] = keep
		elif more != "":
			out[more] = -keep
	return out


## The day's turn for sayings (from `day`, with its arrays): each person's grumble and contentment,
## each village's tally of them and where they push its work, and grumbles the player's own work
## eased.
static func _say_day(world, defs, va: Dictionary, ba: Dictionary, weekly := false, due := {}) -> void:
	var sc: Dictionary = cfg(defs).get("sayings", NONE)
	if sc.is_empty():
		return
	var today := Clock.day(world.time)
	var acts := _pc_acts(world, defs, maxi(1, int(due.values().max()) if not due.is_empty() else 1))
	var Night = Lazy.l("res://sim/systems/night.gd")
	for place in world.map.places:
		var pid := String(place.id)
		if not Night.mine_place(pid) or (weekly and not due.has(pid)):
			continue
		var pe = _pe(world, pid)
		if pe == null:
			continue
		var people := _people(world, pid)
		if people.is_empty():
			pe.ai.erase(SAID)
			continue
		var env := env_kept(world, pid)
		var tally := {"g": {}, "c": {}}
		var push := {}
		for e in people:
			if not va.has(e.id) or not ba.has(pid):
				e.ai.erase(SAY)
				continue
			var was: Dictionary = e.ai.get(SAY, NONE)
			var s := sayings_from(defs, belonging_parts(defs, va[e.id], ba[pid], env))
			var now := {}
			var stand := clampf(1.0 + regard_of_village(world, defs, pid, e) / 50.0, 0.3, 2.0)
			for kind in ["g", "c"]:
				if not s.has(kind):
					continue
				var key := String(s[kind][0])
				var pts := absf(float(s[kind][1]))
				now[kind] = key
				now[kind + "n"] = roundi(pts)
				now[kind + "s"] = int(was.get(kind + "s", today)) if String(was.get(kind, "")) == key else today
				tally[kind][key] = int(tally[kind].get(key, 0)) + 1
				var calls := _calls_for(defs, kind, key)
				for th in calls:
					push[th] = float(push.get(th, 0.0)) + float(calls[th]) * stand * pts
			# the player's own work eased a grumble (it is gone, or a good deal less)
			var old_g := String(was.get("g", ""))
			if old_g != "" and (String(now.get("g", "")) != old_g or int(now.get("gn", 0)) <= int(was.get("gn", 0)) - 3) and _answered_by(defs, old_g, acts.get(pid, [])):
				var pc = world.pc_entity()
				if pc != null and pc != e:
					Social.shift(world, e.id, pc.id, float(sc.eased))
					for o in people:
						if o != e and o != pc:
							Social.shift(world, o.id, pc.id, float(sc.eased_household) / float(maxi(1, people.size() - 1)) * 2.0)
					world.record("grumble_eased", [e.id, pc.id], {"place": pid, "key": old_g}, true)
			if now.is_empty():
				e.ai.erase(SAY)
			else:
				e.ai[SAY] = now
		var pk := {}
		var full: float = 40.0 * float(people.size())
		for th in push:
			var v := roundi(1000.0 * clampf(float(push[th]) / full, -1.0, 1.0))
			if v != 0:
				pk[th] = v
		pe.ai[SAID] = {"g": tally.g, "c": tally.c, "push": pk}
	_rev += 1


## What the player did in the last `days`, by place: [["built"|"dismantled"|"made", type or process]].
static func _pc_acts(world, defs, days := 1) -> Dictionary:
	var out := {}
	var pc = world.pc_entity()
	if pc == null:
		return out
	var since: int = world.time - days * Clock.DAY
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	var i: int = world.events.size() - 1
	while i >= 0 and int(world.events[i].t) > since:
		var ev: Dictionary = world.events[i]
		i -= 1
		if ev.who.is_empty() or int(ev.who[0]) != pc.id or not String(ev.kind) in ["built", "dismantled", "made"]:
			continue
		var at := ""
		var what := ""
		match String(ev.kind):
			"built":
				var s = null
				for x in world.structures:
					if int(x.id) == int(ev.data.get("structure", -1)):
						s = x
						break
				at = Strain.place_at(world, defs, Vector2i(s.pos[0], s.pos[1])) if s != null else Places.home_id(world, pc)
				what = String(ev.data.get("type", ""))
			"dismantled":
				at = Strain.place_at(world, defs, pc.pos) if pc.pos != null else ""
				what = String(ev.data.get("type", ""))
			"made":
				at = Strain.place_at(world, defs, pc.pos) if pc.pos != null else ""
				what = String(ev.data.get("process", ""))
		if at == "":
			continue
		if not out.has(at):
			out[at] = []
		out[at].append([String(ev.kind), what])
	return out


## Whether one of the player's acts answers a grumble: built what it wanted more of, took down what
## it wanted less of, felled or grubbed out the woods it wanted fewer of, dug the field it wanted.
static func _answered_by(defs, key: String, acts: Array) -> bool:
	var bits := key.split(":")
	if bits.size() != 3 or acts.is_empty():
		return false
	var cl: Dictionary = cfg(defs).get("clearing", NONE)
	var ec: Dictionary = cfg(defs).get("env", NONE)
	for a in acts:
		var kind := String(a[0])
		var what := String(a[1])
		var stone := false
		if defs.has("structures", what):
			for inp in defs.get_def("structures", what).get("build", NONE).get("inputs", []):
				if String(inp.item) == "stone" and int(inp.qty) >= int(ec.get("stone_from", 10)):
					stone = true
		if bits[0] == "v":
			var listed: bool = what in theme(defs, bits[1]).get("buildings", [])
			if (kind == "built" and bits[2] == "more" and listed) or (kind == "dismantled" and bits[2] == "less" and listed):
				return true
		elif bits[1] == "stone":
			if (kind == "built" and bits[2] == "more" and stone) or (kind == "dismantled" and bits[2] == "less" and stone):
				return true
		elif bits[1] in ["woods", "cleared"]:
			var clearing: bool = kind == "made" and what in [String(cl.get("process", "")), String(cl.get("fell", ""))]
			if clearing and ((bits[1] == "woods" and bits[2] == "less") or (bits[1] == "cleared" and bits[2] == "more")):
				return true
		elif bits[1] == "open":
			if kind == "built" and bits[2] == "more" and what == "field":
				return true
	return false


## Where a village's sayings push its work, {theme: -1..1} (pushes of its people, by standing).
static func push_of(world, place_id: String) -> Dictionary:
	var pe = _pe(world, place_id)
	var s = pe.ai.get(SAID) if pe != null else null
	if not s is Dictionary:
		return NONE
	var out := {}
	for th in s.get("push", NONE):
		out[String(th)] = float(s.push[th]) / 1000.0
	return out


## Strengths with what its people say pushing them (building wants, what is against its ways,
## clearing): strength + sayings.push x push, 0..MOST.
static func pushed(world, defs, place_id: String) -> Dictionary:
	var st := strengths(world, defs, place_id)
	var sc: Dictionary = cfg(defs).get("sayings", NONE)
	var p := push_of(world, place_id)
	if st.is_empty() or sc.is_empty() or p.is_empty():
		return st
	var key := "p|%d|%d|%s" % [world.get_instance_id(), _rev, place_id]
	var got = _memo.get(key)
	if got == null:
		got = {}
		for th in st:
			got[th] = clampf(float(st[th]) + float(sc.push) * float(p.get(th, 0.0)), 0.0, MOST)
		_remember(key, got)
	return got


## A grumble's weight in the wish to leave a day: `unanswered` x its points over per_shared_view x
## how long it has gone unanswered (to `unanswered_days`).
static func grumble_press(world, defs, e) -> float:
	var sc: Dictionary = cfg(defs).get("sayings", NONE)
	var s: Dictionary = e.ai.get(SAY, NONE)
	if sc.is_empty() or not s.has("g"):
		return 0.0
	var days := float(Clock.day(world.time) - int(s.get("gs", Clock.day(world.time))))
	return float(sc.unanswered) * float(s.get("gn", 0)) / 40.0 * clampf(days / float(sc.unanswered_days), 0.0, 1.0)


## What a contentment holds them by (Exodus, as ties): `hold` x its points over per_shared_view.
static func content_hold(defs, e) -> float:
	var sc: Dictionary = cfg(defs).get("sayings", NONE)
	var s: Dictionary = e.ai.get(SAY, NONE)
	if sc.is_empty() or not s.has("c"):
		return 0.0
	return float(sc.hold) * clampf(float(s.get("cn", 0)) / 40.0, 0.0, 1.0)


## How far a place would answer `e`'s grumble against their home, 0..1 (Exodus' destination).
static func answers(world, defs, e, place_id: String) -> float:
	var s: Dictionary = e.ai.get(SAY, NONE)
	var key := String(s.get("g", ""))
	var bits := key.split(":")
	if bits.size() != 3:
		return 0.0
	var home := Places.home_id(world, e)
	if bits[0] == "v":
		var d := strength(world, defs, place_id, bits[1]) - strength(world, defs, home, bits[1])
		return clampf(d if bits[2] == "more" else -d, 0.0, 1.0)
	var a := float(env_kept(world, place_id).get(bits[1], 0.0))
	var b := float(env_kept(world, home).get(bits[1], 0.0))
	return clampf((a - b) if bits[2] == "more" else (b - a), 0.0, 1.0)


## How much a village's folk are content with what `e` likes, 0..1 (Moving's pull): the share of
## its people whose contentment is something `e`'s own view would want too.
static func appeal(world, defs, e, place_id: String) -> float:
	var pe = _pe(world, place_id)
	var said = pe.ai.get(SAID) if pe != null else null
	if not said is Dictionary or said.get("c", NONE).is_empty():
		return 0.0
	var v := view_of(world, defs, e)
	if v.is_empty():
		return 0.0
	var mine := {}
	var ba := _arr(defs, shares(world, place_id)) if not shares(world, place_id).is_empty() else PackedFloat64Array()
	for r in belonging_parts(defs, _arr(defs, v), ba, env_kept(world, place_id)):
		if float(r[1]) > 0.0:
			mine[String(r[0])] = true
	var n := 0
	var tot := 0
	for k in said.c:
		tot += int(said.c[k])
		if mine.has(String(k)):
			n += int(said.c[k])
	var people := _people(world, place_id).size()
	return clampf(float(n) / float(maxi(1, people)), 0.0, 1.0) if tot > 0 else 0.0


## A village's most-said grumble and contentment: {g: key, gn: how many, c: key, cn}.
static func main_sayings(world, place_id: String) -> Dictionary:
	var pe = _pe(world, place_id)
	var said = pe.ai.get(SAID) if pe != null else null
	var out := {}
	if not said is Dictionary:
		return out
	for kind in ["g", "c"]:
		var best := ""
		var bn := 0
		var keys: Array = said.get(kind, NONE).keys()
		keys.sort()
		for k in keys:
			if int(said[kind][k]) > bn:
				bn = int(said[kind][k])
				best = String(k)
		if best != "":
			out[kind] = best
			out[kind + "n"] = bn
	return out


## For the chore board: [[kind, line]] grouped by what is said ("Bree: misses the trees", "Bree and
## Hale: miss the trees", "3 miss the trees (Bree, Hale, Tamsin)"), grumbles first, most said first.
static func said_lines(world, defs, place_id: String) -> Array:
	var Hollow = Lazy.l("res://sim/systems/hollow.gd")
	var groups := {}   # "kind|key" -> [names]
	for e in _people(world, place_id):
		var s: Dictionary = e.ai.get(SAY, NONE)
		for kind in ["g", "c"]:
			if s.has(kind):
				var k := "%s|%s" % [kind, s[kind]]
				if not groups.has(k):
					groups[k] = []
				groups[k].append("you" if e.id == world.pc else String(e.name))
		var hs: Array = Hollow.saying(world, defs, e)   # 0.86: the land gone grey about home: sick, or only resting
		if not hs.is_empty():
			var hk := "%s|~" % hs[0]
			if not groups.has(hk):
				groups[hk] = []
			groups[hk].append("you" if e.id == world.pc else String(e.name))
	var rows := []
	for k in groups:
		rows.append([0 if String(k).begins_with("g") else 1, -(groups[k] as Array).size(), k])
	rows.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and (a[1] < b[1] or (a[1] == b[1] and String(a[2]) < String(b[2])))))
	var out := []
	for r in rows:
		var kind := String(r[2]).get_slice("|", 0)
		var key := String(r[2]).substr(2)
		var names: Array = groups[r[2]]
		var line := ""
		var sw := func(form: int) -> String: return Hollow.say_words(kind, form == 1) if key == "~" else said_words(defs, kind, key, form)
		if names.size() == 1:
			line = "%s: %s" % [_cap1(names[0]), sw.call(1 if names[0] == "you" else 0)]
		elif names.size() == 2:
			line = "%s and %s: %s" % [_cap1(names[0]), names[1], sw.call(1)]
		else:
			line = "%d %s (%s)" % [names.size(), sw.call(1), ", ".join(PackedStringArray(names))]
		out.append([kind, line])
	return out


static func _cap1(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


## Someone's sayings, for the Talk sheet: [[kind, words]].
static func said_by(world, defs, e) -> Array:
	var s: Dictionary = e.ai.get(SAY, NONE)
	var out := []
	for kind in ["g", "c"]:
		if s.has(kind):
			out.append([kind, said_words(defs, kind, String(s[kind]), 1 if e.id == world.pc else 0)])
	var hs: Array = Lazy.l("res://sim/systems/hollow.gd").saying(world, defs, e, e.id == world.pc)   # 0.86: of the land gone grey about home
	if not hs.is_empty():
		out.append(hs)
	return out
