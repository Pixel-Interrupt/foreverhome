extends RefCounted
## 0.80 (the designer, 2026-12-06): what the fight log says while a fight is on (the status line's
## place on the fight's screen; the bell beside it opens the whole of it). Only four kinds of line:
##  - what you do (your blows and misses, your spells, your running, your change of weapon);
##  - what is done directly to you (a blow at you, a wound, a charge, a friend covering or healing you;
##    not a friend coming to your side: that is theirs);
##  - an ally slain, and by whom;
##  - a foe slain, and by whom.
## Everything else a fight records (a housemate's blow, a wolf's nerve, someone coming to someone
## else's side) isn't said in the fight: the big moments float over the map (main `_float_event`),
## and the fight is told whole after it (view/fight_text.gd).

const Combat := preload("res://sim/systems/combat.gd")
const Companion := preload("res://sim/systems/companion.gd")

const MINE := "mine"
const AT_ME := "me"
const ALLY_SLAIN := "ally_slain"
const FOE_SLAIN := "foe_slain"
const KINDS := [MINE, AT_ME, ALLY_SLAIN, FOE_SLAIN]


## The kind of line `ev` makes in the log of `pc`, or "" for none.
static func kind(world, pc, ev: Dictionary) -> String:
	var who: Array = ev.get("who", [])
	var d: Dictionary = ev.get("data", {})
	var actor := int(who[0]) if not who.is_empty() else -1
	var other := int(who[1]) if who.size() > 1 else -1
	match String(ev.get("kind", "")):
		"killed":
			var v := int(d.get("victim", other))
			if v == pc.id:
				return ""   # (your own death has its own screen)
			if _ours(world, pc, actor):
				return FOE_SLAIN
			var victim = world.entities.get(v)
			if victim != null and ((victim.kind == "person" and Combat.same_side(world, victim, pc)) or victim == Companion.companion_of(world, pc)):
				return ALLY_SLAIN
			if victim != null and victim.kind == "person" and Combat.against(world, pc, victim):
				return FOE_SLAIN   # (a foe cut down by someone not of your side)
			return ""
		"attacked":
			if actor == pc.id:
				return MINE
			return AT_ME if int(d.get("target", other)) == pc.id else ""
		"cast":
			if String(d.get("kind", "")) == "combat":
				return ""   # (a bolt is told by its hit or miss: `attacked`)
			if actor == pc.id:
				return MINE
			return AT_ME if int(d.get("target", other)) == pc.id else ""
		"injured", "injury_healed":
			return AT_ME if actor == pc.id else ""
		"charged":
			return AT_ME if other == pc.id else ""
		"covered":   # someone stepping in front of you is done to you
			if actor == pc.id:
				return MINE
			return AT_ME if int(d.get("for", -1)) == pc.id else ""
		"ally_joined":   # someone coming to your side is their doing, not done to you: only yours is said
			return MINE if actor == pc.id else ""
		"treated":
			if int(d.get("by", -1)) == pc.id:
				return MINE
			return AT_ME if who.has(pc.id) else ""
		"roused":
			if actor == pc.id:
				return MINE
			return AT_ME if who.has(pc.id) else ""
	return MINE if actor == pc.id else ""


## `id` is the player or fights on their side (a person of it, or their companion animal).
static func _ours(world, pc, id: int) -> bool:
	if id == pc.id:
		return true
	var e = world.entities.get(id)
	if e == null:
		return false
	if e.kind == "person":
		return Combat.same_side(world, e, pc)
	return e == Companion.companion_of(world, pc)


## 0.80: the fight's warning line from Cards.cast_warning: [words, severity (hud.SEVERITY's index)],
## ["", 0] for nothing to say. Plain and short: the stage by its own name, the spell by its label.
static func warning_words(defs, w: Dictionary) -> Array:
	match String(w.get("k", "")):
		"down":
			return ["You've collapsed. You can't act until you wake.", 3]
		"now":
			var st := _stage_word(defs, w)
			if not bool(w.get("casts", false)):
				return ["%s: too spent to cast." % st.capitalize(), 2]
			return ["%s. Casting more could %s." % [st.capitalize(), "kill you" if bool(w.get("kills", false)) else "drop you"], 3]
		"next":
			var sp := String(w.get("spell", ""))
			var label := String(defs.get_def("spells", sp).get("label", sp)) if defs.has("spells", sp) else sp
			return ["One more %s and you'll be %s." % [label, _stage_word(defs, w)], 2]
	return ["", 0]


static func _stage_word(defs, w: Dictionary) -> String:
	var need := String(w.get("need", ""))
	var id := String(w.get("stage", ""))
	if defs.has("needs", need):
		for s in defs.get_def("needs", need).stages:
			if String(s.id) == id:
				return String(s.get("label", id)).to_lower()
	return id
