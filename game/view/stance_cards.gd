extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## 0.75: the player's stance cards on the screen (sim/systems/cards.gd): the cards on the Stance
## sheet (a tap fights by one), the cards sheet (make, change, remove), the card editor (a row a
## slot, top to bottom as the fight reads it; a tap opens that slot's choices). 0.80: in a fight the
## cards are switched on the Stance sheet too (the fight bar and its card button are gone). Plain words only: beside / near / far, never tiles.
## The draft being edited lives here until "Keep this card" sends `card_save`.

const Cards := preload("res://sim/systems/cards.gd")
const Commands := preload("res://sim/core/commands.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Palette := preload("res://view/palette.gd")
const Pictures := preload("res://view/pictures.gd")
const Sheet := preload("res://view/sheet.gd")
const UI := preload("res://view/ui_theme.gd")

const CLOSE_WORDS := {"charge": "Charge", "stand": "Stand ground", "keep": "Keep distance", "subdue": "Knock them out", "flee": "Flee"}
const CLOSE_MORE := {
	"charge": "Go in on the most dangerous foe and press them.",
	"stand": "Hold where you are and strike whoever comes within reach.",
	"keep": "Hold your ground, and step back while a foe is close, still striking.",
	"subdue": "Go in and beat them down without killing: a beaten foe yields and runs.",
	"flee": "Run from the nearest foe (your opener and reactions still come first).",
}
const ELSE_WORDS := {"ranged": "Sling or bow", "melee": "Close and strike", "wait": "Wait", "guard": "Guard the most hurt"}
const ELSE_MORE := {
	"ranged": "Shoot with the sling or bow you carry; with nothing to shoot, switch to your melee weapon.",
	"melee": "Fight hand to hand with what you carry.",
	"wait": "Do nothing this round (a foe at arm's length is still fought).",
	"guard": "Go to the most hurt of your side and stand by them, striking whoever comes.",
}
const TRIGGER_WORDS := {
	"ally_hurt": "An ally is hurt", "ally_down": "An ally is down", "ally_unwarded": "An ally hand to hand has no ward",
	"me_hurt": "I'm badly hurt", "foe_casting": "A foe is casting", "foe_fleeing": "A foe is running", "outnumbered": "We're outnumbered",
}
const TRIGGER_MORE := {
	"ally_hurt": "Someone of your side under half their HP, or with a fresh injury. The most hurt first.",
	"ally_down": "Someone of your side with no HP left: the blows are taking Strength.",
	"ally_unwarded": "Someone of your side fighting hand to hand without a ward on them.",
	"me_hurt": "You're under a third of your HP.",
	"foe_casting": "A foe throwing spells: the nearest of them.",
	"foe_fleeing": "A foe running from the fight: the nearest of them.",
	"outnumbered": "More foes able to fight than your side.",
}
const ACTION_WORDS := {
	"mend": "Mend", "knit": "Knit", "treat": "Treat", "remedy": "Give a remedy", "ward": "Ward",
	"bulwark": "Bulwark", "steadfast": "Steadfast", "chase": "Go for the foe", "stand_over": "Stand over them",
	"keep_away": "Step back", "flee": "Run",
}
const ACTION_MORE := {
	"mend": "Mend them (yourself, if the trigger is about a foe).", "knit": "Knit an injury that has set (not your own).",
	"treat": "Treat their fresh injuries (Medicine).", "remedy": "Give them a remedy you carry that would help.",
	"ward": "Ward them (yourself, if the trigger is about a foe).", "bulwark": "Raise Bulwark about you.",
	"steadfast": "Raise Steadfast about you.", "chase": "Go for that foe (or whoever is on your ally) and strike.",
	"stand_over": "Go to your ally's side and strike whoever comes.", "keep_away": "Step back from the nearest foe, still striking.",
	"flee": "Run from the fight this round.",
}
## 0.99 (spade_icon): what each of a card's pictures shows (Cards.ICONS), for its picker.
const ICON_WORDS := {"stance": "A knight", "melee": "A sword", "ranged": "A bow", "reach": "A spear", "armour": "A shield",
	"block": "A buckler", "intent_aggressive": "Crossed swords", "intent_defensive": "A shield planted", "intent_protect": "A shield held over another",
	"intent_subdue": "A club", "intent_flee": "Running", "damage": "A blow", "heal": "A green heart", "hp": "A heart", "band": "A band",
	"light": "A candle", "range": "A target"}
const BAND_WORDS := {"beside": "Beside", "near": "Near", "far": "Far"}
const BAND_MORE := {"beside": "a foe at arm's length", "near": "a foe a few steps off", "far": "a foe further off"}

var m   # view/main.gd
var draft := {}
var slot := -1   # the card the draft is of (-1: a new one)
var back := Callable()   # where the cards sheet goes back to (the Stance sheet, or the Arena)
var arena_pick := Callable()   # in the Arena's setup: "fight by it" chooses it for the match (int slot)


func _init(main) -> void:
	m = main


## The player whose cards these are: the real world's, also while the Arena is open (a match's
## copy is made from it, cards and all).
func pc():
	return _world().pc_entity()


func _world():
	return m.arena.real_world() if m._in_arena() else m.world


## A card command: on the real world (in the Arena too: the copy of the next match has it).
func _do(cmd: Dictionary) -> bool:
	if not m._in_arena():
		return m._command(cmd)
	var err: String = Commands.apply(_world(), m.defs, cmd)
	if err != "":
		m.hud.toast(err, Palette.DANGER)
		return false
	m.arena.real_changed = true
	return true


static func summary(defs, card: Dictionary) -> String:
	var bits := PackedStringArray()
	var opens := PackedStringArray()
	for o in card.get("open", []):
		if String(o.get("use", "")) != "":
			opens.append(_spell_label(defs, String(o.use)))
	if not opens.is_empty():
		bits.append("Opens with " + Words.and_list(opens))
	for r in card.get("react", []):
		if String(r.get("when", "")) != "":
			bits.append("%s: %s" % [TRIGGER_WORDS.get(String(r.when), ""), ACTION_WORDS.get(String(r.do), "").to_lower()])
	bits.append(CLOSE_WORDS.get(String(card.get("close", "stand")), ""))
	var att := PackedStringArray()
	for band in Cards.BANDS:
		var use := String(card.get(band, {}).get("use", ""))
		if use != "":
			att.append("%s %s" % [band, use_words(defs, use).to_lower()])
	if not att.is_empty():
		bits.append(", ".join(att))
	bits.append("otherwise " + ELSE_WORDS.get(String(card.get("else", "ranged")), "").to_lower())
	for k in bits.size():
		bits[k] = _cap(bits[k])
	return ". ".join(bits) + "."


static func _spell_label(defs, id: String) -> String:
	return String(defs.get_def("spells", id).get("label", id)) if defs.has("spells", id) else id


static func use_words(defs, use: String) -> String:
	match use:
		"":
			return "Nothing"
		"melee":
			return "Hand to hand"
		"ranged":
			return "Sling or bow"
	return _spell_label(defs, use)


## "stop below 50 rest" for a spell module's guard ("" none).
static func guard_words(defs, spell: String, g: int) -> String:
	if g <= 0 or spell == "" or not defs.has("spells", spell):
		return ""
	var needs := PackedStringArray()
	for part in Magic.costs(defs, spell):
		needs.append(String(defs.get_def("needs", String(part.need)).get("label", part.need)).to_lower())
	return "stop below %d %s" % [g, Words.and_list(needs) if not needs.is_empty() else "rest"]


# --- on the Stance sheet ---------------------------------------------------------------------

## The cards heading on the Stance sheet: each card (the one in use lit; a tap fights by it), and
## the way to make and change them. `redraw` lays the Stance sheet out again.
func stance_rows(redraw: Callable) -> void:
	var sheet = m.sheet
	var p = pc()
	var list: Array = Cards.cards(p)
	var on := int(p.ai.get("card", -1))
	sheet.heading("Your cards")
	if list.is_empty():
		sheet.note("A card is a stance of your own, slot by slot: what to cast first, what to do when someone's hurt, how to meet a foe, what to use beside, near, and far.", Palette.MUTED)
	for i in list.size():
		var idx: int = i
		var c: Dictionary = list[i]
		var b: Button = sheet.action(("● " if idx == on else "") + String(c.get("name", "Card")), summary(m.defs, c), true, func():
			if m._command({"type": "card_use", "slot": idx}):
				redraw.call(), "", card_picture(c))   # 0.99: the card's own picture, not the spade
		b.set_meta("card", idx)
		if idx == on:
			Sheet.tint(b, Palette.HEARTH)
	sheet.nav("Make and change cards", "Up to %d, named. In a fight, tap Stance on the top row to switch between them." % Cards.MOST, true, func():
		back = func(): m._open_stance()
		arena_pick = Callable()
		open_list())


## 0.96 (the designer: "when I create a new stance card and select it, the old 'aggressive melee' etc
## cards are still selected as well... we just have predefined cards that work the same as our custom
## ones"): the intent and method rows are gone; the ready-made cards stand in their place, an intent
## and a method each (Cards.PRESETS), and Flee (main's FleeRow). Exactly one card is lit: the custom
## card in use, else the ready-made one that is the stance. A tap fights by it (the `stance` command,
## which puts a custom card by); a hold shows its settings, as a custom card's, and it can't be
## changed or removed. Under the hood a ready-made card is the preset path, as it always was.
const INTENT_ADJ := {"aggressive": "Aggressive", "defensive": "Defensive", "protect": "Protective", "subdue": "Subduing", "flee": "Flee"}


static func preset_name(intent: String, method: String) -> String:
	if intent == "flee":
		return "Flee"
	return "%s %s" % [INTENT_ADJ.get(intent, intent.capitalize()), method]


## A ready-made card written out as a custom card would be, for its words and for a New card made
## from it: Cards.from_stance, with the Magic method's bolt (the best known) near and far, and
## Protect's shooting written into far (an empty card's Otherwise "guard" says neither).
func preset_card(intent: String, method: String) -> Dictionary:
	var c := Cards.from_stance(intent, method, preset_name(intent, method))
	if intent == "flee":
		return c
	if method == "magic":
		var bolt := Magic.bolt_weapon(m.defs, pc())
		if not bolt.is_empty():
			c.near = {"use": String(bolt.spell), "g": 0}
			c.far = {"use": String(bolt.spell), "g": 0}
	elif method == "ranged" and intent == "protect":
		c.far = {"use": "ranged", "g": 0}
	return c


## A hold on a ready-made card: its settings as a custom card's, and that it's fixed.
func preset_more(intent: String, method: String) -> String:
	return "%s\n\nA ready-made card: it can't be changed or removed." % summary(m.defs, preset_card(intent, method))


## The ready-made cards on the Stance sheet (Flee is main's own row, first).
func preset_rows(redraw: Callable) -> void:
	var sheet = m.sheet
	var p = pc()
	var on_card := not Cards.of(_world(), p).is_empty()
	var cur_i := String(p.stance.get("intent", "defensive"))
	var cur_m := String(p.stance.get("method", "melee"))
	sheet.heading("Ready-made cards")
	for st in Cards.PRESETS:
		var i: String = st[0]
		var mt: String = st[1]
		if not m.defs.has("intents", i) or not m.defs.has("methods", mt):
			continue
		var lit: bool = not on_card and i == cur_i and mt == cur_m
		var icon: Texture2D = Pictures.spell(m.defs, "firebolt") if mt == "magic" else Pictures.stat(mt)
		var b: Button = sheet.action(("● " if lit else "") + preset_name(i, mt), m._method_armed(p, mt), true, func():
			m._set_stance(i, mt)
			redraw.call(), preset_more(i, mt), icon)
		b.set_meta("preset", "%s_%s" % [i, mt])
		if lit:
			Sheet.tint(b, Palette.HEARTH)


## Make and change cards: each card (a tap opens it), and a new one.
func open_list() -> void:
	var sheet = m.sheet
	var p = pc()
	var list: Array = Cards.cards(p)
	sheet.open("Stance cards")
	if back.is_valid():
		sheet.back_to("Back", back)
	sheet.note("Each round of a fight the card is read top to bottom, and the first thing that applies is what you do.", Palette.MUTED)
	for i in list.size():
		var idx: int = i
		var c: Dictionary = list[i]
		var b: Button = sheet.nav(String(c.get("name", "Card")), summary(m.defs, c), true, func(): edit(idx), "", card_picture(c))
		b.set_meta("card", idx)
	if list.size() < Cards.MOST:
		sheet.action("New card", "Starts as the stance you have now.", true, func(): edit(-1), "", Pictures.stat("stance"))
	else:
		sheet.note("You keep at most %d cards." % Cards.MOST, Palette.MUTED)
	sheet.fit()


# --- the editor ------------------------------------------------------------------------------

func edit(which: int) -> void:
	var p = pc()
	slot = which
	var list: Array = Cards.cards(p)
	if which >= 0 and which < list.size():
		draft = Cards.sanitize(m.defs, list[which])
	else:
		slot = -1
		draft = preset_card(String(p.stance.get("intent", "defensive")), String(p.stance.get("method", "melee")))   # 0.96: as the ready-made card shows it
		draft.name = "Card %d" % (list.size() + 1)
		draft = Cards.sanitize(m.defs, draft)
	open_editor()


func open_editor() -> void:
	var sheet = m.sheet
	var defs = m.defs
	sheet.open("Card · %s" % String(draft.name))
	sheet.back_to("Back", func(): open_list())
	sheet.action("Name: %s" % String(draft.name), "Tap to rename it.", true, func(): _rename(), "", Pictures.stat("story"))
	var bi: Button = sheet.action("Picture: %s" % String(ICON_WORDS.get(Cards.icon_of(draft), "")).to_lower(), "Tap to choose the picture it shows.", true, func(): _pick_icon(), "", card_picture(draft))
	bi.set_meta("picture", true)   # (not "slot": the editor's slots are the card's modules, in order)
	sheet.heading("1 · Opener")
	for i in draft.open.size():
		var oi: int = i
		var o: Dictionary = draft.open[i]
		var b: Button = sheet.action("%s: %s" % ["First cast" if i == 0 else "Then", use_words(defs, String(o.use))],
				_cap(guard_words(defs, String(o.use), int(o.g))) if int(o.g) > 0 else "Cast on yourself as the fight begins.", true, func(): _pick_opener(oi))
		b.set_meta("slot", "open%d" % oi)
	sheet.heading("2 · Reactions (the top one first)")
	for i in draft.react.size():
		var ri: int = i
		var r: Dictionary = draft.react[i]
		var b: Button = sheet.action(_reaction_title(r), _reaction_sub(r), true, func(): _pick_reaction(ri))
		b.set_meta("slot", "react%d" % ri)
	sheet.heading("3 · When a foe closes")
	var bc: Button = sheet.action(CLOSE_WORDS.get(String(draft.close), ""), CLOSE_MORE.get(String(draft.close), ""), true, func(): _pick_close())
	bc.set_meta("slot", "close")
	sheet.heading("4 · Attack by distance")
	for band in Cards.BANDS:
		var bd: String = band
		var mod: Dictionary = draft[band]
		var gw := guard_words(defs, String(mod.use), int(mod.g))
		var b: Button = sheet.action("%s: %s" % [BAND_WORDS[band], use_words(defs, String(mod.use))],
				_cap(BAND_MORE[band]) + ("; " + gw if gw != "" else "") + ("" if String(mod.use) != "" else ": otherwise."), true, func(): _pick_band(bd))
		b.set_meta("slot", band)
	sheet.heading("5 · Otherwise")
	var be: Button = sheet.action(ELSE_WORDS.get(String(draft["else"]), ""), ELSE_MORE.get(String(draft["else"]), ""), true, func(): _pick_else())
	be.set_meta("slot", "else")
	sheet.heading("")
	sheet.action("Keep this card", "", true, func(): _keep(false), "", card_picture(draft))
	sheet.action("Keep it and fight by it", "", true, func(): _keep(true), "", card_picture(draft))
	if slot >= 0:
		sheet.sure_action("Remove this card", "", true, func():
			if _do({"type": "card_remove", "slot": slot}):
				open_list())
	sheet.fit()


func _keep(use: bool) -> void:
	var was := slot
	if not _do({"type": "card_save", "slot": slot, "card": draft.duplicate(true)}):
		return
	var at: int = was if was >= 0 else Cards.cards(pc()).size() - 1
	if use and arena_pick.is_valid() and m._in_arena():
		arena_pick.call(at)
		return
	if use:
		_do({"type": "card_use", "slot": at})
	m.hud.toast("%s kept%s." % [String(draft.name), ", and you fight by it" if use else ""], Palette.GOOD, 2.5)
	if back.is_valid():
		back.call()
	else:
		open_list()


static func _cap(s: String) -> String:
	return s if s.is_empty() else s.substr(0, 1).to_upper() + s.substr(1)


func _reaction_title(r: Dictionary) -> String:
	if String(r.get("when", "")) == "":
		return "Nothing set"
	return "%s → %s" % [TRIGGER_WORDS.get(String(r.when), ""), ACTION_WORDS.get(String(r.do), "")]


func _reaction_sub(r: Dictionary) -> String:
	if String(r.get("when", "")) == "":
		return "Tap to set: when something happens, act in response."
	var bits := PackedStringArray()
	var act := String(r.do)
	if act in Cards.HEALS:
		bits.append("only if in reach" if int(r.reach) != 0 else "go to them")
	elif act == "ward":
		bits.append("if in reach")   # a ward never walks over (its reach is 3)
	var sp := _action_spell(act)
	var gw := guard_words(m.defs, sp, int(r.g))
	if gw != "":
		bits.append(gw)
	return _cap(", ".join(bits)) if not bits.is_empty() else ACTION_MORE.get(act, "")


## The spell an action casts for the player ("" none).
func _action_spell(act: String) -> String:
	if Cards.SPELL_ACTIONS.has(act):
		return Magic.spell_with(m.defs, pc(), String(Cards.SPELL_ACTIONS[act]))
	if act in ["bulwark", "steadfast"]:
		return act
	return ""


# --- the pickers -----------------------------------------------------------------------------

## One choice row, lit when it's the one chosen.
func _choice(text: String, sub: String, on: bool, enabled: bool, act: Callable, icon: Texture2D = null) -> Button:
	var b: Button = m.sheet.action(("● " if on else "") + text, sub, enabled, act, "", icon)
	if on:
		Sheet.tint(b, Palette.HEARTH)
	return b


## 0.99 (spade_icon): a card's picture (Cards.icon_of: its own, else one from how it fights).
static func card_picture(card: Dictionary) -> Texture2D:
	return Pictures.stat(Cards.icon_of(card))


## 0.99: choosing the card's picture from the set (Cards.ICONS); kept on the draft until Keep.
func _pick_icon() -> void:
	var sheet = m.sheet
	sheet.open("The card's picture")
	sheet.back_to("Back", func(): open_editor())
	sheet.note("Shown beside the card's name wherever your cards are listed.", Palette.MUTED)
	var cur := Cards.icon_of(draft)
	for ic in Cards.ICONS:
		var id: String = ic
		var b := _choice(String(ICON_WORDS.get(id, id)), "", id == cur, true, func():
			draft["icon"] = id
			open_editor(), Pictures.stat(id))
		b.set_meta("icon", id)
	sheet.fit()


## A spell module's rest guard: none, or stop below 25/50/75 of what it costs.
func _guard_rows(spell: String, g: int, set_g: Callable) -> void:
	if spell == "" or not m.defs.has("spells", spell):
		return
	m.sheet.heading("Stop below")
	for v in Cards.GUARDS:
		var gv: int = v
		_choice("Never stop" if gv == 0 else _cap(guard_words(m.defs, spell, gv)), "", g == gv, true, func(): set_g.call(gv))


func _knows(spell: String) -> bool:
	return Magic.knows(pc(), spell)


func _pick_opener(i: int) -> void:
	var sheet = m.sheet
	var o: Dictionary = draft.open[i]
	sheet.open("Opener · %s" % ("first cast" if i == 0 else "then"))
	sheet.back_to("Back", func(): open_editor())
	sheet.note("Cast on yourself once, as a fight begins. One aura is held at a time.", Palette.MUTED)
	_choice("Nothing", "", String(o.use) == "", true, func():
		o.use = ""
		open_editor())
	for sp in Cards.OPENER_SPELLS:
		var id: String = sp
		if not m.defs.has("spells", id):
			continue
		var known := _knows(id)
		_choice(_spell_label(m.defs, id), Magic.cost_words(m.defs, id, pc()) if known else "You don't know it.", String(o.use) == id, known, func():
			o.use = id
			_pick_opener(i))
	_guard_rows(String(o.use), int(o.g), func(g: int):
		o.g = g
		_pick_opener(i))
	sheet.action("Done", "", true, func(): open_editor(), "", Pictures.stat("stance"))
	sheet.fit()


func _pick_reaction(i: int) -> void:
	var sheet = m.sheet
	var r: Dictionary = draft.react[i]
	sheet.open("Reaction %d" % (i + 1))
	sheet.back_to("Back", func(): open_editor())
	sheet.heading("When")
	_choice("Nothing", "This reaction is off.", String(r.when) == "", true, func():
		r.when = ""
		r.do = ""
		_pick_reaction(i))
	for t in Cards.TRIGGERS:
		var id: String = t
		_choice(TRIGGER_WORDS[id], TRIGGER_MORE[id], String(r.when) == id, true, func():
			r.when = id
			if String(r.do) == "":
				r.do = "mend"
				r.reach = 0
			_pick_reaction(i))
	if String(r.when) != "":
		sheet.heading("Do")
		for a in Cards.ACTIONS:
			var id: String = a
			var why := _cant(id)
			_choice(ACTION_WORDS[id], ACTION_MORE[id] if why == "" else why, String(r.do) == id, why == "", func():
				r.do = id
				r.reach = 1 if id == "ward" else 0   # a heal goes to them; a ward (reach 3) stays put
				r.g = 0
				_pick_reaction(i))
		var act := String(r.do)
		if act in Cards.HEALS:
			sheet.heading("Out of reach")
			_choice("Go to them", "Walk over and heal them there.", int(r.reach) == 0, true, func():
				r.reach = 0
				_pick_reaction(i))
			_choice("Only if in reach", "Skip this reaction while they're too far.", int(r.reach) != 0, true, func():
				r.reach = 1
				_pick_reaction(i))
		_guard_rows(_action_spell(act), int(r.g), func(g: int):
			r.g = g
			_pick_reaction(i))
	sheet.action("Done", "", true, func(): open_editor(), "", Pictures.stat("stance"))
	sheet.fit()


## Why the player couldn't use an action ("" they could, or might in a fight: a remedy carried later).
func _cant(act: String) -> String:
	var p = pc()
	if Cards.SPELL_ACTIONS.has(act) and Magic.spell_with(m.defs, p, String(Cards.SPELL_ACTIONS[act])) == "":
		return "You know no %s spell." % ACTION_WORDS[act].to_lower()
	if act in ["bulwark", "steadfast"] and not Magic.knows(p, act):
		return "You don't know %s." % ACTION_WORDS[act]
	if act == "treat" and float(p.skills.get("medicine", 0.0)) < 1.0:
		return "You don't know medicine."
	return ""


func _pick_close() -> void:
	var sheet = m.sheet
	sheet.open("When a foe closes")
	sheet.back_to("Back", func(): open_editor())
	for c in Cards.CLOSES:
		var id: String = c
		_choice(CLOSE_WORDS[id], CLOSE_MORE[id], String(draft.close) == id, true, func():
			draft.close = id
			open_editor())
	sheet.fit()


func _pick_band(band: String) -> void:
	var sheet = m.sheet
	var mod: Dictionary = draft[band]
	sheet.open("Attack · %s" % BAND_WORDS[band].to_lower())
	sheet.back_to("Back", func(): open_editor())
	sheet.note("With %s. Nothing here, or nothing you can use now: the Otherwise." % BAND_MORE[band], Palette.MUTED)
	_choice("Nothing", "Use the Otherwise.", String(mod.use) == "", true, func():
		mod.use = ""
		mod.g = 0
		open_editor())
	_choice("Hand to hand", "With the weapon your stance takes up.", String(mod.use) == "melee", true, func():
		mod.use = "melee"
		mod.g = 0
		open_editor())
	_choice("Sling or bow", "Useless with a foe at arm's length.", String(mod.use) == "ranged", true, func():
		mod.use = "ranged"
		mod.g = 0
		open_editor())
	for id in m.defs.ids("spells"):
		var sp: String = id
		var d: Dictionary = m.defs.get_def("spells", sp)
		if String(d.get("effect", {}).get("type", "")) != "bolt":
			continue
		var known := _knows(sp)
		_choice(String(d.get("label", sp)), ("%s, reaches %s. %s" % [String(d.effect.damage), _reach_word(int(d.get("range", 1))), _cap(Magic.cost_words(m.defs, sp, pc()))]) if known else "You don't know it.",
				String(mod.use) == sp, known, func():
					mod.use = sp
					_pick_band(band))
	_guard_rows(String(mod.use) if not String(mod.use) in ["melee", "ranged"] else "", int(mod.g), func(g: int):
		mod.g = g
		_pick_band(band))
	sheet.action("Done", "", true, func(): open_editor(), "", Pictures.stat("stance"))
	sheet.fit()


static func _reach_word(r: int) -> String:
	return "beside" if r <= 1 else ("near" if r <= Cards.NEAR_BAND else "far")


func _pick_else() -> void:
	var sheet = m.sheet
	sheet.open("Otherwise")
	sheet.back_to("Back", func(): open_editor())
	for c in Cards.OTHERWISE:
		var id: String = c
		_choice(ELSE_WORDS[id], ELSE_MORE[id], String(draft["else"]) == id, true, func():
			draft["else"] = id
			open_editor())
	sheet.fit()


func _rename() -> void:
	var sheet = m.sheet
	sheet.open("Name the card")
	sheet.half()   # 1.5 (sheet_two_sizes)
	var edit := LineEdit.new()
	edit.text = String(draft.name)
	edit.placeholder_text = "Battle mage, Field healer…"
	edit.max_length = Cards.NAME_MOST
	edit.custom_minimum_size = Vector2(0, 44)
	edit.add_theme_font_size_override("font_size", UI.px(15))
	var field := UI.frame(Palette.PANEL)
	field.set_content_margin_all(8)
	field.shadow_size = 0
	for state in ["normal", "focus", "read_only"]:
		edit.add_theme_stylebox_override(state, field)
	edit.add_theme_color_override("font_color", Palette.TEXT)
	edit.add_theme_color_override("font_placeholder_color", Palette.MUTED)
	edit.add_theme_color_override("caret_color", Palette.HEARTH)
	sheet.add(edit)
	var done := func() -> void:
		edit.release_focus()
		DisplayServer.virtual_keyboard_hide()
		var t := edit.text.strip_edges()
		if t != "":
			draft.name = t.left(Cards.NAME_MOST)
		open_editor()
	edit.text_submitted.connect(func(_t): done.call())
	sheet.action("Name it", "", true, done)
	sheet.fit()
	edit.call_deferred("grab_focus")
