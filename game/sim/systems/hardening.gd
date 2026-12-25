extends RefCounted
## Hardening (design 4.3; Slice 6). A body gets used to what it lives with: a day spent in a
## need's first stage, and no worse, lowers how fast that need runs down (a lasting
## `modifiers` entry `{need, rate_mult, source: "hardening"}`, which Needs.rate_mult already
## applies) by `hardening.per_day`, down to `hardening.floor`; a day with the need fully met
## lets it fade back by `hardening.fade_per_day`. Magic's learn costs are separate entries on
## the same list, so the two multiply. Once a game day, both tiers (Sim.step's day change
## and Chronicle.day).

const Lazy := preload("res://sim/core/lazy.gd")   # 0.55
const SOURCE := "hardening"
const HARD_HOURS := 2.0   # 0.55: hours a day in a need's stage that harden it


static func day(world, defs) -> void:
	var cfg: Dictionary = defs.config.hardening
	var hardy := _hardy(defs)
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own only)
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
static func words(defs, e, need: String) -> String:
	var m := mult(e, need)
	if m >= 1.0:
		return ""
	var d: Dictionary = defs.get_def("needs", need)
	return "Hardened to it: %s runs down %d%% slower than it would." % [String(d.label).to_lower(), roundi((1.0 - m) * 100.0)]
