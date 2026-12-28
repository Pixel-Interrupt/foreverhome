extends RefCounted
## Hardening (design 4.3; Slice 6). A body gets used to what it lives with: a day spent in a
## need's first stage, and no worse, lowers how fast that need runs down (a lasting
## `modifiers` entry `{need, rate_mult, source: "hardening"}`, which Needs.rate_mult already
## applies) by `hardening.per_day`, down to `hardening.floor`; a day with the need fully met
## lets it fade back by `hardening.fade_per_day`. Magic's learn costs are separate entries on
## the same list, so the two multiply. Once a game day, both tiers (Sim.step's day change
## and Chronicle.day).
##
## 1.3 (belonging_hardens; the designer: "yeah let belonging harden over time"): belonging settles
## toward a target, so a rate multiplier does nothing for it; it hardens its own way. Each day the
## company someone has would leave them Lonely or worse (Needs.company_goal at or below the first
## stage's top), a day is added to `ai.bel_hard` (whole days, to `hardening.belonging.full_days`);
## each day it would not, `fade_per_day` are taken off. Those days hold a floor under belonging
## (Needs.belonging_goal): from 0 straight up to just above Lonely (`above`) at `full_days`, so a
## hermit comes to feel only a little lonely after a season or two, and life among people undoes it.
## The same for everyone, the player and villagers, live and in a skip (wherever Hardening.day runs). The day
## step works belonging out every Needs.SLOW_EVERY days, each person on their own day (Needs.tick),
## and so does this: on that day, that many days at once.
## 1.3 (solitary_trait; the designer: "maybe make it a trait? could be interesting"): a trait with a
## `belonging` block (solitary) hardens `harden` times as fast, never sits below `start_days`, and
## pays for company: each day more than `crowd_housemates` under their roof, or more than
## `crowd_chats` chats lately (Social.talk_lately), wear `crowd_mood` a point on their mood (a
## "crowded" moodlet, at most `crowd_most`). Driven by: belonging, the need loop itself (a floor
## under the need: villagers seek company only once lonely, so a hardened hermit seeks it less).
## Over-optimised: a hermit trades the help, lessons, news, and safety of company for quiet.
## Ties and cost: one company_goal a person a day (each SLOW_EVERY days in a skip), two whole
## numbers on `ai`, and the trait's block read from a table fixed by the data. No format change: old
## saves have no `bel_hard`, so nobody starts hardened.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.55
const Clock := preload("res://sim/core/clock.gd")
const SOURCE := "hardening"
const HARD_HOURS := 2.0   # 0.55: hours a day in a need's stage that harden it
const NONE := {}
const BEL := "bel_hard"        # 1.3: on `ai`, whole days of loneliness got used to (0..full_days)
const CROWD_WHY := "crowded"   # 1.3: the moodlet a crowded day leaves the solitary
const CROWD_HOURS := 26.0      # (it lasts to the next day's turn, which renews it)


static func day(world, defs) -> void:
	var cfg: Dictionary = defs.config.hardening
	var hardy := _hardy(defs)
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own only)
	var bc := bel_cfg(defs)   # 1.3 (belonging_hardens)
	var bn: Array = [] if bc.is_empty() else _bel_need(defs)
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.kind != "person" or not e.alive or not Night.mine(e):
			continue
		# 0.55 (playtest: "it should be possible to get hardened against chilled. winter vikings"):
		# judged on the day's time in a stage of the need (Needs.tick's `ai.hard`, whole seconds),
		# not the level at the day's turn: a cold day outdoors hardens to the cold even if the
		# night is spent warm by the hearth. HARD_HOURS or more in it: harder; none: it fades.
		if not e.modifiers.is_empty() or e.ai.has("spent_back"):
			Lazy.l("res://sim/systems/magic.gd").wear_off(world, e)   # 0.94: a failed experiment's price wears off (its attribute point comes back)
		var hd: Dictionary = e.ai.get("hard", {})
		for h in hardy:
			var need: String = h[0]
			var secs: int = int(hd.get(need, 0))
			if secs >= int(HARD_HOURS * 3600.0):
				_shift(e, need, -float(cfg.per_day), float(cfg.floor))
			elif secs == 0 and not e.modifiers.is_empty():   # (fading: nothing to fade without a modifier)
				_shift(e, need, float(cfg.fade_per_day), float(cfg.floor))
		e.ai.erase("hard")
		if not bn.is_empty():
			_belong_day(world, defs, e, bc, bn)


## 0.46 (speed): the needs that harden, [id, first stage's level, second's or null], in id
## order: fixed by the data (asked of it for everyone every day).
static var _hardy_defs = null
static var _hardy_cache := []

static func _hardy(defs) -> Array:
	if _hardy_defs != defs:
		_hardy_cache = []
		for need in defs.ids("needs"):
			var d: Dictionary = defs.get_def("needs", need)
			if not d.change.driver in ["constant", "awake", "exposure"]:
				continue
			var stages: Array = d.stages
			if stages.is_empty():
				continue
			_hardy_cache.append([need, float(stages[0].at_or_below), float(stages[1].at_or_below) if stages.size() >= 2 else null])
		_hardy_defs = defs
	return _hardy_cache


## The hardening multiplier on a need (1 when none).
static func mult(e, need: String) -> float:
	for mod in e.modifiers:
		if mod.get("source", "") == SOURCE and mod.get("need", "") == need:
			return float(mod.rate_mult)
	return 1.0


static func _shift(e, need: String, by: float, floor: float) -> void:
	for mod in e.modifiers:
		if mod.get("source", "") == SOURCE and mod.get("need", "") == need:
			mod["rate_mult"] = clampf(float(mod.rate_mult) + by, floor, 1.0)
			if float(mod.rate_mult) >= 1.0:
				e.modifiers.erase(mod)
			return
	if by < 0.0:
		e.modifiers.append({"need": need, "rate_mult": clampf(1.0 + by, floor, 1.0), "source": SOURCE})


## "Hardened: needs 20% less warmth" for the need sheet, or "".
## 1.3: belonging's own hardening says so in its own words.
static func words(defs, e, need: String) -> String:
	if not bel_cfg(defs).is_empty() and not _bel_need(defs).is_empty() and need == String(_bel_need(defs)[0]):
		return "Used to your own company: being alone weighs on you less." if bel_floor(defs, e) > 0.0 else ""
	var m := mult(e, need)
	if m >= 1.0:
		return ""
	var d: Dictionary = defs.get_def("needs", need)
	return "Hardened to it: %s runs down %d%% slower than it would." % [String(d.label).to_lower(), roundi((1.0 - m) * 100.0)]


# --- belonging (1.3: belonging_hardens, solitary_trait) ---------------------------------------

static func bel_cfg(defs) -> Dictionary:
	return defs.config.hardening.get("belonging", NONE)


## The need that comes from company (driver from_bonds), its first stage's top (Lonely's), and its
## change block: [id, level, change], or [] if there is none. Fixed by the data.
static var _bel_defs = null
static var _bel_cache := []

static func _bel_need(defs) -> Array:
	if _bel_defs != defs:
		_bel_cache = []
		for need in defs.ids("needs"):
			var d: Dictionary = defs.get_def("needs", need)
			if String(d.change.driver) == "from_bonds" and not d.stages.is_empty():
				_bel_cache = [need, float(d.stages[0].at_or_below), d.change]
				break
		_bel_defs = defs
	return _bel_cache


## The traits with a `belonging` block, id -> block. Fixed by the data.
static var _bt_defs = null
static var _bt_cache := {}

static func _bel_traits(defs) -> Dictionary:
	if _bt_defs != defs:
		_bt_cache = {}
		for t in defs.config.get("traits", []):
			if t.has("belonging"):
				_bt_cache[String(t.id)] = t.belonging
		_bt_defs = defs
	return _bt_cache


## The `belonging` block of a trait `e` has (solitary's), or {}.
static func trait_block(defs, e) -> Dictionary:
	var bt := _bel_traits(defs)
	if bt.is_empty() or e.kind != "person":
		return NONE
	for t in Lazy.l("res://sim/systems/traits.gd").of(defs, e):
		if bt.has(t):
			return bt[t]
	return NONE


## The days of loneliness `e` is used to: their own, and never fewer than a trait's start.
static func bel_days(defs, e) -> int:
	var days := int(e.ai.get(BEL, 0))
	var tb := trait_block(defs, e)
	return maxi(days, int(tb.get("start_days", 0))) if not tb.is_empty() else days


## The floor hardening holds belonging at: 0, rising straight to just above Lonely at full_days.
static func bel_floor(defs, e) -> float:
	var bc := bel_cfg(defs)
	if bc.is_empty():
		return 0.0
	var days := bel_days(defs, e)
	if days <= 0:
		return 0.0
	var bn := _bel_need(defs)
	if bn.is_empty():
		return 0.0
	return (float(bn[1]) + float(bc.above)) * minf(1.0, float(days) / maxf(1.0, float(bc.full_days)))


## A day's turn for `e`: harder for a lonely day, softer for one among people; the solitary's
## crowded day.
static func _belong_day(world, defs, e, bc: Dictionary, bn: Array) -> void:
	if e.kind != "person" or e.ai.has("undead"):
		return
	var tb := trait_block(defs, e)
	if not tb.is_empty() and float(tb.get("crowd_mood", 0.0)) > 0.0:
		_crowd(world, defs, e, tb)
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var days := 1
	if world.skipping:   # (the day step: on their own day, SLOW_EVERY days at once, as Needs.tick)
		if (Clock.day(world.time) + int(e.id)) % Needs.SLOW_EVERY != 0:
			return
		days = Needs.SLOW_EVERY
	var full := int(bc.full_days)
	var had := int(e.ai.get(BEL, 0))
	var now := had
	if Needs.company_goal(world, defs, e, String(bn[0]), bn[2]) <= float(bn[1]):
		var from := maxi(had, int(tb.get("start_days", 0)))
		now = mini(full, from + roundi(float(days) * float(tb.get("harden", 1.0))))
		if e.id == world.pc:
			Lazy.l("res://sim/systems/nature.gd").add(world, defs, e, "lonely_day", float(days), days)
	else:
		now = maxi(0, had - days * int(bc.fade_per_day))
	if now <= 0:
		e.ai.erase(BEL)
	elif now != had:
		e.ai[BEL] = now


## The solitary's cost in company: more under their roof than a few, or more chats lately than a
## few, wears on their mood for the day (a whole number, at most crowd_most).
static func _crowd(world, defs, e, tb: Dictionary) -> void:
	var n: int = Lazy.l("res://sim/systems/needs.gd").housemates(world, e)
	var t: float = Lazy.l("res://sim/systems/social.gd").talk_lately(world, e)
	var over := maxf(0.0, float(n - int(tb.get("crowd_housemates", 3)))) + maxf(0.0, t - float(tb.get("crowd_chats", 4.0)))
	var wear := mini(int(tb.get("crowd_most", 4)), roundi(over * float(tb.crowd_mood)))
	if wear > 0:
		Lazy.l("res://sim/systems/social.gd").add_moodlet(world, e, -float(wear), CROWD_HOURS, CROWD_WHY)
