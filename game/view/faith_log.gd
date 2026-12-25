extends RefCounted
## 0.97 (the designer: "Sometimes I wake up in the morning and my favour is down from 100 to like 30.
## I can't tell why. Would be nice to have a log of that somewhere, maybe under a religion log in the
## main menu"): every change to the player's favour, read from the event log as it stands (nothing
## new is saved). What moves favour (systems/gods.gd): an offering by hand (its `add`), a prayer or a
## day of worship kept (`per_prayer`), an answered prayer (it costs `answer_cost`), a taboo broken
## (`taboo_favour`), a shrine you took down or burned (Gods.WRONG_FAVOUR), turning to another god
## (back to nothing); and the night's fade, `fade` of what is held, which leaves no event.
##
## Ties and cost: the gods' own events and config, the Faith sheet, the bell and the woke toast; one
## pass over the event log when the sheet opens or the player wakes, nothing a minute.

const Gods := preload("res://sim/systems/gods.gd")
const Clock := preload("res://sim/core/clock.gd")
const Palette := preload("res://view/palette.gd")
const Words := preload("res://sim/core/words.gd")

const KINDS := ["offering", "prayed", "worshipped", "prayer_answered", "taboo_broken", "shrine_wronged", "turned_to"]


## One entry for a faith event of the player's: {t, d: the change to favour (null: set to nothing),
## text, colour}; {} for an event that isn't a change to their favour.
static func entry(world, defs, pc, ev: Dictionary) -> Dictionary:
	var k := String(ev.kind)
	if not k in KINDS or not (ev.get("who", []) as Array).has(pc.id):
		return {}
	var c: Dictionary = Gods.cfg(defs)
	var data: Dictionary = ev.get("data", {})
	var g := String(data.get("g", ""))
	var gn: String = Gods.name_of(defs, g) if g != "" else "your god"
	match k:
		"offering":
			var item := String(defs.get_def("items", String(data.get("item", ""))).get("label", String(data.get("item", "")))).to_lower()
			return {"t": int(ev.t), "d": int(data.get("add", 0)), "text": "An offering of %s to %s" % [item, gn], "colour": Palette.GOOD}
		"prayed":
			return {"t": int(ev.t), "d": int(c.get("per_prayer", 0)), "text": "You prayed", "colour": Palette.GOOD}
		"worshipped":
			if int(ev.who[0]) != pc.id and not (ev.who as Array).has(pc.id):
				return {}
			return {"t": int(ev.t), "d": int(c.get("per_prayer", 0)), "text": "A day of worship kept", "colour": Palette.GOOD}
		"prayer_answered":
			if int(ev.who[0]) != pc.id:
				return {}
			var words := String(Gods.god(defs, g).get("answer_words", "a blessing"))
			return {"t": int(ev.t), "d": -int(c.get("answer_cost", 0)), "text": "%s answered your prayer: %s" % [gn, words], "colour": Palette.HEARTH}
		"taboo_broken":
			return {"t": int(ev.t), "d": -int(c.get("taboo_favour", 0)), "text": "You broke %s's taboo: %s" % [gn, Gods.taboo_words(defs, g, String(data.get("why", "")))], "colour": Palette.DANGER}
		"shrine_wronged":
			if int(ev.who[0]) != pc.id:
				return {}
			var how := String(data.get("how", ""))
			return {"t": int(ev.t), "d": -int(Gods.WRONG_FAVOUR.get(how, 0)), "text": "You %s %s's shrine" % ["burned down" if how == "burn" else "took down", gn], "colour": Palette.DANGER}
		"turned_to":
			if int(ev.who[0]) != pc.id:
				return {}
			return {"t": int(ev.t), "d": null, "text": ("You turned to %s: favour begins again" % gn) if g != "" else "You left your god: favour is gone", "colour": Palette.MUTED}
	return {}


## The player's favour changes since `since` (game seconds), oldest first.
static func entries(world, defs, pc, since: int) -> Array:
	var out := []
	for i in range(world.events.size() - 1, -1, -1):
		var ev: Dictionary = world.events[i]
		if int(ev.t) < since:
			break
		var en := entry(world, defs, pc, ev)
		if not en.is_empty():
			out.append(en)
	out.reverse()
	return out


## "+7" / "-50" / "reset".
static func delta_words(en: Dictionary) -> String:
	if en.d == null:
		return "reset"
	return ("+%d" % int(en.d)) if int(en.d) >= 0 else ("−%d" % -int(en.d))


## The night's fade of `fv`, as the day's reckoning takes it.
static func fade_of(defs, fv: int) -> int:
	if fv <= 0:
		return 0
	return maxi(1, roundi(float(fv) * float(Gods.cfg(defs).get("fade", 0.0))))


## The line for waking (`before`: favour when they lay down): "" when it didn't move, else how far and
## why: "Favour 100 → 45 in the night: the Shield answered your prayer (−50), and it faded (−5)."
static func overnight(world, defs, pc, since: int, before: int) -> String:
	var now: int = Gods.favour(pc)
	if Gods.of(pc) == "" or now == before:
		return ""
	var parts := []
	var told := 0
	for en in entries(world, defs, pc, since):
		if en.d == null:
			continue
		parts.append("%s (%s)" % [String(en.text).get_slice(":", 0), delta_words(en)])
		told += int(en.d)
	var rest := now - before - told
	if rest < 0:
		parts.append("it faded (−%d)" % -rest)
	elif rest > 0:
		parts.append("it rose (+%d)" % rest)
	return "Favour %d → %d in the night: %s." % [before, now, Words.and_list(parts)]
