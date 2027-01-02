extends RefCounted
## 0.75 Custom Stances (docs/ROADMAP.md, "## 0.75 Custom Stances"): a stance is a card, read top
## to bottom each combat round, and the first slot that applies is the round (one action):
##   1. OPENER      one or two casts at the start of a fight (Bulwark, Steadfast, Dread, Ward on self)
##   2. REACTIONS   exactly three "when X, do Y", checked every round before attacking, top first
##   3. WHEN AN ENEMY CLOSES   charge / stand ground / keep distance / flee (the card's intent)
##   4. ATTACK BY DISTANCE     beside / near / far: a weapon kind or an attack spell each
##   5. OTHERWISE   shoot, hand to hand, wait, or guard the most hurt of your side
## Every spell module has a rest guard (`g`): it isn't cast while paying for it would leave a need
## it costs under g (and never past what a stance's bolt would pay: Magic.survivable).
##
## Today's intents x methods are the PRESET cards: an empty card on this engine is exactly
## Combat._person_round's preset path (opener, reactions and distance slots all empty; the close
## and the otherwise are the stance's intent and method), and that is how everyone who has no
## card of their own fights: villagers, beasts and the player on a preset. So there is one fight
## path, and `of` is NONE for all of them: a card's slots are read only for the player's own card.
##
## The player keeps up to MOST named cards on `pc.ai.cards` (whole numbers and strings only: no
## world-format bump) and the one in use as `pc.ai.card` (an index; absent = a preset, the bar's
## intent and method). Using a card sets `pc.stance` to the card's intent and method (`derive`), so
## everything else that reads a stance (the bar, the gear drawn, the Arena) reads it the same.
## The card wins over the formation: the formation sets where they start, the card drives the
## fight (Combat._person_round skips Formations.round for a card).
##
## Cost: nothing outside a fight; in one, `of` is a dictionary lookup for those without a card,
## and a card is a few comparisons a round (its triggers look at the side only when a reaction
## asks).

const Lazy := preload("res://sim/core/lazy.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Needs := preload("res://sim/systems/needs.gd")
const TEAM := "res://sim/systems/team.gd"
const REMEDIES := "res://sim/systems/remedies.gd"

const MOST := 5            # named cards kept
const NAME_MOST := 24      # letters in a card's name
const REACTIONS := 3       # reactions on a card, exactly
const OPENERS := 2         # opener casts, at most
const NEAR_BAND := 5       # "near" is 2 to this many tiles (about 5); beside is 1; far is further
const KEEP_OFF := 2        # Keep distance gives ground while a foe is this close
const GUARDS := [0, 25, 50, 75]   # rest guards offered (0: none)
## 0.99 (spade_icon; the designer: custom stance cards all wore the spade, "let the player pick a
## card's icon"): a card's own picture, one of these stat pictures (art/stats, make_ui_icons.gd: no new
## art), kept as `icon` on the card (a word). A card with none shows `icon_of`'s pick from how it
## fights (its close, else what it does otherwise), never the spade.
const ICONS := ["stance", "melee", "ranged", "reach", "armour", "block", "intent_aggressive", "intent_defensive",
		"intent_protect", "intent_subdue", "intent_flee", "damage", "heal", "hp", "band", "light", "range"]

const CLOSES := ["charge", "stand", "keep", "subdue", "flee"]   # 0.96: "subdue" (Knock them out): go in to beat them down, not kill
const OTHERWISE := ["ranged", "melee", "wait", "guard"]
const OPENER_SPELLS := ["bulwark", "steadfast", "dread", "ward"]   # cast on themselves (an aura, or a ward)
const TRIGGERS := ["ally_hurt", "ally_down", "ally_unwarded", "me_hurt", "foe_casting", "foe_fleeing", "outnumbered"]
const ACTIONS := ["mend", "knit", "treat", "remedy", "ward", "bulwark", "steadfast", "chase", "stand_over", "keep_away", "flee"]
const HEALS := ["mend", "knit", "treat", "remedy"]   # go to them unless "only in reach"
const SPELL_ACTIONS := {"mend": "mend", "knit": "knit", "ward": "ward"}   # action -> the spell effect it casts
const BANDS := ["beside", "near", "far"]
const NONE := {}
## 0.96: the ready-made cards on the Stance sheet, an intent and a method each, in the designer's
## order (Flee is the sheet's own first row). The designer's ten only: fighting to knock out is a
## card of your own (When an enemy closes: Knock them out).
const PRESETS := [["aggressive", "melee"], ["aggressive", "ranged"], ["aggressive", "magic"],
		["defensive", "melee"], ["defensive", "ranged"], ["defensive", "magic"],
		["protect", "melee"], ["protect", "ranged"], ["protect", "magic"]]


# --- the card itself ------------------------------------------------------------------------

## The active custom card of the player (NONE for a preset and for everyone else).
static func of(world, e) -> Dictionary:
	if e.id != world.pc:
		return NONE
	var list = e.ai.get("cards")
	var i := int(e.ai.get("card", -1))
	if not (list is Array) or i < 0 or i >= list.size() or not (list[i] is Dictionary):
		return NONE
	return list[i]


## The cards the player keeps (each a Dictionary).
static func cards(e) -> Array:
	var list = e.ai.get("cards")
	return list if list is Array else []


## A module {use, g}: what it holds and its rest guard.
static func _module(raw, allowed: Callable) -> Dictionary:
	var use := ""
	var g := 0
	if raw is Dictionary:
		use = String(raw.get("use", ""))
		g = int(raw.get("g", 0))
	elif raw is String:
		use = raw
	if use != "" and not allowed.call(use):
		use = ""
	return {"use": use, "g": clampi(g, 0, 100)}


## A clean card from anything (a command's, an old save's): unknown ids become empty, numbers are
## whole and in range, exactly REACTIONS reactions and at most OPENERS openers.
static func sanitize(defs, raw) -> Dictionary:
	if not (raw is Dictionary):
		return NONE
	var nm := String(raw.get("name", "")).strip_edges().left(NAME_MOST).strip_edges()
	var bolt := func(id: String) -> bool:
		return id in ["melee", "ranged"] or (defs.has("spells", id) and String(defs.get_def("spells", id).get("effect", NONE).get("type", "")) == "bolt")
	var opener := func(id: String) -> bool: return id in OPENER_SPELLS and defs.has("spells", id)
	var out := {"name": nm if nm != "" else "My card"}
	var open := []
	var raw_open = raw.get("open", [])
	if raw_open is Array:
		for m in raw_open.slice(0, OPENERS):
			open.append(_module(m, opener))
	while open.size() < OPENERS:
		open.append({"use": "", "g": 0})
	out["open"] = open
	var react := []
	var raw_react = raw.get("react", [])
	for i in REACTIONS:
		var r = raw_react[i] if raw_react is Array and i < raw_react.size() else NONE
		if not (r is Dictionary):
			r = NONE
		var when := String(r.get("when", ""))
		var act := String(r.get("do", ""))
		if not when in TRIGGERS or not act in ACTIONS:
			when = ""
			act = ""
		react.append({"when": when, "do": act, "reach": 1 if int(r.get("reach", 0)) != 0 else 0, "g": clampi(int(r.get("g", 0)), 0, 100)})
	out["react"] = react
	var close := String(raw.get("close", "stand"))
	out["close"] = close if close in CLOSES else "stand"
	for band in BANDS:
		out[band] = _module(raw.get(band, NONE), bolt)
	var other := String(raw.get("else", "ranged"))
	out["else"] = other if other in OTHERWISE else "ranged"
	var ic := String(raw.get("icon", ""))   # 0.99: the card's own picture (anything else: none chosen)
	if ic in ICONS:
		out["icon"] = ic
	return out


## 0.99: the picture a card shows (a stat picture's id): its own, else one from how it fights.
static func icon_of(card: Dictionary) -> String:
	var ic := String(card.get("icon", ""))
	if ic in ICONS:
		return ic
	match String(card.get("close", "stand")):
		"flee":
			return "intent_flee"
		"charge":
			return "intent_aggressive"
		"subdue":
			return "intent_subdue"
	if String(card.get("else", "")) == "guard":
		return "intent_protect"
	return "intent_defensive"


## The stance a card stands for, {intent, method}: what the bar, the gear and the Arena read.
## Flee runs; Otherwise "guard" is Protect (the foe on one of yours first); Charge is Aggressive;
## Stand ground and Keep distance are Defensive (Keep distance gives ground while a foe is close).
## The method is the kind of the near slot, else far, else beside, else the Otherwise's.
static func derive(card: Dictionary) -> Dictionary:
	var close := String(card.get("close", "stand"))
	var intent := "defensive"
	if close == "flee":
		intent = "flee"
	elif close == "subdue":
		intent = "subdue"   # 0.96 (designer: drop the Subduing ready-made cards, "people can make custom cards")
	elif String(card.get("else", "")) == "guard":
		intent = "protect"
	elif close == "charge":
		intent = "aggressive"
	var method := ""
	for band in ["near", "far", "beside"]:
		var use := String(card.get(band, NONE).get("use", ""))
		if use != "":
			method = use if use in ["melee", "ranged"] else "magic"
			break
	if method == "":
		method = "ranged" if String(card.get("else", "")) == "ranged" else "melee"
	return {"intent": intent, "method": method}


## A new card from a stance (the bar's intent and method): the preset written out as a card.
static func from_stance(intent: String, method: String, name := "") -> Dictionary:
	var close := String({"aggressive": "charge", "flee": "flee", "subdue": "subdue"}.get(intent, "stand"))
	return {"name": name if name != "" else "My card", "open": [{"use": "", "g": 0}, {"use": "", "g": 0}],
			"react": [{"when": "", "do": "", "reach": 0, "g": 0}, {"when": "", "do": "", "reach": 0, "g": 0}, {"when": "", "do": "", "reach": 0, "g": 0}],
			"close": close, "beside": {"use": "", "g": 0}, "near": {"use": "", "g": 0}, "far": {"use": "", "g": 0},
			"else": "guard" if intent == "protect" else ("ranged" if method == "ranged" else "melee")}


# --- commands (the player's) ----------------------------------------------------------------

## Keeps `raw` as card `slot` (-1: a new one). "" or why not.
static func save(world, defs, e, slot: int, raw) -> String:
	var card := sanitize(defs, raw)
	if card.is_empty():
		return "That isn't a card."
	var list := cards(e).duplicate()
	if slot < 0:
		if list.size() >= MOST:
			return "You keep at most %d cards: change or remove one." % MOST
		list.append(card)
	elif slot < list.size():
		list[slot] = card
	else:
		return "No such card."
	e.ai["cards"] = list
	if int(e.ai.get("card", -1)) == slot and slot >= 0:
		_take_up(world, defs, e, card)   # the card in use changed: its stance with it
	return ""


static func remove(world, e, slot: int) -> String:
	var list := cards(e).duplicate()
	if slot < 0 or slot >= list.size():
		return "No such card."
	list.remove_at(slot)
	if list.is_empty():
		e.ai.erase("cards")
	else:
		e.ai["cards"] = list
	var on := int(e.ai.get("card", -1))
	if on == slot:
		e.ai.erase("card")   # back to the bar's stance (the card's intent and method stand as a preset)
	elif on > slot:
		e.ai["card"] = on - 1
	return ""


## Fights by card `slot` from now on (-1: by the bar's stance again). "" or why not.
static func use(world, defs, e, slot: int) -> String:
	if e.combat is Dictionary and not e.combat.is_empty():
		e.combat.erase("cm")
		e.combat.erase("bolt")
		e.combat["chose"] = true   # the weapon it takes up is said plainly (Combat._note_method)
	if slot < 0:
		e.ai.erase("card")
		return ""
	var list := cards(e)
	if slot >= list.size():
		return "No such card."
	var why := _take_up(world, defs, e, list[slot])
	if why != "":
		return why
	e.ai["card"] = slot
	return ""


static func _take_up(world, defs, e, card: Dictionary) -> String:
	var st := derive(card)
	return Combat.set_stance(world, defs, e, String(st.intent), String(st.method))


# --- the fight: read by Combat._person_round -------------------------------------------------

## Slots 1 and 2: the opener (once a fight, a cast a round) and the reactions (top first). True if
## one of them was the round.
static func first_slots(world, defs, e, card: Dictionary, candidates: Array, hostiles: Array) -> bool:
	if _opener(world, defs, e, card):
		e.combat["move"] = 0
		return true
	var ctx := {}
	for r in card.get("react", []):
		var when := String(r.get("when", ""))
		var act := String(r.get("do", ""))
		if when == "" or act == "":
			continue
		var subj = _trigger(world, defs, e, when, candidates, ctx)
		if subj != null and _act(world, defs, e, act, subj, r, candidates, hostiles, ctx):
			return true
	return false


## Keep distance: a foe within KEEP_OFF, so the round gives ground (still striking: the Defensive
## step back, Combat._give_ground).
static func keeps_off(world, e, card: Dictionary, hostiles: Array) -> bool:
	if String(card.get("close", "")) != "keep":
		return false
	var n = Combat._nearest(e, hostiles)
	return n != null and n.pos != null and Combat.dist(n.pos, e.pos) <= KEEP_OFF


## Slots 4 and 5: the method of the round's blow, [method, why] as Combat.blow_method: the slot for
## the distance to the foe (their target, else the nearest), if it can be used now; else the
## Otherwise ("ranged"/"melee" through the fallback chain). ["", "wait"] / ["", "guard"]: no blow.
static func blow(world, defs, e, card: Dictionary, candidates: Array) -> Array:
	var c: Dictionary = e.combat
	var got: Array = _blow(world, defs, e, card, candidates)
	if String(got[0]) != "":
		c["cm"] = String(got[0])   # the round's method, for the blow itself (Combat.attack reads it)
	else:
		c.erase("cm")
	return got


static func _blow(world, defs, e, card: Dictionary, candidates: Array) -> Array:
	var c: Dictionary = e.combat
	var t = world.entities.get(int(c.get("target", -1)))
	if t == null or not t.alive or t.pos == null or not candidates.has(t):
		t = Combat._nearest(e, candidates)
	if t != null and t.pos != null and e.pos != null:
		var d := Combat.dist(t.pos, e.pos)
		var band := "beside" if d <= 1 else ("near" if d <= NEAR_BAND else "far")
		var m: Dictionary = card.get(band, NONE)
		var got := _slot(world, defs, e, String(m.get("use", "")), int(m.get("g", 0)))
		if got != "":
			return [got, "card"]   # (a slot's own: the change of weapon is said plainly)
	c.erase("bolt")
	var other := String(card.get("else", "ranged"))
	if other in ["ranged", "melee"]:
		return Combat.blow_method(world, defs, e, other)
	if Combat.pressed(world, e):
		return Combat.blow_method(world, defs, e, "melee")   # nobody waits with a blade at them: hand to hand
	return ["", other]


## A distance slot's method if it can be used this round ("" if not): a weapon kind carried and
## usable; a bolt known, payable above its rest guard, within reach (Combat._gives_way).
static func _slot(world, defs, e, use: String, g: int) -> String:
	if use == "":
		return ""
	if use in ["melee", "ranged"]:
		e.combat.erase("bolt")
		return use if Combat._gives_way(world, defs, e, use) == "" else ""
	if not Magic.knows(e, use) or Magic.cooling(e, use) > 0 or not Magic.survivable(defs, e, use) or not guarded(defs, e, use, g):
		return ""   # (0.82: a bolt still cooling: the slot doesn't apply this round)
	e.combat["bolt"] = use   # the bolt this round throws (Magic.ready_bolt reads it first)
	if Combat._gives_way(world, defs, e, "magic") == "":
		return "magic"
	e.combat.erase("bolt")
	return ""


## The Otherwise that isn't a blow: wait where you are (giving ground if keeping distance), or
## stand by the most hurt of your side and strike whoever comes.
static func otherwise(world, defs, e, what: String, candidates: Array, hostiles: Array, stepping: bool) -> void:
	var c: Dictionary = e.combat
	if what == "guard":
		var ctx := {}
		var a = _ally(world, defs, e, ctx, func(o): return true)
		if a != null:
			_stand_over(world, defs, e, a, candidates)
			return
	c["hold"] = true
	if stepping:
		Combat._give_ground(world, defs, e, hostiles if not hostiles.is_empty() else candidates)
	else:
		c["move"] = 0


## Whether paying for `spell` leaves every need it costs at or above `g` (the rest guard).
static func guarded(defs, e, spell: String, g: int) -> bool:
	if g <= 0:
		return true
	for part in Magic.costs(defs, spell, e):
		if float(e.needs.get(String(part.need), 100.0)) - float(part.drain) < float(g):
			return false
	return true


static func _castable(world, defs, e, spell: String, target, g: int) -> bool:
	return spell != "" and Magic.survivable(defs, e, spell) and guarded(defs, e, spell, g) and Magic.can_cast(world, defs, e, spell, target) == ""


static func _opener(world, defs, e, card: Dictionary) -> bool:
	var c: Dictionary = e.combat
	var open: Array = card.get("open", [])
	var done := int(c.get("opened", 0))
	while done < open.size():
		var m = open[done]
		done += 1
		var sp := String(m.get("use", "")) if m is Dictionary else ""
		if sp == "":
			continue   # (nothing written for an empty opener: a card with none fights as the preset does)
		c["opened"] = done
		if not Magic.knows(e, sp):
			continue
		var aura: bool = String(defs.get_def("spells", sp).get("effect", NONE).get("type", "")) == "aura"
		if aura and Magic.aura_of(e) != "":
			continue   # one aura is held at a time: the one up stays
		if _castable(world, defs, e, sp, e, int(m.get("g", 0))) and Magic.cast(world, defs, e, sp, e) == "":
			return true
	return false


# --- reactions ------------------------------------------------------------------------------

static func _allies(world, e, ctx: Dictionary) -> Array:
	if not ctx.has("al"):
		ctx["al"] = Lazy.l(TEAM).allies(world, e)
	return ctx.al


## The most hurt of their side about them (Team.hurt) that `pred` holds for; ties by id.
static func _ally(world, defs, e, ctx: Dictionary, pred: Callable):
	var best = null
	var best_h := -1.0
	for o in _allies(world, e, ctx):
		if not pred.call(o):
			continue
		var h: float = Lazy.l(TEAM).hurt(o)
		if best == null or h > best_h or (h == best_h and o.id < best.id):
			best = o
			best_h = h
	return best


static func _nearest_foe(e, candidates: Array, pred: Callable):
	var best = null
	var best_d := 1 << 30
	for x in candidates:
		if x.pos == null or not pred.call(x):
			continue
		var d := Combat.dist(x.pos, e.pos)
		if d < best_d or (d == best_d and x.id < best.id):
			best = x
			best_d = d
	return best


## Whom a trigger is about (an ally, themselves, a foe), or null when it doesn't hold now.
static func _trigger(world, defs, e, when: String, candidates: Array, ctx: Dictionary):
	match when:
		"ally_hurt":   # under half their HP, or a fresh injury
			return _ally(world, defs, e, ctx, func(o): return int(o.hp) * 2 < int(o.hp_max) or not Injuries.treatable(world, defs, o).is_empty())
		"ally_down":   # no HP left: the blows are taking Strength
			return _ally(world, defs, e, ctx, func(o): return int(o.hp) <= 0)
		"ally_unwarded":   # hand to hand, no ward on them
			return _ally(world, defs, e, ctx, func(o): return not Magic.warded(world, o) and Combat.pressed(world, o))
		"me_hurt":   # under a third of my HP
			return e if int(e.hp) * 3 < int(e.hp_max) else null
		"foe_casting":   # a foe whose blows are spells
			return _nearest_foe(e, candidates, func(x): return x.kind == "person" and String(x.combat.get("used", "")) == "magic")
		"foe_fleeing":   # a foe running
			return _nearest_foe(e, candidates, func(x): return x.combat.get("flight", false) or x.combat.get("panic", false))
		"outnumbered":   # more foes able to fight than us
			var al := _allies(world, e, ctx).filter(func(a): return Lazy.l(TEAM).able(a))
			if Lazy.l(TEAM).foes(world, e, al).size() > al.size() + 1:
				return _nearest_foe(e, candidates, func(_x): return true)
	return null


## A reaction's action on its subject: true if it was the round. A heal out of reach goes to them
## unless the reaction says "only in reach"; a ward (reach 3) never walks over.
static func _act(world, defs, e, act: String, subj, r: Dictionary, candidates: Array, hostiles: Array, ctx: Dictionary) -> bool:
	var c: Dictionary = e.combat
	var g := int(r.get("g", 0))
	var ours: bool = subj.kind == "person" and (subj == e or Combat.same_side(world, subj, e))
	match act:
		"mend", "knit", "ward", "treat", "remedy":
			var who = subj if ours else e
			var reach := 1
			var spell := ""
			var item := ""
			match act:
				"mend":
					spell = Magic.spell_with(defs, e, "mend")
					if spell == "" or (int(who.hp) >= int(who.hp_max) and Injuries.treatable(world, defs, who).is_empty()):
						return false
				"knit":
					spell = Magic.spell_with(defs, e, "knit")
					if spell == "" or who == e or Injuries.set_in(world, defs, who).is_empty() or not Injuries.sympathy(e).is_empty():
						return false
				"ward":
					spell = Magic.spell_with(defs, e, "ward")
					if spell == "" or Magic.warded(world, who):
						return false
				"treat":
					if float(e.skills.get("medicine", 0.0)) < 1.0 or Injuries.treatable_by(world, defs, e, who).is_empty():
						return false
				"remedy":
					item = _remedy_for(world, defs, e, who)
					if item == "":
						return false
			if spell != "":
				reach = Magic.range_of(defs, e, spell)   # 0.82: a modifier's longer reach
				if Magic.cooling(e, spell) > 0 or not Magic.survivable(defs, e, spell) or not guarded(defs, e, spell, g):
					return false   # (0.82: still cooling: the next reaction, or on down the card)
			if who.pos == null or e.pos == null:
				return false
			if Combat.dist(who.pos, e.pos) > reach:
				var go: bool = int(r.get("reach", 0)) == 0 and (act in HEALS)
				if not go or e.action != null:
					return false
				c.erase("hold")
				Combat._step_toward(world, defs, e, who.pos, reach)
				return true   # going to them is the round
			var done := ""
			match act:
				"treat":
					done = Injuries.treat(world, defs, e, who)
				"remedy":
					done = Lazy.l(REMEDIES).give(world, defs, e, who, item)
				_:
					done = Magic.cast(world, defs, e, spell, who)
			if done != "":
				return false
			c["move"] = 0
			return true
		"bulwark", "steadfast":
			if not Magic.knows(e, act) or Magic.aura_of(e) == act or not _castable(world, defs, e, act, e, g):
				return false
			c["move"] = 0
			return Magic.cast(world, defs, e, act, e) == ""
		"chase":
			var foe = subj if not ours else _nearest_foe(e, candidates, func(x): return int(x.combat.get("target", -1)) == subj.id)
			if foe == null:
				foe = Combat._nearest(e, candidates)
			if foe == null or foe.pos == null:
				return false
			var method: String = Combat.blow_method(world, defs, e)[0]
			var range := Combat.reach(defs, e, method)
			e.combat.erase("bolt")
			e.combat["cm"] = method
			Combat._set_target(world, e, foe)
			c.erase("hold")
			if Combat._in_reach(world, defs, e, foe, method, Combat._reach_for(defs, e, method, foe, range)):
				c["move"] = 0
				Combat._blow(world, defs, e, foe, method)
			elif e.action == null and Combat._step_toward(world, defs, e, foe.pos, range, not Combat.is_shot(Combat.weapon_of(defs, e, method))) \
					and Combat._in_reach(world, defs, e, foe, method, range):
				Combat._blow(world, defs, e, foe, method)
			return true
		"stand_over":
			if not ours or subj == e:
				return false
			_stand_over(world, defs, e, subj, candidates)
			return true
		"keep_away":
			var foes := hostiles if not hostiles.is_empty() else candidates
			if foes.is_empty() or e.action != null:
				return false
			_strike_near(world, defs, e, candidates)
			Combat._give_ground(world, defs, e, foes)
			return true
		"flee":
			var foes := hostiles if not hostiles.is_empty() else candidates
			if foes.is_empty():
				return false
			Combat._flee_step(world, defs, e, foes)
			return true
	return false


## The best remedy carried that would do `who` good now ("" none).
static func _remedy_for(world, defs, e, who) -> String:
	var R = Lazy.l(REMEDIES)
	for s in e.inventory:
		var it := String(s.item)
		if R.is_remedy(defs, it) and R.refusal(world, defs, who, it) == "":
			return it
	return ""


## Go to an ally's side; there, strike whoever is in reach, else hold.
static func _stand_over(world, defs, e, a, candidates: Array) -> void:
	var c: Dictionary = e.combat
	if a.pos != null and e.pos != null and Combat.dist(a.pos, e.pos) > 1 and e.action == null:
		c.erase("hold")
		Combat._step_toward(world, defs, e, a.pos, 1)
		return
	if not _strike_near(world, defs, e, candidates):
		c["hold"] = true
		c["move"] = 0


## Strikes a foe who has come to arm's length, hand to hand (the bar's chain from melee); true if
## one was. (0.79: it struck with the derived stance's method, so a card whose beside slot is a
## spell threw its best bolt (a Firebolt) at whoever was within a bolt's reach: "whoever comes" is
## whoever comes to you. The beside slot itself is the card's blow, before the Otherwise is read.)
static func _strike_near(world, defs, e, candidates: Array) -> bool:
	var t = _nearest_foe(e, candidates, func(x): return Combat.dist(x.pos, e.pos) <= 1)
	if t == null:
		return false
	var method: String = Combat.blow_method(world, defs, e, "melee")[0]
	e.combat.erase("bolt")
	e.combat["cm"] = method
	if method == "" or not Combat._in_reach(world, defs, e, t, method, Combat._reach_for(defs, e, method, t, Combat.reach(defs, e, method))):
		return false
	Combat._set_target(world, e, t)
	e.combat.erase("hold")
	Combat._blow(world, defs, e, t, method)
	return true


# --- what casting costs, for the fight's screen (0.80) ---------------------------------------

## 0.80 (the designer's day-409 fight: rest went tired, exhausted, collapse, and nothing on the fight's
## screen said why): the spells the stance may cast in this fight, [spell, guard]: a card's own spells
## with their rest guards; everything else (the presets' bolts, Protect · Magic's ward, Subdue · Magic's
## calm, Unweave) with -1, the default's guard (Magic.spared). Only spells known.
static func fight_spells(world, defs, e) -> Array:
	var out := []
	var card := of(world, e) if e.ai.has("card") else NONE
	if not card.is_empty():
		for m in card.get("open", []):
			var sp := String(m.get("use", "")) if m is Dictionary else ""
			if sp != "" and Magic.knows(e, sp):
				out.append([sp, int(m.get("g", 0))])
		for r in card.get("react", []):
			var act := String(r.get("do", ""))
			var sp := ""
			if SPELL_ACTIONS.has(act):
				sp = Magic.spell_with(defs, e, String(SPELL_ACTIONS[act]))
			elif act in ["bulwark", "steadfast"] and Magic.knows(e, act):
				sp = act
			if sp != "":
				out.append([sp, int(r.get("g", 0))])
		for band in BANDS:
			var m: Dictionary = card.get(band, NONE)
			var sp := String(m.get("use", ""))
			if sp != "" and not sp in ["melee", "ranged"] and Magic.knows(e, sp):
				out.append([sp, int(m.get("g", 0))])
	else:
		var intent: Dictionary = defs.get_def("intents", String(e.stance.get("intent", "defensive")))
		if String(e.stance.get("method", "")) == "magic":
			for b in Magic.bolts(defs, e):
				out.append([String(b.id), -1])
			var casts := String(intent.get("magic_casts", ""))
			if casts in ["ward", "calm"]:
				var sp := Magic.spell_with(defs, e, casts)
				if sp != "":
					out.append([sp, -1])
	if Magic.unweaves(e):
		var uw := Magic.spell_with(defs, e, "unweave")
		if uw != "":
			out.append([uw, -1])
	return out


## Whether the stance would pay for `spell` now under `g` (-1: the default's guard).
static func would_pay(defs, e, spell: String, g: int) -> bool:
	return Magic.spared(defs, e, spell) if g < 0 else (Magic.survivable(defs, e, spell) and guarded(defs, e, spell, g))


## 0.80: what the fight's screen warns of about casting, or NONE:
##   {k: "down"}                               collapsed in the fight (Team.down): no turns until they wake
##   {k: "now", need, stage, kills, casts}      a need the stance's spells drain is at its weak stage or
##                                             worse (exhausted, hypothermic); `casts` the stance would
##                                             still pay for one of them; `kills` that need's worst stage
##                                             kills (else it drops you: forced sleep)
##   {k: "next", need, stage, kills, spell}     the next cast the stance may make would take a need there
## Only needs with a dangerous stage (Magic.deadly_floor). Read only: no draw, nothing written.
static func cast_warning(world, defs, e) -> Dictionary:
	if e == null or not e.alive:
		return NONE
	if Lazy.l(TEAM).down(e):
		return {"k": "down"}
	var now := NONE
	var next := NONE
	for sg in fight_spells(world, defs, e):
		var sp := String(sg[0])
		var pays := would_pay(defs, e, sp, int(sg[1]))
		for part in Magic.costs(defs, sp, e):
			var need := String(part.need)
			var nd: Dictionary = defs.get_def("needs", need)
			if Magic.deadly_floor(nd) < 0.0:
				continue
			var weak := Magic.weak_floor(nd)
			var have := float(e.needs.get(need, 100.0))
			var kills := _kills(nd)
			if have <= weak:
				if now.is_empty() or (pays and not bool(now.casts)):
					now = {"k": "now", "need": need, "stage": String(Needs.stage(nd, have).get("id", "")), "kills": kills, "casts": pays}
			elif pays and next.is_empty() and have - float(part.drain) <= weak:
				next = {"k": "next", "need": need, "stage": String(Needs.stage(nd, have - float(part.drain)).get("id", "")), "kills": kills, "spell": sp}
	return now if not now.is_empty() else next


static func _kills(nd: Dictionary) -> bool:
	for s in nd.get("stages", []):
		var fx: Dictionary = s.get("effects", NONE)
		if fx.has("kills_after_hours") or fx.has("kills_after_days"):
			return true
	return false
